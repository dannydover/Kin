import Foundation
import CoreData
import Observation

enum NewRelationship: Equatable {
    case parent(of: UUID, parentage: Parentage)
    case child(of: UUID, parentage: Parentage, otherParentID: UUID? = nil)
    case partner(of: UUID, status: PartnerStatus)
}

/// Main-actor transactions; editors hold value drafts until an explicit save.
@MainActor @Observable final class KinStore {
    private(set) var people: [Person] = []
    private(set) var parentLinks: [ParentLink] = []
    private(set) var partnerLinks: [PartnerLink] = []
    private var petsByPerson: [UUID: [Pet]] = [:]
    /// Derived from the saved links on every reload, never stored: adding, editing
    /// or removing a link can't leave a stale kinship result behind.
    private(set) var kinship = KinshipGraph()
    private(set) var names = PersonNames()
    /// The user's own entry, when they have chosen one.
    var selfID: UUID? { people.first(where: \.isSelf)?.id }
    private(set) var isReady = false
    private(set) var recoveryError: String?
    @ObservationIgnored private let inMemory: Bool
    @ObservationIgnored private let storeURL: URL?
    @ObservationIgnored private let protectedDataAvailable: @MainActor () -> Bool
    @ObservationIgnored private let context: NSManagedObjectContext
    @ObservationIgnored private let saveContext: @MainActor (NSManagedObjectContext) throws -> Void
    @ObservationIgnored private let encoder = JSONEncoder()
    @ObservationIgnored private let decoder = JSONDecoder()
    private static let model: NSManagedObjectModel = {
        let model = NSManagedObjectModel()
        func attribute(_ name: String, _ type: NSAttributeType, optional: Bool = false) -> NSAttributeDescription {
            let a = NSAttributeDescription(); a.name = name; a.attributeType = type; a.isOptional = optional; return a
        }
        func entity(_ name: String) -> NSEntityDescription {
            let e = NSEntityDescription(); e.name = name; e.managedObjectClassName = "NSManagedObject"
            e.properties = [attribute("id", .UUIDAttributeType), attribute("payload", .binaryDataAttributeType)]
            e.uniquenessConstraints = [["id"]]; return e
        }
        let person = entity("PersonRecord"), parent = entity("ParentLinkRecord"), partner = entity("PartnerLinkRecord"), state = entity("NotebookState")
        let photo = attribute("photo", .binaryDataAttributeType, optional: true); photo.allowsExternalBinaryDataStorage = true
        person.properties.append(photo)
        func endpoint(_ link: NSEntityDescription, _ name: String, _ inverseName: String) {
            let one = NSRelationshipDescription(); one.name = name; one.destinationEntity = person
            one.minCount = 1; one.maxCount = 1; one.isOptional = false; one.deleteRule = .nullifyDeleteRule
            let many = NSRelationshipDescription(); many.name = inverseName; many.destinationEntity = link
            many.minCount = 0; many.maxCount = 0; many.isOptional = true; many.deleteRule = .cascadeDeleteRule
            one.inverseRelationship = many; many.inverseRelationship = one
            link.properties.append(one); person.properties.append(many)
        }
        endpoint(parent, "parent", "childLinks"); endpoint(parent, "child", "parentLinks")
        endpoint(partner, "first", "firstPartnerLinks"); endpoint(partner, "second", "secondPartnerLinks")
        model.entities = [person, parent, partner, state]; model.versionIdentifiers = ["KinPersonV1"]
        return model
    }()
    /// A supplied SQLite URL must live in a directory dedicated to this notebook.
    init(inMemory: Bool = false, storeURL: URL? = nil,
         protectedDataAvailable: @escaping @MainActor () -> Bool = { true },
         saveContext: @escaping @MainActor (NSManagedObjectContext) throws -> Void = { try $0.save() }) throws {
        self.inMemory = inMemory
        self.saveContext = saveContext
        self.protectedDataAvailable = protectedDataAvailable
        // Resolving the location does not create or read protected files.
        self.storeURL = inMemory ? nil : try storeURL ?? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
            .appendingPathComponent("Kin", isDirectory: true).appendingPathComponent("Kin.sqlite")
        context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = NSPersistentStoreCoordinator(managedObjectModel: Self.model)
        context.undoManager = nil
        if protectedDataAvailable() { try resume() }
    }

    /// Keep value snapshots (and SwiftUI editor identity), but release database handles.
    /// There are no unsaved context changes: editors own drafts until explicit Save.
    func suspend() {
        isReady = false
        do { try detach() }
        catch { recoveryError = "Your notebook couldn’t close. Unlock your iPhone and try again." }
    }

    func resume() throws {
        guard protectedDataAvailable() else { throw NotebookAccessError.locked }
        guard !isReady else { return }
        do {
            // Retry any incomplete detach before opening the same files again.
            try detach()
            if let storeURL, FileManager.default.fileExists(atPath: storeURL.path) {
                try inspectStoreWithoutChangingSource(storeURL)
            }
            if let storeURL {
                let directory = storeURL.deletingLastPathComponent()
                if !FileManager.default.fileExists(atPath: storeURL.path), FileManager.default.fileExists(atPath: directory.path),
                   try !FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty {
                    // An orphaned WAL or external-photo directory is evidence of an
                    // existing notebook, not permission to create an empty replacement.
                    throw KinError.invalidData
                }
                try NotebookProtection.prepare(directory: directory)
            }
            var options: [AnyHashable: Any] = [NSMigratePersistentStoresAutomaticallyOption: false,
                                             NSInferMappingModelAutomaticallyOption: false]
            #if os(iOS)
            options[NSPersistentStoreFileProtectionKey] = FileProtectionType.complete
            #endif
            try context.persistentStoreCoordinator!.addPersistentStore(
                ofType: inMemory ? NSInMemoryStoreType : NSSQLiteStoreType,
                configurationName: nil, at: storeURL, options: options)
            try protectFiles()
            isReady = true
            try reload()
            recoveryError = nil
        } catch {
            suspend()
            recoveryError = protectedDataAvailable() ? "Your notebook couldn’t reopen. Your data has not been reset. Try again." : nil
            throw protectedDataAvailable() ? error : NotebookAccessError.locked
        }
    }

    /// Core Data may create/change sidecars even for metadata-only read-only opens.
    /// Inspect a protected disposable copy, never the original notebook.
    private func inspectStoreWithoutChangingSource(_ url: URL) throws {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        try NotebookProtection.prepare(directory: scratch)
        let copy = scratch.appendingPathComponent("inspection.sqlite")
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: url.path + suffix)
            guard FileManager.default.fileExists(atPath: source.path) else { continue }
            let bytes = try Data(contentsOf: source)
            let target = URL(fileURLWithPath: copy.path + suffix)
            #if os(iOS)
            try bytes.write(to: target, options: [.atomic, .completeFileProtection])
            #else
            try bytes.write(to: target, options: .atomic)
            #endif
        }
        var inspectionOptions: [AnyHashable: Any] = [
            NSReadOnlyPersistentStoreOption: true,
            NSMigratePersistentStoresAutomaticallyOption: false,
            NSInferMappingModelAutomaticallyOption: false,
            // This disposable copy has one connection. Request exclusive locking
            // so SQLite can use an in-memory WAL index without a shared-memory file.
            NSSQLitePragmasOption: ["locking_mode": "EXCLUSIVE"]
        ]
        #if os(iOS)
        inspectionOptions[NSPersistentStoreFileProtectionKey] = FileProtectionType.complete
        #endif
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: Self.model)
        let inspectionContext = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        inspectionContext.persistentStoreCoordinator = coordinator
        let inspectionStore: NSPersistentStore
        do {
            // Adding the read-only store checks model compatibility itself. A
            // separate metadata-only open can create sidecars with default protection.
            inspectionStore = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: copy,
                options: inspectionOptions)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSPersistentStoreIncompatibleVersionHashError {
            throw KinError.incompatibleStore
        }
        defer { inspectionContext.reset(); try? coordinator.remove(inspectionStore) }
        guard Self.model.isConfiguration(withName: nil, compatibleWithStoreMetadata: coordinator.metadata(for: inspectionStore)) else {
            throw KinError.incompatibleStore
        }
        try NotebookProtection.prepare(directory: scratch)
        // Validate payloads and graph before touching the real store. External
        // photo bytes stay in their original protected support directory and
        // are not needed for structural compatibility inspection.
        _ = try readSnapshot(from: inspectionContext, includePhotos: false)
    }

    private func detach() throws {
        context.reset()
        if let coordinator = context.persistentStoreCoordinator {
            for store in coordinator.persistentStores { try coordinator.remove(store) }
        }
    }

    private func requireAccess() throws {
        guard protectedDataAvailable() else { suspend(); throw NotebookAccessError.locked }
        guard isReady else { throw NotebookAccessError.reopenRequired }
    }

    private func protectFiles() throws {
        if let storeURL { try NotebookProtection.prepare(directory: storeURL.deletingLastPathComponent()) }
    }

    private func recoverAfterFailure(_ error: Error) -> Error {
        context.rollback()
        if inMemory && protectedDataAvailable() { return error }
        // A save can commit before a later read fails. Never replay it automatically.
        // Reopen and reload the committed state before the user chooses to retry.
        suspend()
        recoveryError = protectedDataAvailable() ? "Kin couldn’t finish that change. Open your notebook again to check what was saved, then try again." : nil
        return protectedDataAvailable() ? error : NotebookAccessError.locked
    }

    var isClosed: Bool { context.persistentStoreCoordinator?.persistentStores.isEmpty ?? true }
    /// Explicit teardown for temporary SQLite stores; callers remove files only afterward.
    func close() throws {
        isReady = false
        try detach()
        people = []; parentLinks = []; partnerLinks = []; petsByPerson = [:]; kinship = KinshipGraph()
        names = PersonNames()
    }

    func reload() throws {
        try requireAccess()
        let snapshot = try readSnapshot(from: context)
        people = snapshot.people; parentLinks = snapshot.parents; partnerLinks = snapshot.partners
        let ids = Set(people.map(\.id))
        var indexed = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0.pets) })
        for host in people.sorted(by: { $0.reference < $1.reference }) {
            for pet in host.pets {
                for member in Set(pet.sharedWith ?? []) where member != host.id && ids.contains(member) {
                    indexed[member, default: []].append(pet)
                }
            }
        }
        petsByPerson = indexed
        kinship = KinshipGraph(people: people, parentLinks: parentLinks, partnerLinks: partnerLinks)
        refreshNames()
    }

    func refreshNames(on today: Date = Date()) {
        names = PersonNames(people: people, parentLinks: parentLinks, today: today)
    }

    private func readSnapshot(from readContext: NSManagedObjectContext, includePhotos: Bool = true) throws
        -> (people: [Person], parents: [ParentLink], partners: [PartnerLink]) {
        func records(_ entity: String) throws -> [NSManagedObject] {
            try readContext.fetch(NSFetchRequest<NSManagedObject>(entityName: entity))
        }
        let personRecords = try records("PersonRecord")
        let decoded = try personRecords.map { object -> Person in
            var person: Person = try decode(object)
            // Resolve legacy visibility in memory without rewriting any records on open.
            person.isListed = person.isListed
            guard object.value(forKey: "id") as? UUID == person.id, person.reference > 0, person.revision > 0, person.revision < Int.max,
                  ["Person", "Parent", "Child", "Partner"].contains(person.unnamedRole), person.birthday.isStructurallyValid else { throw KinError.invalidData }
            guard person.hasValidPets else { throw KinError.invalidData }
            person.photo = includePhotos ? object.value(forKey: "photo") as? Data : nil
            return person
        }
        let parents: [ParentLink] = try records("ParentLinkRecord").map { object in
            let link: ParentLink = try decode(object)
            guard object.value(forKey: "id") as? UUID == link.id, endpointID(object, "parent") == link.parentID, endpointID(object, "child") == link.childID else { throw KinError.invalidData }
            return link
        }
        let partners: [PartnerLink] = try records("PartnerLinkRecord").map { object in
            let link: PartnerLink = try decode(object)
            guard object.value(forKey: "id") as? UUID == link.id, endpointID(object, "first") == link.firstID, endpointID(object, "second") == link.secondID else { throw KinError.invalidData }
            return link
        }
        let states = try records("NotebookState")
        guard states.count <= 1, decoded.isEmpty || states.count == 1 else { throw KinError.invalidData }
        if let state = states.first {
            let next: Int = try decode(state)
            guard state.value(forKey: "id") as? UUID == Self.stateID,
                  next > (decoded.map(\.reference).max() ?? 0), next < Int.max else { throw KinError.invalidData }
        }
        let ids = Set(decoded.map(\.id))
        guard ids.count == decoded.count, Set(decoded.map(\.reference)).count == decoded.count,
              decoded.filter(\.isSelf).count <= 1 else { throw KinError.invalidData }
        guard Set(decoded.flatMap(\.pets).map(\.id)).count == decoded.reduce(0, { $0 + $1.pets.count }) else {
            throw KinError.invalidData
        }
        for link in parents {
            guard ids.contains(link.parentID), ids.contains(link.childID) else { throw KinError.invalidData }
            try validateParent(link, against: parents.filter { $0.id != link.id })
        }
        for link in partners {
            guard ids.contains(link.firstID), ids.contains(link.secondID) else { throw KinError.invalidData }
            try validatePartner(link, against: partners.filter { $0.id != link.id })
        }
        return (decoded, parents, partners)
    }
    func person(_ id: UUID) throws -> Person {
        try requireAccess()
        guard let value = people.first(where: { $0.id == id }) else { throw KinError.missingPerson }
        return value
    }
    /// Creation and optional linking commit together, preventing inaccessible partial records.
    func savePerson(_ draft: Person, today: Date = Date(), calendar: Calendar = .current,
                    confirmPhotoRemoval: Bool = false, relationship: NewRelationship? = nil) throws {
        try requireAccess()
        var value = draft
        func clean(_ text: String?) throws -> String? {
            let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard text.count <= 200 else { throw KinError.invalidName }
            return text.isEmpty ? nil : text
        }
        value.firstName = try clean(value.firstName); value.lastName = try clean(value.lastName)
        value.allergies = value.recordedAllergies
        let old = people.first { $0.id == draft.id }
        // Export bookkeeping is independent of the person editor.
        value.contactExportLink = old?.contactExportLink
        value.pets = old?.pets ?? []
        value.isSelf = old?.isSelf ?? false
        value.isListed = draft.indexInclusion ?? old?.isListed ?? draft.isListed
        guard old != nil || draft.revision == 0 else { throw KinError.missingPerson }
        if let old {
            if old.revision != draft.revision {
                var retry = value
                retry.revision = old.revision; retry.reference = old.reference; retry.unnamedRole = old.unnamedRole
                // An explicit retry after a post-commit failure is idempotent.
                // Different newer edits are never overwritten by an old draft.
                guard retry == old else { throw KinError.staleEdit }
                if let relationship {
                    switch relationship {
                    case .parent(let id, let kind):
                        guard parentLinks.contains(where: { $0.parentID == draft.id && $0.childID == id && $0.parentage == kind }) else { throw KinError.staleEdit }
                    case .child(let id, let kind, let otherID):
                        guard parentLinks.contains(where: { $0.parentID == id && $0.childID == draft.id && $0.parentage == kind }) else { throw KinError.staleEdit }
                        if let otherID {
                            guard parentLinks.contains(where: { $0.parentID == otherID && $0.childID == draft.id && $0.parentage == .unspecified }) else { throw KinError.staleEdit }
                        }
                    case .partner(let id, let status):
                        guard partnerLinks.contains(where: { Set([$0.firstID, $0.secondID]) == Set([id, draft.id]) && $0.status == status }) else { throw KinError.staleEdit }
                    }
                }
                return
            }
            value.reference = old.reference; value.unnamedRole = old.unnamedRole
        }
        let rules = AgeRules(calendar: calendar)
        try rules.validate(value.birthday, on: today)
        if !rules.allowsPhoto(value.birthday, on: today) {
            if old?.photo != nil && old?.birthday != value.birthday {
                guard confirmPhotoRemoval else { throw KinError.photoRemovalRequired }
                value.photo = nil
            }
            guard value.photo == nil else { throw KinError.photoNotAllowed }
        }
        var parents: [ParentLink] = [], partner: PartnerLink?
        if let relationship {
            switch relationship {
            case .parent(let id, let kind):
                _ = try person(id)
                parents = [ParentLink(parentID: value.id, childID: id, parentage: kind)]
            case .child(let id, let kind, let otherID):
                _ = try person(id)
                parents = [ParentLink(parentID: id, childID: value.id, parentage: kind)]
                if let otherID {
                    _ = try person(otherID)
                    parents.append(ParentLink(parentID: otherID, childID: value.id))
                }
            case .partner(let id, let status):
                _ = try person(id); partner = PartnerLink(firstID: id, secondID: value.id, status: status)
                try validatePartner(partner!, against: partnerLinks)
            }
        }
        try validateNewParents(parents)
        try transaction {
            if old == nil {
                let state = try records("NotebookState").first ?? NSEntityDescription.insertNewObject(forEntityName: "NotebookState", into: context)
                let next: Int = state.isInserted ? 1 : try decode(state)
                value.reference = next
                value.unnamedRole = if case .parent = relationship { "Parent" } else if case .child = relationship { "Child" } else if case .partner = relationship { "Partner" } else { "Person" }
                try encode(next + 1, id: Self.stateID, into: state)
            }
            value.revision += 1
            let object = try record(value.id, "PersonRecord") ?? NSEntityDescription.insertNewObject(forEntityName: "PersonRecord", into: context)
            var header = value; header.photo = nil
            try encode(header, id: value.id, into: object); object.setValue(value.photo, forKey: "photo")
            for parent in parents { try writeParent(parent) }
            if let partner { try writePartner(partner) }
            try extendFamilyPetSharing(parents: parents, partners: [partner].compactMap { $0 })
        }
    }
    /// Only export bookkeeping changes. Preserve every profile field, photo,
    /// relationship and revision; refuse to attach the same contact twice.
    func recordContactExport(_ link: ContactExportLink, for id: UUID, replacing expected: ContactExportLink?) throws {
        var person = try self.person(id)
        guard person.contactExportLink == expected else { throw KinError.staleEdit }
        if case .linked = link, people.contains(where: { $0.id != id && $0.contactExportLink == link }) {
            throw ContactExportError.alreadyLinked
        }
        person.contactExportLink = link
        person.photo = nil
        guard let object = try record(id, "PersonRecord") else { throw KinError.missingPerson }
        try transaction { try encode(person, id: id, into: object) }
    }

    /// The pet is stored once, on one member's Person record. All other
    /// members resolve the same value and use it as their stale-edit token.
    func pets(on personID: UUID) -> [Pet] { petsByPerson[personID] ?? [] }

    func petMemberIDs(for petID: UUID) -> Set<UUID> {
        guard let record = hostedPet(petID) else { return [] }
        return activeMembers(of: record.pet, host: record.host.id)
    }

    private func hostedPet(_ id: UUID) -> (host: Person, pet: Pet)? {
        for host in people {
            if let pet = host.pets.first(where: { $0.id == id }) { return (host, pet) }
        }
        return nil
    }

    private func activeMembers(of pet: Pet, host: UUID) -> Set<UUID> {
        let saved = Set(people.map(\.id))
        return Set(pet.sharedWith ?? []).union([host]).intersection(saved)
    }

    private func sharing(_ pet: Pet, members: Set<UUID>, host: UUID) -> Pet {
        var value = pet
        let peers = members.subtracting([host]).sorted { $0.uuidString < $1.uuidString }
        value.sharedWith = peers.isEmpty ? nil : peers
        return value
    }

    func savePet(_ draft: Pet, on personID: UUID, replacing original: Pet? = nil,
                 members requested: Set<UUID>? = nil,
                 today: Date = Date(), timeZone: TimeZone = .current) throws {
        _ = try person(personID)
        let input = try draft.validated(today: CivilDate(today, timeZone: timeZone))
        guard original == nil || original?.id == input.id else { throw PetError.staleEdit }
        let current = hostedPet(input.id)
        let currentMembers = current.map { activeMembers(of: $0.pet, host: $0.host.id) } ?? []
        let members = requested ?? (current == nil ? [personID] : currentMembers)
        guard !members.isEmpty, members.isSubset(of: Set(people.map(\.id))) else { throw PetError.invalidSharing }

        if let current {
            let replay = sharing(input, members: members, host: current.host.id)
            if currentMembers.contains(personID), currentMembers == members, current.pet == replay { return }
            guard currentMembers.contains(personID), current.pet == original else { throw PetError.staleEdit }
        } else {
            guard original == nil else { throw PetError.staleEdit }
        }
        try persistPet(input, members: members, presenting: personID, current: current)
    }

    private func persistPet(_ input: Pet, members: Set<UUID>, presenting personID: UUID,
                            current: (host: Person, pet: Pet)?) throws {
        let preferred = current.flatMap { members.contains($0.host.id) ? $0.host.id : nil }
            ?? (members.contains(personID) ? personID : nil)
        guard let hostID = preferred ?? people.first(where: { members.contains($0.id) })?.id
        else { throw PetError.invalidSharing }
        let value = sharing(input, members: members, host: hostID)
        var host = try person(hostID)
        if let index = host.pets.firstIndex(where: { $0.id == input.id }) { host.pets[index] = value }
        else { host.pets.append(value) }

        try transaction {
            if var previous = current?.host, previous.id != hostID {
                previous.pets.removeAll { $0.id == input.id }
                try writePersonHeader(previous)
            }
            try writePersonHeader(host)
        }
    }

    /// Removing a shared pet from one profile leaves its other copies of the
    /// link intact. Deleting everywhere is explicitly separate.
    func removePet(_ original: Pet, from personID: UUID, everywhere: Bool = false) throws {
        _ = try person(personID)
        guard let current = hostedPet(original.id) else { return }
        let members = activeMembers(of: current.pet, host: current.host.id)
        guard members.contains(personID) else { return }
        guard current.pet == original else { throw PetError.staleEdit }
        let remaining = everywhere ? [] : members.subtracting([personID])
        if remaining.isEmpty {
            var host = current.host
            host.pets.removeAll { $0.id == original.id }
            try transaction { try writePersonHeader(host) }
        } else {
            try persistPet(original, members: remaining, presenting: personID, current: current)
        }
    }

    /// Commit only the saved allergy note. Other fields may be unsaved in the
    /// open editor and must not be included in this destructive action.
    func clearAllergies(for personID: UUID, expectedRevision: Int) throws -> Int {
        var saved = try person(personID)
        guard saved.revision == expectedRevision else { throw KinError.staleEdit }
        guard saved.allergies != nil else { return saved.revision }
        saved.allergies = nil
        try transaction { try writePersonHeader(saved) }
        return saved.revision + 1
    }

    /// Remove only the saved photo, without committing fields in the editor draft.
    func removePhoto(for personID: UUID, expectedRevision: Int) throws -> Int {
        let saved = try person(personID)
        guard saved.revision == expectedRevision else { throw KinError.staleEdit }
        guard saved.photo != nil else { return saved.revision }
        try transaction { try writePersonHeader(saved, clearingPhoto: true) }
        return saved.revision + 1
    }

    /// Marks one saved person as the user, or no one. Only this flag changes;
    /// every other field, photo and relationship is preserved.
    func setSelf(_ id: UUID?) throws {
        if let id { _ = try person(id) } else { try requireAccess() }
        let changed = people.filter { $0.isSelf != ($0.id == id) }
        guard !changed.isEmpty else { return }
        try transaction {
            for var person in changed {
                person.isSelf = person.id == id
                try writePersonHeader(person)
            }
        }
    }

    private func writePersonHeader(_ profile: Person, clearingPhoto: Bool = false) throws {
        guard let object = try record(profile.id, "PersonRecord") else { throw KinError.missingPerson }
        guard profile.revision < Int.max - 1 else { throw KinError.invalidData }
        var header = profile
        header.revision += 1
        header.photo = nil
        try encode(header, id: profile.id, into: object)
        // Leave the external photo unchanged unless it was explicitly removed.
        if clearingPhoto { object.setValue(nil, forKey: "photo") }
    }

    private static let stateID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
    private func validateNewParents(_ proposed: [ParentLink]) throws {
        var graph = parentLinks
        for link in proposed {
            guard !graph.contains(where: { $0.id == link.id }) else { throw KinError.invalidLink }
            try validateParent(link, against: graph)
            graph.append(link)
        }
    }

    /// Review retains edge identities. An existing other-parent edge keeps its original type.
    func addChild(_ primary: ParentLink, other: ParentLink?) throws {
        let reviewed = [primary, other].compactMap { $0 }
        guard other == nil || (other?.childID == primary.childID && other?.parentID != primary.parentID)
        else { throw KinError.invalidLink }
        for link in reviewed {
            _ = try person(link.parentID)
            _ = try person(link.childID)
        }
        let additions = reviewed.filter { !parentLinks.contains($0) }
        try validateNewParents(additions)
        guard !additions.isEmpty else { return }
        try transaction {
            for link in additions { try writeParent(link) }
            try extendFamilyPetSharing(parents: additions)
        }
    }

    func saveParentLink(_ link: ParentLink) throws {
        _ = try person(link.parentID); _ = try person(link.childID)
        try validateParent(link, against: parentLinks.filter { $0.id != link.id })
        try transaction {
            try writeParent(link)
            try extendFamilyPetSharing(parents: [link])
        }
    }
    func savePartnerLink(_ link: PartnerLink) throws {
        _ = try person(link.firstID); _ = try person(link.secondID)
        try validatePartner(link, against: partnerLinks.filter { $0.id != link.id })
        try transaction {
            try writePartner(link)
            try extendFamilyPetSharing(partners: [link])
        }
    }

    /// Expand only existing family pets of the direct person being linked.
    /// Membership stays explicit; unlinking or changing parent type does not
    /// remove or recreate shares, and this never walks across more links.
    /// Call within the same transaction that adds the relationship.
    private func extendFamilyPetSharing(parents: [ParentLink] = [], partners: [PartnerLink] = []) throws {
        var additions: [UUID: Set<UUID>] = [:]
        for link in parents where !parentLinks.contains(where: {
            $0.parentID == link.parentID && $0.childID == link.childID
        }) {
            additions[link.childID, default: []].insert(link.parentID)
        }
        for link in partners where link.status == .current {
            let endpoints: Set<UUID> = [link.firstID, link.secondID]
            guard !partnerLinks.contains(where: {
                $0.status == .current && Set([$0.firstID, $0.secondID]) == endpoints
            }) else { continue }
            additions[link.firstID, default: []].insert(link.secondID)
            additions[link.secondID, default: []].insert(link.firstID)
        }
        guard !additions.isEmpty else { return }
        let existingIDs = Set(people.map(\.id))
        for snapshot in people where !snapshot.pets.isEmpty {
            var updated = snapshot.pets
            for index in updated.indices where updated[index].isFamilyPet {
                let pet = updated[index]
                let members = Set(pet.sharedWith ?? []).union([snapshot.id]).intersection(existingIDs)
                var expanded = members
                for member in members { expanded.formUnion(additions[member] ?? []) }
                if expanded != members {
                    updated[index] = sharing(pet, members: expanded, host: snapshot.id)
                }
            }
            guard updated != snapshot.pets else { continue }
            // The same transaction can also update the host's person fields.
            // Read its current header so a membership edit cannot overwrite it.
            guard let object = try record(snapshot.id, "PersonRecord") else { throw KinError.missingPerson }
            var host: Person = try decode(object)
            host.pets = updated
            try writePersonHeader(host)
        }
    }

    private func validateParent(_ link: ParentLink, against links: [ParentLink]) throws {
        guard link.parentID != link.childID, !links.contains(where: { $0.parentID == link.parentID && $0.childID == link.childID }) else { throw KinError.invalidLink }
        if let order = link.childOrder {
            guard order > 0, !links.contains(where: { $0.parentID == link.parentID && $0.childOrder == order })
            else { throw KinError.invalidChildOrder }
        }
        var pending = [link.childID], visited: Set<UUID> = []
        while let id = pending.popLast() {
            if id == link.parentID { throw KinError.cycle }
            if visited.insert(id).inserted { pending += links.filter { $0.parentID == id }.map(\.childID) }
        }
    }
    private func validatePartner(_ link: PartnerLink, against links: [PartnerLink]) throws {
        guard link.firstID != link.secondID, !links.contains(where: { Set([$0.firstID, $0.secondID]) == Set([link.firstID, link.secondID]) }) else { throw KinError.invalidLink }
    }
    func unlinkParent(_ id: UUID) throws { try deleteRecord(id, "ParentLinkRecord") }
    func unlinkPartner(_ id: UUID) throws { try deleteRecord(id, "PartnerLinkRecord") }
    func deletePerson(_ id: UUID) throws {
        let departing = try person(id)
        guard let object = try record(id, "PersonRecord") else { throw KinError.missingPerson }
        var changed: [UUID: Person] = [:]
        for person in people where person.id != id {
            var host = person
            for index in host.pets.indices where host.pets[index].sharedWith?.contains(id) == true {
                let pet = host.pets[index]
                host.pets[index] = sharing(pet, members: activeMembers(of: pet, host: host.id).subtracting([id]), host: host.id)
            }
            if host.pets != person.pets { changed[host.id] = host }
        }
        for pet in departing.pets {
            let remaining = activeMembers(of: pet, host: id).subtracting([id])
            guard let recipient = people.first(where: { remaining.contains($0.id) }) else { continue }
            var host = changed[recipient.id] ?? recipient
            host.pets.append(sharing(pet, members: remaining, host: host.id))
            changed[host.id] = host
        }
        try transaction {
            for host in changed.values { try writePersonHeader(host) }
            context.delete(object)
        }
    }
    /// Delete records through Core Data so relationships and managed photo blobs
    /// participate in the same transaction. Keep notebook state and unrelated settings.
    func deleteAllPeople() throws {
        try requireAccess()
        let people = try records("PersonRecord")
        guard !people.isEmpty else { return }
        try transaction {
            for person in people { context.delete(person) }
        }
    }
    private func deleteRecord(_ id: UUID, _ entity: String) throws {
        guard let object = try record(id, entity) else { throw KinError.missingPerson }
        try transaction { context.delete(object) }
    }
    func entityCount(_ entity: String) throws -> Int {
        try requireAccess(); return try context.count(for: NSFetchRequest<NSFetchRequestResult>(entityName: entity))
    }
    private func transaction(_ changes: () throws -> Void) throws {
        try requireAccess()
        do { try changes(); try requireAccess(); try saveContext(context); try protectFiles(); try reload() }
        catch { throw recoverAfterFailure(error) }
    }
    private func writeParent(_ link: ParentLink) throws {
        let object = try record(link.id, "ParentLinkRecord") ?? NSEntityDescription.insertNewObject(forEntityName: "ParentLinkRecord", into: context)
        try encode(link, id: link.id, into: object)
        object.setValue(try record(link.parentID, "PersonRecord"), forKey: "parent")
        object.setValue(try record(link.childID, "PersonRecord"), forKey: "child")
    }
    private func writePartner(_ link: PartnerLink) throws {
        let object = try record(link.id, "PartnerLinkRecord") ?? NSEntityDescription.insertNewObject(forEntityName: "PartnerLinkRecord", into: context)
        try encode(link, id: link.id, into: object)
        object.setValue(try record(link.firstID, "PersonRecord"), forKey: "first")
        object.setValue(try record(link.secondID, "PersonRecord"), forKey: "second")
    }
    private func endpointID(_ object: NSManagedObject, _ key: String) -> UUID? { (object.value(forKey: key) as? NSManagedObject)?.value(forKey: "id") as? UUID }
    private func records(_ entity: String) throws -> [NSManagedObject] { try context.fetch(NSFetchRequest<NSManagedObject>(entityName: entity)) }
    private func record(_ id: UUID, _ entity: String) throws -> NSManagedObject? {
        try requireAccess()
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = NSPredicate(format: "id == %@", id as NSUUID); request.fetchLimit = 1
        return try context.fetch(request).first
    }
    private func encode<T: Encodable>(_ value: T, id: UUID, into object: NSManagedObject) throws {
        object.setValue(id, forKey: "id"); object.setValue(try encoder.encode(value), forKey: "payload")
    }
    private func decode<T: Decodable>(_ object: NSManagedObject) throws -> T {
        guard let data = object.value(forKey: "payload") as? Data else { throw KinError.invalidData }
        return try decoder.decode(T.self, from: data)
    }
}

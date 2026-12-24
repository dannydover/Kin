import SwiftUI

enum PetEditorRoute: Identifiable {
    case add
    case edit(Pet)

    var id: String {
        switch self {
        case .add: "new-pet"
        case .edit(let pet): pet.id.uuidString
        }
    }

    var pet: Pet? {
        if case .edit(let pet) = self { return pet }
        return nil
    }
}

struct PetProfileSection: View {
    let store: KinStore
    let personID: UUID
    let edit: (PetEditorRoute) -> Void
    var body: some View {
        Section {
            ForEach(store.pets(on: personID)) { pet in
                Button { edit(.edit(pet)) } label: {
                    HStack(spacing: 8) {
                        PetSummary(pet: pet, shared: store.petMemberIDs(for: pet.id).count > 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ProfileRowEditGlyph().accessibilityHidden(true)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens this pet’s editor.")
                .accessibilityIdentifier("pet-profile-row-\(pet.id.uuidString)")
                .padding(.vertical, 3)
                .listRowInsets(.horizontal, KinSpacing.l)
            }
            RelationshipProfileAction(title: "Add pet", systemImage: "plus") { edit(.add) }
                .accessibilityIdentifier("add-pet")
        } header: {
            KinSectionHeading(text: "Pets")
        }
    }
}

private struct PetSummary: View {
    let pet: Pet
    let shared: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var badgeAndDetails: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 7))
            : AnyLayout(HStackLayout(alignment: .center, spacing: KinSpacing.m))
    }

    var body: some View {
        badgeAndDetails {
            PetBadge(preset: pet.species.preset)
                .frame(minWidth: KinSize.profileColumn)
            VStack(alignment: .leading, spacing: 4) {
                KinTitle(text: pet.name, size: KinTitleSize.compact)
                Text(pet.species.title).font(.subheadline).foregroundStyle(KinTheme.secondary)
                if shared {
                    Text("Shared pet").font(.caption).foregroundStyle(KinTheme.secondary)
                }
                if let gender = pet.gender, gender != .unknown {
                    Text(gender.title).font(.subheadline).foregroundStyle(KinTheme.secondary)
                }
                switch pet.age {
                case .unknown:
                    EmptyView()
                case .exact(let birthday):
                    Text("Birthday: \(birthday.formatted())").font(.subheadline)
                case .estimated(let lifeStage):
                    Text("Estimated age: \(lifeStage.title)").font(.subheadline)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
    }
}

struct PetEditor: View {
    let store: KinStore
    let personID: UUID
    let original: Pet?
    @State private var draft: Pet
    @State private var genderDefault: DraftGenderDefault
    @State private var speciesKind: PetSpeciesPreset?
    @State private var customSpecies: String
    @State private var memberIDs: Set<UUID>
    @State private var followsFamilyLinks: Bool?
    @State private var membershipChosen = false
    @State private var deleteEverywhere = false
    @State private var showBirthday = false
    @State private var suggestedBirthday = Date()
    @State private var deleting = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    init(store: KinStore, personID: UUID, original: Pet?) {
        self.store = store
        self.personID = personID
        self.original = original
        let value = original ?? Pet(name: "", species: .dog)
        _draft = State(initialValue: value)
        _memberIDs = State(initialValue: original.map { store.petMemberIDs(for: $0.id) } ?? [personID])
        _followsFamilyLinks = State(initialValue: original?.followsFamilyLinks)
        _genderDefault = State(initialValue: DraftGenderDefault(value: value.gender ?? .unknown, isNew: original == nil))
        _speciesKind = State(initialValue: original?.species.preset)
        if let original, case .other(let text) = original.species, original.species.preset == .other {
            _customSpecies = State(initialValue: text)
        } else {
            _customSpecies = State(initialValue: "")
        }
    }

    private var species: PetSpecies? {
        speciesKind?.species(customName: customSpecies, preserving: original?.species)
    }

    private var value: Pet? {
        guard let species else { return nil }
        var value = draft
        value.species = species
        value.followsFamilyLinks = followsFamilyLinks
        value.gender = genderDefault.value == .unknown ? nil : genderDefault.value
        return value
    }

    private var today: CivilDate { CivilDate(Date(), timeZone: .current) }

    var body: some View {
        Form {
            Group {
                Section {
                    TextField("Pet name", text: Binding(get: { draft.name }, set: { name in
                        draft.name = name
                        genderDefault.nameChanged(name, lookup: PetNameAssociations.gender)
                    })).accessibilityIdentifier("pet-name")
                    GenderChoice(value: genderDefault.value, accessibilityID: "pet-gender-choice", showsIndicator: true) {
                        genderDefault.choose($0)
                    }
                    Picker("Species", selection: $speciesKind) {
                        Text("Choose species").tag(nil as PetSpeciesPreset?)
                        ForEach(PetSpeciesPreset.allCases) { kind in Text(kind.rawValue).tag(Optional(kind)) }
                    }
                    .accessibilityIdentifier("pet-species")
                    if speciesKind == .other {
                        TextField("Species name", text: $customSpecies).accessibilityIdentifier("pet-species-name")
                    }
                    ownership
                } header: {
                    KinSectionHeading(text: "Pet details")
                } footer: {
                    if original == nil { Text("Gender is optional. You can change the suggestion based on the pet’s name.") }
                }
                Section {
                    Menu {
                        Button("Unknown") { draft.age = .unknown }
                        Button("Exact birthday", action: openBirthday)
                        if let stages = species?.estimatedStages, !stages.isEmpty {
                            Section("Estimated age") {
                                ForEach(stages) { stage in
                                    Button(stage.title) { draft.age = .estimated(stage) }
                                }
                            }
                        }
                    } label: {
                        LabeledContent("Age information", value: ageDescription)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityLabel("Age information")
                    .accessibilityValue(ageDescription)
                    .accessibilityIdentifier("pet-age-information")
                    .disabled(species == nil)

                    if case .exact(let birthday) = draft.age {
                        Button(action: openBirthday) {
                            LabeledContent("Birthday", value: birthday.formatted())
                                .fixedSize(horizontal: false, vertical: true)
                        }.accessibilityIdentifier("pet-birthday")
                    }
                } header: {
                    KinSectionHeading(text: "Age")
                }
            }.listRowBackground(KinTheme.editableFormRow)
            if original != nil {
                Section {
                    KinFormAction(title: removeActionTitle, role: .destructive) {
                        deleteEverywhere = false
                        deleting = true
                    }
                    .accessibilityIdentifier("remove-pet")
                    .listRowSeparator(.hidden)
                    if isShared {
                        KinFormAction(title: "Delete pet for everyone", role: .destructive) {
                            deleteEverywhere = true
                            deleting = true
                        }
                        .listRowSeparator(.hidden)
                    }
                } footer: {
                    Text(isShared ? sharedRemoveExplanation : "Removes this pet without changing the person’s other details.")
                        .foregroundStyle(KinTheme.helperText)
                }
            }
        }
        .kinForm()
        .kinNavigationTitle(original == nil ? "Add pet" : "Edit pet")
        .toolbar {
            SheetEditActions(cancel: { dismiss() }, confirm: save,
                             confirmDisabled: memberIDs.isEmpty || (try? value?.validated(today: today)) == nil)
        }
        .onChange(of: speciesKind) {
            if original == nil && !membershipChosen {
                let familyDefault = speciesKind?.suggestsFamilySharing == true && families.count <= 1
                followsFamilyLinks = familyDefault
                memberIDs = familyDefault ? (families.first?.members ?? [personID]) : [personID]
            }
            if case .estimated(let stage) = draft.age, species?.estimatedStages.contains(stage) != true {
                draft.age = .unknown
            }
        }
        .sheet(isPresented: $showBirthday) {
            NavigationStack {
                DatePicker("Birthday", selection: $suggestedBirthday, in: ...today.pickerDate, displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .environment(\.calendar, CivilDate.pickerCalendar)
                    .environment(\.timeZone, CivilDate.pickerCalendar.timeZone)
                    .accessibilityLabel("Birthday")
                    .accessibilityIdentifier("pet-birthday-picker")
                    .kinBirthdayWheel()
                    .toolbar {
                        SheetEditActions(cancel: { showBirthday = false }, confirmTitle: "Done", confirm: {
                            draft.age = .exact(CivilDate(suggestedBirthday, timeZone: CivilDate.pickerCalendar.timeZone))
                            showBirthday = false
                        })
                    }
            }.notebookAvailability(store)
        }
        .alert("Remove \(original?.name ?? "this pet")?", isPresented: $deleting) {
            Button(deleteEverywhere ? "Delete for everyone" : removeActionTitle,
                   role: .destructive, action: remove).kinDestructiveText()
                .accessibilityIdentifier("confirm-remove-pet")
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(deleteEverywhere ? "This deletes the pet for everyone who shares it." :
                 isShared ? sharedRemoveExplanation : "This removes the pet without changing the person’s other details.")
        }
        .kinError($error)
        .notebookAvailability(store)
    }

    private var isShared: Bool {
        original.map { store.petMemberIDs(for: $0.id).count > 1 } ?? false
    }
    private var removeActionTitle: String { isShared ? "Remove from this person only" : "Remove pet" }
    private var sharedRemoveExplanation: String {
        "The pet stays with everyone else who shares it."
    }
    private var families: [PetFamilyCandidate] { store.petFamilies(for: personID) }
    private var sharingChoices: [Person] { store.petSharingChoices(for: personID, families: families) }
    private var ownerName: String {
        store.people.first(where: { $0.id == personID }).map { store.names.displayName(for: $0) } ?? "This person"
    }
    private var members: [Person] { store.people.filter { memberIDs.contains($0.id) } }
    private var membershipLabel: String {
        if memberIDs == [personID] { return followsFamilyLinks == true ? "Family" : ownerName }
        if let family = families.first(where: { $0.members == memberIDs }) { return family.title }
        return members.count == 1 ? store.names.displayName(for: members[0]) : "Shared"
    }

    @ViewBuilder private var ownership: some View {
        let choices = sharingChoices
        let pendingFamilyChoice = families.isEmpty && (speciesKind?.suggestsFamilySharing == true || followsFamilyLinks == true)
        if choices.count > 1 || memberIDs != [personID] || pendingFamilyChoice {
            Menu {
                Button { chooseMembers([personID], family: false) } label: {
                    Label(ownerName, systemImage: memberIDs == [personID] && followsFamilyLinks != true ? "checkmark" : "person")
                }
                if pendingFamilyChoice {
                    Button { chooseMembers([personID], family: true) } label: {
                        Label("Family", systemImage: followsFamilyLinks == true ? "checkmark" : "person.2")
                    }
                }
                ForEach(families) { family in
                    Button { chooseMembers(family.members, family: true) } label: {
                        Label(family.title, systemImage: memberIDs == family.members ? "checkmark" : "person.2")
                    }
                }
            } label: {
                LabeledContent("Belongs to", value: membershipLabel)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityLabel("Belongs to")
            .accessibilityValue(membershipLabel)
            .accessibilityIdentifier("pet-belongs-to")
            if memberIDs == [personID] && followsFamilyLinks == true {
                Text("New parents or current partners will share this pet when linked.")
                    .font(.footnote).foregroundStyle(KinTheme.secondary)
            }
            if memberIDs != [personID] {
                Text(members.map { store.names.displayName(for: $0) }.joined(separator: ", "))
                    .font(.footnote).foregroundStyle(KinTheme.secondary)
                    .accessibilityIdentifier("pet-sharing-members")
                if original != nil && memberIDs.count > 1 {
                    Text("Changes to the pet’s details appear for everyone listed here.")
                        .font(.footnote).foregroundStyle(KinTheme.secondary)
                }
            }
            if choices.count > 1 {
                NavigationLink("Edit who shares this pet") {
                    PetSharingPeople(people: choices, names: store.names, selection: Binding(
                        get: { memberIDs }, set: { chooseMembers($0) }))
                }.accessibilityIdentifier("pet-edit-sharing")
            }
        }
    }

    private func chooseMembers(_ selection: Set<UUID>, family: Bool? = nil) {
        membershipChosen = true
        memberIDs = selection
        followsFamilyLinks = family ?? (selection.count > 1)
    }

    private var ageDescription: String {
        switch draft.age {
        case .unknown: "Unknown"
        case .exact: "Exact birthday"
        case .estimated(let stage): "Estimated: \(stage.title)"
        }
    }

    private func openBirthday() {
        if case .exact(let birthday) = draft.age { suggestedBirthday = min(birthday, today).pickerDate }
        else { suggestedBirthday = today.pickerDate }
        showBirthday = true
    }

    private func save() {
        guard let value else { return }
        do {
            try store.savePet(value, on: personID, replacing: original, members: memberIDs)
            dismiss()
        } catch {
            self.error = (error as? PetError)?.errorDescription ?? UserFacingError.message(error)
        }
    }

    private func remove() {
        guard let original else { return }
        do {
            try store.removePet(original, from: personID, everywhere: deleteEverywhere)
            dismiss()
        } catch {
            self.error = (error as? PetError)?.errorDescription ?? UserFacingError.message(error)
        }
    }
}


private struct PetSharingPeople: View {
    let people: [Person]
    let names: PersonNames
    @Binding var selection: Set<UUID>

    var body: some View {
        Form {
            Section {
                ForEach(people) { person in
                    Toggle(isOn: Binding(get: { selection.contains(person.id) }, set: { selected in
                        var next = selection
                        if selected { next.insert(person.id) }
                        else if next.count > 1 { next.remove(person.id) }
                        selection = next
                    })) {
                        KinTitle(text: names.displayName(for: person), size: KinTitleSize.row)
                    }
                    .disabled(selection == [person.id])
                    .accessibilityIdentifier("pet-shares-with-" + person.id.uuidString)
                }
            } footer: {
                Text("Choose from this person’s family relationships. Changes aren’t saved until you tap Save in the pet editor.")
                if !selection.isSubset(of: Set(people.map(\.id))) {
                    Text("Existing sharing outside these relationships stays unchanged here.")
                }
            }
            .listRowBackground(KinTheme.editableFormRow)
        }
        .kinForm()
        .kinNavigationTitle("Who shares this pet?")
    }
}

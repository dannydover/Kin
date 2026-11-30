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
    let pets: [Pet]
    var memberCount: (UUID) -> Int = { _ in 1 }
    let edit: (PetEditorRoute) -> Void

    var body: some View {
        Section {
            ForEach(pets) { pet in
                Button { edit(.edit(pet)) } label: {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            KinTitle(text: pet.name, size: 14)
                            Text(pet.species.title).font(.subheadline).foregroundStyle(KinTheme.secondary)
                            if memberCount(pet.id) > 1 {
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
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        Image(systemName: "pencil")
                            .font(.body.weight(.medium))
                            .foregroundStyle(KinTheme.accent)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens this pet’s details for editing.")
                .accessibilityIdentifier("pet-profile-row-\(pet.id.uuidString)")
            }
            RelationshipProfileAction(title: "Add pet", systemImage: "plus") { edit(.add) }
                .accessibilityIdentifier("add-pet")
        } header: {
            KinSectionHeading(text: "Pets")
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
                if original != nil {
                    Section {
                        Button(isShared ? "Remove from this profile" : "Remove pet", role: .destructive) {
                            deleteEverywhere = false
                            deleting = true
                        }
                        .kinDestructiveText()
                        .accessibilityIdentifier("remove-pet")
                        if isShared {
                            Button("Delete pet for everyone", role: .destructive) {
                                deleteEverywhere = true
                                deleting = true
                            }.kinDestructiveText()
                        }
                    }
                }
            }.listRowBackground(KinTheme.editableFormRow)
        }
        .kinForm()
        .navigationTitle(original == nil ? "Add pet" : "Edit pet")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            SheetEditActions(cancel: { dismiss() }, confirm: save,
                             confirmDisabled: memberIDs.isEmpty || (try? value?.validated(today: today)) == nil)
        }
        .onChange(of: speciesKind) {
            if original == nil && !membershipChosen {
                memberIDs = speciesKind?.suggestsFamilySharing == true && families.count == 1
                    ? families[0].members : [personID]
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
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal)
                    .navigationTitle("Birthday").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        SheetEditActions(cancel: { showBirthday = false }, confirmTitle: "Done", confirm: {
                            draft.age = .exact(CivilDate(suggestedBirthday, timeZone: CivilDate.pickerCalendar.timeZone))
                            showBirthday = false
                        })
                    }
            }.notebookAvailability(store)
        }
        .alert("Remove \(original?.name ?? "this pet")?", isPresented: $deleting) {
            Button(deleteEverywhere ? "Delete for everyone" : isShared ? "Remove from this profile" : "Remove pet",
                   role: .destructive, action: remove).kinDestructiveText()
                .accessibilityIdentifier("confirm-remove-pet")
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(deleteEverywhere ? "This deletes the pet from every profile that shares it." :
                 isShared ? "The pet stays on the other profiles that share it." : "This removes the pet’s details from this profile.")
        }
        .kinError($error)
        .notebookAvailability(store)
    }

    private var isShared: Bool {
        original.map { store.petMemberIDs(for: $0.id).count > 1 } ?? false
    }
    private var families: [PetFamilyCandidate] { store.petFamilies(for: personID) }
    private var ownerName: String { store.people.first(where: { $0.id == personID })?.displayName ?? "This person" }
    private var members: [Person] { store.people.filter { memberIDs.contains($0.id) } }
    private var membershipLabel: String {
        if memberIDs == [personID] { return ownerName }
        if let family = families.first(where: { $0.members == memberIDs }) { return family.title }
        return members.count == 1 ? members[0].displayName : "Shared"
    }

    @ViewBuilder private var ownership: some View {
        if store.people.count > 1 {
            Menu {
                Button { chooseMembers([personID]) } label: {
                    Label(ownerName, systemImage: memberIDs == [personID] ? "checkmark" : "person")
                }
                ForEach(families) { family in
                    Button { chooseMembers(family.members) } label: {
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
            if memberIDs != [personID] {
                Text(members.map(\.displayName).joined(separator: ", "))
                    .font(.footnote).foregroundStyle(KinTheme.secondary)
                    .accessibilityIdentifier("pet-sharing-members")
                if original != nil && memberIDs.count > 1 {
                    Text("Changes to the pet’s details appear on all these profiles.")
                        .font(.footnote).foregroundStyle(KinTheme.secondary)
                }
            }
            NavigationLink("Edit who shares this pet") {
                PetSharingPeople(people: store.people, selection: Binding(
                    get: { memberIDs }, set: { chooseMembers($0) }))
            }.accessibilityIdentifier("pet-edit-sharing")
        }
    }

    private func chooseMembers(_ selection: Set<UUID>) {
        membershipChosen = true
        memberIDs = selection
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
                        Text(verbatim: person.displayName)
                    }
                    .disabled(selection == [person.id])
                    .accessibilityIdentifier("pet-shares-with-" + person.id.uuidString)
                }
            } footer: {
                Text("Choose who should see this pet on their profile. Changes aren’t saved until you tap Save in the pet editor.")
            }
        }
        .kinForm()
        .navigationTitle("Who shares this pet?")
        .navigationBarTitleDisplayMode(.inline)
    }
}

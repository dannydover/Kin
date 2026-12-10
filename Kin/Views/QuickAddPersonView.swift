import SwiftUI

struct QuickAddRoute: Identifiable {
    let id = UUID()
    /// Nil adds an unlinked person to start a tree from.
    let sourceID: UUID?
    let kind: AddRelationshipKind?
}

/// Minimal entry from the family tree: an optional name, gender, and an
/// explicit link type. There is no photo or age here, so Kin's photo rules
/// can't be bypassed; everything else is added later from the person's entry.
struct QuickAddPersonView: View {
    let store: KinStore
    let sourceID: UUID?
    let kind: AddRelationshipKind?
    var onSaved: (UUID) -> Void = { _ in }
    @State private var draft = Person()
    @State private var genderDefault = DraftGenderDefault(isNew: true)
    // Never assume a biological parent or a current partner.
    @State private var parentage: Parentage = .biological
    @State private var status: PartnerStatus = .unknown
    @State private var otherParentID: UUID?
    @State private var added: [String] = []
    @State private var linking = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    init(store: KinStore, route: QuickAddRoute, onSaved: @escaping (UUID) -> Void = { _ in }) {
        self.store = store; sourceID = route.sourceID; kind = route.kind; self.onSaved = onSaved
        if let sourceID, kind == .child {
            let partners = ExistingPersonChoices.currentPartners(of: sourceID, in: store.partnerLinks)
            _otherParentID = State(initialValue: partners.count == 1 ? partners.first : nil)
        }
        _draft = State(initialValue: PersonDraftDefaults.newPerson(relationship: Self.relationship(sourceID, kind, .biological, .unknown, nil), people: store.people))
    }

    private static func relationship(_ sourceID: UUID?, _ kind: AddRelationshipKind?, _ parentage: Parentage,
                                     _ status: PartnerStatus, _ otherParentID: UUID?) -> NewRelationship? {
        guard let sourceID, let kind else { return nil }
        switch kind {
        case .parent: return .parent(of: sourceID, parentage: parentage)
        case .child: return .child(of: sourceID, parentage: parentage, otherParentID: otherParentID)
        case .partner: return .partner(of: sourceID, status: status)
        }
    }
    private var relationship: NewRelationship? { Self.relationship(sourceID, kind, parentage, status, otherParentID) }
    private var sourceName: String { store.people.first { $0.id == sourceID }?.displayName ?? "this person" }

    var body: some View {
        List {
            Group {
                Section {
                    TextField("First name (optional)", text: Binding(get: { draft.firstName ?? "" }, set: { name in
                        draft.firstName = name.isEmpty ? nil : name
                        genderDefault.nameChanged(name, lookup: NameAssociations.bundled.gender)
                        draft.gender = genderDefault.value
                    }), prompt: Text("First name").foregroundStyle(KinTheme.secondary))
                        .textContentType(.givenName).accessibilityLabel("First name (optional)")
                    TextField("Last name (optional)", text: Binding(get: { draft.lastName ?? "" }, set: { draft.lastName = $0.isEmpty ? nil : $0 }),
                              prompt: Text("Last name").foregroundStyle(KinTheme.secondary))
                        .textContentType(.familyName).accessibilityLabel("Last name (optional)")
                    GenderChoice(value: draft.gender) { gender in genderDefault.choose(gender); draft.gender = gender }
                } footer: {
                    Text("Leave the name blank if you don’t know it. Kin shows a placeholder and never saves it as their name. Add a birthday, photo, categories and notes later from their entry.")
                }
                if let sourceID, let kind {
                    Section {
                        if kind == .child {
                            Picker("Other parent", selection: $otherParentID) {
                                Text("No other parent").tag(nil as UUID?)
                                ForEach(ExistingPersonChoices.results(store.people, sourceID: sourceID, query: "")) { person in
                                    Text(verbatim: person.displayName).tag(Optional(person.id))
                                }
                            }.pickerStyle(.navigationLink)
                        }
                        if kind == .partner {
                            Picker("Partner status", selection: $status) { ForEach(PartnerStatus.allCases) { Text($0.rawValue.capitalized).tag($0) } }
                        } else {
                            Picker("Parent relationship", selection: $parentage) { ForEach(Parentage.allCases) { Text($0.rawValue.capitalized).tag($0) } }
                        }
                    } header: { KinSectionHeading(text: "Relationship with \(sourceName)") } footer: {
                        Text(kind == .partner ? "Status stays unknown unless you choose one."
                             : "Parentage starts as biological. Choose Adoptive, Step or Unspecified if that’s more accurate. A new other-parent link has unspecified parentage.")
                    }
                }
                if !added.isEmpty {
                    Section {
                        ForEach(Array(added.enumerated()), id: \.offset) { Text(verbatim: $0.element) }
                    } header: { KinSectionHeading(text: "Added") }
                }
            }.listRowBackground(KinTheme.editableFormRow)
            if kind != nil {
                Section {
                    KinFormAction(title: "Save and add another", primary: false) { save(another: true) }
                        .listRowSeparator(.hidden)
                    KinFormAction(title: "Link an existing person", primary: false) { linking = true }
                } footer: {
                    Text("\(Text("Save and add another").fontWeight(.semibold)) saves this person right away and clears the form. To avoid a duplicate, link someone who’s already in your notebook instead.")
                        .foregroundStyle(KinTheme.helperText)
                }
            }
        }
        .kinForm().navigationTitle(kind?.title ?? "Add person").navigationBarTitleDisplayMode(.inline)
        .toolbar { SheetEditActions(cancel: { dismiss() }, confirm: { save(another: false) }) }
        .navigationDestination(isPresented: $linking) {
            if let sourceID, let relationship {
                ExistingPersonPicker(store: store, sourceID: sourceID, relationship: relationship, onSaved: { dismiss() })
            }
        }
        .kinError($error).notebookAvailability(store)
    }

    private func save(another: Bool) {
        do {
            try store.savePerson(draft, relationship: relationship)
            let saved = try store.person(draft.id)
            onSaved(saved.id)
            guard another else { dismiss(); return }
            added.append(saved.displayName)
            draft = PersonDraftDefaults.newPerson(relationship: relationship, people: store.people)
            genderDefault = DraftGenderDefault(isNew: true)
        } catch { self.error = UserFacingError.message(error) }
    }
}

import SwiftUI

private enum DetailSheet: Hashable, Identifiable {
    case edit, add(AddRelationshipKind)
    var id: Self { self }
}

private func profileAge(for person: Person, on date: Date) -> (visual: String, spoken: String)? {
    let rules = AgeRules(calendar: .current)
    guard let visual = rules.mainListAge(for: person.birthday, on: date) else { return nil }
    return (visual, spokenAgeOrGrade(rules.displayAge(for: person.birthday, on: date)))
}

struct ProfileIdentity: View {
    let person: Person
    let today: Date
    var names = PersonNames()
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let age = profileAge(for: person, on: today)
        let connections = (person.isSelf ? ["You"] : []) + person.connections.map { $0.rawValue.capitalized }.sorted()
        let basics = [age?.visual].compactMap { $0 } + connections
        let spokenBasics = [age?.spoken].compactMap { $0 } + connections
        VStack(spacing: KinSpacing.m) {
            PersonAvatar(person: person, today: today, size: 88)
            VStack(spacing: KinSpacing.xs) {
                KinTitle(text: names.displayName(for: person), size: KinTitleSize.profile)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("profile-name")
                if !basics.isEmpty {
                    Text(verbatim: basics.joined(separator: typeSize.isAccessibilitySize ? "\n" : " · "))
                        .font(.subheadline).foregroundStyle(KinTheme.secondary)
                        .accessibilityLabel(Text(verbatim: spokenBasics.joined(separator: " · ")))
                        .accessibilityIdentifier("profile-basics")
                }
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

struct PersonDetail: View {
    let store: KinStore
    let personID: UUID
    let today: Date
    var open: (KinRoute) -> Void = { _ in }
    @State private var sheet: DetailSheet?
    @State private var parentEdit: ParentLink?
    @State private var partnerEdit: PartnerLink?
    @State private var petSheet: PetEditorRoute?
    @State private var deletingAfterEdit = false
    @State private var error: String?
    @State private var identityVisible = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        Group {
            if let person = store.people.first(where: { $0.id == personID }) {
                profile(person)
            } else { ContentUnavailableView("Person unavailable", systemImage: "person.crop.circle.badge.questionmark") }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { sheet = .edit }.accessibilityIdentifier("edit-person-" + personID.uuidString)
            }
        }
        .sheet(item: $sheet, onDismiss: deleteAfterEditorCloses) { route in
            NavigationStack {
                if let person = store.people.first(where: { $0.id == personID }) {
                    switch route {
                    case .edit: PersonEditor(store: store, person: person,
                                             onDelete: { deletingAfterEdit = true; sheet = nil })
                    case .add(let kind): AddRelationshipView(store: store, sourceID: personID, kind: kind)
                    }
                }
            }
        }
        .sheet(item: $parentEdit) { link in NavigationStack { RelationshipEditor(store: store, parent: link) } }
        .sheet(item: $partnerEdit) { link in NavigationStack { RelationshipEditor(store: store, partner: link) } }
        .sheet(item: $petSheet) { route in
            NavigationStack { PetEditor(store: store, personID: personID, original: route.pet) }
        }
        .kinError($error).notebookAvailability(store)
    }
    private func profile(_ person: Person) -> some View {
        let rules = AgeRules(calendar: .current)
        let showsPartnersAndChildren = rules.showsPartnerAndChildSections(for: person.birthday, on: today)
        let partners = showsPartnersAndChildren ? store.partnerLinks.filter { $0.firstID == personID || $0.secondID == personID } : []
        let children = showsPartnersAndChildren ? store.parentLinks.filter { $0.parentID == personID } : []
        let parents = store.parentLinks.filter { $0.childID == personID }
        let hasPets = !store.pets(on: personID).isEmpty
        let available: [AddRelationshipKind] = showsPartnersAndChildren ? [.partner, .child, .parent] : [.parent]
        let linked = available.filter { kind in
            switch kind {
            case .partner: !partners.isEmpty
            case .child: !children.isEmpty
            case .parent: !parents.isEmpty
            }
        }
        let missing = available.filter { !linked.contains($0) }
        return List {
            Section {
                ProfileIdentity(person: person, today: today, names: store.names)
                    .onScrollVisibilityChange(threshold: 0.1) { identityVisible = $0 }
                    .listRowBackground(Color.clear)
                    .listRowInsets(.vertical, KinSpacing.xs)
            }
            notebookCard(person, rules: rules)
            Group {
                if !linked.isEmpty {
                    Section {
                        ForEach(partners) { link in
                            relationshipRow(link.other(than: personID), subtitle: "\(link.status.rawValue.capitalized) partner") { partnerEdit = link }
                        }
                        if typeSize.isAccessibilitySize && !partners.isEmpty { addAction(.partner) }
                        ForEach(children) { link in
                            relationshipRow(link.childID, subtitle: "Child · \(link.parentage.rawValue.capitalized) parentage",
                                            child: true) { parentEdit = link }
                        }
                        if typeSize.isAccessibilitySize && !children.isEmpty { addAction(.child) }
                        ForEach(parents) { link in
                            relationshipRow(link.parentID, subtitle: "\(link.parentage.rawValue.capitalized) parent") { parentEdit = link }
                        }
                        if typeSize.isAccessibilitySize {
                            if !parents.isEmpty { addAction(.parent) }
                        } else {
                            addActions(linked)
                        }
                    } header: { KinSectionHeading(text: "Family") }
                }
                if hasPets {
                    PetProfileSection(store: store, personID: person.id) { petSheet = $0 }
                }
                if !missing.isEmpty || !hasPets {
                    Section {
                        addActions(missing, includePet: !hasPets)
                    } header: { KinSectionHeading(text: "Add a link") }
                }
                DerivedKinshipSection(store: store, personID: personID, today: today, open: open)
                Section {
                    VStack(alignment: .leading, spacing: KinSpacing.m) {
                        if person.gender != .unknown {
                            profileFact("Gender", value: Text(verbatim: person.gender.title))
                        }
                        profileVisibility(person)
                    }
                } header: { KinSectionHeading(text: "Details") }
            }.listRowBackground(KinTheme.editableFormRow)
        }
        .listStyle(.insetGrouped)
        .kinForm()
        .kinNavigationTitle(store.names.displayName(for: person), showsTitle: !identityVisible)
    }

    private func addAction(_ kind: AddRelationshipKind) -> some View {
        RelationshipProfileAction(title: kind.title, systemImage: "plus") { sheet = .add(kind) }
    }

    @ViewBuilder private func addActions(_ kinds: [AddRelationshipKind], includePet: Bool = false) -> some View {
        ForEach(kinds, id: \.self) { addAction($0) }
        if includePet { addPet }
    }

    private var addPet: some View {
        RelationshipProfileAction(title: "Add pet", systemImage: "plus") { petSheet = .add }
            .accessibilityIdentifier("add-pet")
    }

    /// Delete only once the editor sheet has closed, then leave the deleted person's profile.
    private func deleteAfterEditorCloses() {
        guard deletingAfterEdit else { return }
        deletingAfterEdit = false
        do { try store.deletePerson(personID); dismiss() } catch { self.error = UserFacingError.message(error) }
    }
    @ViewBuilder private func relationshipToSelf(_ person: Person) -> some View {
        if let selfID = store.selfID, selfID != person.id {
            Button { open(.kinship(subject: person.id, relative: selfID)) } label: {
                profileFact("Relationship to you", value: Text(verbatim: KinshipLabel.text(person.id, to: selfID, in: store) ?? "No recorded connection")
                    .underline().foregroundStyle(KinTheme.accent))
                    .frame(minHeight: KinSize.minimumTapTarget)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("Shows how this was worked out.")
                .accessibilityIdentifier("relationship-to-you")
        }
    }
    @ViewBuilder private func notebookCard(_ person: Person, rules: AgeRules) -> some View {
        let hasFacts = person.birthday != .unknown || person.recordedAllergies != nil
        let hasNotes = !person.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let canCompare = store.selfID != nil && store.selfID != person.id
        if hasFacts || hasNotes || canCompare {
            Section {
                KinCard {
                    if hasFacts {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: KinSpacing.xl) {
                                notebookFacts(person, rules: rules)
                            }.fixedSize()
                            VStack(spacing: KinSpacing.m) {
                                notebookFacts(person, rules: rules)
                            }
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    }
                    relationshipToSelf(person)
                    if hasNotes {
                        if hasFacts || canCompare {
                            Rectangle().fill(KinTheme.divider).frame(height: 1).accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: KinSpacing.s) {
                            KinSectionHeading(text: "Notes")
                            Text(verbatim: person.notes)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("profile-notes")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
    }

    @ViewBuilder private func notebookFacts(_ person: Person, rules: AgeRules) -> some View {
        switch person.birthday {
        case .exact(let date):
            profileFact("Birthday", value: Text(verbatim: date.formatted()), alignment: .center)
        case .estimated(let age, let reference):
            profileFact("Age estimate", value: Text(verbatim: "Estimated \(age) as of \(reference.formatted())"), alignment: .center)
        case .unknown:
            EmptyView()
        }
        if let grade = rules.grade(for: person.birthday, on: today) {
            profileFact("School grade", value: SchoolGradeLabel(grade: grade), alignment: .center)
        }
        if let allergies = person.recordedAllergies {
            profileFact("Allergies", value: Text(verbatim: allergies), alignment: .center)
        }
    }

    private func profileVisibility(_ person: Person) -> some View {
        profileFact("List visibility", value: person.isListed ? Text("On the \(FeatureReference.mainList)") :
                    Text("Not on the \(FeatureReference.mainList). Listed in \(FeatureReference.allPeople)."))
    }
    private func profileFact(_ label: String, value: some View, alignment: HorizontalAlignment = .leading) -> some View {
        VStack(alignment: alignment, spacing: KinSpacing.xxs) {
            Text(label).font(.caption).foregroundStyle(KinTheme.secondary)
            value.font(.subheadline)
        }.accessibilityElement(children: .contain)
    }
    private func allergyHighlight(_ value: String) -> some View {
        Text("\(Text("Allergies:").bold()) \(value)")
        .font(.subheadline).foregroundStyle(KinTheme.text)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func relationshipRow(_ id: UUID, subtitle: String, child: Bool = false, edit: @escaping () -> Void) -> some View {
        if let person = store.people.first(where: { $0.id == id }) {
            let name = store.names.displayName(for: person, parentID: child ? personID : nil)
            ProfileEditableRow {
                NavigationLink(value: id) {
                    (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: KinSpacing.s)) :
                        AnyLayout(HStackLayout(spacing: KinSpacing.m))) {
                        PersonAvatar(person: person, today: today, size: child ? 32 : KinSize.profileColumn, colorByGender: child)
                            .frame(width: KinSize.profileColumn)
                        VStack(alignment: .leading, spacing: KinSpacing.xxs) {
                            KinTitle(text: name, size: KinTitleSize.compact)
                            if let age = profileAge(for: person, on: today) {
                                Text(verbatim: age.visual)
                                    .font(.caption)
                                    .foregroundStyle(KinTheme.secondary)
                                    .accessibilityLabel(Text(verbatim: age.spoken))
                            }
                            Text(subtitle).font(.caption).foregroundStyle(KinTheme.secondary)
                            if child, let allergies = person.recordedAllergies {
                                allergyHighlight(allergies)
                            }
                        }
                    }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .padding(.vertical, KinSpacing.xs)
            } edit: {
                RelationshipEditAction(personName: name, action: edit)
            }
        }
    }
}

/// At accessibility sizes give the labeled edit button a list row of its own.
/// A separate row also keeps its tap target independent of the navigation link.
struct ProfileEditableRow<Content: View, Edit: View>: View {
    @ViewBuilder let content: Content
    @ViewBuilder let edit: Edit
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            content.listRowInsets(.horizontal, KinSpacing.l)
            edit
        } else {
            HStack(spacing: KinSpacing.s) {
                content
                edit
            }
            .listRowInsets(.horizontal, KinSpacing.l)
        }
    }
}

struct RelationshipEditAction: View {
    let personName: String
    let action: () -> Void

    var body: some View {
        ProfileRowEditAction(title: "Edit relationship",
                             label: Text("Edit relationship with \(personName)"),
                             hint: Text("Opens relationship details."), action: action)
    }
}

/// The same pencil marks both separate edit targets and rows that edit directly.
struct ProfileRowEditGlyph: View {
    var body: some View {
        Image(systemName: "pencil").font(.body.weight(.medium))
            .frame(minWidth: KinSize.minimumTapTarget, minHeight: KinSize.minimumTapTarget)
            .foregroundStyle(KinTheme.accent)
    }
}

/// A separate edit target alongside a profile row’s navigation link.
struct ProfileRowEditAction: View {
    let title: String
    let label: Text
    let hint: Text
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                RelationshipProfileAction(title: title, systemImage: "pencil", action: action)
            } else {
                Button(action: action) {
                    ProfileRowEditGlyph().contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
            }
        }
        .accessibilityLabel(label)
        .accessibilityHint(hint)
    }
}
enum AddRelationshipKind {
    case parent, child, partner
    var title: String {
        switch self {
        case .parent: "Add parent"
        case .child: "Add child"
        case .partner: "Add partner"
        }
    }
}
struct AddRelationshipView: View {
    let store: KinStore
    let sourceID: UUID
    let kind: AddRelationshipKind
    @State private var parentage: Parentage = .biological
    @State private var status: PartnerStatus = .current
    @Environment(\.dismiss) private var dismiss
    @State private var otherParentID: UUID?

    init(store: KinStore, sourceID: UUID, kind: AddRelationshipKind) {
        self.store = store
        self.sourceID = sourceID
        self.kind = kind
        if kind == .child {
            _otherParentID = State(initialValue: ExistingPersonChoices.defaultOtherParent(of: sourceID, in: store.partnerLinks))
        }
    }

    private var relationship: NewRelationship {
        switch kind {
        case .parent: .parent(of: sourceID, parentage: parentage)
        case .child: .child(of: sourceID, parentage: parentage, otherParentID: otherParentID)
        case .partner: .partner(of: sourceID, status: status)
        }
    }
    var body: some View {
        List {
            Group {
                if kind == .child {
                    Section {
                        OtherParentPicker(store: store, sourceID: sourceID, selection: $otherParentID)
                    } footer: {
                        Text("Choose another parent to link when you save. A new other-parent link has unspecified parentage.")
                    }
                }
                Section {
                    NavigationLink("Create new person") { PersonEditor(store: store, relationship: relationship, onSaved: { dismiss() }) }
                } footer: { FeatureHelp.newLinkedPerson.accessibilityIdentifier("linked-person-guidance") }
                Section {
                    NavigationLink("Link an existing person") {
                        ExistingPersonPicker(store: store,sourceID: sourceID,relationship: relationship,onSaved: { dismiss() })
                    }
                } footer: { Text("Choose someone already in your notebook. Nothing is linked until you save.") }
                Section { relationshipPickers(child: kind != .partner, parentage: $parentage, status: $status) }
            }.listRowBackground(KinTheme.editableFormRow)
        }.kinForm().kinNavigationTitle(kind.title)
            .toolbar { SheetEditActions(cancel: { dismiss() }) }
            .notebookAvailability(store)
    }
}

private func reviewName(_ person: Person, in people: [Person], names: PersonNames) -> String {
    let name = names.displayName(for: person)
    return ExistingPersonChoices.needsReference(for: person, in: people, names: names)
        ? "\(name) · Notebook reference \(person.reference)" : name
}

/// Both child-entry routes keep the chosen ID in the draft until Save.
struct OtherParentPicker: View {
    let store: KinStore
    let sourceID: UUID
    @Binding var selection: UUID?

    var body: some View {
        NavigationLink {
            OtherParentChooser(store: store, sourceID: sourceID, selection: $selection)
        } label: {
            LabeledContent("Other parent") {
                if let person = store.people.first(where: { $0.id == selection }) {
                    KinTitle(text: reviewName(person, in: store.people, names: store.names), size: KinTitleSize.row)
                } else {
                    Text(selection == nil ? "No other parent" : "Person unavailable")
                }
            }
        }.accessibilityIdentifier("other-parent")
    }
}

private struct OtherParentChooser: View {
    let store: KinStore
    let sourceID: UUID
    @Binding var selection: UUID?
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let hasQuery = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let choices = ExistingPersonChoices.otherParents(store.people, sourceID: sourceID, query: query,
                                                         partners: store.partnerLinks, names: store.names)
        List {
            Section {
                choice(nil) { Text("No other parent") }
                ForEach(choices) { person in
                    choice(person.id) { ExistingPersonLabel(person: person, choices: choices, names: store.names) }
                        .accessibilityIdentifier("other-parent-" + person.id.uuidString)
                }
            } header: {
                // Make room for matches above the keyboard at larger text sizes.
                if !hasQuery {
                    Text("Choosing a parent won’t add a partner relationship.")
                        .textCase(nil).foregroundStyle(KinTheme.helperText)
                }
            }.listRowBackground(KinTheme.editableFormRow)
            if choices.isEmpty {
                ContentUnavailableView(hasQuery ? "No matches" : "No other people yet",
                                       systemImage: "person.crop.circle.badge.questionmark")
                    .listRowBackground(KinTheme.background)
            }
        }.kinForm().kinNavigationTitle("Other parent")
            .kinSearch(query: $query)
            .notebookAvailability(store)
    }

    private func choice(_ id: UUID?, @ViewBuilder label: () -> some View) -> some View {
        Button {
            selection = id
            dismiss()
        } label: {
            HStack(spacing: KinSpacing.m) {
                label().frame(maxWidth: .infinity, minHeight: KinSize.minimumTapTarget, alignment: .leading)
                if selection == id { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
        }.accessibilityAddTraits(selection == id ? .isSelected : [])
    }
}

private struct ExistingPersonLabel: View {
    let person: Person
    let choices: [Person]
    let names: PersonNames

    var body: some View {
        VStack(alignment: .leading, spacing: KinSpacing.xs) {
            KinTitle(text: names.displayName(for: person), size: KinTitleSize.row).foregroundStyle(KinTheme.text)
            if ExistingPersonChoices.needsReference(for: person, in: choices, names: names) {
                Text("Notebook reference \(person.reference) · " + AgeRules(calendar: .current).displayAge(for: person.birthday, on: Date()))
                    .font(.caption).foregroundStyle(KinTheme.secondary)
            }
        }.fixedSize(horizontal: false, vertical: true)
    }
}

private func parentReviewRole(_ role: String, parentage: Parentage) -> String {
    parentage == .unspecified ? role : "\(role) (\(parentage.rawValue))"
}

struct ChildParentsReview: View {
    let relationship: NewRelationship?
    let people: [Person]
    let names: PersonNames

    var body: some View {
        if case .child(let sourceID, let parentage, let otherID) = relationship {
            Section {
                LabeledContent(parentReviewRole("Parent", parentage: parentage), value: name(sourceID))
                    .accessibilityIdentifier("review-parent")
                LabeledContent("Other parent", value: otherID.map(name) ?? "None")
                    .accessibilityIdentifier("review-other-parent")
            } header: { KinSectionHeading(text: "Parents") }
        }
    }

    private func name(_ id: UUID) -> String {
        people.first(where: { $0.id == id }).map { reviewName($0, in: people, names: names) } ?? "Person unavailable"
    }
}

/// The source screen retains its optional details while this chooser owns search
/// and navigation only. Selecting never writes a person or relationship.
struct ExistingPersonPicker: View {
    let store: KinStore
    let sourceID: UUID
    let relationship: NewRelationship
    let onSaved: () -> Void
    @State private var query = ""
    @State private var searching = false
    @State private var selectedID: UUID?
    private var choices: [Person] {
        if case .child(_, _, let otherID) = relationship {
            return ExistingPersonChoices.children(store.people, sourceID: sourceID, query: query,
                                                  partners: store.partnerLinks, parents: store.parentLinks, names: store.names)
                .filter { $0.id != otherID }
        }
        return ExistingPersonChoices.results(store.people, sourceID: sourceID, query: query, names: store.names)
    }
    var body: some View {
        let choices = self.choices
        List {
            if choices.isEmpty {
                ContentUnavailableView(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "No other people yet" : "No matches",
                    systemImage: "person.crop.circle.badge.questionmark",
                    description: Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "Go back to create a new person." : "Try another name. Searching doesn’t add anyone or change relationships."))
                    .listRowBackground(KinTheme.background)
            } else {
                ForEach(choices) { person in
                    Button {
                        guard selectedID == nil else { return }
                        searching = false
                        selectedID = person.id
                    } label: {
                        ExistingPersonLabel(person: person, choices: choices, names: store.names)
                            .frame(maxWidth: .infinity, minHeight: KinSize.minimumTapTarget, alignment: .leading)
                    }.disabled(selectedID != nil)
                        .accessibilityIdentifier("existing-person-" + person.id.uuidString)
                        .listRowBackground(KinTheme.editableFormRow)
                }
            }
        }.kinForm().kinNavigationTitle("Choose a person")
            .kinSearch(query: $query, isPresented: $searching)
            .navigationDestination(item: $selectedID) { id in
                switch relationship {
                case .parent(let childID,let parentage):
                    RelationshipEditor(store: store,parent: ParentLink(parentID: id,childID: childID,parentage: parentage),isNew: true,onSaved: onSaved).id(id)
                case .child(let parentID,let parentage,let otherID):
                    RelationshipEditor(store: store,parent: ParentLink(parentID: parentID,childID: id,parentage: parentage),otherParentID: otherID,isNew: true,onSaved: onSaved).id(id)
                case .partner(let otherID,let status):
                    RelationshipEditor(store: store,partner: PartnerLink(firstID: otherID,secondID: id,status: status),isNew: true,onSaved: onSaved).id(id)
                }
            }
            .notebookAvailability(store)
    }
}

struct RelationshipEditor: View {
    let store: KinStore
    @State private var parent: ParentLink?
    @State private var partner: PartnerLink?
    @State private var otherParent: ParentLink?
    private let isNew: Bool
    private let onSaved: (() -> Void)?
    @State private var parentage: Parentage
    @State private var childOrder: Int?
    @State private var status: PartnerStatus
    @State private var removing = false
    @State private var saved = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss
    init(store: KinStore, parent: ParentLink? = nil, partner: PartnerLink? = nil, otherParentID: UUID? = nil, isNew: Bool = false, onSaved: (() -> Void)? = nil) {
        self.store = store; self.isNew = isNew; self.onSaved = onSaved
        if let parent, let otherParentID {
            let existing = store.parentLinks.first { $0.parentID == otherParentID && $0.childID == parent.childID }
            _otherParent = State(initialValue: existing ?? ParentLink(parentID: otherParentID, childID: parent.childID))
        }
        _parent = State(initialValue: parent); _partner = State(initialValue: partner)
        _parentage = State(initialValue: parent?.parentage ?? .unspecified)
        _childOrder = State(initialValue: parent?.childOrder)
        _status = State(initialValue: partner?.status ?? .unknown)
    }
    var body: some View {
        Form {
            Group {
                if let parent {
                    personRoleRow(parent.parentID, role: "Parent", identifier: "relationship-parent")
                    if let otherParent {
                        personRoleRow(otherParent.parentID, role: parentReviewRole("Other parent", parentage: otherParent.parentage), identifier: "relationship-other-parent")
                    }
                    personRoleRow(parent.childID, role: "Child", identifier: "relationship-child",
                                  parentID: isNew ? nil : parent.parentID)
                } else if let partner {
                    personRoleRow(partner.firstID, role: "Partner", identifier: "relationship-partner-first")
                    personRoleRow(partner.secondID, role: "Partner", identifier: "relationship-partner-second")
                }
                relationshipPickers(child: parent != nil, parentage: $parentage, status: $status)
                if !isNew, let parent, let person = store.people.first(where: { $0.id == parent.parentID }),
                   let order = store.names.order(for: parent.parentID) {
                    ChildOrderPicker(parentName: store.names.parentName(for: person), childID: parent.childID,
                                     order: order, selection: $childOrder)
                }
                if isNew {
                    Text("Tap \(FeatureReference.save) to add this relationship.").font(.footnote)
                }
            }.listRowBackground(KinTheme.editableFormRow)
            if !isNew {
                Section {
                    KinFormAction(title: "Remove relationship", role: .destructive) { removing = true }
                } footer: {
                    Text("Removes only this relationship. Both people and their details stay.")
                        .foregroundStyle(KinTheme.helperText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }.kinForm().kinNavigationTitle(isNew ? "Add relationship" : "Edit relationship")
            .toolbar {
                SheetEditActions(cancel: { dismiss() }, confirm: { save() }, confirmDisabled: saved)
            }
            .alert("Remove relationship?", isPresented: $removing) {
                Button("Remove relationship", role: .destructive) {
                    do {
                        if let parent { try store.unlinkParent(parent.id) }
                        if let partner { try store.unlinkPartner(partner.id) }
                        dismiss()
                    } catch { self.error = UserFacingError.message(error) }
                }.kinDestructiveText().accessibilityIdentifier("confirm-unlink")
                Button("Cancel", role: .cancel) { }
            } message: { Text("Both people are still in \(FeatureReference.allPeople).") }
            .kinError($error).notebookAvailability(store)
    }
    @ViewBuilder private func personRoleRow(_ id: UUID, role: String, identifier: String, parentID: UUID? = nil) -> some View {
        if let person = store.people.first(where: { $0.id == id }) {
            let name = parentID.map { store.names.preview(person, parentID: $0, position: childOrder) }
                ?? store.names.displayName(for: person)
            let needsReference = ExistingPersonChoices.needsReference(for: person, in: store.people, names: store.names)
            let age = parentID != nil && store.names.usesParentName(for: person) && person.birthday != .unknown
                ? AgeRules(calendar: .current).displayAge(for: person.birthday, on: Date()) : nil
            VStack(alignment: .leading, spacing: KinSpacing.xs) {
                Text(role).font(.caption).foregroundStyle(KinTheme.secondary)
                KinTitle(text: name, size: KinTitleSize.row)
                if let age {
                    Text(verbatim: age).font(.subheadline).foregroundStyle(KinTheme.secondary)
                }
                if needsReference {
                    Text("Notebook reference \(person.reference)").font(.caption).foregroundStyle(KinTheme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(role): \(name)" + (age.map { ", " + spokenAgeOrGrade($0) } ?? "")
                                + (needsReference ? ", Notebook reference \(person.reference)" : ""))
            .accessibilityIdentifier(identifier)
        }
    }
    private func save() {
        guard !saved else { return }
        do {
            if var parent {
                guard isNew || store.parentLinks.contains(parent) else { throw KinError.staleEdit }
                parent.parentage = parentage
                parent.childOrder = childOrder
                if isNew { try store.addChild(parent, other: otherParent) }
                else { try store.saveParentLink(parent) }
            }
            if var partner {
                guard isNew || store.partnerLinks.contains(partner) else { throw KinError.staleEdit }
                partner.status = status; try store.savePartnerLink(partner)
            }
            saved = true
            if let onSaved { onSaved() } else { dismiss() }
        } catch { self.error = UserFacingError.message(error) }
    }
}
struct ChildOrderPicker: View {
    let parentName: String
    let childID: UUID
    let order: ChildOrder
    @Binding var selection: Int?

    var body: some View {
        let automatic = ChildOrder.title(order.automatic(for: childID))
        Picker("Child order for \(parentName)", selection: $selection) {
            Text("Automatic - \(automatic)").tag(nil as Int?)
            ForEach(1...order.count, id: \.self) { position in
                Text(verbatim: ChildOrder.title(position)).tag(Optional(position))
                    .disabled(order.isTaken(position, excluding: childID))
            }
            // Preserve a prior correction if a sibling was removed.
            if let selection, selection > order.count {
                Text(verbatim: ChildOrder.title(selection)).tag(Optional(selection))
            }
        }
        .accessibilityIdentifier("child-order")
    }
}

@ViewBuilder private func relationshipPickers(child: Bool, parentage: Binding<Parentage>, status: Binding<PartnerStatus>) -> some View {
    if child {
        DisclosureGroup {
            Picker("Parent relationship", selection: parentage) { ForEach(Parentage.allCases) { Text($0.rawValue.capitalized).tag($0) } }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Relationship details (optional)")
                Text(parentage.wrappedValue.rawValue.capitalized).font(.subheadline).foregroundStyle(KinTheme.secondary)
            }.accessibilityElement(children: .combine)
        }.accessibilityIdentifier("relationship-details")
    } else {
        Picker("Partner status", selection: status) { ForEach(PartnerStatus.allCases) { Text($0.rawValue.capitalized).tag($0) } }
    }
}

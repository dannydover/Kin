import SwiftUI

/// Screens reached from the main navigation stack besides a person's entry.
enum KinRoute: Hashable {
    case dataManagement
    /// No center opens on the user's own entry, or asks who to center on.
    case familyTree(center: UUID?)
    case kinship(subject: UUID, relative: UUID)
    case compareKinship(with: UUID)
}

/// Shared wording for a relationship between two saved people.
@MainActor enum KinshipLabel {
    /// What `subjectID` is to `relativeID`: derived kinship first, then a recorded partner link.
    static func text(_ subjectID: UUID, to relativeID: UUID, in store: KinStore) -> String? {
        guard let subject = store.people.first(where: { $0.id == subjectID }) else { return nil }
        let result = store.kinship.result(between: subjectID, and: relativeID)
        if !result.conflicts.isEmpty { return "Needs review" }
        if !result.findings.isEmpty { return titles(result.findings, gender: subject.gender) }
        return result.partnerLink.map { partner($0.status) }
    }
    static func titles(_ findings: [KinshipFinding], gender: Gender) -> String {
        findings.map { KinshipWording.title($0.kind, gender: gender) }.joined(separator: " · ")
    }
    static func partner(_ status: PartnerStatus) -> String {
        status == .unknown ? "Partner (status unknown)" : "\(status.rawValue.capitalized) partner"
    }
    static func parent(_ parentage: Parentage) -> String {
        parentage == .unspecified ? "type unspecified" : parentage.rawValue
    }
}

/// Keep derived relatives separate from the recorded links in Family.
struct DerivedKinshipSection: View {
    let store: KinStore
    let personID: UUID
    let today: Date
    let open: (KinRoute) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let relatives = store.kinship.derivedRelatives(of: personID)
        Section {
            ForEach(relatives) { relative in
                if let person = store.people.first(where: { $0.id == relative.personID }) { row(person, relative.findings) }
            }
            RelationshipProfileAction(title: "Compare with someone", systemImage: "arrow.left.arrow.right") {
                open(.compareKinship(with: personID))
            }
            RelationshipProfileAction(title: "View family tree", systemImage: "tree") {
                open(.familyTree(center: personID))
            }
        } header: { KinSectionHeading(text: relatives.isEmpty ? "Family tree" : "Derived relatives") } footer: {
            if !relatives.isEmpty {
                Text("These relatives update when parent or current partner links change. Open one to see how.")
                    .foregroundStyle(KinTheme.helperText)
            }
        }
    }

    private func row(_ person: Person, _ findings: [KinshipFinding]) -> some View {
        let review = findings.contains(where: \.needsReview)
        return NavigationLink(value: KinRoute.kinship(subject: person.id, relative: personID)) {
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: KinSpacing.s)) :
                AnyLayout(HStackLayout(spacing: KinSpacing.m))) {
                PersonAvatar(person: person, today: today, size: KinSize.profileColumn).frame(width: KinSize.profileColumn)
                VStack(alignment: .leading, spacing: KinSpacing.xxs) {
                    KinTitle(text: store.names.displayName(for: person), size: KinTitleSize.compact)
                    Text(verbatim: KinshipLabel.titles(findings, gender: person.gender))
                        .font(.caption).foregroundStyle(KinTheme.secondary)
                    if review { Text("Needs review").font(.caption.weight(.semibold)) }
                }
            }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
        .listRowInsets(.horizontal, KinSpacing.l)
        .accessibilityHint("Shows how this was worked out.")
        .accessibilityIdentifier("derived-relative-" + person.id.uuidString)
    }
}

/// Explains every recorded and derived relationship between two people through
/// the links that support it, and lets the user correct those source links.
struct KinshipExplanationView: View {
    let store: KinStore
    let subjectID: UUID
    let relativeID: UUID
    let today: Date
    @State private var parentEdit: ParentLink?
    @State private var partnerEdit: PartnerLink?
    @State private var personEdit: PersonEditRoute?

    private struct PersonEditRoute: Identifiable { let id: UUID }
    private func person(_ id: UUID) -> Person? { store.people.first { $0.id == id } }
    private func name(_ id: UUID) -> String {
        person(id).map { store.names.displayName(for: $0) } ?? "Person unavailable"
    }

    var body: some View {
        Group {
            if let subject = person(subjectID), let relative = person(relativeID) {
                explanation(subject, relative, store.kinship.result(between: subjectID, and: relativeID))
            } else { ContentUnavailableView("Person unavailable", systemImage: "person.crop.circle.badge.questionmark") }
        }
        .kinForm().kinNavigationTitle("Kinship")
        .sheet(item: $parentEdit) { link in NavigationStack { RelationshipEditor(store: store, parent: link) } }
        .sheet(item: $partnerEdit) { link in NavigationStack { RelationshipEditor(store: store, partner: link) } }
        .sheet(item: $personEdit) { route in
            NavigationStack { if let person = person(route.id) { PersonEditor(store: store, person: person) } }
        }
        .notebookAvailability(store)
    }

    private func explanation(_ subject: Person, _ relative: Person, _ result: KinshipResult) -> some View {
        List {
            Group {
                Section {
                    ForEach([subject, relative]) { person in
                        NavigationLink(value: person.id) { PersonRow(person: person, today: today, showsAge: false, names: store.names) }
                    }
                }
                if !result.conflicts.isEmpty {
                    Section {
                        ForEach(result.conflicts, id: \.self) { conflict in
                            Text(verbatim: KinshipWording.conflict(conflict, name: name)).fixedSize(horizontal: false, vertical: true)
                            // Every record behind the problem, including links not on a derived path,
                            // each with its own edit action.
                            ForEach(conflict.peopleToCheck, id: \.self) { id in birthdayFact(id) }
                            ForEach(conflict.parentLinks(in: store.parentLinks)) { link in parentStep(link) }
                            if let link = conflict.partnerLink(in: store.partnerLinks) { partnerStep(link) }
                        }
                    } header: { KinSectionHeading(text: "Needs review") } footer: {
                        Text("These records disagree. Kin hasn’t changed anything you entered. Edit the links listed here, or the birthdays on each profile.")
                            .foregroundStyle(KinTheme.helperText)
                    }
                }
                if let link = result.partnerLink {
                    Section {
                        partnerStep(link)
                    } header: { KinSectionHeading(text: "Recorded by you") }
                }
                ForEach(result.findings) { finding in
                    Section {
                        Text(verbatim: KinshipWording.summary(finding, subject: subject, relative: relative, names: store.names))
                            .kinTitleFont(KinTitleSize.row).fixedSize(horizontal: false, vertical: true)
                        if let note = KinshipWording.note(finding) {
                            Text(verbatim: note).font(.subheadline).foregroundStyle(KinTheme.secondary)
                        }
                        ForEach(Array(finding.paths.enumerated()), id: \.offset) { index, path in
                            if finding.paths.count > 1 { SectionLabel(text: "Path \(index + 1)") }
                            ForEach(path) { step in
                                switch step {
                                case .parent(let link): parentStep(link)
                                case .partner(let link): partnerStep(link)
                                }
                            }
                        }
                    } header: {
                        KinSectionHeading(text: finding.kind.isRecordedLink ? "Recorded by you" : "Derived from recorded links")
                    }
                }
                if !result.hasRecordedConnection {
                    Section {
                        Text("No connection is recorded between \(store.names.displayName(for: subject)) and \(store.names.displayName(for: relative)). They may still be related. Add parent or partner links on their profiles to help Kin work it out.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }.listRowBackground(KinTheme.editableFormRow)
        }.listStyle(.insetGrouped)
    }

    /// A person's recorded birthday and age, for conflicts about who is older.
    @ViewBuilder private func birthdayFact(_ id: UUID) -> some View {
        if let person = person(id) {
            ProfileEditableRow {
                VStack(alignment: .leading, spacing: KinSpacing.xxs) {
                    KinTitle(text: store.names.displayName(for: person), size: KinTitleSize.compact)
                    Text(verbatim: birthdayDescription(person)).font(.subheadline).foregroundStyle(KinTheme.secondary)
                }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("conflict-birthday-" + id.uuidString)
            } edit: {
                ProfileRowEditAction(title: "Edit person",
                                     label: Text("Edit \(store.names.displayName(for: person))’s birthday"),
                                     hint: Text("Opens their details."), action: { personEdit = PersonEditRoute(id: id) })
            }
        }
    }
    private func birthdayDescription(_ person: Person) -> String {
        let age = AgeRules(calendar: .current).displayAge(for: person.birthday, on: today)
        switch person.birthday {
        case .unknown: return "No birthday recorded"
        case .exact(let date): return "Born \(date.formatted()) · \(age)"
        case .estimated(let estimate, let reference): return "Estimated \(estimate) as of \(reference.formatted()) · \(age)"
        }
    }
    @ViewBuilder private func parentStep(_ link: ParentLink) -> some View {
        if let parent = person(link.parentID), let child = person(link.childID) {
            step(Text(verbatim: KinshipWording.step(link, parent: parent, child: child, names: store.names)),
                 between: link.parentID, and: link.childID) { parentEdit = link }
        }
    }
    private func partnerStep(_ link: PartnerLink) -> some View {
        step(Text("\(name(link.firstID)) and \(name(link.secondID)) are recorded as partners. Status: \(link.status.rawValue)."),
             between: link.firstID, and: link.secondID) { partnerEdit = link }
    }
    private func step(_ text: Text, between first: UUID, and second: UUID, edit: @escaping () -> Void) -> some View {
        ProfileEditableRow {
            text.font(.subheadline).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } edit: {
            ProfileRowEditAction(title: "Edit relationship",
                                 label: Text("Edit relationship between \(name(first)) and \(name(second))"),
                                 hint: Text("Opens relationship details."), action: edit)
        }
    }
}

/// Picks one saved person. Choosing never changes the notebook.
struct PersonChooser: View {
    let store: KinStore
    var excluding: UUID?
    let title: String
    let guidance: Text
    let onChoose: (UUID) -> Void
    @State private var query = ""

    var body: some View {
        let choices = ExistingPersonChoices.results(store.people, sourceID: excluding, query: query, names: store.names)
        List {
            Section {
                ForEach(choices) { person in
                    Button { onChoose(person.id) } label: {
                        VStack(alignment: .leading, spacing: KinSpacing.xs) {
                            KinTitle(text: store.names.displayName(for: person) + (person.isSelf ? " · You" : ""), size: KinTitleSize.row)
                                .foregroundStyle(KinTheme.text)
                            if ExistingPersonChoices.needsReference(for: person, in: choices, names: store.names) {
                                Text("Notebook reference \(person.reference)").font(.caption).foregroundStyle(KinTheme.secondary)
                            }
                        }.fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: KinSize.minimumTapTarget, alignment: .leading)
                    }.accessibilityIdentifier("choose-person-" + person.id.uuidString)
                }
            } header: { guidance.textCase(nil).foregroundStyle(KinTheme.helperText) }
                .listRowBackground(KinTheme.editableFormRow)
            if choices.isEmpty {
                ContentUnavailableView(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "No other people yet" : "No matches",
                                       systemImage: "person.crop.circle.badge.questionmark")
                    .listRowBackground(KinTheme.background)
            }
        }.kinForm().kinNavigationTitle(title)
            .kinSearch(query: $query, prompt: "Find a person")
            .notebookAvailability(store)
    }
}

import SwiftUI

struct ContactExportView: View {
    let store: KinStore
    let personID: UUID
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var requesting = false
    @State private var started = false
    @State private var access = false
    @State private var result: String?
    private let contacts = ContactExportStore()

    private var person: Person? { store.people.first { $0.id == personID } }

    var body: some View {
        Group {
            if let person, result == nil, started && access {
                ContactExportPersonReview(person: person, personLabel: store.names.displayName(for: person),
                                          store: store, contacts: contacts, result: $result)
            } else {
                Form {
                    if let result {
                        Section {
                            Text(verbatim: result)
                        } header: { KinSectionHeading(text: "Export result") }
                        .listRowBackground(KinTheme.editableFormRow)
                    } else if let person {
                        introduction(for: person)
                    } else {
                        Text("This person is no longer in your notebook.")
                    }
                }
                .kinForm()
            }
        }
        .kinNavigationTitle("Export to Contacts")
        .toolbar {
            if result != nil { SheetEditActions(confirmTitle: "Done", confirm: { dismiss() }) }
            else { SheetEditActions(cancel: { dismiss() }) }
        }
        .notebookAvailability(store)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && started { access = contacts.hasAccess }
        }
    }

    private func introduction(for person: Person) -> some View {
        Group {
            Section {
                Text("Review the saved fields and destination account before anything is written to Apple Contacts.")
                Text("Contacts may sync to the destination account’s service and other devices. Kin doesn’t export notes, allergies, pets, relationships, or estimated ages.")
                    .foregroundStyle(KinTheme.secondary)
            } header: { KinSectionHeading(text: store.names.displayName(for: person)) }
            .listRowBackground(KinTheme.editableFormRow)
            if started && !access {
                Section {
                    ContactSettingsNotice(limited: false)
                }.listRowBackground(KinTheme.editableFormRow)
            }
            Section {
                KinFormAction(title: "Review contact", isDisabled: requesting) {
                    requesting = true
                    Task { @MainActor in
                        defer { requesting = false }
                        do { access = try await contacts.requestAccess() }
                        catch { access = contacts.hasAccess }
                        started = true
                    }
                }
            }
        }
    }
}

private struct ContactSettingsNotice: View {
    let limited: Bool

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Kin"
    }

    private var settingsLink: Text {
        var label = AttributedString(String(localized: "Settings"))
        label.link = URL(string: UIApplication.openSettingsURLString)
        label.underlineStyle = .single
        return Text(label)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if limited {
                Text("Only contacts shared with Kin are searchable. To see more, open \(settingsLink) and tap Contacts.")
                    .foregroundStyle(KinTheme.secondary)
            } else {
                Text("Allow Kin to access Contacts in \(settingsLink), then try again.")
            }
            Text("If the main screen opens, go to Apps → \(appName) → Contacts.")
                .font(.footnote)
                .foregroundStyle(KinTheme.secondary)
        }
        .tint(KinTheme.accent)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ContactExportPersonReview: View {
    let person: Person
    let personLabel: String
    let store: KinStore
    let contacts: ContactExportStore
    @Binding var result: String?
    @Environment(\.scenePhase) private var scenePhase
    @State private var fields: Set<ContactExportField> = [.firstName, .lastName]
    @State private var nameQuery = ""
    @FocusState private var searchingContactName: Bool
    @State private var matches: [ContactExportDestination] = []
    @State private var searched = false
    @State private var plan: ContactExportPlan?
    @State private var error: String?
    @State private var busy = false
    private var values: ContactExportValues {
        var available = ContactExportValues(person: person, today: Date())
        if let photo = available.photo, UIImage(data: photo) == nil { available.photo = nil }
        return available
    }
    private var selected: Set<ContactExportField> { fields.intersection(values.available) }
    private var canSearch: Bool {
        !selected.isEmpty && !nameQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        Form {
            if let plan {
                preview(plan)
            } else {
                selection
            }
        }
        .kinForm()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if searchingContactName && plan == nil {
                searchAction(inForm: false)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(KinTheme.background)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // Limited-to-limited access changes can still change the search results.
            if phase == .active, plan == nil, searched {
                matches = []; searched = false
                if contacts.hasAccess { search() }
            }
        }
    }

    private func searchAction(inForm: Bool) -> some View {
        KinFormAction(title: "Find existing contacts", primary: false, isDisabled: !canSearch,
                      inFormGroup: inForm, action: findContacts)
    }

    private var selection: some View {
        Group {
            Section {
                if values.available.isEmpty {
                    Text("There are no supported fields to export for this person.")
                }
                ForEach(ContactExportField.allCases.filter { values.available.contains($0) }) { field in
                    Toggle(field.title, isOn: Binding(get: { fields.contains(field) }, set: {
                        if $0 { fields.insert(field) } else { fields.remove(field) }
                    }))
                }
                if values.birthday == nil { Text("Birthday omitted: Kin only exports a known, exact birthday.").foregroundStyle(KinTheme.secondary) }
                if values.photo == nil { Text("No eligible photo to export.").foregroundStyle(KinTheme.secondary) }
            } header: { KinSectionHeading(text: personLabel) }
            .listRowBackground(KinTheme.editableFormRow)

            Section {
                if person.contactExportLink == nil {
                    KinFormAction(title: "Review a new contact",
                                        isDisabled: selected.isDisjoint(with: [.firstName, .lastName])) { prepareNew() }
                    if selected.isDisjoint(with: [.firstName, .lastName]) {
                        Text("Include a first or last name to create a contact.").foregroundStyle(KinTheme.secondary)
                    }
                } else if case .linked(let id, let container) = person.contactExportLink {
                    KinFormAction(title: "Review the linked contact", isDisabled: selected.isEmpty) {
                        prepareExisting(id, expectedAccount: container)
                    }
                    Text("Kin won’t create a second contact for this person. If the linked contact changed or is unavailable, find and confirm an existing contact below.")
                        .foregroundStyle(KinTheme.secondary)
                } else {
                    Text("A previous save couldn’t be verified. Check Contacts, then find and confirm the existing contact below. Kin won’t create another copy.")
                        .foregroundStyle(KinTheme.secondary)
                }
            } header: { KinSectionHeading(text: "Choose where to save") }
            .listRowBackground(KinTheme.editableFormRow)

            Section {
                Text("Choose the exact contact to update. Kin never matches people by name alone.")
                if contacts.isLimited {
                    ContactSettingsNotice(limited: true)
                }
                TextField("Contact name", text: $nameQuery)
                    .focused($searchingContactName)
                    .onChange(of: nameQuery) { matches = []; searched = false }
                    .submitLabel(.search)
                    .onSubmit(findContacts)
                if !searchingContactName {
                    searchAction(inForm: true).listRowSeparator(.hidden)
                }
                if searched && matches.isEmpty { Text("No accessible contacts match that search.") }
                ForEach(matches) { match in
                    let ambiguous = matches.filter { $0.distinguishingLabel == match.distinguishingLabel }.count > 1
                    Button {
                        prepareExisting(match.id, expectedAccount: match.account.id,
                                        expectedIdentity: match.distinguishingLabel)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            KinTitle(text: match.name, size: KinTitleSize.row)
                            Text(verbatim: match.account.title).foregroundStyle(KinTheme.secondary)
                            if !match.hints.isEmpty { Text(verbatim: match.hints).foregroundStyle(KinTheme.secondary) }
                            if ambiguous { Text("Can’t distinguish this from another match.").foregroundStyle(KinTheme.secondary) }
                        }.fixedSize(horizontal: false, vertical: true)
                    }.disabled(ambiguous || selected.isEmpty)
                }
            } header: { KinSectionHeading(text: "Update an existing contact") }
            .listRowBackground(KinTheme.editableFormRow)
        }.kinError($error)
    }

    private func preview(_ plan: ContactExportPlan) -> some View {
        Group {
            Section {
                if case .update(let current) = plan.target {
                    KinTitle(text: current.destination.name, size: KinTitleSize.row)
                    if !current.destination.hints.isEmpty { Text(verbatim: current.destination.hints) }
                    Text("Confirm this is the person you mean. Saving replaces only the fields shown below.")
                }
                Text("Account: \(plan.account.title)")
                Text("Contacts may sync these fields to this account’s service and other devices.")
                    .foregroundStyle(KinTheme.secondary)
            } header: { KinSectionHeading(text: plan.isNew ? "Review new contact" : "Review contact update") }
            .listRowBackground(KinTheme.editableFormRow)
            Section {
                ForEach(ContactExportField.allCases.filter { plan.fields.contains($0) }) { field in
                    fieldPreview(field, plan: plan)
                }
            } header: { KinSectionHeading(text: "Fields to save") }
            .listRowBackground(KinTheme.editableFormRow)
            Section {
                KinFormAction(title: plan.isNew ? "Confirm and create contact" : "Confirm and update contact",
                                    isDisabled: busy) { save(plan) }
                    .listRowSeparator(.hidden)
                KinFormAction(title: "Back to fields", primary: false, isDisabled: busy) { self.plan = nil }
            }
        }.kinError($error)
    }

    private func fieldPreview(_ field: ContactExportField, plan: ContactExportPlan) -> some View {
        let old: ContactExportCurrent? = if case .update(let existing) = plan.target { existing } else { nil }
        return VStack(alignment: .leading, spacing: 8) {
            KinSectionHeading(text: field.title)
            if let old {
                if field == .photo {
                    if old.photo != plan.values.photo { photo(old.photo, title: "Current photo") }
                } else {
                    let before = oldText(field, old: old)
                    let after = newText(field, values: plan.values)
                    Text(before == after ? "Already matches" : "Current: \(before)")
                        .foregroundStyle(KinTheme.secondary)
                    if field == .birthday && old.alternateBirthday != nil {
                        Text("The existing non-Gregorian birthday will be kept.")
                            .foregroundStyle(KinTheme.secondary)
                    }
                }
            }
            if field == .photo {
                photo(plan.values.photo, title: old == nil ? "Photo to export" : "Selected photo")
            } else { Text("Selected: \(newText(field, values: plan.values))") }
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func photo(_ data: Data?, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: 160, maxHeight: 160)
                    .accessibilityHidden(true)
            } else { Text(data == nil ? "No photo" : "Photo preview unavailable") }
        }
    }

    private func newText(_ field: ContactExportField, values: ContactExportValues) -> String {
        switch field {
        case .firstName: values.firstName
        case .lastName: values.lastName
        case .birthday: values.birthday?.formatted() ?? "Not saved"
        case .photo: ""
        }
    }

    private func oldText(_ field: ContactExportField, old: ContactExportCurrent) -> String {
        switch field {
        case .firstName: return old.destination.firstName.isEmpty ? "Not saved" : old.destination.firstName
        case .lastName: return old.destination.lastName.isEmpty ? "Not saved" : old.destination.lastName
        case .birthday:
            guard let date = old.birthday, let month = date.month, let day = date.day else { return "Not saved" }
            if let year = date.year {
                let civil = CivilDate(year: year, month: month, day: day)
                if civil.isValid { return civil.formatted() }
            }
            return "Month \(month), day \(day) (no recorded year)"
        case .photo: return ""
        }
    }

    private func prepareNew() {
        do { plan = makePlan(.create(try contacts.defaultAccount())) }
        catch { self.error = UserFacingError.message(error) }
    }

    private func prepareExisting(_ id: String, expectedAccount: String, expectedIdentity: String? = nil) {
        do {
            let current = try contacts.existing(id, fields: selected)
            guard current.destination.account.id == expectedAccount,
                  expectedIdentity == nil || current.destination.distinguishingLabel == expectedIdentity
            else { throw ContactExportError.reviewAgain }
            if store.people.contains(where: { $0.id != person.id && $0.contactExportLink == current.destination.link }) {
                throw ContactExportError.alreadyLinked
            }
            plan = makePlan(.update(current))
        } catch { self.error = UserFacingError.message(error) }
    }

    private func makePlan(_ target: ContactExportPlan.Target) -> ContactExportPlan {
        .init(personID: person.id, expectedLink: person.contactExportLink, target: target,
              fields: selected, values: values.selected(selected))
    }

    private func findContacts() {
        guard canSearch else { return }
        searchingContactName = false
        search()
    }

    private func search() {
        guard canSearch else { return }
        do { matches = try contacts.find(nameQuery); searched = true }
        catch { self.error = UserFacingError.message(error) }
    }

    private func save(_ plan: ContactExportPlan) {
        guard !busy, result == nil, !plan.fields.isEmpty else { return }
        busy = true
        defer { busy = false }
        var externalWriteStarted = false
        var saved = false
        do {
            let live = try store.person(plan.personID)
            guard live.contactExportLink == plan.expectedLink,
                  ContactExportValues(person: live, today: Date()).selected(plan.fields) == plan.values
            else { throw ContactExportError.reviewAgain }

            let expected: ContactExportLink?
            if plan.isNew {
                guard plan.expectedLink == nil, try contacts.defaultAccount() == plan.account else {
                    throw ContactExportError.reviewAgain
                }
                try store.recordContactExport(.pendingCreation, for: plan.personID, replacing: nil)
                expected = .pendingCreation
            } else {
                if case .update(let existing) = plan.target,
                   store.people.contains(where: { $0.id != plan.personID && $0.contactExportLink == existing.destination.link }) {
                    throw ContactExportError.alreadyLinked
                }
                expected = plan.expectedLink
            }
            _ = try store.person(plan.personID)
            externalWriteStarted = true
            let link = try contacts.save(plan)
            saved = true
            try store.recordContactExport(link, for: plan.personID, replacing: expected)
            result = plan.isNew ? "Created in Contacts" : "Updated in Contacts"
        } catch {
            if saved {
                result = "Saved in Contacts, but Kin couldn’t retain the link. Check Contacts before exporting again."
            } else if externalWriteStarted && plan.isNew {
                result = ContactExportError.unknownResult.localizedDescription
            } else {
                self.plan = nil
                self.error = (error as? ContactExportError)?.localizedDescription
                    ?? (error as? KinError)?.localizedDescription
                    ?? "Kin couldn’t finish saving this contact. Check the account and Contacts access, then review again."
            }
        }
    }
}

import SwiftUI

struct ContentView: View {
    let store: KinStore
    @State private var filter = PeopleFilterState()
    @State private var adding = false
    @State private var path = NavigationPath()
    @State private var savedPersonID: UUID?
    @State private var showingAbout = false
    @State private var today = Date()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    private var hits: [Person] { filter.results(store.people, names: store.names) }
    private var showsCategoryFilter: Bool { filter.hasCategories(store.people) }
    private var isSearching: Bool { filter.isSearching }
    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if hits.isEmpty {
                    if isSearching { noMatches }
                    else if filter.category != nil { emptyCategory }
                    else { emptyState }
                } else {
                    List(hits) { person in
                        let sideInset: CGFloat = filter.scope == .all ? 20 : 16
                        let family = FamilyIndexRow(person: person, store: store, today: today)
                        NavigationLink(value: person.id) {
                            if filter.scope == .yours {
                                HStack(spacing: 10) {
                                    family
                                    disclosureChevron
                                }
                            } else { allPeopleCard(person) }
                        }
                        .accessibilityLabel(Text(verbatim: filter.scope == .yours ? family.spokenSummary : allPeopleSummary(person)))
                        .navigationLinkIndicatorVisibility(.hidden)
                        .listRowInsets(EdgeInsets(top: 5, leading: sideInset, bottom: 5, trailing: sideInset))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }.listStyle(.plain)
                }
            }
            .kinForm().navigationTitle(filter.scope == .yours ? "Main list" : "All people").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $filter.query, isPresented: $filter.searching, placement: .navigationBarDrawer(displayMode: .always), prompt: filter.scope == .yours ? "Find people" : "Find all people")
            .safeAreaInset(edge: .top, spacing: 0) {
                if showsCategoryFilter { categoryFilter }
            }
            .onChange(of: showsCategoryFilter) { _, shown in
                if !shown { filter.category = nil }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if filter.scope == .yours { KinTitle(text: "Kin", size: KinTitleSize.brand).accessibilityAddTraits(.isHeader) }
                    else { KinTitle(text: "All people", size: KinTitleSize.card).accessibilityAddTraits(.isHeader) }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        if typeSize >= .xxLarge {
                            navigationMenuItems
                        } else {
                            ControlGroup { navigationMenuItems }
                        }
                        Divider()
                        Button("About", systemImage: "info.circle") { showingAbout = true }
                        Button("Data Management", systemImage: "externaldrive") { path.append(KinRoute.dataManagement) }
                    } label: { Image(systemName: "line.3.horizontal") }
                    .menuOrder(.fixed)
                    .accessibilityLabel("Navigation menu")
                    .accessibilityHint(filter.scope == .yours ? "Showing Main list" : "Showing All people")
                    .accessibilityIdentifier("people-menu")
                }
                ToolbarItem(placement: .primaryAction) { Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add person") }
            }
            .navigationDestination(for: UUID.self) { id in
                PersonDetail(store: store, personID: id, today: today, open: { path.append($0) }).id(id)
            }
            .navigationDestination(for: KinRoute.self) { route in
                switch route {
                case .dataManagement:
                    DataManagementView(store: store) {
                        path = NavigationPath(); filter.switchScope(.yours)
                    }
                case .familyTree(let center): FamilyTreeView(store: store, center: center, today: today)
                case .kinship(let subject, let relative):
                    KinshipExplanationView(store: store, subjectID: subject, relativeID: relative, today: today)
                case .compareKinship(let id):
                    PersonChooser(store: store, excluding: id, title: "Compare with",
                                  guidance: Text("Choose someone to see how the two are related. Choosing doesn’t change anything.")) {
                        path.append(KinRoute.kinship(subject: $0, relative: id))
                    }
                }
            }
            .sheet(isPresented: $adding, onDismiss: {
                if let id = savedPersonID {
                    savedPersonID = nil
                    path.append(id)
                }
            }) { NavigationStack { PersonEditor(store: store,onPersonSaved: { savedPersonID = $0 }) } }
            .sheet(isPresented: $showingAbout) { AboutKinView() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { today = Date() } }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in today = Date() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in today = Date() }
            .onChange(of: today) { _, date in store.refreshNames(on: date) }
        }.notebookAvailability(store)
    }
    private func showsLabelAge(_ person: Person) -> Bool {
        store.names.usesParentName(for: person) && AgeRules(calendar: .current).age(for: person.birthday, on: today) != nil
    }

    private func allPeopleSummary(_ person: Person) -> String {
        let name = store.names.displayName(for: person)
        guard showsLabelAge(person) else { return name }
        return name + ". " + spokenAgeOrGrade(AgeRules(calendar: .current).displayAge(for: person.birthday, on: today))
    }

    private func allPeopleCard(_ person: Person) -> some View {
        HStack(spacing: 12) {
            PersonRow(person: person, today: today, showsAge: showsLabelAge(person), names: store.names)
                .frame(maxWidth: .infinity, alignment: .leading)
            disclosureChevron
        }
        .padding(12)
        .kinPanel()
        .contentShape(Rectangle())
    }

    private var disclosureChevron: some View {
        Image(systemName: "chevron.right")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(KinTheme.secondary)
            .accessibilityHidden(true)
    }

    /// A native horizontal group at standard text sizes; the menu stays
    /// vertically legible when the user requests larger Dynamic Type.
    @ViewBuilder private var navigationMenuItems: some View {
        Toggle("Main List", systemImage: "list.bullet", isOn: scopeSelection(.yours))
        Toggle("All People", systemImage: "person.3", isOn: scopeSelection(.all))
        Button("Family Tree", systemImage: "tree") { path.append(KinRoute.familyTree(center: nil)) }
    }

    private func scopeSelection(_ scope: PeopleFilterState.Scope) -> Binding<Bool> {
        Binding(get: { filter.scope == scope }, set: { _ in switchScope(scope) })
    }

    private func switchScope(_ selection: PeopleFilterState.Scope) { filter.switchScope(selection) }
    private var categoryFilter: some View {
        Menu {
            Button("All", systemImage: filter.category == nil ? "checkmark" : "person.2") { filter.category = nil }
                .accessibilityAddTraits(filter.category == nil ? .isSelected : [])
            ForEach(Connection.allCases) { connection in
                Button(connection.rawValue.capitalized, systemImage: filter.category == connection ? "checkmark" : "person") { filter.category = connection }
                    .accessibilityAddTraits(filter.category == connection ? .isSelected : [])
            }
        } label: {
            Label(filter.category?.rawValue.capitalized ?? "All", systemImage: "line.3.horizontal.decrease")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .kinPanel(radius: KinRadius.card)
                .frame(maxWidth: .infinity)
        }
        .accessibilityLabel("Category filter")
        .accessibilityValue(filter.category?.rawValue.capitalized ?? "All")
        .accessibilityIdentifier("category-filter")
        .padding(.bottom, 6)
    }
    private var emptyCategory: some View {
        filteredEmptyState(title: Text("No people in this category"), image: "person.2",
            explanation: Text("No one matches the selected category. Tap \(FeatureReference.clearSearchAndFilters) to return to the \(FeatureReference.mainList) screen."))
    }
    private var emptyState: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image("notebook").renderingMode(.template).resizable().scaledToFit()
                    .foregroundStyle(KinTheme.accent).frame(width: 124, height: 124).accessibilityHidden(true)
                VStack(spacing: 12) {
                    Text(store.people.isEmpty ? "Keep your people close." : "Your main list is empty")
                        .kinTitleFont(KinTitleSize.brand, relativeTo: .largeTitle).foregroundStyle(KinTheme.text)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Group {
                        if store.people.isEmpty {
                            Text("Names, ages, and the little things you want to remember. A small, private notebook for the people in your life.")
                        } else {
                            Text("To put someone on the \(FeatureReference.mainList), open their profile from \(FeatureReference.allPeople), tap \(FeatureReference.edit), then turn on \(FeatureReference.showOnMainList).")
                        }
                    }.font(.body).foregroundStyle(KinTheme.secondary).multilineTextAlignment(.center)
                }.fixedSize(horizontal: false, vertical: true)
                if store.people.isEmpty {
                    KinFormAction(title: "Add your first person") { adding = true }
                } else {
                    Button { switchScope(.all) } label: {
                        Label("Browse all people", systemImage: "person.3").frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.bordered).controlSize(.large)
                }
                Label("Private, on your iPhone", systemImage: "lock")
                    .font(.caption).foregroundStyle(KinTheme.secondary)
            }.padding(28).padding(.top, 32).frame(maxWidth: 520).frame(maxWidth: .infinity)
        }
    }
    private var noMatches: some View {
        filteredEmptyState(title: Text("No matches"), image: "magnifyingglass",
            explanation: Text("Try another name, such as Alex Morgan. Tap \(FeatureReference.clearSearchAndFilters) to return to the \(FeatureReference.mainList) screen."),
            offersAllPeople: filter.scope == .yours)
    }
    private func filteredEmptyState(title: Text, image: String, explanation: Text,
                                    offersAllPeople: Bool = false) -> some View {
        GeometryReader { geometry in
            ScrollView {
                // Keep the complete explanation in scrollable content, including
                // when the keyboard and accessibility text leave a short viewport.
                VStack(spacing: 16) {
                    Image(systemName: image).font(.largeTitle).imageScale(.large).foregroundStyle(KinTheme.accent)
                        .accessibilityHidden(true)
                    title.kinTitleFont(KinTitleSize.profile, relativeTo: .title2).foregroundStyle(KinTheme.text)
                        .accessibilityAddTraits(.isHeader)
                    explanation.foregroundStyle(KinTheme.secondary)
                        .accessibilityIdentifier("filtered-empty-explanation")
                    if offersAllPeople {
                        KinFormAction(title: "Search all people", primary: false) { filter.scope = .all }
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }.accessibilityIdentifier("filtered-empty-content")
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            clearSearchAndFiltersButton.padding(16).background(KinTheme.background)
        }
    }
    private var clearSearchAndFiltersButton: some View {
        Button {
            filter.clearSearchAndFilters()
        } label: {
            ConfirmationLabel(title: "Clear search and filters", fillsWidth: true)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("clear-search-and-filters")
        .accessibilityHint("Clears the search and category filter and returns to the Main list.")
    }
}
/// Index previews follow explicit parent links only; partner links imply no children.
struct FamilyIndexRow: View {
    let person: Person
    let store: KinStore
    let today: Date
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var adultSize = 40.0
    @ScaledMetric(relativeTo: .body) private var childSize = KinTheme.childDiscDiameter
    private var rules: AgeRules { AgeRules(calendar: .current) }
    private let childPreviewLimit = 4
    private let petPreviewLimit = 4
    private var pets: [Pet] { store.pets(on: person.id) }
    private var previewRowLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .top, spacing: KinSpacing.m))
    }
    private var previewColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: KinSpacing.m, alignment: .topLeading),
              count: typeSize.isAccessibilitySize ? 1 : 2)
    }
    private var children: [Person] {
        let ids = Set(store.parentLinks.filter { $0.parentID == person.id }.map(\.childID))
        return store.people.filter { ids.contains($0.id) }.sorted { $0.reference < $1.reference }
    }
    private var partners: [Person] {
        let ids = Set(store.partnerLinks.filter { ($0.firstID == person.id || $0.secondID == person.id) && $0.status == .current }.map { $0.other(than: person.id) })
        return store.people.filter { ids.contains($0.id) }.sorted { $0.reference < $1.reference }
    }
    private var partnerSummary: String? {
        guard !partners.isEmpty else { return nil }
        return (partners.count == 1 ? "Partner: " : "Partners: ") + partners.map { store.names.displayName(for: $0) }.joined(separator: ", ")
    }

    var spokenSummary: String {
        var details = [store.names.displayName(for: person)]
        if rules.age(for: person.birthday, on: today) != nil {
            details.append(spokenAgeOrGrade(rules.displayAge(for: person.birthday, on: today)))
        }
        if let partnerSummary { details.append(partnerSummary) }
        let children = children
        for child in children.prefix(childPreviewLimit) {
            var preview = [store.names.displayName(for: child, parentID: person.id),
                           spokenAgeOrGrade(rules.displayAge(for: child.birthday, on: today))]
            if let grade = rules.grade(for: child.birthday, on: today) {
                preview.append(spokenAgeOrGrade(grade))
            }
            details.append(preview.joined(separator: ", "))
        }
        if children.count > childPreviewLimit {
            let remaining = children.count - childPreviewLimit
            details.append(remaining == 1 ? "1 more child" : "\(remaining) more children")
        }
        if !pets.isEmpty {
            details.append("Pets")
            for pet in pets.prefix(petPreviewLimit) {
                var preview = [pet.name, pet.species.title]
                if let age = petAge(pet) {
                    if case .estimated = pet.age { preview.append("Estimated age: \(age)") }
                    else { preview.append(spokenAgeOrGrade(age)) }
                }
                details.append(preview.joined(separator: ", "))
            }
            if pets.count > petPreviewLimit { details.append(morePets) }
        }
        return details.joined(separator: ". ")
    }

    private var morePets: String {
        let remaining = pets.count - petPreviewLimit
        return remaining == 1 ? "1 more pet" : "\(remaining) more pets"
    }

    private func petAge(_ pet: Pet) -> String? {
        switch pet.age {
        case .unknown: return nil
        case .exact(let birthday):
            let exact = Birthday.exact(birthday)
            guard rules.age(for: exact, on: today) != nil else { return nil }
            return rules.displayAge(for: exact, on: today)
        case .estimated(let stage): return stage.title
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KinSpacing.m) {
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: KinSpacing.m)) : AnyLayout(HStackLayout(spacing: KinSpacing.m))) {
                PersonAvatar(person: person, today: today, size: adultSize)
                VStack(alignment: .leading, spacing: KinSpacing.xxs) {
                    nameAndAge(person, isPreview: false)
                    if let partnerSummary {
                        Text(verbatim: partnerSummary)
                            .font(.subheadline).foregroundStyle(KinTheme.secondary)
                    }
                }.fixedSize(horizontal: false, vertical: true)
            }
            childPreviews
            if !pets.isEmpty { petPreviews }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .kinPanel()
    }

    @ViewBuilder private func displayName(_ subject: Person, isPreview: Bool) -> some View {
        let title = store.names.displayName(for: subject, parentID: isPreview ? person.id : nil)
        if isPreview {
            Text(verbatim: title).font(.subheadline.weight(.semibold))
                .foregroundStyle(KinTheme.text)
        } else {
            KinTitle(text: title, size: KinTitleSize.card)
                .foregroundStyle(KinTheme.text)
                .background(KinTheme.surface)
        }
    }

    /// Keep each parenthesized age together, moving it below the name when needed.
    @ViewBuilder private func nameAndAge(_ subject: Person, isPreview: Bool) -> some View {
        let name = displayName(subject, isPreview: isPreview)
        if let age = rules.mainListAge(for: subject.birthday, on: today) {
            let label = Text(verbatim: age)
                .font(isPreview ? .caption : .subheadline)
                .foregroundStyle(KinTheme.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: KinSpacing.xs) { name; label }
                    .fixedSize()
                VStack(alignment: .leading, spacing: KinSpacing.xxs) { name; label }
            }
        } else {
            name
            if isPreview {
                Text(verbatim: rules.displayAge(for: subject.birthday, on: today))
                    .font(.caption).foregroundStyle(KinTheme.secondary)
            }
        }
    }

    @ViewBuilder private var childPreviews: some View {
        let all = children
        let visible = all.prefix(childPreviewLimit)
        // An unpaired child has the full card width for their name and age.
        let pairs = visible.prefix(visible.count - visible.count % 2)
        if !pairs.isEmpty {
            // Give each name the whole column before switching to a single column.
            let layout = typeSize == .xxLarge || typeSize == .xxxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: KinSpacing.xs))
                : previewRowLayout
            LazyVGrid(columns: previewColumns, alignment: .leading, spacing: KinSpacing.m) {
                ForEach(pairs) { childPreview($0, layout: layout) }
            }
        }
        if visible.count > pairs.count, let last = visible.last {
            // Keep the unpaired preview's accessibility identifier local to its cell.
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .topLeading)], alignment: .leading) {
                childPreview(last, layout: previewRowLayout)
            }
        }
        if all.count > visible.count {
            Text("+\(all.count - visible.count) more").font(.caption).foregroundStyle(KinTheme.secondary)
        }
    }

    private func childPreview(_ child: Person, layout: AnyLayout) -> some View {
        layout {
            PersonAvatar(person: child, today: today, size: childSize, colorByGender: true)
                .frame(width: adultSize)
            VStack(alignment: .leading, spacing: KinSpacing.xxs) {
                nameAndAge(child, isPreview: true)
                if let grade = rules.grade(for: child.birthday, on: today) {
                    SchoolGradeLabel(grade: grade).font(.caption).foregroundStyle(KinTheme.secondary)
                }
            }.fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("child-preview-" + child.id.uuidString)
    }

    private var petPreviews: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(KinTheme.divider).frame(height: 1)
            LazyVGrid(columns: previewColumns, alignment: .leading, spacing: 10) {
                ForEach(pets.prefix(petPreviewLimit)) { pet in
                    previewRowLayout {
                        PetBadge(preset: pet.species.preset)
                            .frame(width: adultSize)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: pet.name).font(.subheadline.weight(.semibold))
                                .foregroundStyle(KinTheme.text)
                            Text(verbatim: [pet.species.title, petAge(pet)].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(KinTheme.secondary)
                        }.fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if pets.count > petPreviewLimit {
                Text(verbatim: morePets).font(.caption).foregroundStyle(KinTheme.secondary)
            }
        }
    }
}
struct PersonAvatar: View {
    let person: Person
    let today: Date
    var size: CGFloat = 48
    var colorByGender = false
    var body: some View {
        let age = AgeRules(calendar: .current).age(for: person.birthday, on: today)
        InitialAvatar(first: person.firstName ?? "", last: person.lastName ?? "",
                      photo: person.visiblePhoto(on: today), gender: person.gender, size: size,
                      colorByGender: colorByGender || (age.map { $0 < 18 } ?? false))
    }
}
struct PersonRow: View {
    let person: Person
    let today: Date
    var showsAge = true
    var names = PersonNames()
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))) {
            PersonAvatar(person: person, today: today)
            VStack(alignment: .leading, spacing: 5) {
                KinTitle(text: names.displayName(for: person), size: KinTitleSize.row)
                if showsAge { Text(AgeRules(calendar: .current).displayAge(for: person.birthday, on: today)).font(.subheadline).foregroundStyle(KinTheme.secondary) }
            }
        }.padding(.vertical, 8)
    }
}
private struct AboutKinView: View {
    @Environment(\.dismiss) private var dismiss
    private let appVersion = AppVersion()
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        VStack(spacing: 14) {
                            Image("KinLogo").resizable().scaledToFit()
                                .frame(width: 74, height: 74)
                                .clipShape(RoundedRectangle(cornerRadius: 16)) // design-exception: app icon mask, ~22% of the 74 pt logo
                                .accessibilityHidden(true)
                            Text(appVersion.displayText)
                                .font(.subheadline)
                                .foregroundStyle(KinTheme.secondary)
                                .accessibilityLabel(appVersion.accessibilityLabel)
                            HStack(spacing: 8) {
                                Image(systemName: "heart.fill")
                                    .foregroundStyle(KinTheme.ink(.female))
                                    .accessibilityHidden(true)
                                Text("Made by an indie developer, coded by AIs")
                                    .fixedSize(horizontal: false, vertical: true)
                                    .foregroundStyle(KinTheme.secondary)
                            }
                            .font(.subheadline.weight(.semibold))
                            .padding(.top, 6)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)

                        Divider()
                        VStack(alignment: .leading, spacing: 12) {
                            KinSectionHeading(text: "Privacy & data")
                            Link(destination: URL(string: "https://www.intriguingideas.com/kin-privacy-policy")!) {
                                HStack {
                                    Text("Privacy Policy")
                                    Spacer()
                                    Image(systemName: "arrow.up.right")
                                        .accessibilityHidden(true)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .frame(minHeight: 44)
                                .background(KinTheme.field, in: RoundedRectangle(cornerRadius: KinRadius.panel))
                            }
                            .accessibilityHint("Opens the Kin Privacy Policy in your browser")
                            .accessibilityIdentifier("about-privacy-policy")
                            .id("privacy-policy")
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            KinSectionHeading(text: "Name-based gender suggestions")
                            Text("Optional name-based gender suggestions use an offline lookup derived from U.S. Social Security Administration data (CC0). Recorded application sex associations do not establish anyone’s identity. SSA does not endorse Kin.")
                                .font(.footnote)
                                .foregroundStyle(KinTheme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 28)
                    .padding(.bottom, 24)
                }
                .task {
                    #if DEBUG
                    let arguments = ProcessInfo.processInfo.arguments
                    if arguments.contains("--kin-preview") && arguments.contains("--about-bottom") {
                        proxy.scrollTo("privacy-policy", anchor: .bottom)
                    }
                    #endif
                }
            }
            .kinForm()
            .kinNavigationTitle("About Kin")
            .toolbar {
                SheetEditActions(confirmTitle: "Done", confirm: { dismiss() })
            }
        }
        #if DEBUG
        .presentationDetents(ProcessInfo.processInfo.arguments.contains("--kin-preview") && ProcessInfo.processInfo.arguments.contains("--about-compact") ? [.height(420)] : [.large])
        #endif
    }
}

#if DEBUG
import SwiftUI

/// Renders the same controls as Kin without opening a notebook or Contacts.
struct KinDesignGallery: View {
    @State private var largestText = false
    @State private var sheetPresented = false
    @State private var birthday = Date()
    @State private var query = ""
    @State private var showDestructiveAlert = false
    @State private var lastAction: String?
    @State private var exampleFamily: KinStore?

    var body: some View {
        NavigationStack {
            Form { Group {
                Section {
                    Toggle("Largest accessibility text", isOn: $largestText)
                } footer: {
                    Text("These examples don’t change any saved data.")
                }
                Section {
                    KinFormAction(title: "Review contact") { lastAction = "Primary action" }
                    KinFormAction(title: "Find existing contacts", primary: false) { lastAction = "Secondary action" }
                    KinFormAction(title: "Review a new contact", isDisabled: true) {}
                } header: {
                    KinSectionHeading(text: "Form actions")
                }
                Section {
                    RelationshipProfileAction(title: "Add child", systemImage: "plus") { lastAction = "Add child" }
                    RelationshipProfileAction(title: "Compare with someone", systemImage: "arrow.left.arrow.right") {
                        lastAction = "Compare with someone"
                    }
                    RelationshipProfileAction(title: "View family tree", systemImage: "tree") { lastAction = "View family tree" }
                } header: {
                    KinSectionHeading(text: "Grouped profile buttons")
                }
                Section {
                    HStack(spacing: 12) {
                        PetBadge(preset: .dog)
                        Text("Dog")
                    }
                    HStack(spacing: 12) {
                        PetBadge(preset: .turtle)
                        Text("Turtle")
                    }
                } header: {
                    KinSectionHeading(text: "Pet badges")
                }
                if let exampleFamily, let person = exampleFamily.people.first(where: \.isListed) {
                    Section {
                        FamilyIndexRow(person: person, store: exampleFamily, today: Date())
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    } header: {
                        KinSectionHeading(text: "Main list ages")
                    }
                }
                Section {
                    HStack(spacing: 12) {
                        FamilyTreeNode(person: Person(firstName: "Synthetic", lastName: "Center", gender: .female),
                                       label: "You", isCenter: true, today: Date())
                        FamilyTreeNode(person: Person(firstName: "Synthetic Relative With A Long Name"),
                                       label: "First cousin once removed", today: Date())
                    }
                } header: {
                    KinSectionHeading(text: "Family tree nodes")
                }
                Section {
                    FamilyTreeKeyRow(sample: .line(.parent(.unspecified), vertical: true),
                                     title: "Parent, type not specified", detail: "Solid line with a question mark")
                    FamilyTreeKeyRow(sample: .line(.partner(.former), vertical: false),
                                     title: "Former partner", detail: "Dashed orange line")
                    FamilyTreeKeyRow(sample: .noParents, title: "No parents recorded", detail: "Short dotted line above their card")
                } header: {
                    KinSectionHeading(text: "Family tree line key")
                }
                Section {
                    KinFormAction(title: "Remove relationship", role: .destructive) { showDestructiveAlert = true }
                    KinFormAction(title: "Delete All People…", role: .destructive, systemImage: "trash") { showDestructiveAlert = true }
                } header: {
                    KinSectionHeading(text: "Destructive actions")
                }
                Section {
                    RelationshipProfileAction(title: "Preview sheet toolbar", systemImage: "rectangle.topthird.inset.filled") {
                        sheetPresented = true
                    }
                } header: {
                    KinSectionHeading(text: "Sheet actions")
                }
                KinGalleryChildNames()
                Section {
                    ProfileIdentity(person: Person(firstName: "Jordan", lastName: "Park"), today: Date())
                        .listRowBackground(Color.clear)
                } header: {
                    KinSectionHeading(text: "Profile identity")
                }
                Section {
                    ProfileEditableRow {
                        Text("Jordan Park and Sam Lee are recorded as partners.")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } edit: {
                        RelationshipEditAction(personName: "Sam Lee") { lastAction = "Edit relationship" }
                    }
                } header: {
                    KinSectionHeading(text: "Relationship editing")
                }
                Section {
                    FamilyTreeActionBar(personName: "Jordan Park", kinds: [.parent, .partner, .child]) {
                        lastAction = $0.title
                    }
                    .listRowInsets(EdgeInsets())
                } header: {
                    KinSectionHeading(text: "Family tree shortcuts")
                }
                // Foundations follow the components so the component examples stay
                // on screen at launch, where DesignGalleryUITests checks them.
                KinGalleryFoundations()
                if let lastAction {
                    Section {
                        Text(verbatim: "Previewed: " + lastAction)
                    }
                }
            }.listRowBackground(KinTheme.editableFormRow) }
            .kinForm()
            .kinNavigationTitle("Kin design gallery")
            .sheet(isPresented: $sheetPresented) {
                NavigationStack {
                    Form {
                        Section {
                            NavigationLink("Birthday") {
                                DatePicker("Birthday", selection: $birthday, displayedComponents: .date)
                                    .datePickerStyle(.wheel).labelsHidden()
                                    .kinBirthdayWheel()
                            }
                            NavigationLink("Other parent") {
                                List {
                                    if query.isEmpty || "Synthetic Example".localizedStandardContains(query) {
                                        KinTitle(text: "Synthetic Example", size: KinTitleSize.row)
                                            .listRowBackground(KinTheme.editableFormRow)
                                    }
                                }
                                .kinForm().kinNavigationTitle("Other parent")
                                .kinSearch(query: $query)
                            }
                        } footer: {
                            Text("Check that Cancel stays legible on dark glass while scrolling and Save stands out in clay.")
                        }.listRowBackground(KinTheme.editableFormRow)
                    }
                        .kinForm()
                        .kinNavigationTitle("Sample editor")
                        .toolbarBackground(KinTheme.background, for: .navigationBar)
                        .toolbarBackground(.visible, for: .navigationBar)
                        .toolbar {
                            SheetEditActions(cancel: { finishSheet("Cancel") }, confirm: { finishSheet("Save") })
                        }
                }
                .dynamicTypeSize(largestText ? .accessibility5 : .large)
            }
            .alert("Remove relationship?", isPresented: $showDestructiveAlert) {
                Button("Remove relationship", role: .destructive) { lastAction = "Destructive action" }
                    .kinDestructiveText()
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This is only a preview. Nothing will be deleted.")
            }
        }
        .dynamicTypeSize(largestText ? .accessibility5 : .large)
        .task {
            if exampleFamily == nil { exampleFamily = try? DevelopmentPreview.mainListAgesNotebook() }
        }
        .preferredColorScheme(.dark)
    }

    private func finishSheet(_ action: String) {
        lastAction = action
        sheetPresented = false
    }
}

private struct KinGalleryChildNames: View {
    private let parent = Person(firstName: "Katie")
    private let sibling = Person(firstName: "Riley", birthday: .exact(CivilDate(year: 2014, month: 1, day: 1)))
    private let child = Person(birthday: .exact(CivilDate(year: 2018, month: 1, day: 1)))
    @State private var selection: Int?

    var body: some View {
        let today = CivilDate(year: 2026, month: 3, day: 1).pickerDate
        let links = [ParentLink(parentID: parent.id, childID: sibling.id),
                     ParentLink(parentID: parent.id, childID: child.id, childOrder: selection)]
        let names = PersonNames(people: [parent, sibling, child], parentLinks: links, today: today)
        Section {
            PersonRow(person: child, today: today, names: names)
            FamilyTreeNode(person: child, label: "Child", today: today, names: names)
            if let order = names.order(for: parent.id) {
                ChildOrderPicker(parentName: names.parentName(for: parent), childID: child.id,
                                 order: order, selection: $selection)
            }
        } header: {
            KinSectionHeading(text: "Child without a first name")
        }
    }
}

/// Live specimens of the tokens in Theme.swift, documented in Development/DesignSystem.md.
private struct KinGalleryFoundations: View {
    private let colors: [(String, AnyShapeStyle, String)] = [
        ("background", AnyShapeStyle(KinTheme.background), "Screen base under the backdrop"),
        ("surface", AnyShapeStyle(KinTheme.surface), "Form rows, grouped buttons and panel start"),
        ("field", AnyShapeStyle(KinTheme.field), "Inline fields and panel end"),
        ("border", AnyShapeStyle(KinTheme.border), "Panel and card outlines"),
        ("divider", AnyShapeStyle(KinTheme.divider), "Rules inside cards and button groups"),
        ("text", AnyShapeStyle(KinTheme.text), "Primary ink"),
        ("secondary", AnyShapeStyle(KinTheme.secondary), "Subtitles, ages, labels"),
        ("helperText", AnyShapeStyle(KinTheme.helperText), "Footers and helper text"),
        ("accent", AnyShapeStyle(KinTheme.accent), "Tint, links, grouped buttons, selection, center node"),
        ("destructive", AnyShapeStyle(KinTheme.destructive), "Delete and remove only"),
        ("clay", AnyShapeStyle(KinTheme.clay), "Default adult avatars and primary buttons"),
        ("panel", AnyShapeStyle(KinTheme.panel), "kinPanel() and secondary buttons"),
        ("petDisc", AnyShapeStyle(KinTheme.petDisc), "Pet badges")
    ]
    private let titleSizes: [(String, CGFloat)] = [
        ("brand", KinTitleSize.brand), ("profile", KinTitleSize.profile), ("card", KinTitleSize.card),
        ("row", KinTitleSize.row), ("section", KinTitleSize.section), ("compact", KinTitleSize.compact)
    ]
    private let spacing: [(String, CGFloat)] = [
        ("xxs", KinSpacing.xxs), ("xs", KinSpacing.xs), ("s", KinSpacing.s), ("m", KinSpacing.m),
        ("l", KinSpacing.l), ("xl", KinSpacing.xl), ("xxl", KinSpacing.xxl)
    ]
    private let radii: [(String, CGFloat)] = [
        ("control", KinRadius.control), ("node", KinRadius.node), ("panel", KinRadius.panel), ("card", KinRadius.card)
    ]

    var body: some View {
        Section {
            ForEach(colors, id: \.0) { name, style, role in
                HStack(spacing: KinSpacing.m) {
                    RoundedRectangle(cornerRadius: KinRadius.control).fill(style)
                        .overlay { RoundedRectangle(cornerRadius: KinRadius.control).strokeBorder(KinTheme.border) }
                        .frame(width: KinSize.minimumTapTarget, height: KinSize.minimumTapTarget)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: KinSpacing.xxs) {
                        Text(verbatim: "KinTheme." + name).font(.subheadline.weight(.semibold))
                        Text(verbatim: role).font(.caption).foregroundStyle(KinTheme.secondary)
                    }
                }
            }
        } header: {
            KinSectionHeading(text: "Color")
        }
        Section {
            ForEach(titleSizes, id: \.0) { name, size in
                VStack(alignment: .leading, spacing: KinSpacing.xxs) {
                    KinTitle(text: "Synthetic Example", size: size)
                    Text(verbatim: "KinTitleSize.\(name) · \(Int(size)) pt").font(.caption).foregroundStyle(KinTheme.secondary)
                }
            }
            SectionLabel(text: "Section label")
            Text(verbatim: "Body text uses the system font in KinTheme.text").font(.body)
            Text(verbatim: "Subtitles use .subheadline or .caption in KinTheme.secondary")
                .font(.subheadline).foregroundStyle(KinTheme.secondary)
        } header: {
            KinSectionHeading(text: "Type")
        }
        Section {
            ForEach(spacing, id: \.0) { name, value in
                HStack(spacing: KinSpacing.m) {
                    Rectangle().fill(KinTheme.accent).frame(width: value, height: KinSpacing.l)
                        .accessibilityHidden(true)
                    Text(verbatim: "KinSpacing.\(name) · \(Int(value)) pt").font(.subheadline)
                }
            }
        } header: {
            KinSectionHeading(text: "Spacing")
        }
        Section {
            ForEach(radii, id: \.0) { name, value in
                HStack(spacing: KinSpacing.m) {
                    Color.clear.frame(width: 64, height: KinSize.minimumTapTarget)
                        .kinPanel(radius: value).accessibilityHidden(true)
                    Text(verbatim: "KinRadius.\(name) · \(Int(value)) pt").font(.subheadline)
                }
            }
        } header: {
            KinSectionHeading(text: "Corner radius")
        }
        Section {
            HStack(alignment: .bottom, spacing: KinSpacing.m) {
                InitialAvatar(first: "Synthetic", last: "Adult", size: 48)
                InitialAvatar(first: "Synthetic", last: "Girl", gender: .female, size: KinTheme.childDiscDiameter, colorByGender: true)
                InitialAvatar(first: "Synthetic", last: "Boy", gender: .male, size: KinTheme.childDiscDiameter, colorByGender: true)
                InitialAvatar(first: "Synthetic", last: "Child", size: KinTheme.childDiscDiameter, colorByGender: true)
                PetBadge(preset: .cat)
            }
            Text("The family tree and child previews use blue for male, pink for female and cream for other or unspecified. Adult initials elsewhere use clay. Pets use brown badges.")
                .font(.caption).foregroundStyle(KinTheme.secondary)
        } header: {
            KinSectionHeading(text: "Avatars and badges")
        }
    }
}
#endif

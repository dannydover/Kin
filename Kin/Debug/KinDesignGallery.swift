#if DEBUG
import SwiftUI

/// Renders the same controls as Kin without opening a notebook or Contacts.
struct KinDesignGallery: View {
    @State private var largestText = false
    @State private var sheetPresented = false
    @State private var showDestructiveAlert = false
    @State private var lastAction: String?

    var body: some View {
        NavigationStack {
            Form {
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
                    RelationshipProfileAction(title: "Add child", systemImage: "plus") { lastAction = "Profile action" }
                } header: {
                    KinSectionHeading(text: "Profile actions")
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
                if let lastAction {
                    Section {
                        Text(verbatim: "Previewed: " + lastAction)
                    }
                }
            }
            .kinForm()
            .navigationTitle("Kin design gallery").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $sheetPresented) {
                NavigationStack {
                    Form { Text("Save and Cancel use Kin’s standard sheet toolbar.") }
                        .kinForm()
                        .navigationTitle("Sample editor").navigationBarTitleDisplayMode(.inline)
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
        .preferredColorScheme(.dark)
    }

    private func finishSheet(_ action: String) {
        lastAction = action
        sheetPresented = false
    }
}
#endif

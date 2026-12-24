import SwiftUI

/// Data management explains scope; only the separate destructive confirmation can commit.
struct DataManagementView: View {
    let store: KinStore
    let onDeleted: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var confirming = false
    @State private var completed = false
    @State private var error: String?
    var body: some View {
        Form {
            Section {
                KinCard {
                    (typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: KinSpacing.m))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: KinSpacing.m))) {
                        Image(systemName: "lock.square")
                            .font(.largeTitle)
                            .foregroundStyle(KinTheme.accent)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: KinSpacing.xs) {
                            KinTitle(text: "Your Notebook", size: KinTitleSize.row)
                            Text("Your people and relationships are stored on this iPhone.")
                                .font(.subheadline).foregroundStyle(KinTheme.secondary)
                            Text(store.people.isEmpty ? "No people saved in this notebook." : "\(store.people.count) \(store.people.count == 1 ? "person" : "people") saved in this notebook.")
                                .font(.caption).foregroundStyle(KinTheme.secondary)
                                .accessibilityIdentifier("delete-all-count")
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            Section {
                VStack(alignment: .leading, spacing: KinSpacing.s) {
                    Text("Delete every person saved in this Kin notebook, including people not on the \(FeatureReference.mainList), and all their relationships, notes, photos, and pet records.")
                    Text("This affects only this notebook on this device. It keeps unrelated settings, source Contacts, external copies and backups. There is no undo in Kin.")
                }
                .font(.subheadline)
                .foregroundStyle(KinTheme.helperText)
                .fixedSize(horizontal: false, vertical: true)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                KinFormAction(title: "Delete All People…", isDisabled: store.people.isEmpty || !store.isReady || completed,
                              role: .destructive, systemImage: "trash") { confirming = true }
                    .accessibilityIdentifier("review-delete-all")
            } header: { KinSectionHeading(text: "Delete Data") }
        }
        .kinForm().kinNavigationTitle("Data Management")
        .alert("Delete all people?", isPresented: $confirming) {
            Button("Delete all people", role: .destructive) { delete() }
                .kinDestructiveText().accessibilityIdentifier("confirm-delete-all")
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Permanently delete every saved person in this Kin notebook, including people not on the \(FeatureReference.mainList), and their relationships, notes, photos, and pet records? Contacts, external copies, backups and unrelated settings are kept. There is no undo in Kin.")
        }
        .kinError($error).notebookAvailability(store)
    }
    private func delete() {
        guard !completed else { return }
        do {
            try store.deleteAllPeople()
            completed = true
            onDeleted()
        } catch {
            self.error = "Kin couldn’t confirm the deletion. Reopen your notebook to check what remains before trying again."
        }
    }
}

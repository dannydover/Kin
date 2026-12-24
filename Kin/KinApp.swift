import SwiftUI
import UIKit
import Combine

@main
struct KinApp: App {
    @UIApplicationDelegateAdaptor(NotebookLifecycle.self) private var lifecycle
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--kin-design-gallery") {
                KinDesignGallery()
            } else {
                NotebookRoot(lifecycle: lifecycle)
            }
            #else
            NotebookRoot(lifecycle: lifecycle)
            #endif
        }
    }
}

/// Observe the same delegate instance inside the scene's view graph.
private struct NotebookRoot: View {
    @ObservedObject var lifecycle: NotebookLifecycle
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: KinStore?
    @State private var loadError: String?
    var body: some View {
        Group {
            if let store {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--kin-preview") && ProcessInfo.processInfo.arguments.contains("relationship-action-control") {
                    RelationshipActionAuditPreview()
                } else { ContentView(store: store) }
                #else
                ContentView(store: store)
                #endif
            }
            else if !lifecycle.isAvailable {
                ContentUnavailableView("Notebook locked", systemImage: "lock", description: Text("Unlock your iPhone to open Kin."))
            }
            else if let loadError {
                ContentUnavailableView {
                    Label("Your notebook couldn’t open", systemImage: "book.closed")
                } description: {
                    Text(loadError)
                } actions: { Button("Try Again") { load() } }
            } else { ProgressView("Opening Kin…") }
        }
        .preferredColorScheme(.dark).tint(KinTheme.accent)
        .background { KinBackdrop() }
        .task {
            // Delegate construction can precede UIKit's initial availability.
            lifecycle.refresh()
            if store == nil { load() }
        }
        .onChange(of: lifecycle.isAvailable) { _, available in
            if available && store == nil { load() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                lifecycle.refresh()
                if store == nil { load() }
            }
        }
    }
    private func load() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        let fixtureSelection: String?
        do { fixtureSelection = try SyntheticNotebookFixture.selection(arguments: arguments) }
        catch {
            loadError = "Kin couldn’t open this test notebook. Your saved notebook hasn’t been opened."
            return
        }
        if arguments.contains("--kin-preview") {
            do {
                if let index = arguments.firstIndex(of: "--kin-preview"), arguments.indices.contains(index + 1) {
                    switch arguments[index + 1] {
                    case "babies": store = try DevelopmentPreview.babyNotebook()
                    case "main-list-ages": store = try DevelopmentPreview.mainListAgesNotebook()
                    case "index-alignment": store = try DevelopmentPreview.indexAlignmentNotebook()
                    case "index-pets": store = try DevelopmentPreview.indexAlignmentNotebook(includePets: true)
                    case "index-shared-pet": store = try DevelopmentPreview.indexAlignmentNotebook(includePets: true, shareDog: true)
                    case "relationships": store = try DevelopmentPreview.relationshipNotebook()
                    case "import-preservation": store = try DevelopmentPreview.importPreservationNotebook()
                    case "filter-fixture": store = try DevelopmentPreview.filterNotebook()
                    case "family-tree": store = try DevelopmentPreview.familyTreeNotebook()
                    case "identity-card": store = try DevelopmentPreview.identityCardNotebook()
                    case "relationship-actions": store = try DevelopmentPreview.relationshipActionsNotebook()
                    case "relationships-empty": store = try DevelopmentPreview.relationshipNotebook(onlySource: true)
                    case "delete-failure": store = try DevelopmentPreview.relationshipNotebook(failDeletion: true)
                    default: store = try KinStore(inMemory: true)
                    }
                } else { store = try KinStore(inMemory: true) }
                loadError = nil
            } catch { loadError = UserFacingError.message(error, opening: true) }
            return
        }
        if let index = arguments.firstIndex(of: "--kin-test-notebook") {
            guard arguments.indices.contains(index + 1), let token = UUID(uuidString: arguments[index + 1]) else {
                loadError = "Kin couldn’t open this test notebook. Your saved notebook hasn’t been opened."
                return
            }
            do {
                let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
                let url = root.appendingPathComponent("KinTestNotebooks").appendingPathComponent(token.uuidString).appendingPathComponent("Kin.sqlite")
                let notebook = try KinStore(storeURL: url, protectedDataAvailable: { UIApplication.shared.isProtectedDataAvailable })
                if let fixtureSelection {
                    try SyntheticNotebookFixture.seed(fixtureSelection, token: token, store: notebook)
                }
                store = notebook; lifecycle.store = notebook; loadError = nil
            } catch { loadError = UserFacingError.message(error, opening: true) }
            return
        }
        #endif
        guard lifecycle.isAvailable else { loadError = nil; return }
        do {
            let notebook = try KinStore(protectedDataAvailable: { UIApplication.shared.isProtectedDataAvailable })
            store = notebook
            lifecycle.store = notebook
            loadError = nil
        }
        catch {
            if !UIApplication.shared.isProtectedDataAvailable {
                lifecycle.refresh()
                loadError = nil
            } else { loadError = UserFacingError.message(error, opening: true) }
        }
    }
}

/// UIKit delegate callbacks run on the main actor, alongside every context save.
/// Close synchronously during the warning, rather than queueing work after lock.
@MainActor final class NotebookLifecycle: NSObject, UIApplicationDelegate, ObservableObject {
    @Published private(set) var isAvailable = UIApplication.shared.isProtectedDataAvailable
    weak var store: KinStore?

    override convenience init() {
        self.init(notificationCenter: .default)
    }

    init(notificationCenter center: NotificationCenter) {
        super.init()
        // A direct swipe into the switcher can leave the scene inactive without
        // backgrounding it. Keep the cover until the scene is interactive again.
        center.addObserver(self, selector: #selector(coverNotebook), name: UIScene.willDeactivateNotification, object: nil)
        center.addObserver(self, selector: #selector(coverNotebook), name: UIScene.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(revealNotebook), name: UIScene.didActivateNotification, object: nil)
    }

    // UIKit snapshots the entire window, including any presented editor. Keep
    // unsaved drafts in place and cover them synchronously, scene by scene.
    @objc private func coverNotebook(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        for window in scene.windows where !window.isHidden && window.windowLevel == .normal {
            // Keyboard suggestions can echo text above the app's own window.
            window.endEditing(true)
            NotebookSnapshotCover.show(in: window)
        }
    }

    @objc private func revealNotebook(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        for window in scene.windows { NotebookSnapshotCover.hide(in: window) }
    }

    func applicationProtectedDataWillBecomeUnavailable(_ application: UIApplication) {
        isAvailable = false
        store?.suspend()
    }
    func applicationProtectedDataDidBecomeAvailable(_ application: UIApplication) { refresh() }

    func refresh() {
        isAvailable = UIApplication.shared.isProtectedDataAvailable
        if isAvailable {
            // The store exposes a retry message on failure; never reset the notebook.
            do { try store?.resume() } catch { }
        } else { store?.suspend() }
    }
}

final class NotebookSnapshotCover: UIView {
    static func show(in window: UIWindow) {
        let cover = window.subviews.first { $0 is NotebookSnapshotCover } ?? NotebookSnapshotCover()
        cover.frame = window.bounds
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.backgroundColor = UIColor(KinTheme.background)
        cover.accessibilityViewIsModal = true
        window.addSubview(cover)
    }

    static func hide(in window: UIWindow) {
        window.subviews.first { $0 is NotebookSnapshotCover }?.removeFromSuperview()
    }
}

private struct NotebookAvailability: ViewModifier {
    let store: KinStore
    func body(content: Content) -> some View {
        content
            .accessibilityHidden(!store.isReady)
            .overlay {
                if !store.isReady {
                    ContentUnavailableView {
                        Label(store.recoveryError == nil ? "Notebook locked" : "Notebook unavailable", systemImage: "lock")
                    } description: {
                        Text(store.recoveryError ?? "Unlock your iPhone to continue. Unsaved edits stay here while Kin remains open.")
                    } actions: {
                        if store.recoveryError != nil {
                            Button("Try Again") { do { try store.resume() } catch { } }
                        }
                    }
                    .background(KinTheme.background)
                }
            }
    }
}
extension View {
    func notebookAvailability(_ store: KinStore) -> some View { modifier(NotebookAvailability(store: store)) }
}

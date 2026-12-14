#if os(iOS)
import Foundation
import UIKit
import Testing
@testable import Kin

@Suite("Notebook UIKit lifecycle") @MainActor struct NotebookLifecycleTests {
    @Test("Switcher covers the draft from deactivation until activation, even without backgrounding",
          arguments: [false, true])
    func switcherCover(entersBackground: Bool) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        // Exercise the real observers without sending fake events to UIKit or SwiftUI.
        let center = NotificationCenter()
        let lifecycle = NotebookLifecycle(notificationCenter: center)
        let window = UIWindow(windowScene: scene)
        window.isHidden = false
        defer {
            center.post(name: UIScene.didActivateNotification, object: scene)
            window.isHidden = true
            withExtendedLifetime(lifecycle) {}
        }
        let draft = UITextField()
        draft.text = "Synthetic unsaved draft"
        window.addSubview(draft)
        try #require(draft.becomeFirstResponder())

        center.post(name: UIScene.willDeactivateNotification, object: scene)
        #expect(!draft.isFirstResponder)
        let cover = try #require(window.subviews.last as? NotebookSnapshotCover)
        #expect(cover.frame == window.bounds)
        #expect(cover.backgroundColor?.cgColor.alpha == 1)
        #expect(cover.accessibilityViewIsModal)
        if entersBackground {
            center.post(name: UIScene.didEnterBackgroundNotification, object: scene)
            #expect(window.subviews.last === cover)
            center.post(name: UIScene.willEnterForegroundNotification, object: scene)
            #expect(window.subviews.last === cover)
        }
        center.post(name: UIScene.didActivateNotification, object: scene)
        #expect(!window.subviews.contains { $0 is NotebookSnapshotCover })
        #expect(window.subviews.last === draft)
        #expect(draft.text == "Synthetic unsaved draft")
    }

    @Test("Delegate warning detaches synchronously and availability reopens the same store")
    func callbacks() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try KinStore(storeURL: directory.appendingPathComponent("test.sqlite"))
        defer { try? store.close() }
        var friend = Person(firstName: "Rowan", lastName: "Vale", birthday: .exact(CivilDate(year: 1980, month: 1, day: 1)))
        try store.savePerson(friend)
        friend = try store.person(friend.id)
        let lifecycle = NotebookLifecycle()
        lifecycle.store = store
        lifecycle.applicationProtectedDataWillBecomeUnavailable(.shared)
        #expect(!lifecycle.isAvailable)
        #expect(store.isClosed && !store.isReady)
        #expect(store.people == [friend])
        // This test drives callback wiring; it does not actually lock the device.
        if UIApplication.shared.isProtectedDataAvailable {
            lifecycle.applicationProtectedDataDidBecomeAvailable(.shared)
            #expect(lifecycle.store === store)
            #expect(store.isReady && lifecycle.isAvailable)
            #expect(store.people == [friend])
            lifecycle.refresh()
            #expect(store.people == [friend])
        }
    }
}
#endif

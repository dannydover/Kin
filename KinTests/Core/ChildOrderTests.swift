import Foundation
import Testing
@testable import Kin

@Suite("Child order on saved parent links") @MainActor struct ChildOrderTests {
    @Test("Older links use automatic order without adding a field on round trip")
    func legacyLink() throws {
        let original = ParentLink(parentID: UUID(), childID: UUID(), parentage: .adoptive)
        let legacy = [
            "id": original.id.uuidString, "parentID": original.parentID.uuidString,
            "childID": original.childID.uuidString, "parentage": "adoptive"
        ]
        let decoded = try JSONDecoder().decode(ParentLink.self, from: JSONEncoder().encode(legacy))
        #expect(decoded == original)
        #expect(decoded.childOrder == nil)
        let encoded = try JSONEncoder().encode(decoded)
        let fields = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(fields["childOrder"] == nil)
    }

    @Test("A correction and its removal survive reopening without rewriting the child")
    func persistedCorrection() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try KinStore(storeURL: directory.appendingPathComponent("family.sqlite"))
        defer { try? store.close() }
        let parent = Person(firstName: "Katie")
        var child = Person(birthday: .exact(CivilDate(year: 2016, month: 5, day: 2)))
        child.notes = "Likes puzzles"
        child.allergies = "Synthetic note"
        let sibling = Person(firstName: "Sam", birthday: .exact(CivilDate(year: 2012, month: 5, day: 2)))
        try store.savePerson(parent)
        try store.savePerson(child, relationship: .child(of: parent.id, parentage: .adoptive))
        let saved = try store.person(child.id)
        #expect(saved.firstName == nil && saved.lastName == nil)
        #expect(store.names.displayName(for: saved) == "Katie’s child")
        try store.savePerson(sibling, relationship: .child(of: parent.id, parentage: .unspecified))
        #expect(store.names.displayName(for: saved) == "Katie’s second child")

        var link = try #require(store.parentLinks.first { $0.childID == child.id })
        link.childOrder = 1
        try store.saveParentLink(link)
        var renamed = try store.person(parent.id)
        renamed.firstName = "Kate"
        try store.savePerson(renamed)
        try store.close()
        try store.resume()
        #expect(store.parentLinks.contains(link))
        #expect(try store.person(child.id) == saved)
        #expect(store.names.displayName(for: saved) == "Kate’s first child")

        // Editing a correction previews the age-based position without committing it.
        let order = try #require(store.names.order(for: parent.id))
        #expect(order.position(of: child.id) == 1)
        #expect(order.automatic(for: child.id) == 2)
        #expect(store.names.preview(saved, parentID: parent.id, position: nil) == "Kate’s second child")
        #expect(store.names.displayName(for: saved) == "Kate’s first child")
        link.childOrder = nil
        try store.saveParentLink(link)
        try store.close()
        try store.resume()
        #expect(store.parentLinks.contains(link))
        #expect(store.names.displayName(for: saved) == "Kate’s second child")
        #expect(try store.person(child.id) == saved)

        var named = saved
        named.firstName = "Ada"
        try store.savePerson(named)
        let updated = try store.person(child.id)
        #expect(store.names.displayName(for: updated) == "Ada")
        #expect(updated.reference == saved.reference && updated.notes == saved.notes)
        #expect(updated.allergies == saved.allergies && updated.birthday == saved.birthday)
        #expect(store.parentLinks.contains(link))
    }

    @Test("Parents can reserve the same position for different children")
    func independentOrders() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let katie = Person(firstName: "Katie"), alex = Person(firstName: "Alex")
        let older = Person(birthday: .exact(CivilDate(year: 2012, month: 2, day: 1)))
        let younger = Person(birthday: .exact(CivilDate(year: 2016, month: 2, day: 1)))
        for person in [katie, alex, older, younger] { try store.savePerson(person) }
        try store.saveParentLink(ParentLink(parentID: katie.id, childID: younger.id, childOrder: 1))
        try store.saveParentLink(ParentLink(parentID: katie.id, childID: older.id, childOrder: 2))
        try store.saveParentLink(ParentLink(parentID: alex.id, childID: older.id, childOrder: 1))
        try store.saveParentLink(ParentLink(parentID: alex.id, childID: younger.id))
        let names = store.names
        #expect(names.displayName(for: older, parentID: katie.id) == "Katie’s second child")
        #expect(names.displayName(for: older, parentID: alex.id) == "Alex’s first child")
        #expect(names.displayName(for: younger, parentID: katie.id) == "Katie’s first child")
        #expect(names.displayName(for: younger, parentID: alex.id) == "Alex’s second child")
        #expect(names.displayName(for: older) == "First child of Alex and Katie")
        #expect(names.displayName(for: younger) == "Second child of Alex and Katie")
        let order = try #require(names.order(for: katie.id))
        #expect(!order.isTaken(2, excluding: older.id))
        #expect(order.isTaken(1, excluding: older.id))
        #expect(order.automatic(for: older.id) == 2)
    }

    @Test("Only automatic siblings compete for open places when an age is missing")
    func partialAges() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let parent = Person(firstName: "Katie")
        let today = CivilDate(Date(), timeZone: .current)
        let ten = Person(birthday: .estimated(age: 10, referenceDate: today))
        let unknown = Person()
        let twelve = Person(birthday: .estimated(age: 12, referenceDate: today))
        try store.savePerson(parent)
        for child in [ten, unknown, twelve] {
            try store.savePerson(child, relationship: .child(of: parent.id, parentage: .unspecified))
        }
        let initial = try #require(store.names.order(for: parent.id))
        #expect([ten, unknown, twelve].map { initial.position(of: $0.id) } == [3, 2, 1])
        var correction = try #require(store.parentLinks.first { $0.childID == ten.id })
        correction.childOrder = 3
        try store.saveParentLink(correction)
        #expect(store.names.displayName(for: unknown) == "Katie’s first child")
        var edit = try store.person(ten.id)
        edit.birthday = .estimated(age: 14, referenceDate: today)
        try store.savePerson(edit)
        let updated = try #require(store.names.order(for: parent.id))
        #expect([ten, unknown, twelve].map { updated.position(of: $0.id) } == [3, 1, 2])
        #expect(updated.automatic(for: ten.id) == 1)
    }

    @Test("Exact dates break same-age ties and equal birthdays keep reference order")
    func infantsAndTwins() {
        let today = CivilDate(year: 2025, month: 12, day: 1)
        let eldest = Birthday.exact(CivilDate(year: 2025, month: 2, day: 1))
        let birthdays: [Birthday] = [.exact(CivilDate(year: 2025, month: 8, day: 1)),
                                     .estimated(age: 0, referenceDate: today), eldest, eldest]
        let children = birthdays.enumerated().map { index, birthday in
            var child = Person(birthday: birthday)
            child.reference = index + 1
            return child
        }
        let order = ChildOrder(children: children.reversed(), links: [],
                               rules: AgeRules(calendar: CivilDate.pickerCalendar), today: today.pickerDate)
        #expect(children.map { order.position(of: $0.id) } == [4, 2, 1, 3])
    }

    @Test("Nonpositive or duplicate positions reject the entire edit", arguments: [-1, 0, 1])
    func invalidCorrection(position: Int) throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let parent = Person(firstName: "Katie"), first = Person(), second = Person()
        for person in [parent, first, second] { try store.savePerson(person) }
        let reserved = ParentLink(parentID: parent.id, childID: first.id, childOrder: 1)
        let original = ParentLink(parentID: parent.id, childID: second.id, parentage: .step)
        try store.saveParentLink(reserved)
        try store.saveParentLink(original)
        var edit = original
        edit.parentage = .biological
        edit.childOrder = position
        #expect(throws: KinError.invalidChildOrder) { try store.saveParentLink(edit) }
        try store.reload()
        #expect(store.parentLinks.count == 2)
        #expect(store.parentLinks.contains(reserved) && store.parentLinks.contains(original))
    }
}

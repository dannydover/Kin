import Foundation
import Testing
@testable import Kin

@Suite("Display names for unnamed people") @MainActor struct PersonNamesTests {
    @Test("Each parent counts all linked children while shared labels count only shared siblings")
    func sharedSiblings() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let katie = Person(firstName: "Katie", lastName: "Chen")
        let alex = Person(firstName: "Alex", lastName: "Morgan")
        let today = CivilDate(Date(), timeZone: .current)
        let riley = Person(firstName: "Riley", lastName: "Chen", birthday: .estimated(age: 12, referenceDate: today))
        let younger = Person(birthday: .estimated(age: 4, referenceDate: today))
        let older = Person(lastName: "Chen", birthday: .estimated(age: 8, referenceDate: today), connections: [.family])
        try store.savePerson(katie)
        try store.savePerson(alex)
        try store.savePerson(riley, relationship: .child(of: katie.id, parentage: .step))
        for child in [younger, older] {
            try store.savePerson(child, relationship: .child(of: katie.id, parentage: .adoptive, otherParentID: alex.id))
        }

        let names = store.names
        #expect(names.displayName(for: riley, parentID: katie.id) == "Riley Chen")
        #expect(names.displayName(for: older, parentID: katie.id) == "Katie’s second child")
        #expect(names.displayName(for: younger, parentID: katie.id) == "Katie’s third child")
        #expect(names.displayName(for: older, parentID: alex.id) == "Alex’s first child")
        #expect(names.displayName(for: younger, parentID: alex.id) == "Alex’s second child")
        #expect(names.displayName(for: older) == "First child of Alex and Katie")
        #expect(names.displayName(for: younger) == "Second child of Alex and Katie")

        // Only the eight-year-old is listed. Filtering must not renumber the children.
        #expect(PeopleIndex.results(store.people, query: "Katie's second", names: names).map(\.id) == [older.id])
        let all = PeopleIndex.results(store.people, query: "child of", includeUnlisted: true, names: names)
        #expect(all.map(\.id) == [older.id, younger.id])
        let saved = try store.person(older.id)
        for query in ["First child of Alex and Katie", "Katie’s second child", "Alex's first child", "Child \(saved.reference)"] {
            let picker = ExistingPersonChoices.results(store.people, sourceID: katie.id, query: query, names: names)
            #expect(picker.map(\.id) == [older.id])
        }

        var edit = try store.person(younger.id)
        edit.birthday = .estimated(age: 10, referenceDate: today)
        try store.savePerson(edit)
        #expect(store.names.displayName(for: younger) == "First child of Alex and Katie")
        #expect(store.names.displayName(for: older, parentID: katie.id) == "Katie’s third child")
        #expect(store.names.displayName(for: older, parentID: alex.id) == "Alex’s second child")
        #expect(try store.person(older.id) == saved)
    }

    @Test("One child has neutral wording and a searchable surname even after learning and clearing a name")
    func onlyChild() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let parent = Person(firstName: "Katie")
        let child = Person(lastName: "Rivera")
        try store.savePerson(parent)
        try store.savePerson(child, relationship: .child(of: parent.id, parentage: .biological))
        for gender in Gender.allCases {
            var edit = try store.person(child.id)
            edit.gender = gender
            try store.savePerson(edit)
            #expect(store.names.displayName(for: edit) == "Katie’s child")
        }
        var edit = try store.person(child.id)
        #expect(edit.firstName == nil)
        edit.firstName = "Sam"
        try store.savePerson(edit)
        #expect(store.names.displayName(for: edit, parentID: parent.id) == "Sam Rivera")
        #expect(!store.names.matches(edit, query: "Katie’s child"))
        edit = try store.person(child.id)
        edit.firstName = nil
        try store.savePerson(edit)
        let restored = try store.person(child.id)
        #expect(store.names.displayName(for: restored) == "Katie’s child")
        #expect(restored.firstName == nil && restored.lastName == "Rivera")
        #expect(PeopleIndex.results(store.people, query: "Rivera", includeUnlisted: true, names: store.names).map(\.id) == [child.id])
    }

    @Test("An estimate ages from its own reference date on a day change")
    func refreshOnAnniversary() throws {
        let parent = Person(firstName: "Katie")
        var first = Person(birthday: .estimated(age: 8, referenceDate: CivilDate(year: 2024, month: 5, day: 2)))
        var second = Person(birthday: .estimated(age: 8, referenceDate: CivilDate(year: 2024, month: 3, day: 2)))
        first.reference = 1
        second.reference = 2
        let links = [first, second].map { ParentLink(parentID: parent.id, childID: $0.id) }
        func label(on day: Int) -> String {
            let date = CivilDate(year: 2025, month: 3, day: day).pickerDate
            let names = PersonNames(people: [parent, first, second], parentLinks: links,
                                    today: date, calendar: CivilDate.pickerCalendar)
            return names.displayName(for: second)
        }
        #expect(label(on: 1) == "Katie’s second child")
        #expect(label(on: 2) == "Katie’s first child")
    }

    @Test("Removing a sibling drops the ordinal and keeps a saved correction available to clear")
    func siblingRemoval() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let parent = Person(firstName: "Katie"), child = Person(), sibling = Person(firstName: "Riley")
        for person in [parent, child, sibling] { try store.savePerson(person) }
        try store.saveParentLink(ParentLink(parentID: parent.id, childID: sibling.id))
        let manual = ParentLink(parentID: parent.id, childID: child.id, childOrder: 2)
        try store.saveParentLink(manual)
        #expect(store.names.displayName(for: child) == "Katie’s second child")
        try store.deletePerson(sibling.id)
        #expect(store.names.displayName(for: child) == "Katie’s child")
        #expect(store.names.order(for: parent.id)?.automatic(for: child.id) == 1)
        #expect(store.parentLinks == [manual])
    }

    @Test("Search handles both apostrophes in a parent’s given name and label")
    func apostrophes() {
        let parent = Person(firstName: "D'Angelo"), child = Person(firstName: "  ")
        let names = PersonNames(people: [parent, child],
                                parentLinks: [ParentLink(parentID: parent.id, childID: child.id)])
        #expect(names.matches(child, query: "D'Angelo's child"))
        #expect(names.matches(child, query: "D’Angelo’s child"))
    }

    @Test("Duplicate parent names are resolved before search and update after rename and unlink")
    func parentCollisions() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let chen = Person(firstName: "Katie", lastName: "Chen")
        let morgan = Person(firstName: "Katie", lastName: "Morgan")
        let a = Person(), b = Person()
        for person in [chen, morgan, a, b] { try store.savePerson(person) }
        let link = ParentLink(parentID: morgan.id, childID: b.id)
        try store.saveParentLink(ParentLink(parentID: chen.id, childID: a.id))
        try store.saveParentLink(link)
        let choices = ExistingPersonChoices.results(store.people, sourceID: chen.id, query: "Katie Chen’s child", names: store.names)
        #expect(choices.map(\.id) == [a.id])
        var edit = try store.person(morgan.id)
        edit.lastName = "Chen"
        try store.savePerson(edit)
        #expect(store.names.displayName(for: a) == "Katie Chen (1)’s child")
        #expect(store.names.displayName(for: b) == "Katie Chen (2)’s child")
        try store.unlinkParent(link.id)
        #expect(store.names.displayName(for: a) == "Katie’s child")
        #expect(try store.names.displayName(for: store.person(b.id)) == "Person 4")
    }

    @Test("A generated label cannot become a parent name and a partner link cannot imply parentage")
    func unnamedParent() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let katie = Person(firstName: "Katie"), parent = Person(), child = Person(lastName: "Rivera")
        let alex = Person(firstName: "Alex")
        try store.savePerson(katie)
        try store.savePerson(parent, relationship: .child(of: katie.id, parentage: .unspecified))
        try store.savePerson(child, relationship: .child(of: parent.id, parentage: .unspecified))
        try store.savePerson(alex, relationship: .partner(of: parent.id, status: .current))
        let saved = try store.person(child.id)
        #expect(store.names.displayName(for: parent) == "Katie’s child")
        #expect(store.names.displayName(for: saved) == "Child 3 · Rivera")
        try store.saveParentLink(ParentLink(parentID: alex.id, childID: saved.id))
        #expect(store.names.displayName(for: saved) == "Alex’s child")
    }
}

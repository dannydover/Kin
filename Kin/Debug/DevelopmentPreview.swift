#if DEBUG
import Foundation
import CoreData
import SwiftUI

/// Synthetic, memory-only fixture for age/layout regressions. Never opens a notebook.
@MainActor enum DevelopmentPreview {
    /// A name alone, an eligible image, and a school-age child with two recorded parents.
    static func identityCardNotebook(today: Date = Date()) throws -> KinStore {
        let store = try KinStore(inMemory: true)
        let year = CivilDate(today, timeZone: .current).year
        func birthday(_ years: Int) -> Birthday {
            .exact(CivilDate(year: year - years, month: 1, day: 1))
        }
        var sparse = Person(firstName: "Jordan", lastName: "Park")
        sparse.isListed = true
        var katie = Person(firstName: "Katie", lastName: "Chen", gender: .female, birthday: birthday(38),
                           connections: [.friend], photo: UIImage(named: "KinLogo")?.pngData())
        katie.notes = "Ask how the pottery class went."
        let sam = Person(firstName: "Sam", lastName: "Lee", birthday: birthday(40))
        var mina = Person(firstName: "Mina", lastName: "Chen", gender: .female, birthday: birthday(8))
        mina.notes = "Bring the star map."
        mina.allergies = "Cashews"
        try store.savePerson(sparse, today: today)
        try store.savePerson(katie, today: today)
        try store.savePerson(sam, today: today, relationship: .partner(of: katie.id, status: .current))
        try store.savePerson(mina, today: today, relationship: .child(of: katie.id, parentage: .biological))
        try store.saveParentLink(ParentLink(parentID: sam.id, childID: mina.id, parentage: .biological))
        return store
    }

    static func relationshipNotebook(onlySource: Bool = false, failDeletion: Bool = false) throws -> KinStore {
        let store = try KinStore(inMemory: true,saveContext: { context in
            if failDeletion && !context.deletedObjects.isEmpty { throw CocoaError(.fileWriteNoPermission) }
            try context.save()
        })
        try store.savePerson(Person(firstName: "Synthetic Source",connections: [.friend]))
        if onlySource { return store }
        try store.savePerson(Person(firstName: "Synthetic Alex Example"))
        try store.savePerson(Person(firstName: "Synthetic Alex Example",birthday: .exact(CivilDate(year: 1990,month: 1,day: 1))))
        try store.savePerson(Person(firstName: "Synthetic Blair Example"))
        try store.savePerson(Person(firstName: "Synthetic Casey Example",connections: [.friend]))
        return store
    }
    static func relationshipActionsNotebook() throws -> KinStore {
        let store = try relationshipNotebook()
        let source = store.people.first { $0.firstName == "Synthetic Source" }!
        let parent = store.people.first { $0.reference == 3 }!
        let child = store.people.first { $0.firstName == "Synthetic Blair Example" }!
        let partner = store.people.first { $0.firstName == "Synthetic Casey Example" }!
        try store.saveParentLink(ParentLink(parentID: parent.id,childID: source.id,parentage: .step))
        try store.saveParentLink(ParentLink(parentID: source.id,childID: child.id,parentage: .adoptive))
        try store.savePartnerLink(PartnerLink(firstID: source.id,secondID: partner.id,status: .former))
        return store
    }
    /// Three synthetic generations with every link type, a minor, an unnamed
    /// person and an unconnected person, for the family tree and derived kinship.
    static func familyTreeNotebook(today: Date = Date()) throws -> KinStore {
        let store = try KinStore(inMemory: true)
        let year = CivilDate(today, timeZone: .current).year
        func add(_ name: String?, _ gender: Gender = .unknown, age: Int? = nil, listed: Bool = false) throws -> UUID {
            var person = Person(firstName: name.map { "Synthetic " + $0 }, gender: gender,
                                birthday: age.map { .exact(CivilDate(year: year - $0, month: 1, day: 1)) } ?? .unknown,
                                connections: listed ? [.family] : [])
            person.isListed = listed
            try store.savePerson(person, today: today)
            return person.id
        }
        func parent(_ parent: UUID, _ child: UUID, _ parentage: Parentage = .biological) throws {
            try store.saveParentLink(ParentLink(parentID: parent, childID: child, parentage: parentage))
        }
        let grandmother = try add("Grandmother", .female, age: 80), grandfather = try add("Grandfather", .male, age: 82)
        let mother = try add("Mother", .female, age: 55), father = try add("Father", .male, age: 57)
        let stepfather = try add("Stepfather", .male), aunt = try add("Aunt", .female, age: 50)
        let you = try add("You", .male, age: 30, listed: true), brother = try add("Brother", .male, age: 27)
        let cousin = try add("Cousin"), partner = try add("Partner", .female, age: 31), former = try add(nil)
        let child = try add("Child", .female, age: 4), adopted = try add("Adopted Child", age: 9)
        _ = try add("Unconnected Friend", listed: true)
        let nephew = try add("River", .male, age: 6)
        try parent(grandmother, mother); try parent(grandfather, mother)
        try parent(grandmother, aunt); try parent(grandfather, aunt, .unspecified)
        try parent(mother, you); try parent(father, you); try parent(mother, brother); try parent(stepfather, you, .step)
        try parent(aunt, cousin); try parent(brother, nephew)
        try parent(you, child); try parent(partner, child); try parent(you, adopted, .adoptive); try parent(former, adopted, .unspecified)
        try store.savePartnerLink(PartnerLink(firstID: grandmother, secondID: grandfather, status: .current))
        try store.savePartnerLink(PartnerLink(firstID: mother, secondID: father, status: .former))
        try store.savePartnerLink(PartnerLink(firstID: mother, secondID: stepfather, status: .current))
        try store.savePartnerLink(PartnerLink(firstID: you, secondID: partner, status: .current))
        try store.savePartnerLink(PartnerLink(firstID: you, secondID: former, status: .unknown))
        try store.setSelf(you)
        return store
    }
    /// Synthetic fixture for exercising filters without recreating people in UI.
    static func filterNotebook() throws -> KinStore {
        let store = try KinStore(inMemory: true)
        for (name, connections): (String, Set<Connection>) in [
            ("Alex Morgan", []), ("Jamie Patel", [.friend]), ("Robin Chen", [.family])
        ] {
            var person = Person(firstName: name, connections: connections)
            person.isListed = true
            try store.savePerson(person)
        }
        return store
    }
    static func importPreservationNotebook() throws -> KinStore {
        let store = try KinStore(inMemory: true)
        for (name,birthday): (String,Birthday) in [
            ("Synthetic Exact",.exact(CivilDate(year: 1980,month: 3,day: 14))),
            ("Synthetic Estimate",.estimated(age: 40,referenceDate: CivilDate(year: 2026,month: 10,day: 15))),
            ("Synthetic Unknown",.unknown)] {
            var person = Person(firstName: name,birthday: birthday,connections: [.friend])
            person.notes = "Synthetic preserved note"
            try store.savePerson(person)
        }
        return store
    }
    static func mainListAgesNotebook(today: Date = Date()) throws -> KinStore {
        let store = try KinStore(inMemory: true)
        let day = CivilDate(today, timeZone: .current)
        func monthsAgo(_ months: Int) -> Birthday {
            let calendar = CivilDate.pickerCalendar
            let birth = calendar.date(byAdding: .month, value: -months, to: day.pickerDate)!
            return .exact(CivilDate(birth, timeZone: calendar.timeZone))
        }
        let marcus = Person(firstName: "Marcus", lastName: "Hill",
                            birthday: .exact(CivilDate(year: day.year - 42, month: 1, day: 1)), connections: [.friend])
        try store.savePerson(marcus, today: today)
        try store.savePerson(Person(firstName: "Sam", lastName: "Lee"), today: today,
                             relationship: .partner(of: marcus.id, status: .current))
        let children = [
            Person(firstName: "Eli", lastName: "Hill", gender: .male, birthday: monthsAgo(12)),
            Person(firstName: "Ada", lastName: "Hill", gender: .female, birthday: monthsAgo(3)),
            Person(firstName: "June", lastName: "Hill", gender: .female, birthday: monthsAgo(1))
        ]
        for child in children {
            try store.savePerson(child, today: today, relationship: .child(of: marcus.id, parentage: .unspecified))
        }
        return store
    }

    static func indexAlignmentNotebook(today: Date = Date(), includePets: Bool = false, shareDog: Bool = false) throws -> KinStore {
        let store = try KinStore(inMemory: true)
        let parent = Person(firstName: "Synthetic Index Parent", connections: [.friend])
        var partner = Person(firstName: "Synthetic Partner")
        partner.isListed = false
        try store.savePerson(parent, today: today)
        try store.savePerson(partner, today: today)
        try store.savePartnerLink(PartnerLink(firstID: parent.id, secondID: partner.id, status: .current))

        let date = CivilDate(today, timeZone: .current)
        let cutoff = CivilDate(year: date.year - (date.month < 9 ? 1 : 0), month: 9, day: 1)
        let children = [
            Person(firstName: "Synthetic Avery", gender: .female, birthday: .estimated(age: 5, referenceDate: cutoff)),
            Person(firstName: "Synthetic Riley", gender: .male),
            Person(firstName: "Synthetic Sam", birthday: .exact(CivilDate(year: cutoff.year - 6, month: 9, day: 1)))
        ]
        for child in children {
            try store.savePerson(child, today: today, relationship: .child(of: parent.id, parentage: .unspecified))
        }
        if includePets {
            try store.savePet(Pet(name: "Biscuit", species: .dog, age: .estimated(.puppy)), on: parent.id,
                              members: shareDog ? [parent.id, partner.id] : nil, today: today)
            try store.savePet(Pet(name: "Skeeter", species: .other("Turtle")), on: parent.id, today: today)
        }
        return store
    }

    static func babyNotebook(today: Date = Date()) throws -> KinStore {
        let store = try KinStore(inMemory: true)
        let parent = Person(firstName: "Synthetic Parent",birthday: .exact(CivilDate(year: 1980,month: 1,day: 1)),connections: [.friend])
        try store.savePerson(parent,today: today)
        let day = CivilDate(today,timeZone: .current).pickerDate
        let fixtures: [(String,Int?)] = [("Synthetic Unknown",nil),("Synthetic Newborn",0),
            ("Synthetic One Month",1),("Synthetic Eleven Months",11),
            ("Synthetic Twelve Months",12),("Synthetic Twenty-Three Months",23)]
        for (name,months) in fixtures {
            let birthday: Birthday
            if let months {
                let date = CivilDate.pickerCalendar.date(byAdding: .month,value: -months,to: day)!
                birthday = .exact(CivilDate(date,timeZone: CivilDate.pickerCalendar.timeZone))
            } else { birthday = .unknown }
            try store.savePerson(Person(firstName: name,birthday: birthday),today: today,
                                 relationship: .child(of: parent.id,parentage: .unspecified))
        }
        return store
    }
}
/// The real action on its real row surface, without unrelated profile elements.
struct RelationshipActionAuditPreview: View {
    var body: some View {
        List {
            RelationshipEditAction(personName: "Synthetic Example", action: {})
                .listRowBackground(KinTheme.editableFormRow)
        }.kinForm()
    }
}
#endif

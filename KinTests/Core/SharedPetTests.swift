import CoreData
import Foundation
import Testing
@testable import Kin

@Suite("Shared pets") @MainActor struct SharedPetTests {
    @Test("Pet sharing round-trips one record, edits through any member, and survives deleting its host")
    func persistence() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Kin.sqlite")
        let store = try KinStore(storeURL: url)
        let child = Person(firstName: "Synthetic Alex")
        let parent = Person(firstName: "Synthetic Parent")
        let sibling = Person(firstName: "Synthetic Sibling")
        let outsider = Person(firstName: "Synthetic Other Parent")
        for person in [child, parent, sibling, outsider] { try store.savePerson(person) }
        try store.saveParentLink(ParentLink(parentID: parent.id, childID: child.id))
        try store.saveParentLink(ParentLink(parentID: parent.id, childID: sibling.id))
        let dog = Pet(name: "Biscuit", species: .dog, age: .estimated(.puppy))
        let horse = Pet(name: "Comet", species: .other("Horse"))
        let members: Set<UUID> = [child.id, parent.id, sibling.id]
        try store.savePet(dog, on: child.id, members: members)
        try store.savePet(horse, on: child.id)
        try store.close()

        let reopened = try KinStore(storeURL: url)
        defer { try? reopened.close() }
        #expect(reopened.people.flatMap(\.pets).filter { $0.id == dog.id }.count == 1)
        #expect(reopened.petMemberIDs(for: dog.id) == members)
        #expect(reopened.pets(on: parent.id).map(\.name) == ["Biscuit"])
        #expect(reopened.pets(on: sibling.id).map(\.name) == ["Biscuit"])
        #expect(reopened.pets(on: outsider.id).isEmpty)
        #expect(reopened.pets(on: child.id).map(\.name) == ["Biscuit", "Comet"])
        let original = try #require(reopened.pets(on: parent.id).first)
        var edited = original
        edited.name = "Biscuit Jr."
        edited.gender = .female
        try reopened.savePet(edited, on: parent.id, replacing: original, members: members)
        #expect(reopened.pets(on: child.id).first?.name == "Biscuit Jr.")
        #expect(reopened.pets(on: sibling.id).first?.gender == .female)
        #expect(throws: PetError.staleEdit) {
            try reopened.savePet(original, on: sibling.id, replacing: original, members: members)
        }
        #expect(throws: PetError.staleEdit) {
            try reopened.savePet(edited, on: outsider.id, replacing: edited, members: members)
        }
        try reopened.saveParentLink(ParentLink(parentID: outsider.id, childID: child.id))
        #expect(reopened.petMemberIDs(for: dog.id) == members.union([outsider.id]))
        #expect(reopened.petMemberIDs(for: horse.id) == [child.id])
        try reopened.deletePerson(child.id)
        #expect(reopened.petMemberIDs(for: dog.id) == [parent.id, sibling.id, outsider.id])
        #expect(reopened.pets(on: parent.id).first?.name == "Biscuit Jr.")
        #expect(reopened.petMemberIDs(for: horse.id).isEmpty)
        let shared = try #require(reopened.pets(on: sibling.id).first)
        try reopened.removePet(shared, from: sibling.id)
        #expect(reopened.pets(on: sibling.id).isEmpty)
        #expect(reopened.petMemberIDs(for: dog.id) == [parent.id, outsider.id])
        let final = try #require(reopened.pets(on: parent.id).first)
        try reopened.removePet(final, from: parent.id, everywhere: true)
        #expect(reopened.people.flatMap(\.pets).isEmpty)
    }

    @Test("Split parents produce explicitly separate choices and never add the other parent")
    func splitCandidates() throws {
        let store = try KinStore(inMemory: true)
        let child = Person(firstName: "Synthetic Child")
        let first = Person(firstName: "Synthetic Morgan")
        let second = Person(firstName: "Synthetic Riley")
        let sibling = Person(firstName: "Synthetic Sibling")
        for person in [child, first, second, sibling] { try store.savePerson(person) }
        #expect(store.petFamilies(for: child.id).isEmpty)
        try store.saveParentLink(ParentLink(parentID: first.id, childID: child.id))
        try store.saveParentLink(ParentLink(parentID: first.id, childID: sibling.id))
        #expect(store.petFamilies(for: child.id).map(\.members) == [[child.id, first.id, sibling.id]])
        try store.saveParentLink(ParentLink(parentID: second.id, childID: child.id))
        let options = store.petFamilies(for: child.id)
        #expect(options.map(\.title) == ["Family with Synthetic Morgan", "Family with Synthetic Riley"])
        #expect(options.map(\.members) == [[child.id, first.id, sibling.id], [child.id, second.id]])
        let branches = store.petFamilies(for: first.id)
        #expect(branches.map(\.members) == [[first.id, sibling.id], [first.id, child.id]])
        #expect(branches.map(\.title) == ["Children linked only to you", "Children with Synthetic Riley"])
        try store.savePartnerLink(PartnerLink(firstID: first.id, secondID: second.id, status: .current))
        #expect(store.petFamilies(for: child.id).map(\.members) == [[child.id, first.id, second.id, sibling.id]])
        #expect(PetSpeciesPreset.allCases.filter(\.suggestsFamilySharing) == [.dog, .cat, .turtle])
    }

    @Test("A second current partner splits the parents’ household without expanding suggestions")
    func multiplePartners() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let child = Person(firstName: "Synthetic Child")
        let first = Person(firstName: "Synthetic Morgan")
        let second = Person(firstName: "Synthetic Riley")
        let third = Person(firstName: "Synthetic Alex")
        let sibling = Person(firstName: "Synthetic Sibling")
        for person in [child, first, second, third, sibling] { try store.savePerson(person) }
        try store.saveParentLink(ParentLink(parentID: first.id, childID: child.id))
        try store.saveParentLink(ParentLink(parentID: second.id, childID: child.id))
        try store.saveParentLink(ParentLink(parentID: second.id, childID: sibling.id, parentage: .step))
        try store.saveParentLink(ParentLink(parentID: third.id, childID: sibling.id))
        try store.savePartnerLink(PartnerLink(firstID: second.id, secondID: first.id, status: .current))
        var link = PartnerLink(firstID: third.id, secondID: second.id, status: .unknown)
        try store.savePartnerLink(link)
        let together = store.petFamilies(for: child.id)
        #expect(together.map(\.members) == [[first.id, second.id, child.id]])
        link.status = .current
        try store.savePartnerLink(link)
        let split = store.petFamilies(for: child.id)
        #expect(split.map(\.members) == [[first.id, child.id], [second.id, child.id, sibling.id]])
        let own = store.petFamilies(for: second.id)
        #expect(own.map(\.members) == [[first.id, second.id, child.id], [second.id, third.id, sibling.id]])
        try store.unlinkPartner(link.id)
        #expect(store.petFamilies(for: child.id) == together)
    }

    @Test("A person with parents and a separate family is not presumed to share with either")
    func differentGenerations() throws {
        let store = try KinStore(inMemory: true)
        let grandparent = Person(firstName: "Grandparent")
        let adult = Person(firstName: "Parent")
        let child = Person(firstName: "Child")
        for person in [grandparent, adult, child] { try store.savePerson(person) }
        try store.saveParentLink(ParentLink(parentID: grandparent.id, childID: adult.id))
        try store.saveParentLink(ParentLink(parentID: adult.id, childID: child.id))
        let options = store.petFamilies(for: adult.id)
        #expect(options.map(\.members) == [[grandparent.id, adult.id], [adult.id, child.id]])
        #expect(Set(options.map(\.id)).count == 2)
    }

    @Test("Only direct family or household links appear in the manual chooser; saved sharing is preserved")
    func manualChoices() throws {
        let store = try KinStore(inMemory: true)
        let person = Person(firstName: "Synthetic Person", lastName: "Test")
        let parent = Person(firstName: "Synthetic Parent")
        let sibling = Person(firstName: "Synthetic Sibling")
        let current = Person(firstName: "Synthetic Current Partner")
        let former = Person(firstName: "Synthetic Former Partner")
        let otherParent = Person(firstName: "Synthetic Other Parent")
        let child = Person(firstName: "Synthetic Child")
        let unrelated = Person(firstName: "Synthetic Unrelated", lastName: "Test", connections: [.family])
        for record in [person, parent, sibling, current, former, otherParent, child, unrelated] {
            try store.savePerson(record)
        }
        try store.saveParentLink(ParentLink(parentID: parent.id, childID: person.id))
        try store.saveParentLink(ParentLink(parentID: parent.id, childID: sibling.id))
        try store.savePartnerLink(PartnerLink(firstID: person.id, secondID: current.id, status: .current))
        try store.savePartnerLink(PartnerLink(firstID: person.id, secondID: former.id, status: .former))
        try store.saveParentLink(ParentLink(parentID: person.id, childID: child.id))
        try store.saveParentLink(ParentLink(parentID: otherParent.id, childID: child.id))
        let choices = store.petSharingChoices(for: person.id, families: store.petFamilies(for: person.id))
        #expect(Set(choices.map(\.id)) == [person.id, parent.id, sibling.id, current.id, child.id])

        let dog = Pet(name: "Biscuit", species: .dog)
        try store.savePet(dog, on: person.id, members: [person.id, former.id])
        _ = store.petSharingChoices(for: person.id, families: store.petFamilies(for: person.id))
        #expect(store.petMemberIDs(for: dog.id) == [person.id, former.id])
    }

    @Test("Creating a parent extends a family pet even before it had another member")
    func addsFirstParent() throws {
        let store = try KinStore(inMemory: true)
        let child = Person(firstName: "Synthetic Child")
        let parent = Person(firstName: "Synthetic New Parent")
        try store.savePerson(child)
        var dog = Pet(name: "Biscuit", species: .dog)
        dog.followsFamilyLinks = true
        var privateCat = Pet(name: "Tinsel", species: .cat)
        privateCat.followsFamilyLinks = false
        let legacySolo = Pet(name: "Legacy", species: .dog)
        for pet in [dog, privateCat, legacySolo] { try store.savePet(pet, on: child.id) }

        try store.savePerson(parent, relationship: .parent(of: child.id, parentage: .unspecified))
        #expect(store.pets(on: parent.id).map(\.id) == [dog.id])
        #expect(store.petMemberIDs(for: dog.id) == [child.id, parent.id])
        #expect(store.petMemberIDs(for: privateCat.id) == [child.id])
        #expect(store.petMemberIDs(for: legacySolo.id) == [child.id])
        let persisted = try #require(store.pets(on: parent.id).first)
        try store.removePet(persisted, from: parent.id)
        var sameLink = try #require(store.parentLinks.first)
        sameLink.parentage = .adoptive
        try store.saveParentLink(sameLink)
        #expect(store.pets(on: parent.id).isEmpty, "An edit is not a new link")
    }

    @Test("Linking an existing child shares with both newly added parents, without adding connected profiles")
    func addsReviewedParents() throws {
        let store = try KinStore(inMemory: true)
        let child = Person(firstName: "Synthetic Child")
        let sibling = Person(firstName: "Synthetic Sibling")
        let first = Person(firstName: "Synthetic First Parent")
        let second = Person(firstName: "Synthetic Second Parent")
        for person in [child, sibling, first, second] { try store.savePerson(person) }
        try store.saveParentLink(ParentLink(parentID: first.id, childID: sibling.id))
        var dog = Pet(name: "Biscuit", species: .dog)
        dog.followsFamilyLinks = true
        try store.savePet(dog, on: child.id)
        try store.addChild(ParentLink(parentID: first.id, childID: child.id),
                           other: ParentLink(parentID: second.id, childID: child.id))
        #expect(store.petMemberIDs(for: dog.id) == [child.id, first.id, second.id])
        #expect(store.pets(on: sibling.id).isEmpty, "No transitive sharing")
    }

    @Test("New current partners share family pets in both directions, but former partners and private pets do not")
    func currentPartners() throws {
        let store = try KinStore(inMemory: true)
        let first = Person(firstName: "Synthetic First")
        let second = Person(firstName: "Synthetic Second")
        let third = Person(firstName: "Synthetic Third")
        try store.savePerson(first)
        try store.savePerson(second)
        var dog = Pet(name: "Biscuit", species: .dog)
        dog.followsFamilyLinks = true
        var turtle = Pet(name: "Dash", species: .other("Turtle"))
        turtle.followsFamilyLinks = true
        let horse = Pet(name: "Comet", species: .other("Horse"))
        try store.savePet(dog, on: first.id)
        try store.savePet(turtle, on: second.id)
        try store.savePet(horse, on: second.id)
        var link = PartnerLink(firstID: first.id, secondID: second.id, status: .former)
        try store.savePartnerLink(link)
        #expect(store.petMemberIDs(for: dog.id) == [first.id])
        #expect(store.petMemberIDs(for: turtle.id) == [second.id])
        link.status = .current
        try store.savePartnerLink(link)
        #expect(store.petMemberIDs(for: dog.id) == [first.id, second.id])
        #expect(store.petMemberIDs(for: turtle.id) == [first.id, second.id])
        #expect(store.petMemberIDs(for: horse.id) == [second.id])
        try store.unlinkPartner(link.id)
        #expect(store.petMemberIDs(for: dog.id) == [first.id, second.id])
        try store.savePerson(third, relationship: .partner(of: first.id, status: .current))
        #expect(store.petMemberIDs(for: dog.id) == [first.id, second.id, third.id])
        #expect(store.pets(on: third.id).map(\.id).contains(turtle.id))
        #expect(!store.pets(on: third.id).map(\.id).contains(horse.id))
    }

    @Test("A failed relationship save never extends pet membership")
    func atomicLinkSharing() throws {
        let store = try KinStore(inMemory: true, saveContext: { context in
            context.processPendingChanges()
            if context.insertedObjects.contains(where: { $0.entity.name == "ParentLinkRecord" }) {
                throw CocoaError(.fileWriteNoPermission)
            }
            try context.save()
        })
        let parent = Person(firstName: "Synthetic Parent")
        let child = Person(firstName: "Synthetic Child")
        for person in [parent, child] { try store.savePerson(person) }
        var dog = Pet(name: "Biscuit", species: .dog)
        dog.followsFamilyLinks = true
        try store.savePet(dog, on: child.id)
        #expect(throws: CocoaError.self) {
            try store.saveParentLink(ParentLink(parentID: parent.id, childID: child.id))
        }
        #expect(store.parentLinks.isEmpty)
        #expect(store.petMemberIDs(for: dog.id) == [child.id])
    }

    @Test("A failed ownership move preserves both profiles and rejects nonexistent members")
    func atomicMove() throws {
        let store = try KinStore(inMemory: true, saveContext: { context in
            if context.updatedObjects.count > 1 { throw CocoaError(.fileWriteNoPermission) }
            try context.save()
        })
        let first = Person(firstName: "Synthetic First")
        let second = Person(firstName: "Synthetic Second")
        try store.savePerson(first)
        try store.savePerson(second)
        let dog = Pet(name: "Biscuit", species: .dog)
        try store.savePet(dog, on: first.id)
        #expect(throws: PetError.invalidSharing) {
            try store.savePet(dog, on: first.id, replacing: dog, members: [UUID()])
        }
        #expect(throws: CocoaError.self) {
            try store.savePet(dog, on: first.id, replacing: dog, members: [second.id])
        }
        #expect(store.pets(on: first.id) == [dog])
        #expect(store.pets(on: second.id).isEmpty)
    }
}

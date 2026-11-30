import Foundation
import Testing
@testable import Kin

@Suite("Optional pet gender") struct PetGenderTests {
    @Test("Pet suggestions use exact offline names and leave uncertain names unspecified")
    func suggestions() {
        #expect(PetNameAssociations.gender(for: " Luna\n") == .female)
        #expect(PetNameAssociations.gender(for: "MILO") == .male)
        for name in ["", "Lu", "Luna Marie", "Charlie", "Biscuit", "Cloud", "Alex"] {
            #expect(PetNameAssociations.gender(for: name) == .unknown)
        }
    }

    @Test("Name changes only update an automatic new-pet default")
    func draftBehavior() {
        var new = DraftGenderDefault(isNew: true)
        new.nameChanged("Luna", lookup: PetNameAssociations.gender)
        #expect(new.value == .female)
        new.nameChanged("Biscuit", lookup: PetNameAssociations.gender)
        #expect(new.value == .unknown)
        new.nameChanged("Milo", lookup: PetNameAssociations.gender)
        #expect(new.value == .male)
        new.choose(.unknown)
        new.nameChanged("Luna", lookup: PetNameAssociations.gender)
        #expect(new.value == .unknown)

        var existing = DraftGenderDefault(value: .other, isNew: false)
        existing.nameChanged("Milo", lookup: PetNameAssociations.gender)
        #expect(existing.value == .other)
        var legacy = DraftGenderDefault(isNew: false)
        legacy.nameChanged("Luna", lookup: PetNameAssociations.gender)
        #expect(legacy.value == .unknown)
    }

    @Test("Legacy pet payloads still decode, and an explicit choice round-trips")
    func coding() throws {
        let id = UUID()
        let data = Data("""
        {"id":"\(id)","name":"Luna","species":{"cat":{}},"age":{"unknown":{}}}
        """.utf8)
        var pet = try JSONDecoder().decode(Pet.self, from: data)
        #expect(pet.gender == nil)
        #expect(pet.isStructurallyValid)
        let defaultEncoded = try JSONEncoder().encode(pet)
        let keys = try #require(JSONSerialization.jsonObject(with: defaultEncoded) as? [String: Any])
        #expect(keys["gender"] == nil)
        pet.gender = .other
        #expect(try JSONDecoder().decode(Pet.self, from: JSONEncoder().encode(pet)) == pet)
    }
}

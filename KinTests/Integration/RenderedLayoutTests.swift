import SwiftUI
import UIKit
import Testing
@testable import Kin

@Suite("Rendered person-row layout") @MainActor struct RenderedLayoutTests {
    @Test("Person row renders at standard and largest text sizes")
    func personRowAtTwoTextSizes() throws {
        let person = Person(firstName: "Synthetic Alexandra Montgomery Example")
        let today = CivilDate(year: 2026, month: 10, day: 23).pickerDate
        func render(_ size: DynamicTypeSize) throws -> UIImage {
            let row = PersonRow(person: person, today: today)
                .dynamicTypeSize(size)
                .frame(width: 320)
            let renderer = ImageRenderer(content: row)
            renderer.proposedSize = ProposedViewSize(width: 320, height: nil)
            return try #require(renderer.uiImage)
        }
        let standard = try render(.large)
        let largest = try render(.accessibility5)
        #expect(standard.size.width == 320 && largest.size.width == 320)
        #expect(standard.size.height > 0 && largest.size.height >= standard.size.height)
        #expect(standard.pngData() != nil && largest.pngData() != nil)
    }

    @Test("Main list summaries speak estimates and refresh a child's age on their birthday")
    func mainListSpokenAges() throws {
        let store = try KinStore(inMemory: true)
        let calendar = CivilDate.gregorian(in: .current)
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 14, hour: 12)))
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: today))
        let parent = Person(firstName: "Katie", lastName: "Chen",
                            birthday: .estimated(age: 42, referenceDate: CivilDate(today, timeZone: .current)),
                            connections: [.friend])
        let child = Person(firstName: "Mina", lastName: "Chen",
                           birthday: .exact(CivilDate(year: 2025, month: 6, day: 15)))
        try store.savePerson(parent, today: today)
        try store.savePerson(child, today: today, relationship: .child(of: parent.id, parentage: .unspecified))
        let before = FamilyIndexRow(person: parent, store: store, today: today)
        let after = FamilyIndexRow(person: parent, store: store, today: tomorrow)
        #expect(before.spokenSummary == "Katie Chen. Approximately 42 years. Mina Chen, 11 months")
        #expect(after.spokenSummary == "Katie Chen. Approximately 42 years. Mina Chen, 1 year")
    }

    @Test("Shared labels wrap at both text sizes while each parent’s card speaks its own label")
    func generatedNames() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let katie = Person(firstName: "Katie"), alex = Person(firstName: "Alex")
        let riley = Person(firstName: "Riley")
        let child = Person(), sibling = Person()
        try store.savePerson(katie)
        try store.savePerson(alex)
        try store.savePerson(riley, relationship: .child(of: katie.id, parentage: .unspecified))
        for person in [child, sibling] {
            try store.savePerson(person, relationship: .child(of: katie.id, parentage: .unspecified, otherParentID: alex.id))
        }
        let today = Date()
        let katieCard = FamilyIndexRow(person: katie, store: store, today: today)
        let alexCard = FamilyIndexRow(person: alex, store: store, today: today)
        #expect(katieCard.spokenSummary.contains("Katie’s third child"))
        #expect(alexCard.spokenSummary.contains("Alex’s second child"))
        #expect(store.names.displayName(for: sibling) == "Second child of Alex and Katie")
        func height(at size: DynamicTypeSize) throws -> CGFloat {
            let row = PersonRow(person: sibling, today: today, showsAge: false, names: store.names)
                .dynamicTypeSize(size).frame(width: 320)
            let image = try #require(ImageRenderer(content: row).uiImage)
            #expect(image.size.width == 320)
            return image.size.height
        }
        let standard = try height(at: .large)
        let largest = try height(at: .accessibility5)
        #expect(standard > 0 && largest > standard)
    }

    @Test("Family tree initials match child preview colors at any age and retain photo eligibility")
    func familyTreeAvatars() throws {
        let today = CivilDate(year: 2026, month: 10, day: 23).pickerDate
        let adult = Birthday.exact(CivilDate(year: 1980, month: 1, day: 1))
        let minor = Birthday.exact(CivilDate(year: 2020, month: 1, day: 1))
        func render(_ gender: Gender, _ birthday: Birthday, colorByGender: Bool = true,
                    photo: Data? = nil) throws -> Data {
            var person = Person(firstName: "Synthetic", gender: gender, birthday: birthday)
            person.photo = photo
            let avatar = PersonAvatar(person: person, today: today, size: 42, colorByGender: colorByGender)
            return try #require(ImageRenderer(content: avatar).uiImage?.pngData())
        }
        let blue = try render(.male, adult)
        let pink = try render(.female, adult)
        let cream = try render(.unknown, adult)
        #expect(Set([blue, pink, cream]).count == 3)
        #expect(try render(.male, minor, colorByGender: false) == blue)
        #expect(try render(.female, .unknown) == pink)
        #expect(try render(.other, .unknown) == cream)
        #expect(try render(.male, adult, colorByGender: false) != blue)

        let photo = syntheticPhoto()
        #expect(try render(.male, adult, photo: photo) != blue)
        #expect(try render(.male, minor, photo: photo) == blue)
        #expect(try render(.male, .unknown, photo: photo) == blue)
    }

    @Test("Profile identity uses a photo only for an established adult")
    func profileIdentityPhotoEligibility() throws {
        let today = CivilDate(year: 2026, month: 10, day: 23).pickerDate
        let photo = syntheticPhoto()
        func render(_ birthday: Birthday, photo: Data?) throws -> Data {
            let person = Person(firstName: "Jordan", lastName: "Park", birthday: birthday, photo: photo)
            let identity = ProfileIdentity(person: person, today: today).frame(width: 320)
            return try #require(ImageRenderer(content: identity).uiImage?.pngData())
        }
        let adult = Birthday.exact(CivilDate(year: 1980, month: 1, day: 1))
        let minor = Birthday.exact(CivilDate(year: 2020, month: 1, day: 1))
        #expect(try render(adult, photo: photo) != render(adult, photo: nil))
        #expect(try render(minor, photo: photo) == render(minor, photo: nil))
        #expect(try render(.unknown, photo: photo) == render(.unknown, photo: nil))
    }

    private func syntheticPhoto() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }
}

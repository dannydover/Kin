import Foundation

enum Gender: String, CaseIterable, Codable, Sendable, Identifiable {
    case unknown, male, female, other
    var title: String { self == .unknown ? "Unspecified" : rawValue.capitalized }
    var id: String { rawValue }
}
enum Connection: String, CaseIterable, Codable, Sendable, Identifiable {
    case friend, family, colleague
    var id: String { rawValue }
}
enum Birthday: Codable, Equatable, Sendable {
    case unknown
    case exact(CivilDate)
    case estimated(age: Int, referenceDate: CivilDate)
    var isStructurallyValid: Bool {
        switch self {
        case .unknown: return true
        case .exact(let date): return date.isValid
        case .estimated(let age, let reference):
            guard AgeRules.estimatedAgeRange.contains(age), reference.isValid else { return false }
            return reference.year > age + 1
        }
    }
    var isEstimated: Bool { if case .estimated = self { true } else { false } }
}
struct Person: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var firstName: String?
    var lastName: String?
    var gender: Gender = .unknown
    var notes = ""
    // Absent in older notebooks. This is only what the user wrote, not a diagnosis.
    var allergies: String?
    var recordedAllergies: String? {
        guard let text = allergies?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
    func showsAllergyEditor(isChildInNotebook: Bool, birthday: Birthday, on today: Date) -> Bool {
        if isChildInNotebook || recordedAllergies != nil { return true }
        return AgeRules(calendar: .current).ageRange(for: birthday, on: today).map { $0.upperBound < 18 } ?? false
    }
    var birthday: Birthday = .unknown
    var connections: Set<Connection> = []
    // Absent in v1 payloads: preserve their category-based visibility on first read.
    // New drafts and saved edits persist an explicit choice independent of categories.
    var indexInclusion: Bool?
    var isListed: Bool {
        get { indexInclusion ?? !connections.isEmpty }
        set { indexInclusion = newValue }
    }
    var photo: Data?
    var contactExportLink: ContactExportLink?
    // Older Person payloads have no pets. Omit this key when empty, keeping the
    // existing protected Core Data schema and notebook compatibility.
    private var savedPets: [Pet]?
    var pets: [Pet] {
        get { savedPets ?? [] }
        set { savedPets = newValue.isEmpty ? nil : newValue }
    }
    var hasValidPets: Bool {
        Set(pets.map(\.id)).count == pets.count && pets.allSatisfy(\.isStructurallyValid)
    }
    // Absent in older notebooks and on everyone but the user's own entry. The
    // store keeps at most one, and only `setSelf` changes it.
    private var savedIsSelf: Bool?
    var isSelf: Bool {
        get { savedIsSelf ?? false }
        set { savedIsSelf = newValue ? true : nil }
    }
    // Assigned once by the store. A label describes the original entry context,
    // never birth order, legal name, gender, or inferred kinship.
    var revision = 0
    var reference = 0
    var unnamedRole = "Person"
    init(id: UUID = UUID(), firstName: String? = nil, lastName: String? = nil,
         gender: Gender = .unknown, birthday: Birthday = .unknown, connections: Set<Connection> = [], photo: Data? = nil) {
        self.id = id; self.firstName = firstName; self.lastName = lastName
        self.gender = gender; self.birthday = birthday; self.connections = connections; self.photo = photo
    }
    /// The recorded name or original notebook fallback when no family context is available.
    /// Notebook screens use PersonNames so labels can reflect the current links.
    var displayName: String {
        let first = firstName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let last = lastName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if first.isEmpty {
            let label = "\(unnamedRole) \(reference)"
            return last.isEmpty ? label : label + " · " + last
        }
        return last.isEmpty ? first : first + " " + last
    }
    var nameUnknown: Bool { firstName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true }
    func visiblePhoto(on today: Date, calendar: Calendar = .current) -> Data? {
        AgeRules(calendar: calendar).allowsPhoto(birthday, on: today) ? photo : nil
    }
}
enum Parentage: String, CaseIterable, Codable, Sendable, Identifiable {
    case biological, adoptive, step, unspecified
    var id: String { rawValue }
}
enum PartnerStatus: String, CaseIterable, Codable, Sendable, Identifiable {
    case current, former, unknown
    var id: String { rawValue }
}
struct ParentLink: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var parentID: UUID
    var childID: UUID
    var parentage: Parentage = .unspecified
    /// A manual position belongs to this parent alone. Missing means automatic.
    var childOrder: Int?
}
struct PartnerLink: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var firstID: UUID
    var secondID: UUID
    var status: PartnerStatus = .unknown
    func other(than id: UUID) -> UUID { firstID == id ? secondID : firstID }
}
enum KinError: LocalizedError, Equatable {
    case invalidChildOrder
    case invalidName, invalidBirthday, missingPerson, invalidLink, cycle, invalidData, incompatibleStore, photoNotAllowed, photoRemovalRequired, staleEdit
    var errorDescription: String? {
        switch self {
        case .invalidName: "Please shorten each name to 200 characters or less. You can leave a name blank if you don’t know it."
        case .invalidBirthday: "Choose a valid date that isn’t in the future. Enter an age between 0 and 120 for an estimate."
        case .missingPerson: "This person is no longer in your notebook. Go back and check your saved people."
        case .invalidLink: "Choose two different people who are already saved. If they’re already linked, edit that relationship instead."
        case .invalidChildOrder: "Choose an available position for this child or use Automatic."
        case .cycle: "This would make someone their own ancestor. Check the parent and child you selected."
        case .invalidData: "Kin couldn’t read your saved notebook. Your data hasn’t been reset. Try opening it again."
        case .incompatibleStore: "This version of Kin can’t open this notebook’s format. Your data hasn’t been changed. Keep it until you’ve decided whether to use another version or arrange a reset."
        case .photoNotAllowed: "Kin can only keep photos when we can be sure the person is at least 18. Check their birthday or estimate, or remove the photo."
        case .photoRemovalRequired: "This age means Kin can’t keep the saved photo. Confirm that you want to remove it before saving."
        case .staleEdit: "This person’s details changed while you were editing. Cancel this edit and open it again to see what’s saved."
        }
    }
}
enum PeopleIndex {
    static func results(_ people: [Person], query: String, includeUnlisted: Bool = false,
                        category: Connection? = nil, names: PersonNames = PersonNames()) -> [Person] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return people.filter { person in (includeUnlisted || person.isListed)
            && (category.map { person.connections.contains($0) } ?? true)
            && (query.isEmpty || names.matches(person, query: query)) }
            .sorted { first, second in
                let order = names.displayName(for: first).localizedStandardCompare(names.displayName(for: second))
                if order != .orderedSame { return order == .orderedAscending }
                if first.reference != second.reference { return first.reference < second.reference }
                return first.id.uuidString < second.id.uuidString
            }
    }
}

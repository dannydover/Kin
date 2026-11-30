import Foundation

/// Small, curated on-device defaults for exact names. Unlisted or ambiguous
/// pet names have no suggestion; do not reuse the human-name data.
enum PetNameAssociations {
    private static let female: Set<String> = [
        "bella", "chloe", "daisy", "ginger", "gracie", "lily", "lola", "lucy",
        "luna", "maggie", "millie", "molly", "nala", "penny", "rosie",
        "ruby", "sadie", "sophie", "stella", "zoe"
    ]
    private static let male: Set<String> = [
        "archie", "bruno", "buster", "cooper", "dexter", "duke", "felix", "gus",
        "louie", "max", "milo", "oliver", "oscar", "otis", "rex", "rocky",
        "simba", "toby", "winston", "zeus"
    ]

    static func gender(for name: String) -> Gender {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch (female.contains(key), male.contains(key)) {
        case (true, false): return .female
        case (false, true): return .male
        default: return .unknown
        }
    }
}

import Foundation

/// Selection is a value-only operation. A choice must still be reviewed and saved.
enum ExistingPersonChoices {
    static func results(_ people: [Person], sourceID: UUID?, query: String, names: PersonNames = PersonNames()) -> [Person] {
        PeopleIndex.results(people, query: query, includeUnlisted: true, names: names)
            .filter { $0.id != sourceID }
    }
    static func currentPartners(of sourceID: UUID, in links: [PartnerLink]) -> Set<UUID> {
        Set(links.filter { $0.status == .current && ($0.firstID == sourceID || $0.secondID == sourceID) }
            .map { $0.other(than: sourceID) })
    }

    static func defaultOtherParent(of sourceID: UUID, in links: [PartnerLink]) -> UUID? {
        let current = currentPartners(of: sourceID, in: links)
        return current.count == 1 ? current.first : nil
    }

    /// Prioritize current partners without restricting a co-parent to a partner.
    static func otherParents(_ people: [Person], sourceID: UUID, query: String, partners: [PartnerLink],
                             names: PersonNames = PersonNames()) -> [Person] {
        let candidates = results(people, sourceID: sourceID, query: query, names: names)
        let current = currentPartners(of: sourceID, in: partners)
        guard !current.isEmpty else { return candidates }
        return candidates.sorted { current.contains($0.id) && !current.contains($1.id) }
    }

    static func children(_ people: [Person], sourceID: UUID, query: String,
                         partners: [PartnerLink], parents: [ParentLink], names: PersonNames = PersonNames()) -> [Person] {
        let candidates = results(people, sourceID: sourceID, query: query, names: names)
        let current = currentPartners(of: sourceID, in: partners)
        let knownChildren = Set(parents.filter { current.contains($0.parentID) }.map(\.childID))
        let surname = people.first { $0.id == sourceID }?.lastName?.trimmingCharacters(in: .whitespacesAndNewlines)
        func rank(_ person: Person) -> Int {
            if knownChildren.contains(person.id) { return 0 }
            if let surname, !surname.isEmpty,
               person.lastName?.trimmingCharacters(in: .whitespacesAndNewlines)
                .compare(surname, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame { return 1 }
            return 2
        }
        // Swift's stable sort preserves the chooser's name, reference, and identity order.
        return candidates.sorted { rank($0) < rank($1) }
    }

    static func needsReference(for person: Person, in people: [Person], names: PersonNames = PersonNames()) -> Bool {
        guard !names.usesParentName(for: person) else { return false }
        let name = names.displayName(for: person)
        return people.contains { $0.id != person.id &&
            names.displayName(for: $0).compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }
}

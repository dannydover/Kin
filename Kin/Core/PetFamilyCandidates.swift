import Foundation

struct PetFamilyCandidate: Identifiable, Equatable {
    let id: String
    let title: String
    let members: Set<UUID>
}

extension KinStore {
    /// Keep household members available for manual selection, plus every direct
    /// parent, child, and current partner (including children in another branch).
    /// Never walk the wider family tree or use names/categories as links.
    func petSharingChoices(for personID: UUID, families: [PetFamilyCandidate]) -> [Person] {
        var ids: Set<UUID> = [personID]
        for family in families { ids.formUnion(family.members) }
        for link in parentLinks {
            if link.parentID == personID { ids.insert(link.childID) }
            if link.childID == personID { ids.insert(link.parentID) }
        }
        for link in partnerLinks where link.status == .current &&
            (link.firstID == personID || link.secondID == personID) {
            ids.insert(link.other(than: personID))
        }
        return people.filter { ids.contains($0.id) }
    }

    /// Only direct relationships are suggestions. The accepted membership is
    /// stored explicitly; new parent/current-partner links can extend family
    /// pets individually without recomputing the group.
    func petFamilies(for personID: UUID) -> [PetFamilyCandidate] {
        func parents(_ child: UUID) -> Set<UUID> {
            Set(parentLinks.filter { $0.childID == child }.map(\.parentID))
        }
        func partners(_ person: UUID) -> Set<UUID> {
            Set(partnerLinks.filter { ($0.firstID == person || $0.secondID == person) && $0.status == .current }
                .map { $0.other(than: person) })
        }
        func children(in guardians: Set<UUID>) -> Set<UUID> {
            Set(parentLinks.filter { guardians.contains($0.parentID) }.map(\.childID))
                .filter { parents($0).isSubset(of: guardians) }
        }
        let orderedPeople = people.sorted { $0.reference < $1.reference }
        let directParents = parents(personID)
        func originFamilies() -> [PetFamilyCandidate] {
            guard !directParents.isEmpty else { return [] }
            if directParents.count == 1 {
                return [PetFamilyCandidate(id: "parents-\(personID)", title: "Family", members: directParents.union(children(in: directParents)).union([personID]))]
            }
            if directParents.count == 2, let first = directParents.first,
               partners(first) == directParents.subtracting([first]),
               let second = directParents.subtracting([first]).first,
               partners(second) == [first] {
                return [PetFamilyCandidate(id: "parents-\(personID)", title: "Family", members: directParents.union(children(in: directParents)).union([personID]))]
            }
            return orderedPeople.filter { directParents.contains($0.id) }.map { parent in
                let siblings = Set(parentLinks.filter { $0.parentID == parent.id }.map(\.childID))
                return PetFamilyCandidate(id: "parents-\(parent.id)", title: "Family with \(parent.displayName)",
                                          members: siblings.union([parent.id, personID]))
            }
        }
        func ownFamilies() -> [PetFamilyCandidate] {
            let directPartners = partners(personID)
            if !directPartners.isEmpty {
                return orderedPeople.filter { directPartners.contains($0.id) }.map { partner in
                    let guardians: Set<UUID> = [personID, partner.id]
                    return PetFamilyCandidate(id: "own-partner-\(partner.id)", title: directPartners.count == 1 ? "Family" : "Family with \(partner.displayName)",
                                              members: guardians.union(children(in: guardians)))
                }
            }

            // A listed parent without a current partner can have several branches.
            // Suggest the children of one branch at a time, never the ex-partner.
            let directChildren = Set(parentLinks.filter { $0.parentID == personID }.map(\.childID))
            var byOtherParent: [UUID: Set<UUID>] = [:]
            for child in directChildren {
                let others = parents(child).subtracting([personID])
                for branch in others.isEmpty ? [personID] : others {
                    byOtherParent[branch, default: [personID]].insert(child)
                }
            }
            return orderedPeople.compactMap { person in
                guard let members = byOtherParent[person.id] else { return nil }
                let label = byOtherParent.count == 1 ? "Family" :
                    (person.id == personID ? "Children linked only to you" : "Children with \(person.displayName)")
                return PetFamilyCandidate(id: "own-child-\(person.id)", title: label, members: members)
            }
        }
        let origin = originFamilies(), own = ownFamilies()
        guard !origin.isEmpty, !own.isEmpty else { return origin + own }
        return origin.map {
            PetFamilyCandidate(id: $0.id, title: $0.title == "Family" ? "Parents’ family" : $0.title, members: $0.members)
        } + own.map {
            PetFamilyCandidate(id: $0.id, title: $0.title == "Family" ? "Partner or children" : $0.title, members: $0.members)
        }
    }
}

extension PetSpeciesPreset {
    var suggestsFamilySharing: Bool { self == .dog || self == .cat || self == .turtle }
}

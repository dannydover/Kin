import Foundation

/// The weakest parent-link type along a path. Step links never establish
/// ancestry, and an unspecified link is never promoted to biological.
enum KinshipLineage: Int, Comparable, Sendable {
    case unspecified, adoptive, biological
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    init?(_ parentage: Parentage) {
        switch parentage {
        case .biological: self = .biological
        case .adoptive: self = .adoptive
        case .unspecified: self = .unspecified
        case .step: return nil
        }
    }
}
enum SiblingShare: Hashable, Sendable { case full, half, unspecified }

/// What the subject is to the relative. Generations count parent links.
enum KinshipKind: Hashable, Sendable {
    case ancestor(generations: Int)
    case descendant(generations: Int)
    case sibling(SiblingShare)
    /// Aunt or uncle at 1, great-aunt or great-uncle at 2.
    case parentsSibling(generations: Int)
    /// Niece or nephew at 1, great-niece or great-nephew at 2.
    case siblingsChild(generations: Int)
    case cousin(degree: Int, removed: Int)
    case stepParent, stepChild, stepSibling
    case parentInLaw, siblingInLaw

    /// A single recorded parent link, shown as recorded rather than derived.
    var isRecordedLink: Bool {
        switch self {
        case .ancestor(1), .descendant(1), .stepParent, .stepChild: true
        default: false
        }
    }
    var isSymmetric: Bool {
        switch self {
        case .sibling, .stepSibling, .siblingInLaw: true
        case .cousin(_, let removed): removed == 0
        default: false
        }
    }
    fileprivate var isCloseKin: Bool {
        switch self {
        case .ancestor, .descendant, .sibling: true
        default: false
        }
    }
}

/// Recorded facts that contradict each other. Kin reports them for review and
/// never changes or removes what the user entered.
enum KinshipConflict: Hashable, Sendable {
    case moreThanTwoBiologicalParents(childID: UUID)
    case parentNotOlderThanChild(parentID: UUID, childID: UUID)
    case partnersAreCloseKin(firstID: UUID, secondID: UUID)

    /// The recorded parent links this conflict is about, so all of them can be
    /// shown and corrected together rather than only the one on a derived path.
    func parentLinks(in links: [ParentLink]) -> [ParentLink] {
        switch self {
        case .moreThanTwoBiologicalParents(let child):
            links.filter { $0.childID == child && $0.parentage == .biological }
        case .parentNotOlderThanChild(let parent, let child):
            links.filter { $0.parentID == parent && $0.childID == child }
        case .partnersAreCloseKin:
            []
        }
    }
    /// People whose birthdays are part of the conflict, so their dates and ages can be shown and corrected.
    var peopleToCheck: [UUID] {
        guard case .parentNotOlderThanChild(let parent, let child) = self else { return [] }
        return [parent, child]
    }
    /// The recorded partner link this conflict is about, if any.
    func partnerLink(in links: [PartnerLink]) -> PartnerLink? {
        guard case .partnersAreCloseKin(let first, let second) = self else { return nil }
        return links.first { Set([$0.firstID, $0.secondID]) == Set([first, second]) }
    }
}

/// Each step names the actual record to inspect or edit in the explanation.
enum KinshipStep: Equatable, Sendable, Identifiable {
    case parent(ParentLink)
    case partner(PartnerLink)

    var id: UUID {
        switch self {
        case .parent(let link): link.id
        case .partner(let link): link.id
        }
    }
}

/// One derived relationship with every supporting path, in order from the subject to the relative.
struct KinshipFinding: Equatable, Sendable, Identifiable {
    let subjectID: UUID
    let relativeID: UUID
    let kind: KinshipKind
    let lineage: KinshipLineage?
    let paths: [[KinshipStep]]
    let conflicts: [KinshipConflict]
    var id: String { "\(subjectID)-\(relativeID)-\(kind)" }
    var needsReview: Bool { !conflicts.isEmpty }
    /// A niece or nephew can be three links away directly or four via a partner.
    var distance: Int { paths.lazy.map(\.count).min() ?? Int.max }
}

struct KinshipResult: Equatable, Sendable {
    var findings: [KinshipFinding] = []
    /// The partner link the user recorded between these two people, if any.
    var partnerLink: PartnerLink?
    var conflicts: [KinshipConflict] = []
    /// No finding only means nothing is recorded; it never proves two people are unrelated.
    var hasRecordedConnection: Bool { !findings.isEmpty || partnerLink != nil }
}

struct KinshipRelative: Equatable, Sendable, Identifiable {
    let personID: UUID
    let findings: [KinshipFinding]
    var id: UUID { personID }
}

/// Only recorded parent links establish ancestry. Current partner links can
/// support in-law labels without changing ancestry or the stored records.
struct KinshipGraph: Sendable {
    /// Paths longer than this many generations are not followed.
    static let generationLimit = 12
    private let people: [UUID: Person]
    private let parentLinks: [ParentLink]
    private let partnersByPerson: [UUID: [PartnerLink]]
    private let linksByChild: [UUID: [ParentLink]]
    /// For each person, every non-step path up to each recorded ancestor.
    private let ancestry: [UUID: [UUID: [[ParentLink]]]]
    private let linkConflicts: [UUID: [KinshipConflict]]
    private let overParented: Set<UUID>

    init(people: [Person] = [], parentLinks: [ParentLink] = [], partnerLinks: [PartnerLink] = []) {
        let byID = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let known = parentLinks.filter { byID[$0.parentID] != nil && byID[$0.childID] != nil && $0.parentID != $0.childID }
        let byChild = Dictionary(grouping: known, by: \.childID)
        self.people = byID; self.parentLinks = known; self.linksByChild = byChild
        var partners: [UUID: [PartnerLink]] = [:]
        for link in partnerLinks where byID[link.firstID] != nil && byID[link.secondID] != nil && link.firstID != link.secondID {
            partners[link.firstID, default: []].append(link)
            partners[link.secondID, default: []].append(link)
        }
        partnersByPerson = partners

        var conflicts: [UUID: [KinshipConflict]] = [:], crowded: Set<UUID> = []
        for (child, links) in byChild {
            let biological = links.filter { $0.parentage == .biological }
            guard biological.count > 2 else { continue }
            crowded.insert(child)
            for link in biological { conflicts[link.id, default: []].append(.moreThanTwoBiologicalParents(childID: child)) }
        }
        for link in known {
            guard case .exact(let parent)? = byID[link.parentID]?.birthday, case .exact(let child)? = byID[link.childID]?.birthday,
                  parent >= child else { continue }
            conflicts[link.id, default: []].append(.parentNotOlderThanChild(parentID: link.parentID, childID: link.childID))
        }
        linkConflicts = conflicts; overParented = crowded

        var memo: [UUID: [UUID: [[ParentLink]]]] = [:], open: Set<UUID> = []
        func climb(_ id: UUID) -> [UUID: [[ParentLink]]] {
            if let done = memo[id] { return done }
            // The store rejects cycles; this only keeps unexpected input finite.
            guard open.insert(id).inserted else { return [:] }
            var found: [UUID: [[ParentLink]]] = [:]
            for link in byChild[id] ?? [] where link.parentage != .step {
                found[link.parentID, default: []].append([link])
                for (ancestor, paths) in climb(link.parentID) {
                    for path in paths where path.count < Self.generationLimit {
                        found[ancestor, default: []].append([link] + path)
                    }
                }
            }
            open.remove(id); memo[id] = found
            return found
        }
        for id in byID.keys { _ = climb(id) }
        ancestry = memo
    }

    /// Only a non-step shared parent supports an ordinary sibling or sibling-in-law.
    private func siblingPaths(_ first: UUID, _ second: UUID) -> (shared: [(ParentLink, ParentLink)], step: [(ParentLink, ParentLink)]) {
        let theirs = linksByChild[second] ?? []
        var shared: [(ParentLink, ParentLink)] = [], step: [(ParentLink, ParentLink)] = []
        for own in linksByChild[first] ?? [] {
            guard let other = theirs.first(where: { $0.parentID == own.parentID }) else { continue }
            let steps = [own, other].filter { $0.parentage == .step }.count
            if steps == 0 { shared.append((own, other)) } else if steps == 1 { step.append((own, other)) }
        }
        return (shared, step)
    }

    /// Allow exactly one current partnership, at one end of the path.
    private func addInLaws(from subject: UUID, to relative: UUID, into paths: inout [KinshipKind: [[KinshipStep]]]) {
        for (person, other) in [(relative, subject), (subject, relative)] {
            for link in partnersByPerson[person] ?? [] where link.status == .current {
                let partner = link.other(than: person)
                guard partner != other else { continue }
                if person == relative,
                   let parent = linksByChild[partner]?.first(where: { $0.parentID == subject && $0.parentage != .step }) {
                    paths[.parentInLaw, default: []].append([.parent(parent), .partner(link)])
                }
                for (first, second) in siblingPaths(other, partner).shared where first.parentID != person {
                    let path: [KinshipStep] = [.parent(first), .parent(second), .partner(link)]
                    paths[.siblingInLaw, default: []].append(person == relative ? path : path.reversed())
                }
                // Read from the child through their parent and that parent's sibling
                // to the sibling's partner. Reverse the steps for the aunt or uncle.
                for childLink in linksByChild[other] ?? [] where childLink.parentage != .step {
                    let parent = childLink.parentID
                    guard parent != partner, parent != person else { continue }
                    for (first, second) in siblingPaths(parent, partner).shared {
                        guard first.parentID != person, first.parentID != other else { continue }
                        let path: [KinshipStep] = [.parent(childLink), .parent(first), .parent(second), .partner(link)]
                        if person == relative {
                            paths[.siblingsChild(generations: 1), default: []].append(path)
                        } else {
                            paths[.parentsSibling(generations: 1), default: []].append(path.reversed())
                        }
                    }
                }
            }
        }
    }

    /// Describes what `subjectID` is to `relativeID`, with every supported relationship.
    func result(between subjectID: UUID, and relativeID: UUID) -> KinshipResult {
        guard subjectID != relativeID, people[subjectID] != nil, people[relativeID] != nil else { return KinshipResult() }
        var grouped: [KinshipKind: [[ParentLink]]] = [:]
        var extra: [KinshipKind: [KinshipConflict]] = [:]
        // A path always reads from the subject to the relative.
        for path in ancestry[relativeID]?[subjectID] ?? [] { grouped[.ancestor(generations: path.count), default: []].append(path.reversed()) }
        for path in ancestry[subjectID]?[relativeID] ?? [] { grouped[.descendant(generations: path.count), default: []].append(path) }
        for link in parentLinks where link.parentage == .step {
            if link.parentID == subjectID && link.childID == relativeID { grouped[.stepParent, default: []].append([link]) }
            if link.parentID == relativeID && link.childID == subjectID { grouped[.stepChild, default: []].append([link]) }
        }

        let mine = linksByChild[subjectID] ?? [], theirs = linksByChild[relativeID] ?? []
        let (shared, stepShared) = siblingPaths(subjectID, relativeID)
        if !shared.isEmpty {
            func biological(_ links: [ParentLink]) -> Int { links.filter { $0.parentage == .biological }.count }
            let both = shared.filter { $0.0.parentage == .biological && $0.1.parentage == .biological }.count
            let disputed = [subjectID, relativeID].filter(overParented.contains)
            let share: SiblingShare
            if !disputed.isEmpty { share = .unspecified }
            else if both == 2 { share = .full }
            // Half needs both people's two biological parents, so the unshared ones are known to differ.
            else if both == 1 && biological(mine) == 2 && biological(theirs) == 2 { share = .half }
            else { share = .unspecified }
            grouped[.sibling(share)] = shared.map { [$0.0, $0.1] }
            extra[.sibling(share)] = disputed.map { .moreThanTwoBiologicalParents(childID: $0) }
        } else if !stepShared.isEmpty {
            grouped[.stepSibling] = stepShared.map { [$0.0, $0.1] }
        }

        let up = ancestry[subjectID] ?? [:], other = ancestry[relativeID] ?? [:]
        for (ancestor, ownPaths) in up {
            guard let otherPaths = other[ancestor] else { continue }
            for own in ownPaths {
                let ownPeople = Set(own.map(\.childID))
                for path in otherPaths where !(own.count == 1 && path.count == 1) {
                    // Only a nearest shared ancestor defines the relationship: the two
                    // lines must not meet anywhere below it.
                    guard ownPeople.isDisjoint(with: path.map(\.childID)) else { continue }
                    let kind: KinshipKind
                    if own.count == 1 { kind = .parentsSibling(generations: path.count - 1) }
                    else if path.count == 1 { kind = .siblingsChild(generations: own.count - 1) }
                    else { kind = .cousin(degree: min(own.count, path.count) - 1, removed: abs(own.count - path.count)) }
                    grouped[kind, default: []].append(own + path.reversed())
                }
            }
        }

        var allPaths = grouped.mapValues { paths in paths.map { $0.map(KinshipStep.parent) } }
        addInLaws(from: subjectID, to: relativeID, into: &allPaths)
        var result = KinshipResult()
        result.partnerLink = partnersByPerson[subjectID]?.first { $0.other(than: subjectID) == relativeID }
        result.findings = allPaths.map { kind, paths in
            let ordered = paths.sorted { $0.map(\.id.uuidString).joined() < $1.map(\.id.uuidString).joined() }
            var conflicts = extra[kind] ?? []
            for conflict in ordered.joined().flatMap({ linkConflicts[$0.id] ?? [] }) where !conflicts.contains(conflict) {
                conflicts.append(conflict)
            }
            // A single step-parent or partner link rules out lineage for that path.
            let lineage = ordered.compactMap { path -> KinshipLineage? in
                var weakest = KinshipLineage.biological
                for step in path {
                    guard case .parent(let link) = step, let type = KinshipLineage(link.parentage) else { return nil }
                    weakest = min(weakest, type)
                }
                return weakest
            }.max()
            return KinshipFinding(subjectID: subjectID, relativeID: relativeID, kind: kind,
                                  lineage: lineage, paths: ordered, conflicts: conflicts)
        }.sorted { ($0.distance, $0.id) < ($1.distance, $1.id) }
        result.conflicts = result.findings.flatMap(\.conflicts).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        if result.partnerLink != nil, result.findings.contains(where: \.kind.isCloseKin) {
            result.conflicts.append(.partnersAreCloseKin(firstID: subjectID, secondID: relativeID))
        }
        return result
    }

    /// Everyone with a derived relationship to this person, closest first.
    /// Single recorded parent links are left to the profile's own sections.
    func derivedRelatives(of id: UUID) -> [KinshipRelative] {
        people.values.compactMap { person -> KinshipRelative? in
            let findings = result(between: person.id, and: id).findings.filter { !$0.kind.isRecordedLink }
            return findings.isEmpty ? nil : KinshipRelative(personID: person.id, findings: findings)
        }.sorted {
            let a = people[$0.personID]!, b = people[$1.personID]!
            return ($0.findings[0].distance, a.reference, a.id.uuidString) < ($1.findings[0].distance, b.reference, b.id.uuidString)
        }
    }
}

/// Wording for derived kinship. Gendered terms come only from the recorded
/// gender; unknown and other use neutral terms.
enum KinshipWording {
    private static func word(_ gender: Gender, _ male: String, _ female: String, _ neutral: String) -> String {
        switch gender {
        case .male: male
        case .female: female
        case .unknown, .other: neutral
        }
    }
    private static func greats(_ count: Int) -> String {
        count <= 2 ? String(repeating: "great-", count: max(0, count)) : "\(count)× great-"
    }
    private static func ordinal(_ degree: Int) -> String {
        let names = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth"]
        return (1...names.count).contains(degree) ? names[degree - 1] : "\(degree)th"
    }
    private static func removal(_ removed: Int) -> String {
        switch removed {
        case 0: ""
        case 1: " once removed"
        case 2: " twice removed"
        default: " \(removed) times removed"
        }
    }

    /// Lowercase term for the subject, such as "grandmother" or "first cousin once removed".
    static func term(_ kind: KinshipKind, gender: Gender) -> String {
        switch kind {
        case .ancestor(let n):
            let parent = word(gender, "father", "mother", "parent")
            return n == 1 ? parent : greats(n - 2) + "grand" + parent
        case .descendant(let n):
            let child = word(gender, "son", "daughter", "child")
            return n == 1 ? child : greats(n - 2) + "grand" + child
        case .sibling(let share):
            return (share == .half ? "half-" : "") + word(gender, "brother", "sister", "sibling")
        case .parentsSibling(let n): return greats(n - 1) + word(gender, "uncle", "aunt", "aunt or uncle")
        case .siblingsChild(let n): return greats(n - 1) + word(gender, "nephew", "niece", "niece or nephew")
        case .cousin(let degree, let removed): return ordinal(degree) + " cousin" + removal(removed)
        case .stepParent: return word(gender, "stepfather", "stepmother", "step-parent")
        case .stepChild: return word(gender, "stepson", "stepdaughter", "stepchild")
        case .stepSibling: return word(gender, "stepbrother", "stepsister", "stepsibling")
        case .parentInLaw: return word(gender, "father-in-law", "mother-in-law", "parent-in-law")
        case .siblingInLaw: return word(gender, "brother-in-law", "sister-in-law", "sibling-in-law")
        }
    }
    static func title(_ kind: KinshipKind, gender: Gender) -> String {
        let value = term(kind, gender: gender)
        return value.prefix(1).uppercased() + value.dropFirst()
    }
    /// Plural term for a symmetric relationship: "brothers" only when both are recorded as male.
    static func pairTerm(_ kind: KinshipKind, _ first: Gender, _ second: Gender) -> String? {
        let shared: Gender = first == second ? first : .unknown
        switch kind {
        case .sibling(let share): return (share == .half ? "half-" : "") + word(shared, "brothers", "sisters", "siblings")
        case .stepSibling: return word(shared, "stepbrothers", "stepsisters", "stepsiblings")
        case .siblingInLaw: return word(shared, "brothers-in-law", "sisters-in-law", "siblings-in-law")
        case .cousin(let degree, 0): return ordinal(degree) + " cousins"
        default: return nil
        }
    }
    static func summary(_ finding: KinshipFinding, subject: Person, relative: Person, names: PersonNames = PersonNames()) -> String {
        let subjectName = names.displayName(for: subject)
        let relativeName = names.displayName(for: relative)
        if let pair = pairTerm(finding.kind, subject.gender, relative.gender) {
            return "\(subjectName) and \(relativeName) are \(pair)."
        }
        return "\(subjectName) is \(relativeName)’s \(term(finding.kind, gender: subject.gender))."
    }
    /// States what the recorded links do and don't establish.
    static func note(_ finding: KinshipFinding) -> String? {
        switch finding.kind {
        case .sibling(.full): return "Full siblings: both recorded biological parents are shared."
        case .sibling(.half): return "Half siblings: one biological parent is shared and the other recorded parents differ."
        case .sibling(.unspecified): return "The recorded parents don’t establish whether this is full or half."
        case .stepParent, .stepChild, .stepSibling: return "Through a step-parent link."
        default: break
        }
        switch finding.lineage {
        case .adoptive?: return "Through adoption."
        case .unspecified?: return "At least one supporting link has unspecified parentage, so this isn’t shown as biological."
        default: return nil
        }
    }
    static func step(_ link: ParentLink, parent: Person, child: Person, names: PersonNames = PersonNames()) -> String {
        let role = link.parentage == .unspecified ? "parent (type unspecified)" : "\(link.parentage.rawValue) parent"
        return "\(names.displayName(for: parent)) is \(names.displayName(for: child))’s \(role)."
    }
    static func conflict(_ conflict: KinshipConflict, name: (UUID) -> String) -> String {
        switch conflict {
        case .moreThanTwoBiologicalParents(let child):
            "\(name(child)) has more than two biological parents recorded. Check which parent links are biological."
        case .parentNotOlderThanChild(let parent, let child):
            "\(name(parent)) is recorded as a parent of \(name(child)) but isn’t older. Check their birthdays or this parent link."
        case .partnersAreCloseKin(let first, let second):
            "\(name(first)) and \(name(second)) are recorded as partners, and their parent links also make them close relatives. Check the partner link and the parent links."
        }
    }
}

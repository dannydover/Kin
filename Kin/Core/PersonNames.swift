import Foundation

/// A display index for one notebook snapshot. No label is part of a Person payload.
struct PersonNames: Sendable {
    private var general: [UUID: String] = [:]
    private var contextual: [UUID: [UUID: String]] = [:]
    private var parents: [UUID: String] = [:]
    private var orders: [UUID: ChildOrder] = [:]

    init(people: [Person] = [], parentLinks: [ParentLink] = [], today: Date = Date(),
         calendar: Calendar = .current) {
        guard !parentLinks.isEmpty else { return }
        let byID = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
        let byParent = Dictionary(grouping: parentLinks, by: \.parentID)
        let named = byParent.keys.compactMap { byID[$0] }.filter { !$0.nameUnknown }
        parents = Self.parentNames(named)
        let rules = AgeRules(calendar: calendar)
        var namedParents: [UUID: Set<UUID>] = [:]
        for (parentID, links) in byParent {
            let children = links.compactMap { byID[$0.childID] }
            let order = ChildOrder(children: children, links: links, rules: rules, today: today)
            orders[parentID] = order
            guard let name = parents[parentID] else { continue }
            for child in children {
                namedParents[child.id, default: []].insert(parentID)
                guard child.nameUnknown else { continue }
                let label = Self.child(of: name, rank: order.position(of: child.id), count: children.count)
                contextual[child.id, default: [:]][parentID] = label
            }
        }

        // Count named siblings too. A parent's other children don't change the
        // order of the children these parents share.
        let families = Dictionary(grouping: namedParents, by: \.value)
        for (ids, entries) in families {
            let children = entries.compactMap { byID[$0.key] }
            guard children.contains(where: \.nameUnknown) else { continue }
            if ids.count == 1, let parent = ids.first {
                for child in children where child.nameUnknown {
                    general[child.id] = contextual[child.id]?[parent]
                }
                continue
            }
            let names = ids.compactMap { parents[$0] }
                .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                .formatted(.list(type: .and))
            let shared = ChildOrder(children: children, links: [], rules: rules, today: today)
            for child in children where child.nameUnknown {
                if children.count == 1 {
                    general[child.id] = String(localized: "Child of \(names)")
                } else {
                    let ordinal = ChildOrder.title(shared.position(of: child.id))
                    general[child.id] = String(localized: "\(ordinal) child of \(names)")
                }
            }
        }
    }

    /// Resolve before filtering, so typing into a picker never changes the label.
    private static func parentNames(_ parents: [Person]) -> [UUID: String] {
        func key(_ s: String) -> String {
            s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        }
        var result: [UUID: String] = [:]
        for group in Dictionary(grouping: parents, by: { key($0.firstName ?? "") }).values {
            if group.count == 1, let parent = group.first {
                result[parent.id] = parent.firstName?.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                for matches in Dictionary(grouping: group, by: { key($0.displayName) }).values {
                    for (i, parent) in matches.sorted(by: { $0.reference < $1.reference }).enumerated() {
                        result[parent.id] = matches.count == 1 ? parent.displayName :
                            String(localized: "\(parent.displayName) (\(i + 1))")
                    }
                }
            }
        }
        return result
    }

    private static func child(of name: String, rank: Int, count: Int) -> String {
        guard count > 1 else { return String(localized: "\(name)’s child") }
        let ordinal = ChildOrder.title(rank).lowercased()
        return String(localized: "\(name)’s \(ordinal) child")
    }

    func displayName(for person: Person, parentID: UUID? = nil) -> String {
        guard person.nameUnknown else { return person.displayName }
        if let parentID, let label = contextual[person.id]?[parentID] { return label }
        return general[person.id] ?? person.displayName
    }

    func usesParentName(for person: Person) -> Bool {
        person.nameUnknown && general[person.id] != nil
    }

    func matches(_ person: Person, query: String) -> Bool {
        // Keep the original reference and any recorded surname searchable.
        if person.displayName.localizedStandardContains(query) { return true }
        guard usesParentName(for: person) else { return false }
        let text = query.replacingOccurrences(of: "'", with: "’")
        func matchesLabel(_ label: String) -> Bool {
            label.replacingOccurrences(of: "'", with: "’").localizedStandardContains(text)
        }
        return matchesLabel(displayName(for: person))
            || contextual[person.id]?.values.contains(where: matchesLabel) == true
    }

    func order(for parentID: UUID) -> ChildOrder? { orders[parentID] }
    func parentName(for parent: Person) -> String { parents[parent.id] ?? displayName(for: parent) }

    /// Live preview of a relationship edit, including clearing a saved correction.
    func preview(_ child: Person, parentID: UUID, position: Int?) -> String {
        guard child.nameUnknown, let name = parents[parentID], let order = orders[parentID] else {
            return displayName(for: child)
        }
        return Self.child(of: name, rank: position ?? order.automatic(for: child.id), count: order.count)
    }
}

/// Positions are scoped to one set of siblings. Reference order is only a
/// deterministic guess when there is no age evidence separating two people.
struct ChildOrder: Sendable {
    private struct Sibling: Sendable {
        let id: UUID
        let age: Int?
        let exactDate: CivilDate?
    }
    private let siblings: [Sibling]
    private let manual: [UUID: Int]
    private let positions: [UUID: Int]
    var count: Int { siblings.count }

    init(children: [Person], links: [ParentLink], rules: AgeRules, today: Date) {
        let fixed = Dictionary(uniqueKeysWithValues: links.compactMap { link in
            link.childOrder.map { (link.childID, $0) }
        })
        manual = fixed
        siblings = children.sorted { $0.reference < $1.reference }.map { child in
            let date: CivilDate? = if case .exact(let date) = child.birthday { date } else { nil }
            return Sibling(id: child.id, age: rules.age(for: child.birthday, on: today), exactDate: date)
        }
        positions = Self.assign(siblings, fixed: fixed)
    }

    private static func assign(_ siblings: [Sibling], fixed: [UUID: Int]) -> [UUID: Int] {
        // A pinned child's age must not affect any remaining guesses. Keep
        // unknown ages in stable slots and sort the rest from oldest to youngest.
        let available = siblings.filter { fixed[$0.id] == nil }
        var ranked = available.map(\.id)
        let known = available.indices.filter { available[$0].age != nil }
        let sorted = known.map { available[$0] }.sorted { ($0.age ?? 0) > ($1.age ?? 0) }
        for (slot, sibling) in zip(known, sorted) { ranked[slot] = sibling.id }

        // Within an age, exact dates can distinguish even two infants. Leave
        // estimates in reference order relative to others of that same age.
        for group in Dictionary(grouping: sorted.indices, by: { sorted[$0].age }).values {
            let exact = group.compactMap { index in
                sorted[index].exactDate.map { (slot: known[index], date: $0, id: sorted[index].id) }
            }
            for (original, sibling) in zip(exact, exact.sorted { $0.date < $1.date }) {
                ranked[original.slot] = sibling.id
            }
        }
        var assigned = fixed
        let reserved = Set(fixed.values)
        var next = 1
        for id in ranked {
            while reserved.contains(next) { next += 1 }
            assigned[id] = next
            next += 1
        }
        return assigned
    }

    func position(of child: UUID) -> Int { positions[child] ?? 1 }

    func automatic(for child: UUID) -> Int {
        guard manual[child] != nil else { return position(of: child) }
        var fixed = manual
        fixed[child] = nil
        return Self.assign(siblings, fixed: fixed)[child] ?? 1
    }

    func isTaken(_ position: Int, excluding child: UUID) -> Bool {
        manual.contains { $0.key != child && $0.value == position }
    }

    static func title(_ position: Int) -> String {
        let titles: [String.LocalizationValue] = [
            "First", "Second", "Third", "Fourth", "Fifth",
            "Sixth", "Seventh", "Eighth", "Ninth", "Tenth"
        ]
        if (1...titles.count).contains(position) { return String(localized: titles[position - 1]) }
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return formatter.string(from: NSNumber(value: position)) ?? String(position)
    }
}

import Foundation

/// Everyone connected to the center through recorded parent and partner links,
/// arranged by generation. Only saved people and links appear: nothing is
/// inferred from names, ages or categories, and each person appears once.
struct FamilyTree: Equatable, Sendable {
    struct Node: Identifiable, Equatable, Sendable {
        let id: UUID
        /// Generations from the center: parents are negative, children positive.
        let generation: Int
        /// Horizontal position in node widths, starting at zero.
        var column: Double
        /// False marks an incomplete branch, not a person without parents.
        let hasRecordedParents: Bool
    }
    let centerID: UUID
    private(set) var nodes: [Node] = []
    private(set) var parentLinks: [ParentLink] = []
    private(set) var partnerLinks: [PartnerLink] = []

    var generations: ClosedRange<Int> { (nodes.map(\.generation).min() ?? 0)...(nodes.map(\.generation).max() ?? 0) }
    var width: Double { (nodes.map(\.column).max() ?? 0) + 1 }
    func node(_ id: UUID) -> Node? { nodes.first { $0.id == id } }

    init(centerID: UUID, people: [Person], parentLinks: [ParentLink], partnerLinks: [PartnerLink]) {
        self.centerID = centerID
        let byID = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard byID[centerID] != nil else { return }
        let parents = parentLinks.filter { byID[$0.parentID] != nil && byID[$0.childID] != nil }
        let partners = partnerLinks.filter { byID[$0.firstID] != nil && byID[$0.secondID] != nil }
        func ordered(_ ids: [UUID]) -> [UUID] { ids.sorted { byID[$0]!.reference < byID[$1]!.reference } }
        func partnerIDs(_ id: UUID) -> [UUID] {
            ordered(partners.filter { $0.firstID == id || $0.secondID == id }.map { $0.other(than: id) })
        }
        let parentIDs = Dictionary(grouping: parents, by: \.childID).mapValues { ordered($0.map(\.parentID)) }
        let childIDs = Dictionary(grouping: parents, by: \.parentID).mapValues { ordered($0.map(\.childID)) }

        // The first route from the center fixes a person's generation.
        var generation = [centerID: 0], queue = [centerID], next = 0
        while next < queue.count {
            let id = queue[next], level = generation[id]!; next += 1
            let steps = partnerIDs(id).map { ($0, level) } + (parentIDs[id] ?? []).map { ($0, level - 1) }
                + (childIDs[id] ?? []).map { ($0, level + 1) }
            for (neighbor, value) in steps where generation[neighbor] == nil {
                generation[neighbor] = value; queue.append(neighbor)
            }
        }
        self.parentLinks = parents.filter { generation[$0.parentID] != nil && generation[$0.childID] != nil }
        self.partnerLinks = partners.filter { generation[$0.firstID] != nil }

        let levels = Array(Set(generation.values)).sorted()
        var rows = Dictionary(grouping: queue, by: { generation[$0]! })
        var column: [UUID: Double] = [:]
        func spread(_ level: Int) {
            let row = rows[level]!
            for (index, id) in row.enumerated() { column[id] = Double(index) - Double(row.count - 1) / 2 }
        }
        levels.forEach(spread)
        func mean(_ ids: [UUID], on level: Int) -> Double? {
            let values = ids.filter { generation[$0] == level }.compactMap { column[$0] }
            return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        /// Where a person would sit under their parents (`above`) or over their children.
        func target(_ id: UUID, above: Bool) -> Double {
            let level = generation[id]!
            return (above ? mean(parentIDs[id] ?? [], on: level - 1) : mean(childIDs[id] ?? [], on: level + 1)) ?? column[id]!
        }
        // Reduce crossings: order each row by its neighbors, keeping partners side by side.
        for sweep in 0..<4 {
            let above = sweep % 2 == 0
            for level in above ? levels : levels.reversed() {
                let sorted = rows[level]!.sorted {
                    let a = target($0, above: above), b = target($1, above: above)
                    return a != b ? a < b : column[$0]! < column[$1]!
                }
                var placed: [UUID] = []
                // Someone with several partners keeps each of them next in line.
                func place(_ id: UUID) {
                    guard !placed.contains(id) else { return }
                    placed.append(id)
                    for partner in partnerIDs(id) where generation[partner] == level { place(partner) }
                }
                sorted.forEach(place)
                rows[level] = placed; spread(level)
            }
        }
        // Then pull each row toward its relatives without letting nodes overlap.
        for above in [true, false] {
            for level in above ? levels : levels.reversed() {
                let row = rows[level]!, wanted = row.map { target($0, above: above) }
                var placed: [Double] = []
                for (index, value) in wanted.enumerated() {
                    guard let last = placed.last else { placed.append(value); continue }
                    // Partners stay adjacent even when their relatives sit apart.
                    placed.append(partnerIDs(row[index]).contains(row[index - 1]) ? last + 1 : max(value, last + 1))
                }
                let shift = zip(placed, wanted).map { $0 - $1 }.reduce(0, +) / Double(row.count)
                for (id, value) in zip(row, placed) { column[id] = value - shift }
            }
        }
        let left = column.values.min() ?? 0
        nodes = levels.flatMap { rows[$0]! }.map {
            Node(id: $0, generation: generation[$0]!, column: column[$0]! - left, hasRecordedParents: parentIDs[$0] != nil)
        }
    }

    /// Plain-language name for a generation relative to the center.
    static func generationTitle(_ generation: Int) -> String {
        switch generation {
        case 0: "Same generation"
        case -1: "1 generation older"
        case 1: "1 generation younger"
        default: "\(abs(generation)) generations \(generation < 0 ? "older" : "younger")"
        }
    }
}

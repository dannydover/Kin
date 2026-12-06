import Foundation
import Testing
@testable import Kin

@Suite("Family tree") struct FamilyTreeTests {
    private var people: [Person] = []
    private var parents: [ParentLink] = []
    private var partners: [PartnerLink] = []

    private mutating func person(_ name: String, connections: Set<Connection> = []) -> UUID {
        var value = Person(firstName: "Synthetic " + name, connections: connections)
        value.reference = people.count + 1
        people.append(value)
        return value.id
    }
    private func tree(_ center: UUID) -> FamilyTree {
        FamilyTree(centerID: center, people: people, parentLinks: parents, partnerLinks: partners)
    }

    @Test("Generations follow recorded links, and every connected person appears exactly once")
    mutating func generations() {
        let grand = person("Grand"), mother = person("Mother"), father = person("Father")
        let me = person("Me", connections: [.family]), partner = person("Partner"), child = person("Child")
        let unrelated = person("Unrelated", connections: [.family])
        parents = [ParentLink(parentID: grand, childID: mother, parentage: .unspecified),
                   ParentLink(parentID: mother, childID: me, parentage: .biological),
                   ParentLink(parentID: father, childID: me, parentage: .step),
                   ParentLink(parentID: me, childID: child, parentage: .adoptive),
                   ParentLink(parentID: partner, childID: child)]
        partners = [PartnerLink(firstID: me, secondID: partner, status: .former),
                    PartnerLink(firstID: mother, secondID: father, status: .unknown)]
        let value = tree(me)
        let generation = Dictionary(uniqueKeysWithValues: value.nodes.map { ($0.id, $0.generation) })
        #expect(generation == [grand: -2, mother: -1, father: -1, me: 0, partner: 0, child: 1])
        // Sharing a category with the center is not a family link.
        #expect(value.node(unrelated) == nil)
        #expect(value.generations == -2...1)
        #expect(Set(value.parentLinks.map(\.id)) == Set(parents.map(\.id)))
        #expect(value.partnerLinks == partners)
        #expect(value.parentLinks.map(\.parentage).contains(.step))
        // Incomplete branches are marked; no ancestor is invented for them.
        let incomplete = Set(value.nodes.filter { !$0.hasRecordedParents }.map(\.id))
        #expect(incomplete == [grand, father, partner])
        #expect(value == tree(me))
    }

    @Test("Nodes in a generation never overlap, and partners sit side by side")
    mutating func layout() {
        let a = person("A"), b = person("B")
        partners = [PartnerLink(firstID: a, secondID: b, status: .current)]
        var children: [UUID] = []
        for index in 0..<6 {
            let child = person("Child \(index)")
            children.append(child)
            parents.append(ParentLink(parentID: a, childID: child))
            if index % 2 == 0 { parents.append(ParentLink(parentID: b, childID: child)) }
            let grandchild = person("Grandchild \(index)")
            parents.append(ParentLink(parentID: child, childID: grandchild))
        }
        let value = tree(children[2])
        #expect(value.nodes.count == people.count)
        for row in Dictionary(grouping: value.nodes, by: \.generation).values {
            let columns = row.map(\.column).sorted()
            for (left, right) in zip(columns, columns.dropFirst()) { #expect(right - left >= 1 - 1e-9) }
        }
        #expect(value.nodes.map(\.column).min() == 0)
        #expect(abs(value.node(a)!.column - value.node(b)!.column) == 1)
        #expect(value.width >= 6)
    }

    @Test("Empty, single-person and missing-center trees stay usable")
    mutating func small() {
        #expect(tree(UUID()).nodes.isEmpty)
        let only = person("Only")
        let value = tree(only)
        #expect(value.nodes == [FamilyTree.Node(id: only, generation: 0, column: 0, hasRecordedParents: false)])
        #expect(value.width == 1 && value.generations == 0...0)
        #expect(FamilyTree.generationTitle(-2) == "2 generations older")
        #expect(FamilyTree.generationTitle(1) == "1 generation younger")
    }

    @Test("Removing a link or person drops what it connected")
    mutating func edits() {
        let parent = person("Parent"), me = person("Me"), child = person("Child")
        parents = [ParentLink(parentID: parent, childID: me), ParentLink(parentID: me, childID: child)]
        #expect(tree(me).nodes.count == 3)
        parents.removeLast()
        #expect(tree(me).nodes.map(\.id) == [parent, me])
        people.removeAll { $0.id == parent }
        #expect(tree(me).nodes.map(\.id) == [me] && tree(me).parentLinks.isEmpty)
    }
}

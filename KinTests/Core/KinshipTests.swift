import Foundation
import Testing
@testable import Kin

@Suite("Derived kinship") @MainActor struct KinshipTests {
    private var people: [Person] = []
    private var parents: [ParentLink] = []
    private var partners: [PartnerLink] = []

    private mutating func person(_ name: String, _ gender: Gender = .unknown, born year: Int? = nil) -> UUID {
        var value = Person(firstName: "Synthetic " + name, gender: gender,
                           birthday: year.map { .exact(CivilDate(year: $0, month: 1, day: 1)) } ?? .unknown)
        value.reference = people.count + 1
        people.append(value)
        return value.id
    }
    private mutating func link(_ parent: UUID, _ child: UUID, _ parentage: Parentage = .biological) {
        parents.append(ParentLink(parentID: parent, childID: child, parentage: parentage))
    }
    private var graph: KinshipGraph { KinshipGraph(people: people, parentLinks: parents, partnerLinks: partners) }
    private func kinds(_ subject: UUID, _ relative: UUID) -> [KinshipKind] {
        graph.result(between: subject, and: relative).findings.map(\.kind)
    }
    private func gender(_ id: UUID) -> Gender { people.first { $0.id == id }!.gender }

    @Test("Two men sharing a recorded mother are brothers, with full or half left unspecified")
    mutating func brothers() throws {
        let mother = person("Mother", .female), a = person("A", .male), b = person("B", .male)
        link(mother, a); link(mother, b)
        let finding = try #require(graph.result(between: a, and: b).findings.first)
        #expect(finding.kind == .sibling(.unspecified))
        #expect(finding.lineage == .biological)
        #expect(KinshipWording.pairTerm(finding.kind, gender(a), gender(b)) == "brothers")
        #expect(KinshipWording.title(finding.kind, gender: gender(a)) == "Brother")
        #expect(KinshipWording.note(finding)?.contains("full or half") == true)
        #expect(finding.paths == [[.parent(parents[0]), .parent(parents[1])]])
        #expect(!finding.needsReview)
    }

    @Test("Full and half siblings need the recorded biological parentage to support them")
    mutating func siblingShare() {
        let mother = person("Mother", .female), father = person("Father", .male), other = person("Other Father", .male)
        let a = person("A", .female), b = person("B", .other), c = person("C", .male), d = person("D")
        link(mother, a); link(father, a); link(mother, b); link(father, b)
        link(mother, c); link(other, c); link(mother, d)
        #expect(kinds(a, b) == [.sibling(.full)])
        #expect(kinds(a, c) == [.sibling(.half)])
        // D's other parent is unknown, so half is not assumed.
        #expect(kinds(a, d) == [.sibling(.unspecified)])
        #expect(KinshipWording.pairTerm(.sibling(.full), gender(a), gender(b)) == "siblings")
        #expect(KinshipWording.title(.sibling(.half), gender: gender(c)) == "Half-brother")
        #expect(KinshipWording.title(.sibling(.half), gender: gender(b)) == "Half-sibling")
    }

    @Test("Unspecified, adoptive and step links are never promoted")
    mutating func linkTypes() throws {
        let parent = person("Parent"), other = person("Other"), a = person("A"), b = person("B"), c = person("C"), d = person("D")
        link(parent, a, .unspecified); link(other, a, .unspecified)
        link(parent, b, .unspecified); link(other, b, .unspecified)
        link(parent, c, .adoptive); link(parent, d, .step)
        let unspecified = try #require(graph.result(between: a, and: b).findings.first)
        #expect(unspecified.kind == .sibling(.unspecified))
        #expect(unspecified.lineage == .unspecified)
        let adoptive = try #require(graph.result(between: c, and: parent).findings.first)
        #expect(adoptive.kind == .descendant(generations: 1))
        #expect(adoptive.lineage == .adoptive)
        #expect(kinds(a, c) == [.sibling(.unspecified)])
        #expect(graph.result(between: a, and: c).findings.first?.lineage == .unspecified)
        #expect(kinds(d, a) == [.stepSibling])
        #expect(kinds(parent, d) == [.stepParent])
        #expect(kinds(d, parent) == [.stepChild])
        #expect(graph.result(between: d, and: a).findings.first?.lineage == nil)
    }

    @Test("A step link does not carry ancestry to further generations")
    mutating func stepStops() {
        let grandparent = person("Grandparent"), parent = person("Parent"), child = person("Child")
        link(grandparent, parent); link(parent, child, .step)
        #expect(kinds(grandparent, child).isEmpty)
        #expect(!graph.result(between: grandparent, and: child).hasRecordedConnection)
    }

    @Test("Grandparents, aunts and uncles, nieces and nephews use recorded gender or neutral terms")
    mutating func generations() {
        let great = person("Great", .female), grand = person("Grand", .male), aunt = person("Aunt", .female)
        let parent = person("Parent"), child = person("Child", .male)
        link(great, grand); link(grand, parent); link(grand, aunt); link(parent, child)
        #expect(kinds(grand, child) == [.ancestor(generations: 2)])
        #expect(kinds(child, grand) == [.descendant(generations: 2)])
        #expect(kinds(aunt, child) == [.parentsSibling(generations: 1)])
        #expect(kinds(child, aunt) == [.siblingsChild(generations: 1)])
        #expect(KinshipWording.term(.ancestor(generations: 2), gender: .male) == "grandfather")
        #expect(KinshipWording.term(.ancestor(generations: 3), gender: gender(great)) == "great-grandmother")
        #expect(KinshipWording.term(.ancestor(generations: 6), gender: .unknown) == "4× great-grandparent")
        #expect(KinshipWording.term(.parentsSibling(generations: 1), gender: .other) == "aunt or uncle")
        #expect(KinshipWording.term(.siblingsChild(generations: 2), gender: .male) == "great-nephew")
        let finding = graph.result(between: grand, and: child).findings[0]
        #expect(finding.paths == [[.parent(parents[1]), .parent(parents[3])]])
        #expect(KinshipWording.summary(finding, subject: people[1], relative: people[4])
                == "Synthetic Grand is Synthetic Child’s grandfather.")
    }

    @Test("Common great-grandparents make second cousins; missing ancestry is never guessed")
    mutating func cousins() {
        let great = person("Great"), g1 = person("G1"), g2 = person("G2"), p1 = person("P1"), p2 = person("P2")
        let a = person("A"), b = person("B"), stranger = person("Stranger")
        link(great, g1); link(great, g2); link(g1, p1); link(g2, p2); link(p1, a); link(p2, b)
        #expect(kinds(a, b) == [.cousin(degree: 2, removed: 0)])
        #expect(kinds(p1, p2) == [.cousin(degree: 1, removed: 0)])
        #expect(kinds(p1, b) == [.cousin(degree: 1, removed: 1)])
        #expect(KinshipWording.term(.cousin(degree: 2, removed: 0), gender: .male) == "second cousin")
        #expect(KinshipWording.term(.cousin(degree: 1, removed: 1), gender: .female) == "first cousin once removed")
        #expect(KinshipWording.pairTerm(.cousin(degree: 2, removed: 0), .male, .female) == "second cousins")
        #expect(kinds(a, stranger).isEmpty)
        parents.removeAll { $0.parentID == great && $0.childID == g2 }
        #expect(kinds(a, b).isEmpty)
    }

    @Test("Every supported relationship is kept when more than one path connects two people")
    mutating func multiplePaths() {
        let gm = person("GM"), gf = person("GF"), m1 = person("M1"), m2 = person("M2")
        let f1 = person("F1"), f2 = person("F2"), og = person("OG"), a = person("A"), b = person("B")
        // The mothers are sisters and the fathers are brothers.
        link(gm, m1); link(gf, m1); link(gm, m2); link(gf, m2); link(og, f1); link(og, f2)
        link(m1, a); link(f1, a); link(m2, b); link(f2, b)
        let findings = graph.result(between: a, and: b).findings
        #expect(findings.map(\.kind) == [.cousin(degree: 1, removed: 0)])
        #expect(findings[0].paths.count == 3)
        // A shared parent as well makes them siblings and cousins at once.
        link(m1, b, .adoptive)
        #expect(Set(kinds(a, b)) == [.sibling(.unspecified), .cousin(degree: 1, removed: 0)])
    }

    @Test("Contradictory records are flagged for review, not resolved by guessing")
    mutating func conflicts() {
        let p1 = person("P1"), p2 = person("P2"), p3 = person("P3"), a = person("A"), b = person("B")
        link(p1, a); link(p2, a); link(p3, a); link(p1, b); link(p2, b)
        let siblings = graph.result(between: a, and: b)
        #expect(siblings.findings.map(\.kind) == [.sibling(.unspecified)])
        #expect(siblings.conflicts == [.moreThanTwoBiologicalParents(childID: a)])
        #expect(siblings.findings[0].needsReview)
        // The review lists every biological parent link behind the conflict, not only those on a path.
        #expect(Set(siblings.conflicts[0].parentLinks(in: parents).map(\.parentID)) == [p1, p2, p3])
        link(p3, b, .step)
        #expect(siblings.conflicts[0].parentLinks(in: parents).count == 3)

        let old = person("Old", born: 2000), young = person("Young", born: 1990)
        link(old, young)
        #expect(graph.result(between: old, and: young).conflicts == [.parentNotOlderThanChild(parentID: old, childID: young)])
        #expect(KinshipConflict.parentNotOlderThanChild(parentID: old, childID: young).parentLinks(in: parents).map(\.parentID) == [old])
        #expect(KinshipConflict.parentNotOlderThanChild(parentID: old, childID: young).peopleToCheck == [old, young])
        #expect(KinshipConflict.moreThanTwoBiologicalParents(childID: a).peopleToCheck.isEmpty)

        // A recorded partner link stays visible beside the derived result.
        partners.append(PartnerLink(firstID: a, secondID: b, status: .current))
        let both = graph.result(between: b, and: a)
        #expect(both.partnerLink == partners[0])
        #expect(KinshipConflict.partnersAreCloseKin(firstID: b, secondID: a).partnerLink(in: partners) == partners[0])
        #expect(both.conflicts.contains(.partnersAreCloseKin(firstID: b, secondID: a)))
        #expect(!both.findings.isEmpty)
    }

    @Test("In-laws use the actual links in order, never as ancestry")
    mutating func inLawPaths() throws {
        let me = person("Me"), partner = person("Partner"), sister = person("Sister", .female)
        let mother = person("Mother", .female), father = person("Father", .male), step = person("Step")
        let child = person("Child"), otherPartner = person("Other Partner")
        link(mother, partner); link(mother, sister, .adoptive); link(father, partner, .unspecified)
        link(step, partner, .step); link(me, child)
        partners.append(PartnerLink(firstID: partner, secondID: me, status: .current))
        partners.append(PartnerLink(firstID: sister, secondID: otherPartner, status: .current))

        let relatives = graph.derivedRelatives(of: me)
        #expect(relatives.map(\.personID) == [mother, father, sister])
        #expect(relatives.flatMap(\.findings).map(\.kind) == [.parentInLaw, .parentInLaw, .siblingInLaw])
        #expect(relatives.flatMap(\.findings).allSatisfy { $0.lineage == nil && !$0.needsReview })
        let parent = try #require(graph.result(between: mother, and: me).findings.first)
        #expect(parent.paths == [[.parent(parents[0]), .partner(partners[0])]])
        let sibling = try #require(graph.result(between: sister, and: me).findings.first)
        #expect(sibling.paths == [[.parent(parents[1]), .parent(parents[0]), .partner(partners[0])]])
        let reverse = try #require(graph.result(between: me, and: sister).findings.first)
        #expect(reverse.kind == .siblingInLaw)
        #expect(reverse.paths == [Array(sibling.paths[0].reversed())])
        #expect(kinds(mother, child).isEmpty)
        #expect(kinds(otherPartner, me).isEmpty)
        link(father, sister)
        let both = graph.result(between: sister, and: me).findings
        #expect(both.map(\.kind) == [.siblingInLaw])
        #expect(both.first?.paths.count == 2)
    }

    @Test("A current partner’s sibling’s children have the same titles as a sibling’s children")
    mutating func partnersSiblingsChildren() throws {
        let me = person("Me", .female), partner = person("Partner"), shared = person("Shared")
        let kids = [person("A", .male), person("B", .female), person("C"), person("D", .other)]
        let sibling = person("Sibling")
        link(shared, partner, .unspecified); link(shared, sibling, .adoptive)
        partners.append(PartnerLink(firstID: partner, secondID: me, status: .current))
        for child in kids { link(sibling, child, .unspecified) }

        let family = graph
        for (child, title) in zip(kids, ["Nephew", "Niece", "Niece or nephew", "Niece or nephew"]) {
            let viaPartner = try #require(family.result(between: child, and: me).findings.first)
            let direct = try #require(family.result(between: child, and: partner).findings.first)
            #expect(viaPartner.kind == direct.kind)
            #expect(KinshipWording.title(viaPartner.kind, gender: gender(child)) == title)
            #expect(viaPartner.lineage == nil)
            #expect(viaPartner.paths == [direct.paths[0] + [.partner(partners[0])]])
            let reverse = try #require(family.result(between: me, and: child).findings.first)
            #expect(reverse.kind == .parentsSibling(generations: 1))
            #expect(reverse.paths == [Array(viaPartner.paths[0].reversed())])
        }
        // The sibling's three-link path comes before the children, even when added last.
        #expect(family.derivedRelatives(of: me).map(\.personID) == [shared, sibling] + kids)
    }

    @Test("Partner paths stop at a sibling’s child and require current, non-step links")
    mutating func partnersSiblingsChildrenBoundaries() {
        let me = person("Me"), partner = person("Partner"), parent = person("Parent")
        let sibling = person("Sibling"), kid = person("Kid"), grandkid = person("Grandkid")
        let partnersChild = person("Partner’s child"), myChild = person("My child")
        link(parent, partner); link(parent, sibling); link(sibling, kid, .adoptive)
        link(kid, grandkid); link(partner, partnersChild); link(me, myChild)
        partners.append(PartnerLink(firstID: me, secondID: partner, status: .current))
        #expect(kinds(kid, me) == [.siblingsChild(generations: 1)])
        #expect(kinds(grandkid, me).isEmpty)
        #expect(kinds(partnersChild, me).isEmpty)
        #expect(kinds(myChild, sibling).isEmpty)
        for i in 0...2 {
            let saved = parents[i].parentage
            parents[i].parentage = .step
            #expect(kinds(kid, me).isEmpty)
            #expect(kinds(me, kid).isEmpty)
            parents[i].parentage = saved
        }
        for status in [PartnerStatus.unknown, .former] {
            partners[0].status = status
            #expect(kinds(kid, me).isEmpty)
            #expect(kinds(me, kid).isEmpty)
        }
    }

    @Test("Direct and partner paths share one label without changing the direct lineage")
    mutating func overlappingNiecePaths() throws {
        let me = person("Me"), partner = person("Partner"), sibling = person("Sibling")
        let otherSibling = person("Other sibling"), child = person("Child", .female)
        let first = person("First"), second = person("Second"), shared = person("Shared")
        link(first, partner); link(first, sibling); link(second, partner); link(second, sibling)
        link(sibling, child)
        partners.append(PartnerLink(firstID: me, secondID: partner, status: .current))
        let throughPartner = graph.result(between: child, and: me).findings
        #expect(throughPartner.map(\.kind) == [.siblingsChild(generations: 1)])
        #expect(throughPartner.first?.paths.count == 2)
        link(shared, me); link(shared, otherSibling); link(otherSibling, child, .adoptive)
        let both = graph.result(between: child, and: me).findings
        #expect(both.map(\.kind) == [.siblingsChild(generations: 1)])
        #expect(both.first?.paths.count == 3)
        #expect(both.first?.lineage == .adoptive)
        partners.removeAll()
        let direct = try #require(graph.result(between: child, and: me).findings.first)
        #expect(direct.paths.count == 1)
        #expect(direct.lineage == .adoptive)
    }

    @Test("In-law terms use only the subject’s recorded gender")
    func inLawWording() {
        #expect(KinshipWording.title(.parentInLaw, gender: .female) == "Mother-in-law")
        #expect(KinshipWording.title(.parentInLaw, gender: .male) == "Father-in-law")
        #expect(KinshipWording.title(.siblingInLaw, gender: .female) == "Sister-in-law")
        #expect(KinshipWording.title(.siblingInLaw, gender: .male) == "Brother-in-law")
        for gender in [Gender.unknown, .other] {
            #expect(KinshipWording.term(.parentInLaw, gender: gender) == "parent-in-law")
            #expect(KinshipWording.term(.siblingInLaw, gender: gender) == "sibling-in-law")
        }
    }

    @Test("Changing or removing a supporting record removes only the affected findings")
    func inLawRefresh() throws {
        let store = try KinStore(inMemory: true)
        defer { try? store.close() }
        let me = Person(firstName: "Synthetic Me"), partner = Person(firstName: "Synthetic Partner")
        let parent = Person(firstName: "Synthetic Parent"), sibling = Person(firstName: "Synthetic Sibling")
        for value in [me, partner, parent, sibling] { try store.savePerson(value) }
        var support = ParentLink(parentID: parent.id, childID: partner.id)
        try store.saveParentLink(support)
        try store.saveParentLink(ParentLink(parentID: parent.id, childID: sibling.id))
        try store.saveParentLink(ParentLink(parentID: sibling.id, childID: me.id))
        var couple = PartnerLink(firstID: me.id, secondID: partner.id, status: .current)
        try store.savePartnerLink(couple)
        func kinds(_ person: Person, _ relative: Person) -> Set<KinshipKind> {
            Set(store.kinship.result(between: person.id, and: relative.id).findings.map(\.kind))
        }
        let recorded = KinshipKind.ancestor(generations: 1)
        let grandparent = KinshipKind.ancestor(generations: 2)
        #expect(kinds(parent, me) == [grandparent, .parentInLaw])
        #expect(kinds(sibling, me) == [recorded, .siblingInLaw])
        for status in [PartnerStatus.unknown, .former] {
            couple.status = status
            try store.savePartnerLink(couple)
            #expect(kinds(parent, me) == [grandparent])
            #expect(kinds(sibling, me) == [recorded])
            #expect(!kinds(me, sibling).contains(.siblingInLaw))
        }
        couple.status = .current
        try store.savePartnerLink(couple)
        #expect(kinds(me, sibling).contains(.siblingInLaw))
        support.parentage = .step
        try store.saveParentLink(support)
        #expect(kinds(sibling, me) == [recorded])
        #expect(kinds(parent, me) == [grandparent])
        support.parentage = .biological
        try store.saveParentLink(support)
        #expect(kinds(sibling, me) == [recorded, .siblingInLaw])
        try store.unlinkParent(support.id)
        #expect(kinds(sibling, me) == [recorded])
        try store.saveParentLink(support)
        #expect(kinds(parent, me) == [grandparent, .parentInLaw])
        try store.unlinkPartner(couple.id)
        #expect(kinds(sibling, me) == [recorded])
        #expect(kinds(parent, me) == [grandparent])
    }

    @Test("Categories and partner links alone do not create parentage")
    mutating func categoriesAndPartners() {
        let a = person("A"), b = person("B"), child = person("Child")
        people[0].connections = [.family]; people[1].connections = [.family]
        partners.append(PartnerLink(firstID: a, secondID: b, status: .current))
        link(a, child)
        let result = graph.result(between: a, and: b)
        #expect(result.findings.isEmpty && result.partnerLink != nil && result.conflicts.isEmpty)
        #expect(kinds(b, child).isEmpty)
        #expect(graph.result(between: a, and: a) == KinshipResult())
        #expect(graph.result(between: a, and: UUID()) == KinshipResult())
    }

    @Test("A profile lists derived relatives closest first and leaves recorded links to their own sections")
    mutating func derivedRelatives() {
        let grand = person("Grand"), parent = person("Parent"), sibling = person("Sibling"), me = person("Me")
        let step = person("Step")
        link(grand, parent); link(parent, me); link(parent, sibling); link(step, me, .step)
        let relatives = graph.derivedRelatives(of: me)
        #expect(relatives.map(\.personID) == [grand, sibling])
        #expect(relatives.map { $0.findings.map(\.kind) } == [[.ancestor(generations: 2)], [.sibling(.unspecified)]])
    }

    @Test("The store recomputes kinship after link edits and removal, and across launches")
    func storeRecomputes() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Kin.sqlite")
        let store = try KinStore(storeURL: url)
        let mother = Person(firstName: "Synthetic Mother", gender: .female)
        let a = Person(firstName: "Synthetic A", gender: .male), b = Person(firstName: "Synthetic B", gender: .male)
        for person in [mother, a, b] { try store.savePerson(person) }
        #expect(store.kinship.result(between: a.id, and: b.id).findings.isEmpty)
        var first = ParentLink(parentID: mother.id, childID: a.id, parentage: .biological)
        try store.saveParentLink(first)
        try store.saveParentLink(ParentLink(parentID: mother.id, childID: b.id, parentage: .biological))
        #expect(store.kinship.result(between: a.id, and: b.id).findings.map(\.kind) == [.sibling(.unspecified)])
        first.parentage = .step
        try store.saveParentLink(first)
        #expect(store.kinship.result(between: a.id, and: b.id).findings.map(\.kind) == [.stepSibling])
        try store.close()

        let reopened = try KinStore(storeURL: url)
        defer { try? reopened.close() }
        #expect(reopened.people.count == 3)
        #expect(reopened.kinship.result(between: a.id, and: b.id).findings.map(\.kind) == [.stepSibling])
        try reopened.unlinkParent(first.id)
        #expect(reopened.kinship.result(between: a.id, and: b.id).findings.isEmpty)
        #expect(reopened.kinship.derivedRelatives(of: a.id).isEmpty)
    }

    @Test("One person can be marked as you; the choice persists and survives profile edits")
    func selfEntry() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Kin.sqlite")
        let store = try KinStore(storeURL: url)
        let a = Person(firstName: "Synthetic A"), b = Person(firstName: "Synthetic B")
        try store.savePerson(a); try store.savePerson(b)
        #expect(store.selfID == nil)
        // Older payloads have no key, and it is still omitted for everyone else.
        #expect(!String(decoding: try JSONEncoder().encode(a), as: UTF8.self).contains("savedIsSelf"))
        try store.setSelf(a.id)
        try store.setSelf(b.id)
        #expect(store.selfID == b.id && store.people.filter(\.isSelf).count == 1)
        var edited = try store.person(b.id)
        edited.notes = "Synthetic note"
        try store.savePerson(edited)
        #expect(throws: KinError.missingPerson) { try store.setSelf(UUID()) }
        try store.close()

        let reopened = try KinStore(storeURL: url)
        defer { try? reopened.close() }
        #expect(reopened.selfID == b.id)
        #expect(try reopened.person(b.id).notes == "Synthetic note")
        try reopened.setSelf(nil)
        #expect(reopened.selfID == nil)
        try reopened.setSelf(a.id)
        try reopened.deletePerson(a.id)
        #expect(reopened.selfID == nil && reopened.people.map(\.id) == [b.id])
    }
}

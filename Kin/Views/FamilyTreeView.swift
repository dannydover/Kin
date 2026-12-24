import SwiftUI

/// ViewThatFits needs the width of the longest title in *every* slot to
/// choose the single-button fallback before any shortcut starts wrapping.
private struct EqualShortcutLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let idealWidth = (sizes.map(\.width).max() ?? 0) * CGFloat(sizes.count)
        let proposedWidth = proposal.width ?? idealWidth
        let width = proposedWidth.isFinite ? max(idealWidth, proposedWidth) : idealWidth
        return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let width = bounds.width / CGFloat(subviews.count)
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(index) * width, y: bounds.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(width: width, height: bounds.height))
        }
    }
}

/// One person in the tree. The avatar applies Kin's photo rules, so anyone who
/// is or might be under 18 never shows a photo here.
struct FamilyTreeNode: View {
    let person: Person
    let label: String?
    var isCenter = false
    let today: Date
    var names = PersonNames()
    static let size = CGSize(width: 118, height: 124)

    private var captions: some View {
        VStack(spacing: KinSpacing.xs) {
            Text(verbatim: names.displayName(for: person)).kinTitleFont(KinTitleSize.compact, relativeTo: .caption)
                .foregroundStyle(KinTheme.text)
            if let label {
                Text(verbatim: label).font(.caption2).foregroundStyle(KinTheme.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
    }

    var body: some View {
        // Keep the card and its connecting lines in place. Give long names
        // the avatar’s space when both captions need more room.
        ViewThatFits(in: .vertical) {
            VStack(spacing: KinSpacing.xs) {
                PersonAvatar(person: person, today: today, size: 42, colorByGender: true)
                captions
            }
            captions
        }
        .padding(KinSpacing.xs).frame(width: Self.size.width, height: Self.size.height)
        .kinPanel(radius: KinRadius.node)
        .overlay { if isCenter { RoundedRectangle(cornerRadius: KinRadius.node).strokeBorder(KinTheme.accent, lineWidth: 2) } }
        .contentShape(RoundedRectangle(cornerRadius: KinRadius.node))
    }
}

/// The recorded family around one person: a pannable, zoomable tree and an
/// equivalent list. Both open the same existing entries.
struct FamilyTreeView: View {
    private enum Mode: String, CaseIterable, Identifiable {
        case tree = "Tree", list = "List"
        var id: String { rawValue }
    }
    let store: KinStore
    let today: Date
    @State private var centerID: UUID?
    @State private var chosenMode: Mode?
    @State private var zoom: CGFloat = 1
    @State private var pinchStart: CGFloat?
    @State private var choosing = false
    @State private var scroll = ScrollPosition()
    @State private var centeredOn: UUID?
    @State private var quickAdd: QuickAddRoute?
    @State private var showingKey = false
    @Environment(\.dynamicTypeSize) private var typeSize
    // Fixed-size nodes can't hold the largest text, so the list is the default there.
    private var mode: Mode { chosenMode ?? (typeSize.isAccessibilitySize ? .list : .tree) }
    private let gap = CGSize(width: 22, height: 60)
    private let margin: CGFloat = 28
    private let zoomRange: ClosedRange<CGFloat> = 0.4...2

    init(store: KinStore, center: UUID?, today: Date) {
        self.store = store; self.today = today
        _centerID = State(initialValue: center ?? store.selfID)
    }

    private func person(_ id: UUID) -> Person? { store.people.first { $0.id == id } }
    private func name(_ id: UUID) -> String {
        person(id).map { store.names.displayName(for: $0) } ?? "Person unavailable"
    }

    var body: some View {
        Group {
            if store.people.isEmpty {
                emptyState
            } else if let centerID, let center = person(centerID) {
                content(center, FamilyTree(centerID: centerID, people: store.people,
                                           parentLinks: store.parentLinks, partnerLinks: store.partnerLinks))
            } else {
                PersonChooser(store: store, title: "Family tree", guidance: chooserGuidance) { centerID = $0 }
            }
        }
        .kinForm().kinNavigationTitle("Family tree")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if !store.people.isEmpty { Button("Change center", systemImage: "scope") { choosing = true } }
                    Button("Add new person", systemImage: "person.badge.plus") { quickAdd = QuickAddRoute(sourceID: nil, kind: nil) }
                    if showsCanvas {
                        Button("Line key", systemImage: "info.circle") { showingKey = true }
                        Button("Zoom in", systemImage: "plus.magnifyingglass") { setZoom(zoom * 1.25) }.disabled(zoom >= zoomRange.upperBound)
                        Button("Zoom out", systemImage: "minus.magnifyingglass") { setZoom(zoom / 1.25) }.disabled(zoom <= zoomRange.lowerBound)
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Tree options").accessibilityIdentifier("family-tree-options")
            }
        }
        .sheet(item: $quickAdd) { route in
            NavigationStack {
                // A person added on their own becomes the center, so building can continue from them.
                QuickAddPersonView(store: store, route: route) { if route.sourceID == nil { centerID = $0 } }
            }
        }
        .sheet(isPresented: $showingKey) { NavigationStack { FamilyTreeKey() } }
        .sheet(isPresented: $choosing) {
            NavigationStack {
                PersonChooser(store: store, title: "Center tree on", guidance: chooserGuidance) { centerID = $0; choosing = false }
                    .toolbar { SheetEditActions(cancel: { choosing = false }) }
            }
        }
        .notebookAvailability(store)
    }

    @ScaledMetric(relativeTo: .largeTitle) private var emptyIconSize: CGFloat = 56

    /// Laid out like the home screen's empty state, so the shared primary button
    /// spans the content width instead of shrinking to its label.
    private var emptyState: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "tree").resizable().scaledToFit()
                    .frame(width: emptyIconSize, height: emptyIconSize).foregroundStyle(KinTheme.accent)
                    .accessibilityHidden(true)
                VStack(spacing: 12) {
                    Text("No people yet").kinTitleFont(KinTitleSize.brand, relativeTo: .largeTitle)
                        .foregroundStyle(KinTheme.text).multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text("Add a person, then add their parents, partners and children here.")
                        .font(.body).foregroundStyle(KinTheme.secondary).multilineTextAlignment(.center)
                }.fixedSize(horizontal: false, vertical: true)
                KinFormAction(title: "Add your first person") {
                    quickAdd = QuickAddRoute(sourceID: nil, kind: nil)
                }
            }.padding(28).padding(.top, 32).frame(maxWidth: 520).frame(maxWidth: .infinity)
        }
    }

    private var chooserGuidance: Text {
        Text("Choose who the tree centers on. To open on yourself every time, open your own entry, tap \(FeatureReference.edit), then tap \(FeatureReference.thisIsMe).")
    }

    private func content(_ center: Person, _ tree: FamilyTree) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Picker("View", selection: Binding(get: { mode }, set: { chosenMode = $0 })) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("family-tree-mode")
                if !listScrollsEverything { intro(center, tree) }
            }.padding(.horizontal, 16).padding(.vertical, 10)
            if mode == .tree { canvas(tree) } else { list(tree, center: center) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !listScrollsEverything { addActions(center) } }
    }

    /// At accessibility text sizes the intro and add actions would fill the screen
    /// around the list, so in List view they scroll with the people instead.
    private var listScrollsEverything: Bool { mode == .list && typeSize.isAccessibilitySize }

    private func intro(_ center: Person, _ tree: FamilyTree) -> some View {
                Group {
                    if tree.nodes.count == 1 {
                        Text("No parents, partners or children are recorded for \(store.names.displayName(for: center)) yet. Add them from their entry.")
                    } else if mode == .tree {
                        Text("Lines show parents, children and partners. \(keyLink)")
                            .environment(\.openURL, OpenURLAction { url in
                                guard url == Self.keyURL else { return .systemAction }
                                showingKey = true
                                return .handled
                            })
                    } else {
                        Text("Everyone connected to \(store.names.displayName(for: center)) through recorded parent and partner links, by generation.")
                    }
                }.font(.footnote).foregroundStyle(KinTheme.helperText).fixedSize(horizontal: false, vertical: true)
    }

    private static let keyURL = URL(string: "kin-family-tree:line-key")!
    private var keyLink: Text {
        var label = AttributedString(String(localized: "See the line key"))
        label.link = Self.keyURL
        label.underlineStyle = .single
        return Text(label)
    }

    private var showsCanvas: Bool {
        mode == .tree && centerID.flatMap(person) != nil
    }
    private func kinds(for person: Person) -> [AddRelationshipKind] {
        AgeRules(calendar: .current).showsPartnerAndChildSections(for: person.birthday, on: today) ? [.parent, .partner, .child] : [.parent]
    }
    /// Quick entry for the person at the center; other people offer the same from their context menu.
    private func addActions(_ center: Person) -> some View {
        FamilyTreeActionBar(personName: store.names.displayName(for: center), kinds: kinds(for: center)) { kind in
            quickAdd = QuickAddRoute(sourceID: center.id, kind: kind)
        }
    }
    @ViewBuilder private func nodeMenu(_ person: Person, in tree: FamilyTree) -> some View {
        if person.id != tree.centerID { Button("Center tree here", systemImage: "scope") { centerID = person.id } }
        ForEach(kinds(for: person), id: \.title) { kind in
            Button(kind.title, systemImage: "plus") { quickAdd = QuickAddRoute(sourceID: person.id, kind: kind) }
        }
    }

    private func setZoom(_ value: CGFloat) { zoom = min(max(value, zoomRange.lowerBound), zoomRange.upperBound) }

    // MARK: Tree

    private func origin(_ node: FamilyTree.Node, in tree: FamilyTree) -> CGPoint {
        CGPoint(x: margin + node.column * (FamilyTreeNode.size.width + gap.width),
                y: margin + CGFloat(node.generation - tree.generations.lowerBound) * (FamilyTreeNode.size.height + gap.height))
    }
    private func frame(_ id: UUID, in tree: FamilyTree) -> CGRect? {
        tree.node(id).map { CGRect(origin: origin($0, in: tree), size: FamilyTreeNode.size) }
    }

    private func canvas(_ tree: FamilyTree) -> some View {
        let size = CGSize(
            width: margin * 2 + tree.width * FamilyTreeNode.size.width + (tree.width - 1) * gap.width,
            height: margin * 2 + CGFloat(tree.generations.count) * (FamilyTreeNode.size.height + gap.height) - gap.height)
        return GeometryReader { viewport in
            ScrollView([.horizontal, .vertical]) {
                ZStack(alignment: .topLeading) {
                    Canvas { context, _ in drawLinks(tree, in: &context) }
                        .frame(width: size.width, height: size.height).accessibilityHidden(true)
                    ForEach(tree.nodes) { node in
                        if let person = person(node.id) {
                            let origin = origin(node, in: tree)
                            nodeLink(person, node, in: tree).offset(x: origin.x, y: origin.y)
                        }
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .scaleEffect(zoom, anchor: .topLeading)
                .frame(width: size.width * zoom, height: size.height * zoom, alignment: .topLeading)
            }
            .scrollPosition($scroll)
            .simultaneousGesture(MagnifyGesture()
                .onChanged { value in
                    let start = pinchStart ?? zoom
                    pinchStart = start; setZoom(start * value.magnification)
                }
                .onEnded { _ in pinchStart = nil })
            // Center once per chosen person, so returning from an entry keeps the user's place.
            .onChange(of: tree.centerID, initial: true) {
                guard centeredOn != tree.centerID, let box = frame(tree.centerID, in: tree) else { return }
                centeredOn = tree.centerID
                scroll.scrollTo(point: CGPoint(x: max(0, box.midX * zoom - viewport.size.width / 2),
                                               y: max(0, box.midY * zoom - viewport.size.height / 2)))
            }
            .accessibilityIdentifier("family-tree-canvas")
        }
    }

    private func nodeLink(_ person: Person, _ node: FamilyTree.Node, in tree: FamilyTree) -> some View {
        NavigationLink(value: person.id) {
            FamilyTreeNode(person: person, label: label(for: person, in: tree), isCenter: person.id == tree.centerID,
                           today: today, names: store.names)
        }
        .buttonStyle(.plain)
        .contextMenu { nodeMenu(person, in: tree) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenSummary(person, node, in: tree)))
        .accessibilityHint("Opens their entry.")
        .accessibilityAction(named: "Center tree here") { centerID = person.id }
        .accessibilityIdentifier("family-tree-node-" + person.id.uuidString)
    }

    private func label(for person: Person, in tree: FamilyTree) -> String? {
        if person.id == tree.centerID { return person.isSelf ? "You" : "Center" }
        return KinshipLabel.text(person.id, to: tree.centerID, in: store)
    }

    /// The same facts the lines show, in words.
    private func connections(of id: UUID, in tree: FamilyTree) -> [String] {
        var lines = tree.parentLinks.filter { $0.childID == id }.map { "Parent (\(KinshipLabel.parent($0.parentage))): \(name($0.parentID))" }
        lines += tree.partnerLinks.filter { $0.firstID == id || $0.secondID == id }.map {
            "\(KinshipLabel.partner($0.status)): \(name($0.other(than: id)))"
        }
        lines += tree.parentLinks.filter { $0.parentID == id }.map { "Child (\(KinshipLabel.parent($0.parentage))): \(name($0.childID))" }
        if tree.node(id)?.hasRecordedParents == false { lines.append("No parents recorded") }
        return lines
    }
    private func spokenSummary(_ person: Person, _ node: FamilyTree.Node, in tree: FamilyTree) -> String {
        ([store.names.displayName(for: person)] + [label(for: person, in: tree)].compactMap { $0 } + connections(of: person.id, in: tree))
            .joined(separator: ". ")
    }

    private func drawLinks(_ tree: FamilyTree, in context: inout GraphicsContext) {
        for node in tree.nodes where !node.hasRecordedParents {
            guard let box = frame(node.id, in: tree) else { continue }
            var stub = Path()
            stub.move(to: CGPoint(x: box.midX, y: box.minY)); stub.addLine(to: CGPoint(x: box.midX, y: box.minY - 16))
            FamilyTreeLineStyle.noParents.draw(stub, in: &context)
        }
        for link in tree.partnerLinks {
            guard let first = frame(link.firstID, in: tree), let second = frame(link.secondID, in: tree) else { continue }
            let left = first.minX <= second.minX ? first : second, right = first.minX <= second.minX ? second : first
            var path = Path(), middle: CGPoint
            if left.minY == right.minY && right.minX - left.maxX <= gap.width + 1 {
                path.move(to: CGPoint(x: left.maxX, y: left.midY)); path.addLine(to: CGPoint(x: right.minX, y: left.midY))
                middle = CGPoint(x: (left.maxX + right.minX) / 2, y: left.midY)
            } else {
                // Partners separated by other people arc over the row instead of running behind it.
                let from = CGPoint(x: left.midX + 18, y: left.minY), to = CGPoint(x: right.midX - 18, y: right.minY)
                middle = CGPoint(x: (from.x + to.x) / 2, y: min(from.y, to.y) - 22)
                path.move(to: from); path.addQuadCurve(to: to, control: CGPoint(x: middle.x, y: middle.y - 22))
            }
            FamilyTreeLineStyle.partner(link.status).draw(path, in: &context, markerAt: middle)
        }
        let incoming = Dictionary(grouping: tree.parentLinks, by: \.childID)
        for (childID, links) in incoming {
            guard let child = frame(childID, in: tree) else { continue }
            let ordered = links.sorted { (frame($0.parentID, in: tree)?.midX ?? 0) < (frame($1.parentID, in: tree)?.midX ?? 0) }
            for (index, link) in ordered.enumerated() {
                guard let parent = frame(link.parentID, in: tree) else { continue }
                // Each parent's line reaches the child separately, so its style stays readable.
                let arrival = CGPoint(x: child.midX + (CGFloat(index) - CGFloat(ordered.count - 1) / 2) * 14, y: child.minY)
                var path = Path(), middle: CGPoint
                if parent.maxY < child.minY {
                    let turn = arrival.y - gap.height / 2 + (CGFloat(index) - CGFloat(ordered.count - 1) / 2) * 6
                    path.move(to: CGPoint(x: parent.midX, y: parent.maxY)); path.addLine(to: CGPoint(x: parent.midX, y: turn))
                    path.addLine(to: CGPoint(x: arrival.x, y: turn)); path.addLine(to: arrival)
                    middle = CGPoint(x: arrival.x, y: (turn + arrival.y) / 2)
                } else {
                    path.move(to: CGPoint(x: parent.midX, y: parent.midY)); path.addLine(to: arrival)
                    middle = CGPoint(x: (parent.midX + arrival.x) / 2, y: (parent.midY + arrival.y) / 2)
                }
                FamilyTreeLineStyle.parent(link.parentage).draw(path, in: &context, markerAt: middle)
            }
        }
    }

    // MARK: List

    private func list(_ tree: FamilyTree, center: Person) -> some View {
        List {
            if listScrollsEverything {
                Section { intro(center, tree) }.listRowBackground(Color.clear)
            }
            ForEach(Array(tree.generations), id: \.self) { generation in
                Section {
                    ForEach(tree.nodes.filter { $0.generation == generation }) { node in
                        if let person = person(node.id) {
                            NavigationLink(value: person.id) {
                                HStack(alignment: .top, spacing: 12) {
                                    PersonAvatar(person: person, today: today, size: 38, colorByGender: true)
                                    VStack(alignment: .leading, spacing: 3) {
                                        KinTitle(text: store.names.displayName(for: person), size: KinTitleSize.section)
                                        if let label = label(for: person, in: tree) {
                                            Text(verbatim: label).font(.subheadline.weight(.semibold))
                                        }
                                        ForEach(connections(of: person.id, in: tree), id: \.self) {
                                            Text(verbatim: $0).font(.caption).foregroundStyle(KinTheme.secondary)
                                        }
                                    }.fixedSize(horizontal: false, vertical: true)
                                }.padding(.vertical, 3)
                            }
                            .contextMenu { nodeMenu(person, in: tree) }
                            .accessibilityAction(named: "Center tree here") { centerID = person.id }
                            .accessibilityIdentifier("family-tree-row-" + person.id.uuidString)
                        }
                    }
                } header: { KinSectionHeading(text: FamilyTree.generationTitle(generation)) }
            }.listRowBackground(KinTheme.editableFormRow)
            if listScrollsEverything {
                Section { addActions(center) }
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            }
        }.listStyle(.insetGrouped).scrollContentBackground(.hidden)
    }
}

/// The same actions are available in Tree, List and the compact chooser.
struct FamilyTreeActionBar: View {
    let personName: String
    let kinds: [AddRelationshipKind]
    let add: (AddRelationshipKind) -> Void
    @State private var choosingRelative = false

    private func shortTitle(_ kind: AddRelationshipKind) -> String {
        switch kind {
        case .parent: "Parent"
        case .partner: "Partner"
        case .child: "Child"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KinSpacing.s) {
            Text("Add to \(personName)").font(.caption).foregroundStyle(KinTheme.helperText)
            ViewThatFits(in: .horizontal) {
                EqualShortcutLayout {
                    ForEach(kinds, id: \.self) { kind in
                        RelationshipProfileAction(title: shortTitle(kind), systemImage: "plus", inBar: true) {
                            add(kind)
                        }
                        .accessibilityLabel(kind.title)
                        .accessibilityIdentifier("quick-" + shortTitle(kind).lowercased())
                        .overlay(alignment: .leading) {
                            if kind != kinds.first {
                                Rectangle().fill(KinTheme.divider).frame(width: 1)
                                    .padding(.vertical, KinSpacing.m).allowsHitTesting(false)
                            }
                        }
                    }
                }
                RelationshipProfileAction(title: "Add relative", systemImage: "plus", inBar: true) {
                    choosingRelative = true
                }
            }
            .background(KinTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: KinRadius.node))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, KinSpacing.l).padding(.vertical, KinSpacing.s).background(KinTheme.background)
        .confirmationDialog("Add to \(personName)", isPresented: $choosingRelative, titleVisibility: .visible) {
            ForEach(kinds, id: \.self) { kind in
                Button(kind.title) { add(kind) }
            }
        }
    }
}

import SwiftUI

/// One line style in the family tree. The tree and its key both draw from
/// these values, so the key always matches what the tree shows.
struct FamilyTreeLineStyle {
    let color: Color
    let width: CGFloat
    let dash: [CGFloat]
    var cap: CGLineCap = .round
    /// A question mark on the line: the type or status isn't specified.
    let marked: Bool

    static func parent(_ parentage: Parentage) -> Self {
        Self(color: KinTheme.secondary, width: 1.5,
             dash: parentage == .adoptive ? [7, 5] : parentage == .step ? [1.5, 5] : [],
             marked: parentage == .unspecified)
    }
    static func partner(_ status: PartnerStatus) -> Self {
        Self(color: KinTheme.accent, width: 2, dash: status == .former ? [6, 5] : [], marked: status == .unknown)
    }
    /// The short stub above someone with no recorded parents.
    static let noParents = Self(color: KinTheme.secondary.opacity(0.6), width: 1.5, dash: [2, 4], cap: .butt, marked: false)

    var stroke: StrokeStyle { StrokeStyle(lineWidth: width, lineCap: cap, dash: dash) }

    func draw(_ path: Path, in context: inout GraphicsContext, markerAt middle: CGPoint? = nil) {
        context.stroke(path, with: .color(color), style: stroke)
        if marked, let middle { Self.drawMarker(at: middle, in: &context) }
    }
    static func drawMarker(at point: CGPoint, in context: inout GraphicsContext) {
        let circle = CGRect(x: point.x - 8, y: point.y - 8, width: 16, height: 16)
        context.fill(Path(ellipseIn: circle), with: .color(KinTheme.background))
        context.stroke(Path(ellipseIn: circle), with: .color(KinTheme.secondary), lineWidth: 1)
        context.draw(Text(verbatim: "?").font(.caption2.weight(.bold)).foregroundStyle(KinTheme.secondary), at: point)
    }
}

/// What a key row draws beside its words.
enum FamilyTreeKeySample {
    case line(FamilyTreeLineStyle, vertical: Bool)
    case noParents
    case center
}

/// One entry in the line key: a drawn sample and what it means in words.
struct FamilyTreeKeyRow: View {
    let sample: FamilyTreeKeySample
    let title: String
    let detail: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                      : AnyLayout(HStackLayout(spacing: 14))) {
            Canvas { context, size in draw(in: &context, size: size) }
                .frame(width: 64, height: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(KinTheme.text)
                Text(detail).font(.footnote).foregroundStyle(KinTheme.secondary)
            }.fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let mid = CGPoint(x: size.width / 2, y: size.height / 2)
        switch sample {
        case .line(let style, let vertical):
            var path = Path()
            if vertical {
                path.move(to: CGPoint(x: mid.x, y: 2)); path.addLine(to: CGPoint(x: mid.x, y: size.height - 2))
            } else {
                path.move(to: CGPoint(x: 4, y: mid.y)); path.addLine(to: CGPoint(x: size.width - 4, y: mid.y))
            }
            style.draw(path, in: &context, markerAt: mid)
        case .noParents:
            let card = CGRect(x: mid.x - 18, y: size.height - 20, width: 36, height: 20)
            context.stroke(Path(roundedRect: card, cornerRadius: 5), with: .color(KinTheme.border), lineWidth: 1)
            var stub = Path()
            stub.move(to: CGPoint(x: mid.x, y: card.minY)); stub.addLine(to: CGPoint(x: mid.x, y: card.minY - 16))
            FamilyTreeLineStyle.noParents.draw(stub, in: &context)
        case .center:
            let card = CGRect(x: mid.x - 18, y: mid.y - 14, width: 36, height: 28)
            context.stroke(Path(roundedRect: card, cornerRadius: 6), with: .color(KinTheme.accent), lineWidth: 2)
        }
    }
}

/// Explains every mark in the family tree, kept on its own screen so the tree
/// stays the focus of the Family tree screen.
struct FamilyTreeKey: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Group {
                Section {
                    FamilyTreeKeyRow(sample: .line(.parent(.biological), vertical: true),
                                     title: "Biological parent", detail: "Solid line")
                    FamilyTreeKeyRow(sample: .line(.parent(.adoptive), vertical: true),
                                     title: "Adoptive parent", detail: "Dashed line")
                    FamilyTreeKeyRow(sample: .line(.parent(.step), vertical: true),
                                     title: "Step-parent", detail: "Dotted line")
                    FamilyTreeKeyRow(sample: .line(.parent(.unspecified), vertical: true),
                                     title: "Parent, type not specified", detail: "Solid line with a question mark")
                } header: { KinSectionHeading(text: "Parents and children") } footer: {
                    Text("These lines run down from a parent to their child.").foregroundStyle(KinTheme.helperText)
                }
                Section {
                    FamilyTreeKeyRow(sample: .line(.partner(.current), vertical: false),
                                     title: "Partner", detail: "Orange line")
                    FamilyTreeKeyRow(sample: .line(.partner(.former), vertical: false),
                                     title: "Former partner", detail: "Dashed orange line")
                    FamilyTreeKeyRow(sample: .line(.partner(.unknown), vertical: false),
                                     title: "Partner, status not specified", detail: "Orange line with a question mark")
                } header: { KinSectionHeading(text: "Partners") } footer: {
                    Text("Partner lines join two people side by side. When other people are between them, the line arches over the row.")
                        .foregroundStyle(KinTheme.helperText)
                }
                Section {
                    FamilyTreeKeyRow(sample: .center, title: "Center of the tree", detail: "Orange outline around their card")
                    FamilyTreeKeyRow(sample: .noParents, title: "No parents recorded", detail: "Short dotted line above their card")
                } header: { KinSectionHeading(text: "Other marks") }
            }.listRowBackground(KinTheme.editableFormRow)
        }
        .listStyle(.insetGrouped).kinForm()
        .navigationTitle("Line key").navigationBarTitleDisplayMode(.inline)
        .toolbar { SheetEditActions(confirmTitle: "Done", confirm: { dismiss() }) }
    }
}

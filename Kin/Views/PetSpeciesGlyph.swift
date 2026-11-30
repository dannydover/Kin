import SwiftUI

/// The approved pet badge is shared by Main list cards and profile rows.
struct PetBadge: View {
    let preset: PetSpeciesPreset
    @ScaledMetric(relativeTo: .body) private var size = KinTheme.childDiscDiameter

    var body: some View {
        PetSpeciesGlyph(preset: preset)
            .foregroundStyle(KinTheme.accent)
            .kinAvatarShadow(size: size)
            .frame(width: size, height: size)
            .background {
                Circle().fill(KinTheme.petDisc)
                    .overlay(Circle().strokeBorder(KinTheme.discRim, lineWidth: size * 0.025))
                    .kinAvatarShadow(size: size)
            }
            .accessibilityHidden(true) // The adjacent species text supplies the meaning.
    }
}

/// Single-color species mark, sized independently from the badge circle.
struct PetSpeciesGlyph: View {
    let preset: PetSpeciesPreset
    @ScaledMetric(relativeTo: .caption) private var drawingSize = 16.0

    var body: some View {
        switch preset {
        case .turtle:
            Image(systemName: "tortoise.fill").font(.caption2.weight(.semibold))
        case .other:
            Image(systemName: "pawprint.fill").font(.caption2.weight(.semibold))
        case .dog, .cat, .rabbit, .horse:
            Canvas { context, size in
                let scale = size.width / 52
                let transform = CGAffineTransform(scaleX: scale, y: scale)
                context.fill(silhouette.applying(transform), with: .foreground,
                             style: FillStyle(eoFill: true))
                if preset == .cat {
                    context.stroke(whiskers.applying(transform), with: .foreground,
                                   style: StrokeStyle(lineWidth: 2.2 * scale, lineCap: .round))
                }
            }.frame(width: drawingSize, height: drawingSize)
        }
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private var silhouette: Path {
        var p = Path()
        func hole(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            p.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
        }
        switch preset {
        case .dog:
            p.move(to: point(11, 13))
            p.addCurve(to: point(4, 25), control1: point(8, 11), control2: point(4, 17))
            p.addCurve(to: point(13, 31), control1: point(4, 32), control2: point(8, 35))
            p.addCurve(to: point(26, 44), control1: point(15, 41), control2: point(21, 44))
            p.addCurve(to: point(39, 31), control1: point(32, 44), control2: point(38, 40))
            p.addCurve(to: point(48, 25), control1: point(44, 35), control2: point(48, 32))
            p.addCurve(to: point(40, 13), control1: point(48, 17), control2: point(44, 11))
            p.addCurve(to: point(11, 13), control1: point(32, 6), control2: point(20, 6))
            p.closeSubpath()
            p.move(to: point(21, 31))
            p.addCurve(to: point(31, 31), control1: point(21, 28), control2: point(31, 28))
            p.addCurve(to: point(26, 35), control1: point(31, 33), control2: point(27, 35))
            p.addCurve(to: point(21, 31), control1: point(24, 35), control2: point(21, 33))
            p.closeSubpath()
            hole(18, 24, 2.6)
            hole(34, 24, 2.6)
        case .cat:
            p.move(to: point(8, 10))
            p.addCurve(to: point(12, 9), control1: point(8, 7), control2: point(10, 7))
            p.addLine(to: point(21, 16))
            p.addCurve(to: point(31, 16), control1: point(24, 15), control2: point(28, 15))
            p.addLine(to: point(40, 9))
            p.addCurve(to: point(44, 10), control1: point(42, 7), control2: point(44, 8))
            p.addLine(to: point(44, 25))
            p.addCurve(to: point(41, 39), control1: point(46, 29), control2: point(45, 35))
            p.addCurve(to: point(11, 39), control1: point(35, 46), control2: point(17, 46))
            p.addCurve(to: point(8, 25), control1: point(7, 35), control2: point(6, 29))
            p.closeSubpath()
            p.move(to: point(23, 34))
            p.addLine(to: point(29, 34))
            p.addLine(to: point(26, 38))
            p.closeSubpath()
            hole(18, 29, 2.4)
            hole(34, 29, 2.4)
        case .rabbit:
            p.move(to: point(14, 27))
            p.addCurve(to: point(12, 5), control1: point(10, 20), control2: point(8, 9))
            p.addCurve(to: point(24, 23), control1: point(17, 1), control2: point(23, 13))
            p.addLine(to: point(28, 23))
            p.addCurve(to: point(40, 5), control1: point(29, 13), control2: point(35, 1))
            p.addCurve(to: point(38, 27), control1: point(44, 9), control2: point(42, 20))
            p.addCurve(to: point(43, 39), control1: point(42, 30), control2: point(44, 34))
            p.addCurve(to: point(26, 49), control1: point(42, 46), control2: point(35, 49))
            p.addCurve(to: point(9, 39), control1: point(17, 49), control2: point(10, 46))
            p.addCurve(to: point(14, 27), control1: point(8, 34), control2: point(10, 30))
            p.closeSubpath()
            p.move(to: point(23, 40))
            p.addLine(to: point(29, 40))
            p.addLine(to: point(26, 44))
            p.closeSubpath()
            hole(19, 36, 2.4)
            hole(33, 36, 2.4)
        case .horse:
            p.move(to: point(15, 18))
            p.addCurve(to: point(11, 5), control1: point(12, 14), control2: point(10, 9))
            p.addCurve(to: point(15, 5), control1: point(11, 3), control2: point(13, 3))
            p.addLine(to: point(22, 12))
            p.addCurve(to: point(30, 12), control1: point(25, 11), control2: point(27, 11))
            p.addLine(to: point(37, 5))
            p.addCurve(to: point(41, 5), control1: point(39, 3), control2: point(41, 3))
            p.addCurve(to: point(37, 18), control1: point(42, 10), control2: point(40, 14))
            p.addCurve(to: point(37, 34), control1: point(39, 22), control2: point(39, 28))
            p.addLine(to: point(36, 41))
            p.addCurve(to: point(26, 49), control1: point(35, 47), control2: point(32, 49))
            p.addCurve(to: point(16, 41), control1: point(20, 49), control2: point(17, 47))
            p.addLine(to: point(15, 34))
            p.addCurve(to: point(15, 18), control1: point(13, 28), control2: point(13, 22))
            p.closeSubpath()
            p.move(to: point(26, 16))
            p.addCurve(to: point(25, 30), control1: point(24, 20), control2: point(24, 25))
            p.addLine(to: point(26, 34))
            p.addLine(to: point(28, 28))
            p.addCurve(to: point(26, 16), control1: point(29, 24), control2: point(28, 19))
            p.closeSubpath()
            hole(19, 26, 1.8)
            hole(33, 26, 1.8)
            hole(23, 41, 1.35)
            hole(29, 41, 1.35)
        case .turtle, .other: break
        }
        return p
    }

    private var whiskers: Path {
        var p = Path()
        p.move(to: point(3, 30))
        p.addLine(to: point(12, 32))
        p.move(to: point(4, 39))
        p.addLine(to: point(12, 36))
        p.move(to: point(49, 30))
        p.addLine(to: point(40, 32))
        p.move(to: point(48, 39))
        p.addLine(to: point(40, 36))
        return p
    }
}

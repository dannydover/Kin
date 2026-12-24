import SwiftUI
import CoreText

// Kin design system tokens. See Development/DesignSystem.md for when to use each.
// New UI takes colors, title sizes, spacing and corner radii from here rather
// than literals; scripts/check-design.py enforces the color, font and radius rules.

/// Stack spacing and padding. Pick the nearest step; don't invent in-between values.
enum KinSpacing {
    /// Between a title and its own subtitle lines.
    static let xxs: CGFloat = 2
    /// Between closely related lines in a row (name and age).
    static let xs: CGFloat = 4
    /// Between an icon and its label, or between compact chips.
    static let s: CGFloat = 8
    /// Default row content spacing: avatar to text, badge to text.
    static let m: CGFloat = 12
    /// Screen-edge inset for content outside a Form, and pinned action bars.
    static let l: CGFloat = 16
    /// Inner padding of a `KinCard`.
    static let xl: CGFloat = 20
    /// Between editor sections and other major blocks.
    static let xxl: CGFloat = 24
}

/// Corner radii, from smallest control to largest card.
enum KinRadius {
    /// Inline fields.
    static let control: CGFloat = 10
    /// Compact cards such as `FamilyTreeNode`.
    static let node: CGFloat = 14
    /// Default `kinPanel()` surface: Main list rows.
    static let panel: CGFloat = 18
    /// Hero cards: profile summary, `KinCard`.
    static let card: CGFloat = 22
}

/// Point sizes for `KinTitle`, the serif brand face. All scale with Dynamic Type.
enum KinTitleSize {
    /// The “Kin” wordmark in the Main list navigation bar, and empty-state headlines.
    static let brand: CGFloat = 28
    /// A person’s name in their profile header.
    static let profile: CGFloat = 22
    /// Main list card names and toolbar titles; `KinTitle`'s default.
    static let card: CGFloat = 19
    /// Names in navigation rows such as `PersonRow`.
    static let row: CGFloat = 17
    /// `KinSectionHeading` and names in generation lists.
    static let section: CGFloat = 15
    /// Names inside dense relationship and pet rows.
    static let compact: CGFloat = 14
}

/// Fixed sizes shared by controls and avatars.
enum KinSize {
    /// Minimum hit target for every tappable element (Apple HIG).
    static let minimumTapTarget: CGFloat = 44
    /// Shared leading column for profile avatars, badges and action symbols.
    static let profileColumn: CGFloat = 38
    static let profileActionHeight: CGFloat = 52
}

// Named assets preserve the warm palette across system materials and custom surfaces.
enum KinTheme {
    static let background = Color("KinBackground")
    static let surface = Color("KinSurface")
    static let field = Color("KinField")
    static let text = Color("KinText")
    static let secondary = Color("KinSecondary")
    // Opaque adaptive secondary ink chosen for the actual warm footer background.
    static let helperInk = UIColor { traits in
        // Kin's warm background is dark in both asset appearances. Adapt to
        // Increase Contrast while retaining readable ink on that actual surface.
        UIColor(white: traits.accessibilityContrast == .high ? 0.92 : 0.78, alpha: 1)
    }
    static let helperText = Color(uiColor: helperInk)
    static let accent = Color("KinAccent")
    static let destructive = Color(uiColor: .systemRed)
    static let sage = Color("KinSage")
    static let border = Color("KinBorder")
    static let editableFormRow = surface
    static let editorSectionSpacing = KinSpacing.xxl
    static let formHelpParagraphSpacing = KinSpacing.m
    static let divider = Color(red: 0.36, green: 0.21, blue: 0.12)
    static let panel = LinearGradient(colors: [surface, field], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let backdrop = LinearGradient(
        stops: [.init(color: Color(red: 0.107, green: 0.037, blue: 0), location: 0),
                .init(color: background, location: 1)],
        startPoint: .top, endPoint: .bottom
    )
    static let clay = LinearGradient(colors: [Color(red: 0.949, green: 0.627, blue: 0.486),
                                               Color(red: 0.875, green: 0.514, blue: 0.361)],
                                     startPoint: .top, endPoint: .bottom)
    static let cream = LinearGradient(colors: [Color(red: 0.969, green: 0.953, blue: 0.918),
                                                Color(red: 0.894, green: 0.871, blue: 0.816)],
                                      startPoint: .top, endPoint: .bottom)
    private static let avatarPink = LinearGradient(
        colors: [Color(red: 255 / 255, green: 217 / 255, blue: 227 / 255),
                 Color(red: 231 / 255, green: 167 / 255, blue: 185 / 255)],
        startPoint: .top, endPoint: .bottom
    )
    private static let avatarBlue = LinearGradient(
        colors: [Color(red: 213 / 255, green: 232 / 255, blue: 255 / 255),
                 Color(red: 156 / 255, green: 191 / 255, blue: 218 / 255)],
        startPoint: .top, endPoint: .bottom
    )
    static func genderDisc(for gender: Gender) -> LinearGradient {
        switch gender {
        case .female: avatarPink
        case .male: avatarBlue
        case .unknown, .other: cream
        }
    }
    static let childDiscDiameter = 34.0
    static let petDisc = LinearGradient(
        colors: [Color(red: 0.37, green: 0.25, blue: 0.16),
                 Color(red: 0.205, green: 0.12, blue: 0.064)],
        startPoint: .top, endPoint: .bottom
    )
    static let discRim = LinearGradient(stops: [
        .init(color: .white.opacity(0.55), location: 0), .init(color: .clear, location: 0.35),
        .init(color: .clear, location: 0.7), .init(color: .white.opacity(0.25), location: 1)
    ], startPoint: .top, endPoint: .bottom)
    static let clayInk = Color(red: 0.19, green: 0.10, blue: 0.06)
    @MainActor private static let brandDescriptor: CTFontDescriptor? = {
        guard let url = Bundle.main.url(forResource: "LibreBaskerville", withExtension: "ttf"),
              let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        guard let descriptor = descriptors.first else { return nil }
        return CTFontDescriptorCreateCopyWithVariation(descriptor, NSNumber(value: 0x77676874), 700)
    }()
    @MainActor static func titleFont(_ size: CGFloat) -> Font {
        guard let brandDescriptor else { return .system(size: size, weight: .bold, design: .serif) }
        return Font(CTFontCreateWithFontDescriptor(brandDescriptor, size, nil))
    }
    static func ink(_ gender: Gender) -> Color { Color("Avatar_\((gender == .other ? "unknown" : gender.rawValue))") }
    static func wash(_ gender: Gender) -> Color { Color("AvatarWash_\((gender == .other ? "unknown" : gender.rawValue))") }
}
struct KinSectionHeading: View {
    let text: String
    var body: some View {
        KinTitle(text: text, size: KinTitleSize.section)
            .foregroundStyle(KinTheme.text)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}
struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.caption.weight(.medium)).tracking(1.5)
            .foregroundStyle(KinTheme.secondary).accessibilityAddTraits(.isHeader)
    }
}
struct KinCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 18) { content }
            .frame(maxWidth: .infinity, alignment: .leading).padding(KinSpacing.xl)
            .kinPanel(radius: KinRadius.card)
    }
}
struct KinTitle: View {
    let text: String
    @ScaledMetric(relativeTo: .headline) private var size: CGFloat = KinTitleSize.card

    init(text: String, size: CGFloat = KinTitleSize.card) {
        self.text = text
        _size = ScaledMetric(wrappedValue: size, relativeTo: .headline)
    }

    var body: some View {
        Text(text).font(KinTheme.titleFont(size)).fixedSize(horizontal: false, vertical: true)
    }
}

/// Sets any `Text` (including localized and interpolated text) in the serif at a
/// `KinTitleSize`, scaling with Dynamic Type like `KinTitle`.
struct KinTitleFont: ViewModifier {
    @ScaledMetric private var size: CGFloat

    init(size: CGFloat, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    func body(content: Content) -> some View { content.font(KinTheme.titleFont(size)) }
}

extension View {
    /// Keep the native title for navigation history, Back and accessibility.
    /// The principal item supplies Kin’s typeface without styling system screens.
    func kinNavigationTitle(_ title: String, showsTitle: Bool = true) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    KinTitle(text: title)
                        .foregroundStyle(KinTheme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .accessibilityAddTraits(.isHeader)
                        .opacity(showsTitle ? 1 : 0)
                        .accessibilityHidden(!showsTitle)
                }
            }
    }

    func kinBirthdayWheel() -> some View {
        padding(.horizontal, KinSpacing.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .kinForm()
            .kinNavigationTitle("Birthday")
    }

    func kinTitleFont(_ size: CGFloat = KinTitleSize.card, relativeTo style: Font.TextStyle = .headline) -> some View {
        modifier(KinTitleFont(size: size, relativeTo: style))
    }
}

func spokenAgeOrGrade(_ value: String) -> String {
    value.hasPrefix("~") ? "Approximately " + String(value.dropFirst()) : value
}

struct SchoolGradeLabel: View {
    let grade: String

    var body: some View {
        Text(verbatim: grade)
            .accessibilityLabel(Text(verbatim: spokenAgeOrGrade(grade)))
    }
}

struct InitialAvatar: View {
    let first: String
    let last: String
    var photo: Data? = nil
    var gender: Gender = .unknown
    var size: CGFloat = 48
    var colorByGender = false
    var body: some View {
        Circle()
            .fill(colorByGender ? KinTheme.genderDisc(for: gender) : KinTheme.clay)
            .overlay {
                if let photo, let image = UIImage(data: photo) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: size, height: size).clipShape(Circle())
                } else {
                    Text(initials).font(KinTheme.titleFont(size * 0.32))
                        .foregroundStyle(KinTheme.clayInk)
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .frame(width: size * 0.9, height: size, alignment: .center)
                }
            }
            .overlay(Circle().strokeBorder(KinTheme.discRim, lineWidth: size * (colorByGender ? 0.025 : 0.014)))
            .frame(width: size, height: size)
            .kinAvatarShadow(size: size)
            .accessibilityHidden(true)
    }
    private var initials: String {
        let value = (first.prefix(1) + last.prefix(1)).uppercased()
        return value.isEmpty ? "?" : value
    }
}
struct ErrorMessage: ViewModifier {
    @Binding var message: String?
    func body(content: Content) -> some View {
        content.alert("Couldn’t finish", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: { Text(message ?? "Try again.") }
    }
}
extension View {
    func kinError(_ message: Binding<String?>) -> some View { modifier(ErrorMessage(message: message)) }
    func kinDestructiveText() -> some View {
        foregroundStyle(KinTheme.destructive).tint(KinTheme.destructive)
    }
    func kinAvatarShadow(size: CGFloat) -> some View {
        shadow(color: .black.opacity(0.45), radius: size * 0.043, x: 0, y: size * 0.038)
    }
    func kinPanel(radius: CGFloat = KinRadius.panel) -> some View {
        background(KinTheme.panel, in: RoundedRectangle(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(KinTheme.border, lineWidth: 1).allowsHitTesting(false) }
    }
    func kinForm() -> some View {
        scrollContentBackground(.hidden).background { KinBackdrop() }.foregroundStyle(KinTheme.text)
            .tint(KinTheme.accent)
    }
}

extension View {
    @ViewBuilder func kinSearch(query: Binding<String>, isPresented: Binding<Bool>? = nil,
                                prompt: LocalizedStringKey = "Find an existing person") -> some View {
        let placement = SearchFieldPlacement.navigationBarDrawer(displayMode: .always)
        if let isPresented {
            searchable(text: query, isPresented: isPresented, placement: placement, prompt: prompt)
        } else {
            searchable(text: query, placement: placement, prompt: prompt)
        }
    }
}

struct KinBackdrop: View {
    var body: some View {
        ZStack(alignment: .top) {
            KinTheme.background
            KinTheme.backdrop.frame(height: 310)
        }.ignoresSafeArea()
    }
}

/// Opaque colors keep confirmation text readable over native toolbar materials.
struct ConfirmationLabel: View {
    let title: String
    var primary = true
    var fillsWidth = false
    var destructive = false
    var systemImage: String? = nil
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewBuilder private var content: some View {
        if let systemImage {
            HStack(spacing: KinSpacing.s) {
                Image(systemName: systemImage).accessibilityHidden(true)
                Text(title)
            }
        } else {
            Text(title)
        }
    }
    var body: some View {
        content.font((fillsWidth ? Font.subheadline : .body).weight(.semibold))
            .foregroundStyle(destructive ? KinTheme.destructive : primary ? KinTheme.clayInk : KinTheme.text)
            // Match the native toolbar Cancel's 16-point inset and body-sized label.
            // Full-width form actions keep their existing spacing.
            .padding(.horizontal, fillsWidth ? 10 : 16).padding(.vertical, fillsWidth ? 8 : 0)
            .frame(minWidth: 44, maxWidth: fillsWidth ? .infinity : nil, minHeight: 44)
            .background {
                Capsule().fill(primary ? AnyShapeStyle(KinTheme.clay) : AnyShapeStyle(KinTheme.panel))
                    .overlay {
                        if fillsWidth || contrast == .increased {
                            Capsule().strokeBorder(primary ? KinTheme.accent : KinTheme.border, lineWidth: 1)
                        }
                    }
            }
            // Preserve the entire padded background's intrinsic toolbar width,
            // rather than letting only the text overflow a compressed frame.
            .fixedSize(horizontal: !fillsWidth, vertical: true)
    }
}

/// The section or shortcut bar supplies the surface. Each native button owns
/// its entire slot, including the space beyond a short title.
struct RelationshipProfileAction: View {
    let title: String
    let systemImage: String
    var inBar = false
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let showSymbol = typeSize < .accessibility3
        let labelInset = KinSpacing.l + (showSymbol ? KinSize.profileColumn + KinSpacing.m : 0)
        Button(action: action) {
            HStack(spacing: inBar ? KinSpacing.s : KinSpacing.m) {
                if showSymbol {
                    Image(systemName: systemImage)
                        .frame(width: inBar ? nil : KinSize.profileColumn)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .lineLimit(nil)
                    .multilineTextAlignment(inBar ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.body)
            .foregroundStyle(KinTheme.accent)
            .padding(.horizontal, inBar ? KinSpacing.s : KinSpacing.l)
            .padding(.vertical, KinSpacing.m)
            .frame(maxWidth: .infinity, minHeight: KinSize.profileActionHeight,
                   alignment: inBar ? .center : .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(ProfileActionStyle())
        .listRowInsets(EdgeInsets())
        .listRowSeparatorTint(KinTheme.divider)
        .alignmentGuide(.listRowSeparatorLeading) { _ in labelInset }
        .alignmentGuide(.listRowSeparatorTrailing) { $0.width - KinSpacing.l }
    }
}

private struct ProfileActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(KinTheme.accent.opacity(configuration.isPressed ? 0.15 : 0))
    }
}

/// Primary and secondary actions inside a Kin form.
struct KinFormAction: View {
    let title: String
    var primary = true
    var isDisabled = false
    var inFormGroup = false
    var role: ButtonRole?
    var systemImage: String? = nil
    let action: () -> Void

    var body: some View {
        if inFormGroup { control }
        else { control.listRowBackground(Color.clear) }
    }

    private var control: some View {
        Button(role: role, action: action) {
            ConfirmationLabel(title: title, primary: primary && role != .destructive,
                              fillsWidth: true, destructive: role == .destructive, systemImage: systemImage)
                .multilineTextAlignment(.center)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(isDisabled ? 0.45 : 1)
        .disabled(isDisabled)
    }
}

struct SheetEditActions: ToolbarContent {
    var cancel: (() -> Void)? = nil
    var confirmTitle = "Save"
    var confirm: (() -> Void)?
    var confirmDisabled = false
    var cancelIdentifier: String?
    var confirmIdentifier: String?

    var body: some ToolbarContent {
        if let cancel {
            ToolbarItem(placement: .cancellationAction) {
                // Size the native glass to the label, independent of the
                // system toolbar button style's compressed visual bounds.
                Button(action: cancel) {
                    Text("Cancel")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(KinTheme.text)
                        .padding(.horizontal, 12)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                        .glassEffect(.regular.tint(KinTheme.surface).interactive())
                        // Hold the whole capsule at its natural width, like Save.
                        .fixedSize(horizontal: true, vertical: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(cancelIdentifier ?? "Cancel")
            }.sharedBackgroundVisibility(.hidden)
        }
        if let confirm {
            ToolbarItem(placement: .confirmationAction) {
                Button(action: confirm) { ConfirmationLabel(title: confirmTitle) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(confirmIdentifier ?? confirmTitle)
                    .disabled(confirmDisabled)
            }.sharedBackgroundVisibility(.hidden)
        }
    }
}

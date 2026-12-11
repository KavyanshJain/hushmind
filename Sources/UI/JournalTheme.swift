import SwiftUI

enum JournalAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Warm light"
        case .dark: "Graphite"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum JournalAccent: String, CaseIterable, Identifiable {
    case iris, moss, ember, tide

    var id: Self { self }
    var title: String { rawValue.capitalized }

    func color(in scheme: ColorScheme) -> Color {
        switch (self, scheme) {
        case (.iris, .light): Color(hex: 0x554490)
        case (.iris, .dark): Color(hex: 0xBBACFA)
        case (.moss, .light): Color(hex: 0x3E663F)
        case (.moss, .dark): Color(hex: 0xA4CD95)
        case (.ember, .light): Color(hex: 0x963C2E)
        case (.ember, .dark): Color(hex: 0xF3A895)
        case (.tide, .light): Color(hex: 0x175D72)
        case (.tide, .dark): Color(hex: 0x88CEE0)
        @unknown default: .accentColor
        }
    }
}

@MainActor
final class JournalTheme: ObservableObject {
    @Published var appearance: JournalAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: "journal.appearance") }
    }

    @Published var accent: JournalAccent {
        didSet { defaults.set(accent.rawValue, forKey: "journal.accent") }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = defaults.string(forKey: "journal.appearance").flatMap(JournalAppearance.init) ?? .system
        accent = defaults.string(forKey: "journal.accent").flatMap(JournalAccent.init) ?? .iris
    }

    var colorScheme: ColorScheme? { appearance.scheme }

    func palette(_ currentScheme: ColorScheme) -> JournalPalette {
        JournalPalette(scheme: appearance.scheme ?? currentScheme, choice: accent)
    }
}

struct JournalPalette {
    let scheme: ColorScheme
    let choice: JournalAccent

    var isDark: Bool { scheme == .dark }
    var accent: Color { choice.color(in: scheme) }
    var shell: Color { isDark ? Color(hex: 0x202024) : Color(hex: 0xEDE8E0) }
    var paper: Color { isDark ? Color(hex: 0x28282D) : Color(hex: 0xFCF9F3) }
    var raised: Color { isDark ? Color(hex: 0x313139) : Color(hex: 0xF4EFE7) }
    var ink: Color { isDark ? Color(hex: 0xF3F0EC) : Color(hex: 0x262229) }
    var muted: Color { isDark ? Color(hex: 0xBCB5BD) : Color(hex: 0x645E69) }
    var rule: Color { isDark ? Color(hex: 0x45424A) : Color(hex: 0xDDD5CD) }
    var record: Color { isDark ? Color(hex: 0xFFA79F) : Color(hex: 0x9E352E) }
    var onAccent: Color { isDark ? Color(hex: 0x15131B) : .white }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255
        )
    }
}

struct JournalAtmosphere: View {
    let palette: JournalPalette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        palette.shell.overlay {
            if !reduceTransparency {
                ZStack {
                    RadialGradient(
                        colors: [palette.accent.opacity(palette.isDark ? 0.24 : 0.22), .clear],
                        center: UnitPoint(x: 0.04, y: 0.08), startRadius: 0, endRadius: 540
                    )
                    RadialGradient(
                        colors: [palette.record.opacity(palette.isDark ? 0.13 : 0.11), .clear],
                        center: UnitPoint(x: 0.09, y: 0.89), startRadius: 0, endRadius: 370
                    )
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct JournalMark: View {
    let color: Color

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(Array([7.0, 13, 20, 14, 8].enumerated()), id: \.offset) { _, height in
                Capsule().fill(color).frame(width: 2, height: height)
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    @ViewBuilder func journalControl(_ identifier: String) -> some View {
        #if HUSHMIND_QA
        if ReviewControlAnchor.isEnabled {
            accessibilityIdentifier(identifier).background(ReviewControlAnchor(identifier: identifier))
        } else {
            accessibilityIdentifier(identifier)
        }
        #else
        accessibilityIdentifier(identifier)
        #endif
    }

    func recorderGlass(
        _ palette: JournalPalette,
        radius: CGFloat,
        reduceTransparency: Bool,
        interactive: Bool = false
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return modifier(
            RecorderGlassModifier(
                palette: palette, shape: shape,
                reduceTransparency: reduceTransparency, interactive: interactive
            )
        )
    }
}

private struct RecorderGlassModifier: ViewModifier {
    let palette: JournalPalette
    let shape: RoundedRectangle
    let reduceTransparency: Bool
    let interactive: Bool

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(palette.paper, in: shape)
                .overlay(shape.strokeBorder(palette.rule).allowsHitTesting(false))
        } else {
            content.glassEffect(.regular.tint(palette.accent.opacity(0.11)).interactive(interactive), in: shape)
        }
    }
}

/// The window server dims the system button styles on a nonactivating panel.
/// A stable label and backing keep the same contrast when the panel floats over another app.
struct JournalGlassButtonStyle: ButtonStyle {
    let palette: JournalPalette
    var prominent = false
    var height: CGFloat = 30

    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func makeBody(configuration: Configuration) -> some View {
        let shape = Capsule()
        let fill = prominent ? palette.accent : palette.paper
        configuration.label
            .foregroundStyle(prominent ? palette.onAccent : palette.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: height)
            .background(fill.opacity(reduceTransparency ? 1 : prominent ? 0.94 : 0.84), in: shape)
            .overlay {
                shape.strokeBorder(focused ? palette.ink : palette.rule.opacity(0.70), lineWidth: focused ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .recorderGlass(palette, radius: height / 2, reduceTransparency: reduceTransparency, interactive: enabled)
            .overlay {
                if configuration.isPressed { shape.fill(palette.ink.opacity(0.12)).allowsHitTesting(false) }
            }
            .opacity(enabled ? 1 : 0.49)
            .contentShape(shape)
    }
}

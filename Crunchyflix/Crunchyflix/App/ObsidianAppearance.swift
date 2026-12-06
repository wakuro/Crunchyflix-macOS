import SwiftUI

enum ObsidianMode: String, CaseIterable {
    case system, light, dark
    var label: String {
        switch self {
        case .system: "Système"
        case .light: "Clair"
        case .dark: "Sombre"
        }
    }
    func resolve(_ system: ColorScheme) -> ColorScheme {
        switch self {
        case .system: system
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Opaque sRGB tokens: preview, production and contrast tests use the same source.
struct ObsidianTokens {
    static let glassBackingOpacity = 0.92
    let background, surface, elevated, interactive, divider: UInt32
    let primary, secondary, tertiary, accent: UInt32
}

struct ObsidianFamily: Identifiable, Hashable {
    let id, label: String
    let high, low: UInt32
    let classic: Bool
    var highlight: Color { Color(hex: high) }
    var base: Color { Color(hex: low) }
    var playGradient: LinearGradient {
        switch id {
        case "obsidian.mandarine":
            // A narrow golden shoulder that falls into saturated orange.
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0xFFE5A0), location: 0),
                    .init(color: highlight, location: 0.27), .init(color: base, location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        case "obsidian.givre":
            LinearGradient(colors: [highlight, base], startPoint: .top, endPoint: .bottom)
        case "obsidian.prune":
            LinearGradient(colors: [highlight, base], startPoint: .leading, endPoint: .bottomTrailing)
        default:
            LinearGradient(colors: [highlight, base], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private init(_ key: String, _ label: String, _ high: UInt32, _ low: UInt32, classic: Bool = false) {
        self.id = "obsidian." + key
        self.label = label
        self.high = high
        self.low = low
        self.classic = classic
    }

    static let mandarine = Self("mandarine", "Mandarine Or", 0xFFD267, 0xFF933A)
    static let families: [Self] =
        [
            mandarine,
            Self("givre", "Azur Givré", 0xB9EFFA, 0x74B9FF),
            Self("prune", "Prune Électrique", 0xE7B8FF, 0xB89BFF),
            Self("code", "T3 Code", 0xDDE0FF, 0x939EFF), Self("chat", "T3 Chat", 0xFFC9E1, 0xF479AD),
            Self("grove", "Grove", 0xDFE6BD, 0x77C5A1), Self("ocean", "Ocean", 0xC2E8EB, 0x68AED4),
            Self("ember", "Ember", 0xF5CEB7, 0xD88B60), Self("iris", "Iris", 0xEACDE5, 0xA688DD),
        ]
        + AppTheme.obsidianThemes.map { theme in
            let c = theme.accentColor.resolve(in: EnvironmentValues())
            // Color.Resolved exposes sRGB (not linearRGB) via red/green/blue.
            let rgb =
                UInt32((c.red * 255).rounded()) << 16 | UInt32((c.green * 255).rounded()) << 8
                | UInt32((c.blue * 255).rounded())
            return Self(
                String(theme.id.dropFirst("obsidian.".count)), theme.label, mix(rgb, 0xFFFFFF, 0.35), rgb,
                classic: true)
        }

    static func lookup(_ id: String?) -> Self { families.first { $0.id == id } ?? .mandarine }

    func tokens(_ scheme: ColorScheme, contrast: Double) -> ObsidianTokens {
        let light = scheme == .light
        let k = (min(150, max(85, contrast)) - 85) / 65
        func tone(_ neutral: UInt32, _ amount: Double) -> UInt32 { Self.mix(neutral, low, amount) }
        let ink: UInt32 = light ? 0x141116 : 0xFFFCF9
        return ObsidianTokens(
            background: tone(light ? 0xFEFDFC : 0x09090B, light ? 0.045 : 0.025),
            surface: tone(light ? 0xFFFFFF : 0x161419, 0.055),
            elevated: tone(light ? 0xFBF9F8 : 0x211F24, 0.07),
            interactive: tone(light ? 0xF4F2EF : 0x2B292D, 0.09),
            divider: Self.mix(tone(light ? 0xC2BCBA : 0x514A50, 0.1), ink, 0.2 + k * 0.32),
            primary: ink, secondary: Self.mix(tone(light ? 0x423C3A : 0xDBD4D4, 0.03), ink, k * 0.65),
            tertiary: Self.mix(tone(light ? 0x514B4B : 0xC8C0C3, 0.03), ink, k * 0.7),
            accent: light ? Self.mix(low, 0x170F12, 0.62 + k * 0.10) : Self.mix(low, high, 0.26 + k * 0.4))
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        [16, 8, 0].reduce(UInt32(0)) { result, shift in
            let x = Double((a >> shift) & 255)
            let y = Double((b >> shift) & 255)
            return result | (UInt32((x + (y - x) * t).rounded()) << shift)
        }
    }
}

@Observable final class ObsidianPreferences {
    private let defaults: UserDefaults
    static let darkKey = "obsidian.palette.dark"
    private static let lightKey = "obsidian.palette.light"
    var mode: ObsidianMode { didSet { defaults.set(mode.rawValue, forKey: "obsidian.mode") } }
    var light: ObsidianFamily { didSet { defaults.set(light.id, forKey: Self.lightKey) } }
    var dark: ObsidianFamily { didSet { defaults.set(dark.id, forKey: Self.darkKey) } }
    private var contrastValue: Double
    private var glassValue: Double
    var contrast: Double {
        get { contrastValue }
        set {
            contrastValue = Self.limit(newValue, 85...150, 100)
            defaults.set(contrastValue, forKey: "obsidian.contrast")
        }
    }
    var glass: Double {
        get { glassValue }
        set {
            glassValue = Self.limit(newValue, 55...100, 65)
            defaults.set(glassValue, forKey: "obsidian.glass")
        }
    }
    private static func limit(_ value: Double, _ range: ClosedRange<Double>, _ fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }
    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        mode = ObsidianMode(rawValue: defaults.string(forKey: "obsidian.mode") ?? "") ?? .dark
        light = .lookup(defaults.string(forKey: Self.lightKey))
        let savedDark = defaults.object(forKey: Self.darkKey)
        dark = .lookup(
            savedDark == nil ? defaults.string(forKey: "app_theme_obsidian") : savedDark as? String)
        contrastValue = Self.limit(
            (defaults.object(forKey: "obsidian.contrast") as? NSNumber)?.doubleValue ?? 100, 85...150, 100)
        glassValue = Self.limit(
            (defaults.object(forKey: "obsidian.glass") as? NSNumber)?.doubleValue ?? 65, 55...100, 65)
    }
    func family(_ scheme: ColorScheme) -> ObsidianFamily { scheme == .dark ? dark : light }
    func resetInterface() {
        contrast = 100
        glass = 65
    }
}

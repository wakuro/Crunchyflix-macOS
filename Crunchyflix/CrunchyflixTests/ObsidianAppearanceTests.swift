import Foundation
import SwiftUI

#if !OBSIDIAN_STANDALONE
    import XCTest
    @testable import Crunchyflix
#endif

// Also runnable with the Command Line Tools, without launching or signing the player.
private func checkObsidian(_ check: (Bool, String) -> Void) {
    let suite = "appearance-tests." + UUID().uuidString
    let store = UserDefaults(suiteName: suite)!
    defer { store.removePersistentDomain(forName: suite) }
    let fresh = ObsidianPreferences(store)
    check(fresh.mode == .dark && fresh.dark.id == "obsidian.mandarine", "initial dark palette")
    store.set("obsidian.jade", forKey: "app_theme_obsidian")
    store.set("Forêt", forKey: "app_theme")
    let prefs = ObsidianPreferences(store)
    check(prefs.dark.id == "obsidian.jade" && prefs.light.id == "obsidian.mandarine", "legacy dark only")
    prefs.mode = .system
    check(prefs.mode.resolve(.light) == .light && prefs.mode.resolve(.dark) == .dark, "system switches live")
    check(
        ObsidianMode.light.resolve(.dark) == .light && ObsidianMode.dark.resolve(.light) == .dark,
        "fixed modes")
    prefs.light = ObsidianFamily.families.first { $0.id == "obsidian.ocean" }!
    prefs.contrast = 210
    prefs.glass = 20
    let restored = ObsidianPreferences(store)
    check(
        restored.mode == .system && restored.light.id == "obsidian.ocean"
            && restored.dark.id == "obsidian.jade", "independent persistence")
    check(restored.contrast == 150 && restored.glass == 55, "clamped sliders")
    check(store.string(forKey: "app_theme") == "Forêt", "Cinéma untouched")
    store.set("gone", forKey: ObsidianPreferences.darkKey)
    check(ObsidianPreferences(store).dark.id == "obsidian.mandarine", "invalid new ID does not revive legacy")
    store.set(["obsidian.jade"], forKey: ObsidianPreferences.darkKey)
    check(
        ObsidianPreferences(store).dark.id == "obsidian.mandarine", "wrong stored type does not revive legacy"
    )
    restored.resetInterface()
    let reset = ObsidianPreferences(store)
    check(
        reset.contrast == 100 && reset.glass == 65 && reset.light.id == "obsidian.ocean",
        "interface reset keeps palettes")
    for family in ObsidianFamily.families {
        for scheme in [ColorScheme.light, .dark] {
            for contrast in [85.0, 100, 150] {
                let c = family.tokens(scheme, contrast: contrast)
                for bg in [c.background, c.surface, c.elevated, c.interactive] {
                    for fg in [c.primary, c.secondary, c.tertiary, c.accent] {
                        check(ratio(fg, bg) >= 4.5, "\(family.id) \(scheme) text on surface")
                    }
                }
                // Worst-case material behind the glass, in linear light.
                let a = ObsidianTokens.glassBackingOpacity
                let backdrop = scheme == .light ? 0.0 : 1.0
                let glass = luminance(c.surface) * 0.55 + (luminance(c.background) * a + backdrop * (1 - a)) * 0.45
                for fg in [c.primary, c.secondary, c.tertiary, c.accent] {
                    check(contrastRatio(luminance(fg), glass) >= 4.5, "\(family.id) \(scheme) text over minimum glass")
                }
                for step in 0...10 {
                    let stop = ObsidianFamily.mix(family.high, family.low, Double(step) / 10)
                    check(ratio(0x191218, stop) >= 4.5, "\(family.id) play gradient")
                }
                let favorite = ObsidianFamily.mix(0x30292E, family.low, 0.24)
                check(ratio(family.high, favorite) >= 3, "\(family.id) selected favorite icon on hover")
                check(ratio(0xFFFFFF, favorite) >= 3, "\(family.id) empty favorite icon on hover")
            }
        }
    }
}

private func luminance(_ rgb: UInt32) -> Double {
    func channel(_ shift: Int) -> Double {
        let component: UInt32 = (rgb >> shift) & 0xFF
        let srgb = Double(component) / 255.0
        return srgb <= 0.04045 ? srgb / 12.92 : pow((srgb + 0.055) / 1.055, 2.4)
    }
    let red = channel(16)
    let green = channel(8)
    let blue = channel(0)
    return red * 0.2126 + green * 0.7152 + blue * 0.0722
}

private func contrastRatio(_ x: Double, _ y: Double) -> Double {
    (max(x, y) + 0.05) / (min(x, y) + 0.05)
}

private func ratio(_ a: UInt32, _ b: UInt32) -> Double {
    contrastRatio(luminance(a), luminance(b))
}

#if OBSIDIAN_STANDALONE
    @main struct AppearanceChecks {
        static func main() {
            var count = 0
            var failures = 0
            checkObsidian { pass, message in
                count += 1
                if !pass {
                    failures += 1
                    print("FAIL: \(message)")
                }
            }
            print("\(count) checks; \(failures) failures")
            if failures > 0 { exit(1) }
        }
    }
#else
    final class ObsidianAppearanceTests: XCTestCase {
        func testPreferencesAndPaletteContrast() { checkObsidian { XCTAssertTrue($0, $1) } }
    }
#endif

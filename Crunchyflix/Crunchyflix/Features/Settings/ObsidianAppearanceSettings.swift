import SwiftUI

struct ObsidianAppearanceSettings: View {
    @Bindable var prefs: ObsidianPreferences
    @State private var showClassics = false
    private let columns = [GridItem(.adaptive(minimum: 165, maximum: 320), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 10) {
                heading("Mode d’affichage")
                HStack(spacing: 10) {
                    ForEach(ObsidianMode.allCases, id: \.self) { mode in
                        Button {
                            prefs.mode = mode
                        } label: {
                            VStack(spacing: 9) {
                                modePreview(mode).frame(height: 74).accessibilityHidden(true)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                HStack(spacing: 6) {
                                    Text(mode.label)
                                    if prefs.mode == mode { Image(systemName: "checkmark") }
                                }.font(.clashDisplay(.medium, size: 13))
                            }
                            .padding(9).frame(maxWidth: .infinity).contentShape(Rectangle())
                            .background(
                                ThemeManager.shared.palette.surface, in: RoundedRectangle(cornerRadius: 13)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 13).strokeBorder(
                                    prefs.mode == mode ? Color.appAccent : .skinDivider,
                                    lineWidth: prefs.mode == mode ? 2 : 1)
                            }
                        }
                        .buttonStyle(.plain).foregroundStyle(Color.textPrimary)
                        .accessibilityLabel(mode.label).accessibilityAddTraits(
                            prefs.mode == mode ? .isSelected : [])
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                heading("Palettes")
                Text("Le soleil choisit le thème clair, la lune le thème sombre.")
                    .font(.clashDisplay(.regular, size: 13)).foregroundStyle(Color.textSecondary)
                paletteGrid(classic: false)
                DisclosureGroup("Accents classiques", isExpanded: $showClassics) {
                    paletteGrid(classic: true).padding(.top, 8)
                }
                .font(.clashDisplay(.medium, size: 13)).tint(.appAccent).foregroundStyle(Color.textSecondary)
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Aperçu du bouton de lecture")
                            .font(.clashDisplay(.medium, size: 13)).foregroundStyle(Color.textPrimary)
                        Text(ThemeManager.shared.obsidianFamily.label)
                            .font(.clashDisplay(.regular, size: 12)).foregroundStyle(Color.textSecondary)
                    }
                    Spacer(minLength: 0)
                    ObsidianPlayFace(title: "Regarder", radius: 8, family: ThemeManager.shared.obsidianFamily)
                        .frame(width: 132).accessibilityHidden(true)
                }
                .padding(12)
                .cinemaGlassStyle(radius: 12, shadow: false)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    heading("Interface")
                    Spacer()
                    Button("Réinitialiser") { prefs.resetInterface() }
                        .help("Rétablir le contraste à 100 % et le verre à 65 % sans changer de palette.")
                }
                VStack(spacing: 0) {
                    slider(
                        "Contraste", detail: "Intensité des textes secondaires et des contours.",
                        value: $prefs.contrast, range: 85...150)
                    Divider()
                    slider(
                        "Opacité du verre", detail: "À 100 %, les panneaux deviennent opaques.",
                        value: $prefs.glass, range: 55...100)
                }.padding(.horizontal, 14).cinemaGlassStyle(radius: 12, shadow: false)
                if ThemeManager.shared.increasedContrast || ThemeManager.shared.reducedTransparency {
                    Text("Les préférences d’accessibilité de macOS sont prioritaires.")
                        .font(.clashDisplay(.regular, size: 12)).foregroundStyle(Color.textSecondary)
                }
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.clashDisplay(.semibold, size: 16)).foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func modePreview(_ mode: ObsidianMode) -> some View {
        switch mode {
        case .light: miniature(.light)
        case .dark: miniature(.dark)
        case .system:
            miniature(.light).overlay {
                miniature(.dark).mask {
                    GeometryReader { geo in
                        Rectangle().frame(width: geo.size.width / 2).frame(
                            maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func miniature(_ scheme: ColorScheme) -> some View {
        let family = prefs.family(scheme)
        let t = family.tokens(scheme, contrast: ThemeManager.shared.effectiveContrast)
        return HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().fill(Color(hex: t.divider)).frame(width: 14, height: 2)
                }
                Spacer()
            }.padding(7).background(Color(hex: t.elevated))
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(Color(hex: t.accent)).frame(width: 34, height: 3)
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3).fill(Color(hex: i == 0 ? t.interactive : t.surface))
                            .overlay(alignment: .bottom) {
                                if i == 0 {
                                    Capsule().fill(
                                        LinearGradient(
                                            colors: [family.highlight, family.base], startPoint: .topLeading,
                                            endPoint: .bottomTrailing)
                                    ).frame(height: 5).padding(3)
                                }
                            }
                    }
                }
            }.padding(.vertical, 9).padding(.trailing, 9)
        }.frame(maxWidth: .infinity).background(Color(hex: t.background))
    }

    private func paletteGrid(classic: Bool) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
            ForEach(ObsidianFamily.families.filter { $0.classic == classic }) { family in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 18) {
                        swatch(family, .light)
                        swatch(family, .dark)
                    }
                    .frame(maxWidth: .infinity)
                    Text(family.label).font(.clashDisplay(.medium, size: 13)).foregroundStyle(
                        Color.textPrimary)
                }.padding(12).background(
                    ThemeManager.shared.palette.surface, in: RoundedRectangle(cornerRadius: 12)
                )
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.skinDivider.opacity(0.65)) }
            }
        }
    }

    private func swatch(_ family: ObsidianFamily, _ scheme: ColorScheme) -> some View {
        let selected = prefs.family(scheme) == family
        let light = scheme == .light
        let t = family.tokens(scheme, contrast: prefs.contrast)
        return Button {
            if light { prefs.light = family } else { prefs.dark = family }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Circle().fill(
                    RadialGradient(
                        colors: light
                            ? [family.base, family.highlight, Color(hex: t.surface)]
                            : [family.base, Color(hex: t.interactive), Color(hex: t.background)],
                        center: light ? .topTrailing : .bottomLeading, startRadius: 0, endRadius: 40)
                )
                .padding(4).overlay { if selected { Circle().strokeBorder(Color.appAccent, lineWidth: 2) } }
                .overlay {
                    if selected {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(
                            .white
                        ).padding(4).background(.black.opacity(0.82), in: Circle())
                    }
                }
                Image(systemName: light ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(Color.textPrimary)
                    .padding(3).background(ThemeManager.shared.palette.elevatedSurface, in: Circle())
            }.frame(width: 47, height: 47).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(family.label), mode \(light ? "clair" : "sombre")")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help("\(family.label) · \(light ? "Clair" : "Sombre")")
    }

    private func slider(_ label: String, detail: String, value: Binding<Double>, range: ClosedRange<Double>)
        -> some View
    {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.clashDisplay(.medium, size: 14)).foregroundStyle(Color.textPrimary)
                Text(detail).font(.clashDisplay(.regular, size: 12)).foregroundStyle(Color.textSecondary)
            }
            Spacer(minLength: 4)
            Text("\(Int(value.wrappedValue)) %").monospacedDigit().foregroundStyle(Color.textPrimary).frame(
                minWidth: 48, alignment: .trailing)
            Slider(value: value, in: range, step: 1) { Text(label) }.labelsHidden().frame(maxWidth: 160)
                .tint(.appAccent).accessibilityValue("\(Int(value.wrappedValue)) pour cent")
        }.padding(.vertical, 12)
    }
}

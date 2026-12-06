//
//  SettingsView.swift
//  Crunchyflix
//
//  Réglages — barre latérale de catégories + panneau de contenu.
//
//  L'écran était un unique défilement de neuf sections empilées : pour changer
//  la langue des sous-titres il fallait faire défiler la moitié de la page, et
//  rien ne disait combien de réglages existaient. La navigation par catégories
//  est la forme attendue d'un écran de réglages sur un ordinateur : on voit
//  l'inventaire à gauche, on travaille à droite.
//
//  Les clés vivent désormais dans `App/SettingsKeys.swift`, leur lecture par le
//  reste de l'app dans `App/AppSettings.swift`.
//

import SwiftUI

// MARK: - Moteur vidéo

/// Moteurs réellement implémentés. Le choix « AVPlayer (Natif) » proposé
/// jusqu'ici ne correspondait à aucun code : l'app utilise mpv, avec VLC en
/// repli automatique si mpv échoue à s'initialiser (UX-01).
enum PlayerType: String, CaseIterable, Identifiable {
    case mpv = "MPV (Recommandé)"
    case vlc = "VLCKit"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .mpv: return "Support complet ASS, tous formats, rendu HDR"
        case .vlc: return "Repli : compatible, sans rendu ASS avancé"
        }
    }

    /// Moteur demandé par l'utilisateur, mpv par défaut.
    static var preferred: PlayerType {
        let stored = UserDefaults.standard.string(forKey: SettingsKeys.defaultPlayer)
        return PlayerType(rawValue: stored ?? "") ?? .mpv
    }
}

// MARK: - Catégories

enum SettingsCategory: String, CaseIterable, Identifiable {
    case account = "Compte"
    case playback = "Lecture"
    case subtitles = "Audio & sous-titres"
    case display = "Affichage"
    case libraries = "Bibliothèques"
    case appearance = "Apparence"
    case storage = "Stockage"
    case about = "À propos"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .account: return "person.crop.circle"
        case .playback: return "play.circle"
        case .subtitles: return "captions.bubble"
        case .display: return "rectangle.3.group"
        case .libraries: return "books.vertical"
        case .appearance: return "paintpalette"
        case .storage: return "internaldrive"
        case .about: return "info.circle"
        }
    }

    var subtitle: String {
        switch self {
        case .account: return "Serveur et session"
        case .playback: return "Moteur, reprise, enchaînement"
        case .subtitles: return "Langues et lisibilité"
        case .display: return "Ce qui apparaît sur l'accueil"
        case .libraries: return "Association des onglets"
        case .appearance: return "Couleur d'accent"
        case .storage: return "Cache des images"
        case .about: return "Version et liens"
        }
    }
}

// MARK: - Écran principal

struct SettingsView: View {
    @Environment(AppCoordinator.self) var coordinator

    @State private var category: SettingsCategory = .account
    @State private var showLogoutConfirmation = false
    @State private var showChangeServerConfirmation = false
    @State private var showClearCacheConfirmation = false
    @State private var showResetConfirmation = false
    @State private var cacheSize: String = "Calcul…"

    /// Incrémenté après une remise à zéro, pour forcer les sous-vues à relire
    /// `UserDefaults` : les `@AppStorage` ne se rafraîchissent pas lorsqu'une
    /// clé est *supprimée* plutôt que réécrite.
    @State private var settingsRevision = 0

    var body: some View {
        VStack(spacing: 0) {
            TopNavigationBar()
                .padding(.horizontal, 40)
                .padding(.top, 20)
                .zIndex(1000)

            HStack(alignment: .top, spacing: 0) {
                sidebar
                    .frame(width: 285)

                Rectangle()
                    .fill(ThemeManager.shared.currentSkin == .obsidian ? Color.skinDivider : Color.white.opacity(0.07))
                    .frame(width: 1)

                detailPane
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .padding(.top, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { calculateCacheSize() }
        .confirmationDialog("Se déconnecter ?", isPresented: $showLogoutConfirmation) {
            Button("Se déconnecter", role: .destructive) { coordinator.logout() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Vous serez redirigé vers l'écran de connexion.")
        }
        .confirmationDialog("Vider le cache ?", isPresented: $showClearCacheConfirmation) {
            Button("Vider le cache", role: .destructive) { clearCache() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Toutes les images en cache seront supprimées. Elles seront rechargées au besoin.")
        }
        .confirmationDialog("Changer de serveur ?", isPresented: $showChangeServerConfirmation) {
            Button("Changer de serveur", role: .destructive) {
                coordinator.disconnectFromServer()
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Vous serez déconnecté et devrez entrer une nouvelle URL de serveur.")
        }
        .confirmationDialog("Réinitialiser les réglages ?", isPresented: $showResetConfirmation) {
            Button("Tout réinitialiser", role: .destructive) { resetSettings() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text(
                "Tous les réglages reviennent à leurs valeurs par défaut. "
                    + "Votre session et vos images en cache ne sont pas touchées."
            )
        }
    }

    // MARK: - Barre latérale

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Réglages")
                    .font(.clashDisplay(.bold, size: 30))
                    .foregroundColor(.textPrimary)
                Text("Personnalisez votre expérience")
                    .font(.clashDisplay(.regular, size: 13))
                    .foregroundColor(.textSecondary)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 18)

            ForEach(SettingsCategory.allCases) { item in
                SettingsSidebarRow(
                    category: item,
                    isSelected: category == item
                ) {
                    withAnimation(.easeOut(duration: 0.15)) { category = item }
                }
            }

            Spacer(minLength: 24)

            // La remise à zéro n'existait pas : un réglage malheureux — un
            // moteur vidéo qui ne démarre pas, par exemple — ne se corrigeait
            // qu'à la main, réglage par réglage.
            Button(role: .destructive) {
                showResetConfirmation = true
            } label: {
                Label("Réinitialiser les réglages", systemImage: "arrow.counterclockwise")
                    .font(.clashDisplay(.medium, size: 12))
                    .foregroundColor(.textTertiary)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
        }
        .padding(.leading, 40)
        .padding(.trailing, 12)
    }

    // MARK: - Panneau de contenu

    private var detailPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(category.rawValue)
                        .font(.clashDisplay(.bold, size: 24))
                        .foregroundColor(.textPrimary)
                    Text(category.subtitle)
                        .font(.clashDisplay(.regular, size: 13))
                        .foregroundColor(.textTertiary)
                }

                switch category {
                case .account:
                    AccountSection(
                        showLogoutConfirmation: $showLogoutConfirmation,
                        showChangeServerConfirmation: $showChangeServerConfirmation
                    )
                case .playback:
                    PlaybackSection()
                case .subtitles:
                    AudioSubtitlesSection()
                case .display:
                    DisplaySection()
                case .libraries:
                    LibraryMappingSection()
                case .appearance:
                    ThemeSection()
                case .storage:
                    CacheSection(
                        cacheSize: $cacheSize,
                        showClearCacheConfirmation: $showClearCacheConfirmation
                    )
                case .about:
                    AboutSection()
                }
            }
            .id("\(category.id)-\(settingsRevision)")
            // La colonne s'élargit jusqu'à une largeur de lecture confortable
            // puis se centre dans le panneau. Bornée à 720 et calée à gauche,
            // elle laissait un vide de plusieurs centaines de points sur la
            // droite d'un écran large.
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 40)
            .padding(.bottom, 60)
        }
    }

    // MARK: - Actions

    private func resetSettings() {
        AppSettings.resetAll()
        ImageCacheConfiguration.apply()
        ThemeManager.shared.reset()
        settingsRevision += 1
        NotificationCenter.default.post(name: .refreshContent, object: nil)
    }

    /// Dossier de cache **de l'app** — jamais la racine `.cachesDirectory`, qui
    /// contient aussi les caches gérés par le système (SEC-10).
    private static var appImageCacheURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent(AppCacheNames.imageDiskPath, isDirectory: true)
    }

    private func calculateCacheSize() {
        Task {
            guard let cacheURL = Self.appImageCacheURL else { return }
            let size = folderSize(at: cacheURL)
            let formatter = ByteCountFormatter()
            formatter.countStyle = .file
            await MainActor.run {
                cacheSize = formatter.string(fromByteCount: Int64(size))
            }
        }
    }

    private func folderSize(at url: URL) -> UInt64 {
        let fileManager = FileManager.default
        guard
            let enumerator = fileManager.enumerator(
                at: url, includingPropertiesForKeys: [.fileSizeKey])
        else {
            return 0
        }
        var totalSize: UInt64 = 0
        for case let fileURL as URL in enumerator {
            guard let attributes = try? fileURL.resourceValues(forKeys: [.fileSizeKey]),
                let fileSize = attributes.fileSize
            else { continue }
            totalSize += UInt64(fileSize)
        }
        return totalSize
    }

    private func clearCache() {
        Task {
            // On ne supprime que les caches créés par l'app. L'ancienne version
            // effaçait la racine du dossier Caches, donc les caches système du
            // conteneur — et, hors sandbox, ceux de toutes les apps (SEC-10).
            ImageCacheConfiguration.clearAll()

            if let cacheURL = Self.appImageCacheURL,
                FileManager.default.fileExists(atPath: cacheURL.path)
            {
                try? FileManager.default.removeItem(at: cacheURL)
                try? FileManager.default.createDirectory(
                    at: cacheURL, withIntermediateDirectories: true)
            }

            await MainActor.run { cacheSize = "0 Ko" }
        }
    }
}

// MARK: - Ligne de la barre latérale

struct SettingsSidebarRow: View {
    let category: SettingsCategory
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: category.icon)
                    .font(.system(size: 14))
                    .foregroundColor(isSelected ? .appAccent : .textTertiary)
                    .frame(width: 20)

                Text(category.rawValue)
                    .font(.clashDisplay(isSelected ? .semibold : .regular, size: 14))
                    .foregroundColor(isSelected ? .textPrimary : .textSecondary)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(
                        isSelected
                            ? Color.appAccent.opacity(0.14)
                            : Color.white.opacity(isHovered ? 0.05 : 0)
                    )
            )
            .padding(.horizontal, 4)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Compte

struct AccountSection: View {
    @Binding var showLogoutConfirmation: Bool
    @Binding var showChangeServerConfirmation: Bool
    @State private var serverURL: String = ""
    @State private var username: String = ""

    var body: some View {
        VStack(spacing: 22) {
            SettingsCard {
                SettingsInfoRow(
                    label: "Serveur Jellyfin",
                    value: serverURL.isEmpty ? "Non configuré" : serverURL,
                    isSelectable: true
                )
                SettingsRowDivider()
                SettingsInfoRow(
                    label: "Utilisateur",
                    value: username.isEmpty ? "Non connecté" : username
                )
            }

            HStack(spacing: 12) {
                Spacer()

                Button("Changer de serveur") { showChangeServerConfirmation = true }
                    .buttonStyle(.cinemaSecondary)

                Button(role: .destructive) {
                    showLogoutConfirmation = true
                } label: {
                    Label("Se déconnecter", systemImage: "rectangle.portrait.and.arrow.right")
                        .font(.clashDisplay(.medium, size: 13))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color.red.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .onAppear { loadAccountInfo() }
    }

    private func loadAccountInfo() {
        serverURL = Session.serverURL
        username = UserDefaults.standard.string(forKey: StorageKeys.UserDefaults.username) ?? ""
    }
}

// MARK: - Lecture

struct PlaybackSection: View {
    @AppStorage(SettingsKeys.defaultPlayer) private var defaultPlayer = PlayerType.mpv.rawValue
    @AppStorage(SettingsKeys.rememberPlaybackPosition) private var rememberPlaybackPosition = true
    @AppStorage(SettingsKeys.autoPlayNextEpisode) private var autoPlayNextEpisode = true
    @AppStorage(SettingsKeys.showNextEpisodeOverlay) private var showNextEpisodeOverlay = true
    @AppStorage(SettingsKeys.defaultPlaybackSpeed) private var defaultPlaybackSpeed = 1.0
    @AppStorage(SettingsKeys.skipIntroAutomatically) private var skipIntroAutomatically = false
    @AppStorage(SettingsKeys.seekStepSeconds) private var seekStepSeconds = 10.0
    @AppStorage(SettingsKeys.controlsHideDelay) private var controlsHideDelay = 3.0
    @AppStorage(SettingsKeys.hardwareAcceleration) private var hardwareAcceleration = true

    private let speeds: [Double] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
    private let seekSteps: [Double] = [5, 10, 15, 30, 60]
    private let hideDelays: [Double] = [2, 3, 5, 10]

    var body: some View {
        VStack(spacing: 22) {
            SettingsCard {
                SettingsPickerRow(
                    label: "Moteur vidéo",
                    description: PlayerType.preferred.description,
                    selection: $defaultPlayer,
                    options: PlayerType.allCases.map { ($0.rawValue, $0.rawValue) }
                )
                SettingsRowDivider()
                SettingsToggleRow(
                    isOn: $hardwareAcceleration,
                    title: "Décodage matériel",
                    description:
                        "Utilise VideoToolbox. À désactiver si l'image est noire ou saccadée."
                )
            }

            SettingsCard {
                SettingsToggleRow(
                    isOn: $rememberPlaybackPosition,
                    title: "Reprendre la lecture",
                    description: "Reprendre automatiquement là où vous vous êtes arrêté"
                )
                SettingsRowDivider()
                SettingsToggleRow(
                    isOn: $autoPlayNextEpisode,
                    title: "Lecture automatique",
                    description: "Enchaîner l'épisode suivant après le décompte"
                )
                SettingsRowDivider()
                SettingsToggleRow(
                    isOn: $showNextEpisodeOverlay,
                    title: "Aperçu de l'épisode suivant",
                    description: "Proposer l'épisode suivant en fin de lecture"
                )
                SettingsRowDivider()
                SettingsToggleRow(
                    isOn: $skipIntroAutomatically,
                    title: "Passer l'intro automatiquement",
                    description: "Sauter le générique d'ouverture dès qu'il est détecté"
                )
            }

            SettingsCard {
                SettingsPickerRow(
                    label: "Vitesse par défaut",
                    description: nil,
                    selection: Binding(
                        get: { String(format: "%.2f", defaultPlaybackSpeed) },
                        set: { defaultPlaybackSpeed = Double($0) ?? 1.0 }
                    ),
                    options: speeds.map {
                        (String(format: "%.2f", $0), $0 == 1.0 ? "Normal" : "\($0)×")
                    }
                )
                SettingsRowDivider()
                SettingsPickerRow(
                    label: "Saut avant / arrière",
                    description: "Boutons du lecteur, flèches et touches média",
                    selection: Binding(
                        get: { String(format: "%.0f", seekStepSeconds) },
                        set: { seekStepSeconds = Double($0) ?? 10 }
                    ),
                    options: seekSteps.map { (String(format: "%.0f", $0), "\(Int($0)) s") }
                )
                SettingsRowDivider()
                SettingsPickerRow(
                    label: "Masquer les contrôles après",
                    description: nil,
                    selection: Binding(
                        get: { String(format: "%.0f", controlsHideDelay) },
                        set: { controlsHideDelay = Double($0) ?? 3 }
                    ),
                    options: hideDelays.map { (String(format: "%.0f", $0), "\(Int($0)) s") }
                )
            }

            SettingsNote(
                icon: "info.circle.fill",
                text:
                    "Le moteur vidéo et le décodage matériel s'appliquent à la prochaine "
                    + "vidéo lancée, pas à celle en cours."
            )
        }
    }
}

// MARK: - Audio & sous-titres

struct AudioSubtitlesSection: View {
    @AppStorage(SettingsKeys.defaultAudioLanguage) private var defaultAudioLanguage = "fra"
    @AppStorage(SettingsKeys.defaultSubtitleLanguage) private var defaultSubtitleLanguage = "fra"
    @AppStorage(SettingsKeys.subtitleFontSize) private var subtitleFontSize = 40

    private let languages = [
        ("fra", "🇫🇷 Français"),
        ("eng", "🇬🇧 English"),
        ("jpn", "🇯🇵 日本語"),
        ("deu", "🇩🇪 Deutsch"),
        ("spa", "🇪🇸 Español"),
        ("ita", "🇮🇹 Italiano"),
        ("por", "🇵🇹 Português"),
        ("kor", "🇰🇷 한국어"),
        ("zho", "🇨🇳 中文"),
        ("und", "🚫 Aucune préférence"),
    ]

    private let fontSizes = [24, 32, 40, 48, 56, 64]

    var body: some View {
        VStack(spacing: 22) {
            SettingsCard {
                SettingsPickerRow(
                    label: "Langue audio préférée",
                    description: "Repli sur l'anglais si la langue est absente du fichier",
                    selection: $defaultAudioLanguage,
                    options: languages
                )
                SettingsRowDivider()
                SettingsPickerRow(
                    label: "Langue des sous-titres",
                    description: "« Aucune préférence » n'active aucun sous-titre",
                    selection: $defaultSubtitleLanguage,
                    options: languages
                )
            }

            SettingsCard {
                SettingsPickerRow(
                    label: "Taille des sous-titres",
                    description: nil,
                    selection: Binding(
                        get: { String(subtitleFontSize) },
                        set: { subtitleFontSize = Int($0) ?? 40 }
                    ),
                    options: fontSizes.map { (String($0), "\($0) pt") }
                )
            }

            SettingsNote(
                icon: "textformat.size",
                text:
                    "La taille ne s'applique qu'aux sous-titres simples. Les pistes ASS/SSA "
                    + "gardent volontairement la mise en forme prévue par leurs auteurs."
            )
        }
    }
}

// MARK: - Affichage

struct DisplaySection: View {
    @AppStorage(SettingsKeys.hidePlayedInLatest) private var hidePlayedInLatest = false
    @AppStorage(SettingsKeys.hideFinishedInNextUp) private var hideFinishedInNextUp = true

    var body: some View {
        SettingsCard {
            SettingsToggleRow(
                isOn: $hidePlayedInLatest,
                title: "Masquer le contenu déjà vu",
                description: "Cache les films et épisodes vus dans « Derniers ajouts »"
            )
            SettingsRowDivider()
            SettingsToggleRow(
                isOn: $hideFinishedInNextUp,
                title: "Masquer les séries terminées",
                description: "Cache les séries sans nouvel épisode dans « À suivre »"
            )
        }
    }
}

// MARK: - Apparence

/// Apparence : d'abord l'habillage, ensuite sa palette.
///
/// L'écran ne proposait qu'une grille de couleurs d'accent posées sur un fond
/// figé. Le skin est le choix qui vient avant : il change le fond, les
/// surfaces, les bordures et les arrondis — et chaque skin apporte les accents
/// qui ont été dessinés pour lui.
struct ThemeSection: View {
    @State private var selectedSkin: AppSkin = ThemeManager.shared.currentSkin
    @State private var selectedTheme: AppTheme = ThemeManager.shared.currentTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 12) {
                sectionLabel("Habillage")

                HStack(spacing: 14) {
                    ForEach(AppSkin.allCases) { skin in
                        SkinCard(
                            skin: skin,
                            isSelected: selectedSkin == skin,
                            onSelect: { select(skin) }
                        )
                    }
                }
            }

            if selectedSkin == .obsidian {
                ObsidianAppearanceSettings(prefs: ThemeManager.shared.obsidian)
            } else {
                cinemaAccentSettings
            }
        }
    }

    @ViewBuilder private var cinemaAccentSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("Couleur d'accent")

            Text(selectedSkin.summary)
                .font(.clashDisplay(.regular, size: 12))
                .foregroundColor(.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible()), count: 4),
                spacing: 12
            ) {
                ForEach(selectedSkin.themes) { theme in
                    ThemeCard(
                        theme: theme,
                        isSelected: selectedTheme.id == theme.id,
                        onSelect: {
                            withAnimation(.spring(response: 0.3)) {
                                selectedTheme = theme
                                ThemeManager.shared.currentTheme = theme
                            }
                        }
                    )
                }
            }
        }

        HStack(spacing: 16) {
            Text("Aperçu")
                .font(.clashDisplay(.medium, size: 13))
                .foregroundColor(.textSecondary)

            HStack(spacing: 10) {
                SakuraLogo(size: 28, petalColor: selectedTheme.accentColor)
                Text("Crunchyflix")
                    .font(.clashDisplay(.bold, size: 18))
                    .foregroundColor(selectedTheme.accentColor)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(selectedSkin.palette.surface)
            .clipShape(
                RoundedRectangle(cornerRadius: selectedSkin.palette.panelCornerRadius)
            )
            .overlay(
                RoundedRectangle(cornerRadius: selectedSkin.palette.panelCornerRadius)
                    .stroke(
                        LinearGradient(
                            colors: [
                                .white.opacity(selectedSkin.palette.borderTopAlpha),
                                .white.opacity(selectedSkin.palette.borderBottomAlpha),
                            ],
                            startPoint: .top, endPoint: .bottom
                        ), lineWidth: 1)
            )
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.clashDisplay(.semibold, size: 13))
            .foregroundColor(.textPrimary)
    }

    private func select(_ skin: AppSkin) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            selectedSkin = skin
            ThemeManager.shared.currentSkin = skin
            // Changer de skin restaure l'accent retenu pour celui-ci.
            selectedTheme = ThemeManager.shared.currentTheme
        }
    }
}

// MARK: - Carte d'habillage

struct SkinCard: View {
    let skin: AppSkin
    let isSelected: Bool
    let onSelect: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 12) {
                skinPreview

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: skin.icon)
                            .font(.system(size: 12))
                            .foregroundColor(isSelected ? .appAccent : .textTertiary)
                        Text(skin.label)
                            .font(.clashDisplay(.semibold, size: 14))
                            .foregroundColor(.textPrimary)

                        Spacer(minLength: 0)

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.appAccent)
                        }
                    }

                    Text(skin.summary)
                        .font(.clashDisplay(.regular, size: 11))
                        .foregroundColor(.textTertiary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white.opacity(isHovered && !isSelected ? 0.05 : 0.025))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        isSelected ? Color.appAccent : Color.white.opacity(0.08),
                        lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    /// Miniature de l'habillage : fond, carte, bordure et arrondis réels du
    /// skin, pour que le choix se fasse sur ce qu'on va obtenir.
    private var skinPreview: some View {
        let palette = skin.palette

        return ZStack {
            palette.background

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { index in
                        RoundedRectangle(cornerRadius: palette.mediaCornerRadius / 2)
                            .fill(palette.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: palette.mediaCornerRadius / 2)
                                    .stroke(
                                        LinearGradient(
                                            colors: [
                                                .white.opacity(palette.borderTopAlpha),
                                                .white.opacity(palette.borderBottomAlpha),
                                            ],
                                            startPoint: .top, endPoint: .bottom
                                        ), lineWidth: 1)
                            )
                            .frame(height: 34)
                            .opacity(index == 0 ? 1 : 0.75)
                    }
                }

                RoundedRectangle(cornerRadius: 3)
                    .fill(palette.divider)
                    .frame(height: 3)

                HStack(spacing: 5) {
                    Capsule()
                        .fill(palette.elevatedSurface)
                        .frame(width: 42, height: 10)
                    Capsule()
                        .fill(palette.interactiveSurface)
                        .frame(width: 26, height: 10)
                    Spacer(minLength: 0)
                }
            }
            .padding(10)
        }
        .frame(height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct ThemeCard: View {
    let theme: AppTheme
    let isSelected: Bool
    let onSelect: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(theme.accentColor)
                        .frame(width: 44, height: 44)
                        .shadow(
                            color: isSelected ? theme.accentColor.opacity(0.5) : .clear,
                            radius: 10
                        )

                    if isSelected {
                        Circle()
                            .stroke(Color.white, lineWidth: 2)
                            .frame(width: 50, height: 50)
                    }
                }

                VStack(spacing: 2) {
                    Text(theme.icon)
                        .font(.system(size: 16))
                    Text(theme.label)
                        .font(.clashDisplay(.medium, size: 12))
                        .foregroundColor(isSelected ? .textPrimary : .textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        isSelected
                            ? Color.white.opacity(0.1)
                            : Color.white.opacity(isHovered ? 0.05 : 0.02))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? theme.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }
}

// MARK: - Bibliothèques

/// Associe explicitement chaque onglet à une bibliothèque du serveur.
///
/// Sans ce réglage, la détection se faisait sur la présence du mot « anime »
/// dans le nom : « Animation », « Japanime » ou « Séries animées » finissaient
/// dans le mauvais onglet, ou dans aucun (BUG-10).
struct LibraryMappingSection: View {

    @State private var libraries: [JellyfinItem] = []
    @State private var selections: [LibraryType: String] = [:]
    @State private var isLoading = true

    private let automatic = "__auto__"

    var body: some View {
        VStack(spacing: 22) {
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView().scaleEffect(0.7)
                    Text("Chargement des bibliothèques…")
                        .font(.clashDisplay(.regular, size: 13))
                        .foregroundColor(.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if libraries.isEmpty {
                SettingsNote(
                    icon: "exclamationmark.triangle.fill",
                    text: "Aucune bibliothèque n'a pu être chargée depuis le serveur."
                )
            } else {
                SettingsCard {
                    ForEach(Array(LibraryType.allCases.enumerated()), id: \.element) { index, type in
                        if index > 0 { SettingsRowDivider() }
                        SettingsPickerRow(
                            label: "Onglet \(type.displayName)",
                            description: nil,
                            selection: binding(for: type),
                            options: [(automatic, "Détection automatique")]
                                + libraries.map { ($0.id, $0.name) }
                        )
                    }
                }

                SettingsNote(
                    icon: "info.circle.fill",
                    text:
                        "Sans réglage explicite, l'onglet est déduit du type et du nom de la "
                        + "bibliothèque."
                )
            }
        }
        .task { await loadLibraries() }
    }

    private func binding(for type: LibraryType) -> Binding<String> {
        Binding(
            get: { selections[type] ?? automatic },
            set: { newValue in
                selections[type] = newValue
                LibraryMapping.setLibraryId(newValue == automatic ? nil : newValue, for: type)
                NotificationCenter.default.post(name: .refreshLibrary, object: nil)
            }
        )
    }

    private func loadLibraries() async {
        let userId = Session.userId
        guard !userId.isEmpty else {
            isLoading = false
            return
        }

        let views = (try? await JellyfinAPI.shared.getUserViews(userId: userId)) ?? []
        await MainActor.run {
            libraries = views
            for type in LibraryType.allCases {
                selections[type] = LibraryMapping.libraryId(for: type) ?? automatic
            }
            isLoading = false
        }
    }
}

// MARK: - Stockage

struct CacheSection: View {
    @Binding var cacheSize: String
    @Binding var showClearCacheConfirmation: Bool
    @AppStorage(SettingsKeys.imageCacheEnabled) private var imageCacheEnabled = true
    @AppStorage(SettingsKeys.imageCacheSizeMB) private var imageCacheSizeMB = 200

    private let cacheSizes = [100, 200, 500, 1000]

    var body: some View {
        VStack(spacing: 22) {
            SettingsCard {
                SettingsToggleRow(
                    isOn: $imageCacheEnabled,
                    title: "Cache des images",
                    description: "Stocker les affiches localement pour un affichage plus rapide"
                )
                .onChange(of: imageCacheEnabled) { _, _ in
                    ImageCacheConfiguration.apply()
                }

                SettingsRowDivider()

                SettingsPickerRow(
                    label: "Taille maximale",
                    description: nil,
                    selection: Binding(
                        get: { String(imageCacheSizeMB) },
                        set: { imageCacheSizeMB = Int($0) ?? 200 }
                    ),
                    options: cacheSizes.map { (String($0), "\($0) Mo") }
                )
                .onChange(of: imageCacheSizeMB) { _, _ in
                    ImageCacheConfiguration.apply()
                }
                .disabled(!imageCacheEnabled)
                .opacity(imageCacheEnabled ? 1 : 0.5)

                SettingsRowDivider()

                SettingsInfoRow(label: "Espace utilisé", value: cacheSize)
            }

            HStack {
                Spacer()
                Button {
                    showClearCacheConfirmation = true
                } label: {
                    Label("Vider le cache", systemImage: "trash")
                }
                .buttonStyle(.cinemaSecondary)
            }
        }
    }
}

// MARK: - À propos

struct AboutSection: View {
    @ObservedObject private var updater = AppUpdater.shared

    private var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 22) {
            SettingsCard {
                SettingsInfoRow(label: "Version", value: version)
                SettingsRowDivider()
                SettingsInfoRow(label: "Moteur de lecture", value: PlayerType.preferred.rawValue)
                SettingsRowDivider()
                SettingsInfoRow(label: "Interface", value: "SwiftUI")
            }

            SettingsCard {
                SettingsInfoRow(
                    label: "Mises à jour",
                    value: updater.isConfigured ? "Canal configuré" : "Canal non configuré"
                )
                if updater.isConfigured {
                    SettingsRowDivider()
                    SettingsToggleRow(
                        isOn: Binding(get: { updater.automaticallyChecksForUpdates },
                                      set: updater.setAutomaticallyChecksForUpdates),
                        title: "Vérifier automatiquement",
                        description: "La recherche ne télécharge ni n’installe de nouvelle version sans ton accord."
                    )
                    SettingsRowDivider()
                    HStack {
                        Spacer()
                        CheckForUpdatesButton()
                    }
                    .padding(.vertical, 12)
                } else {
                    SettingsNote(icon: "arrow.triangle.2.circlepath", text: "Cette version ne dispose pas d’un canal de mise à jour configuré.")
                        .padding(.vertical, 8)
                }
            }

            // Le lien « Code source » pointait sur https://github.com, la page
            // d'accueil du site : il ne menait à rien. Seul le lien réellement
            // pertinent est conservé.
            HStack {
                Spacer()
                Link(destination: URL(string: "https://jellyfin.org")!) {
                    Label("Documentation Jellyfin", systemImage: "arrow.up.right.square")
                        .font(.clashDisplay(.medium, size: 13))
                        .foregroundColor(.textSecondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Composants réutilisables

/// Regroupe des réglages liés dans une carte, au lieu de les laisser flotter
/// dans le vide comme le faisait l'ancien écran.
struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
    }
}

struct SettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 1)
    }
}

struct SettingsNote: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundColor(.appAccent)
                .padding(.top, 1)
            Text(text)
                .font(.clashDisplay(.regular, size: 12))
                .foregroundColor(.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.white.opacity(0.025))
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }
}

struct SettingsInfoRow: View {
    let label: String
    let value: String
    var isSelectable: Bool = false

    var body: some View {
        HStack(spacing: 16) {
            Text(label)
                .font(.clashDisplay(.regular, size: 14))
                .foregroundColor(.textPrimary)

            Spacer(minLength: 0)

            // `.enabled` et `.disabled` sont deux types distincts : le ternaire
            // ne compile pas, il faut deux branches.
            Group {
                if isSelectable {
                    valueText.textSelection(.enabled)
                } else {
                    valueText
                }
            }
        }
        .padding(.vertical, 13)
    }

    private var valueText: some View {
        Text(value)
            .font(.clashDisplay(.regular, size: 13))
            .foregroundColor(.textSecondary)
            .lineLimit(1)
            .truncationMode(.middle)
    }
}

struct SettingsPickerRow: View {
    let label: String
    var description: String? = nil
    @Binding var selection: String
    let options: [(String, String)]  // (valeur, libellé)

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.clashDisplay(.medium, size: 14))
                    .foregroundColor(.textPrimary)

                if let description {
                    Text(description)
                        .font(.clashDisplay(.regular, size: 12))
                        .foregroundColor(.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)

            Picker("", selection: $selection) {
                ForEach(options, id: \.0) { value, display in
                    Text(display).tag(value)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 210)
            .tint(.appAccent)
        }
        .padding(.vertical, 12)
    }
}

struct SettingsToggleRow: View {
    @Binding var isOn: Bool
    let title: String
    let description: String

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.clashDisplay(.medium, size: 14))
                    .foregroundColor(.textPrimary)

                Text(description)
                    .font(.clashDisplay(.regular, size: 12))
                    .foregroundColor(.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(.appAccent)
        }
        .padding(.vertical, 12)
    }
}

// MARK: - Preview

#Preview("Settings View") {
    ZStack {
        Color.cinemaBlack.ignoresSafeArea()
        SettingsView()
            .environment(AppCoordinator())
    }
    .frame(width: 1200, height: 820)
}

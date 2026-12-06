//
//  MainFlowView.swift
//  Crunchyflix
//
//  Main Flow - Top Navigation Bar + Content Area
//

import SwiftUI

struct MainFlowView: View {

    @Environment(AppCoordinator.self) var coordinator

    // Il y avait ici un NavigationStack(path:) avec un navigationDestination
    // pour JellyfinItem — auquel aucune vue ne poussait jamais rien. Toute la
    // navigation (fiches, filmographies, lecteur, « Voir tout ») se fait par
    // overlays dans des ZStack, et le navigationPath restait vide en
    // permanence : on payait la complexité des deux modèles sans le bénéfice
    // de l'un. L'infrastructure morte est retirée, le modèle par overlays est
    // celui qui reste (UI-07).
    var body: some View {
        ZStack {
            // Background
            //
            // Sur « Obsidian Remote » le fond n'est pas un noir fixe : c'est la
            // brume ambiante, teintée par l'affiche mise en avant sur l'accueil.
            if ThemeManager.shared.currentSkin == .obsidian {
                AmbientMist(item: AmbientFocus.shared.item)
            } else {
                Color.cinemaBlack.ignoresSafeArea()
            }

            // Content Area
            ContentAreaView()

            // Search overlay (macOS compatible)
            if coordinator.showSearch {
                SearchView()
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    .zIndex(100)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: coordinator.showSearch)
        .onReceive(NotificationCenter.default.publisher(for: .openSettings)) { _ in
            withAnimation(.easeOut(duration: 0.2)) {
                coordinator.showSearch = false
                coordinator.selectedTab = .settings
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openSearch)) { _ in
            coordinator.showSearch = true
        }
    }
}

// MARK: - Top Navigation Bar (Pill Style)

struct TopNavigationBar: View {

    @Environment(AppCoordinator.self) var coordinator
    @State private var hoveredTab: AppTab?
    @State private var showLogoutConfirmation = false
    @State private var showAccountMenu = false

    /// Sur « Obsidian Remote » la barre reprend le chrome à pilules accentuées
    /// de la navigation mobile — mais garde la position, la hauteur et la
    /// longueur de la barre du haut : recopier une barre de navigation basse
    /// n'aurait pas de sens sur un écran d'ordinateur.
    private var isObsidian: Bool {
        ThemeManager.shared.currentSkin == .obsidian
    }

    /// Contenu du menu du compte, présenté en popover.
    private var accountMenu: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !Session.username.isEmpty {
                Text(Session.username)
                    .font(.clashDisplay(.semibold, size: 13))
                    .foregroundColor(.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 4)

                Divider()
            }

            Button("Changer de profil") {
                showAccountMenu = false
                coordinator.showProfileSelection = true
            }
            .buttonStyle(.cinemaQuiet)

            Button("Réglages") {
                showAccountMenu = false
                coordinator.selectedTab = .settings
            }
            .buttonStyle(.cinemaQuiet)

            Divider()

            Button("Déconnexion") {
                showAccountMenu = false
                showLogoutConfirmation = true
            }
            .buttonStyle(.cinemaQuiet)
            .foregroundColor(.red)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .frame(width: 200, alignment: .leading)
        .background {
            if isObsidian { ObsidianGlassBackground() }
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            // Logo
            HStack(spacing: 10) {
                SakuraLogo(size: 34)

                Text("Crunchyflix")
                    .font(.clashDisplay(.bold, size: 20))
                    .foregroundColor(.appAccent)
            }
            .padding(.leading, 24)

            Spacer()

            // Navigation Tabs (center)
            HStack(spacing: 6) {
                ForEach(AppTab.allCases) { tab in
                    Button(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            coordinator.selectedTab = tab
                        }
                    }) {
                        TopNavItem(
                            tab: tab,
                            isSelected: coordinator.selectedTab == tab,
                            isHovered: hoveredTab == tab,
                            isObsidian: isObsidian
                        )
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        hoveredTab = hovering ? tab : nil
                    }
                    // Context menu for library tabs only
                    .contextMenu {
                        if tab == .movies || tab == .series || tab == .anime {
                            Button(action: {
                                // Trigger refresh notification
                                NotificationCenter.default.post(
                                    name: .refreshLibrary,
                                    object: tab
                                )
                            }) {
                                Label("Rafraîchir la bibliothèque", systemImage: "arrow.clockwise")
                            }
                        }
                    }
                }
            }

            Spacer()

            // User Profile
            HStack(spacing: 12) {
                // Search button
                Button(action: { coordinator.showSearch = true }) {
                    Image(systemName: "magnifyingglass")
                        .font(.clashDisplay(.regular, size: 16))
                        .foregroundColor(.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Rechercher (⌘F)")
                .accessibilityLabel("Rechercher")

                // Rafraîchir — seul chemin manuel sur macOS, `.refreshable`
                // n'expose aucun geste ici (UX-13)
                Button(action: {
                    NotificationCenter.default.post(name: .refreshLibrary, object: nil)
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.clashDisplay(.regular, size: 15))
                        .foregroundColor(.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Rafraîchir (⌘R)")
                .accessibilityLabel("Rafraîchir le contenu")

                // L'avatar était un Button(action: {}) — une affordance qui ne
                // faisait rien. C'est maintenant le menu du compte (UX-06), et
                // la déconnexion y est confirmée comme dans les Réglages (UX-05).
                //
                // Volontairement un Button + popover, et non un Menu : sur macOS
                // `.menuStyle(.borderlessButton)` fait poser la taille du label
                // par AppKit, qui ignore le `.frame` SwiftUI — la photo de profil
                // se dessinait alors à sa taille naturelle et débordait de la
                // barre en une longue bande verticale.
                Button {
                    showAccountMenu.toggle()
                } label: {
                    UserProfileAvatarView()
                }
                .buttonStyle(.plain)
                .help("Compte")
                .accessibilityLabel("Menu du compte")
                .popover(isPresented: $showAccountMenu, arrowEdge: .bottom) {
                    accountMenu
                }
            }
            .padding(.trailing, 24)
        }
        .frame(height: 56)
        .background(
            Group {
                if isObsidian {
                    // « Brushed Titanium » : le matériau exact de la barre
                    // flottante du mobile — un métal gunmetal dégradé (plus
                    // clair en haut, plus sombre en bas, comme éclairé par
                    // au-dessus), un liseré directionnel, et un reflet
                    // spéculaire sur la moitié haute. Le fond plat + liseré
                    // accentué que j'avais mis avant n'a pas ce relief.
                    ObsidianGlassBackground()
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().fill(
                                LinearGradient(
                                    stops: [
                                        .init(color: .white.opacity(0.10), location: 0),
                                        .init(color: .clear, location: 0.4),
                                        .init(color: .clear, location: 0.6),
                                        .init(color: .black.opacity(0.18), location: 1),
                                    ],
                                    startPoint: .top, endPoint: .bottom
                                )
                            )
                        )
                        .overlay(
                            Capsule().stroke(
                                LinearGradient(
                                    colors: [.white.opacity(0.22), .white.opacity(0.03)],
                                    startPoint: .top, endPoint: .bottom
                                ), lineWidth: 1)
                        )
                        .overlay(
                            Capsule().fill(
                                LinearGradient(
                                    stops: [
                                        .init(color: .white.opacity(0.10), location: 0),
                                        .init(color: .clear, location: 0.45),
                                    ],
                                    startPoint: .top, endPoint: .bottom
                                )
                            )
                        )
                        .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
                } else {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(
                            Capsule()
                                .stroke(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(0.25),
                                            Color.white.opacity(0.1),
                                            Color.white.opacity(0.05),
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 1
                                )
                        )
                        .shadow(color: .black.opacity(0.3), radius: 20, y: 10)
                }
            }
        )
        .confirmationDialog(
            "Se déconnecter ?", isPresented: $showLogoutConfirmation
        ) {
            Button("Se déconnecter", role: .destructive) { coordinator.logout() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Ta session sera fermée sur ce Mac et révoquée côté serveur.")
        }
    }
}

// MARK: - Top Nav Item

struct TopNavItem: View {

    let tab: AppTab
    let isSelected: Bool
    let isHovered: Bool
    var isObsidian: Bool = false

    var body: some View {
        if isObsidian {
            obsidianBody
        } else {
            cinemaBody
        }
    }

    private var cinemaBody: some View {
        HStack(spacing: 8) {
            Image(systemName: isSelected ? tab.icon : tab.iconOutline)
                .font(.clashDisplay(.regular, size: 14))
            Text(tab.rawValue)
                .font(.clashDisplay(isSelected ? .semibold : .medium, size: 14))
        }
        .foregroundColor(isSelected ? .textPrimary : .textSecondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            Capsule()
                .fill(
                    isSelected
                        ? Color.white.opacity(0.2)
                        : isHovered ? Color.white.opacity(0.1) : Color.clear
                )
        )
        .animation(.easeOut(duration: 0.15), value: isSelected)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .contentShape(Capsule())
    }

    /// L'onglet actif du mobile « se soulève » : dégradé accentué en relief,
    /// contour clair/sombre directionnel, reflet spéculaire — le même
    /// traitement que `SpatialButton`. Le mobile masque le libellé des
    /// onglets inactifs (l'espace d'une barre flottante l'impose) ; sur
    /// macOS où la souris ne « tape » pas à l'aveugle, le texte reste
    /// visible en permanence — seule sa couleur et le fond changent.
    private var obsidianBody: some View {
        HStack(spacing: 8) {
            Image(systemName: isSelected ? tab.icon : tab.iconOutline)
                .font(.system(size: 15))
                .foregroundColor(isSelected ? .appAccent : .textTertiary)

            Text(tab.rawValue)
                .font(.clashDisplay(isSelected ? .semibold : .medium, size: 14))
                .foregroundColor(isSelected ? .textPrimary : .textTertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(
            isSelected
                ? AnyView(selectedFill)
                : AnyView(
                    Capsule()
                        .fill(ThemeManager.shared.palette.interactiveSurface.opacity(isHovered ? 0.5 : 0))
                )
        )
        .overlay(
            Capsule()
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(isSelected ? 0.12 : 0), location: 0),
                            .init(color: .clear, location: 0.45),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                )
        )
        .clipShape(Capsule())
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isSelected)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .contentShape(Capsule())
    }

    private var selectedFill: some View {
        let accent = Color.appAccent
        return Capsule()
            .fill(
                LinearGradient(
                    colors: [accent.opacity(0.30), accent.opacity(0.20), accent.opacity(0.18)],
                    startPoint: .top, endPoint: .bottom
                )
            )
            .overlay(
                Capsule()
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.25), accent.opacity(0.06)],
                            startPoint: .top, endPoint: .bottom
                        ), lineWidth: 0.5)
            )
            .shadow(color: accent.opacity(0.20), radius: 6, y: 2)
    }
}

// MARK: - Content Area View

struct ContentAreaView: View {

    @Environment(AppCoordinator.self) var coordinator

    var body: some View {
        ZStack {
            // Dynamic content based on selected tab
            // Each tab view manages its own overlay-based navigation
            Group {
                switch coordinator.selectedTab {
                case .home:
                    HomeView()
                case .movies:
                    LibraryView(libraryType: .movies)
                case .series:
                    LibraryView(libraryType: .series)
                case .anime:
                    LibraryView(libraryType: .anime)
                case .favorites:
                    FavoritesView()
                case .settings:
                    SettingsView()
                }
            }
            .transition(.opacity)
            .animation(.easeOut(duration: 0.2), value: coordinator.selectedTab)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - User Profile Avatar
struct UserProfileAvatarView: View {
    @State private var profileImage: Image?
    @State private var isLoading = true

    private var profileURL: URL? {
        let userId = Session.userId
        let serverURL = Session.serverURL
        guard !userId.isEmpty, !serverURL.isEmpty else { return nil }

        let urlString = "\(serverURL)/Users/\(userId)/Images/Primary?maxWidth=128&quality=90"
        return URL(string: urlString)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.15))
                .frame(width: 32, height: 32)

            if let image = profileImage {
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 32, height: 32)
                    .clipShape(Circle())
            } else {
                Image(systemName: "person.fill")
                    .font(.clashDisplay(.regular, size: 14))
                    .foregroundColor(.textSecondary)
            }
        }
        .frame(width: 32, height: 32)
        .clipShape(Circle())
        .contentShape(Circle())
        .task {
            await loadProfileImage()
        }
    }

    private func loadProfileImage() async {
        guard let url = profileURL else {
            Logger.debug("UserProfileAvatarView: No profile URL available")
            isLoading = false
            return
        }


        do {
            let (data, response) = try await URLSession.shared.data(from: url)

            if let httpResponse = response as? HTTPURLResponse {
                Logger.debug("UserProfileAvatarView: Response status \(httpResponse.statusCode)")

                if httpResponse.statusCode == 200 {
                    #if os(macOS)
                        if let nsImage = NSImage(data: data) {
                            await MainActor.run {
                                self.profileImage = Image(nsImage: nsImage)
                            }
                            Logger.debug("UserProfileAvatarView: Profile image loaded successfully")
                        }
                    #endif
                } else {
                    Logger.debug(
                        "UserProfileAvatarView: No profile picture (status \(httpResponse.statusCode))"
                    )
                }
            }
        } catch {
            Logger.debug(
                "UserProfileAvatarView: Error loading profile - \(error.localizedDescription)")
        }

        isLoading = false
    }
}

#Preview {
    ZStack {
        VisionBackgroundView()
        MainFlowView()
    }
    .environment(AppCoordinator())
    .frame(width: 1400, height: 900)
}

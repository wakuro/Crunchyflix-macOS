//
//  LibraryView.swift
//  Crunchyflix
//
//  Filtered library view (Movies, Séries, Anime) with carousel and sections
//

import Observation
import SwiftUI

// MARK: - Library View

struct LibraryView: View {

    let libraryType: LibraryType
    @State private var viewModel = LibraryViewModel()
    @State private var selectedItem: JellyfinItem?
    @State private var itemToPlay: JellyfinItem?
    @State private var episodesForPlayer: [JellyfinItem] = []  // Add episodes buffer
    @State private var viewMode: ViewMode = .sections
    @State private var searchText: String = ""
    @State private var currentCarouselIndex: Int = 0
    @State private var scrollOffset: CGFloat = 0
    @State private var shuffledFeaturedItems: [JellyfinItem] = []
    @State private var featuredItemsWithImages: [FeaturedItemWithImage] = []  // Pre-fetched best images
    /// Section ouverte en « Voir tout ». Les rangées de bibliothèque n'avaient
    /// pas ce lien : les sections étaient plafonnées à 12 ou 16 éléments sans
    /// aucun moyen de voir la suite, sauf à basculer en grille — qui perd tout
    /// le classement (UX-08).
    @State private var seeAllSection: HomeSection?

    enum ViewMode {
        case sections
        case grid
    }

    private var filteredItems: [JellyfinItem] {
        if searchText.isEmpty {
            return viewModel.items
        }
        return viewModel.items.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || ($0.seriesName?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    private var sortedItems: [JellyfinItem] {
        filteredItems.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    /// Shuffle featured items when data loads and pre-fetch best images
    private func updateFeaturedItems() {
        let withBackdrop = viewModel.items.filter {
            $0.backdropImageTags?.isEmpty == false || $0.parentBackdropImageTags?.isEmpty == false
        }
        shuffledFeaturedItems = Array(withBackdrop.shuffled().prefix(8))
        Logger.debug("Shuffled \(shuffledFeaturedItems.count) featured items")

        // Pre-fetch best images asynchronously
        Task {
            await loadBestImagesForFeaturedItems()
        }
    }

    /// Pre-fetch the best HD widescreen image for each featured item.
    ///
    /// Les éléments sans visuel 16:9 ne sont plus retirés du carrousel : ils
    /// s'affichent avec l'affiche floutée de `GlassmorphismBackdropView`, écrite
    /// exactement pour ça. Les exclure obligeait à demander au serveur de
    /// télécharger des images depuis Internet, en plein rendu (PRF-04).
    private func loadBestImagesForFeaturedItems() async {
        var results: [FeaturedItemWithImage] = []

        // Load in parallel using TaskGroup
        await withTaskGroup(of: FeaturedItemWithImage?.self) { group in
            for item in shuffledFeaturedItems {
                group.addTask {
                    // Query API for best widescreen image (Backdrop or Art only, no Thumb)
                    if let best = await JellyfinAPI.shared.getBestCarouselImage(itemId: item.id) {
                        return FeaturedItemWithImage(
                            item: item,
                            bestImageType: best.type,
                            bestImageTag: best.tag
                        )
                    }
                    // Pas de visuel large : la carte se rabattra sur l'affiche floutée
                    Logger.debug("\(item.name) : pas de backdrop 16:9, repli glassmorphism")
                    return nil
                }
            }

            for await result in group {
                if let item = result {
                    results.append(item)
                }
            }
        }

        // Update on main thread, maintain order, filter out nil results
        await MainActor.run {
            featuredItemsWithImages = shuffledFeaturedItems.compactMap { item in
                results.first { $0.id == item.id }
            }
            Logger.image(
                "Pre-fetched \(featuredItemsWithImages.count)/\(shuffledFeaturedItems.count) optimized images"
            )
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 32) {
                        // Navigation Bar (scrolls with content, high z-index for tap priority)
                        TopNavigationBar()
                            .padding(.horizontal, 40)
                            .padding(.top, 20)
                            .zIndex(1000)  // Ensure navbar taps have priority

                        // Carousel (like home page) - only in sections mode
                        if viewMode == .sections && !viewModel.isLoading
                            && !shuffledFeaturedItems.isEmpty
                        {
                            carouselSection(geo: geo)
                        }

                        // Header with search and toggle
                        headerView

                        // Content
                        if viewModel.isLoading {
                            loadingView(geo: geo)
                        } else if let error = viewModel.errorMessage, viewModel.items.isEmpty {
                            errorView(message: error)
                        } else if viewModel.items.isEmpty {
                            emptyView
                        } else {
                            contentView
                        }
                    }
                    .padding(.bottom, 60)
                }
                .scrollClipDisabled()
                .coordinateSpace(name: "libraryScroll")

                // « Voir tout » overlay (UX-08)
                if let section = seeAllSection {
                    SeeAllSectionView(
                        section: section,
                        onItemTap: { item in
                            seeAllSection = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                selectedItem = item
                            }
                        },
                        onDismiss: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                seeAllSection = nil
                            }
                        }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    .zIndex(150)
                }

                // Detail view overlay
                if let item = selectedItem {
                    detailView(for: item)
                        .transition(.opacity.combined(with: .scale(scale: 0.95)))
                }

                // Video Player overlay
                if let playItem = itemToPlay {
                    VideoPlayerView(
                        item: playItem,
                        onDismiss: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                itemToPlay = nil
                                episodesForPlayer = []
                            }
                        },
                        onPlaybackEnded: {
                            // Le serveur a déjà répondu quand on arrive ici (RFR-05)
                            Task { await viewModel.silentReload() }
                        },
                        allEpisodes: episodesForPlayer,
                        onPlayNext: { nextEpisode in
                            withAnimation(.easeInOut(duration: 0.3)) {
                                itemToPlay = nextEpisode
                            }
                        }
                    )
                    .id(playItem.id)  // Force redraw on episode change
                    .transition(.opacity)
                    .zIndex(200)
                }
            }
        }
        .task {
            await viewModel.loadLibrary(type: libraryType)
        }
        .onChange(of: itemToPlay?.id) { _, newId in
            guard let item = itemToPlay, item.isEpisode else {
                episodesForPlayer = []
                return
            }

            // Load episodes in background for Next/Previous navigation
            Task {
                let userId =
                    Session.userId
                let seriesId = item.seriesId ?? ""
                let seasonId = item.seasonId ?? item.parentId ?? ""

                guard !seriesId.isEmpty, !seasonId.isEmpty else { return }

                if let episodes = try? await JellyfinAPI.shared.getEpisodes(
                    seriesId: seriesId,
                    seasonId: seasonId,
                    userId: userId
                ) {
                    await MainActor.run {
                        episodesForPlayer = episodes
                    }
                }
            }
        }
        .onChange(of: viewModel.isLoading) { _, isLoading in
            // Shuffle when loading completes
            if !isLoading && !viewModel.items.isEmpty && shuffledFeaturedItems.isEmpty {
                updateFeaturedItems()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshContent)) {
            _ in
            // Silently refresh content when items are marked as watched/unwatched
            Task {
                await viewModel.silentReload()
            }
        }
        // « Rafraîchir la bibliothèque » (menu contextuel de l'onglet) et ⌘R
        // postaient une notification que personne n'écoutait (RFR-03).
        .onReceive(NotificationCenter.default.publisher(for: .refreshLibrary)) { note in
            // Émise avec l'onglet en `object` depuis le menu contextuel, sans
            // objet depuis ⌘R : dans les deux cas cette vue est concernée si
            // l'onglet correspond ou si l'émetteur ne cible personne.
            if let target = note.object as? AppTab, target.libraryType != libraryType {
                return
            }
            Task { await viewModel.loadLibrary(type: libraryType) }
        }
    }

    // MARK: - Carousel Section

    @ViewBuilder
    private func carouselSection(geo: GeometryProxy) -> some View {
        let carouselWidth = geo.size.width - 80
        let idealHeight = carouselWidth * 9 / 16
        let maxHeight = geo.size.height * 0.70
        let carouselHeight = min(idealHeight, maxHeight)

        // Use same HeroCarouselContainer as HomeView with pre-fetched optimized images
        HeroCarouselContainer(
            items: shuffledFeaturedItems,
            itemsWithImages: featuredItemsWithImages,  // Pass pre-fetched best images
            currentIndex: $currentCarouselIndex,
            scrollOffset: 0,  // No parallax effect needed
            size: CGSize(width: carouselWidth, height: carouselHeight),
            onItemSelected: { item in
                selectedItem = item
            },
            onItemPlay: { item in
                playItem(item)
            }
        )
        .frame(height: carouselHeight)
        .padding(.horizontal, 40)
    }

    private func goToPrevious() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            currentCarouselIndex = max(0, currentCarouselIndex - 1)
        }
    }

    private func goToNext() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            currentCarouselIndex = min(shuffledFeaturedItems.count - 1, currentCarouselIndex + 1)
        }
    }

    // MARK: - Header

    private var headerView: some View {
        VStack(spacing: 16) {
            HStack {
                Spacer()

                // View mode toggle
                HStack(spacing: 8) {
                    Button(action: { viewMode = .sections }) {
                        Image(systemName: "rectangle.grid.1x2.fill")
                            .font(.clashDisplay(.regular, size: 16))
                            .foregroundColor(viewMode == .sections ? .white : .gray)
                            .padding(8)
                            .background(
                                viewMode == .sections ? Color.white.opacity(0.2) : Color.clear
                            )
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)

                    Button(action: { viewMode = .grid }) {
                        Image(systemName: "square.grid.3x3.fill")
                            .font(.clashDisplay(.regular, size: 16))
                            .foregroundColor(viewMode == .grid ? .white : .gray)
                            .padding(8)
                            .background(viewMode == .grid ? Color.white.opacity(0.2) : Color.clear)
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Search bar (only in grid mode)
            if viewMode == .grid {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)

                    TextField("Rechercher...", text: $searchText)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)

                    if !searchText.isEmpty {
                        Button(action: { searchText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.1))
                .cornerRadius(10)
            }
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Loading & Empty

    private func loadingView(geo: GeometryProxy) -> some View {
        SakuraLoadingView()
            .frame(maxWidth: .infinity)
            .frame(height: geo.size.height * 0.8)
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: libraryType.icon)
                .font(.clashDisplay(.regular, size: 48))
                .foregroundColor(.textTertiary)

            Text("Aucun contenu trouvé")
                .font(.clashDisplay(.medium, size: 18))
                .foregroundColor(.textSecondary)

            Text(
                "Vérifie qu'une bibliothèque est bien associée à cet onglet dans les Réglages."
            )
            .font(.clashDisplay(.regular, size: 13))
            .foregroundColor(.textTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    /// `errorMessage` était bien écrit par le ViewModel mais jamais affiché :
    /// un échec réseau donnait le même écran qu'une bibliothèque réellement
    /// vide, et sans bouton Réessayer (UX-07).
    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.clashDisplay(.regular, size: 48))
                .foregroundColor(.appAccent)

            Text(message)
                .font(.clashDisplay(.medium, size: 16))
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            Button("Réessayer") {
                Task { await viewModel.loadLibrary(type: libraryType) }
            }
            .buttonStyle(.cinemaPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    // MARK: - Content

    @ViewBuilder
    private var contentView: some View {
        switch viewMode {
        case .sections:
            sectionsView
        case .grid:
            gridView
        }
    }

    private var sectionsView: some View {
        VStack(alignment: .leading, spacing: 36) {
            // Continue Watching section (filtered by library type) - Episode card format
            let continueWatching = viewModel.continueWatchingItems
            if !continueWatching.isEmpty {
                continueWatchingRow(title: "Reprendre la lecture", items: continueWatching)
            }

            // Next Up section (À suivre) - Only for series/anime
            if libraryType != .movies && !viewModel.nextUpItems.isEmpty {
                continueWatchingRow(title: "À suivre", items: viewModel.nextUpItems)
            }

            // Recently Added section - Using REAL latest items from API
            if !viewModel.latestItems.isEmpty {
                sectionRow(title: "Derniers ajouts", items: viewModel.latestItems)
            }

            // Ces listes étaient calculées dans le corps de la vue — shuffled(),
            // filtres et Set(compactMap) sur 200 éléments à chaque survol de carte.
            // Elles changeaient donc de contenu sous les doigts (BUG-07, PRF-05).
            if !viewModel.trendingItems.isEmpty {
                sectionRow(
                    title: "Tendances", items: viewModel.trendingItems,
                    allItems: viewModel.items)
            }

            if !viewModel.topRatedItems.isEmpty {
                sectionRow(
                    title: "Les mieux notés", items: viewModel.topRatedItems,
                    allItems: viewModel.topRatedAll)
            }

            if !viewModel.recommendedItems.isEmpty {
                sectionRow(
                    title: "Recommandé pour vous", items: viewModel.recommendedItems,
                    allItems: viewModel.items)
            }

            ForEach(viewModel.genreSections, id: \.genre) { section in
                sectionRow(
                    title: section.genre, items: section.items, allItems: section.allItems)
            }
        }
    }

    // MARK: - Continue Watching Row (Episode Card Format)

    private func continueWatchingRow(title: String, items: [JellyfinItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.clashDisplay(.bold, size: 20))
                .foregroundColor(.white)
                .padding(.horizontal, 40)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(items) { item in
                        ContinueWatchingCard(
                            item: item,
                            onTap: {
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                    selectedItem = item
                                }
                            },
                            onPlay: {
                                playItem(item)
                            }
                        )
                    }
                }
                .padding(.horizontal, 40)
                .padding(.vertical, 16)
            }
            .scrollClipDisabled()  // Allow glow/shadow to overflow
        }
    }

    private func sectionRow(
        title: String, items: [JellyfinItem], allItems: [JellyfinItem]? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.clashDisplay(.bold, size: 20))
                    .foregroundColor(.white)

                Spacer()

                let full = allItems ?? items
                if full.count > items.count {
                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            seeAllSection = HomeSection(
                                id: "library-\(title)", title: title,
                                items: full, style: .standard)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("Voir tout")
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                    }
                    .buttonStyle(.cinemaQuiet)
                    .accessibilityLabel("Voir tout : \(title)")
                }
            }
            .padding(.horizontal, 40)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(items) { item in
                        StandardMediaCard(
                            item: item,
                            style: .standard,
                            onPlay: {
                                playItem(item)
                            },
                            onDetail: {
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                    selectedItem = item
                                }
                            }
                        )
                        .onTapGesture {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                selectedItem = item
                            }
                        }
                    }
                }
                .padding(.horizontal, 40)
                .padding(.vertical, 16)
            }
            .scrollClipDisabled()  // Allow glow/shadow to overflow
        }
    }

    private var gridView: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 200, maximum: 200), spacing: 16)],
            spacing: 24
        ) {
            ForEach(sortedItems) { item in
                StandardMediaCard(
                    item: item,
                    style: .standard,
                    onPlay: {
                        playItem(item)
                    },
                    onDetail: {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                            selectedItem = item
                        }
                    }
                )
                .onTapGesture {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        selectedItem = item
                    }
                }
                // Charge la page suivante à l'approche du bas de la grille (PRF-06)
                .task {
                    await viewModel.loadMoreItemsIfNeeded(currentItem: item)
                }
            }

            if viewModel.hasMoreItems {
                ProgressView()
                    .scaleEffect(0.7)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            }
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 40)  // Allow space for zoom/glow effect
    }

    // MARK: - Play Item Helper

    /// Handle playing an item — résolution de l'épisode déléguée à `PlaybackResolver` (BUG-02).
    private func playItem(_ item: JellyfinItem) {
        Task {
            let target = await PlaybackResolver.resolve(item)
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.3)) {
                    switch target {
                    case .play(let playable): itemToPlay = playable
                    case .openDetail(let fallback): selectedItem = fallback
                    }
                }
            }
        }
    }

    // MARK: - Detail View

    @ViewBuilder
    private func detailView(for item: JellyfinItem) -> some View {
        if item.type == "Movie" {
            MovieDetailView(
                item: item,
                onDismiss: { selectedItem = nil }
            )
        } else {
            MediaDetailView(
                item: item,
                onDismiss: { selectedItem = nil }
            )
        }
    }
}

// MARK: - Library Type

enum LibraryType: String, CaseIterable {
    case movies = "movies"
    case series = "tvshows"
    case anime = "anime"

    var displayName: String {
        switch self {
        case .movies: return "Films"
        case .series: return "Séries"
        case .anime: return "Anime"
        }
    }

    var icon: String {
        switch self {
        case .movies: return "film.fill"
        case .series: return "tv.fill"
        case .anime: return "sparkles.tv.fill"
        }
    }
}

// MARK: - Library ViewModel

@MainActor
@Observable
final class LibraryViewModel {

    var items: [JellyfinItem] = []
    var continueWatchingItems: [JellyfinItem] = []
    var latestItems: [JellyfinItem] = []  // Vrais derniers ajouts via API
    var nextUpItems: [JellyfinItem] = []  // Épisodes à suivre (Next Up)
    var isLoading = true
    var errorMessage: String?

    // MARK: - Sections dérivées
    // Calculées une fois par chargement, jamais dans un corps de vue (BUG-07, PRF-05)

    struct GenreSection: Identifiable {
        var id: String { genre }
        let genre: String
        /// Les 12 premiers, affichés dans la rangée
        let items: [JellyfinItem]
        /// La liste complète, pour « Voir tout » (UX-08)
        let allItems: [JellyfinItem]
    }

    /// Pagination : `items` ne contient plus « les 200 premiers, et tant pis
    /// pour le reste » — on charge la suite quand l'utilisateur approche du bas
    /// de la grille (PRF-06).
    static let pageSize = 200
    var hasMoreItems = false
    private var isLoadingMore = false

    var trendingItems: [JellyfinItem] = []
    var topRatedItems: [JellyfinItem] = []
    var topRatedAll: [JellyfinItem] = []
    var recommendedItems: [JellyfinItem] = []
    var genreSections: [GenreSection] = []

    /// Recompose les rangées dérivées de `items`.
    /// Les tirages aléatoires sont figés ici, et les genres triés
    /// alphabétiquement — l'ordre d'un `Set` faisait sauter les sections.
    func rebuildDerivedSections() {
        guard !items.isEmpty else {
            trendingItems = []
            topRatedItems = []
            topRatedAll = []
            recommendedItems = []
            genreSections = []
            return
        }

        var generator = SystemRandomNumberGenerator()
        trendingItems = Array(items.shuffled(using: &generator).prefix(12))
        recommendedItems = Array(items.shuffled(using: &generator).prefix(12))
        topRatedAll = items.filter { ($0.communityRating ?? 0) >= 7.0 }
        topRatedItems = Array(topRatedAll.prefix(16))

        let genres = Set(items.compactMap { $0.genres?.first }).sorted()
        genreSections = genres.prefix(3).compactMap { genre in
            let all = items.filter { $0.genres?.contains(genre) == true }
            guard !all.isEmpty else { return nil }
            return GenreSection(genre: genre, items: Array(all.prefix(12)), allItems: all)
        }
    }

    private var currentLibraryType: LibraryType?
    private var currentLibraryId: String?

    private var userId: String {
        Session.userId
    }

    /// Charge la page suivante de la bibliothèque.
    func loadMoreItemsIfNeeded(currentItem: JellyfinItem) async {
        guard hasMoreItems, !isLoadingMore, let libraryId = currentLibraryId else { return }
        // Déclenche quand on approche des 8 derniers éléments affichés
        guard let index = items.firstIndex(where: { $0.id == currentItem.id }),
            index >= items.count - 8
        else { return }

        isLoadingMore = true
        defer { isLoadingMore = false }

        do {
            let page = try await JellyfinAPI.shared.getLibraryItems(
                libraryId: libraryId,
                userId: userId,
                limit: Self.pageSize,
                startIndex: items.count
            )
            let known = Set(items.map(\.id))
            let newItems = page.filter { !known.contains($0.id) }

            items.append(contentsOf: newItems)
            hasMoreItems = page.count == Self.pageSize && !newItems.isEmpty
            rebuildDerivedSections()
            Logger.info("Page suivante : +\(newItems.count) éléments (total \(items.count))")
        } catch {
            Logger.error("Pagination échouée: \(error)")
            hasMoreItems = false
        }
    }

    /// Applique le réglage « Masquer le contenu déjà vu » (UX-02).
    static func applyWatchedFilter(_ items: [JellyfinItem]) -> [JellyfinItem] {
        guard AppSettings.hideWatchedInLatest else { return items }
        return items.filter { !($0.userData?.played ?? false) }
    }

    // MARK: - Correspondance des bibliothèques

    /// Associe un onglet à une bibliothèque du serveur.
    ///
    /// L'utilisateur peut fixer explicitement le `ParentId` de chaque onglet dans
    /// les Réglages ; sans réglage, on retombe sur l'heuristique par nom — mais
    /// élargie (« anime », « animation », « japanime », « animé(e)s ») et avec un
    /// `first(where:)`, l'ancien `break` ne sortant que du `switch`, si bien que
    /// c'était la *dernière* bibliothèque correspondante qui gagnait (BUG-10).
    static func matchLibrary(type: LibraryType, in libraries: [JellyfinItem]) -> JellyfinItem? {
        if let pinnedId = LibraryMapping.libraryId(for: type),
            let pinned = libraries.first(where: { $0.id == pinnedId })
        {
            return pinned
        }

        func looksLikeAnime(_ lib: JellyfinItem) -> Bool {
            let name = lib.name.lowercased()
            return LibraryMapping.animeKeywords.contains { name.contains($0) }
        }

        switch type {
        case .movies:
            return libraries.first {
                $0.collectionType == "movies" && !looksLikeAnime($0)
            }
        case .series:
            return libraries.first {
                $0.collectionType == "tvshows" && !looksLikeAnime($0)
            }
        case .anime:
            return libraries.first(where: looksLikeAnime)
        }
    }

    func loadLibrary(type: LibraryType) async {
        isLoading = true
        errorMessage = nil
        currentLibraryType = type

        do {
            let libraries = try await JellyfinAPI.shared.getUserViews(userId: userId)
            let matchingLibrary = Self.matchLibrary(type: type, in: libraries)

            if let library = matchingLibrary {
                currentLibraryId = library.id

                // Load library items
                items = try await JellyfinAPI.shared.getLibraryItems(
                    libraryId: library.id,
                    userId: userId,
                    limit: Self.pageSize
                )
                hasMoreItems = items.count == Self.pageSize
                Logger.info("Loaded \(items.count) items for \(type.displayName)")
                rebuildDerivedSections()

                // Load REAL latest items from API (not just prefix of items)
                // Même règle que sur l'accueil, pilotée par le même réglage (UX-02)
                latestItems = Self.applyWatchedFilter(
                    try await JellyfinAPI.shared.getLatestItems(
                        userId: userId,
                        parentId: library.id,
                        limit: 16
                    ))
                Logger.info("Loaded \(latestItems.count) latest items for \(type.displayName)")

                // Load continue watching for this library type
                await loadContinueWatching(for: type)

                // Load Next Up (only for series/anime, not movies)
                if type != .movies {
                    await loadNextUp(for: type)
                }
            } else {
                Logger.warning("No matching library found for \(type.displayName)")
                items = []
                continueWatchingItems = []
                latestItems = []
                nextUpItems = []
                rebuildDerivedSections()
            }

        } catch {
            errorMessage = error.localizedDescription
            Logger.error("Error: \(error)")
        }

        isLoading = false
    }

    /// Rechargement silencieux — sans spinner, au retour du lecteur.
    ///
    /// Ne rechargeait que `continueWatchingItems` et `nextUpItems`. `items` (les
    /// 200 titres de la bibliothèque) et `latestItems` gardaient donc le
    /// `userData` du chargement initial : « Derniers ajouts », « Tendances »,
    /// « Les mieux notés », « Recommandé », les sections par genre et toute la
    /// vue grille restaient périmées jusqu'au changement d'onglet (RFR-01).
    func silentReload() async {
        guard let type = currentLibraryType, let libraryId = currentLibraryId else { return }

        errorMessage = nil

        do {
            // `items` et `latestItems` sont indépendants : en parallèle.
            async let reloadedItems = JellyfinAPI.shared.getLibraryItems(
                libraryId: libraryId, userId: userId, limit: max(items.count, Self.pageSize))
            async let reloadedLatest = JellyfinAPI.shared.getLatestItems(
                userId: userId, parentId: libraryId, limit: 16)

            items = try await reloadedItems
            latestItems = Self.applyWatchedFilter(try await reloadedLatest)
            rebuildDerivedSections()
        } catch {
            // Un rafraîchissement silencieux qui échoue ne doit pas vider l'écran :
            // on garde les données affichées et on retentera au prochain passage.
            Logger.error("Rechargement silencieux échoué: \(error)")
        }

        // Après `items` : `loadContinueWatching` filtre en s'appuyant dessus.
        await loadContinueWatching(for: type)
        if type != .movies {
            await loadNextUp(for: type)
        }
    }

    private func loadContinueWatching(for type: LibraryType) async {
        do {
            // Get all continue watching items
            let allContinueWatching = try await JellyfinAPI.shared.getContinueWatching(
                userId: userId, limit: 50)

            // Get the IDs of all series in the current library
            let librarySeriesIds = Set(items.compactMap { $0.id })
            let librarySeriesNames = Set(items.map { $0.name.lowercased() })

            // Filter by library type using library item matching
            continueWatchingItems = allContinueWatching.filter { item in
                switch type {
                case .movies:
                    return item.type == "Movie"
                case .series, .anime:
                    // For series/anime episodes, check if the series is in this library
                    guard item.type == "Episode" else { return false }

                    // Check by seriesId first (most reliable)
                    if let seriesId = item.seriesId, librarySeriesIds.contains(seriesId) {
                        return true
                    }

                    // Fallback: check by series name
                    if let seriesName = item.seriesName {
                        return librarySeriesNames.contains(seriesName.lowercased())
                    }

                    return false
                }
            }
            Logger.player(
                "Continue watching: \(continueWatchingItems.count) items for \(type.displayName)")
        } catch {
            Logger.error("Failed to load continue watching: \(error)")
            continueWatchingItems = []
        }
    }

    /// Charge les épisodes "À suivre" (Next Up) pour les séries/anime
    private func loadNextUp(for type: LibraryType) async {
        guard type != .movies else {
            nextUpItems = []
            return
        }

        do {
            // Get all Next Up episodes
            let allNextUp = try await JellyfinAPI.shared.getNextUp(userId: userId, limit: 20)

            // Get the IDs of all series in the current library
            let librarySeriesIds = Set(items.compactMap { $0.id })
            let librarySeriesNames = Set(items.map { $0.name.lowercased() })

            // Filter to only include episodes from series in this library
            // « Masquer les séries terminées » est enfin lu (UX-01)
            let hideFinished = AppSettings.hideFinishedInNextUp
            nextUpItems = allNextUp.filter { item in
                guard item.type == "Episode" else { return false }

                if hideFinished, item.userData?.played == true { return false }

                // Check by seriesId first (most reliable)
                if let seriesId = item.seriesId, librarySeriesIds.contains(seriesId) {
                    return true
                }

                // Fallback: check by series name
                if let seriesName = item.seriesName {
                    return librarySeriesNames.contains(seriesName.lowercased())
                }

                return false
            }

            Logger.info("Next Up: \(nextUpItems.count) episodes for \(type.displayName)")
        } catch {
            Logger.error("Failed to load Next Up: \(error)")
            nextUpItems = []
        }
    }
}

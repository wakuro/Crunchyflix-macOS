//
//  HomeViewModel.swift
//  Crunchyflix
//
//  ViewModel for Home screen - manages featured content and sections
//

import Observation
import SwiftUI

// MARK: - Home Section

struct HomeSection: Identifiable {
    let id: String
    let title: String
    var items: [JellyfinItem]
    let style: SectionStyle

    enum SectionStyle {
        case hero  // Featured hero carousel
        case progress  // Continue watching (horizontal thumbnails)
        case standard  // Standard poster cards
        case large  // Large poster cards
    }
}

// MARK: - Featured Item with Best Image Info

/// Stores a featured item along with its pre-fetched best carousel image info
struct FeaturedItemWithImage: Identifiable {
    let item: JellyfinItem
    let bestImageType: JellyfinAPI.ImageType
    let bestImageTag: String?

    var id: String { item.id }
}

// MARK: - Home View Model

@MainActor
@Observable
final class HomeViewModel {

    // MARK: - Observable State

    /// Featured items for the hero carousel
    var featuredItems: [JellyfinItem] = []

    /// Featured items with pre-fetched best images (HD widescreen)
    var featuredItemsWithImages: [FeaturedItemWithImage] = []

    /// Current hero carousel index
    var currentHeroIndex: Int = 0

    /// Content sections
    var sections: [HomeSection] = []

    /// Loading state
    var isLoading: Bool = true

    /// Error message if any
    var errorMessage: String?

    // MARK: - Private

    /// Task for auto-scrolling the hero carousel
    /// Using nonisolated(unsafe) because Task.cancel() is thread-safe
    /// and we need to call it from deinit which isn't MainActor isolated
    /// La tâche vit dans une boîte non isolée : `deinit` l'est aussi et ne peut
    /// donc pas toucher à une propriété @MainActor (ARC-03).
    private let autoScroll = CancellableTaskBox()

    /// Flag to pause auto-scroll during video playback
    var isAutoScrollPaused = false

    private var userId: String {
        Session.userId
    }

    /// API Client injected dependency
    private let api: JellyfinAPI

    // MARK: - Init

    init(api: JellyfinAPI = .shared) {
        self.api = api
        loadContent()
        startAutoScroll()
    }

    deinit {
        autoScroll.cancel()
    }

    // MARK: - Public Methods

    /// Refresh all content
    func refresh() async {
        isLoading = true
        errorMessage = nil

        await loadAllSections()

        isLoading = false
    }

    /// Silent refresh - updates data in background without showing loading indicator
    /// Used when returning from player to update progress bars
    func silentRefresh() async {
        errorMessage = nil
        await loadAllSections()
    }

    /// Move to next hero item
    func nextHeroItem() {
        guard !featuredItems.isEmpty else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            currentHeroIndex = (currentHeroIndex + 1) % featuredItems.count
        }
    }

    /// Move to previous hero item
    func previousHeroItem() {
        guard !featuredItems.isEmpty else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            currentHeroIndex =
                currentHeroIndex == 0
                ? featuredItems.count - 1
                : currentHeroIndex - 1
        }
    }

    /// Select specific hero item
    func selectHeroItem(at index: Int) {
        guard index >= 0 && index < featuredItems.count else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            currentHeroIndex = index
        }
    }

    /// Pause auto-scroll (call when video player becomes active)
    func pauseAutoScroll() {
        isAutoScrollPaused = true
    }

    /// Resume auto-scroll (call when video player is dismissed)
    func resumeAutoScroll() {
        isAutoScrollPaused = false
    }

    // MARK: - Private Methods

    private func loadContent() {
        Task {
            await loadAllSections()
            isLoading = false
        }
    }

    // MARK: - Network Retry Helper

    /// Retry an async operation with configurable attempts and delay
    /// Returns nil on final failure rather than throwing to allow graceful degradation
    private func withRetry<T>(
        attempts: Int = 3,
        delay: Duration = .seconds(1),
        operation: @Sendable () async throws -> T
    ) async -> T? {
        for attempt in 1...attempts {
            do {
                return try await operation()
            } catch {
                Logger.warning(
                    "Network attempt \(attempt)/\(attempts) failed: \(error.localizedDescription)")

                if attempt < attempts {
                    try? await Task.sleep(for: delay)
                }
            }
        }
        Logger.error("All \(attempts) network attempts failed")
        return nil
    }

    private func loadAllSections() async {
        guard !userId.isEmpty else {
            errorMessage = "Utilisateur non connecté"
            return
        }

        do {
            // Load all data in parallel
            async let resumeItems = loadResumeItems()
            async let recentItems = loadRecentlyAdded()
            async let libraries = loadLibraries()

            // Wait for results
            let (resume, recent, libs) = await (resumeItems, recentItems, libraries)

            // Load Next Up episodes (for "À suivre" section)
            let nextUp = await loadNextUpItems()

            // Build sections
            var newSections: [HomeSection] = []

            // 1. Continue Watching (if any)
            if !resume.isEmpty {
                newSections.append(
                    HomeSection(
                        id: "continue",
                        title: "Reprendre la lecture",
                        items: resume,
                        style: .progress
                    ))
            }

            // 2. À suivre (Next Up) - prochains épisodes non-vus
            if !nextUp.isEmpty {
                newSections.append(
                    HomeSection(
                        id: "nextup",
                        title: "À suivre",
                        items: nextUp,
                        style: .progress
                    ))
            }

            // 3. Derniers ajouts (combined from all libraries)
            if !recent.isEmpty {
                // Le filtre « déjà vu » était codé en dur et toujours appliqué,
                // alors que l'interrupteur des Réglages affichait « ne rien
                // masquer » — et il n'existait que sur l'accueil (UX-02).
                let hideWatched = AppSettings.hideWatchedInLatest
                let latestMoviesAndSeries = recent.filter { item in
                    let isValidType = item.type == "Movie" || item.type == "Series"
                    guard hideWatched else { return isValidType }
                    return isValidType && !(item.userData?.played ?? false)
                }
                if !latestMoviesAndSeries.isEmpty {
                    newSections.append(
                        HomeSection(
                            id: "latest",
                            title: "Derniers ajouts",
                            items: Array(latestMoviesAndSeries.prefix(16)),
                            style: .standard
                        ))
                }
            }

            // 2. Recently Added - used ONLY for hero carousel (filtered Movies/Series)
            if !recent.isEmpty {
                // For hero carousel: filter to show only Movies and Series (not Episodes)
                // Also prioritize items that have backdrop images
                let heroItems = recent.filter { item in
                    // Only include Movies and Series (not Episodes)
                    let isValidType = item.type == "Movie" || item.type == "Series"
                    return isValidType
                }

                // Take up to 6 items for the carousel, prioritizing those with backdrops
                let sortedByBackdrop = heroItems.sorted { item1, item2 in
                    let hasBackdrop1 = item1.backdropImageTags?.isEmpty == false
                    let hasBackdrop2 = item2.backdropImageTags?.isEmpty == false
                    return hasBackdrop1 && !hasBackdrop2
                }

                featuredItems = Array(sortedByBackdrop.prefix(6))

                // If no movies/series found, fallback to libraries content
                if featuredItems.isEmpty {
                    await loadFeaturedFromLibraries(libraries: libs)
                } else {
                    // Cet appel n'existait que dans la branche de repli
                    // ci-dessus : sur le chemin nominal, featuredItemsWithImages
                    // restait vide et le carrousel recevait une liste vide —
                    // toute la sélection d'image était court-circuitée (BUG-06).
                    await loadBestImagesForFeaturedItems()
                }

                // NOTE: We no longer create a general "Derniers ajouts" section here
                // Each library will have its own section below (Films, Séries, Anime)
            }

            // 3. Library sections
            for lib in libs {
                if let latestItems = await loadLatestFromLibrary(libraryId: lib.id),
                    !latestItems.isEmpty
                {
                    newSections.append(
                        HomeSection(
                            id: lib.id,
                            title: lib.name,
                            items: latestItems,
                            style: .standard
                        ))
                }
            }

            sections = newSections

        } catch {
            errorMessage = error.localizedDescription
            Logger.error("Error loading content: \(error)")
        }
    }

    private func loadResumeItems() async -> [JellyfinItem] {
        await withRetry {
            try await self.api.getResumeItems(userId: self.userId, limit: 12)
        } ?? []
    }

    private func loadRecentlyAdded() async -> [JellyfinItem] {
        await withRetry {
            try await self.api.getRecentlyAdded(userId: self.userId, limit: 20)
        } ?? []
    }

    private func loadLibraries() async -> [JellyfinItem] {
        let views =
            await withRetry {
                try await self.api.getUserViews(userId: self.userId)
            } ?? []
        // Filter to only movies and tvshows libraries
        return views.filter { $0.collectionType == "movies" || $0.collectionType == "tvshows" }
    }

    /// Charge les prochains épisodes à regarder (Next Up)
    private func loadNextUpItems() async -> [JellyfinItem] {
        await withRetry {
            try await self.api.getNextUp(userId: self.userId, limit: 12)
        } ?? []
    }

    private func loadLatestFromLibrary(libraryId: String) async -> [JellyfinItem]? {
        await withRetry {
            try await self.api.getLatestItems(
                userId: self.userId,
                parentId: libraryId,
                limit: 16
            )
        }
    }

    /// Fallback: load featured items from libraries (Movies and Series with backdrops)
    private func loadFeaturedFromLibraries(libraries: [JellyfinItem]) async {
        var allItems: [JellyfinItem] = []

        for lib in libraries {
            if let items = await loadLatestFromLibrary(libraryId: lib.id) {
                // Filter to only Movies and Series (not episodes)
                let filtered = items.filter { $0.type == "Movie" || $0.type == "Series" }
                allItems.append(contentsOf: filtered)
            }
        }

        // Sort by those with backdrop, then shuffle for variety
        let withBackdrops = allItems.filter { $0.backdropImageTags?.isEmpty == false }
        let shuffled = withBackdrops.shuffled()

        featuredItems = Array(shuffled.prefix(6))

        // Pre-fetch best images for each featured item (async, in parallel)
        await loadBestImagesForFeaturedItems()

        Logger.success("Loaded \(featuredItems.count) featured items with optimized images")
    }

    /// Pre-fetch the best HD widescreen image for each featured item.
    /// Les éléments sans visuel 16:9 restent dans le carrousel, avec le repli
    /// `GlassmorphismBackdropView` (PRF-04).
    private func loadBestImagesForFeaturedItems() async {
        var results: [FeaturedItemWithImage] = []

        // Load in parallel using TaskGroup
        await withTaskGroup(of: FeaturedItemWithImage?.self) { group in
            for item in featuredItems {
                group.addTask { [api] in
                    // Query API for best widescreen image (Backdrop or Art only, no Thumb)
                    if let best = await api.getBestCarouselImage(itemId: item.id) {
                        return FeaturedItemWithImage(
                            item: item,
                            bestImageType: best.type,
                            bestImageTag: best.tag
                        )
                    }
                    // Pas de visuel large : la carte se rabattra sur l'affiche
                    // floutée plutôt que de disparaître du carrousel (PRF-04)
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

        // Maintain original order, filter out nil results
        featuredItemsWithImages = featuredItems.compactMap { item in
            results.first { $0.id == item.id }
        }
        // Also update featuredItems to only include items with good images
        featuredItems = featuredItemsWithImages.map { $0.item }

        Logger.image(
            "Pre-fetched \(featuredItemsWithImages.count) optimized images (excluded items without widescreen backdrop)"
        )
    }

    private func startAutoScroll() {
        // Le défilement automatique est du mouvement non sollicité : on le coupe
        // quand l'utilisateur a demandé à le réduire (UI-05).
        guard !MotionPreferences.reduceMotion else {
            Logger.debug("[Carousel] Défilement automatique désactivé (Réduire les animations)")
            return
        }

        autoScroll.task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 6_000_000_000)  // 6 seconds

                guard !Task.isCancelled else { break }

                // Skip update if auto-scroll is paused (e.g., during video playback)
                guard await MainActor.run(body: { self?.isAutoScrollPaused == false }) else {
                    continue
                }

                await MainActor.run {
                    self?.nextHeroItem()
                }
            }
        }
    }
}

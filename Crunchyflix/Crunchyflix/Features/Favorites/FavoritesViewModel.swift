//
//  FavoritesViewModel.swift
//  Crunchyflix
//
//  ViewModel for the Favorites feature
//

import Observation
import SwiftUI

@Observable
class FavoritesViewModel {

    // MARK: - State

    var items: [JellyfinItem] = []
    var isLoading = false
    var error: String?
    var searchText: String = ""

    /// Notification name for favorites changes (used app-wide)
    static let favoritesChangedNotification = Notification.Name.favoritesChanged

    // MARK: - Computed

    var filteredItems: [JellyfinItem] {
        if searchText.isEmpty { return items }
        return items.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || ($0.seriesName?.localizedCaseInsensitiveContains(searchText) ?? false)
                || ($0.genres?.joined(separator: " ").localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    var isEmpty: Bool {
        !isLoading && items.isEmpty && error == nil
    }

    // MARK: - API

    /// Load all favorites from Jellyfin server
    @MainActor
    func loadFavorites() async {
        guard !isLoading else { return }
        isLoading = true
        error = nil

        do {
            let userId = Session.userId
            let favorites = try await JellyfinAPI.shared.getFavorites(userId: userId, limit: 200)
            items = favorites
            Logger.info("[Favorites] Loaded \(favorites.count) favorites")
        } catch {
            self.error = "Impossible de charger les favoris"
            Logger.error("[Favorites] Failed to load: \(error)")
        }

        isLoading = false
    }

    /// Toggle favorite status for an item
    @MainActor
    func toggleFavorite(item: JellyfinItem) async {
        let userId = Session.userId
        let isFavorite = item.userData?.isFavorite ?? false

        do {
            if isFavorite {
                try await JellyfinAPI.shared.removeFavorite(itemId: item.id, userId: userId)
                items.removeAll { $0.id == item.id }
                Logger.info("[Favorites] Removed: \(item.name)")
            } else {
                try await JellyfinAPI.shared.addFavorite(itemId: item.id, userId: userId)
                Logger.info("[Favorites] Added: \(item.name)")
            }

            // Notify other views
            NotificationCenter.default.post(name: Self.favoritesChangedNotification, object: nil)
        } catch {
            Logger.error("[Favorites] Toggle failed: \(error)")
        }
    }

    /// Remove a specific item from favorites
    @MainActor
    func removeFavorite(item: JellyfinItem) async {
        let userId = Session.userId

        do {
            try await JellyfinAPI.shared.removeFavorite(itemId: item.id, userId: userId)
            withAnimation(.easeInOut(duration: 0.3)) {
                items.removeAll { $0.id == item.id }
            }
            Logger.info("[Favorites] Removed: \(item.name)")

            // Notify other views
            NotificationCenter.default.post(name: Self.favoritesChangedNotification, object: nil)
        } catch {
            Logger.error("[Favorites] Remove failed: \(error)")
        }
    }
}

//
//  SearchView.swift
//  Crunchyflix
//
//  Search View for finding media content
//

import SwiftUI

struct SearchView: View {
    @Environment(AppCoordinator.self) var coordinator
    @State private var searchText = ""
    @State private var searchResults: [JellyfinItem] = []
    @State private var isSearching = false
    @State private var hasSearched = false
    @State private var selectedItem: JellyfinItem?

    /// Le champ prend le focus à l'ouverture : il fallait cliquer dedans avant
    /// de pouvoir taper (UX-04).
    @FocusState private var isSearchFocused: Bool

    /// Requête en cours. Les tâches obsolètes étaient filtrées par comparaison
    /// de texte mais jamais annulées, et rien ne garantissait l'ordre des
    /// réponses : une requête lente pouvait écraser un résultat plus récent (UX-10).
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            // Main content
            VStack(spacing: 0) {
                // Header with search field
                HStack(spacing: 16) {
                    // Back button
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            coordinator.showSearch = false
                        }
                    }) {
                        Image(systemName: "xmark")
                            .font(.clashDisplay(.medium, size: 16))
                            .foregroundColor(.textSecondary)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .help("Fermer la recherche (Échap)")
                    .accessibilityLabel("Fermer la recherche")

                    // Search field
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.clashDisplay(.regular, size: 16))
                            .foregroundColor(.textSecondary)

                        TextField("Rechercher un film, une série, un épisode…", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.clashDisplay(.regular, size: 16))
                            .foregroundColor(.textPrimary)
                            .focused($isSearchFocused)
                            .onSubmit {
                                scheduleSearch(for: searchText, immediate: true)
                            }
                            .accessibilityLabel("Champ de recherche")

                        if !searchText.isEmpty {
                            Button(action: {
                                searchText = ""
                                searchResults = []
                                hasSearched = false
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(12)
                }
                .padding(.horizontal, 40)
                .padding(.top, 40)
                .padding(.bottom, 24)

                // Content
                if isSearching {
                    Spacer()
                    ProgressView()
                        .scaleEffect(1.5)
                        .progressViewStyle(.circular)
                    Text("Recherche en cours...")
                        .font(.body)
                        .foregroundColor(.textSecondary)
                        .padding(.top, 16)
                    Spacer()
                } else if searchResults.isEmpty && hasSearched {
                    Spacer()
                    VStack(spacing: 16) {
                        Image(systemName: "magnifyingglass")
                            .font(.clashDisplay(.regular, size: 48))
                            .foregroundColor(.textTertiary)
                        Text("Aucun résultat pour \"\(searchText)\"")
                            .font(.title3)
                            .foregroundColor(.textSecondary)
                        Text("Essayez avec d'autres termes")
                            .font(.body)
                            .foregroundColor(.textTertiary)
                    }
                    Spacer()
                } else if searchResults.isEmpty {
                    Spacer()
                    VStack(spacing: 16) {
                        Image(systemName: "film.stack")
                            .font(.clashDisplay(.regular, size: 48))
                            .foregroundColor(.textTertiary)
                        Text("Recherchez vos films et séries")
                            .font(.title3)
                            .foregroundColor(.textSecondary)
                        Text("Tapez le nom d'un film ou d'une série")
                            .font(.body)
                            .foregroundColor(.textTertiary)
                    }
                    Spacer()
                } else {
                    // Results grid
                    ScrollView {
                        LazyVGrid(
                            columns: [
                                GridItem(.adaptive(minimum: 160, maximum: 200), spacing: 20)
                            ], spacing: 24
                        ) {
                            ForEach(searchResults) { item in
                                SearchResultCard(item: item)
                                    .onTapGesture {
                                        withAnimation(.easeInOut(duration: 0.3)) {
                                            selectedItem = item
                                        }
                                    }
                            }
                        }
                        .padding(.horizontal, 40)
                        .padding(.vertical, 24)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.cinemaBlack)
            .onAppear { isSearchFocused = true }
            .onChange(of: searchText) { _, newValue in
                scheduleSearch(for: newValue)
            }
            .onDisappear { searchTask?.cancel() }
            // Échap ne fermait pas la recherche : seule la croix fonctionnait (UX-04)
            .onKeyPress(.escape) {
                withAnimation(.easeInOut(duration: 0.3)) {
                    coordinator.showSearch = false
                }
                return .handled
            }

            // Detail overlay
            if let item = selectedItem {
                detailView(for: item)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
    }

    @ViewBuilder
    private func detailView(for item: JellyfinItem) -> some View {
        if item.type == "Movie" {
            MovieDetailView(
                item: item,
                onDismiss: {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        selectedItem = nil
                    }
                }
            )
        } else {
            MediaDetailView(
                item: item,
                onDismiss: {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        selectedItem = nil
                    }
                }
            )
        }
    }

    /// Planifie une recherche : annule la précédente, attend 300 ms, puis
    /// interroge le serveur. Une seule requête est en vol à la fois, donc plus
    /// aucun risque qu'une réponse lente écrase une plus récente (UX-10).
    private func scheduleSearch(for query: String, immediate: Bool = false) {
        searchTask?.cancel()

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            searchResults = []
            hasSearched = false
            isSearching = false
            return
        }

        searchTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
            }
            await performSearch(query: trimmed)
        }
    }

    private func performSearch(query: String) async {
        isSearching = true
        defer {
            isSearching = false
            hasSearched = true
        }

        do {
            let results = try await JellyfinAPI.shared.searchItems(query: query, limit: 50)
            guard !Task.isCancelled else { return }
            searchResults = results
        } catch {
            guard !Task.isCancelled else { return }
            Logger.debug("Search error: \(error)")
            searchResults = []
        }
    }
}

// MARK: - Search Result Card
struct SearchResultCard: View {
    let item: JellyfinItem
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Poster
            SmartPosterView(item: item, width: 160)
                .frame(width: 160, height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.white.opacity(isHovered ? 0.3 : 0.1), lineWidth: 1)
                )
                .shadow(
                    color: isHovered ? Color.appAccent.opacity(0.3) : .black.opacity(0.3),
                    radius: isHovered ? 12 : 6
                )
                .scaleEffect(isHovered ? 1.05 : 1.0)

            // Title
            Text(item.name)
                .font(.clashDisplay(.semibold, size: 14))
                .foregroundColor(.textPrimary)
                .lineLimit(1)

            // Type and year
            HStack(spacing: 6) {
                Text(item.type == "Series" ? "Série" : "Film")
                    .font(.clashDisplay(.regular, size: 11))
                    .foregroundColor(.appAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.appAccent.opacity(0.15))
                    .cornerRadius(4)

                if let year = item.productionYear {
                    Text(String(year))
                        .font(.clashDisplay(.regular, size: 12))
                        .foregroundColor(.textTertiary)
                }
            }
        }
        .frame(width: 160)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                isHovered = hovering
            }
        }
    }
}

#Preview {
    SearchView()
        .frame(width: 1200, height: 800)
}

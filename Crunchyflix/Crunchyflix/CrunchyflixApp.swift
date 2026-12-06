//
//  CrunchyflixApp.swift
//  Crunchyflix
//

import SwiftUI

@main
struct CrunchyflixApp: App {

    @Environment(\.scenePhase) private var scenePhase

    init() {
        configureURLCache()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .frame(minWidth: 1100, minHeight: 700)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1400, height: 900)
        .onChange(of: scenePhase) { _, newPhase in
            handleScenePhaseChange(newPhase)
        }
        .commands { appCommands }
    }

    /// Raccourcis globaux.
    ///
    /// Il n'y a volontairement plus de scène `Settings` : Réglages est déjà un
    /// onglet, et une scène séparée vit hors du `WindowGroup`, donc sans
    /// `AppCoordinator` dans son environnement — ⌘, plantait l'app (BUG-05).
    /// ⌘, sélectionne maintenant l'onglet Réglages de la fenêtre principale.
    @CommandsBuilder
    private var appCommands: some Commands {
        CommandGroup(after: .appInfo) { CheckForUpdatesButton() }

        CommandGroup(replacing: .appSettings) {
            Button("Réglages…") {
                NotificationCenter.default.post(name: .openSettings, object: nil)
            }
            .keyboardShortcut(",", modifiers: .command)
        }

        CommandGroup(after: .toolbar) {
            Button("Rechercher…") {
                NotificationCenter.default.post(name: .openSearch, object: nil)
            }
            .keyboardShortcut("f", modifiers: .command)

            Button("Rafraîchir") {
                NotificationCenter.default.post(name: .refreshLibrary, object: nil)
            }
            .keyboardShortcut("r", modifiers: .command)
        }
    }

    /// Configure URLCache selon les réglages de l'utilisateur (UX-01)
    private func configureURLCache() {
        ImageCacheConfiguration.apply()
    }

    /// Handle app lifecycle changes to release memory when backgrounded
    private func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .background:
            // Clear memory cache when app goes to background
            URLCache.shared.removeAllCachedResponses()

            // Post notification for views to release resources
            NotificationCenter.default.post(
                name: .appDidEnterBackground,
                object: nil
            )

            Logger.debug("[Memory] Caches vidés — app en arrière-plan")

        case .inactive:
            // App is transitioning - could reduce memory here too
            break

        case .active:
            // App became active - post notification
            NotificationCenter.default.post(
                name: .appDidBecomeActive,
                object: nil
            )

        @unknown default:
            break
        }
    }
}

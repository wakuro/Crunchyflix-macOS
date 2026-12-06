import Combine
import SwiftUI

#if canImport(Sparkle)
import Sparkle
#endif

@MainActor
final class AppUpdater: ObservableObject {
    static let shared = AppUpdater()

    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecksForUpdates = false

    #if canImport(Sparkle)
    private let controller: SPUStandardUpdaterController?
    // Sparkle holds its updater delegate weakly.
    private let feedDelegate: UpdateFeedDelegate?
    private var observations: Set<AnyCancellable> = []

    var isConfigured: Bool { controller != nil }

    private init() {
        guard let channel = UpdateChannel(bundle: .main) else {
            controller = nil
            feedDelegate = nil
            return
        }
        let feedDelegate = UpdateFeedDelegate(channel: channel)
        self.feedDelegate = feedDelegate
        let updaterController = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: feedDelegate, userDriverDelegate: nil)
        controller = updaterController
        let updater = updaterController.updater
        updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.canCheckForUpdates = value }
            .store(in: &observations)
        updater.publisher(for: \.automaticallyChecksForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.automaticallyChecksForUpdates = value }
            .store(in: &observations)
    }

    func checkForUpdates() {
        guard let updater = controller?.updater, updater.canCheckForUpdates else { return }
        updater.checkForUpdates()
    }

    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {
        controller?.updater.automaticallyChecksForUpdates = enabled
    }
    #else
    let isConfigured = false

    private init() {}

    func checkForUpdates() {}
    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {}
    #endif
}

#if canImport(Sparkle)
@MainActor
private final class UpdateFeedDelegate: NSObject, SPUUpdaterDelegate {
    private let channel: UpdateChannel

    init(channel: UpdateChannel) { self.channel = channel }

    func feedURLString(for updater: SPUUpdater) -> String? { channel.feedURL.absoluteString }
}
#endif

struct CheckForUpdatesButton: View {
    @ObservedObject private var updater = AppUpdater.shared

    var body: some View {
        Button("Rechercher des mises à jour…", action: updater.checkForUpdates)
            .disabled(!updater.canCheckForUpdates)
    }
}

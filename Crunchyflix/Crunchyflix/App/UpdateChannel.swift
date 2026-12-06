import Foundation

/// Validates the build-time configuration before Sparkle can make a request.
/// The application never accepts a channel URL from a user preference or from Jellyfin.
struct UpdateChannel {
    let feedURL: URL

    init?(feed: String?, publicKey: String?) {
        guard let feed, let publicKey,
            feed.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
            let components = URLComponents(string: feed),
            components.scheme?.lowercased() == "https",
            let host = components.host, !host.isEmpty,
            components.user == nil, components.password == nil,
            components.query == nil, components.fragment == nil,
            let url = components.url,
            let key = Data(base64Encoded: publicKey), key.count == 32
        else { return nil }
        feedURL = url
    }

    init?(bundle: Bundle) {
        self.init(
            feed: bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String,
            publicKey: bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
        )
    }
}

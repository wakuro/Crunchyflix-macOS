import Foundation

#if !UPDATE_CHANNEL_STANDALONE
    import XCTest
    @testable import Crunchyflix
#endif

// A public test fixture only, not a release key.
private let sampleKey = Data(repeating: 42, count: 32).base64EncodedString()
private let sampleFeed = "https://releases.example.test/crunchyflix/appcast.xml"

private func checkUpdateChannel(_ assert: (Bool, String) -> Void) {
    assert(UpdateChannel(feed: sampleFeed, publicKey: sampleKey)?.feedURL.absoluteString == sampleFeed,
           "a configured HTTPS channel can be checked")
    for feed: String? in [nil, "", "$(UPDATE_FEED_URL)", "http://example.test/appcast.xml", "//example.test/appcast.xml",
                          "https:///appcast.xml", "https://user:pass@example.test/appcast.xml", "https://example.test/feed path",
                          "https://example.test/appcast.xml?token=sample", "https://example.test/appcast.xml#latest"] {
        assert(UpdateChannel(feed: feed, publicKey: sampleKey) == nil, "missing or unsafe URL must not start Sparkle: \(String(describing: feed))")
    }
    for key: String? in [nil, "", "not base64", sampleKey + "\n", Data(repeating: 0, count: 31).base64EncodedString()] {
        assert(UpdateChannel(feed: sampleFeed, publicKey: key) == nil, "bad public key must not start Sparkle")
    }
}

#if UPDATE_CHANNEL_STANDALONE
    @main struct UpdateChannelChecks {
        static func main() {
            var checks = 0
            var failures = 0
            checkUpdateChannel { pass, message in
                checks += 1
                if !pass { failures += 1; print("FAIL: \(message)") }
            }
            print("\(checks) update-channel checks, \(failures) failures")
            if failures != 0 { exit(1) }
        }
    }
#else
    final class UpdateChannelTests: XCTestCase {
        func testConfigurationIsFailClosed() { checkUpdateChannel { XCTAssertTrue($0, $1) } }
    }
#endif

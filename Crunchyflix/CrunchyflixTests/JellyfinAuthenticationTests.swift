import Foundation
import Testing

@testable import Crunchyflix

struct JellyfinAuthenticationTests {
    @Test("L’identification envoie les métadonnées MediaBrowser dans Authorization")
    func authenticateUsesStandardAuthorization() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthenticationProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let api = JellyfinAPI(session: session)

        do {
            _ = try await api.authenticate(
                serverURL: "https://jellyfin.example.invalid", username: "fixture", password: "fixture")
            Issue.record("Le compte fictif ne doit pas être accepté.")
        } catch JellyfinAPIError.invalidCredentials {
            // HTTP 401: the server accepted the request and reached credential validation.
        }
    }
}

private final class AuthenticationProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, url.host == "jellyfin.example.invalid" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let status: Int
        let body: Data
        switch (request.httpMethod, url.path) {
        case ("GET", "/System/Info/Public"):
            status = 200
            body = Data(#"{"Version":"12.4.0"}"#.utf8)
        case ("POST", "/Users/AuthenticateByName"):
            let authorization = request.value(forHTTPHeaderField: "Authorization") ?? ""
            status = authorization.hasPrefix("MediaBrowser Client=\"")
                && authorization.contains("DeviceId=\"")
                && !authorization.contains("Token=") ? 401 : 400
            body = Data()
        default:
            status = 404
            body = Data()
        }
        guard let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"])
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

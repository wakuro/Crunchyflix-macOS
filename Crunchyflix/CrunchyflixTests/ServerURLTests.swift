//
//  ServerURLTests.swift
//  CrunchyflixTests
//
//  Normalisation d'URL de serveur (SEC-06, SEC-13).
//

import Testing

@testable import Crunchyflix

@Suite("Normalisation d'URL de serveur")
struct ServerURLTests {

    @Test("Un nom de domaine public passe en https")
    func publicHostGetsHTTPS() {
        #expect(
            JellyfinAPI.normalizeServerURL("public.example.com")
                == "https://public.example.com")
    }

    @Test("localhost, .local et les IP littérales restent en http")
    func localHostsStayHTTP() {
        #expect(JellyfinAPI.normalizeServerURL("localhost:8096") == "http://localhost:8096")
        #expect(JellyfinAPI.normalizeServerURL("192.168.1.10:8096") == "http://192.168.1.10:8096")
        #expect(JellyfinAPI.normalizeServerURL("mac-mini.local") == "http://mac-mini.local")
    }

    @Test("Un schéma explicite est respecté")
    func explicitSchemeIsKept() {
        #expect(JellyfinAPI.normalizeServerURL("http://exemple.tld") == "http://exemple.tld")
        #expect(JellyfinAPI.normalizeServerURL("https://exemple.tld") == "https://exemple.tld")
    }

    @Test("Espaces et slashs finaux sont nettoyés")
    func trimsWhitespaceAndSlashes() {
        #expect(JellyfinAPI.normalizeServerURL("  exemple.tld///  ") == "https://exemple.tld")
        #expect(JellyfinAPI.normalizeServerURL("exemple .tld") == "https://exemple.tld")
    }

    @Test("Le HTTP distant est signalé comme non chiffré, pas le HTTP local")
    func detectsInsecureRemoteURLs() {
        #expect(JellyfinAPI.isInsecureRemoteURL("http://exemple.tld"))
        #expect(!JellyfinAPI.isInsecureRemoteURL("https://exemple.tld"))
        #expect(!JellyfinAPI.isInsecureRemoteURL("http://192.168.1.10:8096"))
        #expect(!JellyfinAPI.isInsecureRemoteURL("http://localhost:8096"))
    }

    @Test("Une adresse publique sans protocole utilise HTTPS, y compris une IP")
    func publicIPUsesHTTPS() {
        #expect(JellyfinAPI.normalizeServerURL("203.0.113.10:8096")
            == "https://203.0.113.10:8096")
        #expect(throws: JellyfinAPIError.self) {
            try JellyfinAPI.validatedServerURL("http://203.0.113.10:8096")
        }
    }

    @Test("Une URL de serveur ne peut pas contenir un secret ou un fragment")
    func rejectsEmbeddedCredentials() throws {
        for address in ["https://user@example.com", "https://example.com/?key=test",
                        "https://example.com/#test", "file:///tmp/test"] {
            #expect(throws: JellyfinAPIError.self) {
                try JellyfinAPI.validatedServerURL(address)
            }
        }
        let validated = try JellyfinAPI.validatedServerURL("https://example.com/jellyfin")
        #expect(validated == "https://example.com/jellyfin")
    }
}

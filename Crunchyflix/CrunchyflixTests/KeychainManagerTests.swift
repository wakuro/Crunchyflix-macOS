//
//  KeychainManagerTests.swift
//  CrunchyflixTests
//
//  Le Keychain doit réellement accepter écriture, relecture et suppression.
//
//  Ces tests existent à cause d'une panne concrète : le `KeychainManager`
//  réécrit pour SEC-01 utilisait le *data protection keychain*, qui exige
//  l'entitlement `keychain-access-groups`. Sans lui, chaque opération échouait
//  en `errSecMissingEntitlement` (-34018) — silencieusement. Résultat : aucun
//  jeton conservé, session perdue à chaque lancement, et un écran
//  « Serveur inaccessible » qui n'avait rien à voir avec le serveur.
//

import Foundation
import Testing

@testable import Crunchyflix

@Suite("Keychain", .serialized)
struct KeychainManagerTests {

    private let key = "crunchyflix.tests.token"

    private func cleanUp() {
        KeychainManager.shared.delete(key: key)
    }

    @Test("Un secret écrit est relu à l'identique")
    func writeThenRead() {
        cleanUp()
        defer { cleanUp() }

        let secret = UUID().uuidString
        #expect(KeychainManager.shared.save(key: key, value: secret))
        #expect(KeychainManager.shared.get(key: key) == secret)
    }

    @Test("Réécrire remplace la valeur, sans doublon")
    func overwriteReplaces() {
        cleanUp()
        defer { cleanUp() }

        #expect(KeychainManager.shared.save(key: key, value: "premier"))
        #expect(KeychainManager.shared.save(key: key, value: "second"))
        #expect(KeychainManager.shared.get(key: key) == "second")
    }

    @Test("Une clé absente renvoie nil, sans erreur")
    func missingKeyReturnsNil() {
        cleanUp()
        #expect(KeychainManager.shared.get(key: key) == nil)
    }

    @Test("Supprimer efface réellement le secret")
    func deleteRemoves() {
        cleanUp()

        #expect(KeychainManager.shared.save(key: key, value: "à effacer"))
        KeychainManager.shared.delete(key: key)
        #expect(KeychainManager.shared.get(key: key) == nil)
    }

    @Test("deleteAll ne supprime que le préfixe visé")
    func deleteAllRespectsPrefix() {
        let profileA = StorageKeys.Keychain.profileToken(userId: "test-a")
        let profileB = StorageKeys.Keychain.profileToken(userId: "test-b")
        let unrelated = "crunchyflix.tests.unrelated"

        defer {
            KeychainManager.shared.delete(key: profileA)
            KeychainManager.shared.delete(key: profileB)
            KeychainManager.shared.delete(key: unrelated)
        }

        #expect(KeychainManager.shared.save(key: profileA, value: "a"))
        #expect(KeychainManager.shared.save(key: profileB, value: "b"))
        #expect(KeychainManager.shared.save(key: unrelated, value: "c"))

        KeychainManager.shared.deleteAll(withPrefix: StorageKeys.Keychain.profileTokenPrefix)

        #expect(KeychainManager.shared.get(key: profileA) == nil)
        #expect(KeychainManager.shared.get(key: profileB) == nil)
        // La déconnexion purge les jetons de profil, pas le reste
        #expect(KeychainManager.shared.get(key: unrelated) == "c")
    }

    @Test("La migration ne détruit l'ancienne copie qu'après relecture réussie")
    func migrationIsNonDestructive() {
        let tokenKey = StorageKeys.Keychain.accessToken
        let previous = KeychainManager.shared.get(key: tokenKey)
        defer {
            if let previous {
                KeychainManager.shared.save(key: tokenKey, value: previous)
            } else {
                KeychainManager.shared.delete(key: tokenKey)
            }
        }

        KeychainManager.shared.delete(key: tokenKey)

        let legacy = "jeton-hérité-\(UUID().uuidString)"
        let canDrop = KeychainManager.shared.migrateLegacySecrets(legacyToken: legacy)

        // Le feu vert n'est donné que si le secret est réellement relisible
        #expect(canDrop)
        #expect(KeychainManager.shared.get(key: tokenKey) == legacy)
    }
}

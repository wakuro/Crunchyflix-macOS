//
//  StableHash.swift
//  Crunchyflix
//
//  Hachage déterministe pour tout ce qui est purement décoratif (BUG-09).
//
//  `String.hashValue` est salé aléatoirement à chaque démarrage de processus
//  depuis Swift 4.2. L'utiliser pour choisir une couleur donnait un avatar rose
//  au lancement du matin et vert celui du soir — un repère visuel perdu à chaque
//  fois, sur les profils comme sur les affiches de substitution.
//

import Foundation

extension String {
    /// Hachage FNV-1a 32 bits, stable d'un lancement à l'autre.
    ///
    /// À réserver à l'apparence : ce n'est ni cryptographique, ni destiné
    /// à un stockage persistant de données.
    var stableHash: Int {
        var hash: UInt32 = 2_166_136_261
        for byte in self.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return Int(hash)
    }
}

//
//  MotionPreferences.swift
//  Crunchyflix
//
//  Respect de « Réduire les animations » (UI-05).
//
//  Huit `repeatForever` tournaient en permanence (logo Sakura, écran de
//  chargement), plus la rotation du carrousel toutes les 6 s et les scaleEffect
//  au survol : `accessibilityReduceMotion` n'était lu nulle part.
//

import AppKit
import SwiftUI

enum MotionPreferences {

    /// `true` quand l'utilisateur a activé « Réduire les animations » dans
    /// Réglages Système → Accessibilité → Affichage.
    ///
    /// Lisible depuis un ViewModel, là où `@Environment` n'est pas disponible.
    static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Animation infinie, ou `nil` si l'utilisateur préfère un état statique.
    static func repeating(_ animation: Animation) -> Animation? {
        reduceMotion ? nil : animation
    }
}

extension View {
    /// Applique une animation seulement si le mouvement n'est pas réduit.
    func motionAwareAnimation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        self.animation(MotionPreferences.reduceMotion ? nil : animation, value: value)
    }
}

//
//  SuiviMusique.swift
//  O.V.E.R. Scooter
//
//  Vue invisible : transmet chaque trame de la trottinette au réglage « Couper la musique à l'arrêt ».
//  Elle seule se redessine à chaque trame, pas toute l'app.
//

import SwiftUI

struct SuiviMusique: View {
    @Environment(GestionnaireBLE.self) private var ble
    @AppStorage(PauseMusique.cleActive) private var active = false
    @AppStorage("vitesseEnDixiemes") private var vitesseEnDixiemes = false

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // une trame toutes les 0,3 s environ, même à l'arrêt : sert d'horloge
            .onChange(of: ble.etat.derniereReception) { _, _ in
                guard ble.connexion == .connecte else { return }
                PauseMusique.suivre(vitesse: ble.etat.vitesse.map { $0 / (vitesseEnDixiemes ? 10 : 1) })
            }
            .onChange(of: ble.connexion) { _, connexion in
                if connexion != .connecte { PauseMusique.relacher() }
            }
            .onChange(of: active) { _, oui in
                if !oui { PauseMusique.relacher() }
            }
    }
}

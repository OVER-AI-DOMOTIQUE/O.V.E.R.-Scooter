//
//  SuiviAvis.swift
//  O.V.E.R. Scooter
//
//  Vue invisible : suit les trajets et affiche la demande de note d'Apple au bon moment.
//  Elle seule se redessine à chaque vitesse reçue, pas toute l'app.
//

import StoreKit
import SwiftUI

struct SuiviAvis: View {
    @Environment(GestionnaireBLE.self) private var ble
    @Environment(\.requestReview) private var demanderAvis
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: ble.etat.vitesse) { _, vitesse in
                DemandeAvis.suivreVitesse(vitesse)
            }
            // relancée à chaque changement de connexion : une reconnexion annule l'attente
            .task(id: ble.connexion) {
                guard ble.connexion != .connecte else { return }
                try? await Task.sleep(for: DemandeAvis.delaiFinTrajet)
                guard !Task.isCancelled, phase == .active else { return }
                if DemandeAvis.finDeTrajet(vitesseFinale: ble.etat.vitesse) {
                    demanderAvis()
                }
            }
    }
}

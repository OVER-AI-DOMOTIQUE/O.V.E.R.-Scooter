//
//  EcranAllume.swift
//  O.V.E.R. Scooter
//
//  Garde l'écran de l'iPhone allumé, comme pendant une vidéo :
//  tant qu'une trottinette est connectée ou qu'un guidage est en cours.
//  iOS n'applique ce réglage que lorsque l'app est au premier plan.
//

import UIKit

@MainActor
enum EcranAllume {
    /// Trottinette perdue en roulant : l'écran reste allumé 30 s, le temps qu'elle revienne
    private static let delaiReconnexion: Duration = .seconds(30)

    private static var trottinetteActive = false
    private static var guidageActif = false
    private static var finDelai: Task<Void, Never>?

    /// À appeler à chaque changement de la connexion Bluetooth
    static func suivreConnexion(_ etat: EtatConnexion) {
        finDelai?.cancel()
        finDelai = nil
        switch etat {
        case .connecte:
            trottinetteActive = true
        case .reconnexion:
            // coupure brève : l'écran ne doit pas s'éteindre d'un coup en roulant
            guard trottinetteActive else { break }
            finDelai = Task {
                try? await Task.sleep(for: delaiReconnexion)
                guard !Task.isCancelled else { return }
                trottinetteActive = false
                appliquer()
            }
        case .deconnecte, .connexion, .decouverte:
            trottinetteActive = false
        }
        appliquer()
    }

    /// À appeler quand un guidage démarre ou s'arrête
    static func suivreGuidage(_ enCours: Bool) {
        guidageActif = enCours
        appliquer()
    }

    private static func appliquer() {
        let allume = trottinetteActive || guidageActif
        if UIApplication.shared.isIdleTimerDisabled != allume {
            UIApplication.shared.isIdleTimerDisabled = allume
        }
    }
}

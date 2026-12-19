//
//  ActiviteTrottinette.swift
//  O.V.E.R. Scooter
//
//  Données de l'activité en direct (Dynamic Island et écran verrouillé).
//  Ce fichier est compilé dans l'app ET dans l'extension « OVER Scooter Live ».
//

import ActivityKit
import Foundation

nonisolated struct ActiviteTrottinette: ActivityAttributes {

    /// Ce qui change pendant le trajet
    nonisolated struct ContentState: Codable, Hashable {
        var vitesse: Int            // km/h, comme le compteur de l'app
        var batterie: Int?          // %
        var vitesseEngagee: Int?    // 1, 2 ou 3
        var limite: Int?            // km/h de la vitesse engagée
        var phare: Bool
        var regulateur: Bool
        var connectee: Bool         // false pendant une reconnexion
    }

    /// Nom Bluetooth de la trottinette (fixe pendant l'activité)
    var nomTrottinette: String
}

//
//  RegleMusique.swift
//  O.V.E.R. Scooter
//
//  Réglage « Couper la musique à l'arrêt » : quand couper, quand remettre.
//  Sous 6 km/h (0 à 5 km/h) pendant 2 s, la musique se met en pause ;
//  elle reprend dès 6 km/h. Le délai évite de couper à chaque ralentissement.
//  Séparé du son pour pouvoir être essayé seul.
//

import Foundation

struct RegleMusique {
    enum Action: Equatable {
        case couper
        case reprendre
    }

    /// À partir de cette vitesse (km/h), on roule : la musique reprend
    static let seuilReprise = 6.0
    /// Temps passé sous le seuil avant de couper (s)
    static let delaiArret: TimeInterval = 2

    /// La musique est en pause à cause de l'app
    var coupee = false
    private var arretDepuis: Date?
    /// Une seule tentative par arrêt (rien ne jouait, ou iOS a refusé)
    private var arretTraite = false

    /// À chaque trame reçue de la trottinette, avec sa vitesse en km/h
    mutating func vitesse(_ kmh: Double, a date: Date) -> Action? {
        if kmh >= Self.seuilReprise {
            arretDepuis = nil
            arretTraite = false
            guard coupee else { return nil }
            coupee = false
            return .reprendre
        }
        guard !arretTraite else { return nil }
        let debut = arretDepuis ?? date
        arretDepuis = debut
        guard date.timeIntervalSince(debut) >= Self.delaiArret else { return nil }
        arretTraite = true
        return .couper
    }

    /// Trottinette déconnectée ou réglage désactivé : on repart de zéro.
    /// Renvoie vrai si la musique était coupée par l'app (il faut la rendre).
    mutating func oublier() -> Bool {
        let etaitCoupee = coupee
        coupee = false
        arretDepuis = nil
        arretTraite = false
        return etaitCoupee
    }
}

//
//  CommandeG2.swift
//  O.V.E.R. Scooter
//
//  Commandes du tableau de bord des G2 récentes, écrites sur FFF1 (écriture sans réponse).
//  Format : F0 4C <paramètre> <valeur>, 4 octets, sans somme de contrôle.
//  Paramètres relevés dans une app indépendante pour G2 / G3 / G4 (KuKirin Co-Pilot).
//  Vérifiés sur la G2 2026 : régulateur, démarrage sans poussée, vitesse, phare, unités.
//  Sans effet sur la G2 2026 : feux de détresse (0x09), donc absents de l'app.
//

import Foundation

enum CommandeG2 {
    case regulateur(Bool)               // paramètre 0x21 : 1 = activé
    case demarrageSansPoussee(Bool)     // paramètre 0x02 : 0 = sans poussée (zero start), 1 = il faut pousser
    case phare(Bool)                    // paramètre 0x25
    case modeConduite(Int)              // paramètre 0x03 : 1, 2, 3 (eco, sport, race)
    case uniteMiles(Bool)               // paramètre 0x20

    static let entete: [UInt8] = [0xF0, 0x4C]

    var parametre: UInt8 {
        switch self {
        case .regulateur: return 0x21
        case .demarrageSansPoussee: return 0x02
        case .phare: return 0x25
        case .modeConduite: return 0x03
        case .uniteMiles: return 0x20
        }
    }

    var valeur: UInt8 {
        switch self {
        case .regulateur(let actif): return actif ? 1 : 0
        case .demarrageSansPoussee(let actif): return actif ? 0 : 1
        case .phare(let actif): return actif ? 1 : 0
        case .modeConduite(let mode): return UInt8(min(max(mode, 1), 3))
        case .uniteMiles(let actif): return actif ? 1 : 0
        }
    }

    var donnees: Data {
        Data(Self.entete + [parametre, valeur])
    }

    var libelle: String {
        switch self {
        case .regulateur(let actif): return actif ? "Régulateur activé" : "Régulateur désactivé"
        case .demarrageSansPoussee(let actif): return actif ? "Démarrage sans poussée" : "Démarrage avec poussée"
        case .phare(let actif): return actif ? "Phare allumé" : "Phare éteint"
        case .modeConduite(let mode): return "Vitesse \(min(max(mode, 1), 3))"
        case .uniteMiles(let actif): return actif ? "Unité : miles" : "Unité : km"
        }
    }

    /// Écritures refusées même en envoi brut : réinitialisation usine (F0 66) et limite de vitesse (F0 4C 31),
    /// qui peut aussi couper le moteur ou dépasser la limite légale.
    static func estInterdite(_ donnees: Data) -> Bool {
        let octets = [UInt8](donnees)
        guard octets.count >= 2, octets[0] == 0xF0 else { return false }
        if octets[1] == 0x66 { return true }
        if octets[1] == 0x4C, octets.count >= 3, octets[2] == 0x31 { return true }
        return false
    }
}

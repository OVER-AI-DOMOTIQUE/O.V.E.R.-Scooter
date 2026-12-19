//
//  CommandeTrottinette.swift
//  O.V.E.R. Scooter
//
//  Commandes connues du protocole imoogoo (relevées dans l'app officielle KuKirin).
//

import Foundation

enum CommandeTrottinette {
    case identifiant                 // GETDEVID → réponse « imoogoo-<code> »
    case version                     // +VER?
    case codeAppairage(String)       // CODE=xxxxxx
    case phare(Bool)                 // AA 07 06 01 / 00
    case uniteMiles(Bool)            // AA 19 06 01 / 00
    case demarrageArret(Bool)        // AA 12 06 01 / 00 (zero start)
    case regulateur(Bool)            // +CRZE=1 / 0
    case activerLimiteur             // +SPLT=1
    case vitesseMaximale(Int)        // +SPDLT=<km/h>, bornée à la vitesse légale
    case deverrouiller               // +LOCK=0
    case luminosite(Int)             // +LUMA=M0L0 … M0L2
    case retroeclairage(Int)         // +TIM=L3 / L5 / L7 (secondes)
    case miseEnVeille(Int)           // +STBY=01 … 10 (minutes)
    case forceDemarrage(Int)         // +BSTF=0 … 5
    case forceFreinage(Int)          // +EBKF=0 … 5

    /// Vitesse maximale autorisée en France pour une trottinette électrique sur la voie publique
    static let vitesseLegale = 25

    var donnees: Data {
        switch self {
        case .identifiant:
            return TrameKukirin.texte("GETDEVID")
        case .version:
            return TrameKukirin.texte("+VER?")
        case .codeAppairage(let code):
            return TrameKukirin.texte("CODE=" + code)
        case .phare(let actif):
            return TrameKukirin.construire([0x07, 0x06, actif ? 0x01 : 0x00])
        case .uniteMiles(let actif):
            return TrameKukirin.construire([0x19, 0x06, actif ? 0x01 : 0x00])
        case .demarrageArret(let actif):
            return TrameKukirin.construire([0x12, 0x06, actif ? 0x01 : 0x00])
        case .regulateur(let actif):
            return TrameKukirin.texte("+CRZE=" + (actif ? "1" : "0"))
        case .activerLimiteur:
            return TrameKukirin.texte("+SPLT=1")
        case .vitesseMaximale(let kmh):
            let bornee = min(max(kmh, 6), Self.vitesseLegale)
            return TrameKukirin.texte("+SPDLT=\(bornee)")
        case .deverrouiller:
            return TrameKukirin.texte("+LOCK=0")
        case .luminosite(let niveau):
            return TrameKukirin.texte("+LUMA=M0L\(min(max(niveau, 0), 2))")
        case .retroeclairage(let secondes):
            let valeur = [3, 5, 7].contains(secondes) ? secondes : 5
            return TrameKukirin.texte("+TIM=L\(valeur)")
        case .miseEnVeille(let minutes):
            return TrameKukirin.texte("+STBY=" + String(format: "%02d", min(max(minutes, 1), 10)))
        case .forceDemarrage(let niveau):
            return TrameKukirin.texte("+BSTF=\(min(max(niveau, 0), 5))")
        case .forceFreinage(let niveau):
            return TrameKukirin.texte("+EBKF=\(min(max(niveau, 0), 5))")
        }
    }

    var libelle: String {
        switch self {
        case .identifiant: return "Identifiant"
        case .version: return "Version"
        case .codeAppairage: return "Code d'appairage"
        case .phare(let actif): return actif ? "Phare allumé" : "Phare éteint"
        case .uniteMiles(let actif): return actif ? "Unité : miles" : "Unité : km"
        case .demarrageArret(let actif): return actif ? "Démarrage à l'arrêt activé" : "Démarrage à l'arrêt désactivé"
        case .regulateur(let actif): return actif ? "Régulateur activé" : "Régulateur désactivé"
        case .activerLimiteur: return "Limiteur activé"
        case .vitesseMaximale(let kmh): return "Vitesse max \(min(max(kmh, 6), Self.vitesseLegale)) km/h"
        case .deverrouiller: return "Déverrouillage"
        case .luminosite(let niveau): return "Luminosité \(niveau)"
        case .retroeclairage(let secondes): return "Rétroéclairage \(secondes) s"
        case .miseEnVeille(let minutes): return "Mise en veille \(minutes) min"
        case .forceDemarrage(let niveau): return "Force de démarrage \(niveau)"
        case .forceFreinage(let niveau): return "Force de freinage \(niveau)"
        }
    }
}

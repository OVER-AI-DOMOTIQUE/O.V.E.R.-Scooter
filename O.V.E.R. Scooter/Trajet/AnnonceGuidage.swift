//
//  AnnonceGuidage.swift
//  O.V.E.R. Scooter
//
//  Ce que le guidage veut dire. La voix O.V.E.R. le joue avec ses phrases enregistrées,
//  la voix d'Apple le lit (`texte`) quand aucune phrase enregistrée ne correspond,
//  par exemple une consigne rare ou un rond-point sans numéro de sortie.
//

import Foundation

enum AnnonceGuidage: Equatable {
    case depart(distance: Double, destination: String)
    case nouvelItineraire
    case impossible
    case arrivee
    case bientotArrive(distance: Double)
    /// distance nil : la manœuvre est maintenant
    case manoeuvre(distance: Double?, consigne: String)
    case guidageActive

    /// Phrase complète, pour la voix d'Apple
    var texte: String {
        switch self {
        case .depart(let distance, let destination):
            return "C'est parti. \(Self.distanceParlee(distance)) jusqu'à \(destination)."
        case .nouvelItineraire:
            return "Nouvel itinéraire."
        case .impossible:
            return "Itinéraire impossible à calculer."
        case .arrivee:
            return "Vous êtes arrivé à destination."
        case .bientotArrive(let distance):
            return "Dans \(Self.distanceParlee(distance)), vous serez arrivé."
        case .manoeuvre(nil, let consigne):
            return Self.premiereMajuscule(consigne) + "."
        case .manoeuvre(let distance?, let consigne):
            return "Dans \(Self.distanceParlee(distance)), \(Self.premiereMinuscule(consigne))."
        case .guidageActive:
            return "Guidage vocal activé."
        }
    }

    /// Nom de la phrase enregistrée de la voix O.V.E.R., nil s'il n'y en a pas
    var clipVoixOVER: String? {
        switch self {
        case .depart: return "over_depart"
        case .nouvelItineraire: return "over_nouvel_itineraire"
        case .impossible: return "over_impossible"
        case .arrivee: return "over_arrivee"
        case .guidageActive: return "over_guidage_active"
        case .bientotArrive(let distance):
            return "over_bientot_\(Self.distanceEnregistree(distance))"
        case .manoeuvre(nil, let consigne):
            return ManoeuvreParlee.depuis(consigne).map { "over_proche_\($0.rawValue)" }
        case .manoeuvre(let distance?, let consigne):
            return ManoeuvreParlee.depuis(consigne).map { "over_\(Self.distanceEnregistree(distance))_\($0.rawValue)" }
        }
    }

    /// Les phrases enregistrées existent pour 50, 100, 150 et 200 m
    static func distanceEnregistree(_ metres: Double) -> Int {
        switch metres {
        case ..<75: return 50
        case ..<125: return 100
        case ..<175: return 150
        default: return 200
        }
    }

    /// « 200 mètres », « 1,5 kilomètre », « 3 kilomètres »
    static func distanceParlee(_ metres: Double) -> String {
        let arrondi = metres < 100 ? (metres / 10).rounded() * 10 : (metres / 50).rounded() * 50
        if arrondi < 1000 {
            return "\(Int(max(arrondi, 10))) mètres"
        }
        let km = (metres / 100).rounded() / 10
        let texte = km == km.rounded() ? "\(Int(km))" : String(format: "%.1f", km).replacingOccurrences(of: ".", with: ",")
        return "\(texte) kilomètre" + (km >= 2 ? "s" : "")
    }

    static func premiereMinuscule(_ texte: String) -> String {
        texte.prefix(1).lowercased() + texte.dropFirst()
    }

    static func premiereMajuscule(_ texte: String) -> String {
        texte.prefix(1).uppercased() + texte.dropFirst()
    }
}

/// Manœuvres enregistrées avec la voix O.V.E.R. (la valeur brute est le nom du fichier)
enum ManoeuvreParlee: String, CaseIterable {
    case droite, gauche
    case legerDroite = "leger_droite", legerGauche = "leger_gauche"
    case serrerDroite = "serrer_droite", serrerGauche = "serrer_gauche"
    case toutDroit = "tout_droit", demiTour = "demi_tour"
    case rondPoint1 = "rond_point_1", rondPoint2 = "rond_point_2", rondPoint3 = "rond_point_3"
    case rondPoint4 = "rond_point_4", rondPoint5 = "rond_point_5"

    private static let ordinaux: [String: Int] = [
        "premiere": 1, "1re": 1, "1ere": 1, "1er": 1,
        "deuxieme": 2, "seconde": 2, "2e": 2, "2eme": 2,
        "troisieme": 3, "3e": 3, "3eme": 3,
        "quatrieme": 4, "4e": 4, "4eme": 4,
        "cinquieme": 5, "5e": 5, "5eme": 5,
    ]

    /// Reconnaît la manœuvre dans la consigne de Plans (« Tournez à droite sur la rue… »)
    static func depuis(_ consigne: String) -> ManoeuvreParlee? {
        let texte = consigne
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
            .lowercased()
            .replacingOccurrences(of: "’", with: "'")
        let mots = texte.split { !$0.isLetter && !$0.isNumber }.map(String.init)

        if texte.contains("demi-tour") || texte.contains("demi tour") { return .demiTour }

        if texte.contains("rond-point") || texte.contains("rond point") || texte.contains("giratoire") {
            // sans numéro de sortie, on laisse la voix d'Apple lire la consigne complète
            guard texte.contains("sortie"), let numero = mots.lazy.compactMap({ ordinaux[$0] }).first else { return nil }
            return [.rondPoint1, .rondPoint2, .rondPoint3, .rondPoint4, .rondPoint5][numero - 1]
        }

        // le premier « à droite » ou « à gauche » compte : un nom de rue peut contenir l'autre mot
        guard let indexCote = mots.indices.first(where: { i in
            mots[i] == "a" && i + 1 < mots.count && (mots[i + 1] == "droite" || mots[i + 1] == "gauche")
        }) else {
            let debut = mots.first ?? ""
            if ["continuez", "poursuivez"].contains(debut) || texte.contains("tout droit") { return .toutDroit }
            return nil
        }
        let aDroite = mots[indexCote + 1] == "droite"
        let avant = Set(mots[..<indexCote])
        if avant.contains("legerement") { return aDroite ? .legerDroite : .legerGauche }
        if !avant.isDisjoint(with: ["serrez", "restez", "gardez", "continuez"]) {
            return aDroite ? .serrerDroite : .serrerGauche
        }
        return aDroite ? .droite : .gauche
    }
}

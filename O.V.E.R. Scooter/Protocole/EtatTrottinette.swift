//
//  EtatTrottinette.swift
//  O.V.E.R. Scooter
//
//  Dernières valeurs connues de la trottinette et décodage de la télémétrie.
//

import Foundation

/// nil = valeur pas encore reçue
struct EtatTrottinette {
    var codeModele: String?
    var firmware: String?
    var batterie: Int?          // %
    var batterieStandard: Int?  // % donné par le service Bluetooth standard 180F
    var tension: Double?        // volts
    var tensionRepos: Double?   // volts au repos, lissés : sert au calcul de la batterie (G2)
    var reposMesure = false     // tensionRepos vient bien d'une mesure au repos
    var tramesRepos = 0         // trames d'arrêt complet d'affilée
    var ecartTension = 0.0      // volts mesurés en trop par le contrôleur, appris à la pleine charge
    var ecartLu = false         // écart déjà relu depuis les réglages
    var cellulesEnSerie: Int?   // 13 pour une batterie 48 V
    var chargeEstimee: Double?  // % calculé, non arrondi (G2)
    var energieConsommee = 0.0  // Wh tirés de la batterie depuis la connexion (G2)
    var derniereMesure: Date?   // trame de tension précédente, pour compter l'énergie
    var sansEffortDepuis: Date? // début du repos de la batterie (nil : le moteur tire)
    var effortSauve: Date?      // dernière écriture de l'heure d'effort dans les réglages
    var facteurPuissance = JaugeBatterie.facteurPuissanceInitial  // correction de la puissance annoncée
    var ancreCharge: Double?    // charge au dernier repos complet
    var energieBruteAncre = 0.0 // Wh annoncés par la trottinette depuis ce repos
    var vitesse: Double?        // km/h, échelle à confirmer selon le modèle
    var trajet: Double?         // unité à confirmer (km ou dixièmes)
    var odometre: Double?       // unité à confirmer (km ou dixièmes)
    var vitesseEngagee: Int?    // 1 à 4
    var limiteVitesse: Int?     // km/h, limite de la vitesse engagée (G2)
    var puissance: Int?         // watts (G2, à confirmer)
    var regime: Int?            // tours/minute de la roue motrice (G2)
    var frein: Bool?            // levier de frein serré (G2)
    var moteurActif: Bool?      // le moteur tire (G2)
    // Réglages G2 : la trottinette ne les renvoie pas, l'app garde le dernier réglage envoyé
    var regulateur: Bool?
    var demarrageSansPoussee: Bool?
    var enMiles: Bool?
    var verrouillee: Bool?
    var phare: Bool?
    var defaut: String?         // code erreur du tableau de bord
    var codeAccepte: Bool?
    var derniereReception: Date?
    /// Textes du service 180A : « Fabricant » → « … », « Modèle » → « … »
    var informations: [String: String] = [:]
}

/// Télémétrie des tableaux de bord imoogoo (trames AA … BB)
enum DecodeurImoogoo {
    static func appliquer(_ t: [UInt8], a etat: inout EtatTrottinette) {
        let n = t.count
        guard n >= 4 else { return }

        switch t[1] {
        case 0xF1 where n >= 6:
            // batterie % + vitesse sur un octet
            etat.batterie = borner(t[2])
            etat.vitesse = Double(t[3])

        case 0xA1 where n >= 8:
            // batterie % + vitesse sur deux octets
            etat.batterie = borner(t[3])
            etat.vitesse = Double(Int(t[4]) << 8 | Int(t[5]))
            if n == 11 {
                let vitesseBoite = Int(t[7] & 0x0F)
                if (1...4).contains(vitesseBoite) { etat.vitesseEngagee = vitesseBoite }
            }

        case 0xA2 where n >= 10:
            // trajet (2 octets) + compteur total (3 octets)
            etat.trajet = Double(Int(t[3]) << 8 | Int(t[4]))
            etat.odometre = Double(Int(t[5]) << 16 | Int(t[6]) << 8 | Int(t[7]))

        case 0xA4 where n >= 10:
            // octet 7 : demi-octet bas = antivol, demi-octet haut = phare
            let bas = t[7] & 0x0F
            let haut = t[7] >> 4
            if bas <= 1 { etat.verrouillee = bas == 1 }
            if haut <= 1 { etat.phare = haut == 1 }

        case 0xA5:
            // code défaut en texte
            let texte = String(decoding: t[2..<(n - 2)], as: UTF8.self)
                .replacingOccurrences(of: "\0", with: "")
                .trimmingCharacters(in: .whitespaces)
            etat.defaut = (texte.isEmpty || texte == "0") ? nil : texte

        default:
            break
        }
    }

    /// Réponses texte : identifiant du modèle, version, code d'appairage
    static func appliquerTexte(_ texte: String, a etat: inout EtatTrottinette) {
        if let plage = texte.range(of: "imoogoo-", options: .caseInsensitive) {
            let code = texte[plage.upperBound...].prefix { $0.isLetter || $0.isNumber }
            if !code.isEmpty { etat.codeModele = String(code) }
        } else if texte.uppercased().hasPrefix("CODE_OK") {
            etat.codeAccepte = true
        } else if texte.uppercased().hasPrefix("CODE_NG") {
            etat.codeAccepte = false
        } else if texte.uppercased().hasPrefix("+VER") {
            let reste = texte.dropFirst(4).trimmingCharacters(in: CharacterSet(charactersIn: "=?: "))
            if !reste.isEmpty { etat.firmware = reste }
        }
    }

    private static func borner(_ octet: UInt8) -> Int {
        min(100, Int(octet))
    }
}

/// Tableau de bord des G2 récentes : notifications de 20 octets sur FFF2, sans en-tête AA ni somme de contrôle.
/// Deux trames alternent (premier octet F2 puis 27, environ 3 par seconde en tout).
/// Décodage établi avec la session d'analyse du 11/12/2026 (repères phare, frein, roue, vitesses 1-2-3).
enum DecodeurG2 {
    /// Limite de chaque vitesse engagée sur la version UE : 1 = 15, 2 = 20, 3 = 25 km/h
    static let vitessesEngagees: [Int: Int] = [15: 1, 20: 2, 25: 3]

    /// `nom` : nom Bluetooth de la trottinette, pour connaître la tension de sa batterie
    static func appliquer(_ d: [UInt8], a etat: inout EtatTrottinette, nom: String? = nil) {
        guard d.count == 20 else { return }
        switch d[0] {
        case 0xF2:
            // octet 3 : limite de la vitesse engagée (0F / 14 / 19 = 15 / 20 / 25 km/h) — confirmé
            let limite = Int(d[3])
            if limite > 0 && limite < 100 {
                etat.limiteVitesse = limite
                etat.vitesseEngagee = vitessesEngagees[limite]
            }
            // octet 4 : toujours 80, pleine charge comme après usage — ce n'est pas la batterie (14/12/2026)
            // octets 5-6 : puissance en watts (pic à l'accélération, ~75 W roue en l'air) — probable
            etat.puissance = mot(d, 5)
            // octets 13-14 : régime de la roue en tr/min — confirmé (423 tr/min ↔ 21 km/h)
            etat.regime = mot(d, 13)
            drapeaux(d[17], &etat)
            // octets 7-8 : tension en centièmes de volt — confirmé (54,4 V chargée, 52,7 V après usage)
            // la batterie en % en est déduite, une fois la puissance et le frein connus
            let tension = Double(mot(d, 7)) / 100
            if (30...70).contains(tension) {
                etat.tension = tension
                JaugeBatterie.mettreAJour(&etat, tension: tension, nom: nom)
            }

        case 0x27:
            etat.puissance = mot(d, 6)
            etat.regime = mot(d, 10)
            // octets 12-13 : vitesse en km/h — confirmé (cohérent avec le régime et une roue de 10 pouces)
            let vitesse = mot(d, 12)
            if vitesse < 150 { etat.vitesse = Double(vitesse) }
            drapeaux(d[18], &etat)
            // Les réglages (démarrage sans poussée, régulateur) ne se lisent pas ici sur la G2 2026 :
            // l'octet 2 reste à 0x82 même après avoir désactivé le démarrage sans poussée (test du 11/12/2026).

        default:
            break
        }
    }

    /// Entier 16 bits petit-boutiste
    private static func mot(_ d: [UInt8], _ i: Int) -> Int {
        Int(d[i]) | Int(d[i + 1]) << 8
    }

    /// Octet d'état : 0x40 au repos, bit 3 (0x08) = frein serré, bit 1 (0x02) = moteur qui tire
    private static func drapeaux(_ octet: UInt8, _ etat: inout EtatTrottinette) {
        etat.frein = octet & 0x08 != 0
        etat.moteurActif = octet & 0x02 != 0
    }
}

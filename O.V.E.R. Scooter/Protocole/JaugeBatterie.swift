//
//  JaugeBatterie.swift
//  O.V.E.R. Scooter
//
//  Pourcentage de batterie de la G2.
//  La G2 2026 n'envoie pas de pourcentage fiable : l'octet 4 de la trame F2 reste à 80
//  de la pleine charge jusqu'à la réserve (constaté le 14/12/2026). Deux sources se complètent :
//  - la tension au repos, lue sur la courbe d'une cellule lithium 18650. Elle ne dit la vérité
//    qu'après un long repos : juste après un trajet, surtout par temps froid, elle reste basse
//    de longues minutes (16/12/2026 : 47,3 V à l'arrivée, 7 % affichés, 4 barres sur 12 au guidon) ;
//  - l'énergie tirée de la batterie (puissance × temps), rapportée à la capacité du modèle.
//    La puissance annoncée par la G2 est environ le double de la réalité (18/12/2026 : 292 Wh
//    annoncés pour 19 % de batterie perdus, soit 130 Wh réels) : un facteur la corrige, appris
//    à chaque long repos en comparant l'énergie comptée et la charge réellement perdue.
//  En roulant et juste après, c'est l'énergie qui fait baisser le chiffre ; à chaque arrêt,
//  la tension le garde dans ce qui est physiquement possible ; après un long repos, elle fait foi.
//

import Foundation

enum JaugeBatterie {
    /// Tension d'une cellule au repos (V) → charge (%)
    private static let courbe: [(tension: Double, charge: Double)] = [
        (3.30, 0), (3.60, 5), (3.69, 10), (3.71, 15), (3.73, 20),
        (3.75, 25), (3.77, 30), (3.79, 35), (3.80, 40), (3.82, 45),
        (3.84, 50), (3.85, 55), (3.87, 60), (3.91, 65), (3.95, 70),
        (3.98, 75), (4.02, 80), (4.08, 85), (4.11, 90), (4.15, 95),
        (4.18, 100)
    ]

    /// Au-delà, la batterie a forcément une cellule de plus en série.
    /// Large marge : juste après la charge, la G2 a affiché 55,6 V (4,28 V par cellule)
    /// avec ses 13 cellules ; un seuil trop bas la faisait passer pour une 14 cellules.
    private static let tensionMaxCellule = 4.45
    /// Lissage de la tension au repos : environ 6 s pour suivre un changement
    private static let lissage = 0.1
    /// Écart à franchir avant de changer le chiffre affiché (évite 82 → 83 → 82…)
    private static let hysteresis = 0.75
    /// En dessous, le moteur ne tire pas sur la batterie
    private static let puissanceRepos = 20
    /// Tension de fin de charge d'une cellule (chargeur G2 : 54,6 V pour 13 cellules)
    private static let tensionChargeCellule = 4.2
    /// Écart de mesure maximal admis pour l'étalonnage
    private static let ecartMax = 1.5
    /// Tension nominale d'une cellule (48 V = 13 × 3,7 V)
    private static let tensionNominaleCellule = 3.7
    /// Part de l'énergie nominale disponible entre 100 % et 0 % de la courbe
    private static let partUtilisable = 0.9
    /// Après un effort, une cellule remonte au plus de tant (V) en se reposant.
    /// Jusqu'à 0,36 V juste après un trajet rapide (18/12/2026 : 47,6 V à l'arrivée pour une
    /// batterie à environ 68 %), d'où la marge
    private static let remonteeMax = 0.45
    /// Sans tirer sur la batterie pendant ce temps, sa tension est redevenue celle du repos
    static let reposComplet: TimeInterval = 20 * 60
    /// Trou de réception au-delà duquel on ne compte pas l'énergie (s)
    private static let intervalleMax: TimeInterval = 5
    /// Écriture de l'heure du dernier effort, au plus toutes les … (s)
    private static let rythmeSauvegarde: TimeInterval = 15
    /// Correction de la puissance annoncée, avant tout apprentissage : 18/12/2026, 100 % → 81 %
    /// (tension après 8 h de repos) pour 292 Wh annoncés, soit 0,19 × 675 / 292
    static let facteurPuissanceInitial = 0.45
    /// Facteurs admis : en dehors, la mesure est faussée (charge entre deux repos…)
    private static let facteurMin = 0.2
    private static let facteurMax = 2.0
    /// Pour apprendre, entre deux repos complets : assez d'énergie comptée et de charge perdue
    private static let energieMinApprentissage = 40.0
    private static let baisseMinApprentissage = 8.0

    /// Où l'écart, l'heure du dernier effort et la dernière charge sont gardés d'une connexion
    /// à l'autre (remplaçable pour les essais)
    static var reglages: UserDefaults = .standard
    /// Heure courante (remplaçable pour les essais)
    static var maintenant: () -> Date = { Date() }

    /// Trames d'arrêt complet d'affilée avant de lire la tension (quelques secondes)
    private static let tramesAvantRepos = 8

    /// Cellules en série d'après le modèle (fiches constructeur)
    static func cellules(nom: String?) -> Int {
        let nom = (nom ?? "").uppercased()
        if nom.contains("G4") { return 16 }     // 60 V, chargeur 67,2 V
        if nom.contains("G3") { return 14 }     // 52 V, chargeur 58,8 V
        if nom.contains("MASTER") { return 14 } // G2 Master : 52 V
        return 13                               // G2 : 48 V, chargeur 54,6 V
    }

    /// Capacité de la batterie (Ah) d'après le modèle (fiches constructeur)
    static func capacite(nom: String?) -> Double {
        let nom = (nom ?? "").uppercased()
        if nom.contains("G4") { return 20 }                       // 60 V 20 Ah
        if nom.contains("G3") { return nom.contains("PRO") ? 23.4 : 18 }
        if nom.contains("MASTER") { return 20.8 }                 // G2 Master : 52 V 20,8 Ah
        if nom.contains("ULTRA") { return 18 }                    // G2 Ultra : 48 V 18 Ah
        return 15.6                                               // G2 2026 : 48 V 15,6 Ah
    }

    /// Énergie disponible de la pleine charge à vide (Wh) : environ 675 Wh pour la G2
    static func energieUtile(nom: String?, cellules: Int) -> Double {
        Double(cellules) * tensionNominaleCellule * capacite(nom: nom) * partUtilisable
    }

    /// Charge (%) pour une tension de cellule au repos
    static func charge(tensionCellule v: Double) -> Double {
        guard let premier = courbe.first, let dernier = courbe.last else { return 0 }
        if v <= premier.tension { return 0 }
        if v >= dernier.tension { return 100 }
        for (bas, haut) in zip(courbe, courbe.dropFirst()) where v <= haut.tension {
            let part = (v - bas.tension) / (haut.tension - bas.tension)
            return bas.charge + part * (haut.charge - bas.charge)
        }
        return 100
    }

    private static func cleEcart(_ nom: String?) -> String { "jaugeEcart_" + (nom ?? "trottinette") }
    private static func cleEffort(_ nom: String?) -> String { "jaugeEffort_" + (nom ?? "trottinette") }
    private static func cleCharge(_ nom: String?) -> String { "jaugeCharge_" + (nom ?? "trottinette") }
    private static func cleFacteur(_ nom: String?) -> String { "jaugeFacteur_" + (nom ?? "trottinette") }
    private static func cleAncre(_ nom: String?) -> String { "jaugeAncre_" + (nom ?? "trottinette") }
    private static func cleEnergieAncre(_ nom: String?) -> String { "jaugeEnergieAncre_" + (nom ?? "trottinette") }

    /// Facteur de correction de la puissance appris pour cette trottinette
    static func facteurPuissance(nom: String?) -> Double {
        reglages.object(forKey: cleFacteur(nom)) as? Double ?? facteurPuissanceInitial
    }

    /// À appeler à chaque tension reçue, après la puissance et les drapeaux de la même trame
    static func mettreAJour(_ etat: inout EtatTrottinette, tension: Double, nom: String?) {
        let maintenant = Self.maintenant()

        if !etat.ecartLu {
            etat.ecartLu = true
            etat.ecartTension = reglages.double(forKey: cleEcart(nom))
            etat.facteurPuissance = facteurPuissance(nom: nom)
            etat.ancreCharge = reglages.object(forKey: cleAncre(nom)) as? Double
            etat.energieBruteAncre = reglages.double(forKey: cleEnergieAncre(nom))
            // dernier effort connu : si la trottinette roulait il y a peu (coupure Bluetooth,
            // trottinette rallumée à l'arrivée), sa tension est encore basse : on reprend la
            // dernière charge calculée plutôt que de la croire
            if let effort = reglages.object(forKey: cleEffort(nom)) as? Double {
                let date = Date(timeIntervalSince1970: effort)
                etat.sansEffortDepuis = date
                if maintenant.timeIntervalSince(date) < reposComplet,
                   let charge = reglages.object(forKey: cleCharge(nom)) as? Double {
                    etat.chargeEstimee = charge
                }
            } else {
                etat.sansEffortDepuis = .distantPast   // jamais vue rouler : reposée
            }
        }

        // nombre de cellules : celui du modèle, jamais moins que ce que la tension impose
        var cellules = etat.cellulesEnSerie ?? Self.cellules(nom: nom)
        while tension > Double(cellules) * tensionMaxCellule { cellules += 1 }
        etat.cellulesEnSerie = cellules

        // énergie tirée depuis la trame précédente
        let puissance = etat.puissance ?? 0
        if let precedente = etat.derniereMesure {
            let intervalle = maintenant.timeIntervalSince(precedente)
            if intervalle > 0, intervalle <= intervalleMax, puissance > 0 {
                let annonces = Double(puissance) * intervalle / 3600
                etat.energieBruteAncre += annonces
                let wattheures = annonces * etat.facteurPuissance
                etat.energieConsommee += wattheures
                if let charge = etat.chargeEstimee {
                    etat.chargeEstimee = charge - wattheures / energieUtile(nom: nom, cellules: cellules) * 100
                }
            }
        }
        etat.derniereMesure = maintenant

        // depuis quand la batterie se repose-t-elle ? (gardé pour la prochaine connexion)
        if puissance > puissanceRepos {
            etat.sansEffortDepuis = nil
            if etat.effortSauve.map({ maintenant.timeIntervalSince($0) >= rythmeSauvegarde }) ?? true {
                reglages.set(maintenant.timeIntervalSince1970, forKey: cleEffort(nom))
                reglages.set(etat.energieBruteAncre, forKey: cleEnergieAncre(nom))
                etat.effortSauve = maintenant
            }
        } else if etat.sansEffortDepuis == nil {
            etat.sansEffortDepuis = maintenant
            reglages.set(maintenant.timeIntervalSince1970, forKey: cleEffort(nom))
            reglages.set(etat.energieBruteAncre, forKey: cleEnergieAncre(nom))
            etat.effortSauve = maintenant
        }

        // en roulant, la tension baisse sous l'effort et remonte au freinage :
        // on ne la lit qu'à l'arrêt complet, tenu quelques secondes
        let arret = (etat.vitesse ?? 0) < 1
            && puissance <= puissanceRepos
            && etat.moteurActif != true
            && etat.frein != true
        etat.tramesRepos = arret ? etat.tramesRepos + 1 : 0
        let auRepos = etat.tramesRepos >= tramesAvantRepos
        // chaque arrêt repart de sa propre tension : celle de l'arrêt précédent date d'avant le trajet
        let debutArret = etat.tramesRepos == tramesAvantRepos

        if let lissee = etat.tensionRepos, etat.reposMesure, !debutArret {
            if auRepos { etat.tensionRepos = lissee + lissage * (tension - lissee) }
        } else if etat.tensionRepos == nil || auRepos {
            // première mesure : affichée tout de suite, remplacée par la première mesure à l'arrêt
            etat.tensionRepos = tension
            etat.reposMesure = auRepos
        }
        guard let repos = etat.tensionRepos else { return }
        let mesureArret = etat.reposMesure && auRepos

        // étalonnage : une batterie ne dépasse jamais la tension de son chargeur.
        // Si la mesure à l'arrêt la dépasse, c'est le contrôleur qui mesure trop haut
        // (une G2 a affiché 55,6 V pour un chargeur de 54,6 V) : on retient l'écart
        if mesureArret {
            let exces = repos - Double(cellules) * tensionChargeCellule
            if exces > etat.ecartTension + 0.05 {
                etat.ecartTension = min(exces, ecartMax)
                reglages.set(etat.ecartTension, forKey: cleEcart(nom))
            }
        }

        let tensionCellule = (repos - etat.ecartTension) / Double(cellules)
        var estimee = etat.chargeEstimee ?? charge(tensionCellule: tensionCellule)
        if mesureArret {
            let auPlusBas = charge(tensionCellule: tensionCellule)
            let reposeeDepuis = etat.sansEffortDepuis.map { maintenant.timeIntervalSince($0) } ?? 0
            if reposeeDepuis >= reposComplet {
                // longtemps sans effort : la tension est celle du repos, elle fait foi
                estimee = auPlusBas
                apprendre(&etat, chargeAuRepos: auPlusBas, cellules: cellules, nom: nom)
            } else {
                // juste après un effort, la tension n'a pas fini de remonter : la vraie charge
                // est au moins celle qu'elle indique, au plus celle d'une remontée complète
                let auPlusHaut = charge(tensionCellule: tensionCellule + remonteeMax)
                estimee = min(max(estimee, auPlusBas), auPlusHaut)
            }
        }
        estimee = min(max(estimee, 0), 100)
        etat.chargeEstimee = estimee

        if let affichee = etat.batterie, abs(estimee - Double(affichee)) < hysteresis { return }
        etat.batterie = Int(estimee.rounded())
        reglages.set(estimee, forKey: cleCharge(nom))
    }

    /// Repos complet : compare la charge perdue depuis le repos complet précédent à l'énergie
    /// comptée entre les deux, corrige le facteur, puis repart de cette charge
    private static func apprendre(_ etat: inout EtatTrottinette, chargeAuRepos: Double, cellules: Int, nom: String?) {
        if let ancre = etat.ancreCharge,
           etat.energieBruteAncre >= energieMinApprentissage,
           ancre - chargeAuRepos >= baisseMinApprentissage {
            let perdus = (ancre - chargeAuRepos) / 100 * energieUtile(nom: nom, cellules: cellules)
            let mesure = perdus / etat.energieBruteAncre
            if (facteurMin...facteurMax).contains(mesure) {
                // premier apprentissage : la mesure remplace le point de départ ; ensuite, moyenne
                let dejaAppris = reglages.object(forKey: cleFacteur(nom)) != nil
                etat.facteurPuissance = dejaAppris ? (etat.facteurPuissance + mesure) / 2 : mesure
                reglages.set(etat.facteurPuissance, forKey: cleFacteur(nom))
            }
        }
        // nouvelle référence (écrite seulement si elle bouge, le repos dure des centaines de trames)
        let ancienneAncre = etat.ancreCharge
        etat.ancreCharge = chargeAuRepos
        if ancienneAncre.map({ abs($0 - chargeAuRepos) >= 0.5 }) ?? true || etat.energieBruteAncre > 0 {
            etat.energieBruteAncre = 0
            reglages.set(chargeAuRepos, forKey: cleAncre(nom))
            reglages.set(0.0, forKey: cleEnergieAncre(nom))
        }
    }
}

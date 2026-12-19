//
//  DemandeAvis.swift
//  O.V.E.R. Scooter
//
//  Propose de noter l'app sur l'App Store, après quelques vrais trajets.
//  Jamais en roulant : seulement une fois le trajet terminé, trottinette à l'arrêt.
//  Une seule demande par version de l'app ; iOS décide ensuite s'il l'affiche
//  (trois fois par an au maximum), et rien n'est envoyé ailleurs que chez Apple.
//

import Foundation

@MainActor
enum DemandeAvis {
    /// Trajets terminés avant la première demande
    static let trajetsAvantDemande = 3
    /// En dessous de cette vitesse, la connexion ne compte pas comme un trajet
    static let vitesseTrajet = 10.0
    /// Trottinette disparue depuis ce délai sans revenir : le trajet est terminé
    static let delaiFinTrajet: Duration = .seconds(30)

    private static let cleTrajets = "avisTrajetsTermines"
    private static let cleVersion = "avisVersionDemandee"

    /// La trottinette a vraiment roulé depuis la fin du dernier trajet
    private(set) static var trajetEnCours = false

    /// À appeler à chaque nouvelle vitesse reçue
    static func suivreVitesse(_ vitesse: Double?) {
        if let vitesse, vitesse >= vitesseTrajet { trajetEnCours = true }
    }

    /// À appeler quand la trottinette est partie depuis `delaiFinTrajet`.
    /// Renvoie vrai s'il faut proposer de noter l'app maintenant.
    static func finDeTrajet(vitesseFinale: Double?, reglages: UserDefaults = .standard) -> Bool {
        guard trajetEnCours else { return false }
        trajetEnCours = false
        let trajets = reglages.integer(forKey: cleTrajets) + 1
        reglages.set(trajets, forKey: cleTrajets)

        // trottinette perdue en pleine course : on compte le trajet mais on ne dérange pas
        guard (vitesseFinale ?? 0) < 1, trajets >= trajetsAvantDemande else { return false }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        guard reglages.string(forKey: cleVersion) != version else { return false }
        reglages.set(version, forKey: cleVersion)
        return true
    }
}

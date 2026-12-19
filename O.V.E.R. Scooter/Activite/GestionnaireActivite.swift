//
//  GestionnaireActivite.swift
//  O.V.E.R. Scooter
//
//  Dynamic Island et écran verrouillé : suit la trottinette connectée,
//  y compris quand l'app passe en arrière-plan (Bluetooth en arrière-plan).
//  Elle disparaît quand la trottinette se déconnecte ou quand l'app est quittée.
//

import ActivityKit
import Foundation
import Observation
import UIKit

@MainActor
final class GestionnaireActivite {
    static let partage = GestionnaireActivite()

    private typealias Contenu = ActiviteTrottinette.ContentState

    private weak var ble: GestionnaireBLE?
    private var activite: Activity<ActiviteTrottinette>?
    private var dernierEnvoi: Contenu?
    private var dateDernierEnvoi = Date.distantPast
    private var enAttente: Contenu?
    private var envoiPrevu: Task<Void, Never>?
    /// Fin programmée après une perte de connexion
    private var finPrevue: Task<Void, Never>?
    /// Garde l'app éveillée le temps d'attendre la reconnexion, même en arrière-plan
    private var tacheFond: UIBackgroundTaskIdentifier = .invalid

    /// Au plus une mise à jour par seconde
    private let intervalle: TimeInterval = 1
    /// Valeurs inchangées : on renouvelle quand même toutes les 10 s
    private let renouvellement: TimeInterval = 10
    /// Sans nouvelle de l'app pendant 30 s, l'activité s'affiche « hors ligne »
    private let dureeValidite: TimeInterval = 30
    /// Connexion perdue : « Reconnexion… » pendant 15 s, puis l'activité disparaît
    private let delaiReconnexion: TimeInterval = 15

    private init() {}

    /// À appeler une fois, au lancement de l'app
    func suivre(_ ble: GestionnaireBLE) {
        guard self.ble == nil else { return }
        self.ble = ble
        // une activité restée d'une session précédente ne reflète plus rien
        for ancienne in Activity<ActiviteTrottinette>.activities {
            Task { await ancienne.end(nil, dismissalPolicy: .immediate) }
        }
        // app quittée (balayée dans le sélecteur d'apps) : on retire l'activité avant la fermeture
        _ = NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification,
                                                   object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                GestionnaireActivite.partage.toutTerminerAvantFermeture()
            }
        }
        observer()
    }

    /// Relit l'état à chaque changement de la connexion ou de la télémétrie
    private func observer() {
        guard let ble else { return }
        let (connexion, etat, nom) = withObservationTracking {
            (ble.connexion, ble.etat, ble.nomAppareil)
        } onChange: {
            Task { @MainActor in GestionnaireActivite.partage.observer() }
        }
        appliquer(connexion: connexion, etat: etat, nom: nom)
    }

    private func appliquer(connexion: EtatConnexion, etat: EtatTrottinette, nom: String?) {
        switch connexion {
        case .deconnecte:
            terminer()
        case .connecte:
            connexionRetrouvee()
            let contenu = Self.contenu(etat, connectee: true)
            if activite == nil {
                demarrer(nom: nom ?? "Trottinette", contenu: contenu)
            } else {
                planifier(contenu)
            }
        case .connexion, .decouverte, .reconnexion:
            if activite != nil {
                planifier(Self.contenu(etat, connectee: false))
                connexionPerdue()
            }
        }
    }

    private static func contenu(_ etat: EtatTrottinette, connectee: Bool) -> Contenu {
        Contenu(vitesse: Int((etat.vitesse ?? 0).rounded()),
                batterie: etat.batterie ?? etat.batterieStandard,
                vitesseEngagee: etat.vitesseEngagee,
                limite: etat.limiteVitesse,
                phare: etat.phare == true,
                regulateur: etat.regulateur == true,
                connectee: connectee)
    }

    private func demarrer(nom: String, contenu: Contenu) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            activite = try Activity.request(
                attributes: ActiviteTrottinette(nomTrottinette: nom),
                content: ActivityContent(state: contenu, staleDate: .now.addingTimeInterval(dureeValidite)),
                pushType: nil)
            dernierEnvoi = contenu
            dateDernierEnvoi = .now
        } catch {
            // refusée (app en arrière-plan, activités désactivées…) : nouvel essai à la prochaine connexion
        }
    }

    private func planifier(_ contenu: Contenu) {
        guard activite != nil else { return }
        enAttente = contenu
        guard envoiPrevu == nil else { return }
        let attente = max(0, intervalle - Date.now.timeIntervalSince(dateDernierEnvoi))
        envoiPrevu = Task { [weak self] in
            if attente > 0 { try? await Task.sleep(for: .seconds(attente)) }
            await self?.envoyer()
        }
    }

    private func envoyer() async {
        envoiPrevu = nil
        guard let activite, let contenu = enAttente else { return }
        enAttente = nil
        if contenu == dernierEnvoi, Date.now.timeIntervalSince(dateDernierEnvoi) < renouvellement {
            return
        }
        dernierEnvoi = contenu
        dateDernierEnvoi = .now
        await activite.update(ActivityContent(state: contenu,
                                              staleDate: .now.addingTimeInterval(dureeValidite)))
    }

    // MARK: - Perte de connexion et fermeture

    /// La trottinette ne répond plus : on attend un peu (coupure brève en roulant), puis on retire l'activité
    private func connexionPerdue() {
        guard finPrevue == nil else { return }
        if tacheFond == .invalid {
            tacheFond = UIApplication.shared.beginBackgroundTask(withName: "Fin de l'activité") {
                MainActor.assumeIsolated {
                    GestionnaireActivite.partage.terminer()
                    GestionnaireActivite.partage.finirTacheFond()
                }
            }
        }
        let delai = delaiReconnexion
        finPrevue = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delai))
            guard !Task.isCancelled else { return }
            self?.terminer()
        }
    }

    private func connexionRetrouvee() {
        finPrevue?.cancel()
        finPrevue = nil
        finirTacheFond()
    }

    private func finirTacheFond() {
        guard tacheFond != .invalid else { return }
        UIApplication.shared.endBackgroundTask(tacheFond)
        tacheFond = .invalid
    }

    private func terminer() {
        finPrevue?.cancel()
        finPrevue = nil
        envoiPrevu?.cancel()
        envoiPrevu = nil
        enAttente = nil
        dernierEnvoi = nil
        guard let activite else {
            finirTacheFond()
            return
        }
        self.activite = nil
        Task {
            await activite.end(nil, dismissalPolicy: .immediate)
            self.finirTacheFond()
        }
    }

    /// Appelé quand l'app est quittée : il ne reste qu'un instant, on attend la fin des activités (2 s au plus)
    private func toutTerminerAvantFermeture() {
        activite = nil
        let attente = DispatchSemaphore(value: 0)
        Task.detached {
            for activite in Activity<ActiviteTrottinette>.activities {
                await activite.end(nil, dismissalPolicy: .immediate)
            }
            attente.signal()
        }
        _ = attente.wait(timeout: .now() + 2)
    }
}

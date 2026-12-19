//
//  GestionnaireLocalisation.swift
//  O.V.E.R. Scooter
//
//  Position de l'iPhone pour la carte et le guidage de l'onglet Trajet.
//

import CoreLocation
import Foundation
import Observation

@Observable
final class GestionnaireLocalisation: NSObject {
    private(set) var autorisation: CLAuthorizationStatus = .notDetermined
    private(set) var position: CLLocation?

    var refusee: Bool {
        autorisation == .denied || autorisation == .restricted
    }

    /// Chaque nouvelle position, même écran verrouillé (enregistrement des trajets)
    @ObservationIgnored var surNouvellePosition: ((CLLocation) -> Void)?

    @ObservationIgnored private let gestionnaire = CLLocationManager()
    @ObservationIgnored private var actif = false

    override init() {
        super.init()
        gestionnaire.delegate = self
        gestionnaire.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        gestionnaire.activityType = .otherNavigation
        gestionnaire.distanceFilter = 3
        autorisation = gestionnaire.authorizationStatus
    }

    func demarrer() {
        actif = true
        switch gestionnaire.authorizationStatus {
        case .notDetermined:
            gestionnaire.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            gestionnaire.startUpdatingLocation()
        default:
            break
        }
    }

    func arreter() {
        actif = false
        gestionnaire.stopUpdatingLocation()
    }

    /// Pendant un enregistrement : le GPS continue écran verrouillé, avec l'indicateur bleu d'iOS
    func suivreEnArrierePlan(_ oui: Bool) {
        gestionnaire.allowsBackgroundLocationUpdates = oui
        gestionnaire.showsBackgroundLocationIndicator = oui
        gestionnaire.pausesLocationUpdatesAutomatically = !oui
    }

    private func surAutorisation(_ statut: CLAuthorizationStatus) {
        autorisation = statut
        if actif && (statut == .authorizedWhenInUse || statut == .authorizedAlways) {
            gestionnaire.startUpdatingLocation()
        }
    }

    private func surPositions(_ nouvelles: [CLLocation]) {
        // en arrière-plan, iOS peut livrer plusieurs positions d'un coup
        for nouvelle in nouvelles { surNouvellePosition?(nouvelle) }
        if let derniere = nouvelles.last { position = derniere }
    }
}

// Les rappels arrivent sur la file principale (gestionnaire créé sur le MainActor)
extension GestionnaireLocalisation: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let statut = manager.authorizationStatus
        MainActor.assumeIsolated { self.surAutorisation(statut) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard !locations.isEmpty else { return }
        MainActor.assumeIsolated { self.surPositions(locations) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // perte momentanée du signal : on garde la dernière position connue
    }
}

//
//  RechercheEnDirect.swift
//  O.V.E.R. Scooter
//
//  Suggestions pendant la saisie, comme un GPS classique : chaque lettre tapée
//  met à jour la liste (adresses, lieux, commerces), autour de la position actuelle.
//  Tout passe par Plans d'Apple, rien n'est envoyé ailleurs.
//

import CoreLocation
import Foundation
import MapKit
import Observation

@Observable
final class RechercheEnDirect: NSObject {
    private(set) var suggestions: [MKLocalSearchCompletion] = []
    private(set) var enCours = false

    @ObservationIgnored private let completeur = MKLocalSearchCompleter()

    override init() {
        super.init()
        completeur.delegate = self
        completeur.resultTypes = [.address, .pointOfInterest, .query]
    }

    /// Les suggestions proches passent en premier
    func centrer(sur position: CLLocation?) {
        guard let position else { return }
        completeur.region = MKCoordinateRegion(center: position.coordinate,
                                               latitudinalMeters: 30_000,
                                               longitudinalMeters: 30_000)
    }

    /// À chaque lettre tapée
    func taper(_ texte: String) {
        let propre = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        if propre.isEmpty {
            completeur.cancel()
            suggestions = []
            enCours = false
        } else {
            enCours = true
            completeur.queryFragment = propre
        }
    }

    /// Lieux correspondant à une suggestion : un seul pour une adresse, plusieurs pour « boulangerie »
    func lieux(pour suggestion: MKLocalSearchCompletion) async -> [MKMapItem] {
        let requete = MKLocalSearch.Request(completion: suggestion)
        requete.region = completeur.region
        return (try? await MKLocalSearch(request: requete).start().mapItems) ?? []
    }
}

extension RechercheEnDirect: MKLocalSearchCompleterDelegate {
    // Plans rappelle sur le fil principal, là où vit l'objet
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated {
            suggestions = completer.results
            enCours = false
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated {
            suggestions = []
            enCours = false
        }
    }
}

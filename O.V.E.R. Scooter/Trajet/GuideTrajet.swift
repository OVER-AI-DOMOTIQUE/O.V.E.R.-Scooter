//
//  GuideTrajet.swift
//  O.V.E.R. Scooter
//
//  Recherche de destination (Plans d'Apple), calcul de l'itinéraire, suivi des étapes
//  et recalcul automatique quand on s'écarte du tracé.
//

import CoreLocation
import Foundation
import MapKit
import Observation

@Observable
final class GuideTrajet {
    private(set) var resultats: [MKMapItem] = []
    private(set) var rechercheEnCours = false
    private(set) var calculEnCours = false
    private(set) var destination: MKMapItem?
    private(set) var itineraire: MKRoute?
    /// « vélo » ou « piéton » selon ce que Plans a pu calculer
    private(set) var modeTransport = ""
    /// Étape en cours de parcours
    private(set) var indexEtape = 0
    private(set) var distanceProchaineManoeuvre: CLLocationDistance = 0
    private(set) var distanceRestante: CLLocationDistance = 0
    private(set) var arrive = false
    private(set) var message: String?

    /// Annonces à dire à voix haute (branché sur le guide vocal par la vue)
    @ObservationIgnored var surAnnonce: ((AnnonceGuidage) -> Void)?

    @ObservationIgnored private var coordonneesEtapes: [[CLLocationCoordinate2D]] = []
    @ObservationIgnored private var derniereDemandeRecalcul = Date.distantPast
    @ObservationIgnored private var annoncesFaites: Set<String> = []

    /// Vitesse moyenne retenue pour estimer la durée (trottinette bridée à 25 km/h)
    static let vitesseMoyenne: Double = 18

    var enNavigation: Bool { itineraire != nil }

    /// Durée restante estimée à la vitesse moyenne d'une trottinette
    var dureeRestante: TimeInterval {
        distanceRestante / (Self.vitesseMoyenne / 3.6)
    }

    /// Consigne de la prochaine manœuvre (au bout de l'étape en cours)
    var prochaineConsigne: String {
        guard let route = itineraire else { return "" }
        if arrive { return "Vous êtes arrivé" }
        let suivante = indexEtape + 1
        if suivante < route.steps.count {
            let texte = route.steps[suivante].instructions
            return texte.isEmpty ? "Continuez" : texte
        }
        return "Arrivée : \(destination?.name ?? "destination")"
    }

    // MARK: - Recherche

    func rechercher(_ texte: String, autour position: CLLocation?) async {
        let propre = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !propre.isEmpty else { return }
        let requete = MKLocalSearch.Request()
        requete.naturalLanguageQuery = propre
        if let position {
            requete.region = MKCoordinateRegion(center: position.coordinate,
                                                latitudinalMeters: 30_000,
                                                longitudinalMeters: 30_000)
        }
        rechercheEnCours = true
        defer { rechercheEnCours = false }
        do {
            resultats = try await MKLocalSearch(request: requete).start().mapItems
            message = resultats.isEmpty ? "Aucun résultat" : nil
        } catch {
            resultats = []
            message = "Aucun résultat"
        }
    }

    /// Plusieurs lieux pour une même suggestion (ex. « boulangerie ») : on les propose au choix
    func proposer(_ lieux: [MKMapItem]) {
        resultats = lieux
        message = lieux.isEmpty ? "Aucun résultat" : nil
    }

    /// L'utilisateur retape : on revient aux suggestions
    func effacerResultats() {
        resultats = []
        message = nil
    }

    // MARK: - Itinéraire

    /// Itinéraire vélo si Plans le propose, sinon piéton (jamais voiture : pas d'autoroute pour une trottinette)
    func calculer(vers lieu: MKMapItem, recalcul: Bool = false) async {
        destination = lieu
        calculEnCours = true
        defer { calculEnCours = false }
        message = nil
        let modes: [(MKDirectionsTransportType, String)] = [(.cycling, "vélo"), (.walking, "piéton")]
        for (type, nom) in modes {
            let requete = MKDirections.Request()
            requete.source = MKMapItem.forCurrentLocation()
            requete.destination = lieu
            requete.transportType = type
            if let route = try? await MKDirections(request: requete).calculate().routes.first {
                installer(route, mode: nom, recalcul: recalcul)
                return
            }
        }
        message = "Itinéraire impossible à calculer"
        if !recalcul { surAnnonce?(.impossible) }
    }

    func arreter() {
        itineraire = nil
        destination = nil
        coordonneesEtapes = []
        indexEtape = 0
        arrive = false
        message = nil
    }

    private func installer(_ route: MKRoute, mode: String, recalcul: Bool) {
        itineraire = route
        modeTransport = mode
        coordonneesEtapes = route.steps.map { $0.polyline.coordonnees }
        indexEtape = 0
        arrive = false
        annoncesFaites = []
        distanceRestante = route.distance
        distanceProchaineManoeuvre = route.steps.first?.distance ?? 0
        if recalcul {
            surAnnonce?(.nouvelItineraire)
        } else {
            surAnnonce?(.depart(distance: route.distance, destination: destination?.name ?? "la destination"))
        }
    }

    // MARK: - Suivi

    /// À chaque nouvelle position : étapes, distances, arrivée, recalcul si on s'écarte
    func mettreAJour(position: CLLocation) {
        guard let route = itineraire, !coordonneesEtapes.isEmpty else { return }
        let etapes = route.steps

        // étape suivante dès qu'on arrive à 20 m de la fin de l'étape en cours
        while indexEtape < etapes.count - 1,
              let fin = coordonneesEtapes[indexEtape].last,
              position.distance(from: CLLocation(latitude: fin.latitude, longitude: fin.longitude)) < 20 {
            indexEtape += 1
        }

        if let fin = coordonneesEtapes[indexEtape].last {
            distanceProchaineManoeuvre = position.distance(from: CLLocation(latitude: fin.latitude, longitude: fin.longitude))
        }
        let suite = etapes.indices.filter { $0 > indexEtape }.reduce(0.0) { $0 + etapes[$1].distance }
        distanceRestante = distanceProchaineManoeuvre + suite

        if indexEtape == etapes.count - 1 && distanceProchaineManoeuvre < 25 {
            arrive = true
        }
        annoncerSiBesoin()

        // plus de 50 m du tracé : nouvel itinéraire (au plus toutes les 20 secondes)
        if !arrive,
           ecart(position.coordinate) > 50,
           Date.now.timeIntervalSince(derniereDemandeRecalcul) > 20,
           let destination {
            derniereDemandeRecalcul = .now
            Task { await self.calculer(vers: destination, recalcul: true) }
        }
    }

    // MARK: - Annonces vocales

    /// Une annonce à 250 m de la manœuvre, une autre à 40 m, puis l'arrivée
    private func annoncerSiBesoin() {
        guard let route = itineraire else { return }
        if arrive {
            if annoncesFaites.insert("arrivee").inserted {
                surAnnonce?(.arrivee)
            }
            return
        }
        let suivante = indexEtape + 1
        let distance = distanceProchaineManoeuvre

        // dernière étape : on prévient seulement de l'arrivée prochaine
        guard suivante < route.steps.count else {
            if distance <= 250, annoncesFaites.insert("\(indexEtape)-loin").inserted {
                surAnnonce?(.bientotArrive(distance: distance))
            }
            return
        }

        let instruction = route.steps[suivante].instructions
        let consigne = instruction.isEmpty ? "continuez" : instruction
        if distance <= 40 {
            annoncesFaites.insert("\(indexEtape)-loin")
            if annoncesFaites.insert("\(indexEtape)-proche").inserted {
                surAnnonce?(.manoeuvre(distance: nil, consigne: consigne))
            }
        } else if distance <= 250, annoncesFaites.insert("\(indexEtape)-loin").inserted {
            surAnnonce?(.manoeuvre(distance: distance, consigne: consigne))
        }
    }

    /// Distance au tracé de l'étape en cours et de la suivante
    private func ecart(_ point: CLLocationCoordinate2D) -> CLLocationDistance {
        let derniere = min(indexEtape + 1, coordonneesEtapes.count - 1)
        var minimum = CLLocationDistance.greatestFiniteMagnitude
        for i in indexEtape...derniere {
            let coords = coordonneesEtapes[i]
            if coords.count == 1 {
                minimum = min(minimum, MKMapPoint(point).distance(to: MKMapPoint(coords[0])))
            }
            for j in coords.indices.dropLast() {
                minimum = min(minimum, Self.distance(point, aSegment: coords[j], coords[j + 1]))
            }
        }
        return minimum
    }

    /// Distance d'un point à un segment, en mètres (projection plane MapKit)
    private static func distance(_ p: CLLocationCoordinate2D,
                                 aSegment a: CLLocationCoordinate2D,
                                 _ b: CLLocationCoordinate2D) -> CLLocationDistance {
        let pp = MKMapPoint(p), pa = MKMapPoint(a), pb = MKMapPoint(b)
        let dx = pb.x - pa.x, dy = pb.y - pa.y
        let longueur2 = dx * dx + dy * dy
        var t = longueur2 > 0 ? ((pp.x - pa.x) * dx + (pp.y - pa.y) * dy) / longueur2 : 0
        t = min(max(t, 0), 1)
        return pp.distance(to: MKMapPoint(x: pa.x + t * dx, y: pa.y + t * dy))
    }
}

extension MKPolyline {
    /// Coordonnées des points du tracé
    var coordonnees: [CLLocationCoordinate2D] {
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: pointCount)
        getCoordinates(&coords, range: NSRange(location: 0, length: pointCount))
        return coords
    }
}

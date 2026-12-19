//
//  TrajetEnregistre.swift
//  O.V.E.R. Scooter
//
//  Trajets enregistrés : calcul des statistiques à partir du GPS, et carnet rangé sur l'iPhone.
//  Rien ne quitte le téléphone ; supprimer l'app supprime les trajets.
//

import Foundation
import Observation

// MARK: - Point du tracé

struct PointTrajet: Codable, Equatable, Sendable {
    var latitude: Double
    var longitude: Double
    var date: Date
    /// km/h : vitesse de la trottinette si elle est connectée, sinon celle du GPS
    var vitesse: Double?

    // noms courts : un trajet d'une heure tient en quelques centaines de Ko
    enum CodingKeys: String, CodingKey {
        case latitude = "a", longitude = "o", date = "t", vitesse = "v"
    }

    /// Distance en mètres (formule de haversine, largement assez précise à cette échelle)
    func distance(jusqua autre: PointTrajet) -> Double {
        let rayonTerre = 6_371_000.0
        let lat1 = latitude * .pi / 180, lat2 = autre.latitude * .pi / 180
        let dLat = lat2 - lat1
        let dLon = (autre.longitude - longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * rayonTerre * asin(min(1, sqrt(h)))
    }
}

// MARK: - Résumé d'un trajet

struct TrajetEnregistre: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var debut: Date
    var fin: Date
    /// mètres
    var distance: Double
    /// secondes passées à rouler (les arrêts ne comptent pas)
    var dureeEnMouvement: TimeInterval
    /// km/h
    var vitesseMax: Double
    var batterieDebut: Int?
    var batterieFin: Int?
    /// destination du guidage, si un itinéraire était lancé
    var destination: String?
    /// Wh tirés de la batterie pendant le trajet (trottinette connectée)
    var energie: Double? = nil

    var duree: TimeInterval { fin.timeIntervalSince(debut) }

    /// km/h, calculée sur le temps en mouvement
    var vitesseMoyenne: Double {
        dureeEnMouvement > 0 ? distance / dureeEnMouvement * 3.6 : 0
    }

    /// Wh par km, si l'énergie est connue
    var consommation: Double? {
        guard let energie, energie > 0.5, distance >= 100 else { return nil }
        return energie / (distance / 1000)
    }

    var batterieUtilisee: Int? {
        guard let debut = batterieDebut, let fin = batterieFin, debut >= fin else { return nil }
        return debut - fin
    }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// MARK: - Calcul pendant le trajet

/// Filtre le GPS et additionne distance, temps en mouvement et vitesse maximale
struct CalculTrajet: Sendable {
    private(set) var points: [PointTrajet] = []
    private(set) var distance = 0.0
    private(set) var dureeEnMouvement: TimeInterval = 0
    private(set) var vitesseMax = 0.0

    /// Point plus imprécis : ignoré (immeubles, tunnel…)
    static let precisionMax = 25.0
    /// En dessous, on considère qu'on est à l'arrêt
    static let vitesseMouvement = 3.0
    /// Un saut plus rapide que ça est une erreur GPS, pas un trajet en trottinette
    static let vitesseImpossible = 70.0
    /// Une coupure plus longue ne compte pas entièrement comme temps de roulage
    static let ecartMax: TimeInterval = 30

    private var precedent: PointTrajet?
    private var dernierTrace: PointTrajet?

    var vitesseMoyenne: Double {
        dureeEnMouvement > 0 ? distance / dureeEnMouvement * 3.6 : 0
    }

    /// `vitesseGPS` en m/s (négative si inconnue), `vitesseTrottinette` en km/h
    mutating func ajouter(latitude: Double, longitude: Double, date: Date, precision: Double,
                          vitesseGPS: Double, vitesseTrottinette: Double?) {
        let gps = vitesseGPS >= 0 ? vitesseGPS * 3.6 : nil
        // la trottinette mesure sa vitesse à la roue : plus fiable que le GPS
        let vitesse = vitesseTrottinette ?? gps.flatMap { $0 < Self.vitesseImpossible ? $0 : nil }
        if let vitesse { vitesseMax = max(vitesseMax, vitesse) }

        guard precision >= 0, precision <= Self.precisionMax else { return }
        let point = PointTrajet(latitude: latitude, longitude: longitude, date: date, vitesse: vitesse)

        // temps en mouvement : entre deux positions correctes ; après une coupure du signal,
        // l'intervalle compte si on roulait d'un côté ou de l'autre
        if let avant = precedent {
            let ecart = date.timeIntervalSince(avant.date)
            guard ecart > 0 else { return }
            let vitesseSegment = point.distance(jusqua: avant) / ecart * 3.6
            if max(vitesse ?? vitesseSegment, avant.vitesse ?? 0) >= Self.vitesseMouvement {
                dureeEnMouvement += min(ecart, Self.ecartMax)
            }
        }
        precedent = point

        // à l'arrêt (vitesse mesurée sous le seuil), le GPS tremble de quelques mètres : rien à tracer
        if let vitesse, vitesse < Self.vitesseMouvement, dernierTrace != nil { return }

        // distance et tracé : on ignore aussi les petits pas imprécis et les sauts impossibles
        guard let dernier = dernierTrace else {
            points.append(point)
            dernierTrace = point
            return
        }
        let pas = point.distance(jusqua: dernier)
        guard pas >= max(4, precision / 2) else { return }
        let ecart = date.timeIntervalSince(dernier.date)
        guard ecart > 0, pas / ecart * 3.6 <= Self.vitesseImpossible else { return }
        distance += pas
        points.append(point)
        dernierTrace = point
    }
}

// MARK: - Carnet de trajets (sur l'iPhone)

@Observable
final class CarnetTrajets {
    /// Le plus récent en premier
    private(set) var trajets: [TrajetEnregistre] = []

    @ObservationIgnored private let dossier: URL
    @ObservationIgnored private let encodeur: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()
    @ObservationIgnored private let decodeur: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()

    /// En dessous, le trajet n'est pas gardé (départ annulé, test du bouton…)
    static let distanceMinimale = 50.0

    init(dossier: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.dossier = dossier ?? base.appendingPathComponent("Trajets", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.dossier, withIntermediateDirectories: true)
        recupererBrouillon()
        charger()
    }

    var distanceTotale: Double { trajets.reduce(0) { $0 + $1.distance } }

    // MARK: Fichiers : un résumé léger pour la liste, le tracé à part

    private func adresseResume(_ id: UUID) -> URL { dossier.appendingPathComponent("\(id.uuidString).json") }
    private func adresseTrace(_ id: UUID) -> URL { dossier.appendingPathComponent("\(id.uuidString).trace.json") }
    private var adresseBrouillon: URL { dossier.appendingPathComponent("brouillon.json") }

    private func charger() {
        let fichiers = (try? FileManager.default.contentsOfDirectory(at: dossier, includingPropertiesForKeys: nil)) ?? []
        trajets = fichiers
            .filter { $0.pathExtension == "json" && !$0.lastPathComponent.contains(".trace.") && $0 != adresseBrouillon }
            .compactMap { try? decodeur.decode(TrajetEnregistre.self, from: Data(contentsOf: $0)) }
            .sorted { $0.debut > $1.debut }
    }

    /// Range un trajet terminé ; renvoie faux s'il est trop court pour être gardé
    @discardableResult
    func enregistrer(_ trajet: TrajetEnregistre, points: [PointTrajet]) -> Bool {
        try? FileManager.default.removeItem(at: adresseBrouillon)
        guard trajet.distance >= Self.distanceMinimale else { return false }
        do {
            try encodeur.encode(points).write(to: adresseTrace(trajet.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            try encodeur.encode(trajet).write(to: adresseResume(trajet.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            return false
        }
        trajets.removeAll { $0.id == trajet.id }
        trajets.insert(trajet, at: 0)
        return true
    }

    func trace(de trajet: TrajetEnregistre) -> [PointTrajet] {
        (try? decodeur.decode([PointTrajet].self, from: Data(contentsOf: adresseTrace(trajet.id)))) ?? []
    }

    func supprimer(_ trajet: TrajetEnregistre) {
        try? FileManager.default.removeItem(at: adresseResume(trajet.id))
        try? FileManager.default.removeItem(at: adresseTrace(trajet.id))
        trajets.removeAll { $0.id == trajet.id }
    }

    // MARK: Brouillon : si l'app est fermée en plein trajet, rien n'est perdu

    private struct Brouillon: Codable {
        var trajet: TrajetEnregistre
        var points: [PointTrajet]
    }

    func sauverBrouillon(_ trajet: TrajetEnregistre, points: [PointTrajet]) {
        guard let donnees = try? encodeur.encode(Brouillon(trajet: trajet, points: points)) else { return }
        try? donnees.write(to: adresseBrouillon, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Au lancement : un trajet interrompu est rangé avec ce qui avait été enregistré
    private func recupererBrouillon() {
        guard let donnees = try? Data(contentsOf: adresseBrouillon),
              let brouillon = try? decodeur.decode(Brouillon.self, from: donnees) else { return }
        enregistrer(brouillon.trajet, points: brouillon.points)
    }
}

// MARK: - Mise en forme

enum FormatTrajet {
    /// « 3,03 km », « 12,4 km », ou en miles
    static func distance(_ metres: Double, enMiles: Bool) -> String {
        let valeur = enMiles ? metres / 1609.344 : metres / 1000
        let unite = enMiles ? "mi" : "km"
        let texte = String(format: valeur < 10 ? "%.2f" : "%.1f", valeur)
        return texte.replacingOccurrences(of: ".", with: ",") + " " + unite
    }

    /// « 21 km/h » ou « 13 mph »
    static func vitesse(_ kmh: Double, enMiles: Bool) -> String {
        enMiles ? "\(Int((kmh * 0.621371).rounded())) mph" : "\(Int(kmh.rounded())) km/h"
    }

    /// « 45 s », « 12 min », « 1 h 05 »
    static func duree(_ secondes: TimeInterval) -> String {
        let total = Int(max(0, secondes).rounded())
        if total < 60 { return "\(total) s" }
        if total < 3600 { return "\(total / 60) min" }
        return "\(total / 3600) h " + String(format: "%02d", (total % 3600) / 60)
    }

    /// « 112 Wh »
    static func energie(_ wattheures: Double) -> String {
        "\(Int(wattheures.rounded())) Wh"
    }

    /// « 18 Wh/km » ou « 29 Wh/mi »
    static func consommation(_ parKm: Double, enMiles: Bool) -> String {
        enMiles ? "\(Int((parKm * 1.609344).rounded())) Wh/mi" : "\(Int(parKm.rounded())) Wh/km"
    }

    /// Chronomètre : « 12:34 » ou « 1:02:03 »
    static func chrono(_ secondes: TimeInterval) -> String {
        let total = Int(max(0, secondes))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

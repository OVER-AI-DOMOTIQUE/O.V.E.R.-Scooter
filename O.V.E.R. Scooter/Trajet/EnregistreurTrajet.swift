//
//  EnregistreurTrajet.swift
//  O.V.E.R. Scooter
//
//  Bouton ● de l'onglet Trajet : enregistre le trajet, avec ou sans itinéraire.
//  Les positions arrivent du GPS, même écran verrouillé ; la vitesse vient de la trottinette
//  quand elle est connectée. Un brouillon est sauvé régulièrement pour ne rien perdre.
//

import CoreLocation
import Foundation
import Observation

@Observable
final class EnregistreurTrajet {
    private(set) var enCours = false
    private(set) var debut: Date?
    private(set) var calcul = CalculTrajet()

    @ObservationIgnored private let carnet: CarnetTrajets
    @ObservationIgnored private var identifiant = UUID()
    @ObservationIgnored private var batterieDebut: Int?
    @ObservationIgnored private var destination: String?
    @ObservationIgnored private var positionsDepuisSauvegarde = 0
    /// Wh tirés pendant le trajet, et dernier compteur lu sur la trottinette
    @ObservationIgnored private var energie = 0.0
    @ObservationIgnored private var dernierCompteur: Double?
    @ObservationIgnored private var energieConnue = false

    /// Brouillon toutes les ~30 positions (environ 30 s en roulant)
    private static let rythmeSauvegarde = 30

    init(carnet: CarnetTrajets) {
        self.carnet = carnet
    }

    func demarrer(batterie: Int?) {
        guard !enCours else { return }
        identifiant = UUID()
        calcul = CalculTrajet()
        debut = .now
        batterieDebut = batterie
        destination = nil
        positionsDepuisSauvegarde = 0
        energie = 0
        dernierCompteur = nil
        energieConnue = false
        enCours = true
    }

    /// Le guidage en cours, s'il y en a un, donne son nom au trajet
    func noterDestination(_ nom: String?) {
        if enCours, let nom { destination = nom }
    }

    /// `compteur` : Wh tirés depuis la connexion de la trottinette (repart de 0 à chaque reconnexion)
    func noterEnergie(_ compteur: Double?) {
        guard enCours, let compteur else { return }
        if let dernier = dernierCompteur {
            energie += compteur >= dernier ? compteur - dernier : compteur
        }
        dernierCompteur = compteur
        energieConnue = true
    }

    func ajouter(_ position: CLLocation, vitesseTrottinette: Double?, energieTrottinette: Double? = nil) {
        guard enCours else { return }
        noterEnergie(energieTrottinette)
        calcul.ajouter(latitude: position.coordinate.latitude,
                       longitude: position.coordinate.longitude,
                       date: position.timestamp,
                       precision: position.horizontalAccuracy,
                       vitesseGPS: position.speed,
                       vitesseTrottinette: vitesseTrottinette)
        positionsDepuisSauvegarde += 1
        if positionsDepuisSauvegarde >= Self.rythmeSauvegarde {
            positionsDepuisSauvegarde = 0
            carnet.sauverBrouillon(resume(batterieFin: nil), points: calcul.points)
        }
    }

    /// Arrête et range le trajet. Renvoie nil s'il est trop court pour être gardé.
    func arreter(batterie: Int?, energieTrottinette: Double? = nil) -> TrajetEnregistre? {
        guard enCours else { return nil }
        noterEnergie(energieTrottinette)
        enCours = false
        let trajet = resume(batterieFin: batterie)
        let garde = carnet.enregistrer(trajet, points: calcul.points)
        calcul = CalculTrajet()
        debut = nil
        return garde ? trajet : nil
    }

    private func resume(batterieFin: Int?) -> TrajetEnregistre {
        TrajetEnregistre(id: identifiant,
                         debut: debut ?? .now,
                         fin: .now,
                         distance: calcul.distance,
                         dureeEnMouvement: calcul.dureeEnMouvement,
                         vitesseMax: calcul.vitesseMax,
                         batterieDebut: batterieDebut,
                         batterieFin: batterieFin,
                         destination: destination,
                         energie: energieConnue ? energie : nil)
    }
}

//
//  VueCarnetTrajets.swift
//  O.V.E.R. Scooter
//
//  « Mes trajets » : la liste des trajets enregistrés et la fiche de chacun
//  (carte du parcours, distance, durée, vitesses, batterie).
//

import CoreLocation
import MapKit
import SwiftUI

// MARK: - Liste

struct VueCarnetTrajets: View {
    @Environment(CarnetTrajets.self) private var carnet
    @Environment(\.dismiss) private var fermer
    let enMiles: Bool

    var body: some View {
        NavigationStack {
            List {
                if carnet.trajets.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: "record.circle")
                                .font(.title)
                                .foregroundStyle(Palette.rouge)
                            Text("Aucun trajet enregistré")
                                .font(.titreOVER)
                            Text("Dans l'onglet Trajet, appuie sur le bouton rouge pour enregistrer ton prochain trajet, avec ou sans itinéraire.")
                                .font(.footnote)
                                .foregroundStyle(Palette.texteSecondaire)
                        }
                        .padding(.vertical, 6)
                    }
                    .ligneOVER()
                } else {
                    Section {
                        HStack {
                            statistique(FormatTrajet.distance(carnet.distanceTotale, enMiles: enMiles), "au total")
                            Spacer()
                            statistique("\(carnet.trajets.count)", carnet.trajets.count > 1 ? "trajets" : "trajet")
                        }
                        .padding(.vertical, 4)
                    }
                    .ligneOVER()

                    Section {
                        ForEach(carnet.trajets) { trajet in
                            NavigationLink(value: trajet) {
                                LigneTrajet(trajet: trajet, enMiles: enMiles)
                            }
                        }
                        .onDelete { positions in
                            positions.map { carnet.trajets[$0] }.forEach(carnet.supprimer)
                        }
                    } header: {
                        EtiquetteOVER("Historique")
                    } footer: {
                        Text("Les trajets restent sur ton iPhone. Glisse vers la gauche pour en supprimer un.")
                    }
                    .ligneOVER()
                }
            }
            .fondOVER()
            .navigationTitle("Mes trajets")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: TrajetEnregistre.self) { trajet in
                VueDetailTrajet(trajet: trajet, enMiles: enMiles)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { fermer() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func statistique(_ valeur: String, _ libelle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(valeur)
                .font(.compteur(26))
                .foregroundStyle(Palette.or)
            Text(libelle.uppercased())
                .font(.etiquetteOVER)
                .tracking(2)
                .foregroundStyle(Palette.texteSecondaire)
        }
    }
}

private struct LigneTrajet: View {
    let trajet: TrajetEnregistre
    let enMiles: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(trajet.debut.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))
                .font(.footnote)
                .foregroundStyle(Palette.texteSecondaire)
            HStack(alignment: .firstTextBaseline) {
                Text(FormatTrajet.distance(trajet.distance, enMiles: enMiles))
                    .font(.compteur(20))
                Spacer()
                Text("\(FormatTrajet.duree(trajet.duree)) · moy. \(FormatTrajet.vitesse(trajet.vitesseMoyenne, enMiles: enMiles))")
                    .font(.footnote.weight(.semibold))
            }
            if let destination = trajet.destination {
                Label(destination, systemImage: "flag.checkered")
                    .font(.caption)
                    .foregroundStyle(Palette.or)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Fiche d'un trajet

struct VueDetailTrajet: View {
    @Environment(CarnetTrajets.self) private var carnet
    @Environment(\.dismiss) private var fermer
    let trajet: TrajetEnregistre
    let enMiles: Bool
    /// Affichée juste après l'arrêt de l'enregistrement
    var nouveau = false

    @State private var points: [PointTrajet] = []
    @State private var traceCharge = false
    @State private var confirmerSuppression = false

    private let colonnes = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                carte
                    .frame(height: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Palette.lisere, lineWidth: 1)
                    }

                LazyVGrid(columns: colonnes, spacing: 12) {
                    tuile("point.topleft.down.to.point.bottomright.curvepath", FormatTrajet.distance(trajet.distance, enMiles: enMiles), "Distance")
                    tuile("clock", FormatTrajet.duree(trajet.duree), "Durée")
                    tuile("speedometer", FormatTrajet.vitesse(trajet.vitesseMoyenne, enMiles: enMiles), "Vitesse moyenne")
                    tuile("gauge.with.dots.needle.67percent", FormatTrajet.vitesse(trajet.vitesseMax, enMiles: enMiles), "Vitesse max")
                    tuile("figure.outdoor.cycle", FormatTrajet.duree(trajet.dureeEnMouvement), "En mouvement")
                    if let utilisee = trajet.batterieUtilisee {
                        tuile("battery.50percent", "\(utilisee) %", "Batterie utilisée")
                    } else if let debut = trajet.batterieDebut {
                        tuile("battery.75percent", "\(debut) %", "Batterie au départ")
                    }
                    if let energie = trajet.energie, let consommation = trajet.consommation {
                        tuile("bolt.fill", FormatTrajet.energie(energie), "Énergie")
                        tuile("leaf.fill", FormatTrajet.consommation(consommation, enMiles: enMiles), "Consommation")
                    }
                }

                if let destination = trajet.destination {
                    Label(destination, systemImage: "flag.checkered")
                        .font(.titreOVER)
                        .foregroundStyle(Palette.or)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .carteOVER()
                }

                Text("Vitesse moyenne calculée sur le temps passé à rouler, sans les arrêts.")
                    .font(.caption)
                    .foregroundStyle(Palette.texteSecondaire)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button(role: .destructive) {
                    confirmerSuppression = true
                } label: {
                    Label("Supprimer ce trajet", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Palette.rouge)
                .padding(.top, 6)
            }
            .padding()
        }
        .fondOVER()
        .navigationTitle(nouveau ? "Trajet enregistré" : trajet.debut.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if nouveau {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { fermer() }
                }
            }
        }
        .task {
            points = carnet.trace(de: trajet)
            traceCharge = true
        }
        .confirmationDialog("Supprimer ce trajet ?", isPresented: $confirmerSuppression, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                carnet.supprimer(trajet)
                fermer()
            }
        } message: {
            Text("Le trajet et son tracé seront effacés de ton iPhone.")
        }
    }

    // MARK: Carte du parcours

    @ViewBuilder
    private var carte: some View {
        if points.count > 1 {
            let coordonnees = points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
            Map(initialPosition: .region(Self.region(coordonnees))) {
                MapPolyline(coordinates: coordonnees)
                    .stroke(Palette.or, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                if let depart = coordonnees.first {
                    Marker("Départ", systemImage: "flag", coordinate: depart)
                        .tint(Palette.sarcelleVive)
                }
                if let arrivee = coordonnees.last {
                    Marker("Arrivée", systemImage: "flag.checkered", coordinate: arrivee)
                        .tint(Palette.rouge)
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        } else {
            ZStack {
                Palette.surface
                if traceCharge {
                    Label("Tracé indisponible", systemImage: "map")
                        .foregroundStyle(Palette.texteSecondaire)
                } else {
                    ProgressView()
                }
            }
        }
    }

    /// Cadre la carte sur tout le parcours, avec une marge
    private static func region(_ coordonnees: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        let latitudes = coordonnees.map(\.latitude), longitudes = coordonnees.map(\.longitude)
        let minLat = latitudes.min() ?? 0, maxLat = latitudes.max() ?? 0
        let minLon = longitudes.min() ?? 0, maxLon = longitudes.max() ?? 0
        let centre = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2)
        let etendue = MKCoordinateSpan(latitudeDelta: max((maxLat - minLat) * 1.4, 0.004),
                                       longitudeDelta: max((maxLon - minLon) * 1.4, 0.004))
        return MKCoordinateRegion(center: centre, span: etendue)
    }

    private func tuile(_ icone: String, _ valeur: String, _ libelle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icone)
                .font(.title3)
                .foregroundStyle(Palette.or)
            Text(valeur)
                .font(.compteur(22))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(libelle.uppercased())
                .font(.etiquetteOVER)
                .tracking(1.5)
                .foregroundStyle(Palette.texteSecondaire)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .carteOVER()
    }
}

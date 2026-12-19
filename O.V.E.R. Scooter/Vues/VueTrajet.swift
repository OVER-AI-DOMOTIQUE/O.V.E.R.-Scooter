//
//  VueTrajet.swift
//  O.V.E.R. Scooter
//
//  Deuxième tableau de bord : carte Plans d'Apple, vitesse de la trottinette, itinéraire,
//  prochaine manœuvre, guidage vocal et dictée de la destination.
//

import CoreLocation
import Foundation
import MapKit
import SwiftUI
import UIKit

struct VueTrajet: View {
    @Environment(GestionnaireBLE.self) private var ble
    @State private var localisation = GestionnaireLocalisation()
    @State private var guide = GuideTrajet()
    @State private var vocal = GuideVocal()
    @State private var camera: MapCameraPosition = .userLocation(followsHeading: true, fallback: .automatic)
    @State private var rechercheOuverte = false
    @State private var dicterAuDemarrage = false
    @Environment(EnregistreurTrajet.self) private var enregistreur
    @State private var carnetOuvert = false
    @State private var trajetTermine: TrajetEnregistre?
    @State private var messageEnregistrement: String?

    private var enMiles: Bool { ble.etat.enMiles == true }

    /// Batterie de la trottinette, si elle est connectée
    private var batterieActuelle: Int? {
        ble.connexion == .connecte ? (ble.etat.batterie ?? ble.etat.batterieStandard) : nil
    }

    /// Uniquement la vitesse de la trottinette (pas celle du GPS)
    private var vitesse: Double? {
        ble.connexion == .connecte ? ble.etat.vitesse : nil
    }

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()
            if enregistreur.enCours, enregistreur.calcul.points.count > 1 {
                MapPolyline(coordinates: enregistreur.calcul.points.map {
                    CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                })
                .stroke(Palette.rouge.opacity(0.85), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let route = guide.itineraire {
                MapPolyline(route.polyline)
                    .stroke(Palette.or, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            }
            if let destination = guide.destination {
                Marker(destination.name ?? "Destination", systemImage: "flag.checkered",
                       coordinate: destination.location.coordinate)
                    .tint(Palette.rouge)
            }
        }
        .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
            MapPitchToggle()
        }
        .overlay(alignment: .topLeading) {
            if !guide.enNavigation {
                Button {
                    carnetOuvert = true
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Palette.or)
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(Palette.surface.opacity(0.96)))
                        .overlay(Circle().strokeBorder(Palette.lisere, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mes trajets")
                .padding(.leading, 16)
                .padding(.top, 8)
            }
        }
        .safeAreaInset(edge: .top) {
            if guide.enNavigation {
                bandeauEtape
                    .padding(.horizontal)
            }
        }
        .safeAreaInset(edge: .bottom) {
            panneauBas
                .padding(.horizontal)
                .padding(.bottom, 8)
        }
        .onAppear {
            localisation.demarrer()
            guide.surAnnonce = { [vocal] annonce in vocal.annoncer(annonce) }
            localisation.surNouvellePosition = { [enregistreur, ble] position in
                let connectee = ble.connexion == .connecte
                enregistreur.ajouter(position,
                                     vitesseTrottinette: connectee ? ble.etat.vitesse : nil,
                                     energieTrottinette: connectee ? ble.etat.energieConsommee : nil)
            }
        }
        .onDisappear {
            // le GPS reste actif pendant un guidage ou un enregistrement
            if !guide.enNavigation && !enregistreur.enCours { localisation.arreter() }
        }
        .onChange(of: guide.destination) { _, destination in
            enregistreur.noterDestination(destination?.name)
        }
        .onChange(of: localisation.position) { _, position in
            if let position { guide.mettreAJour(position: position) }
        }
        .onChange(of: guide.enNavigation) { _, enNavigation in
            // l'écran reste allumé pendant le guidage
            EcranAllume.suivreGuidage(enNavigation)
            if enNavigation { camera = .userLocation(followsHeading: true, fallback: .automatic) }
        }
        .sheet(isPresented: $carnetOuvert) {
            VueCarnetTrajets(enMiles: enMiles)
        }
        .sheet(item: $trajetTermine) { trajet in
            NavigationStack {
                VueDetailTrajet(trajet: trajet, enMiles: enMiles, nouveau: true)
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $rechercheOuverte) {
            VueRechercheDestination(guide: guide,
                                    position: localisation.position,
                                    dicterAuDemarrage: dicterAuDemarrage) { lieu in
                Task { await guide.calculer(vers: lieu) }
            }
        }
    }

    // MARK: - Prochaine manœuvre

    private var bandeauEtape: some View {
        HStack(spacing: 14) {
            Image(systemName: iconeManoeuvre(guide.prochaineConsigne))
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Color.black)
                .frame(width: 58, height: 58)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.or))
            VStack(alignment: .leading, spacing: 2) {
                if !guide.arrive {
                    Text(Self.distance(guide.distanceProchaineManoeuvre, enMiles: ble.etat.enMiles == true))
                        .font(.compteur(24))
                }
                Text(guide.prochaineConsigne)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Palette.surface.opacity(0.96), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Palette.lisere, lineWidth: 1)
        }
    }

    private func iconeManoeuvre(_ consigne: String) -> String {
        let texte = consigne.lowercased()
        if guide.arrive || texte.contains("arriv") { return "flag.checkered" }
        if texte.contains("demi-tour") { return "arrow.uturn.down" }
        if texte.contains("rond-point") { return "arrow.triangle.turn.up.right.circle" }
        if texte.contains("gauche") { return "arrow.turn.up.left" }
        if texte.contains("droite") { return "arrow.turn.up.right" }
        return "arrow.up"
    }

    // MARK: - Panneau du bas

    private var panneauBas: some View {
        VStack(spacing: 14) {
            if enregistreur.enCours {
                ligneEnregistrement
            }
            HStack(alignment: .center, spacing: 16) {
                JaugeVitesse(vitesse: vitesse,
                             maximum: Double(max(30, (ble.etat.limiteVitesse ?? 25) + 5)),
                             limite: ble.etat.limiteVitesse,
                             source: ble.connexion == .connecte ? nil : "HORS LIGNE",
                             epaisseur: 9,
                             graduations: false)
                    .frame(width: 112, height: 112)

                VStack(alignment: .leading, spacing: 6) {
                    if guide.enNavigation {
                        Text(Date.now.addingTimeInterval(guide.dureeRestante).formatted(date: .omitted, time: .shortened))
                            .font(.compteur(26))
                            .foregroundStyle(Palette.or)
                        Text("\(Self.distance(guide.distanceRestante, enMiles: ble.etat.enMiles == true)) · \(Int((guide.dureeRestante / 60).rounded())) min")
                            .font(.titreOVER)
                        EtiquetteOVER("Itinéraire \(guide.modeTransport) · à \(Int(GuideTrajet.vitesseMoyenne)) km/h")
                    } else {
                        Text("OÙ VA-T-ON ?")
                            .font(.compteur(20))
                            .foregroundStyle(Palette.or)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(ble.connexion == .connecte
                             ? "Trottinette connectée"
                             : "Trottinette non connectée : connecte-la depuis le tableau de bord.")
                            .font(.footnote)
                            .foregroundStyle(Palette.texteSecondaire)
                    }
                    if let batterie = ble.etat.batterie ?? ble.etat.batterieStandard, batterie > 0 {
                        Label("\(batterie) %", systemImage: "battery.75percent")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(batterie < 15 ? Palette.rouge : Color.white)
                    }
                }
                Spacer(minLength: 0)

                VStack(spacing: 10) {
                    // voix du guidage
                    Button {
                        vocal.basculer()
                    } label: {
                        Image(systemName: vocal.actif ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.title3)
                            .foregroundStyle(vocal.actif ? Color.black : Palette.or)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(vocal.actif ? AnyShapeStyle(Palette.or) : AnyShapeStyle(Palette.surface)))
                            .overlay(Circle().strokeBorder(Palette.lisere, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(vocal.actif ? "Couper le guidage vocal" : "Activer le guidage vocal")

                    // enregistrement du trajet, avec ou sans itinéraire
                    Button {
                        basculerEnregistrement()
                    } label: {
                        Image(systemName: enregistreur.enCours ? "stop.fill" : "record.circle")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(enregistreur.enCours ? Color.white : Palette.rouge)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(enregistreur.enCours ? AnyShapeStyle(Palette.rouge) : AnyShapeStyle(Palette.surface)))
                            .overlay(Circle().strokeBorder(Palette.lisere, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(localisation.refusee)
                    .accessibilityLabel(enregistreur.enCours ? "Arrêter et enregistrer le trajet" : "Enregistrer le trajet")
                }
            }

            if localisation.refusee {
                Label("Autorise la localisation dans Réglages › O.V.E.R. Scooter pour la carte et l'itinéraire.",
                      systemImage: "location.slash")
                    .font(.footnote)
                    .foregroundStyle(Palette.rouge)
            } else if guide.calculEnCours {
                ProgressView("Calcul de l'itinéraire…")
                    .tint(Palette.or)
            } else if guide.enNavigation {
                Button(role: .destructive) {
                    guide.arreter()
                } label: {
                    Label(guide.arrive ? "Terminer" : "Arrêter le guidage", systemImage: "xmark")
                        .font(.titreOVER)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Palette.rouge)
                .controlSize(.large)
            } else {
                HStack(spacing: 10) {
                    Button {
                        dicterAuDemarrage = false
                        rechercheOuverte = true
                    } label: {
                        Label("Destination", systemImage: "magnifyingglass")
                            .font(.titreOVER)
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.or)

                    // dictée : ouvre la recherche et écoute tout de suite
                    Button {
                        dicterAuDemarrage = true
                        rechercheOuverte = true
                    } label: {
                        Image(systemName: "mic.fill")
                            .font(.titreOVER)
                            .foregroundStyle(Palette.or)
                            .frame(width: 30)
                    }
                    .buttonStyle(.bordered)
                    .tint(Palette.or)
                    .accessibilityLabel("Dicter la destination")
                }
                .controlSize(.large)
            }

            if let message = guide.message, !guide.calculEnCours, !guide.enNavigation {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Palette.texteSecondaire)
            }
            if let messageEnregistrement, !enregistreur.enCours {
                Text(messageEnregistrement)
                    .font(.footnote)
                    .foregroundStyle(Palette.texteSecondaire)
            }
        }
        .padding(16)
        .background(Palette.surface.opacity(0.96), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Palette.lisere, lineWidth: 1)
        }
    }

    // MARK: - Enregistrement du trajet

    /// Chrono, distance et vitesse moyenne pendant l'enregistrement
    private var ligneEnregistrement: some View {
        TimelineView(.periodic(from: .now, by: 1)) { contexte in
            HStack(spacing: 10) {
                Circle()
                    .fill(Palette.rouge)
                    .frame(width: 10, height: 10)
                    .opacity(Int(contexte.date.timeIntervalSince1970) % 2 == 0 ? 1 : 0.3)
                Text("REC")
                    .font(.etiquetteOVER)
                    .tracking(2)
                    .foregroundStyle(Palette.rouge)
                Text(FormatTrajet.chrono(contexte.date.timeIntervalSince(enregistreur.debut ?? contexte.date)))
                    .font(.compteur(17))
                    .monospacedDigit()
                Spacer(minLength: 6)
                Text(FormatTrajet.distance(enregistreur.calcul.distance, enMiles: enMiles))
                    .font(.titreOVER)
                Text("moy. " + FormatTrajet.vitesse(enregistreur.calcul.vitesseMoyenne, enMiles: enMiles))
                    .font(.footnote)
                    .foregroundStyle(Palette.texteSecondaire)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Enregistrement en cours")
    }

    private func basculerEnregistrement() {
        if enregistreur.enCours {
            let trajet = enregistreur.arreter(batterie: batterieActuelle,
                                              energieTrottinette: ble.connexion == .connecte ? ble.etat.energieConsommee : nil)
            localisation.suivreEnArrierePlan(false)
            if let trajet {
                messageEnregistrement = nil
                trajetTermine = trajet
            } else {
                messageEnregistrement = "Trajet de moins de 50 m : il n'a pas été gardé."
            }
        } else {
            messageEnregistrement = nil
            localisation.suivreEnArrierePlan(true)
            localisation.demarrer()
            enregistreur.demarrer(batterie: batterieActuelle)
            enregistreur.noterDestination(guide.destination?.name)
        }
    }

    /// « 350 m », « 1,2 km » — ou en miles si l'affichage en miles est choisi,
    /// quel que soit le réglage de région de l'iPhone
    static func distance(_ metres: CLLocationDistance, enMiles: Bool = false) -> String {
        Measurement(value: metres, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road)
                .locale(Locale(identifier: enMiles ? "en_US" : "fr_FR")))
    }
}

// MARK: - Recherche de destination (clavier ou voix)

/// Barre de recherche avec le micro intégré, et suggestions qui s'affichent pendant la saisie
struct VueRechercheDestination: View {
    let guide: GuideTrajet
    let position: CLLocation?
    var dicterAuDemarrage = false
    let choisir: (MKMapItem) -> Void

    @State private var texte = ""
    @State private var dictee = DicteeVocale()
    @State private var recherche = RechercheEnDirect()
    @State private var ouvertureEnCours = false
    @FocusState private var champActif: Bool
    @Environment(\.dismiss) private var fermer

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                barreRecherche
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .padding(.bottom, 10)
                List {
                    Group {
                        if dictee.ecoute {
                            etatDictee
                        } else if let erreur = dictee.erreur {
                            Text(erreur)
                                .font(.footnote)
                                .foregroundStyle(Palette.rouge)
                        }
                        if guide.rechercheEnCours || ouvertureEnCours {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Recherche…")
                            }
                        }
                        if !guide.resultats.isEmpty {
                            listeResultats
                        } else {
                            listeSuggestions
                        }
                        if let message = guide.message, !guide.rechercheEnCours, guide.resultats.isEmpty {
                            Text(message)
                                .foregroundStyle(Palette.texteSecondaire)
                        }
                    }
                    .ligneOVER()
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .fondOVER()
            .navigationTitle("Destination")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { fermer() }
                }
            }
        }
        .presentationDetents([.large])
        .preferredColorScheme(.dark)
        .onAppear {
            recherche.centrer(sur: position)
            // la phrase dictée part directement en recherche complète
            dictee.surFin = { [guide, position] phrase in
                texte = phrase
                Task { await guide.rechercher(phrase, autour: position) }
            }
            if dicterAuDemarrage {
                dictee.basculer()
            } else {
                champActif = true
            }
        }
        .onDisappear {
            dictee.arreter()
            guide.effacerResultats()
        }
        .onChange(of: texte) { _, nouveau in
            // chaque lettre relance les suggestions ; retaper efface les anciens résultats
            guide.effacerResultats()
            recherche.taper(nouveau)
        }
        .onChange(of: dictee.texte) { _, entendu in
            // pendant la dictée, la phrase s'écrit dans la barre et les suggestions suivent
            if dictee.ecoute, !entendu.isEmpty { texte = entendu }
        }
    }

    // MARK: Barre de recherche

    private var barreRecherche: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.texteSecondaire)
            TextField("Adresse, lieu, commerce…", text: $texte)
                .focused($champActif)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit { rechercherTout() }
            if !texte.isEmpty {
                Button {
                    texte = ""
                    champActif = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.texteSecondaire)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Effacer")
            }
            Button {
                champActif = false
                dictee.basculer()
            } label: {
                Image(systemName: dictee.ecoute ? "waveform" : "mic.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(dictee.ecoute ? Color.white : Color.black)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(dictee.ecoute ? Palette.rouge : Palette.or))
                    .symbolEffect(.variableColor.iterative, isActive: dictee.ecoute)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(dictee.ecoute ? "Arrêter la dictée" : "Dicter la destination")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(Capsule().fill(Palette.surface))
        .overlay(Capsule().stroke(champActif || dictee.ecoute ? Palette.or.opacity(0.6) : Palette.lisere, lineWidth: 1))
    }

    private var etatDictee: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform")
                .foregroundStyle(Palette.rouge)
                .symbolEffect(.variableColor.iterative, isActive: true)
            Text(dictee.texte.isEmpty ? "Je t'écoute…" : dictee.texte)
                .font(.titreOVER)
        }
    }

    // MARK: Listes

    private var listeSuggestions: some View {
        ForEach(recherche.suggestions, id: \.self) { suggestion in
            Button {
                ouvrir(suggestion)
            } label: {
                ligne(icone: suggestion.subtitle.isEmpty ? "magnifyingglass" : "mappin.circle.fill",
                      titre: suggestion.title,
                      detail: suggestion.subtitle)
            }
        }
    }

    private var listeResultats: some View {
        ForEach(guide.resultats, id: \.self) { lieu in
            Button {
                choisir(lieu)
                fermer()
            } label: {
                ligne(icone: "mappin.circle.fill",
                      titre: lieu.name ?? "Lieu",
                      detail: lieu.address?.shortAddress ?? lieu.address?.fullAddress ?? "")
            }
        }
    }

    private func ligne(icone: String, titre: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icone)
                .font(.title3)
                .foregroundStyle(Palette.or)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(titre)
                    .font(.titreOVER)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Palette.texteSecondaire)
                        .lineLimit(2)
                }
            }
        }
    }

    // MARK: Actions

    /// Une adresse précise part tout de suite ; « boulangerie » propose les lieux trouvés
    private func ouvrir(_ suggestion: MKLocalSearchCompletion) {
        champActif = false
        ouvertureEnCours = true
        Task {
            let lieux = await recherche.lieux(pour: suggestion)
            ouvertureEnCours = false
            if lieux.count == 1, let lieu = lieux.first {
                choisir(lieu)
                fermer()
            } else {
                guide.proposer(lieux)
            }
        }
    }

    /// Touche « Rechercher » du clavier
    private func rechercherTout() {
        champActif = false
        Task { await guide.rechercher(texte, autour: position) }
    }
}

#Preview {
    let carnet = CarnetTrajets()
    VueTrajet()
        .environment(GestionnaireBLE())
        .environment(carnet)
        .environment(EnregistreurTrajet(carnet: carnet))
}

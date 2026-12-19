//
//  VueCommandes.swift
//  O.V.E.R. Scooter
//
//  Panneau de commandes : grandes tuiles pour la G2, formulaire pour les anciens tableaux de bord KuKirin.
//  Les trottinettes ne renvoient pas leurs réglages : l'app garde le dernier réglage envoyé.
//

import Foundation
import SwiftUI

struct VueCommandes: View {
    @Environment(GestionnaireBLE.self) private var ble

    var body: some View {
        NavigationStack {
            Group {
                if ble.commandesG2Disponibles {
                    PanneauG2()
                } else if ble.commandesDisponibles {
                    FormulaireImoogoo()
                } else {
                    ZStack {
                        FondOVER()
                        ContentUnavailableView {
                            Label("Pas de trottinette connectée", systemImage: "scooter")
                                .foregroundStyle(Palette.or)
                        } description: {
                            Text("Connecte-toi depuis le tableau de bord.")
                        }
                    }
                }
            }
            .navigationTitle("Commandes")
        }
    }
}

// MARK: - G2

/// Panneau de commandes de la G2 : sélecteur de vitesse + grandes tuiles
struct PanneauG2: View {
    @Environment(GestionnaireBLE.self) private var ble

    /// Limites des vitesses 1, 2, 3 (version UE)
    private let limites = [15, 20, 25]

    private var colonnes: [GridItem] {
        [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    EtiquetteOVER("Vitesse")
                    HStack(spacing: 10) {
                        ForEach(1...3, id: \.self) { numero in
                            BoutonVitesse(numero: numero,
                                          limite: limites[numero - 1],
                                          actif: ble.etat.vitesseEngagee == numero,
                                          enAttente: ble.vitesseDemandee == numero) {
                                ble.envoyerG2(.modeConduite(numero))
                            }
                        }
                    }
                }

                VStack(spacing: 10) {
                    EtiquetteOVER("Commandes")
                    LazyVGrid(columns: colonnes, spacing: 12) {
                        BoutonCommande(titre: "Phare",
                                       icone: "headlight.high.beam.fill",
                                       actif: ble.etat.phare == true) {
                            ble.envoyerG2(.phare(!(ble.etat.phare ?? false)))
                        }
                        BoutonCommande(titre: "Démarrage sans poussée",
                                       icone: "figure.walk.motion",
                                       actif: ble.etat.demarrageSansPoussee ?? true) {
                            ble.envoyerG2(.demarrageSansPoussee(!(ble.etat.demarrageSansPoussee ?? true)))
                        }
                        BoutonCommande(titre: "Régulateur",
                                       icone: "gauge.with.dots.needle.50percent",
                                       actif: ble.etat.regulateur == true) {
                            ble.envoyerG2(.regulateur(!(ble.etat.regulateur ?? false)))
                        }
                        BoutonCommande(titre: "Affichage en miles",
                                       icone: "ruler",
                                       actif: ble.etat.enMiles == true) {
                            ble.envoyerG2(.uniteMiles(!(ble.etat.enMiles ?? false)))
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("La trottinette ne renvoie pas ces réglages : les tuiles montrent le dernier réglage envoyé depuis l'app.",
                          systemImage: "info.circle")
                    Label("Klaxon, clignotants et feux de détresse : pas de commande Bluetooth sur la G2.",
                          systemImage: "speaker.slash")
                    Label("Sur la trottinette : appui long sur Mode pour le régulateur, appui long sur Set pour le démarrage sans poussée.",
                          systemImage: "hand.tap")
                }
                .font(.footnote)
                .foregroundStyle(Palette.texteSecondaire)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .carteOVER()
            }
            .padding()
        }
        .fondOVER()
    }
}

// MARK: - Anciens tableaux de bord KuKirin (protocole imoogoo)

struct FormulaireImoogoo: View {
    @Environment(GestionnaireBLE.self) private var ble

    @State private var regulateur = false
    @State private var demarrageArret = true
    @State private var enMiles = false
    @State private var vitesseMax = CommandeTrottinette.vitesseLegale
    @State private var forceDemarrage = 3
    @State private var forceFreinage = 3
    @State private var luminosite = 1
    @State private var retroeclairage = 5
    @State private var veille = 5
    @State private var confirmerDeverrouillage = false

    var body: some View {
        Form {
            Group {
                sectionEclairage
                sectionConduite
                sectionVitesse
                sectionPuissance
                sectionEcran
                sectionAntivol
            }
            .ligneOVER()
        }
        .fondOVER()
        .confirmationDialog("Déverrouiller l'antivol électronique ?",
                            isPresented: $confirmerDeverrouillage,
                            titleVisibility: .visible) {
            Button("Déverrouiller") { ble.envoyer(.deverrouiller) }
        }
    }

    /// Liaison qui envoie la commande à chaque changement fait par l'utilisateur
    private func envoi<T>(_ valeur: Binding<T>, _ commande: @escaping (T) -> CommandeTrottinette) -> Binding<T> {
        Binding(
            get: { valeur.wrappedValue },
            set: { nouvelle in
                valeur.wrappedValue = nouvelle
                ble.envoyer(commande(nouvelle))
            }
        )
    }

    private var sectionEclairage: some View {
        Section("Éclairage") {
            Toggle(isOn: Binding(get: { ble.etat.phare ?? false },
                                 set: { ble.envoyer(.phare($0)) })) {
                Label("Phare", systemImage: "lightbulb.fill")
            }
        }
    }

    private var sectionConduite: some View {
        Section {
            Toggle(isOn: envoi($regulateur) { .regulateur($0) }) {
                Label("Régulateur de vitesse", systemImage: "gauge.with.dots.needle.50percent")
            }
            Toggle(isOn: envoi($demarrageArret) { .demarrageArret($0) }) {
                Label("Démarrage à l'arrêt", systemImage: "figure.walk.motion")
            }
        } header: {
            Text("Conduite")
        } footer: {
            Text("Démarrage à l'arrêt (« zero start ») : le moteur répond sans avoir à pousser du pied.")
        }
    }

    private var sectionVitesse: some View {
        Section {
            Stepper(value: $vitesseMax, in: 6...CommandeTrottinette.vitesseLegale) {
                LabeledContent("Vitesse maximale", value: "\(vitesseMax) km/h")
            }
            Button("Appliquer la vitesse maximale", systemImage: "checkmark.circle") {
                ble.envoyer(.vitesseMaximale(vitesseMax))
            }
            Button("Réactiver le limiteur", systemImage: "shield.lefthalf.filled") {
                ble.envoyer(.activerLimiteur)
            }
        } header: {
            Text("Vitesse")
        } footer: {
            Text("Plafonnée à \(CommandeTrottinette.vitesseLegale) km/h, la vitesse maximale autorisée en France pour une trottinette électrique sur la voie publique.")
        }
    }

    private var sectionPuissance: some View {
        Section("Puissance") {
            Picker("Force de démarrage", selection: envoi($forceDemarrage) { .forceDemarrage($0) }) {
                ForEach(0...5, id: \.self) { Text("\($0)").tag($0) }
            }
            Picker("Freinage électrique", selection: envoi($forceFreinage) { .forceFreinage($0) }) {
                ForEach(0...5, id: \.self) { Text("\($0)").tag($0) }
            }
        }
    }

    private var sectionEcran: some View {
        Section("Écran") {
            Picker("Luminosité", selection: envoi($luminosite) { .luminosite($0) }) {
                Text("Faible").tag(0)
                Text("Moyenne").tag(1)
                Text("Forte").tag(2)
            }
            Picker("Rétroéclairage", selection: envoi($retroeclairage) { .retroeclairage($0) }) {
                Text("3 s").tag(3)
                Text("5 s").tag(5)
                Text("7 s").tag(7)
            }
            Picker("Mise en veille", selection: envoi($veille) { .miseEnVeille($0) }) {
                ForEach(1...10, id: \.self) { Text("\($0) min").tag($0) }
            }
            Toggle("Afficher en miles", isOn: envoi($enMiles) { .uniteMiles($0) })
        }
    }

    private var sectionAntivol: some View {
        Section {
            Button("Déverrouiller l'antivol", systemImage: "lock.open.fill") {
                confirmerDeverrouillage = true
            }
        } header: {
            Text("Antivol")
        } footer: {
            Text("Seule la commande de déverrouillage est connue pour l'instant.")
        }
    }
}

#Preview {
    VueCommandes()
        .environment(GestionnaireBLE())
}

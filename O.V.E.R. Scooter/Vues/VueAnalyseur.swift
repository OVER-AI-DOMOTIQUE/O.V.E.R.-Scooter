//
//  VueAnalyseur.swift
//  O.V.E.R. Scooter
//
//  Grille des octets de chaque type de trame : les cases qui bougent s'allument.
//  Sessions enregistrées avec repères, à partager pour compléter le décodage.
//

import Foundation
import SwiftUI

struct VueAnalyseur: View {
    @Environment(GestionnaireBLE.self) private var ble
    @State private var repereLibre = ""

    private let reperes = ["Phare allumé", "Phare éteint", "Frein serré", "Frein relâché",
                           "Roue qui tourne", "Roue arrêtée", "Vitesse 1", "Vitesse 2",
                           "Vitesse 3", "Accélérateur", "Klaxon", "Clignotant"]

    /// « 3 · 25 km/h »
    private var texteVitesseEngagee: String {
        guard let limite = ble.etat.limiteVitesse else { return "—" }
        if let numero = ble.etat.vitesseEngagee { return "\(numero) · \(limite) km/h" }
        return "\(limite) km/h"
    }

    var body: some View {
        let analyseur = ble.analyseur

        List {
            Group {
                Section {
                    if analyseur.enregistrement {
                        LabeledContent("Enregistrement", value: "\(analyseur.nbLignesSession) lignes")
                        Button(role: .destructive) {
                            analyseur.arreterSession()
                        } label: {
                            Label("Arrêter la session", systemImage: "stop.circle.fill")
                        }
                    } else {
                        Button {
                            analyseur.demarrerSession(appareil: ble.nomAppareil)
                        } label: {
                            Label("Démarrer une session", systemImage: "record.circle")
                        }
                        .disabled(!ble.connexion.estActif)
                    }
                    if let fichier = analyseur.fichierSession, !analyseur.enregistrement {
                        ShareLink(item: fichier) {
                            Label("Partager la session", systemImage: "square.and.arrow.up")
                        }
                    }
                } header: {
                    Text("Session")
                } footer: {
                    Text("Démarre la session, touche un repère juste avant chaque action (phare, frein, roue…), attends 3 secondes, puis passe à la suivante. Arrête et partage le fichier.")
                }

                if analyseur.enregistrement {
                    Section {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                            ForEach(reperes, id: \.self) { repere in
                                Button(repere) { analyseur.ajouterRepere(repere) }
                                    .buttonStyle(.bordered)
                                    .tint(Palette.or)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.vertical, 4)
                        HStack {
                            TextField("Autre repère", text: $repereLibre)
                            Button("Ajouter") {
                                analyseur.ajouterRepere(repereLibre)
                                repereLibre = ""
                            }
                            .buttonStyle(.bordered)
                            .disabled(repereLibre.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    } header: {
                        Text("Repères")
                    } footer: {
                        if let dernier = analyseur.dernierRepere {
                            Text("Dernier repère : \(dernier)")
                        }
                    }
                }

                Section("Valeurs décodées") {
                    LabeledContent("Vitesse", value: ble.etat.vitesse.map { "\(Int($0)) km/h" } ?? "—")
                    LabeledContent("Régime moteur", value: ble.etat.regime.map { "\($0) tr/min" } ?? "—")
                    LabeledContent("Puissance", value: ble.etat.puissance.map { "\($0) W" } ?? "—")
                    LabeledContent("Vitesse engagée", value: texteVitesseEngagee)
                    LabeledContent("Frein", value: ble.etat.frein.map { $0 ? "serré" : "relâché" } ?? "—")
                    LabeledContent("Batterie", value: ble.etat.batterie.map { "\($0) %" } ?? "—")
                }

                if analyseur.types.isEmpty {
                    Section {
                        Text("Aucune trame reçue pour l'instant.")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(analyseur.types) { type in
                    Section {
                        GrilleOctets(type: type)
                    } header: {
                        Text("\(type.caracteristique) · \(String(format: "%02X", type.entete)) · \(type.octets.count) octets")
                    } footer: {
                        Text("\(type.compte) reçue(s) — doré : vient de changer · sarcelle : a déjà bougé")
                    }
                }
            }
            .ligneOVER()
        }
        .fondOVER()
        .navigationTitle("Analyseur de trames")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Les octets d'un type de trame, 5 par ligne
struct GrilleOctets: View {
    let type: TypeTrame

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { contexte in
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(type.octets.indices, id: \.self) { i in
                    CaseOctet(index: i,
                              valeur: type.octets[i],
                              recent: type.dernierChangement[i].map { contexte.date.timeIntervalSince($0) < 2 } ?? false,
                              aBouge: type.nbChangements[i] > 0)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

struct CaseOctet: View {
    let index: Int
    let valeur: UInt8
    let recent: Bool
    let aBouge: Bool

    private var fond: Color {
        if recent { return Palette.or.opacity(0.5) }
        if aBouge { return Palette.sarcelle.opacity(0.4) }
        return Color.secondary.opacity(0.12)
    }

    var body: some View {
        VStack(spacing: 1) {
            Text("\(index)")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(String(format: "%02X", valeur))
                .font(.body.monospaced().weight(.semibold))
            Text("\(valeur)")
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(fond, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .animation(.easeOut(duration: 0.2), value: recent)
    }
}

#Preview {
    let ble = GestionnaireBLE()
    let octets: [UInt8] = [0xF2, 0xB0, 0x11, 0x19, 0x50, 0x00, 0x00, 0x94, 0x14, 0xF9,
                           0x0F, 0x00, 0x19, 0x00, 0x00, 0x00, 0x00, 0x40, 0x00, 0x00]
    ble.analyseur.recevoir(caracteristique: "FFF2", donnees: Data(octets))
    return NavigationStack { VueAnalyseur() }
        .environment(ble)
}

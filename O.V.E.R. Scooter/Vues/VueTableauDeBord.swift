//
//  VueTableauDeBord.swift
//  O.V.E.R. Scooter
//
//  Compteur et télémétrie en direct ; affiche la recherche tant que rien n'est connecté.
//

import Foundation
import SwiftUI

struct VueTableauDeBord: View {
    @Environment(GestionnaireBLE.self) private var ble
    @AppStorage("vitesseEnDixiemes") private var vitesseEnDixiemes = false
    @AppStorage("distancesEnDixiemes") private var distancesEnDixiemes = false

    var body: some View {
        NavigationStack {
            Group {
                if ble.connexion.estActif {
                    tableau
                } else {
                    VueConnexion()
                }
            }
            .navigationTitle(ble.connexion.estActif ? (ble.nomAppareil ?? "Ma trottinette") : "")
            .navigationBarTitleDisplayMode(ble.connexion.estActif ? .large : .inline)
            .toolbar {
                if ble.connexion.estActif {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Déconnecter", systemImage: "xmark.circle") {
                            ble.deconnecter()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Valeurs mises à l'échelle

    private var vitesse: Double? {
        ble.etat.vitesse.map { $0 / (vitesseEnDixiemes ? 10 : 1) }
    }

    private var trajet: Double? {
        ble.etat.trajet.map { $0 / (distancesEnDixiemes ? 10 : 1) }
    }

    private var odometre: Double? {
        ble.etat.odometre.map { $0 / (distancesEnDixiemes ? 10 : 1) }
    }

    /// Batterie du protocole, sinon celle du service Bluetooth standard
    private var batterie: Int? {
        ble.etat.batterie ?? ble.etat.batterieStandard
    }

    private func distance(_ km: Double) -> String {
        km.formatted(.number.precision(.fractionLength(1))) + " km"
    }

    private var iconeBatterie: String {
        switch batterie ?? 100 {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    // MARK: - Écran connecté

    private var tableau: some View {
        ScrollView {
            VStack(spacing: 20) {
                etatConnexion

                JaugeVitesse(vitesse: vitesse,
                             maximum: Double(max(30, (ble.etat.limiteVitesse ?? 25) + 5)),
                             limite: ble.etat.limiteVitesse)
                    .frame(width: 290, height: 290)

                if ble.etat.derniereReception == nil && ble.connexion == .connecte {
                    bandeauDecodage(
                        "Connecté, mais aucune donnée reconnue pour l'instant. Ouvre l'analyseur de trames pour voir ce que la trottinette envoie.")
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(tuiles) { tuile in
                        TuileInfo(titre: tuile.id, valeur: tuile.valeur, icone: tuile.icone, alerte: tuile.alerte)
                    }
                }

                ficheAppareil
            }
            .padding()
        }
        .fondOVER()
    }

    // MARK: - Tuiles

    private struct Tuile: Identifiable {
        let id: String          // titre affiché
        let valeur: String?
        let icone: String
        var alerte = false
    }

    private var tuileBatterie: Tuile {
        Tuile(id: "Batterie", valeur: batterie.map { "\($0) %" }, icone: iconeBatterie, alerte: (batterie ?? 100) < 15)
    }

    /// La G2 n'envoie pas les mêmes informations que les anciens tableaux de bord
    private var tuiles: [Tuile] {
        if ble.profilActif?.codec == .g2 {
            return [
                tuileBatterie,
                Tuile(id: "Tension",
                      valeur: ble.etat.tension.map { $0.formatted(.number.precision(.fractionLength(1))) + " V" },
                      icone: "minus.plus.batteryblock"),
                Tuile(id: "Puissance", valeur: ble.etat.puissance.map { "\($0) W" }, icone: "bolt.fill"),
                Tuile(id: "Vitesse engagée", valeur: ble.etat.vitesseEngagee.map { "\($0)" }, icone: "dial.medium"),
                Tuile(id: "Limite", valeur: ble.etat.limiteVitesse.map { "\($0) km/h" }, icone: "gauge.with.dots.needle.100percent"),
                Tuile(id: "Frein", valeur: ble.etat.frein.map { $0 ? "Serré" : "Relâché" },
                      icone: "exclamationmark.brakesignal", alerte: ble.etat.frein == true),
                Tuile(id: "Régime moteur", valeur: ble.etat.regime.map { "\($0) tr/min" }, icone: "gearshape.2.fill")
            ]
        }
        return [
            tuileBatterie,
            Tuile(id: "Tension",
                  valeur: ble.etat.tension.map { $0.formatted(.number.precision(.fractionLength(1))) + " V" },
                  icone: "bolt.fill"),
            Tuile(id: "Trajet", valeur: trajet.map { distance($0) }, icone: "map"),
            Tuile(id: "Compteur total", valeur: odometre.map { distance($0) }, icone: "road.lanes"),
            Tuile(id: "Vitesse engagée", valeur: ble.etat.vitesseEngagee.map { "\($0)" }, icone: "dial.medium"),
            Tuile(id: "Phare", valeur: ble.etat.phare.map { $0 ? "Allumé" : "Éteint" }, icone: "lightbulb.fill"),
            Tuile(id: "Antivol", valeur: ble.etat.verrouillee.map { $0 ? "Verrouillée" : "Libre" }, icone: "lock.fill"),
            Tuile(id: "Défaut",
                  valeur: ble.etat.defaut ?? (ble.profilActif?.codec == .imoogoo && ble.etat.derniereReception != nil ? "Aucun" : nil),
                  icone: "exclamationmark.triangle.fill",
                  alerte: ble.etat.defaut != nil)
        ]
    }

    /// Pastille « connecté » + vitesse engagée
    private var etatConnexion: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(ble.etat.derniereReception == nil ? Palette.or : Color.green)
                .frame(width: 8, height: 8)
            Text(ble.etat.derniereReception == nil ? "CONNEXION ÉTABLIE" : "EN DIRECT")
                .font(.etiquetteOVER)
                .tracking(2)
                .foregroundStyle(Palette.texteSecondaire)
            Spacer()
            if let numero = ble.etat.vitesseEngagee {
                Text("VITESSE \(numero)")
                    .font(.etiquetteOVER)
                    .tracking(2)
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Palette.or))
            }
        }
    }

    private func bandeauDecodage(_ texte: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(texte, systemImage: "info.circle")
                .font(.callout)
                .foregroundStyle(Palette.texteSecondaire)
            NavigationLink {
                VueAnalyseur()
            } label: {
                Label("Ouvrir l'analyseur de trames", systemImage: "waveform.path.ecg")
                    .font(.callout.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .carteOVER()
    }

    private var ficheAppareil: some View {
        VStack(alignment: .leading, spacing: 8) {
            EtiquetteOVER("Appareil")
            if let code = ble.etat.codeModele {
                LabeledContent("Code modèle", value: "imoogoo-\(code)")
            }
            ForEach(["Fabricant", "Modèle", "Firmware", "Version matérielle", "Version logicielle", "Numéro de série"],
                    id: \.self) { cle in
                if let valeur = ble.etat.informations[cle] {
                    LabeledContent(cle, value: valeur)
                }
            }
            if ble.etat.informations["Firmware"] == nil, let firmware = ble.etat.firmware {
                LabeledContent("Firmware", value: firmware)
            }
            LabeledContent("Profil Bluetooth", value: ble.profilActif?.nom ?? "non reconnu")
            if let standard = ble.etat.batterieStandard, standard > 0 {
                LabeledContent("Batterie (service standard)", value: "\(standard) %")
            }
            if let accepte = ble.etat.codeAccepte {
                LabeledContent("Code d'appairage", value: accepte ? "accepté" : "refusé")
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .carteOVER()
    }
}

#Preview {
    VueTableauDeBord()
        .environment(GestionnaireBLE())
}

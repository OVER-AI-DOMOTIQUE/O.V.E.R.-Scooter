//
//  VueExplorateur.swift
//  O.V.E.R. Scooter
//
//  Outil d'analyse : services, caractéristiques, envoi brut et journal partageable.
//  Sert à découvrir le protocole d'un modèle que l'app ne connaît pas encore.
//

import Foundation
import SwiftUI

struct VueExplorateur: View {
    @Environment(GestionnaireBLE.self) private var ble
    @State private var saisieHex = ""
    @State private var saisieTexte = ""
    @State private var cible = ""          // "" = caractéristique d'écriture du profil

    private var destination: String? {
        cible.isEmpty ? nil : cible
    }

    var body: some View {
        @Bindable var ble = ble

        NavigationStack {
            List {
                Group {
                    Section {
                        NavigationLink {
                            VueAnalyseur()
                        } label: {
                            Label("Analyseur de trames", systemImage: "waveform.path.ecg")
                                .foregroundStyle(Palette.or)
                        }
                    }

                    Section("Connexion") {
                        LabeledContent("État", value: ble.connexion.libelle)
                        LabeledContent("Appareil", value: ble.nomAppareil ?? "—")
                        LabeledContent("Profil", value: ble.profilActif?.nom ?? "—")
                    }

                    Section {
                        Picker("Envoyer vers", selection: $cible) {
                            Text("Écriture du profil").tag("")
                            ForEach(ble.caracteristiques.filter { $0.peutEcrire && !$0.protegee }) { c in
                                Text("\(GestionnaireBLE.court(c.service)) / \(GestionnaireBLE.court(c.uuid))").tag(c.uuid)
                            }
                        }

                        TextField("Octets hex, ex. AA 07 06 01 AA BB", text: $saisieHex)
                            .font(.body.monospaced())
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                        HStack {
                            Button("Envoyer brut") {
                                let octets = TrameKukirin.octetsDepuisHex(saisieHex)
                                guard !octets.isEmpty else { return }
                                ble.envoyerDonnees(Data(octets), libelle: "Brut", versUUID: destination)
                            }
                            Spacer()
                            Button("Encadrer AA…BB") {
                                let octets = TrameKukirin.octetsDepuisHex(saisieHex)
                                guard !octets.isEmpty else { return }
                                ble.envoyerDonnees(TrameKukirin.construire(octets), libelle: "Trame", versUUID: destination)
                            }
                        }
                        .buttonStyle(.bordered)

                        TextField("Commande texte, ex. GETDEVID", text: $saisieTexte)
                            .font(.body.monospaced())
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                        HStack {
                            Button("Envoyer le texte") {
                                guard !saisieTexte.isEmpty else { return }
                                ble.envoyerDonnees(TrameKukirin.texte(saisieTexte), libelle: "Texte", versUUID: destination)
                            }
                            Spacer()
                            if ble.commandesDisponibles {
                                Button("Identifier") { ble.envoyer(.identifiant) }
                                Button("Version") { ble.envoyer(.version) }
                            }
                        }
                        .buttonStyle(.bordered)
                    } header: {
                        Text("Envoyer")
                    } footer: {
                        Text("« Encadrer » ajoute AA au début, puis le XOR et BB à la fin. Le service de mise à jour du firmware est bloqué en écriture.")
                    }
                    .disabled(!ble.connexion.estActif)

                    Section("Services et caractéristiques") {
                        if ble.caracteristiques.isEmpty {
                            Text("Connecte un appareil pour voir son contenu.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(ble.caracteristiques) { c in
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(c.uuid)
                                        .font(.caption.monospaced())
                                    Text("Service \(GestionnaireBLE.court(c.service)) · \(c.proprietes)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    if c.protegee {
                                        Label("Mise à jour du firmware — protégé", systemImage: "lock.shield")
                                            .font(.caption2)
                                            .foregroundStyle(Palette.rouge)
                                    }
                                    if let valeur = c.derniereValeur {
                                        Text(valeur)
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(Palette.or)
                                            .textSelection(.enabled)
                                    }
                                }
                                Spacer()
                                if c.peutNotifier && !c.protegee {
                                    Button(c.abonne ? "Arrêter" : "Écouter") {
                                        ble.basculerAbonnement(uuid: c.uuid)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                                if c.proprietes.contains("lecture") {
                                    Button("Lire") { ble.lire(uuid: c.uuid) }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                }
                            }
                        }
                    }

                    Section {
                        Toggle("Journal détaillé (toutes les trames reçues)", isOn: $ble.journalDetaille)
                        ForEach(Array(ble.journal.suffix(250).reversed())) { entree in
                            LigneJournal(entree: entree)
                        }
                    } header: {
                        HStack {
                            Text("Journal")
                            Spacer()
                            ShareLink(item: ble.journalTexte) {
                                Image(systemName: "square.and.arrow.up")
                            }
                            Button("Vider") { ble.viderJournal() }
                                .padding(.leading, 8)
                        }
                    }
                }
                .ligneOVER()
            }
            .fondOVER()
            .navigationTitle("Explorateur")
        }
    }
}

#Preview {
    VueExplorateur()
        .environment(GestionnaireBLE())
}

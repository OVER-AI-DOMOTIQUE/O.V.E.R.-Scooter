//
//  VueConnexion.swift
//  O.V.E.R. Scooter
//
//  Recherche de la trottinette et choix de l'appareil.
//

import Foundation
import SwiftUI
import CoreBluetooth

struct VueConnexion: View {
    @Environment(GestionnaireBLE.self) private var ble
    @State private var afficherTous = false

    /// Trottinettes probables d'abord, puis les plus proches
    private var appareilsAffiches: [AppareilDecouvert] {
        ble.appareils
            .filter { $0.probable || (afficherTous && $0.aUnNom) }
            .sorted { ($0.probable ? 1 : 0, $0.rssi) > ($1.probable ? 1 : 0, $1.rssi) }
    }

    private var messageEtat: String {
        switch ble.etatBluetooth {
        case .poweredOff: return "Active le Bluetooth pour trouver ta trottinette"
        case .unauthorized: return "Autorise le Bluetooth dans Réglages › O.V.E.R. Scooter"
        case .unsupported: return "Cet appareil ne gère pas le Bluetooth basse consommation"
        default: break
        }
        switch ble.connexion {
        case .connexion, .decouverte, .reconnexion: return ble.connexion.libelle
        default: return ble.enRecherche ? "Recherche de ta KuKirin…" : "Aucune trottinette connectée"
        }
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 18) {
                    TitreMarque()
                        .padding(.top, 8)
                    LogoScooter(taille: 128)
                        .phaseAnimator([1.0, 0.55]) { logo, phase in
                            logo.opacity(ble.enRecherche || ble.connexion.estEnCours ? phase : 1)
                        } animation: { _ in
                            .easeInOut(duration: 0.9)
                        }
                    VStack(spacing: 6) {
                        Text(messageEtat)
                            .font(.titreOVER)
                            .multilineTextAlignment(.center)
                        Text("KUKIRIN G2 · G3 · G4")
                            .font(.etiquetteOVER)
                            .tracking(2)
                            .foregroundStyle(Palette.or)
                    }

                    if ble.connexion.estEnCours {
                        ProgressView()
                            .tint(Palette.or)
                        Button("Annuler", role: .cancel) { ble.deconnecter() }
                            .buttonStyle(.bordered)
                    } else {
                        Button {
                            if ble.enRecherche { ble.arreterRecherche() } else { ble.lancerRecherche() }
                        } label: {
                            Label(ble.enRecherche ? "Arrêter la recherche" : "Rechercher ma KuKirin",
                                  systemImage: "dot.radiowaves.left.and.right")
                                .font(.titreOVER)
                                .foregroundStyle(Color.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.or)
                        .controlSize(.large)
                        .disabled(ble.etatBluetooth != .poweredOn)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical)
                .listRowBackground(Color.clear)
            }

            if !appareilsAffiches.isEmpty {
                Section {
                    ForEach(appareilsAffiches) { appareil in
                        Button {
                            ble.connecter(a: appareil.id)
                        } label: {
                            LigneAppareil(appareil: appareil)
                        }
                    }
                } header: {
                    EtiquetteOVER("Appareils trouvés")
                }
                .ligneOVER()
            } else if ble.enRecherche || !ble.appareils.isEmpty {
                Section {
                    Text(afficherTous
                         ? "Aucun appareil nommé pour l'instant."
                         : "Aucune trottinette reconnue pour l'instant. Si ta trottinette a un nom inattendu, active « Afficher tous les appareils ».")
                        .font(.callout)
                        .foregroundStyle(Palette.texteSecondaire)
                }
                .ligneOVER()
            }

            Section {
                Toggle("Afficher tous les appareils", isOn: $afficherTous)
            } footer: {
                Text("Compatible KuKirin G2, G3 et G4 (testé sur G2 2026). Allume la trottinette et approche ton iPhone du guidon : une seule app à la fois peut s'y connecter.")
            }
            .ligneOVER()
        }
        .fondOVER()
    }
}

#Preview {
    VueConnexion()
        .environment(GestionnaireBLE())
}

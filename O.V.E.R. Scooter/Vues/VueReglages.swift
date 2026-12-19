//
//  VueReglages.swift
//  O.V.E.R. Scooter
//
//  Réglages de l'app (pas de la trottinette).
//

import Foundation
import SwiftUI

struct VueReglages: View {
    @Environment(GestionnaireBLE.self) private var ble
    @AppStorage("connexionAuto") private var connexionAuto = true
    @AppStorage("codeAppairage") private var codeAppairage = ""
    @AppStorage("vitesseEnDixiemes") private var vitesseEnDixiemes = false
    @AppStorage("distancesEnDixiemes") private var distancesEnDixiemes = false
    @AppStorage(GuideVocal.cleVoixOVER) private var voixOVER = true
    @AppStorage(PauseMusique.cleActive) private var pauseMusique = false
    @State private var confirmerOubli = false
    @State private var apercuVoix = GuideVocal()

    private var version: String {
        let infos = Bundle.main.infoDictionary
        let numero = infos?["CFBundleShortVersionString"] as? String ?? "—"
        let build = infos?["CFBundleVersion"] as? String ?? "—"
        return "\(numero) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        Toggle("Connexion automatique", isOn: $connexionAuto)
                    } footer: {
                        Text("Se reconnecte tout seul à ta dernière trottinette dès qu'elle est allumée et à portée.")
                    }

                    Section {
                        Toggle("Voix O.V.E.R. (test)", isOn: $voixOVER)
                        Button {
                            apercuVoix.ecouter(.manoeuvre(distance: 200, consigne: "Tournez à droite"))
                        } label: {
                            Label("Écouter", systemImage: "speaker.wave.2.fill")
                        }
                    } header: {
                        Text("Voix du guidage")
                    } footer: {
                        Text(voixOVER
                             ? "La voix de l'app annonce les manœuvres. Les consignes rares sont lues par la voix française d'Apple."
                             : "Voix française d'Apple (\(apercuVoix.nomVoix)). Pour une voix plus naturelle, télécharge une voix Premium dans Réglages › Accessibilité › Contenu énoncé › Voix › Français.")
                    }

                    Section {
                        Toggle("Couper la musique à l'arrêt", isOn: $pauseMusique)
                    } header: {
                        Text("En roulant")
                    } footer: {
                        Text("Sous 6 km/h pendant 2 s, la musique se met en pause ; elle reprend dès 6 km/h, ou quand la trottinette se déconnecte. Marche avec l'app ouverte (l'écran reste allumé tant que la trottinette est connectée).")
                    }

                    Section {
                        TextField("6 chiffres (facultatif)", text: $codeAppairage)
                            .keyboardType(.numberPad)
                            .onChange(of: codeAppairage) { _, saisie in
                                let filtre = String(saisie.filter { $0.isNumber }.prefix(6))
                                if filtre != saisie { codeAppairage = filtre }
                            }
                    } header: {
                        Text("Code d'appairage")
                    } footer: {
                        Text("Certains tableaux de bord attendent un code à la connexion. Laisse vide si l'app officielle ne t'en a jamais demandé.")
                    }

                    Section {
                        Toggle("Vitesse reçue en dixièmes", isOn: $vitesseEnDixiemes)
                        Toggle("Distances reçues en dixièmes", isOn: $distancesEnDixiemes)
                    } header: {
                        Text("Étalonnage")
                    } footer: {
                        Text("Compare avec l'écran de la trottinette : si l'app affiche 10 fois trop, active l'option correspondante.")
                    }

                    Section {
                        Button("Oublier ma trottinette", role: .destructive) {
                            confirmerOubli = true
                        }
                    }

                    Section("À propos") {
                        HStack(spacing: 14) {
                            LogoScooter(taille: 56)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("O.V.E.R. Scooter")
                                    .font(.titreOVER)
                                Text("Version \(version)")
                                    .font(.caption)
                                    .foregroundStyle(Palette.texteSecondaire)
                            }
                        }
                        .padding(.vertical, 4)
                        NavigationLink("Politique de confidentialité") {
                            VuePolitiqueConfidentialite()
                        }
                        Link("iaover.fr", destination: URL(string: "https://iaover.fr")!)
                        Text("Application de la famille O.V.E.R., indépendante et non affiliée à KuKirin. Respecte le code de la route : 25 km/h maximum sur la voie publique. Fixe ton téléphone sur un support : en roulant, il est interdit de le tenir en main ou de porter des écouteurs.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .ligneOVER()
            }
            .fondOVER()
            .navigationTitle("Réglages")
            .confirmationDialog("Oublier ta trottinette ?", isPresented: $confirmerOubli, titleVisibility: .visible) {
                Button("Oublier", role: .destructive) { ble.oublierTrottinette() }
            } message: {
                Text("L'app ne s'y reconnectera plus automatiquement.")
            }
        }
    }
}

#Preview {
    VueReglages()
        .environment(GestionnaireBLE())
}

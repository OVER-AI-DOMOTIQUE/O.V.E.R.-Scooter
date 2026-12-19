//
//  ContentView.swift
//  O.V.E.R. Scooter
//
//  Navigation principale de l'app.
//

import SwiftUI

struct ContentView: View {
    @Environment(GestionnaireBLE.self) private var ble

    var body: some View {
        TabView {
            Tab("Tableau de bord", systemImage: "gauge.with.dots.needle.67percent") {
                VueTableauDeBord()
            }
            Tab("Trajet", systemImage: "map.fill") {
                VueTrajet()
            }
            Tab("Commandes", systemImage: "square.grid.2x2.fill") {
                VueCommandes()
            }
            Tab("Explorateur", systemImage: "antenna.radiowaves.left.and.right") {
                VueExplorateur()
            }
            Tab("Réglages", systemImage: "gearshape.fill") {
                VueReglages()
            }
        }
        .tint(Palette.or)
        .preferredColorScheme(.dark)
        // écran toujours allumé tant qu'une trottinette est connectée
        .onChange(of: ble.connexion, initial: true) { _, connexion in
            EcranAllume.suivreConnexion(connexion)
        }
        // après quelques trajets, propose de noter l'app (jamais en roulant)
        .background { SuiviAvis() }
        // réglage « Couper la musique à l'arrêt »
        .background { SuiviMusique() }
    }
}

#Preview {
    let carnet = CarnetTrajets()
    ContentView()
        .environment(GestionnaireBLE())
        .environment(carnet)
        .environment(EnregistreurTrajet(carnet: carnet))
}

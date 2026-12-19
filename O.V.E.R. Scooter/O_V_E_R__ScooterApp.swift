//
//  O_V_E_R__ScooterApp.swift
//  O.V.E.R. Scooter
//
//  Created by Jessy Freytag on 11/12/2026.
//

import SwiftUI

@main
struct O_V_E_R__ScooterApp: App {
    /// Un seul gestionnaire Bluetooth pour toute l'app
    @State private var ble = GestionnaireBLE()
    /// Trajets enregistrés : créés une seule fois, au lancement
    @State private var carnet: CarnetTrajets
    @State private var enregistreur: EnregistreurTrajet

    init() {
        ThemeOVER.configurerApparence()
        let carnet = CarnetTrajets()
        _carnet = State(initialValue: carnet)
        _enregistreur = State(initialValue: EnregistreurTrajet(carnet: carnet))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(ble)
                .environment(carnet)
                .environment(enregistreur)
                // Dynamic Island et écran verrouillé pendant la connexion
                .onAppear { GestionnaireActivite.partage.suivre(ble) }
        }
    }
}

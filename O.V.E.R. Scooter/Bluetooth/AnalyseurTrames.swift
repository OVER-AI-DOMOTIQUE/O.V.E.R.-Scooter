//
//  AnalyseurTrames.swift
//  O.V.E.R. Scooter
//
//  Aide au décodage d'un protocole inconnu : regroupe les notifications par type,
//  repère les octets qui bougent et enregistre des sessions avec des repères
//  (« phare allumé », « frein »…) pour comprendre à quoi sert chaque octet.
//

import Foundation
import Observation

/// Un type de trame = une caractéristique + un premier octet
struct TypeTrame: Identifiable {
    let id: String
    let caracteristique: String
    let entete: UInt8
    var octets: [UInt8]
    var nbChangements: [Int]
    var dernierChangement: [Date?]
    var compte: Int
    var dernierRecu: Date
}

@Observable
final class AnalyseurTrames {
    private(set) var types: [TypeTrame] = []
    private(set) var enregistrement = false
    private(set) var debutSession: Date?
    private(set) var nbLignesSession = 0
    private(set) var dernierRepere: String?
    /// Fichier texte écrit à l'arrêt de la session, prêt à partager
    private(set) var fichierSession: URL?

    @ObservationIgnored private var lignes: [String] = []
    @ObservationIgnored private var nomAppareil = "—"

    /// Limite de sécurité pour ne pas remplir la mémoire
    private let maxLignes = 50_000
    private let maxTypes = 24

    func recevoir(caracteristique: String, donnees: Data, date: Date = .now) {
        let octets = [UInt8](donnees)
        guard let premier = octets.first else { return }

        if enregistrement, lignes.count < maxLignes {
            lignes.append("\(horodatage(date));\(caracteristique);\(donnees.hex)")
            nbLignesSession = lignes.count
        }

        let cle = "\(caracteristique)·\(String(format: "%02X", premier))·\(octets.count)"
        if let i = types.firstIndex(where: { $0.id == cle }) {
            var type = types[i]
            for position in octets.indices where position < type.octets.count && type.octets[position] != octets[position] {
                type.nbChangements[position] += 1
                type.dernierChangement[position] = date
            }
            type.octets = octets
            type.compte += 1
            type.dernierRecu = date
            types[i] = type
        } else if types.count < maxTypes {
            types.append(TypeTrame(id: cle, caracteristique: caracteristique, entete: premier, octets: octets,
                                   nbChangements: Array(repeating: 0, count: octets.count),
                                   dernierChangement: Array(repeating: nil, count: octets.count),
                                   compte: 1, dernierRecu: date))
        }
    }

    // MARK: - Sessions

    func demarrerSession(appareil: String?) {
        lignes = []
        nomAppareil = appareil ?? "—"
        debutSession = .now
        nbLignesSession = 0
        dernierRepere = nil
        fichierSession = nil
        enregistrement = true
        // on repart des compteurs à zéro pour voir ce qui bouge pendant la session
        for i in types.indices {
            types[i].nbChangements = Array(repeating: 0, count: types[i].octets.count)
            types[i].dernierChangement = Array(repeating: nil, count: types[i].octets.count)
        }
    }

    func arreterSession() {
        enregistrement = false
        let formateur = DateFormatter()
        formateur.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let horodatage = formateur.string(from: debutSession ?? .now)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("session-scooter-\(horodatage).txt")
        do {
            try texteSession.write(to: url, atomically: true, encoding: .utf8)
            fichierSession = url
        } catch {
            fichierSession = nil
        }
    }

    func ajouterRepere(_ texte: String) {
        let propre = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard enregistrement, !propre.isEmpty else { return }
        lignes.append("\(horodatage(.now));REPERE;\(propre)")
        nbLignesSession = lignes.count
        dernierRepere = propre
    }

    func reinitialiser() {
        types.removeAll()
        lignes.removeAll()
        nbLignesSession = 0
        enregistrement = false
        debutSession = nil
        dernierRepere = nil
        fichierSession = nil
    }

    /// Session prête à partager : une ligne par notification ou repère
    var texteSession: String {
        var entete = ["# O.V.E.R. Scooter — session d'analyse",
                      "# appareil : \(nomAppareil)",
                      "# début : \((debutSession ?? .now).formatted(date: .numeric, time: .standard))",
                      "# types de trames :"]
        entete += types.map {
            "#   \($0.caracteristique) \(String(format: "%02X", $0.entete)) (\($0.octets.count) octets) × \($0.compte) — dernière : \(Data($0.octets).hex)"
        }
        entete.append("secondes;caracteristique;octets")
        return (entete + lignes).joined(separator: "\n")
    }

    private func horodatage(_ date: Date) -> String {
        let secondes = date.timeIntervalSince(debutSession ?? date)
        return String(format: "%.3f", secondes)
    }
}

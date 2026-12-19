//
//  ProfilsGATT.swift
//  O.V.E.R. Scooter
//
//  Familles de services Bluetooth (GATT) reconnues sur les tableaux de bord KuKirin.
//

import CoreBluetooth

/// Façon de décoder ce que la trottinette envoie
enum TypeCodec {
    /// Protocole des tableaux de bord « imoogoo » (app officielle KuKirin) :
    /// trames binaires AA … XOR BB + commandes texte façon AT
    case imoogoo
    /// Tableau de bord des G2 récentes : service FFF0, trames de 20 octets (décodage en cours)
    case g2
    /// Service inconnu : on écoute et on analyse, sans rien décoder
    case experimental
}

/// Un profil = un service + sa caractéristique d'écriture + sa caractéristique de notification
struct ProfilGATT: Identifiable {
    let id: String
    let nom: String
    let service: CBUUID
    /// nil = choisie d'après les propriétés des caractéristiques
    let ecriture: CBUUID?
    let notification: CBUUID?
    let codec: TypeCodec
}

enum CatalogueProfils {
    /// Les trois familles interchangeables du protocole imoogoo.
    /// C'est la caractéristique d'écriture présente qui indique le type du tableau de bord.
    static let imoogoo: [ProfilGATT] = [
        ProfilGATT(id: "type1", nom: "KuKirin type 1",
                   service: CBUUID(string: "9546BDC0-60BA-11E9-8647-0002A5D5C51B"),
                   ecriture: CBUUID(string: "9546BDC1-60BA-11E9-8647-0002A5D5C51B"),
                   notification: CBUUID(string: "9546BDC4-60BA-11E9-8647-0002A5D5C51B"),
                   codec: .imoogoo),
        ProfilGATT(id: "type2", nom: "KuKirin type 2",
                   service: CBUUID(string: "B1B99CA0-98E7-11E9-80FE-0002A5D5C51B"),
                   ecriture: CBUUID(string: "B1B99CA1-98E7-11E9-80FE-0002A5D5C51B"),
                   notification: CBUUID(string: "B1B99CA4-98E7-11E9-80FE-0002A5D5C51B"),
                   codec: .imoogoo),
        ProfilGATT(id: "type3", nom: "KuKirin type 3",
                   service: CBUUID(string: "331023C0-FDCB-11E8-8EB2-0002A5D5C51B"),
                   ecriture: CBUUID(string: "331023C1-FDCB-11E8-8EB2-0002A5D5C51B"),
                   notification: CBUUID(string: "331023C4-FDCB-11E8-8EB2-0002A5D5C51B"),
                   codec: .imoogoo)
    ]

    /// G2 2026 : FFF1 = écriture sans réponse, FFF2 = notification (relevé sur une G2 2026 réelle)
    static let fff0 = ProfilGATT(id: "fff0", nom: "KuKirin G2 / G3 / G4",
                                 service: CBUUID(string: "FFF0"),
                                 ecriture: CBUUID(string: "FFF1"),
                                 notification: CBUUID(string: "FFF2"),
                                 codec: .g2)

    static var tous: [ProfilGATT] { imoogoo + [fff0] }

    /// Service de mise à jour du firmware (TI OAD) présent sur la G2 : on n'y écrit JAMAIS
    static let serviceMiseAJour = "F000FFC0-0451-4000-B000-000000000000"
    static let prefixeMiseAJour = "F000FFC"

    /// Services standards à ignorer quand on cherche un canal « type UART »
    static let servicesStandards: Set<String> = ["1800", "1801", "180A", "180F", "FE59", serviceMiseAJour]

    /// Morceaux de nom qui trahissent une trottinette KuKirin / Kugoo
    static let indicesNom = ["imoogoo", "kukirin", "kugoo", "kirin"]
    /// Noms annoncés tels quels par certains tableaux de bord
    static let nomsExacts: Set<String> = ["g2", "g2 pro", "g2 max", "g2 master",
                                          "g3", "g3 pro", "g3 max", "g4", "g4 pro", "g4 max"]

    // MARK: - Caractéristiques Bluetooth standards

    /// Niveau de batterie (service 180F)
    static let niveauBatterie = "2A19"

    /// Informations sur l'appareil (service 180A) lues en texte
    static let informations: [String: String] = [
        "2A29": "Fabricant",
        "2A24": "Modèle",
        "2A25": "Numéro de série",
        "2A27": "Version matérielle",
        "2A26": "Firmware",
        "2A28": "Version logicielle"
    ]

    /// Toutes les caractéristiques du service 180A (on ne les envoie pas à l'analyseur)
    static let caracteristiquesInformations: Set<String> =
        ["2A29", "2A24", "2A25", "2A27", "2A26", "2A28", "2A23", "2A2A", "2A50"]
}

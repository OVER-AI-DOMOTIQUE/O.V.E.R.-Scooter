//
//  GestionnaireBLE.swift
//  O.V.E.R. Scooter
//
//  Recherche, connexion, découverte du profil, envoi des commandes et réception de la télémétrie.
//  Le CBCentralManager tourne sur la file principale : les rappels CoreBluetooth arrivent donc
//  sur le MainActor, où vit tout l'état de l'app.
//

import CoreBluetooth
import Foundation
import Observation

/// Appareil Bluetooth vu pendant la recherche
struct AppareilDecouvert: Identifiable {
    let id: UUID
    var nom: String
    var rssi: Int
    var probable: Bool      // ressemble à une trottinette KuKirin
    var aUnNom: Bool
}

enum EtatConnexion: Equatable {
    case deconnecte
    case connexion
    case decouverte
    case connecte
    case reconnexion

    var libelle: String {
        switch self {
        case .deconnecte: return "Déconnecté"
        case .connexion: return "Connexion…"
        case .decouverte: return "Lecture de la trottinette…"
        case .connecte: return "Connecté"
        case .reconnexion: return "En attente de la trottinette…"
        }
    }

    /// Une trottinette répond
    var estActif: Bool { self == .connecte }

    var estEnCours: Bool { self == .connexion || self == .decouverte || self == .reconnexion }
}

/// Une caractéristique vue dans l'explorateur
struct CaracteristiqueExploree: Identifiable {
    let id: String
    let uuid: String
    let service: String
    let proprietes: String
    let peutEcrire: Bool
    let peutNotifier: Bool
    /// Service de mise à jour du firmware : écriture interdite
    let protegee: Bool
    var abonne: Bool
    var derniereValeur: String?
}

struct EntreeJournal: Identifiable {
    enum Sens { case envoi, reception, systeme, erreur }

    let id = UUID()
    let date: Date
    let sens: Sens
    let texte: String
}

@Observable
final class GestionnaireBLE: NSObject {

    // MARK: - État observé par les vues

    private(set) var etatBluetooth: CBManagerState = .unknown
    private(set) var enRecherche = false
    private(set) var appareils: [AppareilDecouvert] = []
    private(set) var connexion: EtatConnexion = .deconnecte
    private(set) var nomAppareil: String?
    private(set) var profilActif: ProfilGATT?
    private(set) var caracteristiques: [CaracteristiqueExploree] = []
    private(set) var journal: [EntreeJournal] = []
    var etat = EtatTrottinette()
    var journalDetaille = false
    /// Outil de décodage des trames inconnues (observable lui-même)
    let analyseur = AnalyseurTrames()

    /// Commandes des anciens tableaux de bord KuKirin (protocole imoogoo)
    var commandesDisponibles: Bool {
        connexion == .connecte && profilActif?.codec == .imoogoo
    }

    /// Commandes F0 4C du tableau de bord G2
    var commandesG2Disponibles: Bool {
        connexion == .connecte && profilActif?.codec == .g2
    }

    /// Vitesse 1, 2 ou 3 demandée, en attente de confirmation par la télémétrie
    private(set) var vitesseDemandee: Int?

    // MARK: - Interne

    @ObservationIgnored private var central: CBCentralManager!
    @ObservationIgnored private var peripherique: CBPeripheral?
    @ObservationIgnored private var caracEcriture: CBCharacteristic?
    @ObservationIgnored private var caracNotification: CBCharacteristic?
    @ObservationIgnored private var tampon = TamponReception()
    @ObservationIgnored private var servicesEnAttente = 0
    @ObservationIgnored private var initialisationFaite = false
    @ObservationIgnored private var deconnexionVoulue = false
    @ObservationIgnored private var fileEcriture: [EcriturePrevue] = []
    @ObservationIgnored private var ecritureEnCours = false
    @ObservationIgnored private var jetonEcriture = 0
    @ObservationIgnored private var tacheRecherche: Task<Void, Never>?

    private struct EcriturePrevue {
        let donnees: Data
        let cible: CBCharacteristic
        let libelle: String
    }

    // Clés des préférences (mêmes chaînes que les @AppStorage des vues)
    private let cleDerniereTrottinette = "derniereTrottinette"
    private let cleConnexionAuto = "connexionAuto"
    private let cleCodeAppairage = "codeAppairage"
    // derniers réglages G2 envoyés (la trottinette ne les renvoie pas)
    private let cleG2Regulateur = "g2.regulateur"
    private let cleG2DemarrageSansPoussee = "g2.demarrageSansPoussee"
    private let cleG2Miles = "g2.miles"

    override init() {
        super.init()
        UserDefaults.standard.register(defaults: [cleConnexionAuto: true])
        central = CBCentralManager(delegate: self, queue: nil)
        if !TrameKukirin.autoTestReussi {
            ajouterJournal(.erreur, "Auto-test des trames ÉCHOUÉ : ne pas se fier aux commandes")
        }
    }

    // MARK: - Recherche

    func lancerRecherche() {
        guard etatBluetooth == .poweredOn else {
            ajouterJournal(.erreur, "Bluetooth indisponible")
            return
        }
        appareils.removeAll()
        enRecherche = true
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        ajouterJournal(.systeme, "Recherche des trottinettes…")

        tacheRecherche?.cancel()
        tacheRecherche = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            self?.arreterRecherche()
        }
    }

    func arreterRecherche() {
        tacheRecherche?.cancel()
        tacheRecherche = nil
        if central.isScanning { central.stopScan() }
        enRecherche = false
    }

    private func appareilDecouvert(id: UUID, nom: String?, services: [String], rssi: Int) {
        let nomAffiche = nom ?? "Appareil sans nom"
        let minuscule = nomAffiche.lowercased()
        let servicesConnus = Set(CatalogueProfils.tous.map { $0.service.uuidString })
        let probable = CatalogueProfils.indicesNom.contains { minuscule.contains($0) }
            || CatalogueProfils.nomsExacts.contains(minuscule)
            || services.contains { servicesConnus.contains($0) }
        let puissance = rssi == 127 ? -100 : rssi   // 127 = puissance inconnue

        if let i = appareils.firstIndex(where: { $0.id == id }) {
            appareils[i].rssi = puissance
            if nom != nil {
                appareils[i].nom = nomAffiche
                appareils[i].aUnNom = true
            }
            if probable { appareils[i].probable = true }
        } else {
            appareils.append(AppareilDecouvert(id: id, nom: nomAffiche, rssi: puissance,
                                               probable: probable, aUnNom: nom != nil))
        }
    }

    // MARK: - Connexion

    func connecter(a id: UUID) {
        arreterRecherche()
        guard let p = central.retrievePeripherals(withIdentifiers: [id]).first else {
            ajouterJournal(.erreur, "Appareil introuvable, relance la recherche")
            return
        }
        demarrerConnexion(p)
    }

    private func demarrerConnexion(_ p: CBPeripheral) {
        reinitialiserSession()
        deconnexionVoulue = false
        peripherique = p
        p.delegate = self
        nomAppareil = p.name
        connexion = .connexion
        ajouterJournal(.systeme, "Connexion à \(p.name ?? "l'appareil")…")
        central.connect(p, options: nil)
    }

    func deconnecter() {
        deconnexionVoulue = true
        if let p = peripherique {
            central.cancelPeripheralConnection(p)
        }
        // une connexion en attente ne déclenche pas toujours le rappel de déconnexion
        if connexion != .connecte {
            nettoyerLiaison()
            peripherique = nil
            connexion = .deconnecte
        }
    }

    func oublierTrottinette() {
        UserDefaults.standard.removeObject(forKey: cleDerniereTrottinette)
        deconnecter()
        ajouterJournal(.systeme, "Trottinette oubliée")
    }

    /// Remet à zéro tout ce qui dépend de la trottinette connectée
    private func reinitialiserSession() {
        nettoyerLiaison()
        etat = EtatTrottinette()
        caracteristiques = []
        profilActif = nil
        nomAppareil = nil
        vitesseDemandee = nil
        analyseur.reinitialiser()
    }

    /// Oublie les caractéristiques et la file d'écriture (garde les dernières valeurs affichées)
    private func nettoyerLiaison() {
        caracEcriture = nil
        caracNotification = nil
        tampon.vider()
        fileEcriture.removeAll()
        ecritureEnCours = false
        servicesEnAttente = 0
        initialisationFaite = false
    }

    // MARK: - Rappels (déjà sur le MainActor)

    private func surChangementEtat(_ nouvelEtat: CBManagerState) {
        etatBluetooth = nouvelEtat
        guard nouvelEtat == .poweredOn else {
            enRecherche = false
            if connexion != .deconnecte {
                nettoyerLiaison()
                connexion = .deconnecte
            }
            return
        }
        // connexion automatique à la dernière trottinette
        if UserDefaults.standard.bool(forKey: cleConnexionAuto),
           connexion == .deconnecte,
           let texte = UserDefaults.standard.string(forKey: cleDerniereTrottinette),
           let id = UUID(uuidString: texte),
           let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            ajouterJournal(.systeme, "Connexion automatique à la dernière trottinette")
            demarrerConnexion(p)
        }
    }

    private func surConnexion() {
        guard let p = peripherique else { return }
        connexion = .decouverte
        nomAppareil = p.name ?? nomAppareil
        UserDefaults.standard.set(p.identifier.uuidString, forKey: cleDerniereTrottinette)
        ajouterJournal(.systeme, "Connecté, découverte des services…")
        p.discoverServices(nil)
    }

    private func surEchecConnexion(_ message: String?) {
        ajouterJournal(.erreur, "Échec de connexion : \(message ?? "raison inconnue")")
        nettoyerLiaison()
        peripherique = nil
        connexion = .deconnecte
    }

    private func surDeconnexion(_ message: String?) {
        nettoyerLiaison()
        if deconnexionVoulue || !UserDefaults.standard.bool(forKey: cleConnexionAuto) {
            peripherique = nil
            connexion = .deconnecte
            ajouterJournal(.systeme, "Déconnecté")
        } else if let p = peripherique {
            // iOS garde la demande ouverte : la trottinette se reconnecte dès qu'elle revient à portée
            connexion = .reconnexion
            ajouterJournal(.systeme, "Connexion perdue (\(message ?? "hors de portée")), reconnexion automatique…")
            central.connect(p, options: nil)
        }
    }

    private func surServicesDecouverts(_ message: String?) {
        guard let p = peripherique else { return }
        if let message { ajouterJournal(.erreur, "Services : \(message)") }
        let services = p.services ?? []
        servicesEnAttente = services.count
        if services.isEmpty {
            finaliserDecouverte()
            return
        }
        for service in services {
            p.discoverCharacteristics(nil, for: service)
        }
    }

    private func surCaracteristiquesDecouvertes() {
        servicesEnAttente -= 1
        if servicesEnAttente == 0 { finaliserDecouverte() }
    }

    private func finaliserDecouverte() {
        guard let p = peripherique else { return }
        let services = p.services ?? []

        // inventaire complet pour l'explorateur
        caracteristiques = services.flatMap { service in
            (service.characteristics ?? []).map { c in
                CaracteristiqueExploree(
                    id: service.uuid.uuidString + "/" + c.uuid.uuidString,
                    uuid: c.uuid.uuidString,
                    service: service.uuid.uuidString,
                    proprietes: Self.decrire(c.properties),
                    peutEcrire: Self.peutEcrire(c),
                    peutNotifier: Self.peutNotifier(c),
                    protegee: Self.estProtegee(c),
                    abonne: c.isNotifying,
                    derniereValeur: nil)
            }
        }
        ajouterJournal(.systeme, "\(services.count) service(s), \(caracteristiques.count) caractéristique(s)")
        lireServicesStandards()

        // 1) protocole imoogoo (app officielle)
        for profil in CatalogueProfils.imoogoo {
            if let service = services.first(where: { $0.uuid == profil.service }),
               let ecriture = service.characteristics?.first(where: { $0.uuid == profil.ecriture }) {
                let notification = service.characteristics?.first(where: { $0.uuid == profil.notification })
                activerProfil(profil, ecriture: ecriture, notification: notification)
                return
            }
        }

        // 2) FFF0 en priorité, puis n'importe quel service avec écriture + notification
        let fff0 = CatalogueProfils.fff0.service
        let candidats = services.filter { $0.uuid == fff0 }
            + services.filter { $0.uuid != fff0 && !CatalogueProfils.servicesStandards.contains($0.uuid.uuidString) }
        for service in candidats {
            let liste = service.characteristics ?? []
            let ecriture = liste.first { $0.uuid == CatalogueProfils.fff0.ecriture && Self.peutEcrire($0) }
                ?? liste.first { Self.peutEcrire($0) && !Self.estProtegee($0) }
            let notification = liste.first { $0.uuid == CatalogueProfils.fff0.notification && Self.peutNotifier($0) }
                ?? liste.first { Self.peutNotifier($0) }
            if let ecriture, let notification {
                let profil = service.uuid == fff0
                    ? CatalogueProfils.fff0
                    : ProfilGATT(id: "generique", nom: "Générique \(service.uuid.uuidString) (expérimental)",
                                 service: service.uuid, ecriture: ecriture.uuid,
                                 notification: notification.uuid, codec: .experimental)
                activerProfil(profil, ecriture: ecriture, notification: notification)
                return
            }
        }

        // 3) rien de reconnu : on reste connecté pour analyser l'appareil
        connexion = .connecte
        ajouterJournal(.erreur, "Aucun profil KuKirin reconnu : ouvre l'Explorateur pour analyser l'appareil")
    }

    private func activerProfil(_ profil: ProfilGATT, ecriture: CBCharacteristic, notification: CBCharacteristic?) {
        profilActif = profil
        caracEcriture = ecriture
        caracNotification = notification
        connexion = .connecte
        ajouterJournal(.systeme, "Profil : \(profil.nom)")
        if profil.codec == .g2 { chargerReglagesG2() }
        if let notification, let p = peripherique {
            p.setNotifyValue(true, for: notification)
        } else {
            sequenceInitiale()
        }
    }

    /// Batterie standard (180F) et fiche de l'appareil (180A), quand la trottinette les propose
    private func lireServicesStandards() {
        guard let p = peripherique else { return }
        for c in Self.toutesCaracteristiques(p) {
            let uuid = c.uuid.uuidString
            if CatalogueProfils.informations[uuid] != nil, c.properties.contains(.read) {
                p.readValue(for: c)
            }
            if uuid == CatalogueProfils.niveauBatterie {
                if c.properties.contains(.read) { p.readValue(for: c) }
                if Self.peutNotifier(c) { p.setNotifyValue(true, for: c) }
            }
        }
    }

    private func surNotificationModifiee(uuid: String, active: Bool, message: String?) {
        if let message { ajouterJournal(.erreur, "Abonnement \(uuid) : \(message)") }
        for i in caracteristiques.indices where caracteristiques[i].uuid == uuid {
            caracteristiques[i].abonne = active
        }
        if active, uuid == caracNotification?.uuid.uuidString, !initialisationFaite {
            initialisationFaite = true
            sequenceInitiale()
        }
    }

    /// Code d'appairage éventuel, puis identification du modèle et de la version
    private func sequenceInitiale() {
        // sur un protocole inconnu on n'envoie rien tout seul
        guard profilActif?.codec == .imoogoo else { return }
        if let code = UserDefaults.standard.string(forKey: cleCodeAppairage),
           code.count == 6, code.allSatisfy({ $0.isNumber }) {
            envoyer(.codeAppairage(code))
        }
        envoyer(.identifiant)
        envoyer(.version)
    }

    private func surValeurRecue(uuid: String, donnees: Data, message: String?) {
        if let message {
            ajouterJournal(.erreur, "Lecture \(uuid) : \(message)")
            return
        }
        for i in caracteristiques.indices where caracteristiques[i].uuid == uuid {
            caracteristiques[i].derniereValeur = donnees.hex
        }
        if journalDetaille {
            ajouterJournal(.reception, "\(Self.court(uuid)) ← \(donnees.hex)")
        }
        // services Bluetooth standards
        if uuid == CatalogueProfils.niveauBatterie, let niveau = donnees.first {
            etat.batterieStandard = min(100, Int(niveau))
        }
        if let libelle = CatalogueProfils.informations[uuid] {
            let texte = String(decoding: donnees, as: UTF8.self)
                .replacingOccurrences(of: "\0", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !texte.isEmpty { etat.informations[libelle] = texte }
        }
        if !donnees.isEmpty, !CatalogueProfils.caracteristiquesInformations.contains(uuid) {
            analyseur.recevoir(caracteristique: Self.court(uuid), donnees: donnees)
        }

        guard uuid == caracNotification?.uuid.uuidString, !donnees.isEmpty else { return }
        etat.derniereReception = .now

        switch profilActif?.codec ?? .experimental {
        case .imoogoo:
            for message in tampon.ajouter(donnees) {
                switch message {
                case .trame(let trame):
                    DecodeurImoogoo.appliquer(trame, a: &etat)
                case .texte(let texte):
                    ajouterJournal(.reception, "« \(texte) »")
                    DecodeurImoogoo.appliquerTexte(texte, a: &etat)
                }
            }
        case .g2:
            DecodeurG2.appliquer([UInt8](donnees), a: &etat, nom: nomAppareil)
            if let demandee = vitesseDemandee, etat.vitesseEngagee == demandee {
                vitesseDemandee = nil
            }
        case .experimental:
            break   // rien à décoder : tout passe par l'analyseur
        }
    }

    // MARK: - Envoi

    func envoyer(_ commande: CommandeTrottinette) {
        guard commandesDisponibles else {
            ajouterJournal(.erreur, "\(commande.libelle) : commande pas encore connue pour ce modèle")
            return
        }
        envoyerDonnees(commande.donnees, libelle: commande.libelle)
        // mise à jour immédiate de l'affichage (la télémétrie corrigera si besoin)
        switch commande {
        case .phare(let actif): etat.phare = actif
        case .deverrouiller: etat.verrouillee = false
        default: break
        }
    }

    func envoyerG2(_ commande: CommandeG2) {
        guard commandesG2Disponibles else {
            ajouterJournal(.erreur, "\(commande.libelle) : pas de G2 connectée")
            return
        }
        envoyerDonnees(commande.donnees, libelle: commande.libelle)
        // la G2 ne renvoie pas ces réglages : on garde (et on mémorise) le dernier envoyé
        let defauts = UserDefaults.standard
        switch commande {
        case .regulateur(let actif):
            etat.regulateur = actif
            defauts.set(actif, forKey: cleG2Regulateur)
        case .demarrageSansPoussee(let actif):
            etat.demarrageSansPoussee = actif
            defauts.set(actif, forKey: cleG2DemarrageSansPoussee)
        case .uniteMiles(let actif):
            etat.enMiles = actif
            defauts.set(actif, forKey: cleG2Miles)
        case .phare(let actif):
            etat.phare = actif
        case .modeConduite(let vitesse):
            surveillerVitesse(min(max(vitesse, 1), 3))
        }
    }

    private func chargerReglagesG2() {
        let defauts = UserDefaults.standard
        if defauts.object(forKey: cleG2Regulateur) != nil { etat.regulateur = defauts.bool(forKey: cleG2Regulateur) }
        if defauts.object(forKey: cleG2DemarrageSansPoussee) != nil {
            etat.demarrageSansPoussee = defauts.bool(forKey: cleG2DemarrageSansPoussee)
        }
        if defauts.object(forKey: cleG2Miles) != nil { etat.enMiles = defauts.bool(forKey: cleG2Miles) }
    }

    /// Vérifie, 3 secondes après la demande, que la trottinette est bien passée à la vitesse voulue
    private func surveillerVitesse(_ vitesse: Int) {
        vitesseDemandee = vitesse
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, self.vitesseDemandee == vitesse else { return }
            self.vitesseDemandee = nil
            if let obtenue = self.etat.vitesseEngagee, obtenue != vitesse {
                self.ajouterJournal(.erreur, "Vitesse \(vitesse) demandée, la trottinette est restée en \(obtenue)")
            }
        }
    }

    /// uuidCible nil = caractéristique d'écriture du profil
    func envoyerDonnees(_ donnees: Data, libelle: String, versUUID uuidCible: String? = nil) {
        guard connexion == .connecte, let p = peripherique else {
            ajouterJournal(.erreur, "\(libelle) : pas de trottinette connectée")
            return
        }
        let cible: CBCharacteristic?
        if let uuidCible {
            cible = Self.toutesCaracteristiques(p).first { $0.uuid.uuidString == uuidCible }
        } else {
            cible = caracEcriture
        }
        guard let cible else {
            ajouterJournal(.erreur, "\(libelle) : aucune caractéristique d'écriture")
            return
        }
        guard !CommandeG2.estInterdite(donnees) else {
            ajouterJournal(.erreur, "\(libelle) : commande bloquée (réinitialisation usine ou limite de vitesse)")
            return
        }
        guard !Self.estProtegee(cible) else {
            ajouterJournal(.erreur, "\(libelle) : écriture bloquée (service de mise à jour du firmware)")
            return
        }
        fileEcriture.append(EcriturePrevue(donnees: donnees, cible: cible, libelle: libelle))
        traiterFile()
    }

    /// Une seule écriture à la fois sur le tableau de bord
    private func traiterFile() {
        guard !ecritureEnCours, let p = peripherique, let suivante = fileEcriture.first else { return }
        let proprietes = suivante.cible.properties

        if proprietes.contains(.write) {
            fileEcriture.removeFirst()
            ajouterJournal(.envoi, "\(suivante.libelle) → \(suivante.donnees.hex)")
            ecritureEnCours = true
            jetonEcriture += 1
            let jeton = jetonEcriture
            let libelle = suivante.libelle
            p.writeValue(suivante.donnees, for: suivante.cible, type: .withResponse)
            // garde-fou si l'accusé d'écriture n'arrive jamais
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard let self, self.ecritureEnCours, self.jetonEcriture == jeton else { return }
                self.ajouterJournal(.erreur, "\(libelle) : pas d'accusé de réception")
                self.ecritureEnCours = false
                self.traiterFile()
            }
        } else if proprietes.contains(.writeWithoutResponse) {
            // sinon iOS appellera peripheralIsReady(toSendWriteWithoutResponse:)
            guard p.canSendWriteWithoutResponse else { return }
            fileEcriture.removeFirst()
            ajouterJournal(.envoi, "\(suivante.libelle) → \(suivante.donnees.hex)")
            p.writeValue(suivante.donnees, for: suivante.cible, type: .withoutResponse)
            ecritureEnCours = true
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(60))
                self?.ecritureEnCours = false
                self?.traiterFile()
            }
        } else {
            fileEcriture.removeFirst()
            ajouterJournal(.erreur, "\(suivante.libelle) : caractéristique non inscriptible")
            traiterFile()
        }
    }

    private func surEcritureTerminee(_ message: String?) {
        if let message { ajouterJournal(.erreur, "Écriture refusée : \(message)") }
        ecritureEnCours = false
        traiterFile()
    }

    // MARK: - Explorateur

    func basculerAbonnement(uuid: String) {
        guard let p = peripherique,
              let c = Self.toutesCaracteristiques(p).first(where: { $0.uuid.uuidString == uuid }) else { return }
        p.setNotifyValue(!c.isNotifying, for: c)
    }

    func lire(uuid: String) {
        guard let p = peripherique,
              let c = Self.toutesCaracteristiques(p).first(where: { $0.uuid.uuidString == uuid }),
              c.properties.contains(.read) else { return }
        p.readValue(for: c)
    }

    // MARK: - Journal

    func ajouterJournal(_ sens: EntreeJournal.Sens, _ texte: String) {
        journal.append(EntreeJournal(date: .now, sens: sens, texte: texte))
        if journal.count > 600 {
            journal.removeFirst(journal.count - 600)
        }
    }

    func viderJournal() {
        journal.removeAll()
    }

    /// Journal complet à partager (pour analyser le protocole d'un nouveau modèle)
    var journalTexte: String {
        var lignes = ["O.V.E.R. Scooter — journal Bluetooth",
                      "Appareil : \(nomAppareil ?? "—") · Profil : \(profilActif?.nom ?? "—")"]
        lignes += caracteristiques.map { "  \($0.service) / \($0.uuid) [\($0.proprietes)]" }
        lignes += journal.map { entree in
            let heure = entree.date.formatted(date: .omitted, time: .standard)
            let signe: String
            switch entree.sens {
            case .envoi: signe = "→"
            case .reception: signe = "←"
            case .systeme: signe = "•"
            case .erreur: signe = "!"
            }
            return "[\(heure)] \(signe) \(entree.texte)"
        }
        return lignes.joined(separator: "\n")
    }

    // MARK: - Outils

    static func court(_ uuid: String) -> String {
        uuid.count > 8 ? String(uuid.prefix(8)) : uuid
    }

    private static func toutesCaracteristiques(_ p: CBPeripheral) -> [CBCharacteristic] {
        (p.services ?? []).flatMap { $0.characteristics ?? [] }
    }

    private static func peutEcrire(_ c: CBCharacteristic) -> Bool {
        c.properties.contains(.write) || c.properties.contains(.writeWithoutResponse)
    }

    private static func estProtegee(_ c: CBCharacteristic) -> Bool {
        c.uuid.uuidString.uppercased().hasPrefix(CatalogueProfils.prefixeMiseAJour)
    }

    private static func peutNotifier(_ c: CBCharacteristic) -> Bool {
        c.properties.contains(.notify) || c.properties.contains(.indicate)
    }

    private static func decrire(_ p: CBCharacteristicProperties) -> String {
        var noms: [String] = []
        if p.contains(.read) { noms.append("lecture") }
        if p.contains(.write) { noms.append("écriture") }
        if p.contains(.writeWithoutResponse) { noms.append("écriture sans réponse") }
        if p.contains(.notify) { noms.append("notification") }
        if p.contains(.indicate) { noms.append("indication") }
        return noms.isEmpty ? "—" : noms.joined(separator: ", ")
    }
}

// MARK: - Délégués CoreBluetooth
// Les rappels arrivent sur la file principale (queue: nil) ; on ne fait passer au MainActor
// que des valeurs simples (UUID, textes, Data) pour rester propre côté concurrence.

extension GestionnaireBLE: CBCentralManagerDelegate {

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let nouvelEtat = central.state
        MainActor.assumeIsolated { self.surChangementEtat(nouvelEtat) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let id = peripheral.identifier
        let nom = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        let services = ((advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? [])
            .map { $0.uuidString }
        let puissance = RSSI.intValue
        MainActor.assumeIsolated {
            self.appareilDecouvert(id: id, nom: nom, services: services, rssi: puissance)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated { self.surConnexion() }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
                                    error: Error?) {
        let message = error?.localizedDescription
        MainActor.assumeIsolated { self.surEchecConnexion(message) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                                    error: Error?) {
        let message = error?.localizedDescription
        MainActor.assumeIsolated { self.surDeconnexion(message) }
    }
}

extension GestionnaireBLE: CBPeripheralDelegate {

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let message = error?.localizedDescription
        MainActor.assumeIsolated { self.surServicesDecouverts(message) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                                error: Error?) {
        MainActor.assumeIsolated { self.surCaracteristiquesDecouvertes() }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        let uuid = characteristic.uuid.uuidString
        let donnees = characteristic.value ?? Data()
        let message = error?.localizedDescription
        MainActor.assumeIsolated { self.surValeurRecue(uuid: uuid, donnees: donnees, message: message) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        let message = error?.localizedDescription
        MainActor.assumeIsolated { self.surEcritureTerminee(message) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didUpdateNotificationStateFor characteristic: CBCharacteristic,
                                error: Error?) {
        let uuid = characteristic.uuid.uuidString
        let active = characteristic.isNotifying
        let message = error?.localizedDescription
        MainActor.assumeIsolated { self.surNotificationModifiee(uuid: uuid, active: active, message: message) }
    }

    nonisolated func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        MainActor.assumeIsolated { self.traiterFile() }
    }
}

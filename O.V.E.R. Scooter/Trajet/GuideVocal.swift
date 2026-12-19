//
//  GuideVocal.swift
//  O.V.E.R. Scooter
//
//  Annonces vocales du guidage.
//  Voix O.V.E.R. (test) : phrases enregistrées à l'avance avec la voix de l'app, lues telles quelles.
//  Pour ce qui n'a pas de phrase enregistrée, on prend la meilleure voix française d'Apple
//  installée (Premium, puis Améliorée, puis standard) : Apple ne laisse pas les apps utiliser Siri.
//  Des voix Premium se téléchargent dans Réglages › Accessibilité › Contenu énoncé › Voix › Français.
//

import AVFoundation
import Foundation
import Observation

@Observable
final class GuideVocal: NSObject {
    private(set) var actif: Bool

    @ObservationIgnored private let synthese = AVSpeechSynthesizer()
    @ObservationIgnored private var lecteur: AVAudioPlayer?
    private static let cleActif = "guideVocal"
    /// Réglage partagé avec l'écran Réglages
    nonisolated static let cleVoixOVER = "voixOVER"

    override init() {
        actif = UserDefaults.standard.object(forKey: Self.cleActif) as? Bool ?? true
        super.init()
        synthese.delegate = self
    }

    /// Voix O.V.E.R. activée (oui par défaut pendant le test)
    static var voixOVER: Bool {
        UserDefaults.standard.object(forKey: cleVoixOVER) as? Bool ?? true
    }

    func basculer() {
        actif.toggle()
        UserDefaults.standard.set(actif, forKey: Self.cleActif)
        if actif {
            annoncer(.guidageActive)
        } else {
            toutArreter()
        }
    }

    /// Annonce du guidage : phrase de la voix O.V.E.R. si elle existe, sinon voix d'Apple
    func annoncer(_ annonce: AnnonceGuidage) {
        guard actif else { return }
        if Self.voixOVER, let nom = annonce.clipVoixOVER, let adresse = Self.adresseClip(nom) {
            jouer(adresse, sinon: annonce.texte)
        } else {
            annoncer(annonce.texte)
        }
    }

    /// Fait écouter la voix choisie, même si le guidage vocal est coupé (écran Réglages)
    func ecouter(_ annonce: AnnonceGuidage) {
        if Self.voixOVER, let nom = annonce.clipVoixOVER, let adresse = Self.adresseClip(nom) {
            jouer(adresse, sinon: annonce.texte)
        } else {
            lire(annonce.texte)
        }
    }

    /// Lecture d'un texte libre par la voix d'Apple
    func annoncer(_ texte: String) {
        guard actif else { return }
        lire(texte)
    }

    private func lire(_ texte: String) {
        toutArreter()
        preparerSession()
        let phrase = AVSpeechUtterance(string: texte)
        phrase.voice = Self.meilleureVoix
        synthese.speak(phrase)
    }

    // MARK: - Voix O.V.E.R.

    private func jouer(_ adresse: URL, sinon texte: String) {
        toutArreter()
        preparerSession()
        guard let nouveau = try? AVAudioPlayer(contentsOf: adresse) else {
            lire(texte)
            return
        }
        nouveau.delegate = self
        lecteur = nouveau
        if !nouveau.play() { lire(texte) }
    }

    /// Les phrases sont dans l'app, à la racine ou dans le dossier « Voix »
    static func adresseClip(_ nom: String) -> URL? {
        Bundle.main.url(forResource: nom, withExtension: "m4a")
            ?? Bundle.main.url(forResource: nom, withExtension: "m4a", subdirectory: "Voix")
    }

    // MARK: - Son

    /// Une nouvelle annonce remplace la précédente : en roulant, seule la dernière compte
    private func toutArreter() {
        lecteur?.stop()
        lecteur = nil
        if synthese.isSpeaking { synthese.stopSpeaking(at: .immediate) }
    }

    /// Baisse la musique le temps de l'annonce, coupe un podcast en cours
    private func preparerSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt,
                                 options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? session.setActive(true)
    }

    /// La musique reprend son volume normal à la fin de l'annonce (ou reste en pause à l'arrêt)
    nonisolated private static func liberer() {
        Task { @MainActor in PauseMusique.finAnnonce() }
    }

    /// Nom de la voix d'Apple utilisée, pour l'afficher dans l'app
    var nomVoix: String {
        Self.meilleureVoix?.name ?? "voix du système"
    }

    /// Voix française de France en priorité, puis la meilleure qualité installée
    static var meilleureVoix: AVSpeechSynthesisVoice? {
        let francaises = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("fr") }
        let triees = francaises.sorted { a, b in
            let francaiseA = a.language == "fr-FR" ? 1 : 0
            let francaiseB = b.language == "fr-FR" ? 1 : 0
            if francaiseA != francaiseB { return francaiseA > francaiseB }
            return a.quality.rawValue > b.quality.rawValue
        }
        return triees.first ?? AVSpeechSynthesisVoice(language: "fr-FR")
    }
}

extension GuideVocal: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if !synthesizer.isSpeaking { Self.liberer() }
    }
}

extension GuideVocal: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Self.liberer()
    }
}

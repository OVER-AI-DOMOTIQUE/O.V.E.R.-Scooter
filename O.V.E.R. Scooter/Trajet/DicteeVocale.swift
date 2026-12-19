//
//  DicteeVocale.swift
//  O.V.E.R. Scooter
//
//  Dictée de la destination : reconnaissance vocale en français,
//  sur l'iPhone lui-même quand il le permet. S'arrête toute seule après un silence.
//

import AVFoundation
import Foundation
import Observation
import Speech

@Observable
final class DicteeVocale {
    private(set) var ecoute = false
    private(set) var texte = ""
    private(set) var erreur: String?

    /// Appelé avec la phrase reconnue à la fin de l'écoute
    @ObservationIgnored var surFin: ((String) -> Void)?

    @ObservationIgnored private let reconnaisseur = SFSpeechRecognizer(locale: Locale(identifier: "fr-FR"))
    @ObservationIgnored private let moteur = AVAudioEngine()
    @ObservationIgnored private var requete: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var tache: SFSpeechRecognitionTask?
    /// Change à chaque écoute : les réponses d'une ancienne écoute sont ignorées
    @ObservationIgnored private var jeton = 0

    func basculer() {
        if ecoute {
            arreter()
        } else {
            Task { await demarrer() }
        }
    }

    func demarrer() async {
        guard !ecoute else { return }
        erreur = nil

        let autorise = await withCheckedContinuation { (suite: CheckedContinuation<Bool, Never>) in
            Self.demanderAutorisation { suite.resume(returning: $0) }
        }
        guard autorise else {
            erreur = "Autorise la reconnaissance vocale dans Réglages › O.V.E.R. Scooter."
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            erreur = "Autorise le micro dans Réglages › O.V.E.R. Scooter."
            return
        }
        guard let reconnaisseur, reconnaisseur.isAvailable else {
            erreur = "Dictée indisponible pour le moment."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let nouvelleRequete = SFSpeechAudioBufferRecognitionRequest()
            nouvelleRequete.shouldReportPartialResults = true
            if reconnaisseur.supportsOnDeviceRecognition {
                nouvelleRequete.requiresOnDeviceRecognition = true
            }
            guard Self.brancherMicro(moteur.inputNode, vers: nouvelleRequete) else {
                erreur = "Micro indisponible."
                nettoyer()
                return
            }
            requete = nouvelleRequete
            moteur.prepare()
            try moteur.start()

            texte = ""
            ecoute = true
            jeton += 1
            let jetonEcoute = jeton
            let lien = LienDictee(self)
            tache = Self.lancer(reconnaisseur, nouvelleRequete) { transcription, fini in
                Task { @MainActor in
                    lien.dictee?.recevoir(transcription, fini: fini, jeton: jetonEcoute)
                }
            }
            surveillerSilence(jetonEcoute, texteConnu: "")
        } catch {
            erreur = "Micro indisponible."
            nettoyer()
        }
    }

    /// Fin d'écoute demandée : la reconnaissance rend son résultat final
    func arreter() {
        guard ecoute else { return }
        requete?.endAudio()
        if moteur.isRunning { moteur.stop() }
        moteur.inputNode.removeTap(onBus: 0)
        // filet de sécurité si le résultat final n'arrive pas
        let jetonEcoute = jeton
        // (la tâche garde la dictée 1,5 s au plus : le micro est toujours coupé proprement)
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard ecoute, jeton == jetonEcoute else { return }
            terminer()
        }
    }

    // MARK: - Interne

    private func recevoir(_ transcription: String?, fini: Bool, jeton jetonEcoute: Int) {
        guard jetonEcoute == jeton, ecoute else { return }
        if let transcription { texte = transcription }
        if fini { terminer() }
    }

    /// 6 s sans rien entendre, ou 1,6 s de silence après avoir parlé : on arrête
    private func surveillerSilence(_ jetonEcoute: Int, texteConnu: String) {
        Task {
            try? await Task.sleep(for: .seconds(texteConnu.isEmpty ? 6 : 1.6))
            guard ecoute, jeton == jetonEcoute else { return }
            if texte == texteConnu {
                arreter()
            } else {
                surveillerSilence(jetonEcoute, texteConnu: texte)
            }
        }
    }

    private func terminer() {
        guard ecoute else { return }
        ecoute = false
        nettoyer()
        let phrase = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        if phrase.isEmpty {
            erreur = "Je n'ai rien entendu."
        } else {
            surFin?(phrase)
        }
    }

    private func nettoyer() {
        if moteur.isRunning { moteur.stop() }
        moteur.inputNode.removeTap(onBus: 0)
        requete?.endAudio()
        tache?.cancel()
        requete = nil
        tache = nil
        PauseMusique.finAnnonce()
    }

    // Fonctions hors MainActor : leurs rappels arrivent sur d'autres fils (audio, reconnaissance)

    nonisolated private static func demanderAutorisation(_ fin: @escaping @Sendable (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { statut in
            fin(statut == .authorized)
        }
    }

    nonisolated private static func brancherMicro(_ entree: AVAudioInputNode,
                                                  vers requete: SFSpeechAudioBufferRecognitionRequest) -> Bool {
        let format = entree.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return false }
        entree.removeTap(onBus: 0)
        entree.installTap(onBus: 0, bufferSize: 1024, format: format) { tampon, _ in
            requete.append(tampon)
        }
        return true
    }

    nonisolated private static func lancer(_ reconnaisseur: SFSpeechRecognizer,
                                           _ requete: SFSpeechAudioBufferRecognitionRequest,
                                           rappel: @escaping @Sendable (String?, Bool) -> Void) -> SFSpeechRecognitionTask {
        reconnaisseur.recognitionTask(with: requete) { resultat, erreur in
            rappel(resultat?.bestTranscription.formattedString, (resultat?.isFinal ?? false) || erreur != nil)
        }
    }
}

/// Lien faible vers la dictée, transmissible au fil de la reconnaissance vocale
/// (évite de capturer `self` dans un rappel qui s'exécute sur un autre fil)
nonisolated private final class LienDictee: @unchecked Sendable {
    weak var dictee: DicteeVocale?

    init(_ dictee: DicteeVocale) {
        self.dictee = dictee
    }
}

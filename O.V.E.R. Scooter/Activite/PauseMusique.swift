//
//  PauseMusique.swift
//  O.V.E.R. Scooter
//
//  Met la musique en pause aux arrêts et la relance au départ (réglage, désactivé par défaut).
//  Une app ne peut pas piloter Spotify ou Musique directement : elle prend la main sur le son,
//  comme un appel, et la musique des autres apps se met en pause ; en rendant la main, l'app
//  demande à iOS de la relancer. iOS ne laisse prendre la main qu'app ouverte : c'est le cas
//  en roulant, l'écran reste allumé tant que la trottinette est connectée.
//

import AVFoundation
import Foundation

@MainActor
enum PauseMusique {
    /// Réglage partagé avec l'écran Réglages
    nonisolated static let cleActive = "pauseMusiqueArret"

    private static var regle = RegleMusique()
    private static var observateur: NSObjectProtocol?

    static var active: Bool { UserDefaults.standard.bool(forKey: cleActive) }

    /// À chaque trame reçue de la trottinette connectée, avec sa vitesse en km/h
    static func suivre(vitesse: Double?) {
        guard active, let vitesse else { return }
        switch regle.vitesse(vitesse, a: .now) {
        case .couper:
            regle.coupee = couper()
        case .reprendre:
            rendreLeSon()
        case nil:
            break
        }
    }

    /// Trottinette déconnectée ou réglage désactivé : la musique coupée par l'app reprend
    static func relacher() {
        if regle.oublier() { rendreLeSon() }
    }

    /// Fin d'une annonce du guidage ou d'une dictée : la musique retrouve son volume,
    /// sauf à l'arrêt où elle reste en pause
    static func finAnnonce() {
        if regle.coupee {
            regle.coupee = prendreLeSon()
        } else {
            rendreLeSon()
        }
    }

    // MARK: - Son

    private static func couper() -> Bool {
        // rien ne joue : rien à couper (et rien à relancer au départ)
        guard AVAudioSession.sharedInstance().isOtherAudioPlaying else { return false }
        suivreInterruptions()
        return prendreLeSon()
    }

    /// Son exclusif : la musique des autres apps se met en pause
    private static func prendreLeSon() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            return true
        } catch {
            return false   // app en arrière-plan : iOS refuse, la musique continue
        }
    }

    /// Rend le son : iOS dit aux autres apps de reprendre leur musique
    private static func rendreLeSon() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Musique relancée à la main pendant l'arrêt : l'app ne la recoupe pas
    private static func suivreInterruptions() {
        guard observateur == nil else { return }
        observateur = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { note in
            let brut = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard brut == AVAudioSession.InterruptionType.began.rawValue else { return }
            MainActor.assumeIsolated { regle.coupee = false }
        }
    }
}

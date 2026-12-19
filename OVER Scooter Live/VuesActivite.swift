//
//  VuesActivite.swift
//  OVER Scooter Live
//
//  Dynamic Island et écran verrouillé aux couleurs O.V.E.R.
//

import ActivityKit
import SwiftUI
import WidgetKit

/// Mêmes couleurs que la Palette de l'app
enum CouleursOVER {
    static let or = Color(red: 0xe8 / 255, green: 0xb8 / 255, blue: 0x4b / 255)
    static let sarcelleVive = Color(red: 0x2b / 255, green: 0xa4 / 255, blue: 0xba / 255)
    static let rouge = Color(red: 0xf3 / 255, green: 0x2a / 255, blue: 0x56 / 255)
    static let fond = Color(red: 0.020, green: 0.020, blue: 0.024)
    static let gris = Color(white: 0.60)

    static func batterie(_ pourcent: Int?) -> Color {
        guard let pourcent else { return gris }
        if pourcent < 20 { return rouge }
        if pourcent < 40 { return or }
        return sarcelleVive
    }
}

struct ActiviteTrottinetteWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ActiviteTrottinette.self) { contexte in
            VueEcranVerrouille(contexte: contexte)
                .activityBackgroundTint(CouleursOVER.fond)
                .activitySystemActionForegroundColor(CouleursOVER.or)
        } dynamicIsland: { contexte in
            let etat = contexte.state
            let horsLigne = contexte.isStale || !etat.connectee

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VueVitesse(vitesse: etat.vitesse, taille: 40, attenuee: horsLigne)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VueBatterieAnneau(batterie: etat.batterie)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    LigneStatut(etat: etat, horsLigne: horsLigne, avecMarque: true)
                        .padding(.horizontal, 6)
                }
            } compactLeading: {
                Text("\(etat.vitesse)")
                    .font(.system(.body, design: .rounded).weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(horsLigne ? CouleursOVER.gris : CouleursOVER.or)
            } compactTrailing: {
                TexteBatterie(batterie: etat.batterie)
            } minimal: {
                Text("\(etat.vitesse)")
                    .font(.system(.caption, design: .rounded).weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(horsLigne ? CouleursOVER.gris : CouleursOVER.or)
            }
            .keylineTint(CouleursOVER.or)
        }
    }
}

// MARK: - Écran verrouillé

struct VueEcranVerrouille: View {
    let contexte: ActivityViewContext<ActiviteTrottinette>

    var body: some View {
        let etat = contexte.state
        let horsLigne = contexte.isStale || !etat.connectee

        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("O.V.E.R. SCOOTER")
                    .font(.caption2.weight(.heavy))
                    .tracking(2)
                    .foregroundStyle(CouleursOVER.or)
                VueVitesse(vitesse: etat.vitesse, taille: 46, attenuee: horsLigne)
                LigneStatut(etat: etat, horsLigne: horsLigne, avecMarque: false)
            }
            Spacer(minLength: 0)
            VueBatterieAnneau(batterie: etat.batterie)
                .scaleEffect(1.25)
                .padding(.trailing, 6)
        }
        .padding(16)
    }
}

// MARK: - Éléments

/// Grand chiffre doré + « km/h »
struct VueVitesse: View {
    let vitesse: Int
    let taille: CGFloat
    var attenuee = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text("\(vitesse)")
                .font(.system(size: taille, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(vitesse)))
                .foregroundStyle(attenuee ? CouleursOVER.gris : CouleursOVER.or)
            Text("km/h")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(CouleursOVER.gris)
        }
    }
}

/// Anneau de batterie avec le pourcentage au centre
struct VueBatterieAnneau: View {
    let batterie: Int?

    var body: some View {
        Gauge(value: Double(batterie ?? 0), in: 0...100) {
            Image(systemName: "bolt.fill")
        } currentValueLabel: {
            Text(batterie.map { "\($0)" } ?? "—")
                .monospacedDigit()
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(CouleursOVER.batterie(batterie))
    }
}

/// « 80 % » avec l'icône de pile, pour la Dynamic Island réduite
struct TexteBatterie: View {
    let batterie: Int?

    private var icone: String {
        guard let b = batterie else { return "battery.0percent" }
        switch b {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: icone)
            Text(batterie.map { "\($0)%" } ?? "—")
                .monospacedDigit()
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(CouleursOVER.batterie(batterie))
    }
}

/// Vitesse engagée, phare, régulateur — ou l'état de la connexion
struct LigneStatut: View {
    let etat: ActiviteTrottinette.ContentState
    let horsLigne: Bool
    let avecMarque: Bool

    var body: some View {
        HStack(spacing: 10) {
            if horsLigne {
                Label(etat.connectee ? "Hors ligne" : "Reconnexion…",
                      systemImage: "antenna.radiowaves.left.and.right.slash")
                    .foregroundStyle(CouleursOVER.gris)
            } else {
                if let engagee = etat.vitesseEngagee {
                    Text(etat.limite.map { "Vitesse \(engagee) · \($0) km/h" } ?? "Vitesse \(engagee)")
                        .foregroundStyle(.white)
                }
                if etat.phare {
                    Image(systemName: "headlight.high.beam.fill")
                        .foregroundStyle(CouleursOVER.or)
                }
                if etat.regulateur {
                    Image(systemName: "gauge.with.dots.needle.50percent")
                        .foregroundStyle(CouleursOVER.sarcelleVive)
                }
            }
            Spacer(minLength: 0)
            if avecMarque {
                Text("O.V.E.R.")
                    .font(.caption2.weight(.heavy))
                    .tracking(2)
                    .foregroundStyle(CouleursOVER.or)
            }
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
    }
}

// MARK: - Aperçus Xcode

extension ActiviteTrottinette {
    fileprivate static let apercu = ActiviteTrottinette(nomTrottinette: "KuKirin G2")
}

extension ActiviteTrottinette.ContentState {
    fileprivate static let enRoute = Self(vitesse: 18, batterie: 72, vitesseEngagee: 3, limite: 25,
                                          phare: true, regulateur: true, connectee: true)
    fileprivate static let batterieFaible = Self(vitesse: 12, batterie: 14, vitesseEngagee: 2, limite: 20,
                                                 phare: false, regulateur: false, connectee: true)
    fileprivate static let reconnexion = Self(vitesse: 0, batterie: 72, vitesseEngagee: 3, limite: 25,
                                              phare: false, regulateur: false, connectee: false)
}

#Preview("Écran verrouillé", as: .content, using: ActiviteTrottinette.apercu) {
    ActiviteTrottinetteWidget()
} contentStates: {
    ActiviteTrottinette.ContentState.enRoute
    ActiviteTrottinette.ContentState.batterieFaible
    ActiviteTrottinette.ContentState.reconnexion
}

#Preview("Dynamic Island ouverte", as: .dynamicIsland(.expanded), using: ActiviteTrottinette.apercu) {
    ActiviteTrottinetteWidget()
} contentStates: {
    ActiviteTrottinette.ContentState.enRoute
    ActiviteTrottinette.ContentState.reconnexion
}

#Preview("Dynamic Island réduite", as: .dynamicIsland(.compact), using: ActiviteTrottinette.apercu) {
    ActiviteTrottinetteWidget()
} contentStates: {
    ActiviteTrottinette.ContentState.enRoute
    ActiviteTrottinette.ContentState.batterieFaible
}

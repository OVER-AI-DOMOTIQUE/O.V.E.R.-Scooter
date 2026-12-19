//
//  Composants.swift
//  O.V.E.R. Scooter
//
//  Éléments d'interface réutilisés : compteur, tuiles, boutons de commande, lignes de liste.
//

import Foundation
import SwiftUI

// MARK: - Compteur

/// Compteur circulaire (arc de 270°) avec graduations ; nil = vitesse inconnue
struct JaugeVitesse: View {
    let vitesse: Double?
    let maximum: Double
    var limite: Int? = nil
    /// « GPS » quand la vitesse ne vient pas de la trottinette
    var source: String? = nil
    var epaisseur: CGFloat = 18
    /// false pour les petits compteurs (carte)
    var graduations = true

    private var fraction: Double {
        min(max((vitesse ?? 0) / maximum, 0), 1)
    }

    /// Angle en degrés depuis midi, sens horaire (début de l'arc à 7 h 30)
    private func angle(_ valeur: Double) -> Double {
        225 + 270 * min(max(valeur / maximum, 0), 1)
    }

    private func point(_ valeur: Double, rayon: CGFloat, centre: CGPoint) -> CGPoint {
        let radians = angle(valeur) * .pi / 180
        return CGPoint(x: centre.x + rayon * CGFloat(sin(radians)), y: centre.y - rayon * CGFloat(cos(radians)))
    }

    var body: some View {
        GeometryReader { geo in
            let taille = min(geo.size.width, geo.size.height)
            let rayon = taille / 2
            // repère local du cadrant (carré de côté « taille »)
            let centre = CGPoint(x: rayon, y: rayon)

            ZStack {
                // piste
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(Color.white.opacity(0.07), style: StrokeStyle(lineWidth: epaisseur, lineCap: .round))
                    .rotationEffect(.degrees(135))

                // arc de vitesse : sarcelle → or → rouge
                Circle()
                    .trim(from: 0, to: 0.75 * fraction)
                    .stroke(AngularGradient(colors: [Palette.sarcelle, Palette.sarcelleVive, Palette.or, Palette.rouge],
                                            center: .center,
                                            startAngle: .degrees(0),
                                            endAngle: .degrees(270)),
                            style: StrokeStyle(lineWidth: epaisseur, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .shadow(color: Palette.or.opacity(0.35), radius: 8)
                    .animation(.easeOut(duration: 0.3), value: fraction)

                // graduations tous les 5 km/h, chiffres tous les 10
                ForEach(graduations ? Array(0...Int(maximum / 5)) : [], id: \.self) { i in
                    let valeur = Double(i * 5)
                    let majeure = i % 2 == 0
                    Capsule()
                        .fill(Color.white.opacity(majeure ? 0.55 : 0.25))
                        .frame(width: 2, height: majeure ? 10 : 6)
                        .rotationEffect(.degrees(angle(valeur)))
                        .position(point(valeur, rayon: rayon - epaisseur - 8, centre: centre))
                    if majeure {
                        Text("\(Int(valeur))")
                            .font(.system(size: 11, weight: .semibold).width(.expanded))
                            .foregroundStyle(Palette.texteSecondaire)
                            .position(point(valeur, rayon: rayon - epaisseur - 26, centre: centre))
                    }
                }

                // repère de la limite de la vitesse engagée
                if let limite, Double(limite) <= maximum {
                    Capsule()
                        .fill(Palette.rouge)
                        .frame(width: 4, height: epaisseur + 8)
                        .rotationEffect(.degrees(angle(Double(limite))))
                        .position(point(Double(limite), rayon: rayon, centre: centre))
                }

                // valeur centrale
                VStack(spacing: 2) {
                    if let vitesse {
                        Text(vitesse, format: .number.precision(.fractionLength(0)))
                            .font(.compteur(taille * 0.30))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: vitesse))
                            .animation(.snappy, value: vitesse)
                    } else {
                        Text("—")
                            .font(.compteur(taille * 0.30))
                            .foregroundStyle(Palette.texteSecondaire)
                    }
                    Text("KM/H")
                        .font(.etiquetteOVER)
                        .tracking(3)
                        .foregroundStyle(Palette.or)
                    if let source {
                        Text(source)
                            .font(.etiquetteOVER)
                            .foregroundStyle(Palette.texteSecondaire)
                    } else if let limite {
                        Text("LIMITE \(limite)")
                            .font(.etiquetteOVER)
                            .foregroundStyle(Palette.texteSecondaire)
                    }
                }
            }
            .frame(width: taille, height: taille)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vitesse")
        .accessibilityValue(vitesse.map { "\(Int($0)) kilomètres heure" } ?? "inconnue")
    }
}

// MARK: - Tuiles

/// Tuile d'information du tableau de bord
struct TuileInfo: View {
    let titre: String
    let valeur: String?
    let icone: String
    var alerte = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icone)
                    .font(.headline)
                    .foregroundStyle(alerte ? Palette.rouge : Palette.or)
                Spacer()
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(valeur ?? "—")
                    .font(.system(.title3, weight: .bold).width(.expanded))
                    .foregroundStyle(alerte ? Palette.rouge : Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(titre.uppercased())
                    .font(.etiquetteOVER)
                    .tracking(1)
                    .foregroundStyle(Palette.texteSecondaire)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .carteOVER()
    }
}

// MARK: - Boutons de commande

/// Grande tuile de commande : dorée quand la fonction est active
struct BoutonCommande: View {
    let titre: String
    let icone: String
    let actif: Bool
    var note: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Image(systemName: icone)
                        .font(.title2)
                        .foregroundStyle(actif ? Color.black : Palette.or)
                    Spacer()
                    if let note {
                        Text(note.uppercased())
                            .font(.system(size: 9, weight: .bold).width(.expanded))
                            .foregroundStyle(actif ? Color.black.opacity(0.7) : Palette.texteSecondaire)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().strokeBorder(actif ? Color.black.opacity(0.3) : Palette.lisere))
                    }
                }
                Spacer(minLength: 0)
                Text(titre)
                    .font(.system(.subheadline, weight: .bold).width(.expanded))
                    .foregroundStyle(actif ? Color.black : Color.white)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(actif ? "ACTIVÉ" : "DÉSACTIVÉ")
                    .font(.etiquetteOVER)
                    .tracking(1)
                    .foregroundStyle(actif ? Color.black.opacity(0.6) : Palette.texteSecondaire)
            }
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
            .padding(16)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(actif
                          ? AnyShapeStyle(LinearGradient(colors: [Palette.or, Palette.or.opacity(0.82)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                          : AnyShapeStyle(Palette.surface))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(actif ? Color.clear : Palette.lisere, lineWidth: 1)
            }
            .shadow(color: actif ? Palette.or.opacity(0.35) : .clear, radius: 12)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact, trigger: actif)
        .animation(.snappy, value: actif)
    }
}

/// Bouton d'une vitesse (1, 2, 3) ; pointillés pendant que la trottinette n'a pas encore confirmé
struct BoutonVitesse: View {
    let numero: Int
    let limite: Int
    let actif: Bool
    let enAttente: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text("\(numero)")
                    .font(.compteur(34))
                Text("\(limite) KM/H")
                    .font(.etiquetteOVER)
                    .opacity(0.7)
            }
            .foregroundStyle(actif ? Color.black : Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(actif ? AnyShapeStyle(Palette.or) : AnyShapeStyle(Palette.surface))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(enAttente ? Palette.or : (actif ? Color.clear : Palette.lisere),
                                  style: StrokeStyle(lineWidth: enAttente ? 2 : 1, dash: enAttente ? [6, 4] : []))
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: actif)
        .animation(.snappy, value: actif)
    }
}

// MARK: - Lignes de liste

/// Ligne d'un appareil trouvé pendant la recherche
struct LigneAppareil: View {
    let appareil: AppareilDecouvert

    /// -100 dBm → 0, -40 dBm → 1
    private var niveauSignal: Double {
        min(max(Double(appareil.rssi + 100) / 60, 0), 1)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: appareil.probable ? "scooter" : "dot.radiowaves.left.and.right")
                .font(.title2)
                .foregroundStyle(appareil.probable ? Palette.or : Palette.texteSecondaire)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(appareil.nom)
                    .font(.titreOVER)
                    .foregroundStyle(.white)
                Text(appareil.probable ? "Trottinette KuKirin probable" : "Appareil Bluetooth")
                    .font(.caption)
                    .foregroundStyle(Palette.texteSecondaire)
            }
            Spacer()
            Image(systemName: "cellularbars", variableValue: niveauSignal)
                .foregroundStyle(Palette.or)
        }
        .padding(.vertical, 4)
    }
}

/// Ligne du journal Bluetooth
struct LigneJournal: View {
    let entree: EntreeJournal

    private var signe: String {
        switch entree.sens {
        case .envoi: return "→"
        case .reception: return "←"
        case .systeme: return "•"
        case .erreur: return "!"
        }
    }

    private var couleur: Color {
        switch entree.sens {
        case .envoi: return Palette.or
        case .reception: return Palette.sarcelleVive
        case .systeme: return Palette.texteSecondaire
        case .erreur: return Palette.rouge
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(entree.date.formatted(date: .omitted, time: .standard))
                .foregroundStyle(.tertiary)
            Text(signe)
                .foregroundStyle(couleur)
            Text(entree.texte)
                .foregroundStyle(entree.sens == .erreur ? Palette.rouge : Color.primary)
                .textSelection(.enabled)
        }
        .font(.caption.monospaced())
    }
}

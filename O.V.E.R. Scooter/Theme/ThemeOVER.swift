//
//  ThemeOVER.swift
//  O.V.E.R. Scooter
//
//  Thème O.V.E.R. aux couleurs du logo, sans le logo : fond noir profond,
//  or en couleur principale, sarcelle et rouge en appoint.
//

import SwiftUI
import UIKit

/// Couleurs de la marque O.V.E.R. (mêmes valeurs que l'app Mac)
enum Palette {
    static let or = Color(red: 0xe8 / 255, green: 0xb8 / 255, blue: 0x4b / 255)
    static let sarcelle = Color(red: 0x15 / 255, green: 0x60 / 255, blue: 0x6e / 255)
    static let rouge = Color(red: 0xf3 / 255, green: 0x2a / 255, blue: 0x56 / 255)
    /// Sarcelle éclaircie, uniquement pour de petites touches lisibles sur le noir
    static let sarcelleVive = Color(red: 0x2b / 255, green: 0xa4 / 255, blue: 0xba / 255)

    /// Fond noir profond
    static let fond = Color(red: 0.020, green: 0.020, blue: 0.024)
    /// Cartes et lignes de liste
    static let surface = Color(red: 0.078, green: 0.078, blue: 0.086)
    /// Liseré des cartes
    static let lisere = or.opacity(0.18)
    static let texteSecondaire = Color(white: 0.60)
}

/// Polices : chiffres et titres en largeur étendue, plus « tableau de bord »
extension Font {
    static func compteur(_ taille: CGFloat) -> Font {
        .system(size: taille, weight: .heavy).width(.expanded)
    }

    static let titreOVER = Font.system(.headline, weight: .bold).width(.expanded)
    static let etiquetteOVER = Font.system(.caption2, weight: .semibold).width(.expanded)
}

/// Fond des écrans : noir profond, reflet doré en haut, touche sarcelle en bas
struct FondOVER: View {
    var body: some View {
        ZStack {
            Palette.fond
            RadialGradient(colors: [Palette.or.opacity(0.10), .clear],
                           center: .top, startRadius: 0, endRadius: 380)
            RadialGradient(colors: [Palette.sarcelle.opacity(0.14), .clear],
                           center: .bottomLeading, startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

/// Nom de l'app en toutes lettres (pas d'emblème)
struct TitreMarque: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("O.V.E.R.")
                .font(.compteur(34))
                .tracking(4)
                .foregroundStyle(Palette.or)
            Text("SCOOTER")
                .font(.etiquetteOVER)
                .tracking(8)
                .foregroundStyle(Palette.texteSecondaire)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("O.V.E.R. Scooter")
    }
}

/// Logo de l'app (même dessin que l'icône), arrondi comme une icône iOS
struct LogoScooter: View {
    var taille: CGFloat = 96

    var body: some View {
        Image("LogoScooter")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: taille, height: taille)
            .clipShape(RoundedRectangle(cornerRadius: taille * 0.225, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: taille * 0.225, style: .continuous)
                    .strokeBorder(Palette.lisere, lineWidth: 1)
            }
            .shadow(color: Palette.or.opacity(0.25), radius: taille * 0.12)
            .accessibilityLabel("O.V.E.R. Scooter")
    }
}

/// Petite étiquette de section en capitales
struct EtiquetteOVER: View {
    let texte: String

    init(_ texte: String) {
        self.texte = texte
    }

    var body: some View {
        Text(texte.uppercased())
            .font(.etiquetteOVER)
            .tracking(2)
            .foregroundStyle(Palette.texteSecondaire)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Fond O.V.E.R. derrière une List, un Form ou une ScrollView
    func fondOVER() -> some View {
        scrollContentBackground(.hidden)
            .background { FondOVER() }
    }

    /// Carte O.V.E.R. : surface sombre + liseré doré
    func carteOVER(rayon: CGFloat = 20) -> some View {
        background(Palette.surface, in: RoundedRectangle(cornerRadius: rayon, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: rayon, style: .continuous)
                    .strokeBorder(Palette.lisere, lineWidth: 1)
            }
    }

    /// Lignes d'une section de liste aux couleurs O.V.E.R.
    func ligneOVER() -> some View {
        listRowBackground(Palette.surface)
    }
}

enum ThemeOVER {
    /// Titres de navigation en largeur étendue (appelé au lancement)
    static func configurerApparence() {
        let titre = UIFont.systemFont(ofSize: 17, weight: .bold, width: .expanded)
        let grandTitre = UIFont.systemFont(ofSize: 30, weight: .heavy, width: .expanded)
        let attributs: [NSAttributedString.Key: Any] = [.font: titre, .foregroundColor: UIColor.white]
        let attributsGrands: [NSAttributedString.Key: Any] = [.font: grandTitre, .foregroundColor: UIColor.white]

        let standard = UINavigationBarAppearance()
        standard.configureWithDefaultBackground()
        standard.titleTextAttributes = attributs
        standard.largeTitleTextAttributes = attributsGrands

        let bord = UINavigationBarAppearance()
        bord.configureWithTransparentBackground()
        bord.titleTextAttributes = attributs
        bord.largeTitleTextAttributes = attributsGrands

        UINavigationBar.appearance().standardAppearance = standard
        UINavigationBar.appearance().compactAppearance = standard
        UINavigationBar.appearance().scrollEdgeAppearance = bord
    }
}

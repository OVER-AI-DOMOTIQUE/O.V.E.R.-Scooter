//
//  VuePolitiqueConfidentialite.swift
//  O.V.E.R. Scooter
//
//  Politique de confidentialité, consultable dans l'app (Réglages › À propos)
//

import SwiftUI

struct VuePolitiqueConfidentialite: View {
    static let miseAJour = "15 décembre 2026"

    private struct Rubrique: Identifiable {
        let titre: String
        let texte: String
        var id: String { titre }
    }

    private let rubriques: [Rubrique] = [
        Rubrique(titre: "En bref",
                 texte: "O.V.E.R. Scooter ne collecte aucune donnée. Pas de compte, pas de publicité, pas de statistiques, pas de traceur : tout reste sur ton iPhone."),
        Rubrique(titre: "Qui édite l'app",
                 texte: "O.V.E.R. Scooter est éditée par O.V.E.R. (iaover.fr). Pour toute question sur cette politique, utilise le formulaire de contact du site iaover.fr."),
        Rubrique(titre: "Bluetooth",
                 texte: "L'app se connecte à ta trottinette pour lire ses informations (vitesse, batterie, tension, puissance…) et lui envoyer tes commandes. Ces informations s'affichent sur ton iPhone et ne sont envoyées nulle part. L'identifiant de ta dernière trottinette est gardé sur l'iPhone pour la reconnexion automatique."),
        Rubrique(titre: "Position",
                 texte: "Ta position sert à afficher la carte, à te guider et, si tu appuies sur le bouton d'enregistrement, à tracer ton trajet. Pendant un enregistrement, elle continue d'être utilisée écran verrouillé, jusqu'à ce que tu l'arrêtes (iOS l'indique en bleu). Tes trajets restent sur ton iPhone : l'app n'envoie jamais ta position. Pour chercher une adresse et calculer un itinéraire, l'app utilise Apple Plans : ta recherche, ta position et ta destination sont alors traitées par Apple, selon sa propre politique de confidentialité."),
        Rubrique(titre: "Micro et dictée",
                 texte: "Le micro ne sert que lorsque tu appuies sur le bouton de dictée, pour transformer ta voix en texte. La reconnaissance se fait sur l'iPhone quand il le permet ; sinon, l'audio est traité par Apple. L'app ne garde aucun enregistrement. Le guidage vocal utilise la voix O.V.E.R. intégrée à l'app ou la voix de l'iPhone, sans connexion."),
        Rubrique(titre: "Ce qui reste sur ton iPhone",
                 texte: "Tes réglages (unités, guidage vocal, reconnexion automatique, dernière trottinette, derniers réglages envoyés), tes trajets enregistrés (tracé, date, distance, vitesses, batterie) et les sessions de l'analyseur, si tu en enregistres. Ils ne quittent ton iPhone que si tu choisis toi-même de partager une session."),
        Rubrique(titre: "Services tiers",
                 texte: "Aucun outil d'analyse, aucune régie publicitaire, aucun SDK tiers. Seuls les services d'Apple décrits plus haut sont utilisés."),
        Rubrique(titre: "Conservation et suppression",
                 texte: "Ces données restent sur ton iPhone jusqu'à ce que tu les effaces : un trajet se supprime dans Mes trajets, le bouton « Oublier ma trottinette » dans Réglages efface la trottinette mémorisée, et supprimer l'app efface tout."),
        Rubrique(titre: "Tes choix",
                 texte: "Tu peux retirer à tout moment l'accès au Bluetooth, à la position, au micro ou à la reconnaissance vocale dans Réglages iOS › O.V.E.R. Scooter. L'app continue de fonctionner, sans la fonction concernée."),
        Rubrique(titre: "Tes droits",
                 texte: "Aucune donnée n'étant collectée par O.V.E.R., il n'y a rien à consulter ni à supprimer de notre côté. Pour toute question, écris-nous via iaover.fr. Tu peux aussi contacter la CNIL (cnil.fr)."),
        Rubrique(titre: "Modifications",
                 texte: "Si cette politique change, la nouvelle version sera publiée dans l'app, avec sa date de mise à jour."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Mise à jour : \(Self.miseAJour)")
                    .font(.caption)
                    .foregroundStyle(Palette.texteSecondaire)
                ForEach(rubriques) { rubrique in
                    VStack(alignment: .leading, spacing: 8) {
                        EtiquetteOVER(rubrique.titre)
                        Text(rubrique.texte)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .carteOVER()
                }
            }
            .padding()
        }
        .fondOVER()
        .navigationTitle("Confidentialité")
        .navigationBarTitleDisplayMode(.inline)
    }
}

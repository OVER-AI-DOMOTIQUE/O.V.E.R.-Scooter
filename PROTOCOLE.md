# O.V.E.R. Scooter — notes sur le protocole Bluetooth KuKirin

État des connaissances utilisées par l'app. Tout ce qui est marqué « à confirmer » doit être vérifié sur la trottinette (G2 2026).

## Tableaux de bord « imoogoo » (app officielle KuKirin)

Source : reconstitution publique du protocole de l'app officielle (`com.vehicle.kugooa`), projet Laufbursche42/kukirin-unlock. Aucun code de ce projet n'est repris ici (sa licence interdit l'usage commercial), seulement les faits techniques.

### Services GATT (3 familles interchangeables)

| Type | Service | Écriture | Notification |
|---|---|---|---|
| 1 | 9546BDC0-60BA-11E9-8647-0002A5D5C51B | …BDC1… | …BDC4… |
| 2 | B1B99CA0-98E7-11E9-80FE-0002A5D5C51B | …9CA1… | …9CA4… |
| 3 | 331023C0-FDCB-11E8-8EB2-0002A5D5C51B | …23C1… | …23C4… |

Nom annoncé : `imoogoo-<code modèle>` (réponse aussi à `GETDEVID`).

### Deux encodages sur la même caractéristique d'écriture

- Texte façon AT, en UTF-8 : `GETDEVID`, `+VER?`, `CODE=xxxxxx`, `+SPDLT=<km/h>`, `+SPLT=0/1`, `+LOCK=0`, `+CRZE=0/1`, `+EBKF=0…5`, `+BSTF=0…5`, `+LUMA=M0L0…2`, `+TIM=L3/L5/L7`, `+STBY=01…10`.
- Binaire : `AA <op> <arguments> <XOR> BB`, XOR = ou-exclusif de AA jusqu'au dernier octet utile.
  - Phare : `AA 07 06 01 AA BB` / `AA 07 06 00 AB BB`
  - Unité km/miles : `AA 19 06 00/01 …`
  - Démarrage à l'arrêt : `AA 12 06 01 BF BB` / `AA 12 06 00 BE BB`

### Télémétrie reçue (trames AA … BB)

| Op | Contenu |
|---|---|
| F1 | octet 2 = batterie %, octet 3 = vitesse |
| A1 | octet 3 = batterie %, octets 4-5 = vitesse ; si 11 octets, octet 7 (bas) = vitesse engagée 1-4 |
| A2 | octets 3-4 = trajet, octets 5-7 = compteur total (unités à confirmer) |
| A4 | octet 7 : demi-octet bas = antivol, haut = phare |
| A5 | code défaut en texte |

Non disponible : verrouillage (seul `+LOCK=0` est connu), relecture des réglages, authentification mutuelle `+PM`.

## KuKirin G2 2026 — relevé réel du 11/12/2026

La G2 2026 n'utilise PAS le protocole imoogoo ci-dessus. Nom annoncé : `G2`.

| Service | Caractéristiques | Rôle |
|---|---|---|
| FFF0 | FFF1 (écriture sans réponse), FFF2 (lecture, notification) | canal de données de la trottinette |
| 180A | 2A29, 2A24, 2A25, 2A27, 2A26, 2A28, 2A23, 2A2A, 2A50 | fiche de l'appareil (standard) |
| 180F | 2A19 (lecture, notification) | niveau de batterie (standard) |
| F000FFC0-0451-4000-B000-000000000000 | FFC1, FFC2 | mise à jour du firmware (TI OAD) — **ne jamais y écrire** |

FFF2 envoie toute seule, sans rien demander, des trames de 20 octets, sans en-tête AA ni somme de contrôle visible. Deux types alternent (F2 puis 27, environ 3 trames par seconde au total). Une trame de 128 octets commençant par FF arrive aussi, une fois, après la connexion (contenu à relever). Entiers 16 bits en petit-boutiste.

Session d'analyse du 11/12/2026 (repères phare, frein, roue, vitesses 1-2-3, accélérateur, klaxon, clignotant) :

| Trame | Octets | Signification | Certitude |
|---|---|---|---|
| F2 | 3 | limite de la vitesse engagée : 0F / 14 / 19 = 15 / 20 / 25 km/h (vitesses 1 / 2 / 3) | confirmé |
| F2 | 4 | batterie en % (80) | probable |
| F2 | 7-8 | tension en centièmes de volt (52,68 / 52,57 V au repos) | probable |
| F2 | 5-6 | puissance en W (pic 227 au démarrage, ~75 roue en l'air à 21 km/h) | probable |
| F2 | 13-14 | régime de la roue en tr/min | confirmé |
| F2 | 17 | état : 0x40 repos, bit 3 (0x08) frein serré, bit 1 (0x02) moteur qui tire | confirmé |
| 27 | 6-7 | puissance en W (même valeur que F2 5-6) | probable |
| 27 | 8-9 | courant en A ? (5 au pic, 0-1 ensuite) | à confirmer |
| 27 | 10-11 | régime en tr/min | confirmé |
| 27 | 12-13 | vitesse en km/h (21 km/h ↔ 423 tr/min, roue de 10 pouces) | confirmé |
| 27 | 18 | même octet d'état que F2 17 | confirmé |

Pas encore identifiés : F2 1 (B0, vu aussi à 80), F2 2 (0x11 = 17), F2 9-10 (4089 → 4443 → 4484 au fil de la soirée, monte un peu quand le moteur tourne), F2 12 et 27 16 (0x19 = 25, limite max ?), F2 15-16 (0 puis 2 après avoir fait tourner la roue : trajet en dizaines de mètres ?), 27 1-5 (22 82 17 14 14 ; l'octet 4 passe parfois de 0x14 à 0x0A sans lien avec les repères), 27 14-15 (4423 → 3005 → 2780 au fil de la soirée, baisse en charge : autonomie restante ?).

Deuxième session (18:16) : aucun changement pour le phare, le klaxon ni le clignotant. Ces états ne sont pas transmis par la G2. La trame de 128 octets reçue à la connexion ne contient que des FF (vide).

### Commandes (écriture sans réponse sur FFF1) — à confirmer sur la G2 2026

Il n'existe pas d'app officielle KuKirin pour la G2. Les paramètres ci-dessous viennent du code public de l'app web indépendante KuKirin Co-Pilot (app.kukirin-apps.com), prévue pour G2 / G3 / G4. Seules les valeurs ont été reprises, pas le code.

Format : `F0 4C <paramètre> <valeur>` (4 octets).

| Paramètre | Rôle | Valeurs | Dans l'app |
|---|---|---|---|
| 0x21 | régulateur | 1 activé, 0 désactivé | oui — fonctionne |
| 0x02 | démarrage | 0 sans poussée (zero start), 1 avec poussée | oui — fonctionne |
| 0x03 | mode / vitesse | 1, 2, 3 (0 = mode piéton) | oui — fonctionne, contrôlé par la télémétrie |
| 0x25 | phare | 1 / 0 | oui — fonctionne |
| 0x20 | unités | 1 miles, 0 km | oui — fonctionne |
| 0x09 | feux de détresse | 1 / 0 | non — sans effet sur la G2 2026 |
| 0x07 | luminosité écran | 0 à 5 | non |
| 0x04 | verrouillage | 1 / 0 | non |
| 0x29 | verrouillage écran | 0 activé, 1 désactivé | non |
| 0x31 | limite de vitesse (1 = moteur coupé) | km/h | **bloqué** |

`F0 66 FF` = réinitialisation usine : **bloqué** dans l'app, même en envoi brut.

Lecture des réglages : la même source lit le démarrage sans poussée dans l'octet 2 de la trame 27 (0x82) et le régulateur dans l'octet 4 (0x21). Sur la G2 2026, l'octet 2 reste à 0x82 même après avoir désactivé le démarrage sans poussée : ces réglages ne sont pas relus, l'app mémorise le dernier envoyé. Aucune commande connue pour le klaxon ni pour les clignotants gauche / droite.

## Comment compléter

1. **Télémétrie** : onglet Explorateur › Analyseur de trames › Démarrer une session. Toucher un repère juste avant chaque action (phare, frein, roue qui tourne, vitesse 1/2/3), attendre 3 s, puis arrêter et partager le fichier.
2. **Commandes** : onglet Commandes, trottinette à l'arrêt, une commande à la fois, en vérifiant l'écran de la trottinette. Une session d'analyse en parallèle montre si l'octet attendu change.

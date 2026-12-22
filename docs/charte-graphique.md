# Charte graphique DashTools

Version 1.1 · décembre 2026 · s'applique à DashTools à partir de la v0.5.0 et sert de base aux autres apps Dash.

Les valeurs de cette page sont celles du code : `packages/dash_core/lib/src/dash_theme.dart` (couleurs, typographie, composants) et `packages/dash_core/lib/src/dash_shell.dart` (navigation, accueil). Si l'un change, mettre l'autre à jour.

![Accueil DashTools](capture-accueil.png)

## Sommaire

1. [Identité](#1-identité)
2. [Icône](#2-icône)
3. [Couleurs](#3-couleurs)
4. [Couleurs des modules](#4-couleurs-des-modules)
5. [Typographie](#5-typographie)
6. [Espacements, rayons et bordures](#6-espacements-rayons-et-bordures)
7. [Iconographie](#7-iconographie)
8. [Composants](#8-composants)
9. [Pages de référence (maquettes)](#9-pages-de-référence-maquettes)
10. [Mise en page adaptative](#10-mise-en-page-adaptative)
11. [Thème sombre](#11-thème-sombre)
12. [Accessibilité](#12-accessibilité)
13. [Ton et rédaction](#13-ton-et-rédaction)
14. [Fichiers sources](#14-fichiers-sources)

## 1. Identité

DashTools est la boîte à outils de terrain de l'écosystème Dash : caméras, réseau, mises à jour, puis d'autres outils. L'interface doit paraître **fiable, technique et sans fioritures** : un vert franc pour agir, une barre latérale bleu nuit, beaucoup de blanc, des cartes nettes, et une illustration douce par module pour s'y retrouver d'un coup d'œil.

| Élément | Valeur |
| --- | --- |
| Nom | **DashTools** (un seul mot, D et T majuscules) |
| Signature | Boîte à outils Dash |
| Couleur de marque | Vert DashTools `#038432` |
| Symbole | Un « D » blanc traversé par une clé plate |

## 2. Icône

![Icône aux différentes tailles](charte/icone-tailles.png)

L'icône est un carré arrondi vert `#038432` portant un « D » blanc dont la partie basse est découpée par une clé plate verte. Le « D » rappelle Dash, la clé rappelle l'outillage.

### Fichiers

| Usage | Fichier |
| --- | --- |
| Source (multi-tailles 16 à 256 px) | `assets/branding/DashTools.ico` |
| PNG 256 px | `assets/branding/dashtools-icon-256.png` |
| Windows (exe, barre des tâches) | `apps/dashtools/windows/runner/resources/app_icon.ico` |
| Android | `apps/dashtools/android/app/src/main/res/mipmap-*/ic_launcher.png` |
| iOS (sans transparence, fond `#038432`) | `apps/dashtools/ios/Runner/Assets.xcassets/AppIcon.appiconset/` |
| macOS | `apps/dashtools/macos/Runner/Assets.xcassets/AppIcon.appiconset/` |
| Dans l'app (widget `DashLogo`) | `packages/dash_core/assets/logo.png` |

La plus grande source disponible fait 256 px : les tailles 512 et 1024 px (macOS, App Store) en sont agrandies. Pour une publication sur les stores, refaire l'icône en vecteur (SVG) ou en 1024 px.

### Zone de protection

![Zone de protection](charte/icone-zone-protection.png)

Laisser autour de l'icône un espace libre d'au moins **un quart de sa largeur** (pointillés). Rien (texte, bord, autre logo) ne doit y entrer.

### Fonds autorisés

![Icône sur fond blanc, barre latérale et vert](charte/icone-fonds.png)

Fond blanc ou clair, fond de la barre latérale `#0E1830`, ou vert DashTools (avec une ombre portée douce, comme dans l'en-tête de l'accueil).

### À ne pas faire

- Changer les couleurs de l'icône, l'inverser ou la passer en dégradé.
- La déformer, la faire pivoter ou recadrer le « D ».
- Ajouter un contour, un reflet ou un texte dans le carré.
- La poser sur une photo ou un fond chargé.
- L'afficher sous 16 px.

### Logo avec le nom

Dans la barre latérale, l'icône (44 px) est suivie du nom **DashTools** en gras blanc, 22 px. Sur mobile, l'accueil commence par l'icône (52 px) et le nom en très gros (32 px). Écart entre l'icône et le texte : 12 à 14 px.

## 3. Couleurs

### Couleurs de marque

| | Nom | Hex | Rôle | Constante |
| --- | --- | --- | --- | --- |
| ![](charte/vert.png) | Vert DashTools | `#038432` | Couleur principale : boutons, élément de menu actif, onglet actif, cases cochées | `DashTheme.green` |
| ![](charte/vert-fonce.png) | Vert foncé | `#026D28` | Texte vert sur fond vert pâle (« Connecté », « Recherche terminée », compteur) | `DashTheme.greenDark` |
| ![](charte/vert-pale.png) | Vert pâle | `#E3F8ED` (bordure `#BDEBD0`) | Bandeaux d'état, appareil sélectionné, pastilles d'icône | `DashTheme.greenTint` |
| ![](charte/en-ligne.png) | En ligne | `#16C45F` | Pastille ronde « Connecté » / « En ligne » | `DashTheme.online` |
| ![](charte/vert-clair.png) | Vert clair | `#4ADE80` | Couleur principale du thème sombre | `DashTheme.greenLight` |
| ![](charte/barre-laterale.png) | Bleu nuit | `#0E1830` | Fond de la barre latérale (clair comme sombre) | `DashTheme.sidebar` |
| ![](charte/ambre.png) | Ambre | `#F59E0B` | Accent ponctuel : attention. Jamais pour du texte sur blanc | `DashTheme.amber` |

### Neutres (thème clair)

| | Nom | Hex | Rôle |
| --- | --- | --- | --- |
| ![](charte/fond-clair.png) | Fond clair | `#F1F4FB` | Fond des pages (`surface`), légèrement bleuté |
| ![](charte/blanc.png) | Blanc | `#FFFFFF` | Cartes, champs, barre du bas (`surfaceContainerLowest`) |
| ![](charte/bordure-claire.png) | Bordure claire | `#E0E6EF` | Bordures de cartes et de champs, séparateurs (`outlineVariant`) |

Le texte utilise les couleurs `onSurface` (texte principal) et `onSurfaceVariant` (texte secondaire) générées par Material 3 à partir du vert.

### Règles d'usage

- Une page n'a qu'une action principale en vert plein (`FilledButton`). Les autres actions sont en contour (`OutlinedButton`) ou en texte.
- Le vert sert à agir ou à montrer l'état actif, pas à décorer. Le texte vert sur fond vert pâle est en vert foncé `#026D28`.
- L'ambre reste rare : une pastille, un point d'attention. Les erreurs utilisent `colorScheme.error` (rouge Material).
- Pas de dégradé dessiné dans l'interface (le rendu Flutter peut le faire en bandes) : aplats et formes simples. Les douceurs de couleur passent par les illustrations, qui sont des images.

## 4. Couleurs des modules

Chaque module a une **illustration** (`DashModule.illustration`, image 3D douce sur fond pastel) et une **couleur d'accent** (`DashModule.accent`) assortie, utilisée quand l'illustration manque (icône sur fond de la couleur à 14 %).

| Illustration | Module | Accent | Icône Material | Bouton de l'accueil |
| --- | --- | --- | --- | --- |
| <img src="charte/illustration-cameras.png" width="160"> | Caméras | ![](charte/module-cameras.png) | `videocam_outlined` | Rechercher des caméras |
| <img src="charte/illustration-projets.png" width="160"> | Projets | ![](charte/module-projets.png) | `folder_outlined` | Ouvrir les projets |
| <img src="charte/illustration-reseau.png" width="160"> | Réseau | ![](charte/module-reseau.png) | `lan_outlined` | Gérer le réseau |
| (icône) | Navigateur IE | ![](charte/module-navigateur-ie.png) | `language` | Ouvrir une adresse |
| <img src="charte/illustration-mises-a-jour.png" width="160"> | Mises à jour | ![](charte/module-mises-a-jour.png) | `system_update_alt` | Vérifier les mises à jour |

Les illustrations sont dans `packages/<module>/assets/illustration.png` (environ 410 × 262 px, ratio 1,57). Pour un nouveau module : une illustration dans le même style (objet 3D arrondi, fond pastel de sa couleur avec une vague plus claire), une couleur distincte des autres (par exemple rose `#EC4899`), un verbe d'action pour le bouton, une description courte pour le mobile (`shortDescription`).

## 5. Typographie

DashTools utilise la police système (Segoe UI sur Windows, San Francisco sur macOS et iOS, Roboto sur Android, la police par défaut sous Linux) : rien à embarquer, rendu net partout.

| Style | Taille | Graisse | Usage |
| --- | --- | --- | --- |
| `displaySmall` | 44 (32 sur mobile) | Extra-gras (800) | Titre « Accueil », nom de l'app sur l'accueil mobile |
| Barre d'app | 34 | Extra-gras (800) | Titre des autres pages (« Caméras »...) |
| `headlineMedium` | 34 (30 sur mobile) | Extra-gras (800) | Titres de section (« Outils ») |
| `headlineSmall` | 26 | Gras (700) | Titre des cartes d'outil |
| `titleLarge` | 22 | Gras (700) | Titres de panneau (« Recherche », « Appareils détectés »), nom dans la barre latérale |
| `titleMedium` | 16 à 17 | Semi-gras à gras | Libellés de boutons, adresses IP, bandeau réseau |
| `titleSmall` | 14 | Gras (700) | Libellés au-dessus des champs (« Plage IP », « Masque ») |
| `bodyMedium` | 14 | Normal | Texte courant |
| `bodyLarge` | 16 | Normal, interligne 1,4 | Descriptions des cartes d'outil, cases à cocher |
| `bodySmall` | 12 | Normal | Aides des champs, version dans la barre latérale |

## 6. Espacements, rayons et bordures

**Grille de 4 px.** Espacements courants : 4, 8, 12, 16, 20, 24, 28, 32.

| Élément | Valeur |
| --- | --- |
| Marge des pages | 32 px (grand écran), 16 px (mobile) |
| Espace entre cartes de la grille | 12 px |
| Marge intérieure des cartes | 16 à 20 px |
| Rayon des cartes et dialogues | 16 px (`DashTheme.radius`) |
| Rayon de l'en-tête de l'accueil | 20 px |
| Rayon des boutons, champs, éléments de menu, snackbars | 12 px |
| Rayon des puces (chips) | 10 px |
| Rayon des pastilles d'icône de module | 14 px |
| Bordures | 1 px `outlineVariant` ; champ actif : 2 px vert |
| Ombres | Aucune sur les cartes (élévation 0) ; seule l'icône de l'en-tête porte une ombre douce |

## 7. Iconographie

- Icônes **Material Symbols en version contour** (`*_outlined`) dans l'app, taille 22 à 26 px dans la navigation et les listes, 20 px dans les boutons.
- Une icône par idée, sans texte dedans.
- Dans la barre latérale, l'icône prend la couleur du module quand il est ouvert, sinon blanc à 70 %.

## 8. Composants

### Barre latérale (grand écran)

- Largeur 240 px, repliée à 88 px (icônes seules avec info-bulle) entre 720 et 1000 px de large, ou au choix avec « Réduire le menu » (en bas, choix mémorisé) au-delà.
- Fond bleu nuit `#0E1830`. En haut : icône 44 px et nom. En bas : la version (« v0.5.0 ») en blanc à 54 %.
- Un élément par destination (Accueil, puis les modules), icône contour 24 px et libellé 16 px blanc à 82 %.
- Élément actif : pastille **vert plein** `#038432`, rayon 12 px, texte blanc gras.

### Barre du bas (mobile, moins de 720 px)

Fond blanc, filet en haut. Chaque onglet : icône au-dessus du libellé ; l'onglet actif est une pastille vert plein à rayon 14 px, icône et texte blancs.

### Bandeau réseau (accueil)

Fond vert pâle `#E3F8ED`, bordure `#BDEBD0`, rayon 16 px. De gauche à droite : icône de la connexion (filaire ou Wi-Fi) dans un carré vert à 10 %, filet vertical, « Ethernet • 192.168.1.20 » en semi-gras, pastille verte `#16C45F` et « Connecté » en vert foncé, puis le lien souligné « Configurer » (ouvre le module Réseau, masqué sur mobile). Sans connexion : fond gris, pastille et texte « Déconnecté » en rouge.

### Carte d'outil (accueil grand écran)

Carte blanche à bordure fine, jusqu'à 3 par ligne, espacées de 18 px. En haut l'illustration pleine largeur (ratio 1,57), puis le titre (26 px gras), la description (2 lignes) et un bouton vert pleine largeur avec le verbe d'action et une flèche → à droite. Toute la carte est cliquable.

### Ligne d'outil (accueil mobile)

Carte blanche : vignette de l'illustration 120 × 92 px à rayon 14, titre (22 px gras), description courte, chevron vert à droite.

### Cartes

Fond blanc, bordure 1 px `#E0E6EF`, rayon 16 px, sans ombre. Les colonnes d'une page (« Recherche », « Appareils détectés », « Détails ») sont des cartes de ce type, marge intérieure 20 px.

### Élément de liste (appareil détecté)

Fond blanc, bordure 1 px, rayon 14 px. Pastille 52 px vert pâle avec l'icône caméra verte, adresse IP en gras, « Marque · méthode » en gris, chevron à droite. Sélectionné : bordure vert 2 px et fond vert pâle.

### Bandeau d'état

Fond vert pâle, rayon 12 px, texte vert foncé gras : pendant la recherche, un indicateur circulaire et une barre de progression ; à la fin, une coche « Recherche terminée · N adresses analysées ».

### Panneau réduit

Colonne de 72 px : double chevron en haut pour agrandir, puis l'essentiel. Recherche : son titre à la verticale et le bouton Rechercher rond en bas. Appareils : compteur et une pastille vert pâle par caméra (icône et fin de l'adresse IP, info-bulle avec le nom), bordure verte 2 px pour la caméra choisie. Sur mobile, la carte se réduit à son titre.

### Plein écran

Bouton `fullscreen` à droite du titre du panneau. Le panneau occupe toute la fenêtre, sans barre latérale ni titre de page ; Échap pour revenir. Dès 900 px de large, l'aperçu est à gauche et les réglages à droite.

### Onglets

Deux onglets ou plus sur toute la largeur, texte 16 px gras ; l'onglet actif est vert avec un soulignement vert de 3 px, les autres gris avec un filet de 1,5 px (fiche caméra : Général / Paramètres avancés).

### Aperçu vidéo

Image 16:9 à rayon 12 px. Étiquette « ● DIRECT » (point rouge, fond noir à 54 %) en haut à gauche, bouton plein écran rond en bas à droite. Sans image : fond ardoise `#1E293B` et message centré.

### Tableau d'informations

Lignes séparées par un filet 1 px : libellé gris à gauche, valeur sélectionnable à droite (numéro de série, adresse MAC, firmware).

### Boutons

| Type | Usage |
| --- | --- |
| `FilledButton` (vert plein, texte blanc) | Action principale (Rechercher, Enregistrer, boutons des cartes d'outil) |
| `OutlinedButton` (contour vert 1,5 px, texte vert) | Annuler à côté d'Enregistrer, actions secondaires |
| `TextButton` | Actions tertiaires, Annuler |
| `IconButton` | Actions de barre d'app (Actualiser) |

Rayon 12 px, marge intérieure 20 × 14 px ; 52 px de haut et texte 16 à 17 px gras pour les boutons de bas de panneau.

### Champs de saisie

Fond blanc, bordure 1 px `outlineVariant`, rayon 12 px ; au focus, bordure verte 2 px. Libellé en gras **au-dessus** du champ (pas de libellé flottant), texte d'aide en dessous. Champ en lecture seule : fond gris bleuté `#E9EEF7`. Deux champs liés vont côte à côte (Adresse IP | Masque).

### Cases à cocher et interrupteurs

Cases vertes à rayon 5 px, libellé 16 px à droite, regroupées sous un intertitre gras (« Méthodes », « Fabricants »). Interrupteur pour un réglage on/off (« Activer le DHCP »).

### Barres d'app

Fond de la page, sans ombre ni filet : seul le titre de la page, 34 px extra-gras, aligné à gauche (76 px de haut).

### Messages

Snackbars flottantes à rayon 12 px. Bannière de mise à jour en haut de l'app (module Mises à jour).

## 9. Pages de référence (maquettes)

Ces maquettes font foi pour le dessin des pages. Les captures montrent le rendu actuel de l'app.

### Accueil, grand écran

| Maquette | Rendu dans l'app |
| --- | --- |
| ![Maquette accueil desktop](maquettes/accueil-desktop.png) | ![Accueil desktop](capture-accueil.png) |

Titre « Accueil », bandeau réseau, intertitre « Outils », une carte par outil avec illustration et bouton d'action.

### Accueil, mobile

| Maquette | Rendu dans l'app |
| --- | --- |
| <img src="maquettes/accueil-mobile.png" width="300"> | <img src="capture-accueil-etroit.png" width="300"> |

Logo et nom en tête, bandeau réseau, lignes d'outil, barre du bas à onglet actif vert.

### Caméras : Général

| Maquette | Rendu dans l'app |
| --- | --- |
| ![Maquette caméras](maquettes/cameras.png) | ![Caméras](capture-decouverte.png) |

Trois colonnes : **Recherche** (plage IP, méthodes, fabricants, bouton Rechercher en bas), **Appareils détectés** (compteur, bandeau d'état, liste), **Détails de la caméra** (état « En ligne », aperçu en direct, marque et modèle, onglets, nom, adresse IP, masque, passerelle, port HTTP, boutons Annuler / Enregistrer). Avant la connexion, la colonne demande l'utilisateur et le mot de passe ; « Plus de réglages » ouvre la fiche complète (mot de passe, DNS, NTP, redémarrage).

### Caméras : Paramètres avancés

| Maquette | Rendu dans l'app |
| --- | --- |
| ![Maquette paramètres avancés](maquettes/cameras-parametres-avances.png) | ![Paramètres avancés](capture-camera-avance.png) |

Interrupteur DHCP, ports RTSP et HTTPS (lecture seule : non modifiables par ISAPI / ONVIF dans DashTools), puis numéro de série, adresse MAC et version du firmware.

## 10. Mise en page adaptative

| Largeur de fenêtre | Navigation | Accueil |
| --- | --- | --- |
| moins de 720 px | Barre du bas | Lignes d'outil, marges 16 px |
| 720 à 1000 px | Barre latérale repliée (88 px) | Cartes d'outil, 2 colonnes |
| plus de 1000 px | Barre latérale complète (240 px) ou réduite (88 px) | Cartes d'outil, 3 colonnes (colonne minimale 300 px) |

Page Caméras, selon la largeur disponible à droite de la barre latérale : moins de 700 px, une colonne (la fiche s'ouvre en plein écran) ; 700 à 1000 px, Recherche + Appareils ; plus de 1000 px, les trois colonnes.

Les grilles de cartes utilisent `ResponsiveGrid` (1 à 4 colonnes, disposition en maçonnerie).

## 11. Thème sombre

L'app suit le réglage clair / sombre du système.

| | Nom | Hex | Rôle |
| --- | --- | --- | --- |
| ![](charte/fond-sombre.png) | Fond sombre | `#0A1122` | Fond des pages |
| ![](charte/vert-clair.png) | Vert clair | `#4ADE80` | Couleur principale (texte des boutons pleins : `#00391A`) |
| ![](charte/bordure-sombre.png) | Bordure sombre | `#24314D` | Bordures et séparateurs |

Cartes `#111A2E`, conteneurs `#1A2742`. La barre latérale, les bandeaux vert pâle et les illustrations gardent les mêmes couleurs qu'en clair.

## 12. Accessibilité

Contrastes mesurés (WCAG 2.1) :

| Texte / fond | Contraste | Niveau |
| --- | --- | --- |
| Blanc sur vert `#038432` | 4,8 : 1 | AA |
| Blanc sur vert foncé `#026D28` | 6,5 : 1 | AA |
| Vert foncé `#026D28` sur vert pâle `#E3F8ED` | 5,9 : 1 | AA |
| Vert `#038432` sur vert pâle | 4,3 : 1 | gros texte seulement : utiliser le vert foncé |
| Blanc sur bleu nuit `#0E1830` | 17,6 : 1 | AAA |
| Vert clair `#4ADE80` sur fond sombre | 10,8 : 1 | AAA |
| Ambre sur bleu nuit | 8,2 : 1 | AAA |
| Blanc sur ambre `#F59E0B` | 2,2 : 1 | **à éviter** |

- Ne jamais écrire en blanc sur l'ambre ni en ambre sur blanc.
- Zones cliquables d'au moins 40 × 40 px (éléments de menu : 44 px de haut).
- L'état actif ne repose jamais sur la couleur seule : fond, graisse du texte et pastille changent ensemble.
- Info-bulle sur chaque icône sans texte (barre latérale repliée, boutons d'icône).

## 13. Ton et rédaction

- Interface en **français**, vouvoiement implicite : verbes à l'infinitif sur les boutons (« Rechercher », « Appliquer », « Installer la mise à jour »).
- Phrases courtes, termes du métier (DHCP, ONVIF, ISAPI) sans les expliquer dans les boutons, mais en aide sous les champs.
- Messages d'erreur : ce qui s'est passé, puis quoi faire (« nmcli introuvable : NetworkManager est requis »).
- Guillemets français « … », espace avant « : », « ; », « ? » et « ! ».

## 14. Fichiers sources

| Quoi | Où |
| --- | --- |
| Couleurs, typographie, composants | `packages/dash_core/lib/src/dash_theme.dart` |
| Barre latérale, barre du bas, accueil, cartes d'outil | `packages/dash_core/lib/src/dash_shell.dart` |
| Bandeau réseau | `packages/dash_core/lib/src/network_status.dart` |
| Page Caméras, colonne Détails | `packages/module_cameras/lib/src/discovery_page.dart`, `camera_panel.dart` |
| Illustration d'un module | `packages/<module>/assets/illustration.png` |
| Maquettes | `docs/maquettes/` |
| Logo dans l'app | `packages/dash_core/lib/src/dash_logo.dart` |
| Couleur d'un module | `accent` dans la classe du module (`*_module.dart`) |
| Icône | `assets/branding/` |
| Nuanciers et visuels de cette page | `docs/charte/` |

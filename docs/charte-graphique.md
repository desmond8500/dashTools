# Charte graphique DashTools

Version 1.0 · décembre 2026 · s'applique à DashTools à partir de la v0.5.0 et sert de base aux autres apps Dash.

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
9. [Mise en page adaptative](#9-mise-en-page-adaptative)
10. [Thème sombre](#10-thème-sombre)
11. [Accessibilité](#11-accessibilité)
12. [Ton et rédaction](#12-ton-et-rédaction)
13. [Fichiers sources](#13-fichiers-sources)

## 1. Identité

DashTools est la boîte à outils de terrain de l'écosystème Dash : caméras, réseau, mises à jour, puis d'autres outils. L'interface doit paraître **fiable, technique et sans fioritures** : un vert franc, beaucoup de blanc, des cartes nettes, et une seule couleur vive par module pour s'y retrouver d'un coup d'œil.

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

Fond blanc ou clair, fond de la barre latérale `#0B1F14`, ou vert DashTools (avec une ombre portée douce, comme dans l'en-tête de l'accueil).

### À ne pas faire

- Changer les couleurs de l'icône, l'inverser ou la passer en dégradé.
- La déformer, la faire pivoter ou recadrer le « D ».
- Ajouter un contour, un reflet ou un texte dans le carré.
- La poser sur une photo ou un fond chargé.
- L'afficher sous 16 px.

### Logo avec le nom

Dans l'app, l'icône est suivie du nom **DashTools** en gras et de la signature *Boîte à outils Dash* en dessous, en plus petit et plus clair (barre latérale). Écart entre l'icône et le texte : 12 px.

## 3. Couleurs

### Couleurs de marque

| | Nom | Hex | Rôle | Constante |
| --- | --- | --- | --- | --- |
| ![](charte/vert.png) | Vert DashTools | `#038432` | Couleur principale : boutons, onglet actif, liens, en-tête de l'accueil | `DashTheme.green` |
| ![](charte/vert-fonce.png) | Vert foncé | `#026D28` | Couleur secondaire, formes de l'en-tête, survols | `DashTheme.greenDark` |
| ![](charte/vert-clair.png) | Vert clair | `#4ADE80` | Couleur principale du thème sombre, repère « Accueil » dans la barre latérale | `DashTheme.greenLight` |
| ![](charte/barre-laterale.png) | Barre latérale | `#0B1F14` | Fond de la barre latérale (clair comme sombre) | `DashTheme.sidebar` |
| ![](charte/ambre.png) | Ambre | `#F59E0B` | Accent ponctuel : pastille de l'en-tête, attention. Jamais pour du texte sur blanc | `DashTheme.amber` |

### Neutres (thème clair)

| | Nom | Hex | Rôle |
| --- | --- | --- | --- |
| ![](charte/fond-clair.png) | Fond clair | `#F6F9F7` | Fond des pages (`surface`) |
| ![](charte/blanc.png) | Blanc | `#FFFFFF` | Cartes, champs, barre du bas (`surfaceContainerLowest`) |
| ![](charte/bordure-claire.png) | Bordure claire | `#E1E8E3` | Bordures de cartes et de champs, séparateurs (`outlineVariant`) |

Le texte utilise les couleurs `onSurface` (texte principal) et `onSurfaceVariant` (texte secondaire) générées par Material 3 à partir du vert.

### Règles d'usage

- Une page n'a qu'une action principale en vert plein (`FilledButton`). Les autres actions sont en contour (`OutlinedButton`) ou en texte.
- Le vert sert à agir ou à montrer l'état actif, pas à décorer.
- L'ambre reste rare : une pastille, un point d'attention. Les erreurs utilisent `colorScheme.error` (rouge Material).
- Pas de dégradé dans l'interface : aplats et formes simples.

## 4. Couleurs des modules

Chaque module a une couleur d'accent (`DashModule.accent`), utilisée pour l'icône de sa tuile sur l'accueil (sur un fond de la même couleur à 12 % d'opacité) et pour son icône et sa pastille dans la barre latérale quand il est ouvert.

| | Module | Hex | Icône Material |
| --- | --- | --- | --- |
| ![](charte/module-cameras.png) | Caméras | `#8B5CF6` | `videocam_outlined` |
| ![](charte/module-reseau.png) | Réseau | `#0891B2` | `lan_outlined` |
| ![](charte/module-mises-a-jour.png) | Mises à jour | `#F59E0B` | `system_update_alt` |

Pour un nouveau module : choisir une couleur nettement distincte des autres et du vert DashTools (violet, cyan, ambre, puis par exemple rose `#DB2777` ou indigo `#4F46E5`), puis l'ajouter à ce tableau. Sans couleur, le module prend le vert de l'app.

## 5. Typographie

DashTools utilise la police système (Segoe UI sur Windows, San Francisco sur macOS et iOS, Roboto sur Android, la police par défaut sous Linux) : rien à embarquer, rendu net partout.

| Style | Taille | Graisse | Usage |
| --- | --- | --- | --- |
| `headlineMedium` | 28 | Gras (700), interlettrage −0,5 | Titre de l'en-tête de l'accueil (grand écran) |
| `headlineSmall` | 24 | Gras (700), interlettrage −0,3 | Titre de l'en-tête (mobile) |
| `titleLarge` | 22 | Gras (700) | Titres de section (« Outils ») |
| Barre d'app | 20 | Gras (700) | Titre de chaque page |
| `titleMedium` | 16 | Semi-gras (600) | Titre des cartes et tuiles, nom de l'app dans la barre latérale |
| `bodyMedium` | 14 | Normal | Texte courant |
| `bodySmall` | 12 | Normal, interligne 1,4 | Descriptions des tuiles, aides des champs |
| `labelSmall` | 11 | Semi-gras, majuscules, interlettrage 1,2 | Intitulés de groupe (« NAVIGATION ») |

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

- Icônes **Material Symbols en version contour** (`*_outlined`) dans l'app, taille 22 à 26 px dans la navigation et les tuiles, 20 px dans les boutons.
- Une icône par idée, sans texte dedans.
- Dans la barre latérale, l'icône prend la couleur du module quand il est ouvert, sinon blanc à 70 %.

## 8. Composants

### Barre latérale (grand écran)

- Largeur 248 px, repliée à 84 px (icônes seules avec info-bulle) entre 720 et 1000 px de large.
- Fond `#0B1F14`. En haut : icône 40 px, nom, signature.
- Intitulé « NAVIGATION », puis un élément par destination (Accueil, puis les modules).
- Élément actif : fond blanc à 10 %, texte blanc semi-gras, icône et pastille de 6 px à la couleur du module.

### Barre du bas (mobile, moins de 720 px)

`NavigationBar` Material sur fond blanc, indicateur vert à 14 %.

### En-tête de l'accueil

![En-tête sur mobile](capture-accueil-etroit.png)

Bloc vert `#038432`, rayon 20 px, avec deux disques décoratifs (blanc à 10 %, vert foncé) et une pastille ambre en haut à droite. Contenu : icône 72 px (52 px sur mobile) avec ombre douce, nom de l'app en blanc, puis « Boîte à outils Dash · N outils disponibles » en blanc à 85 %.

### Tuile de module

Carte blanche à bordure fine. En haut : pastille 48 × 48 px de la couleur du module à 12 % avec l'icône en couleur pleine, et une flèche à droite. En dessous : titre (`titleMedium`) et description (`bodySmall`, couleur secondaire). Toute la tuile est cliquable.

### Cartes

Fond blanc, bordure 1 px `#E1E8E3`, rayon 16 px, sans ombre. Les listes de résultats (caméras, cartes réseau) suivent ce modèle.

![Module Caméras](capture-decouverte.png)

### Boutons

| Type | Usage |
| --- | --- |
| `FilledButton` (vert plein, texte blanc) | Action principale de la page (Rechercher, Appliquer, Enregistrer) |
| `OutlinedButton` | Actions secondaires |
| `TextButton` | Actions tertiaires, Annuler |
| `IconButton` | Actions de barre d'app (Actualiser) |

Rayon 12 px, marge intérieure 20 × 14 px.

### Champs de saisie

Fond blanc, bordure 1 px `outlineVariant`, rayon 12 px ; au focus, bordure verte 2 px. Libellé flottant, texte d'aide en dessous.

### Puces (chips)

Filtres activables (méthodes de recherche, marques) : rayon 10 px, fond vert pâle quand sélectionnées, coche à gauche.

### Barres d'app

Fond de la page, sans ombre ni teinte, simple filet de 1 px en bas. Titre à gauche, 20 px gras.

### Messages

Snackbars flottantes à rayon 12 px. Bannière de mise à jour en haut de l'app (module Mises à jour).

## 9. Mise en page adaptative

| Largeur de fenêtre | Navigation | Accueil |
| --- | --- | --- |
| moins de 720 px | Barre du bas | 1 colonne, marges 16 px |
| 720 à 1000 px | Barre latérale repliée (84 px) | 2 colonnes |
| plus de 1000 px | Barre latérale complète (248 px) | 3 à 4 colonnes (colonne minimale 280 px) |

Les grilles de cartes utilisent `ResponsiveGrid` (1 à 4 colonnes, disposition en maçonnerie).

## 10. Thème sombre

L'app suit le réglage clair / sombre du système.

| | Nom | Hex | Rôle |
| --- | --- | --- | --- |
| ![](charte/fond-sombre.png) | Fond sombre | `#0C130F` | Fond des pages |
| ![](charte/vert-clair.png) | Vert clair | `#4ADE80` | Couleur principale (texte des boutons pleins : `#00391A`) |
| ![](charte/bordure-sombre.png) | Bordure sombre | `#223529` | Bordures et séparateurs |

Cartes `#101A14`, conteneurs `#182821`. La barre latérale et l'en-tête de l'accueil gardent les mêmes couleurs qu'en clair.

## 11. Accessibilité

Contrastes mesurés (WCAG 2.1) :

| Texte / fond | Contraste | Niveau |
| --- | --- | --- |
| Blanc sur vert `#038432` | 4,8 : 1 | AA |
| Blanc sur vert foncé `#026D28` | 6,5 : 1 | AA |
| Vert `#038432` sur fond clair `#F6F9F7` | 4,6 : 1 | AA |
| Blanc sur barre latérale `#0B1F14` | 17,2 : 1 | AAA |
| Vert clair `#4ADE80` sur fond sombre | 10,8 : 1 | AAA |
| Ambre sur barre latérale | 8,0 : 1 | AAA |
| Blanc sur ambre `#F59E0B` | 2,2 : 1 | **à éviter** |

- Ne jamais écrire en blanc sur l'ambre ni en ambre sur blanc.
- Zones cliquables d'au moins 40 × 40 px (éléments de menu : 44 px de haut).
- L'état actif ne repose jamais sur la couleur seule : fond, graisse du texte et pastille changent ensemble.
- Info-bulle sur chaque icône sans texte (barre latérale repliée, boutons d'icône).

## 12. Ton et rédaction

- Interface en **français**, vouvoiement implicite : verbes à l'infinitif sur les boutons (« Rechercher », « Appliquer », « Installer la mise à jour »).
- Phrases courtes, termes du métier (DHCP, ONVIF, ISAPI) sans les expliquer dans les boutons, mais en aide sous les champs.
- Messages d'erreur : ce qui s'est passé, puis quoi faire (« nmcli introuvable : NetworkManager est requis »).
- Guillemets français « … », espace avant « : », « ; », « ? » et « ! ».

## 13. Fichiers sources

| Quoi | Où |
| --- | --- |
| Couleurs, typographie, composants | `packages/dash_core/lib/src/dash_theme.dart` |
| Barre latérale, accueil, tuiles | `packages/dash_core/lib/src/dash_shell.dart` |
| Logo dans l'app | `packages/dash_core/lib/src/dash_logo.dart` |
| Couleur d'un module | `accent` dans la classe du module (`*_module.dart`) |
| Icône | `assets/branding/` |
| Nuanciers et visuels de cette page | `docs/charte/` |

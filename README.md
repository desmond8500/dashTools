# <img src="assets/branding/dashtools-icon-256.png" width="40" align="top"> DashTools

Boîte à outils multifonction (Windows, macOS, Linux, Android, iOS) de l'écosystème Dash, en Flutter.

Modules :

- **Caméras** : détecter et reconfigurer les caméras **Hikvision**, **Honeywell**, **Dahua** et **Imou** sur n'importe quelle plage réseau ;
- **Projets** : garder les appareils de chaque site dans des projets et sous-projets, avec leurs caractéristiques et leurs mots de passe chiffrés ;
- **Réseau** : modifier l'adresse IP des cartes réseau du PC, basculer DHCP / statique, appliquer des profils prédéfinis ;
- **Navigateur IE** (Windows) : ouvrir l'interface web des vieilles caméras et contrôleurs d'accès avec le moteur Internet Explorer ;
- **Mises à jour** : DashTools vérifie les nouvelles versions publiées sur GitHub et s'installe tout seul sous Windows.

![Accueil](docs/capture-accueil.png)

![Découverte](docs/capture-decouverte.png)

![Paramètres avancés](docs/capture-camera-avance.png)

![Fiche caméra](docs/capture-camera.png)

L'interface s'adapte à la taille de la fenêtre : les cartes passent de 1 à 4 colonnes (`ResponsiveGrid` dans `dash_core`), et sur grand écran le panneau de recherche se place à gauche des résultats.

## Icône et design

La charte graphique complète (icône, couleurs, typographie, composants, couleurs des modules, accessibilité) est dans **[docs/charte-graphique.md](docs/charte-graphique.md)**.

- Icône : `assets/branding/DashTools.ico`, déclinée pour Windows, Android, iOS, macOS et dans l'app (`DashLogo`).
- Thème commun dans `dash_core` (`DashTheme`) : vert `#038432`, barre latérale bleu nuit, cartes à bordure fine.
- Chaque module définit son illustration, son bouton d'action et sa couleur d'accent (`DashModule`).
- Maquettes de référence dans `docs/maquettes/`.

## Structure

```
apps/dashtools          App Flutter (enregistre les modules dans le shell)
packages/dash_core      Shell commun : contrat DashModule, navigation adaptative, thème
packages/module_cameras Module Caméras (interface Flutter)
packages/cam_net        Moteur réseau pur Dart : découverte + clients ISAPI / CGI Dahua / ONVIF
packages/module_projects Module Projets (interface Flutter)
packages/project_store  Pur Dart : projets, appareils et coffre des mots de passe (projects.json)
packages/module_network Module Réseau (interface Flutter)
packages/module_web      Module Navigateur IE (interface Flutter)
packages/web_ie          Pur Dart : lancement de DashToolsWeb.exe et adresses récentes
apps/dashtools/windows/web_ie  DashToolsWeb.exe : fenêtre du navigateur (C#, .NET Framework, 32 bits)
packages/dash_update    Mises à jour depuis les GitHub Releases (vérification, bannière, installation Windows)
packages/net_config     Pur Dart : lecture / écriture IPv4 des cartes (netsh, nmcli, networksetup) + profils
```

Monorepo en [pub workspace](https://dart.dev/tools/pub/workspaces) : un seul `flutter pub get` à la racine.

Ajouter un outil : créer `packages/module_xxx` avec une classe qui étend `DashModule`, l'ajouter dans `apps/dashtools/pubspec.yaml` et dans la liste `modules` de `apps/dashtools/lib/main.dart`.

## Module Caméras

### Découverte

| Méthode | Portée | Ce qu'elle trouve |
|---|---|---|
| SADP (UDP 37020, multicast) | Réseau local uniquement | Hikvision et Honeywell OEM, même non activées ou hors de notre sous-réseau |
| ONVIF WS-Discovery (UDP 3702, multicast) | Réseau local uniquement | Toute caméra ONVIF (Honeywell 30/60 series, etc.) |
| DHDiscover (UDP 37810, multicast et broadcast) | Réseau local uniquement | Dahua et Imou, même non initialisées |
| Scan de plage IP | **N'importe quel réseau routé / VPN** | Hôtes avec ports 80/443/8000/554/37777/8080/8443 ouverts, identifiés par ISAPI (`/ISAPI/System/deviceInfo`), CGI Dahua (`/cgi-bin/magicBox.cgi`), DHDiscover unicast, page web, en-tête `Server` et sonde ONVIF unicast |

Plages acceptées : `192.168.1.0/24`, `10.0.0.10-10.0.0.50`, `10.0.0.10-50`, `172.16.5.20`, séparées par des virgules (65 536 adresses max). Les résultats de ces méthodes sont fusionnés par adresse MAC, sinon par IP.

### Reconfiguration

Après connexion (utilisateur / mot de passe), au choix via **ISAPI** (Hikvision et Honeywell OEM Hikvision), **CGI Dahua** (Dahua et une partie des Imou) ou **ONVIF** :

- adresse IP, masque, passerelle, DNS, DHCP ;
- mot de passe (Hikvision : 8 à 16 caractères ; Dahua et Imou : 8 à 32, sans `' " ; : &` ; deux types minimum) ;
- nom de l'appareil ;
- serveur NTP ;
- redémarrage.

Authentification HTTP Digest (MD5 / SHA-256) ou Basic, WS-Security UsernameToken pour ONVIF (avec recalage sur l'horloge de la caméra), certificats auto-signés acceptés.

**Imou** : se connecter avec `admin` et le *code de sécurité* imprimé sur l'étiquette de la caméra. Le protocole est ONVIF s'il est annoncé, sinon CGI, avec repli automatique sur l'autre depuis le panneau de détails.

L'aperçu en ONVIF utilise l'image fixe annoncée par la caméra (`GetSnapshotUri`), puis `snapshot.cgi` pour Dahua et Imou.

### Imou sur batterie (cloud)

Ces modèles dorment et n'ont en général ni ONVIF ni accès web. Le bouton **Cloud Imou** (en haut de la page Caméras) passe par l'[Imou Open Platform](https://open.imoulife.com) : liste des caméras du compte, réveil, puis **photo à la demande** (pas de vidéo). Il faut un App ID et un App Secret (« Control board > App Information ») et la région du compte. L'App Secret est chiffré dans le coffre du module Projets.

Rien n'est relevé en boucle : chaque photo réveille la caméra et utilise deux à trois requêtes du quota mensuel. Une image chiffrée par la caméra (réglage d'Imou Life) ne peut pas être lue. Testé sur un cloud simulé uniquement.

### Panneaux réduits et plein écran

![Plein écran](docs/capture-camera-plein-ecran.png)

Les boutons à double chevron réduisent la barre latérale, la recherche et les appareils détectés à une colonne étroite ; sur mobile, les deux cartes se réduisent à leur titre. Ces choix sont gardés d'un lancement à l'autre (`ui.json`, à côté de `projects.json`).

Le bouton en haut à droite des détails les affiche dans toute la fenêtre, connexion et saisie conservées ; Échap ou le même bouton pour revenir. Quand les détails font 900 px de large ou plus, l'aperçu passe à gauche des réglages.

### Nom dans la liste

Chaque ligne affiche le nom de la caméra, sinon le nom sous lequel elle est enregistrée dans un projet (même MAC ou numéro de série), sinon son adresse IP. Les noms d'usine (« IP CAMERA », marque et modèle répétés) sont ignorés. Dahua et Imou annoncent leur nom pendant la recherche ; **Hikvision ne le donne qu'après connexion**.

### Commande PTZ

![PTZ](docs/capture-camera-ptz.png)

Pour une caméra motorisée, un onglet **PTZ** apparaît après connexion (une carte sur la fiche complète) : huit directions, zoom, vitesse, positions enregistrées (y aller, en ajouter une). La caméra bouge tant que le bouton est maintenu ; l'arrêt est envoyé au relâchement, au changement d'onglet et à la fermeture de la fiche, et répété s'il échoue.

| Protocole | Détection | Mouvement |
|---|---|---|
| ISAPI | `/ISAPI/PTZCtrl/channels/1/capabilities` | `.../continuous`, `.../presets` |
| CGI Dahua | `ptz.cgi?action=getCurrentProtocolCaps` (canal 1, sinon 0) | `ptz.cgi?action=start` / `stop` |
| ONVIF | service PTZ et profil avec `PTZConfiguration` | `ContinuousMove` / `Stop`, `GetPresets`... |

Canal 1 uniquement : les caméras derrière un enregistreur ne sont pas pilotées. Testé sur caméras simulées.

### Limites actuelles

- Dahua et Imou n'ont été testées que sur caméras simulées ; certains modèles Imou (sur batterie notamment) n'ont aucune interface locale. L'initialisation d'une caméra neuve se fait avec ConfigTool ou Imou Life.

- L'**activation** d'une caméra Hikvision neuve (mot de passe initial) n'est pas encore faite : elle passe par un échange chiffré spécifique. À faire ensuite.
- Le multicast ne traverse pas les routeurs : pour un autre sous-réseau, utiliser le scan de plage (la caméra doit déjà avoir une IP joignable).
- iOS : la réception multicast (SADP / WS-Discovery) demande l'entitlement `com.apple.developer.networking.multicast`, à demander à Apple. Le scan de plage fonctionne sans.
- Android : un `MulticastLock` est pris automatiquement par `MainActivity`.

## Module Projets

![Projets](docs/capture-projets.png)

- **Projets et sous-projets** sur autant de niveaux que voulu (site, bâtiment, étage...), à renommer, déplacer ou supprimer. Supprimer un projet supprime aussi ses sous-projets et leurs appareils.
- **Appareils** : caméra, enregistreur, switch, routeur, PC... avec marque, modèle, numéro de série, MAC, firmware, emplacement, réseau, ports, utilisateur, mot de passe, notes et caractéristiques libres (« VLAN », « Port switch »...).
- **Depuis la page Caméras** : « Enregistrer dans un projet » sur une caméra (avec les identifiants si la connexion a réussi), ou l'icône dossier au-dessus de la liste pour enregistrer toutes les caméras trouvées. Une caméra déjà présente dans le projet (même MAC, sinon même numéro de série, sinon même IP) est mise à jour, pas dupliquée.
- **« Configurer »** ouvre la fiche de la caméra avec ses identifiants, puis reporte la nouvelle IP dans le projet. Quand un mot de passe est changé depuis DashTools, l'app propose de le mettre à jour dans le projet.
- Recherche dans tous les projets.

### Mots de passe

Au premier mot de passe enregistré, DashTools demande de choisir un **mot de passe maître**. Il n'est écrit nulle part : en cas d'oubli, on ne peut que repartir avec un coffre vide (les projets et appareils sont conservés). Le coffre se reverrouille après 10 minutes sans utilisation.

- Chaque mot de passe est chiffré en AES-256-GCM avec une clé aléatoire, elle-même chiffrée par une clé dérivée du mot de passe maître (Argon2id, 64 Mio, 3 passes).
- **Seuls les mots de passe sont chiffrés** : noms, adresses IP, utilisateurs et notes sont lisibles dans le fichier. Ne pas écrire de mot de passe dans les notes.
- Fichier : `projects.json`, à côté de `network_profiles.json` (`%APPDATA%\DashTools` sous Windows). Le copier suffit pour le sauvegarder ou changer de PC, avec le même mot de passe maître.
- Un mot de passe copié est effacé du presse-papiers après 30 secondes.

## Module Réseau

![Cartes réseau](docs/capture-reseau.png)

![Modifier une carte](docs/capture-reseau-carte.png)

- Liste des cartes du PC (Ethernet, Wi-Fi...) avec état, MAC, mode, IP / masque, passerelle, DNS.
- Modification : DHCP ou IP statique, masque (`255.255.255.0` ou `/24`), passerelle facultative, deux DNS, DNS automatique en DHCP. Saisie vérifiée avant envoi (adresse réseau / broadcast, passerelle hors sous-réseau, masque non contigu...).
- Bouton « Passer en DHCP » direct sur chaque carte statique.
- **Profils** (« Bureau », « Labo caméras »...) : créer, modifier, dupliquer, supprimer, avec une carte préférée facultative. Application en un clic depuis le profil ou depuis la carte. Export / import par le presse-papiers (JSON) pour les partager entre PC.

| Système | Lecture | Écriture | Droits |
|---|---|---|---|
| Windows | PowerShell (`Get-NetAdapter`, `Get-NetIPAddress`...) | `netsh interface ipv4` (par index de carte) | Sans admin : demande **UAC** à chaque application. Bouton « Relancer en administrateur » pour ne plus avoir de demande. |
| Linux | `nmcli` (NetworkManager) | `nmcli connection modify` + `up` (profil créé si la carte filaire n'en a pas) | polkit, repli sur `pkexec` |
| macOS | `networksetup` | `networksetup -setmanual / -setdhcp / -setdnsservers` | mot de passe admin (`osascript`) |

Profils stockés dans `%APPDATA%\DashTools\network_profiles.json` (Windows), `~/Library/Application Support/DashTools/` (macOS), `~/.config/DashTools/` (Linux). Le module est masqué sur Android et iOS, qui ne permettent pas de changer l'IP des cartes.

IPv4 uniquement pour l'instant.

## Navigateur IE

![Navigateur IE](docs/capture-navigateur-ie.png)

![Fenêtre du navigateur](docs/capture-navigateur-ie-fenetre.png)

Windows uniquement. Ouvre l'interface web des appareils qui ne marchent plus dans Edge ou Chrome, depuis la page **Navigateur IE**, le bouton **Interface web (IE)** d'une caméra ou d'un appareil de projet, ou un raccourci `dashtools.exe --web 192.168.1.64`.

La page s'affiche dans une fenêtre à part, `DashToolsWeb.exe` : c'est le contrôle WebBrowser (MSHTML) toujours présent dans Windows 10 et 11, réglé en mode IE7, 8, 9, 10 ou 11. Le programme est en **32 bits**, car les plugins ActiveX des vieux appareils n'existent presque jamais en 64 bits. Il est compilé pendant le build Windows par le `csc.exe` de .NET Framework 4, livré avec Windows, et copié dans `%LOCALAPPDATA%\DashTools\web` au premier usage.

- **Plugins ActiveX** : bloqués par défaut. Un bandeau propose de les autoriser pour l'appareil affiché, jusqu'à la fermeture de la fenêtre ; chaque installation est confirmée. Les options Internet du PC ne sont pas modifiées.
- **Réseau local seulement** : une adresse Internet est bloquée, avec un bouton « Ouvrir quand même ». Ce moteur n'est plus sûr pour naviguer. Le contrôle porte sur la page et ses cadres, pas sur les images ou scripts qu'elle charge.
- Les erreurs de script sont comptées en bas de la fenêtre au lieu d'ouvrir une boîte de dialogue.
- Dernières adresses et version d'IE choisie : `%APPDATA%\DashTools\web_addresses.json`.

Limites : un plugin qui veut s'installer dans Windows demande souvent les droits administrateur ; si l'installation échoue, installer le programme fourni par le fabricant puis recharger la page. Les appareils en HTTPS limités à SSL 3 ou TLS 1.0 dépendent des réglages de Windows. Les pages en VBScript cesseront de marcher quand Microsoft retirera VBScript de Windows (désactivé par défaut prévu en 2027). Testé en CI sur une interface simulée, pas encore sur de vrais appareils.

## Mises à jour

Au démarrage (après 3 s), DashTools interroge `api.github.com/repos/desmond8500/dashtools/releases` et compare la plus haute version publiée (hors brouillons et pré-versions) à la sienne (`version` de `apps/dashtools/pubspec.yaml`, fixée au build par le tag). Si elle est plus récente, une bannière propose la mise à jour ; la page **Mises à jour** permet aussi de vérifier à la main et d'afficher les notes de version.

Chaque release Windows contient deux formats :

- `DashTools-X.Y.Z-windows-x64.exe` : **exe portable en un seul fichier**, sans installation. Il est produit par [Enigma Virtual Box](https://enigmaprotector.com/en/aboutvb.html), qui emballe `dashtools.exe`, ses DLL et le dossier `data` dans un seul exécutable (servis en mémoire, rien n'est extrait) ;
- `DashTools-X.Y.Z-windows-x64.zip` : le dossier de build classique. **Le garder dans chaque release** : les versions 0.3.x ne savent mettre à jour qu'avec ce zip.

Sous Windows, « Installer » :

1. télécharge dans `%TEMP%` le fichier du même format que l'installation en cours : l'exe portable si DashTools tourne depuis l'exe portable (repère virtuel `data\dashtools-portable`, ou exe de plus de 4 Mo), sinon le zip ;
2. écrit un script PowerShell qui attend la fermeture de DashTools, remplace l'exe portable (ou décompresse le zip par-dessus le dossier de `dashtools.exe`), puis relance l'application ;
3. lance ce script (avec confirmation UAC si le dossier n'est pas modifiable, par exemple dans `Program Files`) et ferme DashTools.

Journal de l'installation : `%TEMP%\dashtools-update.log`. Sur les autres plateformes, la bannière renvoie vers la page de la release.

Publier une version : monter `version:` dans `apps/dashtools/pubspec.yaml`, pousser sur `main`, puis lancer **Actions > Release Windows** avec le tag `vX.Y.Z`. Les applications déjà installées (0.3.0 ou plus) la proposeront d'elles-mêmes.

## Lancer

```bash
flutter pub get
cd apps/dashtools
flutter run -d windows   # ou macos, linux, android, ios
```

### Tester sans caméra

```bash
cd packages/cam_net && dart run tool/simulator.dart      # ajouter « 4 » sous Linux pour 4 caméras
```

Une caméra Hikvision simulée répond sur `127.0.0.1:8080` (admin / `Initial123`). Dans l'app, scanner `127.0.0.1` (ou `127.0.0.1-4` : la 3e est une Dahua, la 4e une Imou ; la 1re et la 4e sont motorisées) puis ouvrir la caméra trouvée.

### Tests

```bash
cd packages/cam_net && dart test            # moteur réseau (faux serveurs ISAPI, ONVIF, SADP, WS-Discovery)
cd packages/module_cameras && flutter test  # interface
cd packages/web_ie && dart test            # navigateur IE (test réel sous Windows avec WEB_IE_EXE)
cd packages/module_web && flutter test     # interface du module Navigateur IE
cd packages/project_store && dart test     # projets et chiffrement
cd packages/module_projects && flutter test # interface du module Projets
cd packages/net_config && dart test         # commandes netsh / nmcli / networksetup (faux exécuteur)
cd packages/module_network && flutter test  # interface du module Réseau
```

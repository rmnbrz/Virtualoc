# Virtualoc

[![Compilation](https://img.shields.io/github/actions/workflow/status/rmnbrz/Virtualoc/build-ipa.yml?branch=main&label=Compilation%20IPA)](https://github.com/rmnbrz/Virtualoc/actions/workflows/build-ipa.yml)
[![Release](https://img.shields.io/github/v/release/rmnbrz/Virtualoc?label=Release)](https://github.com/rmnbrz/Virtualoc/releases)
![iOS](https://img.shields.io/badge/iOS-17.4%2B-blue)
![Interface](https://img.shields.io/badge/Interface-Fran%C3%A7ais-green)

**Virtualoc déplace la position de votre iPhone ou iPad d'un point au prochain,
directement sur l'appareil — sans ordinateur au quotidien.**

Vous choisissez un point sur la carte, vous touchez « Direct » ou « Trajet »,
et les autres applications voient cette position. Pour revenir à la réalité,
un bouton : « Position réelle ».

C'est une réécriture en français, simplifiée et ergonomique du concept de
RouteLocation (lui-même dans la famille des outils StikDebug/LocSim) :
**pas d'itinéraire multi-points** — on enchaîne les points un par un.

> **En bref**
> - 📍 Saut direct (plafonné à 1 par minute) ou trajet continu A → B à la vitesse de votre choix
> - 🇫🇷 Interface entièrement en français, coordonnées à virgule acceptées (« 48,8566 »)
> - 🖥️ Aucun ordinateur au quotidien : installation unique, usage 100 % sur l'iPad
> - 📱 iPhone et iPad natifs (iOS 17.4+), écran unique pensé pour l'iPad

---

## Sommaire

- [Fonctionnement](#fonctionnement)
- [Fonctionnalités](#fonctionnalités)
- [Installation](#installation)
- [Utilisation au quotidien](#utilisation-au-quotidien)
- [Prérequis et limites importantes](#prérequis-et-limites-importantes)
- [Dépannage](#dépannage)
- [Compiler soi-même (sans Mac)](#compiler-soi-même-sans-mac)
- [Publier une release](#publier-une-release)
- [Architecture](#architecture)
- [Crédits et licences](#crédits-et-licences)

## Fonctionnement

Virtualoc utilise le **service de localisation de développement d'Apple** —
celui que Xcode utilise pour dire à un simulateur « tu es ici » — directement
depuis l'iPad, via le fichier d'autorisation de pairing propre à votre appareil
et un tunnel local (LocalDevVPN). Aucun serveur tiers, aucune position envoyée
ailleurs : tout se passe entre votre appareil et les services iOS.

Le **point de départ est toujours automatique** :

- si rien n'est simulé : c'est votre **position réelle** ;
- sinon : le **dernier point créé** (destination atteinte ou arrêt en cours de trajet).

À **l'ouverture de l'app**, la carte et la sélection se placent sur votre
position réelle ou, tant qu'elle n'est pas encore connue, sur le **dernier
point simulé mémorisé sur l'iPad** (v1.17).

Vous choisissez ensuite le prochain point (épingle sur la carte, recherche
d'adresse, coordonnées, favori, point récent) et la façon de l'atteindre.

## Fonctionnalités

| Mode | Comportement |
|---|---|
| **Direct** | Saut instantané du départ vers le point choisi, **plafonné à 1 saut par minute** (compte à rebours affiché, bouton bloqué pendant le délai) |
| **Trajet A → B** | Déplacement continu, en ligne droite, à la **vitesse enregistrée dans les paramètres** (préréglages À pied 5 / Vélo 15 / Voiture 50 km/h, ou réglage fin au curseur). « Arrêter le trajet ici » conserve la position atteinte comme nouveau départ. |

Autour de ces deux modes :

- **Checklist guidée** au premier écran : Wi-Fi, LocalDevVPN, fichier de
  pairing, autorisation de localisation — chaque étape est expliquée en
  français avec l'action à faire.
- **Import du fichier de pairing** intégré (bouton dans la checklist).
- **Favoris en pastilles** et **points récents** : vos lieux habituels en un toucher.
- **Recherche d'adresse** via le service Apple (sans clé ni compte).
- **Bandeau de statut éphémère** à chaque nouveau point ou début de trajet :
  5 secondes maximum, retirable d'un toucher sur ✕ (v1.17).
- **Maintien en arrière-plan** : audio silencieux en boucle **et** mises à jour de localisation (`allowsBackgroundLocationUpdates`), pour que le trajet continue quand vous ouvrez l'app cible ou verrouillez l'écran (v1.18).
- **Erreurs en français**, avec la cause probable et le geste correctif.
- **Cibles tactiles de 56 pt**, Dynamic Type et libellés VoiceOver en français.

### Virtualoc ou RouteLocation ?

| Aspect | RouteLocation (original) | Virtualoc |
|---|---|---|
| Langue | Chinois traditionnel par défaut, anglais en option, pas de français | **Français intégral**, erreurs comprises |
| Appareil | iPhone uniquement (mode compatibilité sur iPad) | **iPhone + iPad natif**, conçu pour un iPad 6 (9,7") |
| Navigation | Onglets : carte, routes, favoris, réglages… | **Un seul écran** : carte + panneau de contrôle |
| Concept | Itinéraires multi-points éditables, boucles, GPX… | **Points enchaînés un par un**, départ automatique |
| Vitesse | Réglée à chaque itinéraire | **Paramètre enregistré** (vitesse par défaut des trajets) |
| Installation | Diagnostic noyé dans les réglages | **Checklist guidée** étape par étape |

## Installation

### Ce qu'il vous faut (une seule fois)

| Prérequis | Détail |
|---|---|
| iPhone ou iPad | iOS / iPadOS **17.4 ou supérieur** (développé et testé pour un iPad 6 A1893 sous iPadOS 17.7.11) |
| Mode développeur | Réglages → Confidentialité et sécurité → **Mode développeur** (avec un code d'appareil) |
| SideStore | Pour installer l'IPA avec votre Apple ID gratuit (signature 7 jours, renouvellement automatique sur le réseau Wi-Fi domestique) |
| LocalDevVPN | Application gratuite sur l'App Store : elle fournit le tunnel local indispensable |
| Fichier de pairing | Propre à **votre** appareil, généré une seule fois sur ordinateur (voir ci-dessous) |
| Wi-Fi | Nécessaire pour établir la connexion au départ de chaque session |

### Étapes

1. **Téléchargez l'IPA** depuis la page [Releases](https://github.com/rmnbrz/Virtualoc/releases)
   (asset `Virtualoc-v…-unsigned.ipa`). C'est la voie recommandée : l'IPA y est
   conservée durablement. Alternative : onglet Actions → dernier run réussi →
   artifact `Virtualoc-unsigned-ipa` (conservé 14 jours).
2. Sur l'iPad, installez l'IPA via **SideStore** (SideStore → + → choisir le
   fichier dans l'app Fichiers). SideStore signe l'app avec votre Apple ID.
3. Activez le **Mode développeur** si ce n'est pas déjà fait.
4. Générez le **fichier de pairing de cet iPad** sur un ordinateur, une seule
   fois : avec [iLoader](https://github.com/PaoloTrash/iLoader) (ou équivalent),
   utilisez **Export** pour produire le fichier Remote Pairing
   (`rp_pairing_file.plist`) de cet appareil précis.
   Transférez-le sur l'iPad (AirDrop, app Fichiers, ou partage de fichiers
   iTunes vers Documents), puis dans Virtualoc touchez
   **« Importer le fichier d'autorisation »** dans la checklist.
   ⚠️ Ce fichier est un secret d'appareil : ne le partagez jamais, ne le
   publiez jamais, ne le versionnez jamais (il est exclu par `.gitignore`).
5. Ouvrez **LocalDevVPN** et touchez **Connecter**.
6. Ouvrez **Virtualoc** : la checklist doit être au vert (Wi-Fi, VPN, pairing).
   Au premier lancement, la connexion de départ peut prendre quelques secondes
   (montage de l'image développeur DDI, ~20 Mo téléchargés une seule fois).
7. **Premier test** : choisissez un point, touchez **Direct**, puis ouvrez
   **Plans** pour vérifier que la position suit. Terminez par
   « Revenir à la position réelle ».

## Utilisation au quotidien

Le rituel tient en trois gestes :

1. **LocalDevVPN → Connecter** (si ce n'est pas déjà fait).
2. **Virtualoc** : choisissez le point (carte, recherche, favori…), puis
   **Direct** (saut immédiat, 1 par minute maximum) ou **Trajet A → B**
   (déplacement à la vitesse par défaut, modifiable dans le panneau Trajet).
3. Ouvrez l'application cible : elle lit la position simulée.
   Si elle était déjà ouverte, **fermez-la complètement** puis rouvrez-la
   pour qu'elle relise la position.

Pour revenir à la normale : bouton **« Revenir à la position réelle »** —
la simulation s'efface et la position réelle reprend le relais.

Notes d'usage :

- Le bandeau de statut apparaît 5 secondes à chaque nouveau point ou début
  de trajet (retirable d'un toucher sur ✕) ; « Arrêter le trajet ici » fait
  de la position courante le nouveau départ. L'état complet reste visible
  dans le panneau (« Point de départ », compte à rebours, etc.).
- Gardez Virtualoc ouverte ou en arrière-plan pendant la simulation :
  iOS réinitialise la position simulée si le canal reste silencieux trop
  longtemps (Virtualoc renvoie donc la position toutes les 30 secondes).
- Les coordonnées acceptent la **virgule française** comme le point décimal.

## Prérequis et limites importantes

À lire avant de vous lancer — ce sont des limites d'Apple et du modèle
d'appareil, pas de l'application :

- **Pas de GPS matériel sur les iPad Wi-Fi** (ex. iPad 6 A1893) : la position
  simulée fonctionne pour les applications standards, mais le test dans
  **Plans** est indispensable avant de s'en servir avec une app exigeante.
- **Signature gratuite = 7 jours** : SideStore renouvelle automatiquement
  l'app en arrière-plan (même Wi-Fi domestique, appareil en charge de
  préférence, LocalDevVPN actif, SideStore non fermé de force). Ce
  renouvellement reste « au mieux » : pensez à rouvrir SideStore de temps
  en temps. Un compte Apple Developer payant (99 $/an) supprime cette limite.
- **L'adresse IP ne change pas** : seule la position système est simulée.
  Les services qui croisent IP et position le verront.
- **Redémarrage / mise à jour iOS** : le tunnel et l'image développeur sont
  à remonter (reconnecter LocalDevVPN, rouvrir Virtualoc). Un changement de
  code d'appareil ou une réinitialisation invalide le fichier de pairing :
  il faudra le régénérer.
- **Responsabilité** : certaines applications interdisent les fausses
  positions dans leurs conditions d'utilisation et peuvent suspendre un
  compte. Virtualoc est un outil technique ; à vous de l'utiliser dans un
  cadre légitime et à vos risques.

## Dépannage

| Symptôme | Vérification |
|---|---|
| La checklist bloque sur « LocalDevVPN » | Ouvrez LocalDevVPN, touchez **Connecter**, attendez « Connecté », puis revenez dans Virtualoc |
| « Fichier d'autorisation manquant » | Importez le fichier de pairing **de cet appareil** via le bouton de la checklist ; un fichier d'un autre appareil ne fonctionnera pas |
| La position ne change pas dans l'app cible | Fermez complètement l'app cible et rouvrez-la ; vérifiez le bandeau de statut de Virtualoc |
| Erreur au premier lancement | Laissez le montage DDI se terminer (quelques dizaines de secondes), restez sur le Wi-Fi, puis réessayez |
| La simulation « retombe » sur la vraie position | Virtualoc a été fermée de force, le Wi-Fi a coupé ou le VPN est tombé : reconnectez dans l'ordre VPN → Virtualoc |
| Le trajet semble figé quand je passe à l'app cible | Le bandeau de statut (affiché 5 s au départ du trajet) indique l'état du maintien arrière-plan (« audio + localisation » attendu). Si la checklist signale « Pendant l'utilisation » seulement, passez l'autorisation de localisation à « Toujours » dans Réglages > Virtualoc > Position. Ne fermez pas Virtualoc de force pendant un trajet |
| SideStore signale une signature expirée | Ouvrez SideStore sur le même Wi-Fi que d'habitude et laissez-le rafraîchir les apps |

## Compiler soi-même (sans Mac)

Le projet se compile **sans Mac** via GitHub Actions : le workflow
`.github/workflows/build-ipa.yml` tourne sur un Mac dans le cloud, télécharge
et vérifie (SHA-256) le framework `IDevice.xcframework`, génère le projet
XcodeGen et produit `Virtualoc-unsigned.ipa` en artifact.

Depuis un PC Windows, le script fourni fait tout :

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\push-github.ps1
```

(`push-github.sh` sous macOS/Linux.) Il vérifie Git et GitHub CLI, vous
connecte, crée le dépôt public `Virtualoc` s'il n'existe pas, refuse de
versionner tout fichier de pairing, puis pousse le code — le build démarre
automatiquement. 💡 Un dépôt **public** donne des minutes GitHub Actions
illimitées sur les runners standard. Ces scripts de publication sont des
**outils locaux** : ils restent sur votre PC, sont ignorés par git
(`.gitignore`) et ne figurent pas dans le dépôt.

Alternative avec un Mac et Xcode :

```bash
xcodegen generate
xcodebuild -project Virtualoc.xcodeproj -scheme Virtualoc \
  -configuration Debug -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

## Publier une release

Les releases GitHub sont produites par le workflow
`.github/workflows/release.yml`, **déclenché par un tag** `v*` : il compile
l'IPA comme le workflow classique, puis crée la release GitHub et y joint
l'IPA (`Virtualoc-vX.Y.Z-unsigned.ipa`), avec les notes de
`RELEASE_NOTES.md`. L'asset de release est conservé durablement — contrairement
aux artifacts de build (14 jours).

Pour publier (après avoir poussé le code à jour avec `push-github.ps1`) :

```powershell
.\create-release.ps1            # tag v1.0.0 par défaut
.\create-release.ps1 -Tag v1.1.0
```

Le script vérifie que le code local est bien synchronisé avec GitHub, pose
le tag et le pousse. Suivez le workflow « Release Virtualoc (IPA) » dans
l'onglet Actions : à la fin, l'IPA apparaît dans la page Releases.
(`create-release` est, comme `push-github`, un outil local ignoré par git.)

## Architecture

```
Virtualoc/
├── .github/workflows/
│   ├── build-ipa.yml        # Compilation sans Mac à chaque push sur main (artifact)
│   └── release.yml          # Release GitHub à chaque tag v* (IPA joint, durable)
├── project.yml              # Projet XcodeGen (iOS 17.4+, iPhone + iPad, package LocSimCore)
├── RELEASE_NOTES.md         # Notes de la release en cours
├── (push-github / create-release : scripts locaux PC, hors dépôt — voir .gitignore)
├── VERSION.txt              # Historique des archives de développement livrées
├── THIRD_PARTY/             # Attributions LocSim (MIT) et idevice
├── Packages/LocSimCore/     # Package local repris de LocSim (logique pure)
├── Resources/
│   └── fr.lproj/InfoPlist.strings   # Textes de permission en français
└── Sources/
    ├── VirtualocApp.swift           # Point d'entrée
    ├── Models.swift                 # État global, départ automatique, paramètres (vitesse, plafond 1/min)
    ├── PlaceStore.swift             # Favoris + récents (JSON local)
    ├── SimulationEngine.swift       # Interface moteur + moteur simulé + adaptateur réel
    ├── SetupChecker.swift           # Wi-Fi, pairing, tunnel VPN, autorisation localisation
    ├── DesignSystem.swift           # Boutons 56 pt, couleurs d'action, cartes
    ├── Core/                        # Cœur LocSim (MIT) : DeviceLink, PairingStore, DDIStore, PortResolver…
    └── Views/
        ├── ContentView.swift        # Écran unique adaptatif + bandeau de statut
        ├── MapPanelView.swift       # Carte, recherche d'adresse, épingle
        ├── ControlPanelView.swift   # Checklist (+ import pairing), départ, destination, favoris, Direct
        ├── TravelPanelView.swift    # Départ A → B, vitesse par défaut, démarrage/arrêt du trajet
        └── HelpViews.swift          # Guide d'installation et dépannage en français
```

Le moteur réel (`CoreEngineAdapter`) réutilise le cœur de liaison du projet
**LocSim** (licence MIT) : tunnel RemotePairing → montage de l'image
développeur (DDI) → canal de localisation DVT, avec maintien de la position
toutes les 30 secondes. Un moteur simulé (« Mock ») reste disponible dans le
code pour les aperçus et tests d'interface.

## Crédits et licences

- **Virtualoc** — réécriture française et simplifiée, interface et adaptateur
  moteur. Projet indépendant, sans affiliation avec Apple.
- **LocSim** (Rockykln) — cœur de liaison à l'appareil repris sous licence
  MIT : `Sources/Core/`, `Packages/LocSimCore/`, voir
  `THIRD_PARTY/LocSim-MIT.txt` et `THIRD_PARTY/NOTICE.md`.
- **idevice** (jkcoxson) — bibliothèque FFI utilisée par le cœur LocSim ;
  le `IDevice.xcframework` est téléchargé et vérifié (SHA-256) par la CI,
  il n'est pas versionné dans ce dépôt.
- Concept et inspiration : **RouteLocation** et la famille **StikDebug**
  (aucun code repris de ces projets AGPL — seul le concept d'usage a guidé
  la réécriture).
- **LocalDevVPN** et **SideStore** sont des applications tierces distinctes,
  nécessaires à l'installation et au tunnel local.

## État du projet

- [x] Concept simplifié : enchaînement de points, Direct plafonné 1/min, Trajet A → B à vitesse par défaut
- [x] Interface française complète, écran unique pensé pour iPad
- [x] Checklist d'installation guidée en français
- [x] Moteur réel branché : cœur LocSim (MIT) + idevice téléchargé en CI
- [x] Compilation sans Mac via GitHub Actions (IPA non signé en artifact)
- [x] Première release GitHub (tag `v1.0.0`, IPA joint durablement)
- [ ] Test sur iPad 6 (A1893, iPadOS 17.7.11) : simulation vérifiée dans Plans
- [ ] Validation du refresh automatique SideStore (J0 / J+2 / J+5)
- [x] Icône de l'app (logo intégré : jeu AppIcon complet iPhone/iPad)

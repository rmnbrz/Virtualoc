# Virtualoc

Réécriture en français, simplifiée et ergonomique du concept de RouteLocation :
**déplacer la position GPS de l'appareil, d'un point au prochain, sans ordinateur au quotidien.**

> État du projet : interface complète en français, **moteur réel branché**.
> Le cœur de liaison à l'appareil (pairing, tunnel, canal de simulation Apple)
> vient du projet LocSim (licence MIT, voir `THIRD_PARTY/`) et est piloté par
> notre adaptateur `CoreEngineAdapter`. Un moteur simulé (« Mock ») reste
> disponible dans le code pour les aperçus et tests d'interface.

## 1. Le concept simplifié

**Pas d'itinéraire multi-points.** On enchaîne les points un par un :

- **Point de départ (A)** — automatique : votre position réelle si rien n'est
  simulé, sinon le **dernier point créé** (destination atteinte ou arrêt en route).
- **Prochain point (B)** — au choix : épingle sur la carte, recherche d'adresse,
  coordonnées saisies, favori ou récent.
- Deux façons de rejoindre B :

| Mode | Comportement |
|---|---|
| **Direct** | Saut instantané de A vers B, **plafonné à 1 saut par minute** (compte à rebours affiché, bouton désactivé pendant le délai) |
| **Trajet A → B** | Déplacement continu de A vers B, en ligne droite, à la **vitesse définie dans les paramètres** (À pied 5 / Vélo 15 / Voiture 50 km/h ou réglage fin, enregistrée comme vitesse par défaut). « Arrêter le trajet ici » conserve la position atteinte comme nouveau départ. |

À l'arrivée (dans les deux modes), B devient le nouveau point de départ du
prochain déplacement. « Revenir à la position réelle » arrête tout et le
départ redevient votre position réelle.

> Interprétation appliquée : « capé à 1/minute » = **1 déplacement direct
> maximum par minute**. Si vous visiez plutôt une avance par paliers chaque
> minute, dites-le : c'est un réglage d'une ligne dans le moteur.

## 2. Ce qui change par rapport à RouteLocation (original)

| Aspect | RouteLocation (original) | Virtualoc (cette réécriture) |
|---|---|---|
| Langue | Chinois traditionnel par défaut, anglais en option, pas de français | **Français intégral**, erreurs comprises |
| Appareil cible | iPhone uniquement (mode compatibilité sur iPad) | **iPhone + iPad natif**, conçu pour un iPad 6 (9,7") |
| Navigation | Onglets : carte, routes, favoris, réglages… | **Un seul écran** : carte + panneau de contrôle côte à côte sur iPad |
| Concept | Itinéraires multi-points éditables, boucles, GPX… | **Enchaînement de points un par un** : départ automatique → prochain point |
| Vitesse | Réglée à chaque itinéraire | **Paramètre enregistré** : la vitesse par défaut des trajets |
| Installation | Diagnostic noyé dans les réglages | **Checklist guidée** : Wi-Fi, LocalDevVPN, fichier de pairing, localisation |
| Coordonnées | Format anglo-saxon | **Virgule française acceptée** (« 48,8566 ») |
| Erreurs | Messages techniques (« heartbeat », codes) | Messages humains en français + action corrective |

## 3. Ergonomie pensée pour l'iPad 6 (A10, 32 Go, iPadOS 17.7.11)

- **Carte 2/3 + panneau 1/3** en paysage sur iPad ; empilé en portrait ou sur iPhone.
- **Cibles tactiles de 56 pt minimum** pour les actions principales.
- **Favoris en pastilles** : un toucher pour retrouver un lieu fréquent.
- **Bandeau de statut permanent** pendant une simulation ou un trajet.
- **Sobriété stockage** : favoris en JSON local (quelques Ko), aucun cache forcé.
- **Accessibilité** : Dynamic Type, libellés VoiceOver en français.

## 4. Compiler SANS Mac — via GitHub Actions (recommandé si vous n'avez pas de Mac)

Le projet contient déjà le workflow `.github/workflows/build-ipa.yml` :
GitHub compile sur un Mac dans le cloud et publie l'IPA en pièce jointe.

### Étapes, depuis un PC Windows

**Méthode rapide — script GitHub CLI fourni :**
après avoir dézippé le projet, ouvrez PowerShell dans le dossier et lancez :

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\push-github.ps1
```

Le script (`push-github.ps1` sous Windows, `push-github.sh` sous macOS/Linux)
vérifie GitHub CLI et Git, vous connecte si besoin, crée le dépôt public
`Virtualoc` et pousse le code. Il refuse de versionner tout fichier de
pairing. Prérequis : `winget install GitHub.cli` et `winget install Git.Git`.

**Méthode manuelle, par le site web :**

1. Créez un compte gratuit sur **github.com**.
2. Créez un nouveau dépôt **public** nommé par exemple `Virtualoc`.
   💡 Un dépôt public donne des **minutes GitHub Actions illimitées** sur les
   runners standard : les compilations répétées ne consomment aucun quota.
   Ce projet ne contient aucun secret — le fichier de pairing ne doit
   jamais être versionné (voir `.gitignore`).
3. Ajoutez les fichiers du projet **à la racine du dépôt** (pas dans un
   sous-dossier) : `project.yml`, les dossiers `Sources/`, `Resources/`,
   `Packages/`, `THIRD_PARTY/` et `.github/`.
   → Sur GitHub : **Add file → Upload files**, glissez le *contenu* du
   dossier `Virtualoc` téléchargé ici, puis **Commit**.
4. Onglet **Actions** du dépôt → le workflow « Compiler Virtualoc (IPA) »
   démarre automatiquement (ou bouton **Run workflow**).
5. Attendez la fin (quelques minutes) → ouvrez le run → section
   **Artifacts** → téléchargez `Virtualoc-unsigned-ipa`.
6. Dézippez : vous obtenez `Virtualoc-unsigned.ipa`.
7. Sur l'iPad : ouvrez **SideStore → +** → choisissez l'IPA dans Fichiers.
   SideStore le signe avec votre Apple ID et l'installe.

⚠️ Le moteur réel est branché (§5) : l'IPA produit par cette CI est
l'app complète. Au tout premier build, il est possible qu'un ajustement
de compilation soit nécessaire — l'erreur exacte s'affiche dans l'onglet
**Actions** (logs du job), et elle se corrige par itérations, toujours
sans Mac et sans quota si le dépôt est public.

### Alternative : Mac + Xcode (si vous en empruntez un un jour)

```bash
xcodegen generate
xcodebuild -project Virtualoc.xcodeproj -scheme Virtualoc \
  -configuration Debug -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

## 5. Moteur réel : intégré (cœur LocSim, licence MIT)

Le moteur qui parle réellement à l'appareil est branché. Il réutilise le
cœur `Device/` du projet **LocSim** (licence MIT — attributions dans
`THIRD_PARTY/NOTICE.md`) et la bibliothèque **idevice** de jkcoxson,
téléchargée et vérifiée (SHA-256) par la CI dans `Frameworks/` :

- `Sources/Core/DeviceLink.swift` — tunnel RemotePairing → RSD → DDI → canal de localisation DVT ; `set(latitude:longitude:)` / `clear()`
- `Sources/Core/PairingStore.swift` — stockage et import du fichier RPPairing de cet iPad
- `Sources/Core/DDIStore.swift` — téléchargement/montage de l'image développeur (~20 Mo, premier usage)
- `Sources/Core/PortResolver.swift` — découverte Bonjour du port de pairing (repli 49152)
- `Packages/LocSimCore/` — logique pure (ports, DDI, formats de pairing…)

Notre adaptateur `CoreEngineAdapter` (dans `SimulationEngine.swift`) traduit
ce cœur en nos deux modes :

- **Direct** : connexion (tunnel vers 10.7.0.1 via LocalDevVPN, port mémorisé
  puis Bonjour), montage DDI si besoin, ouverture du canal, envoi de la position.
- **Trajet A → B** : envoi d'un point par seconde le long du segment A → B
  à la vitesse enregistrée, jusqu'à l'arrivée.
- **Position réelle** : effacement de la simulation et fermeture du canal.
- **Maintien** : la position courante est renvoyée toutes les 30 secondes,
  car iOS réinitialise la simulation si le canal reste silencieux.

**Obtenir le fichier de pairing de cet iPad** (une seule fois, sur le PC) :
avec iLoader, utilisez **Export** (et non « Place », notre app n'y figure pas)
pour générer le fichier Remote Pairing (`rp_pairing_file.plist`) de cet iPad,
transférez-le sur l'iPad (partage de fichiers iTunes vers Documents, AirDrop,
ou via l'app Fichiers), puis touchez **« Importer le fichier d'autorisation »**
dans la checklist de l'app. Le fichier est propre à cet iPad : ne le
partagez jamais et ne le versionnez pas.

## 6. Architecture

```
Virtualoc/
├── .github/workflows/build-ipa.yml  # Compilation sans Mac (GitHub Actions, idevice téléchargé en CI)
├── project.yml                      # Projet XcodeGen (iOS 17.4+, iPhone + iPad, package LocSimCore)
├── README.md                        # Ce fichier
├── THIRD_PARTY/                     # Attributions LocSim (MIT) et idevice
├── Packages/LocSimCore/             # Package local repris de LocSim (logique pure)
├── Resources/
│   └── fr.lproj/InfoPlist.strings   # Textes de permission en français
└── Sources/
    ├── VirtualocApp.swift           # Point d'entrée
    ├── Models.swift                 # État global, point de départ automatique, paramètres (vitesse, plafond 1/min)
    ├── PlaceStore.swift             # Favoris + récents (JSON local)
    ├── SimulationEngine.swift       # Interface moteur + moteur simulé + adaptateur réel branché
    ├── SetupChecker.swift           # Wi-Fi, pairing file, tunnel VPN, autorisation localisation
    ├── DesignSystem.swift           # Boutons 56 pt, couleurs d'action, cartes
    ├── Core/                        # Cœur LocSim (MIT) : DeviceLink, PairingStore, DDIStore, PortResolver…
    └── Views/
        ├── ContentView.swift        # Écran unique adaptatif + bandeau de statut
        ├── MapPanelView.swift       # Carte, recherche d'adresse, épingle
        ├── ControlPanelView.swift   # Checklist (+ import pairing), départ, destination, favoris, mode Direct
        ├── TravelPanelView.swift    # Départ A → B, vitesse par défaut, démarrage/arrêt du trajet
        └── HelpViews.swift          # Guide d'installation et dépannage en français
```

## 7. Installer sur l'iPad 6 (A1893, iPadOS 17.7.11)

1. Installation unique sur ordinateur : iTunes (site d'Apple) + iLoader,
   génération du **fichier de pairing propre à cet iPad**, installation de **SideStore**.
2. Mode développeur : `Réglages > Confidentialité et sécurité > Mode développeur`.
3. Importer le fichier de pairing dans l'app (checklist intégrée).
4. Installer **LocalDevVPN** (App Store) et le connecter avant d'ouvrir l'app.
5. Premier test : simuler un point, vérifier dans **Plans**, puis « Position réelle ».

Limites imposées par Apple (inchangées par la réécriture) : sideloading
obligatoire (pas l'App Store), signature gratuite renouvelée tous les 7 jours
via SideStore, Wi-Fi nécessaire pour établir la connexion, app à garder
ouverte ou en arrière-plan pendant la simulation.

## 8. Feuille de route

- [x] Concept simplifié : enchaînement de points, Direct plafonné 1/min, Trajet A → B à vitesse par défaut
- [x] Interface française complète, écran unique pensé pour iPad
- [x] Checklist d'installation guidée en français
- [x] Compilation sans Mac : workflow GitHub Actions + guide Windows (§4)
- [x] Moteur simulé pour tester l'interface (simulateur + iPad)
- [x] Moteur réel branché : cœur LocSim (MIT) + idevice téléchargé en CI (§5)
- [ ] Premier IPA via GitHub Actions, test sur l'iPad 6 (test Plans)
- [ ] Import du fichier de pairing de cet iPad via la checklist de l'app
- [ ] Validation du refresh automatique SideStore (J0 / J+2 / J+5)
- [x] Nom de l'app : **Virtualoc**
- [ ] Icône de l'app

# Attributions tierces

Virtualoc réutilise, avec leur licence, des composants des projets
suivants. Merci à leurs auteurs.

## LocSim — cœur de liaison à l'appareil (licence MIT)

Les fichiers suivants sont repris du projet **LocSim** (© 2026 rockykln,
licence MIT — voir `THIRD_PARTY/LocSim-MIT.txt`) :

- `Sources/Core/DeviceLink.swift`
- `Sources/Core/DeviceError.swift`
- `Sources/Core/DDIStore.swift`
- `Sources/Core/PairingStore.swift`
- `Sources/Core/PortResolver.swift`
- `Packages/LocSimCore/` (package local `LocSimCore`)

Ils assurent : le tunnel RemotePairing vers l'appareil, le montage de
l'image développeur (DDI), l'ouverture du canal de localisation DVT,
l'envoi (`set`) et l'effacement (`clear`) de la position simulée, la
gestion du fichier d'autorisation RPPairing et la découverte du port
de pairing par Bonjour.

Le code d'interface, les modèles et l'adaptateur `CoreEngineAdapter`
de Virtualoc sont des écritures propres à ce projet.

## idevice — bibliothèque de communication avec les appareils Apple

La liaison bas niveau utilise **IDevice.xcframework**, publiée par le
projet **idevice** de jkcoxson (releases GitHub, v0.1.68 épinglée dans
la CI). Elle n'est pas copiée dans ce dépôt : la CI la télécharge à
chaque compilation et la vérifie par empreinte SHA-256.

## Concept d'origine

Le principe (simulation de position via le canal développeur d'Apple,
fichier de pairing, tunnel local type LocalDevVPN, montage DDI) suit
l'architecture éprouvée de **StikDebug** et de ses forks **TLocation**
et **RouteLocation** (licence AGPL-3.0). Aucun code de ces projets
n'est copié dans Virtualoc ; seules leurs interfaces publiques
documentées ont guidé l'écriture de l'adaptateur.

# Virtualoc v1.0.10 — Cause racine trouvée : arrière-plan rétabli, lancement réparé

Cette version corrige le défaut de fond qui expliquait **tout l'historique**
des versions précédentes : l'IPA publié embarquait un `Info.plist` vide
généré par XcodeGen au lieu du vrai fichier du projet.

## Le défaut de fond (corrigé)

Depuis la v1.3, le fichier `project.yml` demandait à XcodeGen de *régénérer*
un `Info.plist` minimal, ce qui **écrasait** le nôtre au moment de la
compilation en CI. L'app publiée n'avait donc :

- **aucun `UIBackgroundModes`** → le maintien en arrière-plan (audio comme
  localisation) ne pouvait pas fonctionner, et activer la localisation
  d'arrière-plan faisait planter l'app (c'est le crash des v1.0.4 → v1.0.6) ;
- **aucune description de localisation** dans le plist ;
- **aucun `UILaunchScreen`** → l'écran de lancement système était noir :
  c'était le « flash sombre » avant l'écran de chargement ;
- **aucun partage de fichiers** (dépôt du pairing par Documents).

Le bloc fautif est supprimé, et une **vérification automatique** dans les
deux workflows CI contrôle désormais le plist réellement embarqué dans
l'app : le build échoue si une clé vitale manque.

## Déplacement en arrière-plan rétabli

- **Localisation d'arrière-plan** (`allowsBackgroundLocationUpdates`,
  précision grossière, sans pause automatique) : le mécanisme fiable
  d'iOS, désormais sûr puisque le plist est correct. Mesure de sécurité :
  le drapeau n'est posé que si le plist de l'app contient bien le mode
  `location` et si l'autorisation « Toujours » est accordée.
- **Audio silencieux** en boucle conservé en renfort (volume 1 sur un
  signal quasi nul, mixage avec les autres apps, reprise automatique).
- **« Toujours autoriser » demandé au lancement**, après l'écran de
  chargement — jamais au moment d'un déplacement.
- Le bandeau indique l'état réel : « Arrière-plan : actif (audio +
  localisation) », « (localisation) », « (audio silencieux) » ou
  « (audio seul) — autorisez “Toujours”… ».
- La checklist distingue « Toujours » (vert) de « Pendant l'utilisation »
  (avertissement, avec le chemin de réglage).

## Écran de lancement

Avec `UILaunchScreen` enfin embarqué, l'écran de lancement système affiche
le fond vert et le logo : le passage vers l'écran de chargement doit être
une simple continuité, sans assombrissement.

## Installation

1. Téléchargez `Virtualoc-v1.0.10-unsigned.ipa` (asset de cette release).
2. Installez-le avec **SideStore** (signature Apple ID gratuit, 7 jours
   renouvelables automatiquement).
3. Au premier lancement : acceptez « Pendant l'utilisation » **puis**
   « Toujours » (deux questions successives, c'est normal).
4. Le fichier de pairing et LocalDevVPN restent valables : rien à refaire.

Le guide complet (prérequis, limites, dépannage) est dans le
[README](https://github.com/rmnbrz/Virtualoc#installation).

## Limites connues

- iPad Wi-Fi seul (ex. iPad 6 A1893) : pas de GPS matériel — testez dans
  Plans avant un usage exigeant.
- Signature gratuite SideStore : renouvellement 7 jours « au mieux »
  (même Wi-Fi, LocalDevVPN actif, SideStore non fermé de force).
- L'adresse IP reste celle de votre connexion réelle.

## Crédits

Cœur de liaison repris de **LocSim** (licence MIT) ; bibliothèque
**idevice** de jkcoxson ; concept inspiré de RouteLocation / StikDebug.
Voir `THIRD_PARTY/NOTICE.md` dans le dépôt.

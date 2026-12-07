# Virtualoc v1.0.0 — Première release

Première release publique de Virtualoc : déplacez la position de votre
iPhone ou iPad (iOS 17.4+) d'un point au prochain, directement sur
l'appareil, **sans ordinateur au quotidien**.

## Nouveautés

- **Mode Direct** : saut instantané vers le point choisi, plafonné à
  1 saut par minute (compte à rebours affiché).
- **Mode Trajet A → B** : déplacement continu à la vitesse définie dans
  les paramètres (À pied 5 / Vélo 15 / Voiture 50 km/h ou réglage fin,
  enregistrée comme vitesse par défaut). Arrêt en route = nouveau départ.
- **Point de départ automatique** : position réelle, ou dernier point créé.
- **Choix du point** : épingle sur la carte, recherche d'adresse, coordonnées
  (virgule française acceptée), favoris et points récents.
- **Checklist guidée en français** : Wi-Fi, LocalDevVPN, fichier de pairing
  de l'appareil (import intégré), autorisation de localisation.
- **Moteur réel branché** : cœur LocSim (MIT) + bibliothèque idevice
  (téléchargée et vérifiée en CI), maintien de la position toutes les 30 s.
- Interface entièrement en français, écran unique pensé pour l'iPad,
  cibles tactiles de 56 pt.

## Installation

1. Téléchargez `Virtualoc-v1.0.0-unsigned.ipa` (asset de cette release).
2. Installez-le avec **SideStore** (signature Apple ID gratuit, 7 jours
   renouvelables automatiquement).
3. Activez le **Mode développeur** iOS si nécessaire.
4. Générez le **fichier de pairing propre à votre appareil** (une seule
   fois, sur ordinateur, via iLoader → Export), transférez-le sur l'iPad
   et importez-le depuis la checklist de l'app. Ce fichier est secret :
   ne le partagez jamais.
5. Connectez **LocalDevVPN**, ouvrez Virtualoc, vérifiez la checklist,
   simulez un point et testez dans **Plans**.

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

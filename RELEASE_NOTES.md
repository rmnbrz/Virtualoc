# Virtualoc v1.0.9 — Ouverture sur la position réelle ou le dernier point, bandeau éphémère

Cette version s'occupe de trois demandes d'usage : l'écran de chargement,
la position à l'ouverture de l'app et le bandeau de statut.

## Nouveautés

- **Ouverture sur la position réelle ou le dernier point** : au lancement,
  la carte et la sélection se placent sur votre position réelle ; tant
  qu'elle n'est pas encore connue, l'app s'ouvre sur le **dernier point
  simulé mémorisé sur l'iPad**. Dès que la position réelle arrive (et si
  vous n'avez encore rien choisi), elle prend le relais.
- **Bandeau éphémère** : le bandeau de statut n'est plus permanent. Il
  apparaît à chaque nouveau point ou début de trajet, s'efface tout seul
  après **5 secondes maximum** et peut être retiré immédiatement d'un
  toucher sur ✕. L'état complet reste lisible dans le panneau de contrôle.
- **Écran de chargement raccord** : l'écran de lancement système et
  l'écran de chargement de l'app affichent désormais exactement la même
  chose — fond vert profond du logo + logo de l'app au centre — pour une
  transition sans changement visible. (Le splash ne « clignote » plus
  entre deux couleurs.)
- **« Ma position » fiabilisé** : le toucher sur « Ma position » met la
  sélection à jour dès que la position réelle arrive (elle était parfois
  lue une fraction de seconde trop tôt et restait sans effet).
- **Retour à la position réelle** : le bouton ramène la sélection et la
  carte sur votre position réelle, et oublie le dernier point mémorisé.

## Pourquoi pas plus ?

Le crash des versions précédentes (v1.0.4 → v1.0.6) venait du mécanisme de
localisation d'arrière-plan, retiré depuis la v1.0.7. Cette version ne le
réintroduit pas : le maintien en arrière-plan reste l'audio silencieux
durci (v1.0.8).

## Installation

1. Téléchargez `Virtualoc-v1.0.9-unsigned.ipa` (asset de cette release).
2. Installez-le avec **SideStore** (signature Apple ID gratuit, 7 jours
   renouvelables automatiquement).
3. Activez le **Mode développeur** iOS si nécessaire.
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

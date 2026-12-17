# Virtualoc v1.0.11 — Carte conservée, checklist allégée, favoris supprimables

Cette version améliore l'ergonomie quotidienne sans modifier le moteur réel
ni les mécanismes de simulation en arrière-plan.

## Carte : conserver le cadrage au retour

- Virtualoc mémorise en mémoire le **centre et le niveau de zoom** de la carte
  à la fin de chaque déplacement ou zoom.
- En revenant à Virtualoc après avoir ouvert une autre app, la carte garde son
  cadrage au lieu de se recentrer et de réinitialiser le zoom.
- Les demandes de recentrage sont consommées une seule fois ; une ancienne
  demande ne peut plus déplacer la carte si SwiftUI réaffiche la vue.
- Un vrai redémarrage de l'app continue à s'ouvrir sur la position réelle ou
  le dernier point simulé, comme en v1.17.

## Checklist : disparaît quand tout est validé

- La carte d'installation se masque dès que toutes les conditions sont au
  vert : Wi-Fi, LocalDevVPN, fichier de pairing et autorisation « Toujours ».
- Elle réapparaît automatiquement si un prérequis manque (par exemple VPN
  déconnecté ou Wi-Fi coupé), afin de conserver le diagnostic à portée de main.
- Le guide d'installation reste accessible depuis son bouton habituel.

## Favoris : suppression simple et sûre

- Un bouton « − » de 56 pt est ajouté à chaque pastille de favori.
- Une confirmation évite les suppressions accidentelles.
- La suppression est immédiatement enregistrée sur l'iPad ; le favori peut
  être recréé en choisissant le lieu et en l'ajoutant de nouveau.

## Version et installation

- Version de l'app : `1.0.11` (build `11`).
- Téléchargez `Virtualoc-v1.0.11-unsigned.ipa` depuis la release, puis
  installez-la avec SideStore. Le pairing, LocalDevVPN et les autorisations
  déjà configurées restent valables.
- L'archive de développement correspondante est `Virtualoc-v1.20.zip`.

## Limites connues

- Le cadrage de la carte est conservé pendant la session en cours (notamment
  lors d'un passage en arrière-plan). Après fermeture complète ou redémarrage
  de l'app, elle reprend son comportement d'ouverture : position réelle ou
  dernier point simulé.
- iPad Wi-Fi seul (ex. iPad 6 A1893) : pas de GPS matériel — testez dans Plans
  avant un usage exigeant.
- Signature gratuite SideStore : renouvellement 7 jours « au mieux » ;
  l'adresse IP reste celle de la connexion réelle.

## Crédits

Cœur de liaison repris de **LocSim** (licence MIT) ; bibliothèque
**idevice** de jkcoxson ; concept inspiré de RouteLocation / StikDebug.
Voir `THIRD_PARTY/NOTICE.md` dans le dépôt.

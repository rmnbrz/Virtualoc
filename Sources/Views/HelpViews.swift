import SwiftUI

// MARK: - Guide d'installation et dépannage (en français)

struct SetupHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Avant de commencer — une seule fois, sur ordinateur") {
                    helpRow(icon: "desktopcomputer",
                            title: "Installer iTunes et iLoader sur le PC",
                            detail: "iTunes doit venir du site d'Apple (pas du Microsoft Store). iLoader sert à installer SideStore et à créer le fichier d'autorisation de cet iPad.")
                    helpRow(icon: "cable.connector",
                            title: "Brancher l'iPad et créer le fichier d'autorisation",
                            detail: "iPad déverrouillé, touchez « Faire confiance ». Le fichier créé est propre à cet iPad : ne le partagez jamais, il ne fonctionnerait de toute façon pas sur un autre appareil.")
                    helpRow(icon: "hammer.fill",
                            title: "Activer le Mode développeur",
                            detail: "Réglages > Confidentialité et sécurité > Mode développeur, puis redémarrez et confirmez. Sans ce mode, la simulation ne peut pas être appliquée.")
                }

                Section("Sur l'iPad") {
                    helpRow(icon: "wifi",
                            title: "1. Wi-Fi d'abord",
                            detail: "La connexion de départ exige un réseau Wi-Fi associé (un hotspot de téléphone suffit, Internet n'est pas requis).")
                    helpRow(icon: "lock.shield.fill",
                            title: "2. LocalDevVPN connecté",
                            detail: "Ouvrez LocalDevVPN et touchez « Connecter » AVANT d'ouvrir Virtualoc. C'est un tunnel local vers l'iPad lui-même, pas un VPN Internet.")
                    helpRow(icon: "folder.badge.plus",
                            title: "3. Importer le fichier d'autorisation",
                            detail: "L'import se fait une fois. Si l'app affiche encore un point rouge sur cette ligne de la checklist, le fichier est absent ou expiré (mise à jour iPadOS ou réinitialisation).")
                    helpRow(icon: "location.circle.fill",
                            title: "4. Autoriser la localisation « Toujours »",
                            detail: "Au lancement, iOS demande d'abord « Pendant l'utilisation », puis « Toujours ». Acceptez les deux : c'est ce qui permet au trajet de continuer quand vous passez à l'app cible ou verrouillez l'écran (localisation d'arrière-plan + audio silencieux).")
                    helpRow(icon: "map.fill",
                            title: "5. Premier test dans Plans",
                            detail: "Simulez un point éloigné, ouvrez Plans : le point bleu doit être au lieu simulé. Touchez ensuite « Revenir à la position réelle » et vérifiez le retour.")
                }

                Section("Le concept, en une phrase") {
                    helpRow(icon: "arrow.right.circle.fill",
                            title: "D'un point au prochain",
                            detail: "Le point de départ est automatique : votre position réelle si rien n'est simulé, sinon le dernier point créé. Vous choisissez un prochain point, puis vous le rejoignez en mode Direct ou en Trajet A → B. À l'arrivée, ce point devient le nouveau départ.")
                    helpRow(icon: "bolt.fill",
                            title: "Mode Direct : 1 saut par minute maximum",
                            detail: "Le déplacement direct est instantané, mais plafonné à un saut par minute. Un compte à rebours s'affiche quand le plafond est atteint.")
                    helpRow(icon: "point.topleft.down.curvedto.point.bottomright.up",
                            title: "Mode Trajet A → B : à votre vitesse",
                            detail: "La position avance en continu du départ vers la destination, à la vitesse enregistrée dans les paramètres (À pied, Vélo, Voiture ou réglage fin). « Arrêter le trajet ici » conserve la position atteinte comme nouveau départ.")
                }

                Section("Au quotidien") {
                    helpRow(icon: "play.circle.fill",
                            title: "Ordre des gestes",
                            detail: "Wi-Fi → LocalDevVPN connecté → ouvrir l'app → choisir le prochain point → Direct ou Trajet → ouvrir l'app cible. Si l'app cible était déjà ouverte, fermez-la complètement et rouvrez-la.")
                    helpRow(icon: "eye.fill",
                            title: "Gardez l'app ouverte",
                            detail: "La simulation s'arrête si l'app est fermée en la balayant. En arrière-plan, elle continue tant que l'app n'est pas tuée par le système. Au retour, la carte conserve son cadrage et son zoom.")
                    helpRow(icon: "checkmark.circle.fill",
                            title: "Checklist masquée quand tout est prêt",
                            detail: "Quand Wi-Fi, VPN, pairing et autorisation « Toujours » sont validés, la checklist disparaît pour alléger l'écran. Elle revient automatiquement si un prérequis manque.")
                    helpRow(icon: "arrow.clockwise.circle.fill",
                            title: "Renouvellement tous les 7 jours",
                            detail: "SideStore renouvelle les signatures en arrière-plan (Wi-Fi + LocalDevVPN la nuit). Vérifiez le compteur « jours restants » dans SideStore le premier cycle, par sécurité vers le 5e jour.")
                }

                Section("Dépannage") {
                    helpRow(icon: "exclamationmark.triangle.fill",
                            title: "« Heartbeat » ou connexion coupée",
                            detail: "Presque toujours : Wi-Fi coupé, LocalDevVPN éteint, ou fichier d'autorisation expiré. Vérifiez les trois points de la checklist, dans cet ordre.")
                    helpRow(icon: "hourglass",
                            title: "« Prochain saut dans … s »",
                            detail: "C'est le plafond du mode Direct (1 par minute). Attendez la fin du compte à rebours, ou utilisez un Trajet A → B, qui n'est pas plafonné.")
                    helpRow(icon: "mappin.slash.circle.fill",
                            title: "L'app cible ne bouge pas",
                            detail: "Lancez la simulation AVANT d'ouvrir l'app cible. Si elle était ouverte, fermez-la complètement (balayage) puis rouvrez-la : elle relit alors la position simulée.")
                    helpRow(icon: "arrow.counterclockwise.circle.fill",
                            title: "Après un redémarrage de l'iPad",
                            detail: "Reconnectez LocalDevVPN, rouvrez l'app et relancez la simulation. L'image développeur éventuelle se remonte automatiquement.")
                    helpRow(icon: "ipad.landscape",
                            title: "iPad Wi-Fi seul : pas de GPS matériel",
                            detail: "Votre position réelle est déduite du Wi-Fi. La position simulée, elle, est exacte. En revanche, votre adresse IP reste celle de votre connexion réelle : une app qui croise les deux peut repérer l'incohérence.")
                }
            }
            .navigationTitle("Guide d'installation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    private func helpRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(DS.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Nommer un favori

struct FavoriteNameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var name: String
    var onSave: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nom du favori (Maison, Travail…)", text: $name)
                    .accessibilityLabel("Nom du favori")
                Section {
                    Text("Ce nom apparaîtra en pastille sous la carte, pour retrouver cette position en un toucher.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Nouveau favori")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        onSave()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - À propos

struct AboutView: View {
    var body: some View {
        List {
            Section("À propos") {
                Text("Virtualoc est une réécriture francophone et simplifiée du concept de RouteLocation (elle-même dérivée de StikDebug, licence AGPL-3.0) : on part du point réel ou du dernier point créé vers le prochain point, en saut direct plafonné à 1 par minute ou en trajet A → B à vitesse réglée — sans itinéraire multi-points.")
                Text("Cette app s'installe par sideloading (SideStore), pas depuis l'App Store. Certaines étapes sont imposées par Apple : Mode développeur, fichier d'autorisation propre à l'iPad créé une fois sur ordinateur, LocalDevVPN connecté, Wi-Fi pour démarrer.")
                Text("Vérifiez les conditions d'utilisation des apps que vous ciblez : certaines interdisent la fausse localisation et peuvent suspendre un compte.")
            }
        }
        .navigationTitle("À propos")
    }
}

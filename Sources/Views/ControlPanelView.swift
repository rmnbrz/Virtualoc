import SwiftUI
import UniformTypeIdentifiers

/// Panneau principal : checklist d'installation, point de départ automatique,
/// choix de la destination (coordonnées, favoris, récents), puis les contrôles
/// du mode actif (Direct plafonné à 1/minute, ou Trajet A → B).
struct ControlPanelView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var store: PlaceStore
    @EnvironmentObject private var setup: SetupChecker
    @EnvironmentObject private var engine: CoreEngineAdapter

    @State private var showAddFavorite = false
    @State private var favoriteName = ""
    @State private var errorText: String?
    @State private var now = Date()
    @State private var showPairingImporter = false
    @State private var favoriteToRemove: Place?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.spacing) {
            checklistCard
            DepartureCard()
            destinationCard
            modeControls
            realPositionButton
        }
        .animation(.easeInOut(duration: 0.25), value: setup.allChecksPassed)
        .sheet(isPresented: $showAddFavorite) {
            FavoriteNameSheet(name: $favoriteName) {
                if let lat = appState.selectedLatitude, let lon = appState.selectedLongitude {
                    store.addFavorite(name: favoriteName, latitude: lat, longitude: lon)
                }
                favoriteName = ""
            }
        }
        .confirmationDialog("Retirer ce favori ?", isPresented: Binding(
            get: { favoriteToRemove != nil },
            set: { if !$0 { favoriteToRemove = nil } }
        ), titleVisibility: .visible) {
            if let place = favoriteToRemove {
                Button("Retirer « \(place.name) »", role: .destructive) {
                    store.removeFavorite(id: place.id)
                    favoriteToRemove = nil
                }
            }
            Button("Annuler", role: .cancel) { favoriteToRemove = nil }
        } message: {
            Text("Le favori sera supprimé de cet iPad. Vous pourrez le recréer à tout moment.")
        }
        // Sélecteur de fichiers pour le pairing : SANS ce modificateur,
        // le bouton « Importer » bascule showPairingImporter dans le vide
        // et ne présente rien (correctif v1.10 — bouton mort sur l'iPad).
        // .data accepte tout fichier au cas où l'extension .plist serait
        // masquée ; la validation réelle se fait dans PairingStore.
        .fileImporter(isPresented: $showPairingImporter,
                      allowedContentTypes: [.propertyList, .data],
                      allowsMultipleSelection: false) { result in
            handlePairingImport(result)
        }
        .alert(errorText ?? "", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("Compris", role: .cancel) { errorText = nil }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { tick in
            now = tick
        }
    }

    // MARK: - Checklist d'installation

    @ViewBuilder
    private var checklistCard: some View {
        // Une fois toutes les conditions au vert, la checklist disparaît
        // pour alléger le panneau ; elle revient si un prérequis manque.
        if !setup.allChecksPassed {
            VStack(alignment: .leading, spacing: 12) {
                Label("Installation", systemImage: "checklist")
                    .font(.headline)
                ForEach(setup.items) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: iconName(for: item.status))
                            .foregroundStyle(color(for: item.status))
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(.subheadline.weight(.medium))
                            Text(item.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                if !setup.hasPairingFile {
                    Button {
                        showPairingImporter = true
                    } label: {
                        Label("Importer le fichier d'autorisation", systemImage: "folder.badge.plus")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityHint("Choisir le fichier Remote Pairing de cet iPad, créé une fois sur ordinateur")
                }
            }
            .padding(DS.spacing)
            .cardStyle()
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private func iconName(for status: CheckStatus) -> String {
        switch status {
        case .ok: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .missing: return "xmark.circle.fill"
        case .unknown: return "questionmark.circle.fill"
        }
    }

    private func color(for status: CheckStatus) -> Color {
        switch status {
        case .ok: return DS.simulateGreen
        case .warning: return .orange
        case .missing: return DS.stopRed
        case .unknown: return .secondary
        }
    }

    // MARK: - Destination (prochain point)

    private var destinationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Prochain point (destination)", systemImage: "mappin.and.ellipse")
                .font(.headline)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Latitude").font(.caption).foregroundStyle(.secondary)
                    TextField("48,8566", text: $appState.latitudeText)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Latitude de la destination")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Longitude").font(.caption).foregroundStyle(.secondary)
                    TextField("2,3522", text: $appState.longitudeText)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Longitude de la destination")
                }
            }
            Text("Touchez la carte, cherchez une adresse ou saisissez les coordonnées. La virgule française est acceptée.")
                .font(.caption)
                .foregroundStyle(.secondary)

            favoritesSection
            if !store.recents.isEmpty {
                recentsSection
            }
        }
        .padding(DS.spacing)
        .cardStyle()
    }

    private var favoritesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Favoris", systemImage: "star.fill")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    favoriteName = ""
                    showAddFavorite = true
                } label: {
                    Label("Ajouter l'actuel", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .disabled(!appState.destinationIsValid)
            }

            if store.favorites.isEmpty {
                Text("Aucun favori pour l'instant. Choisissez une destination, touchez « Ajouter l'actuel », puis retrouvez-la ici en un toucher.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(store.favorites) { place in
                            HStack(spacing: 2) {
                                Button {
                                    appState.setPlace(place)
                                } label: {
                                    FavoriteChip(name: place.name,
                                                 isSelected: appState.selectedLatitude != nil &&
                                                             abs((appState.selectedLatitude ?? 0) - place.latitude) < 0.00001)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Choisir le favori \(place.name) comme destination")

                                Button(role: .destructive) {
                                    favoriteToRemove = place
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(DS.stopRed)
                                        .frame(minWidth: DS.minTapHeight,
                                               minHeight: DS.minTapHeight)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Retirer \(place.name) des favoris")
                            }
                            .padding(.trailing, 4)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color(.separator), lineWidth: 1))
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var recentsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Récents", systemImage: "clock.arrow.circlepath")
                .font(.subheadline.weight(.semibold))
            ForEach(store.recents) { place in
                Button {
                    appState.setPlace(place)
                } label: {
                    HStack {
                        Image(systemName: "mappin.circle")
                            .foregroundStyle(DS.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(place.name).font(.subheadline).lineLimit(1)
                            Text("\(CoordinateParser.format(place.latitude))°, \(CoordinateParser.format(place.longitude))°")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Contrôles du mode actif

    @ViewBuilder
    private var modeControls: some View {
        if appState.mode == .direct {
            directControls
        } else {
            TravelControlsView()
        }
    }

    /// Déplacement direct : saut immédiat vers la destination,
    /// plafonné à 1 saut par minute.
    private var directControls: some View {
        let remaining = appState.directCooldownRemaining(at: now)
        return VStack(alignment: .leading, spacing: 12) {
            Label("Déplacement direct", systemImage: "bolt.fill")
                .font(.headline)

            Button { jumpDirect() } label: {
                Label("Sauter directement au prochain point", systemImage: "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle(color: DS.simulateGreen))
            .disabled(!appState.destinationIsValid || remaining > 0 || engine.state.isTravelling)
            .accessibilityHint("Le point courant devient la destination, immédiatement")

            if remaining > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "hourglass")
                    Text("Plafond atteint : prochain saut direct dans \(Int(remaining.rounded(.up))) s (1 par minute maximum).")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } else {
                Text("Saut direct disponible : le départ devient instantanément la destination choisie. Plafond : 1 saut par minute.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(DS.spacing)
        .cardStyle()
    }

    private func jumpDirect() {
        guard let lat = appState.selectedLatitude, let lon = appState.selectedLongitude else {
            errorText = EngineError.invalidCoordinates.localizedDescription
            return
        }
        let name = appState.selectedName
        Task {
            do {
                try await engine.simulate(name: name, latitude: lat, longitude: lon)
                appState.recordDirectJump()
                // v1.17 : le point atteint devient le « dernier point » mémorisé.
                appState.rememberLastPoint(name: name, latitude: lat, longitude: lon)
                store.recordRecent(name: name, latitude: lat, longitude: lon)
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    // MARK: - Retour à la position réelle

    private var realPositionButton: some View {
        Button { returnToReal() } label: {
            Label("Revenir à la position réelle", systemImage: "location.slash.fill")
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(!engine.state.isActive)
        .accessibilityHint("La simulation s'arrête et le prochain départ redevient votre position réelle")
    }

    private func returnToReal() {
        Task {
            do {
                try await engine.clear()
                // Retour explicite à la position réelle : le dernier point
                // mémorisé est oublié et la sélection revient sur la
                // position réelle dès son relevé (v1.17).
                appState.forgetLastPoint()
                appState.realSelectionPending = true
                setup.requestLocation()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    // MARK: - Import du fichier d'autorisation (pairing)

    /// Traite le fichier choisi dans le sélecteur : validation par
    /// `PairingStore` (format Remote Pairing réel, rejet des fichiers
    /// lockdown), enregistrement sur l'appareil, puis rafraîchissement
    /// de la checklist. Les erreurs sont traduites en français.
    private func handlePairingImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let changed = try PairingStore.importFile(at: url)
                setup.refreshPairingFile()
                errorText = changed
                    ? "Fichier d'autorisation importé avec succès : l'étape « pairing » de la checklist est maintenant validée."
                    : "Ce fichier est déjà celui enregistré sur cet iPad : rien à changer."
            } catch let deviceError as DeviceError {
                switch deviceError.kind {
                case .pairingLockdown:
                    errorText = "Ce fichier est un fichier « lockdown » (celui d'iTunes classique), pas le fichier Remote Pairing attendu. Exportez le fichier Remote Pairing avec iLoader (bouton Export), puis réessayez."
                case .pairingInvalid:
                    errorText = "Fichier illisible ou invalide comme fichier d'autorisation. Vérifiez qu'il s'agit bien du fichier Remote Pairing exporté pour cet iPad (rp_pairing_file.plist), puis réessayez."
                case .storage:
                    errorText = "Import impossible : pas assez d'espace libre sur l'iPad. Libérez de l'espace, puis réessayez."
                default:
                    errorText = "Import impossible : \(deviceError.message)"
                }
            } catch {
                errorText = "Import impossible : \(error.localizedDescription)"
            }
        case .failure(let error):
            // Annulation par l'utilisateur : ne rien afficher.
            if (error as? CocoaError)?.code == .userCancelled { return }
            errorText = "Sélection du fichier impossible : \(error.localizedDescription)"
        }
    }
}

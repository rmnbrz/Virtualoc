import SwiftUI

/// Écran unique, pensé pour l'iPad :
/// - largeur régulière (iPad) : carte à gauche, panneau de contrôle à droite ;
/// - largeur compacte (iPhone / portrait étroit) : carte en haut, panneau en dessous.
/// Un bandeau permanent indique quand une simulation est active.
///
/// Concept simplifié : on part toujours du point courant (réel ou dernier
/// point simulé) vers un prochain point — pas d'itinéraire multi-points.
struct ContentView: View {
    @StateObject private var appState = AppState()
    @StateObject private var store = PlaceStore()
    @StateObject private var setup = SetupChecker()
    // Moteur simulé par défaut : passer à CoreEngineAdapter() une fois le cœur branché (README §4).
    @StateObject private var engine = CoreEngineAdapter()
    // Maintien en arrière-plan (audio silencieux + localisation) :
    // observé pour afficher son état dans le bandeau de statut.
    @ObservedObject private var keeper = BackgroundKeeper.shared

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var showHelp = false
    @State private var showStopConfirmation = false

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                HStack(spacing: 0) {
                    MapPanelView()
                        .frame(maxWidth: .infinity)
                    Divider()
                    sidePanel
                        .frame(width: DS.panelWidth)
                }
            } else {
                VStack(spacing: 0) {
                    MapPanelView()
                        .frame(maxHeight: .infinity)
                    Divider()
                    sidePanel
                        .frame(maxHeight: 420)
                }
            }
        }
        .overlay(alignment: .top) {
            if engine.state.isActive {
                statusBanner
                    .padding(.top, 8)
            }
        }
        .environmentObject(appState)
        .environmentObject(store)
        .environmentObject(setup)
        .environmentObject(engine)
        .sheet(isPresented: $showHelp) {
            SetupHelpView()
        }
        .alert("Arrêter le trajet ?", isPresented: $showStopConfirmation) {
            Button("Continuer le trajet", role: .cancel) { }
            Button("Arrêter ici", role: .destructive) { engine.stopTravelKeepingPosition() }
        } message: {
            Text("Le trajet s'arrêtera à la position actuelle, qui deviendra votre nouveau point de départ. Pour revenir à la position réelle, utilisez le bouton prévu à cet effet.")
        }
    }

    // MARK: - Bandeau « simulation active »

    private var statusBanner: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(engine.state.isTravelling ? DS.accent : DS.stopRed)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(engine.state.statusText)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                // État du maintien en arrière-plan (audio/localisation) :
                // indispensable pour que le trajet continue app cible ouverte.
                Text(keeper.detailText)
                    .font(.caption2)
                    .foregroundStyle(keeper.isRunning ? DS.simulateGreen : .secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button(engine.state.isTravelling ? "Arrêter ici" : "Position réelle") { requestStop() }
                .font(.subheadline.weight(.bold))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color(.separator), lineWidth: 1))
        .padding(.horizontal, DS.spacing)
        .shadow(color: Color.black.opacity(0.12), radius: 8, y: 3)
    }

    private func requestStop() {
        if engine.state.isTravelling {
            showStopConfirmation = true
        } else {
            Task { try? await engine.clear() }
        }
    }

    // MARK: - Panneau de contrôle

    private var sidePanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.spacing) {
                Picker("Mode de déplacement", selection: $appState.mode) {
                    ForEach(TravelMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Choisir le mode de déplacement")

                ControlPanelView()

                Button {
                    showHelp = true
                } label: {
                    Label("Guide d'installation et dépannage", systemImage: "list.clipboard.fill")
                }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityLabel("Ouvrir le guide d'installation")

                Text("Les favoris restent sur cet iPad : aucun compte, aucun envoi de données.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(DS.spacing)
        }
        .background(Color(.systemGroupedBackground))
    }
}

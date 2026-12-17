import SwiftUI

/// Écran unique, pensé pour l'iPad :
/// - largeur régulière (iPad) : carte à gauche, panneau de contrôle à droite ;
/// - largeur compacte (iPhone / portrait étroit) : carte en haut, panneau en dessous.
///
/// Un bandeau éphémère (5 secondes maximum, retirable d'un toucher) signale
/// chaque nouveau point ou chaque trajet ; l'état complet reste lisible
/// dans le panneau de contrôle.
///
/// Concept simplifié : on part toujours du point courant (réel ou dernier
/// point simulé) vers un prochain point — pas d'itinéraire multi-points.
struct ContentView: View {
    @StateObject private var appState = AppState()
    @StateObject private var store = PlaceStore()
    @StateObject private var setup = SetupChecker()
    // Moteur réel (cœur LocSim) : c'est lui qui pilote la position simulée.
    @StateObject private var engine = CoreEngineAdapter()
    // Maintien en arrière-plan (audio silencieux) :
    // observé pour afficher son état dans le bandeau de statut.
    @ObservedObject private var keeper = BackgroundKeeper.shared

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var showHelp = false
    @State private var showStopConfirmation = false
    // v1.14 : écran de chargement au démarrage.
    @State private var showSplash = true
    // v1.17 : bandeau éphémère (5 s max, retirable à la main).
    @State private var showBanner = false
    // v1.17 : un seul recentrage automatique par lancement sur la position réelle.
    @State private var openingSeedFromRealDone = false
    // Le bloc d'ouverture ne doit pas se rejouer si SwiftUI réaffiche la vue
    // après un retour depuis une autre application.
    @State private var openingSelectionSeeded = false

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
            if showBanner {
                statusBanner
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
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
            Button("Arrêter ici", role: .destructive) { stopTravelHere() }
        } message: {
            Text("Le trajet s'arrêtera à la position actuelle, qui deviendra votre nouveau point de départ. Pour revenir à la position réelle, utilisez le bouton prévu à cet effet.")
        }
        // v1.14 : écran de chargement au démarrage (~1,2 s), le temps
        // que la carte et la checklist se préparent — évite l'impression
        // d'un écran figé au lancement.
        .task {
            try? await Task.sleep(for: .milliseconds(1200))
            withAnimation(.easeOut(duration: 0.35)) { showSplash = false }
            // Position réelle demandée une fois l'écran de chargement
            // retiré : l'éventuelle boîte de dialogue d'autorisation
            // n'apparaît pas par-dessus le splash (v1.17).
            setup.requestLocation()
            // v1.18 : montée en « Toujours autoriser » demandée ICI, au
            // lancement (jamais au moment d'un déplacement) : c'est elle
            // qui autorise le maintien en arrière-plan par localisation.
            keeper.requestAlwaysIfNeeded()
        }
        // Bandeau éphémère (v1.17) : un identifiant stable par événement
        // (nouveau point, début de trajet). La position qui change chaque
        // seconde pendant un trajet ne relance donc pas le bandeau ; il
        // s'efface de lui-même au bout de 5 secondes.
        .task(id: bannerKey) {
            guard bannerKey != nil else {
                withAnimation(.easeOut(duration: 0.25)) { showBanner = false }
                return
            }
            withAnimation(.easeOut(duration: 0.25)) { showBanner = true }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.35)) { showBanner = false }
        }
        // Dernier point mémorisé sur l'iPad (v1.17) : il sert de point de
        // départ au prochain lancement si la position réelle n'est pas
        // encore connue.
        .onChange(of: engine.state) { _, newState in
            if case .activePoint(let name, let lat, let lon, _) = newState {
                appState.rememberLastPoint(name: name, latitude: lat, longitude: lon)
            }
        }
        // Passage en arrière-plan pendant un trajet : on mémorise la
        // position courante (l'état change chaque seconde, on n'écrit
        // qu'une fois, au moment de quitter l'app).
        .onChange(of: scenePhase) { _, phase in
            if phase == .background,
               case .travelling(let destinationName, let lat, let lon) = engine.state {
                appState.rememberLastPoint(name: "Trajet vers \(destinationName)",
                                           latitude: lat, longitude: lon)
            }
        }
        .overlay {
            if showSplash {
                splashView
                    .transition(.opacity)
            }
        }
        // v1.17 : à l'ouverture, on se situe sur la position réelle ou, à
        // défaut (position réelle pas encore connue), sur le dernier point
        // mémorisé. La carte se recentre dessus.
        .onAppear {
            guard !openingSelectionSeeded else { return }
            openingSelectionSeeded = true
            if let last = appState.lastPoint {
                appState.seedOpeningSelection(latitude: last.latitude,
                                              longitude: last.longitude,
                                              name: last.name)
            }
        }
        // Position réelle reçue : elle remplace la sélection d'ouverture
        // tant que l'utilisateur n'a rien choisi ; si le toucher
        // « Ma position » est en attente, elle devient la destination.
        .onChange(of: setup.lastRealFix) { _, fix in
            guard let fix else { return }
            if appState.realSelectionPending {
                appState.realSelectionPending = false
                appState.setCoordinate(latitude: fix.latitude,
                                       longitude: fix.longitude,
                                       name: "Ma position réelle")
                appState.requestFocus(latitude: fix.latitude, longitude: fix.longitude)
            } else if !openingSeedFromRealDone {
                // Un seul recentrage automatique par lancement : un relevé
                // ultérieur ne déplace plus la carte que l'utilisateur a
                // pu faire défiler entre-temps.
                openingSeedFromRealDone = true
                appState.seedOpeningSelection(latitude: fix.latitude,
                                              longitude: fix.longitude,
                                              name: "Position réelle (Wi-Fi)")
            }
        }
    }

    // MARK: - Identifiant du bandeau

    /// Clé stable par événement : un nouveau point ou un nouveau trajet
    /// change la clé ; la progression d'un trajet (position mise à jour
    /// chaque seconde) ne la change pas.
    private var bannerKey: String? {
        switch engine.state {
        case .idle:
            return nil
        case .activePoint(let name, let lat, let lon, let since):
            return "point|\(name)|\(lat)|\(lon)|\(Int(since.timeIntervalSince1970))"
        case .travelling(let destinationName, _, _):
            return "trajet|\(destinationName)"
        }
    }

    private func dismissBanner() {
        withAnimation(.easeOut(duration: 0.25)) { showBanner = false }
    }

    // MARK: - Écran de chargement (v1.14, identique à l'écran de lancement en v1.17)

    private var splashView: some View {
        ZStack {
            // Même fond que l'écran de lancement système (LaunchBackground :
            // vert profond du logo) — la transition lancement → chargement
            // ne montre aucun changement de couleur.
            Color(red: 0.000, green: 0.302, blue: 0.231)
            // Logo exactement centré sur l'écran entier (pas seulement la
            // zone sûre), à la même place que sur l'écran de lancement
            // système (UILaunchScreen + LaunchLogo, 160 pt).
            Image("LaunchLogo")
                .resizable()
                .frame(width: 160, height: 160)
                .accessibilityHidden(true)
            Text("Virtualoc")
                .font(.title.bold())
                .foregroundStyle(.white)
                .offset(y: 80 + 36)
            VStack(spacing: 12) {
                Spacer()
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.4)
                Text("Préparation de la carte et de la connexion à l'iPad…")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)
            }
            .padding(.bottom, 56)
        }
        // Plein écran : le centrage du logo coïncide avec celui de
        // l'écran de lancement système, insensible aux zones sûres.
        .ignoresSafeArea()
    }

    // MARK: - Bandeau « simulation active » (éphémère)

    private var statusBanner: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(engine.state.isTravelling ? DS.accent : DS.stopRed)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(engine.state.statusText)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                // État du maintien en arrière-plan (audio silencieux) :
                // indispensable pour que le trajet continue app cible ouverte.
                Text(keeper.detailText)
                    .font(.caption2)
                    .foregroundStyle(keeper.isRunning ? DS.simulateGreen : .secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button(engine.state.isTravelling ? "Arrêter ici" : "Position réelle") { requestStop() }
                .font(.subheadline.weight(.bold))
            Button { dismissBanner() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Masquer le bandeau")
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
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
            Task {
                do {
                    try await engine.clear()
                    appState.forgetLastPoint()
                    // v1.17 : retour à la position réelle → la sélection et
                    // la carte reviennent sur la position réelle dès son relevé.
                    appState.realSelectionPending = true
                    setup.requestLocation()
                } catch {
                    // L'erreur reste visible dans le panneau de contrôle ;
                    // le bandeau s'efface de lui-même.
                }
            }
        }
    }

    private func stopTravelHere() {
        engine.stopTravelKeepingPosition()
        if case .activePoint(let name, let lat, let lon, _) = engine.state {
            appState.rememberLastPoint(name: name, latitude: lat, longitude: lon)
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

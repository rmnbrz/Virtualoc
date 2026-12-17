import SwiftUI
import MapKit

/// Recherche d'adresse via MapKit (service Apple), sans clé ni compte.
enum PlaceSearch {
    static func search(_ query: String) async -> [Place] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return await withCheckedContinuation { continuation in
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = trimmed
            MKLocalSearch(request: request).start { response, _ in
                let places = (response?.mapItems ?? []).compactMap { item -> Place? in
                    guard let coordinate = item.placemark.location?.coordinate else { return nil }
                    let name = item.name ?? item.placemark.name ?? trimmed
                    return Place(name: name, latitude: coordinate.latitude, longitude: coordinate.longitude)
                }
                continuation.resume(returning: places)
            }
        }
    }
}

/// Carte plein écran : touchez pour déposer l'épingle, cherchez une adresse,
/// ou recentrez sur votre position réelle.
struct MapPanelView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var setup: SetupChecker
    @EnvironmentObject private var engine: CoreEngineAdapter
    @Environment(\.scenePhase) private var scenePhase

    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var searchResults: [Place] = []
    @State private var didInitializeCamera = false

    var body: some View {
        ZStack(alignment: .top) {
            mapView
            searchBar
                .padding(DS.spacing)
            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    coordinateBadge
                    Spacer()
                    myPositionButton
                }
                .padding(DS.spacing)
            }
        }
        // v1.17 : recentrage demandé (ouverture de l'app sur la position
        // réelle ou le dernier point, bouton « Ma position »).
        .onChange(of: appState.focusRequest) { _, request in
            guard let request else { return }
            focus(on: CLLocationCoordinate2D(latitude: request.latitude, longitude: request.longitude))
            appState.consumeFocusRequest(request)
        }
        // Au retour au premier plan, réapplique explicitement le dernier
        // cadrage : MapKit peut reconstruire sa surface même si la vue SwiftUI
        // reste montée (donc sans nouvel onAppear).
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, let viewport = appState.mapViewport, viewport.isValid else { return }
            restore(viewport)
        }
        // Initialisation unique. Si SwiftUI réaffiche la carte au retour
        // d'une autre app, on restaure d'abord le cadrage conservé en mémoire
        // (centre + zoom) et jamais une ancienne demande de recentrage.
        .onAppear {
            guard !didInitializeCamera else { return }
            didInitializeCamera = true
            if let viewport = appState.mapViewport, viewport.isValid {
                restore(viewport)
            } else if let request = appState.focusRequest {
                focus(on: CLLocationCoordinate2D(latitude: request.latitude, longitude: request.longitude))
                appState.consumeFocusRequest(request)
            } else if let selected = appState.selectedCoordinate {
                focus(on: selected)
            }
        }
    }

    // MARK: - Carte

    private var mapView: some View {
        MapReader { proxy in
            Map(position: $cameraPosition) {
                if let selected = appState.selectedCoordinate {
                    Marker(appState.selectedName, coordinate: selected)
                        .tint(DS.realBlue)
                }
                if let simulated = simulatedCoordinate {
                    Marker("Position simulée", coordinate: simulated)
                        .tint(DS.stopRed)
                }
            }
            .mapStyle(.standard(elevation: .flat))
            .onTapGesture { point in
                if let coordinate: CLLocationCoordinate2D = proxy.convert(point, from: .local) {
                    appState.setCoordinate(latitude: coordinate.latitude,
                                           longitude: coordinate.longitude,
                                           name: "Épingle déposée")
                }
            }
            // Sauvegarde centre + niveau de zoom quand le geste de caméra
            // se termine. Cela permet de restaurer le cadrage si SwiftUI
            // réaffiche MapKit après un changement d'app.
            .onMapCameraChange(frequency: .onEnd) { context in
                let region = context.region
                appState.rememberMapViewport(
                    centerLatitude: region.center.latitude,
                    centerLongitude: region.center.longitude,
                    latitudeDelta: region.span.latitudeDelta,
                    longitudeDelta: region.span.longitudeDelta
                )
            }
        }
        .ignoresSafeArea()
    }

    private var simulatedCoordinate: CLLocationCoordinate2D? {
        switch engine.state {
        case .activePoint(_, let lat, let lon, _):
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        case .travelling(_, let lat, let lon):
            // En trajet, latitude/longitude = position courante interpolée.
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        case .idle:
            return nil
        }
    }

    // MARK: - Recherche

    private var searchBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Rechercher une adresse ou un lieu", text: $appState.searchText)
                    .textFieldStyle(.plain)
                    .submitLabel(.search)
                    .onSubmit { runSearch() }
                if !appState.searchText.isEmpty {
                    Button("OK") { runSearch() }
                        .font(.headline)
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: DS.cornerRadius))
            .shadow(color: Color.black.opacity(0.08), radius: 6, y: 2)

            if !searchResults.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(searchResults) { place in
                            Button {
                                appState.setPlace(place)
                                focus(on: place.coordinate)
                                searchResults = []
                                appState.searchText = ""
                            } label: {
                                HStack {
                                    Image(systemName: "mappin.circle.fill")
                                        .foregroundStyle(DS.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(place.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                        Text("\(CoordinateParser.format(place.latitude))°, \(CoordinateParser.format(place.longitude))°")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .frame(minHeight: 48)
                            }
                            .buttonStyle(.plain)
                            if place.id != searchResults.last?.id { Divider() }
                        }
                    }
                }
                .frame(maxHeight: 240)
                .cardStyle()
            }
        }
    }

    private func runSearch() {
        let query = appState.searchText
        Task {
            searchResults = await PlaceSearch.search(query)
        }
    }

    // MARK: - Boutons carte

    private var myPositionButton: some View {
        Button {
            // v1.17 : la position réelle arrive de façon asynchrone ; la
            // sélection et le recentrage se font dès sa réception
            // (voir ContentView, onChange de lastRealFix).
            appState.realSelectionPending = true
            setup.requestLocation()
            if let real = setup.lastRealFix {
                appState.realSelectionPending = false
                appState.setCoordinate(latitude: real.latitude, longitude: real.longitude, name: "Ma position réelle")
                appState.requestFocus(latitude: real.latitude, longitude: real.longitude)
            }
        } label: {
            Label("Ma position", systemImage: "location.fill")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .background(Color(.secondarySystemBackground))
                .clipShape(Capsule())
                .shadow(color: Color.black.opacity(0.10), radius: 6, y: 2)
        }
        .accessibilityLabel("Centrer la carte sur ma position réelle")
    }

    private var coordinateBadge: some View {
        Group {
            if let lat = appState.selectedLatitude, let lon = appState.selectedLongitude {
                Text("\(CoordinateParser.format(lat))°, \(CoordinateParser.format(lon))°")
            } else {
                Text("Touchez la carte pour déposer une épingle")
            }
        }
        .font(.caption.monospaced())
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
    }

    private func restore(_ viewport: MapViewport) {
        cameraPosition = .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: viewport.centerLatitude,
                                           longitude: viewport.centerLongitude),
            span: MKCoordinateSpan(latitudeDelta: viewport.latitudeDelta,
                                   longitudeDelta: viewport.longitudeDelta)
        ))
    }

    private func focus(on coordinate: CLLocationCoordinate2D) {
        let region = MKCoordinateRegion(center: coordinate,
                                        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
        cameraPosition = .region(region)
        appState.rememberMapViewport(centerLatitude: region.center.latitude,
                                     centerLongitude: region.center.longitude,
                                     latitudeDelta: region.span.latitudeDelta,
                                     longitudeDelta: region.span.longitudeDelta)
    }
}

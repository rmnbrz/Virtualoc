import SwiftUI
import CoreLocation

/// Carte « Point de départ » : toujours calculée automatiquement —
/// position réelle si rien n'est simulé, sinon le dernier point créé.
struct DepartureCard: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var setup: SetupChecker
    @EnvironmentObject private var engine: CoreEngineAdapter

    private var departure: DepartureInfo {
        currentDeparture(state: engine.state,
                         realCoordinate: setup.lastRealCoordinate,
                         lastPoint: appState.lastPoint)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Point de départ", systemImage: "flag.fill")
                .font(.headline)
            HStack(spacing: 10) {
                Image(systemName: departure.isReal ? "location.fill" : "mappin.and.ellipse")
                    .foregroundStyle(departure.isReal ? DS.realBlue : DS.stopRed)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(departure.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("\(CoordinateParser.format(departure.latitude))°, \(CoordinateParser.format(departure.longitude))°")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(departure.isReal ? "Réel" : (departure.isLastKnown ? "Mémorisé" : "Simulé"))
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(departure.isReal ? DS.realBlue.opacity(0.15) : DS.stopRed.opacity(0.15))
                    .foregroundStyle(departure.isReal ? DS.realBlue : DS.stopRed)
                    .clipShape(Capsule())
            }
            Text(departure.isReal
                 ? "Aucune simulation active : le prochain déplacement partira d'ici."
                 : (departure.isLastKnown
                    ? "Dernier point simulé mémorisé sur l'iPad : il sera remplacé par votre position réelle dès qu'elle sera connue."
                    : "Dernier point créé : le prochain déplacement partira d'ici."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(DS.spacing)
        .cardStyle()
    }
}

/// Contrôles du mode « Trajet A → B » : vitesse par défaut (paramètre
/// enregistré), distance et durée estimées, démarrage / arrêt.
struct TravelControlsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var setup: SetupChecker
    @EnvironmentObject private var engine: CoreEngineAdapter

    @State private var errorText: String?

    private var departure: DepartureInfo {
        currentDeparture(state: engine.state,
                         realCoordinate: setup.lastRealCoordinate,
                         lastPoint: appState.lastPoint)
    }

    private var distanceMeters: Double {
        guard let destination = appState.selectedCoordinate else { return 0 }
        return departure.coordinate.distance(to: destination)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.spacing) {
            summaryCard
            speedSettingsCard
            actionsCard
        }
        .alert(errorText ?? "", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("Compris", role: .cancel) { errorText = nil }
        }
    }

    // MARK: - Résumé A → B

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Trajet A → B", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                .font(.headline)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Départ").font(.caption).foregroundStyle(.secondary)
                    Text(departure.name).font(.subheadline.weight(.medium)).lineLimit(1)
                }
                Image(systemName: "arrow.right")
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Destination").font(.caption).foregroundStyle(.secondary)
                    Text(appState.selectedName).font(.subheadline.weight(.medium)).lineLimit(1)
                }
            }
            HStack(spacing: 16) {
                Label(formatDistance(distanceMeters), systemImage: "ruler")
                Label(formatDuration(distanceMeters: distanceMeters, speedKmh: appState.defaultSpeedKmh),
                      systemImage: "clock")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Text("Le trajet relie le départ et la destination en ligne droite, à vitesse constante. À l'arrivée, la destination devient le nouveau point de départ.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(DS.spacing)
        .cardStyle()
    }

    // MARK: - Vitesse par défaut (paramètre enregistré)

    private var speedSettingsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Vitesse des trajets", systemImage: "speedometer")
                .font(.headline)

            HStack(spacing: 10) {
                presetButton(title: "À pied", systemImage: "figure.walk", kmh: 5)
                presetButton(title: "Vélo", systemImage: "bicycle", kmh: 15)
                presetButton(title: "Voiture", systemImage: "car.fill", kmh: 50)
            }

            HStack {
                Text("Vitesse par défaut")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(appState.defaultSpeedKmh)) km/h")
                    .font(.subheadline.weight(.semibold).monospaced())
            }
            Slider(value: $appState.defaultSpeedKmh, in: 1...120, step: 1)
                .accessibilityLabel("Vitesse par défaut des trajets, en kilomètres par heure")
            Text("Cette vitesse est enregistrée dans les paramètres et réutilisée pour chaque prochain trajet.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(DS.spacing)
        .cardStyle()
    }

    private func presetButton(title: String, systemImage: String, kmh: Double) -> some View {
        let selected = Int(appState.defaultSpeedKmh) == Int(kmh)
        return Button {
            appState.defaultSpeedKmh = kmh
        } label: {
            VStack(spacing: 6) {
                Image(systemName: systemImage).font(.title3)
                Text(title).font(.caption.weight(.semibold))
                Text("\(Int(kmh)) km/h").font(.caption2).foregroundStyle(selected ? .white.opacity(0.85) : .secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(selected ? DS.accent : Color(.secondarySystemBackground))
            .foregroundStyle(selected ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: DS.cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: DS.cornerRadius).stroke(Color(.separator), lineWidth: selected ? 0 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(Int(kmh)) kilomètres par heure")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Actions

    private var actionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if engine.state.isTravelling {
                Button { engine.stopTravelKeepingPosition() } label: {
                    Label("Arrêter le trajet ici", systemImage: "stop.fill")
                }
                .buttonStyle(PrimaryButtonStyle(color: DS.stopRed))
                Text("Le trajet s'arrête à la position actuelle, qui devient le nouveau point de départ. Pour revenir à la position réelle, utilisez le bouton prévu dans le panneau.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button { startTravel() } label: {
                    Label("Démarrer le trajet A → B", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle(color: DS.simulateGreen))
                .disabled(!appState.destinationIsValid)
                .accessibilityHint("Déplace la position simulée du départ vers la destination, à la vitesse enregistrée")
            }
        }
        .padding(DS.spacing)
        .cardStyle()
    }

    private func startTravel() {
        guard let lat = appState.selectedLatitude, let lon = appState.selectedLongitude else {
            errorText = EngineError.invalidCoordinates.localizedDescription
            return
        }
        let from = Place(name: departure.name, latitude: departure.latitude, longitude: departure.longitude)
        let to = Place(name: appState.selectedName, latitude: lat, longitude: lon)
        Task {
            do {
                try await engine.startTravel(from: from, to: to, speedKmh: appState.defaultSpeedKmh)
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    // MARK: - Formats français

    private func formatDistance(_ meters: Double) -> String {
        if meters < 1000 {
            return "\(Int(meters.rounded())) m"
        }
        let km = meters / 1000
        return String(format: "%.1f km", km).replacingOccurrences(of: ".", with: ",")
    }

    private func formatDuration(distanceMeters: Double, speedKmh: Double) -> String {
        guard speedKmh > 0 else { return "—" }
        let seconds = distanceMeters / (speedKmh * 1000.0 / 3600.0)
        if seconds < 60 { return "\(Int(seconds.rounded())) s" }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "\(minutes) min" }
        return "\(minutes / 60) h \(minutes % 60) min"
    }
}

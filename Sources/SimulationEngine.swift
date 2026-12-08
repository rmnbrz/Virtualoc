import Foundation
import CoreLocation
import LocSimCore

// MARK: - Erreurs présentées en français

enum EngineError: LocalizedError {
    case coreNotIntegrated
    case pairingMissing
    case tunnelNotReady
    case invalidCoordinates
    case simulationFailed(code: Int32)

    var errorDescription: String? {
        switch self {
        case .coreNotIntegrated:
            return "Le moteur réel n'est pas encore branché dans cette version. Voir le README, section 5."
        case .pairingMissing:
            return "Fichier d'autorisation (pairing) introuvable sur cet iPad. Importez-le via la checklist d'installation."
        case .tunnelNotReady:
            return "Le tunnel local n'est pas prêt. Vérifiez que LocalDevVPN est connecté et que le Wi-Fi est actif, puis réessayez."
        case .invalidCoordinates:
            return "Coordonnées invalides. Vérifiez la latitude (entre -90 et 90) et la longitude (entre -180 et 180)."
        case .simulationFailed(let code):
            return "La simulation a échoué (code \(code)). Vérifiez le Wi-Fi, LocalDevVPN et le fichier d'autorisation, puis réessayez."
        }
    }
}

// MARK: - Interface du moteur (unique point de contact avec l'appareil)
//
// Concept simplifié : pas d'itinéraire multi-points.
// - `simulate`      : déplacement direct (saut) du point courant vers la destination.
// - `startTravel`   : trajet continu d'un point A vers un point B, à vitesse donnée.
//                     À l'arrivée, B devient le nouveau point courant.
// - `stopTravelKeepingPosition` : arrête le trajet et reste sur la position courante,
//                     qui devient le nouveau point de départ du prochain déplacement.
// - `clear`         : revient à la position réelle.

protocol SimulationEngineProtocol: ObservableObject {
    var state: SimulationState { get }
    func simulate(name: String, latitude: Double, longitude: Double) async throws
    func startTravel(from: Place, to: Place, speedKmh: Double) async throws
    func stopTravelKeepingPosition()
    func clear() async throws
}

// MARK: - Moteur simulé (développement et tests d'interface)

/// Reproduit le comportement attendu sans toucher à l'appareil :
/// parfait pour valider l'ergonomie dans le simulateur ou sur iPad.
final class MockSimulationEngine: ObservableObject, SimulationEngineProtocol {
    @Published private(set) var state: SimulationState = .idle

    private var travelTask: Task<Void, Never>?
    private var travelFrom: Place?
    private var travelTo: Place?
    private var travelSpeedKmh: Double = 5
    private var travelledMeters: Double = 0
    private var travelLengthMeters: Double = 0

    func simulate(name: String, latitude: Double, longitude: Double) async throws {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            throw EngineError.invalidCoordinates
        }
        stopTravelTask()
        state = .activePoint(name: name, latitude: latitude, longitude: longitude, since: Date())
    }

    func startTravel(from: Place, to: Place, speedKmh: Double) async throws {
        guard (-90...90).contains(to.latitude), (-180...180).contains(to.longitude) else {
            throw EngineError.invalidCoordinates
        }
        stopTravelTask()
        travelFrom = from
        travelTo = to
        travelSpeedKmh = max(speedKmh, 0.1)
        travelledMeters = 0
        travelLengthMeters = from.coordinate.distance(to: to.coordinate)
        state = .travelling(destinationName: to.name, latitude: from.latitude, longitude: from.longitude)
        playTravel()
    }

    /// Arrête le trajet en cours et conserve la position atteinte comme
    /// nouveau point de départ (dernier point créé).
    func stopTravelKeepingPosition() {
        stopTravelTask()
        if case .travelling(let destinationName, let lat, let lon) = state {
            state = .activePoint(name: "Arrêt en route vers \(destinationName)", latitude: lat, longitude: lon, since: Date())
        }
    }

    func clear() async throws {
        stopTravelTask()
        state = .idle
    }

    // MARK: Lecture du trajet A → B (interpolation linéaire, 1 point / seconde)

    private func playTravel() {
        travelTask?.cancel()
        let speed = travelSpeedKmh
        travelTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled else { return }
                self.advanceOneSecond(speedKmh: speed)
            }
        }
    }

    private func advanceOneSecond(speedKmh: Double) {
        guard let from = travelFrom, let to = travelTo else { return }
        travelledMeters += speedKmh * 1000.0 / 3600.0

        if travelledMeters >= travelLengthMeters {
            state = .activePoint(name: to.name, latitude: to.latitude, longitude: to.longitude, since: Date())
            stopTravelTask()
            return
        }

        let fraction = travelLengthMeters > 0 ? travelledMeters / travelLengthMeters : 0
        let lat = from.latitude + (to.latitude - from.latitude) * fraction
        let lon = from.longitude + (to.longitude - from.longitude) * fraction
        state = .travelling(destinationName: to.name, latitude: lat, longitude: lon)
    }

    private func stopTravelTask() {
        travelTask?.cancel()
        travelTask = nil
    }
}

// MARK: - Moteur réel (branché)

/// Moteur réel, construit sur le cœur `Device/` de LocSim (licence MIT,
/// voir THIRD_PARTY/) qui pilote le canal LocationSimulation d'Apple
/// via la bibliothèque idevice : tunnel RemotePairing → RSD → DDI → DVT.
///
/// Flux de connexion (à chaque première utilisation) :
/// 1. le fichier d'autorisation (RPPairing) est chargé via PairingStore ;
/// 2. le tunnel local vers 10.7.0.1 est ouvert (port mémorisé, sinon 49152,
///    sinon découverte Bonjour `_remotepairing._tcp`) — c'est LocalDevVPN,
///    installé séparément, qui fournit ce tunnel ;
/// 3. l'image développeur (DDI) est montée si nécessaire (premier
///    téléchargement ~20 Mo, Wi-Fi Internet requis ce jour-là) ;
/// 4. le canal de localisation est ouvert et conservé ouvert :
///    iOS réinitialise la position simulée dès que le canal se ferme.
@MainActor
final class CoreEngineAdapter: ObservableObject, SimulationEngineProtocol {
    @Published private(set) var state: SimulationState = .idle

    private var link: DeviceLink?
    private var locationOpen = false
    private var lastPort: UInt16?
    private var travelTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var currentName = ""
    private var currentLatitude = 0.0
    private var currentLongitude = 0.0

    // MARK: Déplacement direct

    func simulate(name: String, latitude: Double, longitude: Double) async throws {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            throw EngineError.invalidCoordinates
        }
        try await ensureConnected()
        try await sendSet(name: name, latitude: latitude, longitude: longitude)
        state = .activePoint(name: name, latitude: latitude, longitude: longitude, since: Date())
        // Maintien en arrière-plan : sans lui, iOS suspend l'app dès que
        // l'utilisateur passe à l'application cible (correctif v1.11).
        BackgroundKeeper.shared.start()
        startHeartbeat()
    }

    // MARK: Trajet A → B

    func startTravel(from: Place, to: Place, speedKmh: Double) async throws {
        guard (-90...90).contains(to.latitude), (-180...180).contains(to.longitude) else {
            throw EngineError.invalidCoordinates
        }
        try await ensureConnected()
        stopTravelTask()
        stopHeartbeat()
        // Le trajet doit continuer en arrière-plan (app cible ouverte,
        // écran verrouillé) : boucle silencieuse de maintien (v1.11).
        BackgroundKeeper.shared.start()
        state = .travelling(destinationName: to.name, latitude: from.latitude, longitude: from.longitude)
        let speed = max(speedKmh, 0.1)
        let length = from.coordinate.distance(to: to.coordinate)
        travelTask = Task { @MainActor [weak self] in
            guard let self else { return }
            var travelled = 0.0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                travelled += speed * 1000.0 / 3600.0
                if travelled >= length {
                    try? await self.sendSet(name: to.name, latitude: to.latitude, longitude: to.longitude)
                    if !Task.isCancelled {
                        self.state = .activePoint(name: to.name, latitude: to.latitude, longitude: to.longitude, since: Date())
                        self.startHeartbeat()
                    }
                    return
                }
                let fraction = length > 0 ? travelled / length : 0
                let lat = from.latitude + (to.latitude - from.latitude) * fraction
                let lon = from.longitude + (to.longitude - from.longitude) * fraction
                do {
                    try await self.sendSet(name: to.name, latitude: lat, longitude: lon)
                    self.state = .travelling(destinationName: to.name, latitude: lat, longitude: lon)
                } catch {
                    // Coupure en route : on reste sur la dernière position connue,
                    // devenue le nouveau point de départ.
                    self.stopTravelKeepingPosition()
                    return
                }
            }
        }
    }

    /// Arrête le trajet en cours et conserve la position atteinte comme
    /// nouveau point de départ (dernier point créé).
    func stopTravelKeepingPosition() {
        stopTravelTask()
        if case .travelling(let destinationName, let lat, let lon) = state {
            currentName = "Arrêt en route vers \(destinationName)"
            currentLatitude = lat
            currentLongitude = lon
            state = .activePoint(name: currentName, latitude: lat, longitude: lon, since: Date())
            // La position reste simulée : le maintien continue (idempotent).
            BackgroundKeeper.shared.start()
            startHeartbeat()
        }
    }

    // MARK: Retour à la position réelle

    func clear() async throws {
        stopTravelTask()
        stopHeartbeat()
        if let link {
            do {
                try await link.clear()
            } catch {
                throw mapError(error)
            }
        }
        locationOpen = false
        self.link = nil
        state = .idle
        // Retour à la position réelle : plus rien à maintenir en arrière-plan.
        BackgroundKeeper.shared.stop()
    }

    // MARK: - Connexion à l'appareil

    private func ensureConnected() async throws {
        // Adopte un éventuel fichier déposé dans Documents (via l'app Fichiers
        // ou le partage de fichiers iTunes) avant de charger l'existant.
        _ = PairingStore.adoptNow()

        let pairing: Data
        do {
            pairing = try PairingStore.load()
        } catch {
            throw EngineError.pairingMissing
        }

        let deviceLink = link ?? DeviceLink()
        link = deviceLink

        if !deviceLink.hasTunnel {
            var opened = false
            var triedPorts: [UInt16] = []
            if let lastPort { triedPorts.append(lastPort) }
            if !triedPorts.contains(PortResolver.fallbackPort) {
                triedPorts.append(PortResolver.fallbackPort)
            }
            for port in triedPorts {
                do {
                    try await deviceLink.openTunnel(
                        LinkConfig(host: TunnelAddress.peer, port: port, hostname: "virtualoc", pairing: pairing))
                    lastPort = port
                    opened = true
                    break
                } catch {
                    continue
                }
            }
            if !opened {
                let services = await PortResolver().browse(timeout: 4)
                let candidates = PairingPorts.candidates(services).filter { !triedPorts.contains($0) }
                for port in candidates {
                    do {
                        try await deviceLink.openTunnel(
                            LinkConfig(host: TunnelAddress.peer, port: port, hostname: "virtualoc", pairing: pairing))
                        lastPort = port
                        opened = true
                        break
                    } catch {
                        continue
                    }
                }
            }
            guard opened else { throw EngineError.tunnelNotReady }
        }

        if !locationOpen {
            // Montage de l'image développeur si nécessaire. Un échec ici
            // n'empêche pas de tenter l'ouverture du canal ci-dessous.
            do {
                if try await deviceLink.isDDIMounted() == false {
                    let method = DDIMethod.current
                    let directory = try await DDIStore.prepare(method) { _ in }
                    try await deviceLink.mountDDI(from: directory, method: method)
                }
            } catch {
                // Voir ci-dessus : on tente quand même le canal de localisation.
            }
            do {
                try await deviceLink.openLocation()
                locationOpen = true
            } catch {
                throw mapError(error)
            }
        }
    }

    private func sendSet(name: String, latitude: Double, longitude: Double) async throws {
        guard let link else { throw EngineError.tunnelNotReady }
        do {
            try await link.set(latitude: latitude, longitude: longitude)
        } catch {
            throw mapError(error)
        }
        currentName = name
        currentLatitude = latitude
        currentLongitude = longitude
    }

    // MARK: - Maintien de la position (renvoi périodique)

    /// iOS abandonne la position simulée si le canal reste silencieux :
    /// on renvoie la position courante toutes les 30 secondes.
    private func startHeartbeat() {
        stopHeartbeat()
        heartbeatTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                guard let self, !Task.isCancelled, self.locationOpen, let link = self.link else { return }
                try? await link.set(latitude: self.currentLatitude, longitude: self.currentLongitude)
            }
        }
    }

    private func stopHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
    }

    private func stopTravelTask() {
        travelTask?.cancel()
        travelTask = nil
    }

    // MARK: - Traduction des erreurs techniques en français

    private func mapError(_ error: Error) -> EngineError {
        guard let deviceError = error as? DeviceError else { return .tunnelNotReady }
        switch deviceError.kind {
        case .pairingMissing, .pairingInvalid, .pairingLockdown, .pairingRefused:
            return .pairingMissing
        case .tunnel, .localTunnel, .localNetwork, .notConnected, .locationService, .otherVPN:
            return .tunnelNotReady
        case .setLocation, .clearLocation:
            return .simulationFailed(code: deviceError.code ?? -1)
        default:
            return .simulationFailed(code: deviceError.code ?? -1)
        }
    }
}

import Foundation
import Network
import CoreLocation
import Darwin

enum CheckStatus {
    case ok, warning, missing, unknown
}

/// Un point de la checklist d'installation, expliqué en français.
struct SetupItem: Identifiable {
    let id: String
    let title: String
    let detail: String
    let status: CheckStatus
    let helpAnchor: String
}

/// Vérifie en continu les prérequis : Wi-Fi, tunnel local, fichier
/// d'autorisation (pairing), autorisation de localisation.
@MainActor
final class SetupChecker: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isOnWiFi: Bool = false
    @Published private(set) var hasPairingFile: Bool = false
    @Published private(set) var vpnLikelyConnected: Bool = false
    @Published private(set) var locationAuthorization: CLAuthorizationStatus = .notDetermined
    @Published private(set) var lastRealCoordinate: CLLocationCoordinate2D?

    private let pathMonitor = NWPathMonitor()
    private let locationManager = CLLocationManager()

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationAuthorization = locationManager.authorizationStatus

        pathMonitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isOnWiFi = path.availableInterfaces.contains { $0.type == .wifi }
                self.refreshPairingFile()
                self.refreshVPNHint()
            }
        }
        pathMonitor.start(queue: DispatchQueue(label: "virtualoc.reseau"))
        refreshPairingFile()
        refreshVPNHint()
    }

    /// À appeler quand l'utilisateur touche « Ma position ».
    func requestLocation() {
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
        locationManager.requestLocation()
    }

    func refreshPairingFile() {
        // Le cœur (PairingStore) adopte au passage un fichier déposé dans
        // Documents via l'app Fichiers ou le partage de fichiers iTunes.
        _ = PairingStore.adoptNow()
        hasPairingFile = PairingStore.exists
    }

    /// Détecte la présence d'une interface tunnel (utun), signe que
    /// LocalDevVPN est connecté. Ce n'est qu'un indice : la confirmation
    /// définitive se fait dans les Réglages iOS.
    func refreshVPNHint() {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        defer { if let ptr = ifaddr { freeifaddrs(ptr) } }
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return }
        var found = false
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let name = String(cString: ptr.pointee.ifa_name)
            if name.hasPrefix("utun") { found = true; break }
        }
        vpnLikelyConnected = found
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor [weak self] in
            self?.lastRealCoordinate = last.coordinate
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Sans GPS matériel (iPad Wi-Fi seul), un échec ponctuel est normal :
        // la position réelle sera inférée par le Wi-Fi dès que possible.
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in self?.locationAuthorization = status }
    }

    // MARK: - Checklist présentée à l'utilisateur

    var items: [SetupItem] {
        [
            SetupItem(
                id: "wifi",
                title: "Wi-Fi connecté",
                detail: isOnWiFi ? "Réseau Wi-Fi actif : la connexion de départ est possible."
                                  : "Rejoignez un réseau Wi-Fi (un hotspot de téléphone suffit) pour démarrer une simulation.",
                status: isOnWiFi ? .ok : .missing,
                helpAnchor: "wifi"
            ),
            SetupItem(
                id: "vpn",
                title: "LocalDevVPN connecté",
                detail: vpnLikelyConnected ? "Un tunnel local semble actif. Vérifiez « Connecté » dans les Réglages iOS."
                                            : "Ouvrez LocalDevVPN et touchez « Connecter » avant de lancer la simulation.",
                status: vpnLikelyConnected ? .ok : .warning,
                helpAnchor: "vpn"
            ),
            SetupItem(
                id: "pairing",
                title: "Fichier d'autorisation de cet iPad",
                detail: hasPairingFile ? "Fichier présent : l'app peut parler aux services de l'appareil."
                                        : "Manquant : importez le fichier de pairing propre à cet iPad (une seule fois, depuis l'ordinateur).",
                status: hasPairingFile ? .ok : .missing,
                helpAnchor: "pairing"
            ),
            SetupItem(
                id: "localisation",
                title: "Autorisation de localisation",
                detail: locationAuthorization == .authorizedWhenInUse || locationAuthorization == .authorizedAlways
                        ? "Autorisation accordée."
                        : "Accordée pour afficher votre position réelle sur la carte (optionnel pour simuler).",
                status: (locationAuthorization == .authorizedWhenInUse || locationAuthorization == .authorizedAlways) ? .ok : .warning,
                helpAnchor: "autorisation"
            ),
        ]
    }

    /// Conditions minimales pour tenter une simulation avec le moteur réel.
    var isReadyForRealEngine: Bool {
        isOnWiFi && hasPairingFile
    }
}

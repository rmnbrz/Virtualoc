import Foundation
import Network
import CoreLocation
import Darwin

enum CheckStatus: Equatable {
    case ok, warning, missing, unknown
}

/// Un relevé de position réelle reçu de Core Location (v1.17).
/// Identifiant neuf à chaque relevé : l'interface réagit à chaque arrivée
/// (comparaison Equatable garantie, sans dépendre de la conformité de
/// CLLocationCoordinate2D).
struct RealFix: Equatable {
    let id = UUID()
    let latitude: Double
    let longitude: Double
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
    /// Dernier relevé reçu (v1.17), utilisé pour l'ouverture de l'app.
    @Published private(set) var lastRealFix: RealFix?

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

    /// Demande un relevé de position réelle (ouverture de l'app, bouton
    /// « Ma position », retour à la position réelle). Si l'autorisation
    /// n'est pas encore accordée, iOS pose la question « Lorsque l'app est
    /// utilisée » et le relevé suit dès la réponse (v1.17).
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
            guard let self else { return }
            self.lastRealCoordinate = last.coordinate
            self.lastRealFix = RealFix(latitude: last.coordinate.latitude,
                                       longitude: last.coordinate.longitude)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Sans GPS matériel (iPad Wi-Fi seul), un échec ponctuel est normal :
        // la position réelle sera inférée par le Wi-Fi dès que possible.
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.locationAuthorization = status
            // Autorisation accordée à l'instant (premier lancement) : on
            // redemande un relevé, la demande initiale ayant pu échouer
            // avant la réponse de l'utilisateur (v1.17).
            if (status == .authorizedWhenInUse || status == .authorizedAlways) && self.lastRealFix == nil {
                self.locationManager.requestLocation()
            }
        }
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
                detail: authorizationDetail,
                status: authorizationDetailStatus,
                helpAnchor: "autorisation"
            ),
        ]
    }

    /// Texte de la ligne « Autorisation de localisation » de la checklist (v1.18).
    private var authorizationDetail: String {
        switch locationAuthorization {
        case .authorizedAlways:
            return "Autorisation « Toujours » accordée : le maintien en arrière-plan (localisation + audio) est complet."
        case .authorizedWhenInUse:
            return "« Pendant l'utilisation » seulement : passez à « Toujours » dans Réglages > Virtualoc > Position pour que le trajet continue en arrière-plan."
        default:
            return "Accordée pour afficher votre position réelle sur la carte et maintenir le trajet en arrière-plan."
        }
    }

    private var authorizationDetailStatus: CheckStatus {
        switch locationAuthorization {
        case .authorizedAlways: return .ok
        case .authorizedWhenInUse: return .warning
        default: return .warning
        }
    }

    /// Vrai quand toutes les lignes de la checklist sont validées (vertes).
    /// L'interface masque alors la carte d'installation ; elle réapparaît
    /// automatiquement dès qu'un prérequis n'est plus satisfait.
    var allChecksPassed: Bool {
        items.allSatisfy { $0.status == .ok }
    }

    /// Conditions minimales pour tenter une simulation avec le moteur réel.
    var isReadyForRealEngine: Bool {
        isOnWiFi && hasPairingFile
    }
}

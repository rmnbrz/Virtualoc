import Foundation
import CoreLocation

extension CLLocationCoordinate2D {
    /// Distance en mètres vers une autre coordonnée.
    /// Sur `CLLocation`, la méthode s'appelle `distance(from:)` ; elle n'existe
    /// pas sur la coordonnée : cette extension permet d'écrire
    /// `a.coordinate.distance(to: b.coordinate)` dans le reste du code.
    func distance(to other: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }
}

// MARK: - Modèles métier

/// Un lieu nommé (favori, résultat de recherche ou point récent).
struct Place: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var createdAt: Date = Date()

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    func isSamePlace(as other: Place) -> Bool {
        abs(latitude - other.latitude) < 0.00001 && abs(longitude - other.longitude) < 0.00001
    }
}

/// Mode de déplacement, du point de départ vers le prochain point.
/// Pas d'itinéraire multi-points : on enchaîne les points un par un.
enum TravelMode: String, CaseIterable, Identifiable {
    case direct = "Direct"
    case trajet = "Trajet A → B"
    var id: String { rawValue }
}

/// État de la simulation, tel qu'affiché dans le bandeau de statut (éphémère depuis v1.17).
enum SimulationState: Equatable {
    case idle
    case activePoint(name: String, latitude: Double, longitude: Double, since: Date)
    case travelling(destinationName: String, latitude: Double, longitude: Double)

    var isActive: Bool {
        switch self {
        case .idle: return false
        default: return true
        }
    }

    var isTravelling: Bool {
        if case .travelling = self { return true }
        return false
    }

    var statusText: String {
        switch self {
        case .idle:
            return "Aucune position simulée"
        case .activePoint(let name, _, _, let since):
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "fr_FR")
            formatter.dateFormat = "HH:mm"
            return "Position simulée : \(name) (depuis \(formatter.string(from: since)))"
        case .travelling(let destinationName, _, _):
            return "Trajet en cours vers : \(destinationName)"
        }
    }
}

/// Point de départ d'un déplacement : la position réelle si rien n'est
/// simulé, sinon le dernier point simulé (ou la position courante en trajet).
struct DepartureInfo {
    var name: String
    var latitude: Double
    var longitude: Double
    var isReal: Bool
    /// Vrai quand il s'agit du dernier point simulé mémorisé sur l'iPad,
    /// utilisé au lancement tant que la position réelle n'est pas connue (v1.17).
    var isLastKnown: Bool = false

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

func currentDeparture(state: SimulationState,
                      realCoordinate: CLLocationCoordinate2D?,
                      lastPoint: Place? = nil) -> DepartureInfo {
    switch state {
    case .activePoint(let name, let lat, let lon, _):
        return DepartureInfo(name: name, latitude: lat, longitude: lon, isReal: false)
    case .travelling(let destinationName, let lat, let lon):
        return DepartureInfo(name: "En trajet vers \(destinationName)", latitude: lat, longitude: lon, isReal: false)
    case .idle:
        if let real = realCoordinate {
            return DepartureInfo(name: "Position réelle (Wi-Fi)", latitude: real.latitude, longitude: real.longitude, isReal: true)
        }
        if let last = lastPoint {
            return DepartureInfo(name: last.name,
                                 latitude: last.latitude,
                                 longitude: last.longitude,
                                 isReal: false,
                                 isLastKnown: true)
        }
        return DepartureInfo(name: "Position réelle inconnue (Paris par défaut)", latitude: 48.8566, longitude: 2.3522, isReal: true)
    }
}

// MARK: - Saisie des coordonnées à la française

/// Accepte « 48,8566 » (virgule française) comme « 48.8566 ».
enum CoordinateParser {
    static func parse(_ text: String) -> Double? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        return Double(cleaned)
    }

    /// Affichage à la française : virgule décimale.
    static func format(_ value: Double) -> String {
        String(format: "%.6f", value).replacingOccurrences(of: ".", with: ",")
    }
}

// MARK: - État global de l'interface

/// Demande de recentrage de la carte (ouverture de l'app, bouton « Ma position »).
/// Un identifiant neuf à chaque demande : même coordonnée ⇒ nouveau recentrage.
struct FocusRequest: Equatable {
    let id = UUID()
    let latitude: Double
    let longitude: Double
}

/// Fenêtre visible de la carte. Conservée en mémoire pendant que l'app passe
/// en arrière-plan, pour restaurer exactement le centre et le zoom au retour.
/// Elle n'est volontairement pas persistée entre deux lancements complets :
/// une nouvelle ouverture peut ainsi se recaler sur la position réelle/dernier point.
struct MapViewport: Equatable {
    let centerLatitude: Double
    let centerLongitude: Double
    let latitudeDelta: Double
    let longitudeDelta: Double

    var isValid: Bool {
        (-90...90).contains(centerLatitude) &&
        (-180...180).contains(centerLongitude) &&
        latitudeDelta.isFinite && longitudeDelta.isFinite &&
        latitudeDelta > 0 && longitudeDelta > 0
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var mode: TravelMode = .direct

    /// Nom libre de la destination choisie (recherche, favori, épingle…).
    @Published var selectedName: String = "Position choisie"
    /// Champs de saisie de la destination, en texte pour accepter la virgule française.
    /// Toute saisie manuelle vaut choix de l'utilisateur (v1.17).
    @Published var latitudeText: String = "48,8566" {
        didSet {
            if !isSeedingFromPosition && oldValue != latitudeText { destinationChosenByUser = true }
        }
    }
    @Published var longitudeText: String = "2,3522" {
        didSet {
            if !isSeedingFromPosition && oldValue != longitudeText { destinationChosenByUser = true }
        }
    }

    @Published var searchText: String = ""

    /// Vitesse par défaut des trajets A → B, enregistrée dans les paramètres.
    @Published var defaultSpeedKmh: Double {
        didSet { UserDefaults.standard.set(defaultSpeedKmh, forKey: "vitesseParDefautKmh") }
    }

    /// Plafond des déplacements directs : 1 saut par minute maximum.
    let directCooldownSeconds: TimeInterval = 60
    @Published private(set) var lastDirectJumpAt: Date?

    /// Dernier point simulé, mémorisé sur l'iPad (v1.17) : au lancement,
    /// si la position réelle n'est pas encore connue, l'app s'ouvre sur ce
    /// dernier point plutôt que sur une position par défaut.
    @Published private(set) var lastPoint: Place?

    /// Vrai dès que l'utilisateur a choisi lui-même une destination
    /// (épingle, recherche, favori, saisie, « Ma position »). Tant qu'il
    /// est faux, l'ouverture de l'app remplit la sélection avec la
    /// position réelle ou, à défaut, le dernier point mémorisé (v1.17).
    @Published private(set) var destinationChosenByUser = false

    /// Recentrage demandé de la carte (v1.17).
    @Published var focusRequest: FocusRequest?

    /// Dernière fenêtre de carte visible pendant cette session (centre + zoom).
    /// Empêche une réapparition de MapPanelView de réinitialiser la caméra.
    @Published private(set) var mapViewport: MapViewport?

    /// Vrai après un toucher sur « Ma position » : la sélection sera
    /// mise à jour dès que la position réelle arrivera (v1.17).
    @Published var realSelectionPending = false

    private var isSeedingFromPosition = false

    init() {
        let saved = UserDefaults.standard.double(forKey: "vitesseParDefautKmh")
        defaultSpeedKmh = saved > 0 ? saved : 5
        let stamp = UserDefaults.standard.double(forKey: "dernierSautDirect")
        lastDirectJumpAt = stamp > 0 ? Date(timeIntervalSince1970: stamp) : nil
        if let data = UserDefaults.standard.data(forKey: "dernierPointSimule"),
           let place = try? JSONDecoder().decode(Place.self, from: data) {
            lastPoint = place
        }
    }

    /// v1.17 : à l'ouverture, tant que l'utilisateur n'a rien choisi, la
    /// sélection et la carte se placent sur la position réelle ou, à
    /// défaut, sur le dernier point simulé mémorisé.
    func seedOpeningSelection(latitude: Double, longitude: Double, name: String) {
        guard !destinationChosenByUser else { return }
        isSeedingFromPosition = true
        latitudeText = CoordinateParser.format(latitude)
        longitudeText = CoordinateParser.format(longitude)
        selectedName = name
        isSeedingFromPosition = false
        requestFocus(latitude: latitude, longitude: longitude)
    }

    /// Demande un recentrage de la carte sur la coordonnée donnée.
    func requestFocus(latitude: Double, longitude: Double) {
        focusRequest = FocusRequest(latitude: latitude, longitude: longitude)
    }

    /// La carte consomme chaque demande une seule fois : une ancienne demande
    /// ne doit jamais recentrer la carte si sa vue réapparaît après un retour
    /// depuis une autre application.
    func consumeFocusRequest(_ request: FocusRequest) {
        guard focusRequest?.id == request.id else { return }
        focusRequest = nil
    }

    /// Enregistre le cadrage utilisé par MapKit (appelé à la fin d'un
    /// déplacement/zoom et lors d'un recentrage programmatique).
    func rememberMapViewport(centerLatitude: Double,
                             centerLongitude: Double,
                             latitudeDelta: Double,
                             longitudeDelta: Double) {
        let viewport = MapViewport(centerLatitude: centerLatitude,
                                   centerLongitude: centerLongitude,
                                   latitudeDelta: latitudeDelta,
                                   longitudeDelta: longitudeDelta)
        guard viewport.isValid else { return }
        mapViewport = viewport
    }

    /// Mémorise le dernier point simulé (arrivée d'un saut direct, position
    /// courante à l'arrêt d'un trajet, position intermédiaire en trajet).
    func rememberLastPoint(name: String, latitude: Double, longitude: Double) {
        let place = Place(name: name, latitude: latitude, longitude: longitude)
        lastPoint = place
        if let data = try? JSONEncoder().encode(place) {
            UserDefaults.standard.set(data, forKey: "dernierPointSimule")
        }
    }

    /// Oublie le dernier point mémorisé (retour explicite à la position réelle).
    func forgetLastPoint() {
        lastPoint = nil
        UserDefaults.standard.removeObject(forKey: "dernierPointSimule")
    }

    var selectedLatitude: Double? { CoordinateParser.parse(latitudeText) }
    var selectedLongitude: Double? { CoordinateParser.parse(longitudeText) }

    var selectedCoordinate: CLLocationCoordinate2D? {
        guard let lat = selectedLatitude, let lon = selectedLongitude else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    var destinationIsValid: Bool {
        guard let lat = selectedLatitude, let lon = selectedLongitude else { return false }
        return (-90...90).contains(lat) && (-180...180).contains(lon)
    }

    /// Temps restant avant le prochain saut direct autorisé (plafond 1/minute).
    func directCooldownRemaining(at now: Date = Date()) -> TimeInterval {
        guard let last = lastDirectJumpAt else { return 0 }
        return max(0, directCooldownSeconds - now.timeIntervalSince(last))
    }

    func recordDirectJump(at now: Date = Date()) {
        lastDirectJumpAt = now
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: "dernierSautDirect")
    }

    func setCoordinate(latitude: Double, longitude: Double, name: String? = nil) {
        destinationChosenByUser = true
        isSeedingFromPosition = true
        latitudeText = CoordinateParser.format(latitude)
        longitudeText = CoordinateParser.format(longitude)
        isSeedingFromPosition = false
        if let name, !name.isEmpty { selectedName = name }
    }

    func setPlace(_ place: Place) {
        setCoordinate(latitude: place.latitude, longitude: place.longitude, name: place.name)
    }
}

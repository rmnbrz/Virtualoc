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

/// État de la simulation, tel qu'affiché dans le bandeau permanent.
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

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

func currentDeparture(state: SimulationState, realCoordinate: CLLocationCoordinate2D?) -> DepartureInfo {
    switch state {
    case .activePoint(let name, let lat, let lon, _):
        return DepartureInfo(name: name, latitude: lat, longitude: lon, isReal: false)
    case .travelling(let destinationName, let lat, let lon):
        return DepartureInfo(name: "En trajet vers \(destinationName)", latitude: lat, longitude: lon, isReal: false)
    case .idle:
        if let real = realCoordinate {
            return DepartureInfo(name: "Position réelle (Wi-Fi)", latitude: real.latitude, longitude: real.longitude, isReal: true)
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

@MainActor
final class AppState: ObservableObject {
    @Published var mode: TravelMode = .direct

    /// Nom libre de la destination choisie (recherche, favori, épingle…).
    @Published var selectedName: String = "Position choisie"
    /// Champs de saisie de la destination, en texte pour accepter la virgule française.
    @Published var latitudeText: String = "48,8566"
    @Published var longitudeText: String = "2,3522"

    @Published var searchText: String = ""

    /// Vitesse par défaut des trajets A → B, enregistrée dans les paramètres.
    @Published var defaultSpeedKmh: Double {
        didSet { UserDefaults.standard.set(defaultSpeedKmh, forKey: "vitesseParDefautKmh") }
    }

    /// Plafond des déplacements directs : 1 saut par minute maximum.
    let directCooldownSeconds: TimeInterval = 60
    @Published private(set) var lastDirectJumpAt: Date?

    init() {
        let saved = UserDefaults.standard.double(forKey: "vitesseParDefautKmh")
        defaultSpeedKmh = saved > 0 ? saved : 5
        let stamp = UserDefaults.standard.double(forKey: "dernierSautDirect")
        lastDirectJumpAt = stamp > 0 ? Date(timeIntervalSince1970: stamp) : nil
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
        latitudeText = CoordinateParser.format(latitude)
        longitudeText = CoordinateParser.format(longitude)
        if let name, !name.isEmpty { selectedName = name }
    }

    func setPlace(_ place: Place) {
        setCoordinate(latitude: place.latitude, longitude: place.longitude, name: place.name)
    }
}

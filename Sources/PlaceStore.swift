import Foundation

/// Favoris et lieux récents, stockés localement en JSON (quelques Ko).
/// Aucun compte, aucun serveur : tout reste sur l'iPad.
@MainActor
final class PlaceStore: ObservableObject {
    @Published private(set) var favorites: [Place] = []
    @Published private(set) var recents: [Place] = []

    private let favoritesURL: URL
    private let recentsURL: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        favoritesURL = documents.appendingPathComponent("favoris.json")
        recentsURL = documents.appendingPathComponent("recents.json")
        load()
    }

    // MARK: - Favoris

    func addFavorite(name: String, latitude: Double, longitude: Double) {
        let place = Place(name: name, latitude: latitude, longitude: longitude)
        guard !favorites.contains(where: { $0.isSamePlace(as: place) }) else { return }
        favorites.append(place)
        save(favorites, to: favoritesURL)
    }

    func removeFavorite(at offsets: IndexSet) {
        favorites.remove(atOffsets: offsets)
        save(favorites, to: favoritesURL)
    }

    func removeFavorite(id: UUID) {
        let previousCount = favorites.count
        favorites.removeAll { $0.id == id }
        guard favorites.count != previousCount else { return }
        save(favorites, to: favoritesURL)
    }

    func isFavorite(latitude: Double, longitude: Double) -> Bool {
        let probe = Place(name: "", latitude: latitude, longitude: longitude)
        return favorites.contains(where: { $0.isSamePlace(as: probe) })
    }

    // MARK: - Récents

    func recordRecent(name: String, latitude: Double, longitude: Double) {
        let place = Place(name: name, latitude: latitude, longitude: longitude)
        recents.removeAll(where: { $0.isSamePlace(as: place) })
        recents.insert(place, at: 0)
        recents = Array(recents.prefix(10))
        save(recents, to: recentsURL)
    }

    // MARK: - Persistance

    private func load() {
        favorites = loadPlaces(from: favoritesURL)
        recents = loadPlaces(from: recentsURL)
    }

    private func loadPlaces(from url: URL) -> [Place] {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Place].self, from: data) else { return [] }
        return decoded
    }

    private func save(_ places: [Place], to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(places) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

import SwiftUI

/// Virtualoc — simulation de position, pensée pour iPad.
///
/// Le moteur réel (`CoreEngineAdapter`, cœur LocSim sous MIT) est branché
/// par défaut dans `ContentView`. `MockSimulationEngine` reste disponible
/// dans `SimulationEngine.swift` pour les aperçus et les tests d'interface
/// dans le simulateur.
@main
struct VirtualocApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

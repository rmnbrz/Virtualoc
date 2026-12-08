import AVFoundation
import CoreLocation
import Foundation

/// Maintien de l'app en vie en arrière-plan pendant une simulation.
///
/// Problème : sans maintien, iOS suspend l'app dès qu'elle passe en
/// arrière-plan (l'utilisateur ouvre l'application cible, ou verrouille
/// l'écran) : la boucle de trajet et le heartbeat se figent et la
/// position simulée ne bouge plus, bien que l'état reste « en trajet ».
///
/// Double mécanisme (v1.12), démarré par le moteur réel dès qu'une
/// position est posée, arrêté au retour à la position réelle :
/// 1. **Audio silencieux en boucle** (famille StikDebug) : lecture d'un
///    WAV quasi nul (`Resources/silent.wav`, volume 0 — inaudible) via
///    une session `.playback`. Repli sur des données WAV générées en
///    mémoire si le fichier bundle est introuvable.
/// 2. **Localisation en arrière-plan** : mises à jour `CLLocationManager`
///    avec `allowsBackgroundLocationUpdates` — le mécanisme fiable
///    qu'iOS réserve aux apps de navigation. Nécessite l'autorisation
///    « Toujours », demandée AU LANCEMENT de l'app
///    (`requestAuthorizationIfNeeded`, v1.14) — jamais pendant un
///    trajet : la demande couplée à l'activation au moment du trajet
///    provoquait un crash juste après la réponse au prompt système
///    (v1.12/v1.13). Précision réduite (3 km) : seules les mises à
///    jour comptent, pas les valeurs.
///
/// `detailText` est affiché dans le bandeau de statut de l'app pour que
/// l'utilisateur voie quel maintien est réellement actif.
@MainActor
final class BackgroundKeeper: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = BackgroundKeeper()

    @Published private(set) var isRunning = false
    @Published private(set) var detailText = "Arrière-plan : inactif"

    private var player: AVAudioPlayer?
    private var interruptionObserver: NSObjectProtocol?
    private var audioStarted = false
    private var locationStarted = false
    private let locationManager = CLLocationManager()

    override init() {
        super.init()
    }

    // MARK: - Démarrage / arrêt

    /// Démarre les deux mécanismes de maintien (idempotent).
    func start() {
        if !audioStarted {
            audioStarted = startSilentAudio()
        }
        if !locationStarted {
            startLocationUpdates()
        }
        updateStatus()
    }

    /// Arrête les deux mécanismes (idempotent).
    func stop() {
        if locationStarted {
            locationManager.stopUpdatingLocation()
            locationManager.allowsBackgroundLocationUpdates = false
            locationStarted = false
        }
        player?.stop()
        player = nil
        audioStarted = false
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
            self.interruptionObserver = nil
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        updateStatus()
    }

    /// Demande l'autorisation de localisation — appelée AU LANCEMENT
    /// uniquement (v1.14), jamais depuis un bouton de trajet.
    /// - Pas encore déterminé : on demande « Toujours » ; iOS présente
    ///   alors d'abord le prompt « Pendant l'utilisation » (limitation
    ///   système : pas de prompt « Toujours » direct en premier).
    /// - Déjà « Pendant l'utilisation » : montée en « Toujours » —
    ///   le prompt « Toujours autoriser » apparaît au lancement,
    ///   avant tout trajet.
    /// - Déjà « Toujours » (ou refusée) : rien à faire.
    func requestAuthorizationIfNeeded() {
        switch locationManager.authorizationStatus {
        case .notDetermined, .authorizedWhenInUse:
            locationManager.requestAlwaysAuthorization()
        default:
            break
        }
        updateStatus()
    }

    // MARK: - Audio silencieux

    private func startSilentAudio() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            let audioPlayer: AVAudioPlayer
            if let url = Bundle.main.url(forResource: "silent", withExtension: "wav") {
                audioPlayer = try AVAudioPlayer(contentsOf: url)
            } else {
                audioPlayer = try AVAudioPlayer(data: Self.silentWAVData())
            }
            audioPlayer.numberOfLoops = -1 // boucle infinie
            audioPlayer.volume = 0 // sortie muette : seul le maintien compte
            audioPlayer.prepareToPlay()
            player = audioPlayer
            let playing = audioPlayer.play()
            if playing {
                observeInterruptions(session: session)
            }
            return playing
        } catch {
            // Sans audio, le maintien localisation (si « Toujours ») peut
            // encore suffire ; au premier plan tout fonctionne toujours.
            player = nil
            return false
        }
    }

    /// Reprend la boucle après une interruption système (appel, alarme…)
    /// si iOS indique qu'il faut la reprendre.
    private func observeInterruptions(session: AVAudioSession) {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: .main
        ) { [weak self] notification in
            let type = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
            let options = (notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue ?? 0
            Task { @MainActor [weak self] in
                guard let self, self.audioStarted, let player = self.player else { return }
                let ended = AVAudioSession.InterruptionType.ended.rawValue
                let shouldResume = AVAudioSession.InterruptionOptions.shouldResume.rawValue
                if type == ended, (options & shouldResume) != 0 {
                    player.play()
                }
            }
        }
    }

    // MARK: - Localisation en arrière-plan

    private func startLocationUpdates() {
        locationManager.delegate = self
        // Précision grossière volontaire : on veut des mises à jour
        // régulières pour rester éveillé, pas la position réelle
        // (la position simulée part par le tunnel, pas par CoreLocation).
        locationManager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        locationManager.distanceFilter = 500
        // v1.14 — ANTI-CRASH (le crash survenait APRÈS la réponse au
        // prompt « Toujours », pendant le trajet) :
        // - on ne demande JAMAIS d'autorisation depuis le trajet :
        //   la demande se fait au lancement (requestAuthorizationIfNeeded) ;
        // - on n'active allowsBackgroundLocationUpdates QUE si
        //   « Toujours » est déjà accordée à cet instant (statut stable),
        //   jamais dans le callback d'autorisation.
        // Sans « Toujours », le trajet démarre quand même (audio seul,
        // + GPS au premier plan si « Pendant l'utilisation ») ; l'arrière-
        // plan localisation s'activera au trajet suivant, une fois
        // l'autorisation accordée au lancement.
        switch locationManager.authorizationStatus {
        case .authorizedAlways:
            locationManager.allowsBackgroundLocationUpdates = true
            locationManager.startUpdatingLocation()
            locationStarted = true
        case .authorizedWhenInUse:
            locationManager.allowsBackgroundLocationUpdates = false
            locationManager.startUpdatingLocation()
            locationStarted = true
        default:
            locationManager.allowsBackgroundLocationUpdates = false
            locationStarted = false
        }
        updateStatus()
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Les valeurs réelles n'intéressent pas le maintien : rien à faire.
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Échec ponctuel (pas de signal, Wi-Fi seul…) : sans conséquence.
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        // v1.14 : rafraîchir le bandeau seulement. SURTOUT PAS
        // d'activation de l'arrière-plan ici : c'est dans ce callback,
        // juste après la réponse au prompt système, que le crash
        // v1.13 survenait. L'activation n'a lieu qu'au prochain
        // démarrage de trajet (startLocationUpdates), statut stable.
        Task { @MainActor [weak self] in
            self?.updateStatus()
        }
    }

    // MARK: - État publié

    private func updateStatus() {
        let always = locationManager.authorizationStatus == .authorizedAlways
        if audioStarted, locationStarted, always {
            detailText = "Arrière-plan : actif (audio + localisation)"
        } else if audioStarted, !always {
            detailText = "Arrière-plan : actif (audio) — « Toujours » demandé au lancement"
        } else if audioStarted {
            detailText = "Arrière-plan : actif (audio)"
        } else if locationStarted, always {
            detailText = "Arrière-plan : actif (localisation)"
        } else {
            detailText = "Arrière-plan : inactif"
        }
        isRunning = audioStarted || (locationStarted && always)
    }

    // MARK: - Repli : WAV généré en mémoire

    /// WAV PCM mono 8 kHz d'une seconde au signal quasi nul (motif
    /// 0, +1, 0, −1 : amplitude 1/32768, inaudible), utilisé seulement
    /// si `silent.wav` est introuvable dans le bundle.
    private static func silentWAVData() -> Data {
        let sampleRate: UInt32 = 8000
        let frames = Int(sampleRate)
        let dataSize = UInt32(frames * 2)
        var data = Data()
        func appendString(_ string: String) {
            data.append(string.data(using: .ascii)!)
        }
        func appendLE32(_ value: UInt32) {
            var little = value.littleEndian
            data.append(Data(bytes: &little, count: 4))
        }
        func appendLE16(_ value: UInt16) {
            var little = value.littleEndian
            data.append(Data(bytes: &little, count: 2))
        }
        appendString("RIFF")
        appendLE32(36 + dataSize)
        appendString("WAVE")
        appendString("fmt ")
        appendLE32(16)
        appendLE16(1) // PCM
        appendLE16(1) // mono
        appendLE32(sampleRate)
        appendLE32(sampleRate * 2)
        appendLE16(2)
        appendLE16(16)
        appendString("data")
        appendLE32(dataSize)
        for index in 0..<frames {
            let sample: Int16
            switch index % 4 {
            case 1: sample = 1
            case 3: sample = -1
            default: sample = 0
            }
            appendLE16(UInt16(bitPattern: sample))
        }
        return data
    }
}

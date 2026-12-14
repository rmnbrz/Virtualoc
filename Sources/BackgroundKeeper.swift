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
/// Double mécanisme (v1.18) :
/// 1. **Audio silencieux en boucle** : lecture de `Resources/silent.wav`
///    (signal quasi nul, inaudible) via une session `.playback` +
///    `.mixWithOthers` (le son de l'app cible n'interrompt pas la boucle).
///    Repli sur des données WAV générées en mémoire si le fichier est
///    introuvable.
/// 2. **Localisation en arrière-plan** : mises à jour `CLLocationManager`
///    avec `allowsBackgroundLocationUpdates` — le mécanisme fiable
///    qu'iOS réserve aux apps de navigation. Précision grossière (3 km) :
///    seules les mises à jour comptent (garder l'app éveillée), pas les
///    valeurs. Nécessite l'autorisation « Toujours ».
///
/// HISTORIQUE ET CAUSE RACINE (v1.18) : les crashes v1.12–v1.14 et
/// l'inefficacité totale du maintien (audio comme localisation) venaient
/// d'un Info.plist EMBARQUÉ VIDE dans l'IPA : le bloc `info:` de
/// project.yml faisait régénérer par XcodeGen un plist minimal qui
/// écrasait `Sources/Info.plist` en CI. Résultat : aucun UIBackgroundModes
/// (⇒ `allowsBackgroundLocationUpdates = true` = exception fatale ;
/// ⇒ l'audio ne maintenait rien, iOS suspendait l'app). Corrigé en v1.18
/// côté project.yml + vérification automatique en CI. Par sécurité, le
/// drapeau d'arrière-plan n'est posé que si le plist du bundle contient
/// bien le mode `location` (`supportsBackgroundLocation`).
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
    private var routeChangeObserver: NSObjectProtocol?
    private var audioStarted = false
    private var locationStarted = false
    private var backgroundLocationActive = false
    private var alwaysRequested = false
    // Vrai une fois la demande « Toujours » autorisée par le lancement
    // (requestAlwaysIfNeeded) : le prompt ne part jamais tout seul au
    // simple chargement de l'objet (l'écran de chargement serait recouvert).
    private var allowAlwaysPrompt = false
    private let locationManager = CLLocationManager()

    override init() {
        super.init()
        locationManager.delegate = self
        // Précision grossière volontaire : on veut des mises à jour
        // régulières pour rester éveillé, pas la position réelle
        // (la position simulée part par le tunnel, pas par CoreLocation).
        locationManager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        locationManager.pausesLocationUpdatesAutomatically = false
    }

    /// Vrai si l'Info.plist RÉELLEMENT embarqué dans l'app déclare le mode
    /// d'arrière-plan `location`. Poser `allowsBackgroundLocationUpdates`
    /// sans ce mode provoque une exception fatale — on ne le fait jamais.
    private var supportsBackgroundLocation: Bool {
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String]
        return modes?.contains("location") == true
    }

    // MARK: - Démarrage / arrêt

    /// Démarre les deux maintiens (idempotent). Appelé par le moteur réel
    /// dès qu'une position est posée, arrêté au retour à la position réelle.
    func start() {
        if !audioStarted {
            audioStarted = startSilentAudio()
        }
        if !locationStarted {
            startLocationUpdates()
        }
        updateStatus()
    }

    /// Arrête les deux maintiens (idempotent).
    func stop() {
        if locationStarted {
            locationManager.stopUpdatingLocation()
            if backgroundLocationActive {
                locationManager.allowsBackgroundLocationUpdates = false
                backgroundLocationActive = false
            }
            locationStarted = false
        }
        player?.stop()
        player = nil
        audioStarted = false
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
            self.interruptionObserver = nil
        }
        if let routeChangeObserver {
            NotificationCenter.default.removeObserver(routeChangeObserver)
            self.routeChangeObserver = nil
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        updateStatus()
    }

    // MARK: - Autorisation « Toujours »

    /// À appeler AU LANCEMENT (après l'écran de chargement), jamais depuis
    /// un bouton de trajet : si l'autorisation est « Pendant
    /// l'utilisation », demande la montée en « Toujours ». Si elle n'est
    /// pas encore décidée, la demande suivra la réponse au premier prompt
    /// « Pendant l'utilisation » (déclenché par SetupChecker).
    func requestAlwaysIfNeeded() {
        allowAlwaysPrompt = true
        if locationManager.authorizationStatus == .authorizedWhenInUse {
            requestAlways()
        }
        updateStatus()
    }

    private func requestAlways() {
        guard !alwaysRequested else { return }
        alwaysRequested = true
        locationManager.requestAlwaysAuthorization()
    }

    // MARK: - Audio silencieux

    private func startSilentAudio() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            // .mixWithOthers : si l'app cible émet du son (navigation,
            // jeu…), elle ne doit pas interrompre notre boucle — une
            // boucle en pause = app suspendue = point figé.
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let audioPlayer: AVAudioPlayer
            if let url = Bundle.main.url(forResource: "silent", withExtension: "wav") {
                audioPlayer = try AVAudioPlayer(contentsOf: url)
            } else {
                audioPlayer = try AVAudioPlayer(data: Self.silentWAVData())
            }
            audioPlayer.numberOfLoops = -1 // boucle infinie
            // Volume 1.0 sur un signal quasi nul (±1/32768) : inaudible,
            // mais une lecture réellement active aux yeux d'iOS (un volume
            // à 0.0 pourrait être traité comme « rien ne joue »).
            audioPlayer.volume = 1.0
            audioPlayer.prepareToPlay()
            player = audioPlayer
            let playing = audioPlayer.play()
            if playing {
                observeInterruptions(session: session)
                observeRouteChanges(session: session)
            }
            return playing
        } catch {
            // Sans audio, la localisation d'arrière-plan (si « Toujours »)
            // peut encore suffire ; au premier plan tout fonctionne toujours.
            player = nil
            return false
        }
    }

    /// Reprend la boucle après une interruption système (appel, alarme,
    /// audio d'une autre app…) : reprise SYSTÉMATIQUE à la fin de
    /// l'interruption — une boucle restée en pause laisserait iOS
    /// suspendre l'app (trajet figé en arrière-plan).
    private func observeInterruptions(session: AVAudioSession) {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: .main
        ) { [weak self] notification in
            let type = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
            Task { @MainActor [weak self] in
                guard let self, self.audioStarted, let player = self.player else { return }
                if type == AVAudioSession.InterruptionType.ended.rawValue, !player.isPlaying {
                    player.play()
                }
            }
        }
    }

    /// Reprend aussi la boucle sur changement de route audio (casque
    /// branché/débranché, sortie par défaut…), qui peut mettre la
    /// lecture en pause silencieusement.
    private func observeRouteChanges(session: AVAudioSession) {
        routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: session,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.audioStarted, let player = self.player else { return }
                if !player.isPlaying {
                    player.play()
                }
            }
        }
    }

    // MARK: - Localisation en arrière-plan

    private func startLocationUpdates() {
        switch locationManager.authorizationStatus {
        case .authorizedAlways:
            if supportsBackgroundLocation {
                locationManager.allowsBackgroundLocationUpdates = true
                locationManager.showsBackgroundLocationIndicator = true
                backgroundLocationActive = true
            }
            locationManager.startUpdatingLocation()
            locationStarted = true
        case .authorizedWhenInUse:
            // Premier plan seulement tant que « Toujours » n'est pas
            // accordée. AUCUNE demande de prompt ici (au moment d'un
            // déplacement) : la montée en « Toujours » se fait au
            // lancement via requestAlwaysIfNeeded().
            locationManager.allowsBackgroundLocationUpdates = false
            locationManager.startUpdatingLocation()
            locationStarted = true
        default:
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
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch status {
            case .authorizedWhenInUse:
                // L'utilisateur vient d'accorder « Pendant l'utilisation »
                // (premier lancement) : on enchaîne sur « Toujours »
                // uniquement si le lancement l'a autorisé — jamais depuis
                // le simple chargement de l'objet (écran de chargement).
                if self.allowAlwaysPrompt {
                    self.requestAlways()
                }
            case .authorizedAlways:
                // « Toujours » accordée alors qu'un maintien est déjà
                // en cours : on active l'arrière-plan sans attendre le
                // prochain démarrage.
                if self.locationStarted, self.supportsBackgroundLocation, !self.backgroundLocationActive {
                    self.locationManager.allowsBackgroundLocationUpdates = true
                    self.locationManager.showsBackgroundLocationIndicator = true
                    self.backgroundLocationActive = true
                }
            default:
                break
            }
            self.updateStatus()
        }
    }

    // MARK: - État publié

    private func updateStatus() {
        let always = locationManager.authorizationStatus == .authorizedAlways
        if audioStarted, backgroundLocationActive {
            detailText = "Arrière-plan : actif (audio + localisation)"
        } else if backgroundLocationActive {
            detailText = "Arrière-plan : actif (localisation)"
        } else if audioStarted, always {
            detailText = "Arrière-plan : actif (audio silencieux)"
        } else if audioStarted {
            detailText = "Arrière-plan : actif (audio seul) — autorisez « Toujours » pour la localisation"
        } else {
            detailText = "Arrière-plan : inactif"
        }
        isRunning = audioStarted || backgroundLocationActive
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

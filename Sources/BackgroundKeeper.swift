import AVFoundation
import Foundation

/// Maintien de l'app en vie en arrière-plan pendant une simulation.
///
/// Problème : sans maintien, iOS suspend l'app dès qu'elle passe en
/// arrière-plan (l'utilisateur ouvre l'application cible, ou verrouille
/// l'écran) : la boucle de trajet et le heartbeat se figent et la
/// position simulée ne bouge plus, bien que l'état reste « en trajet ».
///
/// Mécanisme (v1.15) : **audio silencieux en boucle** (famille
/// StikDebug) — lecture d'un WAV quasi nul (`Resources/silent.wav`,
/// volume 0 — inaudible) via une session `.playback`. Repli sur des
/// données WAV générées en mémoire si le fichier bundle est introuvable.
///
/// Historique : la v1.12 avait ajouté des mises à jour de localisation
/// en arrière-plan (`CLLocationManager`) en plus de l'audio. Ce
/// mécanisme a provoqué un crash à chaque déplacement (Direct comme
/// Trajet) sur l'iPad de test, dans ses versions v1.12, v1.13 et
/// v1.14 — malgré deux correctifs successifs. Il a donc été RETIRÉ
/// en v1.15 : seul l'audio (qui n'a jamais crashé, v1.11) subsiste,
/// et l'app ne demande plus aucune autorisation de localisation.
///
/// Durcissement v1.16 : l'audio seul laissait le point figé après un
/// changement d'app (v1.11/v1.15). Causes probables : la boucle
/// silencieuse était interrompue par l'audio de l'app cible, ou restait
/// en pause faute d'option `shouldResume` — et une app qui ne joue plus
/// rien se fait suspendre par iOS. D'où : session `.mixWithOthers`
/// (l'audio d'une autre app n'interrompt plus notre boucle) et reprise
/// systématique de la lecture après toute interruption ou tout
/// changement de route audio.
///
/// `detailText` est affiché dans le bandeau de statut de l'app pour que
/// l'utilisateur voie si le maintien est réellement actif.
@MainActor
final class BackgroundKeeper: NSObject, ObservableObject {
    static let shared = BackgroundKeeper()

    @Published private(set) var isRunning = false
    @Published private(set) var detailText = "Arrière-plan : inactif"

    private var player: AVAudioPlayer?
    private var interruptionObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?
    private var audioStarted = false

    override init() {
        super.init()
    }

    // MARK: - Démarrage / arrêt

    /// Démarre le maintien audio (idempotent).
    func start() {
        if !audioStarted {
            audioStarted = startSilentAudio()
        }
        updateStatus()
    }

    /// Arrête le maintien audio (idempotent).
    func stop() {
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

    // MARK: - Audio silencieux

    private func startSilentAudio() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            // .mixWithOthers (v1.16) : si l'app cible émet du son
            // (navigation, jeu…), elle ne doit pas interrompre notre
            // boucle — une boucle en pause = app suspendue = point figé.
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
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
                observeRouteChanges(session: session)
            }
            return playing
        } catch {
            // Sans audio, pas de maintien en arrière-plan : le bandeau
            // l'indiquera (« inactif ») et tout fonctionne toujours au
            // premier plan.
            player = nil
            return false
        }
    }

    /// Reprend la boucle après une interruption système (appel, alarme,
    /// audio d'une autre app…). v1.16 : reprise SYSTÉMATIQUE à la fin de
    /// l'interruption — avant, on ne reprenait que si `shouldResume` était
    /// présent, et une boucle restée en pause laissait iOS suspendre
    /// l'app (trajet figé en arrière-plan).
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

    // MARK: - État publié

    private func updateStatus() {
        detailText = audioStarted
            ? "Arrière-plan : actif (audio silencieux)"
            : "Arrière-plan : inactif"
        isRunning = audioStarted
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

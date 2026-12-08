import AVFoundation
import Foundation

/// Maintien de l'app en vie en arrière-plan pendant une simulation.
///
/// Problème corrigé (v1.11) : l'Info.plist déclare les modes arrière-plan
/// `audio` et `location`, mais sans lecture audio effective, iOS suspend
/// l'app dès qu'elle passe en arrière-plan (l'utilisateur ouvre alors
/// l'application cible) : la boucle de trajet et le heartbeat de maintien
/// se figent, et la position simulée finit par retomber.
///
/// Solution, classique dans la famille StikDebug : jouer en boucle un
/// son quasi nul (amplitude 1/32768, volume du lecteur à 0 — inaudible)
/// via une session AVAudioSession `.playback`. L'app reste ainsi active
/// en arrière-plan tant que la simulation est en cours, et l'indicateur
/// audio d'iOS signale d'ailleurs sa présence.
///
/// Le lecteur n'est démarré que lorsque le moteur réel a connecté et
/// posé une position (`CoreEngineAdapter`), et arrêté au retour à la
/// position réelle. Échec éventuel (session audio indisponible) : on
/// continue sans maintien, au premier plan l'app fonctionne toujours.
@MainActor
final class BackgroundKeeper {
    static let shared = BackgroundKeeper()

    private var player: AVAudioPlayer?
    private var interruptionObserver: NSObjectProtocol?
    private(set) var isRunning = false

    private init() {}

    /// Démarre la boucle silencieuse (idempotent).
    func start() {
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            let audioPlayer = try AVAudioPlayer(data: Self.silentWAVData())
            audioPlayer.numberOfLoops = -1 // boucle infinie
            audioPlayer.volume = 0 // sortie muette : seul le maintien compte
            audioPlayer.prepareToPlay()
            player = audioPlayer
            isRunning = audioPlayer.play()
            observeInterruptions(session: session)
        } catch {
            // Sans audio, pas de maintien arrière-plan : la simulation
            // reste fonctionnelle au premier plan.
            player = nil
            isRunning = false
        }
    }

    /// Arrête la boucle et libère la session audio (idempotent).
    func stop() {
        guard isRunning || player != nil else { return }
        player?.stop()
        player = nil
        isRunning = false
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
            self.interruptionObserver = nil
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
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
                guard let self, self.isRunning, let player = self.player else { return }
                let ended = AVAudioSession.InterruptionType.ended.rawValue
                let shouldResume = AVAudioSession.InterruptionOptions.shouldResume.rawValue
                if type == ended, (options & shouldResume) != 0 {
                    player.play()
                }
            }
        }
    }

    /// Fabrique en mémoire un WAV PCM mono 8 kHz d'une seconde, au signal
    /// quasi nul (motif 0, +1, 0, −1 : amplitude 1/32768, inaudible, et de
    /// toute façon le volume du lecteur est à 0). Aucun fichier ressource
    /// à embarquer dans le bundle.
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
        appendLE32(16) // taille du bloc fmt
        appendLE16(1) // format PCM
        appendLE16(1) // mono
        appendLE32(sampleRate)
        appendLE32(sampleRate * 2) // débit octets (mono 16 bits)
        appendLE16(2) // taille d'un échantillon
        appendLE16(16) // bits par échantillon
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

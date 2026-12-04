import AVFoundation

/// Plays only the original, locally synthesized piano recording bundled with this app.
@MainActor final class MusicPlayer: NSObject {
    private var player: AVAudioPlayer?
    private var effects: [String: AVAudioPlayer] = [:]
    private var effectsAllowed = true
    private var wanted = false
    private var interrupted = false
    private var sessionActive = false
    var onError: (() -> Void)?

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(interruption), name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(mediaReset), name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
    }
    deinit { NotificationCenter.default.removeObserver(self) }

    func setPlaying(_ value: Bool) {
        wanted = value
        reconcile()
    }
    func setEffectsActive(_ value: Bool) {
        effectsAllowed = value
        if !value { effects.values.forEach { $0.stop() } }
    }
    func playEffect(_ name: String, volume: Float) {
        guard effectsAllowed && !interrupted, activateSession() else { return }
        // Configuring the session is slow; it happens once, not on every wall contact.
        if effects[name] == nil {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) else { return }
            player.prepareToPlay()
            effects[name] = player
        }
        guard let player = effects[name] else { return }
        player.currentTime = 0
        player.volume = volume
        player.play()
    }
    /// Respect the device silent switch and coexist with other audio.
    private func activateSession() -> Bool {
        guard !sessionActive else { return true }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default)
            try session.setActive(true)
            sessionActive = true
        } catch { /* An unavailable audio route must not interrupt play. */ }
        return sessionActive
    }
    private func reconcile() {
        guard wanted && !interrupted else { player?.pause(); return }
        guard activateSession() else { onError?(); return }
        do {
            if player == nil {
                guard let url = Bundle.main.url(forResource: "BubbleSteps", withExtension: "wav") else {
                    onError?(); return
                }
                player = try AVAudioPlayer(contentsOf: url)
                player?.numberOfLoops = -1
                player?.volume = 0.38
                player?.prepareToPlay()
            }
            if player?.isPlaying == false, player?.play() != true { onError?() }
        } catch { onError?() }
    }
    @objc private func interruption(_ notification: Notification) {
        let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        Task { @MainActor [weak self] in
            guard let self else { return }
            if type == AVAudioSession.InterruptionType.began.rawValue {
                self.interrupted = true; self.sessionActive = false; self.player?.pause(); self.effects.values.forEach { $0.stop() }
            } else {
                self.interrupted = false
                if !AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) { self.wanted = false }
                self.reconcile()
            }
        }
    }
    @objc private func routeChanged(_ notification: Notification) {
        guard notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        Task { @MainActor [weak self] in self?.setPlaying(false); self?.effects.values.forEach { $0.stop() } }
    }
    @objc private func mediaReset(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.player = nil; self?.effects = [:]; self?.sessionActive = false; self?.reconcile() }
    }
}

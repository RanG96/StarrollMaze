import SwiftUI
import CoreMotion
import UIKit

/// The running clock is isolated so its ticks redraw only the timer, not the whole screen.
@MainActor final class GameClock: ObservableObject {
    @Published var elapsed: TimeInterval = 0
}

@MainActor final class GameModel: ObservableObject {
    @Published private(set) var level = MazeLevel.all[0]
    let clockModel = GameClock()
    var elapsed: TimeInterval {
        get { clockModel.elapsed }
        set { clockModel.elapsed = newValue }
    }
    @Published private(set) var impacts = 0
    @Published private(set) var collected = false
    @Published private(set) var stars = 0
    @Published private(set) var score = 0
    private(set) var challenge = MazeLevel.all[0].challenge
    @Published private(set) var startFlow = GameStartFlow()
    private var countdownTimer: Timer?
    @Published private(set) var won = false
    @Published private(set) var paused = false
    @Published var notice = String(localized: "轻轻倾斜，把小球送到星星里！")
    @Published var motionAvailable = false
    @Published var sensitivity: Double = GameSettings.sensitivity(in: .standard) {
        didSet { scene.sensitivity = sensitivity; UserDefaults.standard.set(sensitivity, forKey: "sensitivity"); UserDefaults.standard.set(true, forKey: "sensitivity.v2") }
    }
    @Published var haptics = UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true {
        didSet { UserDefaults.standard.set(haptics, forKey: "haptics") }
    }
    @Published var musicEnabled = GameSettings.musicEnabled(in: .standard) {
        didSet {
            UserDefaults.standard.set(musicEnabled, forKey: "music")
            music.setPlaying(musicEnabled && active && !paused && !won)
        }
    }
    @Published var soundEffects = UserDefaults.standard.object(forKey: "soundEffects") as? Bool ?? true {
        didSet { UserDefaults.standard.set(soundEffects, forKey: "soundEffects"); music.setEffectsActive(soundEffects && active && !paused && !modalOpen && startFlow.isPlaying) }
    }
    let scene = MazeScene()
    private let music = MusicPlayer()
    private let motion = CMMotionManager()
    private var calibration = CGPoint.zero
    private var rawGravity = CGPoint.zero
    private var hasSample = false
    private var tick: Timer?
    private var lastTick: Date?
    private var active = true
    private var modalOpen = false
    private var noticeTask: Task<Void, Never>?
    // Reused, pre-warmed generators avoid a hitch on every wall contact.
    private let impactFeedback = UIImpactFeedbackGenerator(style: .soft)
    private let notifyFeedback = UINotificationFeedbackGenerator()
    private var orientation: UIInterfaceOrientation = .portrait

    init() {
        UserDefaults.standard.set(sensitivity, forKey: "sensitivity")
        UserDefaults.standard.set(true, forKey: "sensitivity.v2")
        music.onError = { [weak self] in self?.notice = String(localized: "音乐暂不可用，仍可继续探险") }
        scene.sensitivity = sensitivity
        scene.onCollect = { [weak self] in
            guard let self, !self.collected, !self.won else { return }
            self.collected = true
            self.flash(String(format: NSLocalizedString("找到%@！+300 分", comment: "Treasure collected notification"), self.level.collectibleName))
            if self.soundEffects { self.music.playEffect("SoftTap", volume: 0.4) }
            if self.haptics { self.notifyFeedback.notificationOccurred(.success) }
        }
        scene.onFeature = { [weak self] event in
            guard let self, self.active, !self.paused, !self.modalOpen, !self.won else { return }
            switch event {
            case .spring, .land, .boost, .lever, .portal, .fall, .crack, .breakWall:
                if self.soundEffects { self.music.playEffect("SoftTap", volume: Float(0.2 + event.intensity * 0.3)) }
            case .slope, .tunnelIn, .tunnelOut, .checkpoint: break
            }
            guard self.haptics else { return }
            self.impactFeedback.impactOccurred(intensity: event.intensity)
            self.impactFeedback.prepare()
        }
        scene.onCountedImpact = { [weak self] in self?.impacts += 1 }
        scene.onWin = { [weak self] in self?.finish() }
        scene.onImpact = { [weak self] strength in
            guard let self, self.active, !self.paused, !self.modalOpen, !self.won else { return }
            if self.soundEffects { self.music.playEffect("SoftTap", volume: Float(0.14 + strength * 0.22)) }
            guard self.haptics else { return }
            self.impactFeedback.impactOccurred(intensity: strength)
            self.impactFeedback.prepare()
        }
        scene.load(level.maze, theme: level.theme, advanced: level.id != 0, artAsset: level.artAsset, wallStyle: level.wallStyle)
        scene.placeCollectible(at: challenge.collectibleCell, emoji: level.collectibleEmoji)
        updateRunning()
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshOrientation() }
        }
    }

    func refreshOrientation() {
        orientation = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.interfaceOrientation ?? .portrait
    }

    var clock: String { Self.format(elapsed) }
    var best: String {
        let value = UserDefaults.standard.double(forKey: level.scoreKey)
        return value > 0 ? Self.format(value) : "— —"
    }
    static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    func setActive(_ value: Bool) { active = value; updateRunning() }
    func setModal(_ value: Bool) { modalOpen = value; updateRunning() }
    func togglePause() {
        guard startFlow.isPlaying else { return }
        paused.toggle(); updateRunning()
    }
    func startGame() { restart() }
    func returnToMenu() {
        startFlow.returnToMenu()
        paused = false
        updateRunning()
    }

    private func updateRunning() {
        let running = active && !modalOpen && !paused && !won && startFlow.isPlaying
        scene.isPaused = !running
        countdownTimer?.invalidate(); countdownTimer = nil
        if active && !modalOpen && !paused && startFlow.countdown != nil {
            let interval = startFlow.countdown == 0 ? 0.55 : 1.0
            countdownTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.startFlow.advance()
                    self.updateRunning()
                }
            }
        }
        if !running { scene.setTilt(.zero) }
        music.setEffectsActive(soundEffects && active && !paused && !modalOpen && startFlow.isPlaying)
        music.setPlaying(musicEnabled && active && !paused && !won)
        flushClock()
        tick?.invalidate(); tick = nil
        motion.stopDeviceMotionUpdates()
        guard running else { return }
        lastTick = Date()
        if haptics { impactFeedback.prepare(); notifyFeedback.prepare() }
        tick = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = Date()
                if let previous = self.lastTick { self.elapsed += now.timeIntervalSince(previous) }
                self.lastTick = now
            }
        }
        startMotion()
    }

    private func flushClock() {
        if let previous = lastTick { elapsed += Date().timeIntervalSince(previous) }
        lastTick = nil
    }

    private func startMotion() {
        motionAvailable = motion.isDeviceMotionAvailable
        guard motionAvailable else { return }
        refreshOrientation()
        motion.deviceMotionUpdateInterval = 1.0 / 60
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard let data, error == nil else {
                    self.motionAvailable = false
                    self.scene.setTilt(.zero)
                    self.notice = String(localized: "感应暂不可用，可在迷宫上拖动控制")
                    return
                }
                let gravity = data.gravity
                switch self.orientation {
                // UIInterfaceOrientation's landscape names are opposite to UIDeviceOrientation's.
                case .landscapeLeft: self.rawGravity = CGPoint(x: gravity.y, y: -gravity.x)
                case .landscapeRight: self.rawGravity = CGPoint(x: -gravity.y, y: gravity.x)
                case .portraitUpsideDown: self.rawGravity = CGPoint(x: -gravity.x, y: -gravity.y)
                default: self.rawGravity = CGPoint(x: gravity.x, y: gravity.y)
                }
                self.hasSample = true
                let adjusted = CGPoint(x: self.rawGravity.x - self.calibration.x, y: self.rawGravity.y - self.calibration.y)
                self.scene.setTilt(adjusted)
            }
        }
    }

    func calibrate() {
        guard motionAvailable && hasSample else { flash(String(localized: "当前可直接在迷宫上拖动控制")); return }
        calibration = rawGravity
        scene.setTilt(.zero)
        flash(String(localized: "已将当前握持角度设为水平"))
        if haptics { impactFeedback.impactOccurred(intensity: 0.6) }
    }

    func select(_ selection: MazeLevel) { level = selection; restart() }
    /// Earned stars persist per level; the level picker and unlock rule read them.
    nonisolated static func savedStars(_ level: MazeLevel) -> Int {
        min(3, max(0, UserDefaults.standard.integer(forKey: level.scoreKey + ".stars.v1")))
    }
    func restart() {
        startFlow.begin()
        lastTick = nil
        won = false; paused = false; elapsed = 0
        impacts = 0; collected = false; stars = 0; score = 0
        challenge = level.challenge
        scene.load(level.maze, theme: level.theme, advanced: level.id != 0, artAsset: level.artAsset, wallStyle: level.wallStyle)
        scene.placeCollectible(at: challenge.collectibleCell, emoji: level.collectibleEmoji)
        updateRunning()
    }
    func nextLevel() {
        if let difficulty = level.randomDifficulty { newRandom(difficulty, theme: level.theme) }
        else { select(MazeLevel.all[(level.id + 1) % MazeLevel.all.count]) }
    }
    func newRandom(_ difficulty: RandomDifficulty, theme: MazeTheme? = nil) {
        select(.random(difficulty: difficulty, seed: UInt64.random(in: 1...UInt64.max), theme: theme))
    }
    func hint() { scene.showHint(); flash(String(localized: "路线会停留片刻，试着记住下一段")) }

    private func finish() {
        guard !won else { return }
        flushClock()
        stars = challenge.stars(elapsed: elapsed, impacts: impacts, collected: collected)
        score = challenge.score(elapsed: elapsed, impacts: impacts, collected: collected)
        let defaults = UserDefaults.standard
        defaults.set(max(stars, defaults.integer(forKey: level.scoreKey + ".stars.v1")), forKey: level.scoreKey + ".stars.v1")
        defaults.set(max(score, defaults.integer(forKey: level.scoreKey + ".points.v1")), forKey: level.scoreKey + ".points.v1")
        won = true
        let key = level.scoreKey, previous = UserDefaults.standard.double(forKey: level.scoreKey)
        if previous == 0 || elapsed < previous { UserDefaults.standard.set(max(0.01, elapsed), forKey: key) }
        updateRunning()
        if soundEffects { music.playEffect("LittleWin", volume: 0.35) }
        if haptics { notifyFeedback.notificationOccurred(.success) }
    }

    #if targetEnvironment(simulator)
    func debugFinish(collected value: Bool) { collected = value; elapsed = 38; impacts = 3; finish() }
    #endif

    private func flash(_ text: String) {
        noticeTask?.cancel()
        notice = text
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            self?.notice = String(localized: "轻轻倾斜，把小球送到星星里！")
        }
    }
}

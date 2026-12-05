import SwiftUI
import AVFoundation
import PushupCore

@MainActor
final class WorkoutController: ObservableObject {
    @Published private(set) var mode: CounterMode = .tap
    @Published var now = Date()
    @Published var sensorMessage: String?
    let camera = CameraCounter()
    let store: AppStore
    private let speech = AVSpeechSynthesizer()
    private var proximityObserver: NSObjectProtocol?
    private var proximityDetector = ProximityRepDetector()
    private var panelVisible = false
    private var allowsCounting = false
    private var selectionTask: Task<Void, Never>?
    init(store: AppStore) {
        self.store = store
        camera.onRep = { [weak self] in
            guard let self, self.mode == .camera, self.panelVisible else { return }; self.count()
        }
    }
    var draft: WorkoutDraft? { store.snapshot.draft }
    var running: Bool { draft?.phase == .running && panelVisible && allowsCounting }
    func start(_ program: TrainingProgram? = nil) {
        guard draft == nil else { return }
        let target = max(1, store.snapshot.preferences.dailyTarget - Metrics.today(store.snapshot.sessions))
        store.update { $0.draft = WorkoutDraft(program: program, manualTarget: target) }
    }
    func showPanel() {
        panelVisible = true
        allowsCounting = draft?.phase == .running
        // Recovered drafts remain paused until the user chooses Resume.
        selectMode(store.snapshot.preferences.preferredCounterMode, remember: false)
        if draft?.phase == .running { speak("Session started. Begin when ready.") }
    }
    func hidePanel() { pause(); panelVisible = false; stopSensors() }
    func count(_ amount: Int = 1) {
        guard running else { return }
        store.updateDraft { $0.adjust(by: amount) }
        if amount > 0 { UIImpactFeedbackGenerator(style: .light).impactOccurred(); speak("\(draft?.currentReps ?? 0)") }
    }
    func pause() {
        allowsCounting = false
        store.updateDraft { $0.pause(at: Date().milliseconds) }; stopSensors(); stopSpeech()
    }
    func resume() {
        store.updateDraft { $0.resume(at: Date().milliseconds) }; allowsCounting = draft?.phase == .running
        activateMode(); speak("Continue when ready.")
    }
    func tick() {
        now = Date()
        if draft?.phase == .rest && draft?.remainingRest(at: now.milliseconds) == 0 {
            store.updateDraft { $0.tick(at: now.milliseconds) }; activateMode(); speak("Next set. Begin when ready.")
        }
    }
    func nextSet() {
        guard var current = draft else { return }
        if current.endSet(at: Date().milliseconds) { finish(); return }
        guard store.update({ $0.draft = current }) else { pause(); return }
        camera.setCounting(false)
        UIDevice.current.isProximityMonitoringEnabled = false
        speak("Rest for \(current.restSeconds) seconds.")
    }
    func skipRest() { store.updateDraft { $0.skipRest() }; activateMode(); speak("Next set.") }
    func finish() {
        pause()
        guard store.saveWorkout() else { return }; stopSensors(); stopSpeech()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    func discard() { pause(); store.update { $0.draft = nil } }
    func selectMode(_ selected: CounterMode, remember: Bool = true) {
        stopSensors(); mode = selected; sensorMessage = nil
        if remember { store.updatePreferences { $0.preferredCounterMode = selected } }
        activateMode()
    }
    private func activateMode() {
        guard running else { return }
        if mode == .camera {
            selectionTask = Task { [weak self] in
                let allowed = await AVCaptureDevice.requestAccess(for: .video)
                guard let self, !Task.isCancelled, self.mode == .camera, self.running else { return }
                if allowed { self.camera.start() }
                else { self.mode = .tap; self.sensorMessage = "Camera access is off. Tap counting is ready. You can allow camera access in iPhone Settings." }
            }
        } else if mode == .proximity {
            proximityDetector = ProximityRepDetector()
            UIDevice.current.isProximityMonitoringEnabled = true
            guard UIDevice.current.isProximityMonitoringEnabled else {
                mode = .tap; sensorMessage = "This device does not provide a proximity sensor. Tap counting is ready."; return
            }
            _ = proximityDetector.process(isNear: UIDevice.current.proximityState, at: Int64(ProcessInfo.processInfo.systemUptime * 1000))
            if let proximityObserver { NotificationCenter.default.removeObserver(proximityObserver) }
            proximityObserver = NotificationCenter.default.addObserver(forName: UIDevice.proximityStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.mode == .proximity, self.running else { return }
                    if self.proximityDetector.process(isNear: UIDevice.current.proximityState, at: Int64(ProcessInfo.processInfo.systemUptime * 1000)) { self.count() }
                }
            }
        }
    }
    private func stopSensors() {
        selectionTask?.cancel(); selectionTask = nil; camera.stop()
        UIDevice.current.isProximityMonitoringEnabled = false
        if let proximityObserver { NotificationCenter.default.removeObserver(proximityObserver); self.proximityObserver = nil }
    }
    private func speak(_ text: String) {
        guard store.snapshot.preferences.voiceCoachEnabled else { return }
        do { try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers]); try AVAudioSession.sharedInstance().setActive(true) } catch {}
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text); utterance.rate = 0.46; speech.speak(utterance)
    }
    private func stopSpeech() {
        speech.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

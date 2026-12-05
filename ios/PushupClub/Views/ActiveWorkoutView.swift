import SwiftUI
import PushupCore

struct ActiveWorkoutView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var workout: WorkoutController
    let close: () -> Void
    @State private var discardConfirm = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var body: some View {
        NavigationStack {
            ScrollView {
                if let draft = store.snapshot.draft {
                    VStack(spacing: 22) {
                        Text(draft.name).font(.title2.bold()).multilineTextAlignment(.center)
                        Text("Set \(draft.setIndex + 1) of \(draft.targets.count) · Target \(draft.currentTarget)").foregroundStyle(.secondary)
                        if draft.phase == .rest {
                            Text("REST").font(.headline).foregroundStyle(ClubTheme.green)
                            Text("\(draft.remainingRest(at: workout.now.milliseconds))").font(.system(size: 100, weight: .bold, design: .rounded)).monospacedDigit().accessibilityIdentifier("workout.rest")
                            MainButton(title: "Start next set", symbol: "forward.fill") { workout.skipRest() }
                        } else {
                            Button { workout.count() } label: {
                                VStack(spacing: 10) {
                                    Text("\(draft.currentReps)").font(.system(size: 108, weight: .bold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.4)
                                    Text(draft.phase == .paused ? "PAUSED" : workout.mode == .tap ? "TAP TO COUNT" : "AUTOMATIC COUNTING").font(.caption.bold()).tracking(1)
                                }.foregroundStyle(draft.phase == .paused ? Color.secondary : ClubTheme.green)
                                    .frame(maxWidth: .infinity, minHeight: 245)
                                    .background(ClubTheme.panel, in: RoundedRectangle(cornerRadius: 28))
                            }.buttonStyle(.plain).disabled(draft.phase != .running || workout.mode != .tap)
                                .accessibilityLabel("Count repetition").accessibilityValue("\(draft.currentReps)").accessibilityIdentifier("workout.count")
                            HStack(spacing: 20) {
                                Button { workout.count(-1) } label: { Label("Undo rep", systemImage: "minus") }
                                Button { workout.count() } label: { Label("Add rep", systemImage: "plus") }
                            }.buttonStyle(.bordered).controlSize(.large).disabled(draft.phase != .running)
                            if draft.phase == .paused {
                                MainButton(title: "Resume workout") { workout.resume() }.accessibilityIdentifier("workout.resume")
                            } else {
                                MainButton(title: draft.isLastSet ? "Save and finish" : "Finish set", symbol: draft.isLastSet ? "checkmark" : "forward.fill") { workout.nextSet() }
                                    .accessibilityIdentifier("workout.finish")
                                Button("Pause workout", systemImage: "pause.fill") { workout.pause() }.frame(minHeight: 44)
                            }
                        }
                        if draft.phase != .paused {
                            Picker("Count mode", selection: Binding(get: { workout.mode }, set: { workout.selectMode($0) })) {
                                ForEach(CounterMode.allCases) { Text($0.title).tag($0) }
                            }.pickerStyle(.segmented).accessibilityIdentifier("workout.mode")
                            if workout.mode == .camera { CameraCounterPanel(camera: workout.camera) }
                            if workout.mode == .proximity {
                                Text("Experimental: place the phone flat, move away from the top sensor, then lower toward it. iPhone may turn off the screen while you are close. Use Tap mode if counting is unreliable.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        if let message = workout.sensorMessage { Text(message).font(.footnote).foregroundStyle(.orange) }
                        HStack { Text("Session total"); Spacer(); Text("\(draft.total) reps").bold().monospacedDigit() }
                        if !draft.completed.isEmpty { Text("Completed sets: " + draft.completed.map(String.init).joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary) }
                        HStack {
                            Button("Add another set") { store.updateDraft { $0.addSet() } }.disabled(draft.targets.count >= 100 || draft.programID == "challenge_30_day_30")
                            Spacer()
                            Button("Discard", role: .destructive) { discardConfirm = true }
                        }.frame(minHeight: 44)
                        Text("Keep a comfortable pace. Rest whenever you need to.").font(.caption).foregroundStyle(.secondary)
                    }.padding(24).frame(maxWidth: 650).frame(maxWidth: .infinity)
                }
            }.background(ClubTheme.background).navigationTitle("Workout").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { workout.hidePanel(); close() } }
                    ToolbarItem(placement: .primaryAction) { Button("Save") { workout.finish() }.disabled((store.snapshot.draft?.total ?? 0) == 0) }
                }
                .confirmationDialog("Discard this unfinished workout?", isPresented: $discardConfirm, titleVisibility: .visible) {
                    Button("Discard workout", role: .destructive) { workout.discard(); close() }
                }
                .alert("Workout", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
                    Button("OK") { store.message = nil }
                } message: { Text(store.message ?? "") }
        }.interactiveDismissDisabled().onAppear { workout.showPanel(); UIApplication.shared.isIdleTimerDisabled = store.snapshot.draft?.phase != .paused }
            .onChange(of: store.snapshot.draft?.phase) { _, phase in UIApplication.shared.isIdleTimerDisabled = phase == .running || phase == .rest }
            .onDisappear { workout.hidePanel(); UIApplication.shared.isIdleTimerDisabled = false }
            .onReceive(timer) { _ in workout.tick() }
    }
}

private struct CameraCounterPanel: View {
    @ObservedObject var camera: CameraCounter
    var body: some View {
        Panel {
            HStack { Label("Experimental camera counting", systemImage: "camera.fill").font(.subheadline.bold()); Spacer(); Button("Recalibrate") { camera.recalibrate() }.font(.caption) }
            CameraPreview(session: camera.session).frame(height: 135).clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
            Text(camera.status).font(.footnote).foregroundStyle(camera.lowLight ? Color.orange : Color.secondary)
            ProgressView(value: camera.depth).accessibilityLabel("Detected shadow depth")
            Text("Frames stay on this phone and are never saved. This mode counts light changes; it does not assess exercise form.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

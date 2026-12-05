import SwiftUI
import PushupCore

struct WorkoutHomeView: View {
    @EnvironmentObject private var store: AppStore
    let start: (TrainingProgram?) -> Void
    @State private var challengeSetup = false
    @State private var baseline = 10
    @State private var resetChallenge = false
    @State private var share: ProgressShare?
    private var state: AppSnapshot { store.snapshot }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("YOUR NEXT REP STARTS HERE").font(.caption.bold()).tracking(1.5).foregroundStyle(ClubTheme.green)
                    Text("Let's get stronger.").font(.system(.largeTitle, design: .rounded, weight: .bold))
                }
                Panel {
                    HStack(spacing: 24) {
                        ZStack {
                            Circle().stroke(.white.opacity(0.08), lineWidth: 12)
                            Circle().trim(from: 0, to: min(1, Double(Metrics.weekly(state.sessions)) / Double(max(1, state.preferences.weeklyTarget))))
                                .stroke(ClubTheme.green, style: StrokeStyle(lineWidth: 12, lineCap: .round)).rotationEffect(.degrees(-90))
                            VStack { Text("\(Metrics.weekly(state.sessions))").font(.title.bold()); Text("reps").font(.caption).foregroundStyle(.secondary) }
                        }.frame(width: 110, height: 110).accessibilityLabel("\(Metrics.weekly(state.sessions)) of \(state.preferences.weeklyTarget) weekly reps")
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Last 7 days").font(.title3.bold())
                            Text("Goal · \(state.preferences.weeklyTarget) reps").foregroundStyle(.secondary)
                            Text("Every set counts.").font(.footnote).foregroundStyle(ClubTheme.green)
                        }
                    }
                    Divider()
                    HStack { Text("Today").font(.headline); Spacer(); Text("\(Metrics.today(state.sessions)) / \(state.preferences.dailyTarget)").monospacedDigit() }
                    ProgressView(value: Double(min(Metrics.today(state.sessions), state.preferences.dailyTarget)), total: Double(max(1, state.preferences.dailyTarget)))
                    MainButton(title: state.draft == nil ? "Start workout" : "Resume workout") { start(nil) }
                        .accessibilityIdentifier("workout.quickStart")
                }
                HStack {
                    StatTile(title: "Day streak", value: "\(Metrics.streak(state.sessions, plans: state.dailyPlans))", symbol: "flame.fill")
                    StatTile(title: "Lifetime reps", value: "\(state.sessions.reduce(0) { $0 + $1.totalPushUps })", symbol: "bolt.fill")
                    StatTile(title: "Best session", value: "\(state.sessions.map(\.totalPushUps).max() ?? 0)", symbol: "trophy.fill")
                }
                challengeCard
                Text("Choose your session").font(.title2.bold())
                ForEach(TrainingProgram.programs) { base in
                    let program = base.adapted(multiplier: state.adaptiveMultipliers[base.id] ?? 1)
                    Panel {
                        HStack { Text(base.difficulty.uppercased()).font(.caption.bold()).foregroundStyle(ClubTheme.green); Spacer(); Text("\(program.total) reps").font(.caption) }
                        Text(base.name).font(.title3.bold())
                        Text(base.description).font(.subheadline).foregroundStyle(.secondary)
                        Text(program.sets.map(String.init).joined(separator: " · ") + "  /  \(program.restTimeSeconds)s rest").font(.subheadline.monospacedDigit())
                        if let multiplier = state.adaptiveMultipliers[base.id], abs(multiplier - 1) > 0.01 {
                            Text("Adapted to your recent workouts · \(Int((multiplier * 100).rounded()))% of base plan").font(.caption).foregroundStyle(ClubTheme.green)
                        }
                        Button("Start this plan") { start(program) }.buttonStyle(.bordered).controlSize(.large)
                    }
                }
                Button { share = makeProgressShare(snapshot: state) } label: { Label("Share your progress", systemImage: "square.and.arrow.up") }.frame(maxWidth: .infinity, minHeight: 48)
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(ClubTheme.background).navigationTitle("Pushup Club").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $share) { ActivitySheet(items: [$0.image]) }
            .sheet(isPresented: $challengeSetup) {
                NavigationStack {
                    Form {
                        Section("Your starting point") {
                            Text("Enter how many push-ups you can comfortably do in one set. The challenge uses this to build your plan.")
                            Stepper("Baseline: \(baseline) reps", value: $baseline, in: 1...200)
                        }
                        Button("Start 30-day challenge") { store.update { $0.thirtyDayChallenge.start(baseline: baseline) }; challengeSetup = false }
                    }.navigationTitle("30-day challenge").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { challengeSetup = false } } }
                }.presentationDetents([.medium, .large])
            }
            .confirmationDialog("Reset your 30-day challenge? Logged workouts will be kept.", isPresented: $resetChallenge, titleVisibility: .visible) {
                Button("Reset challenge", role: .destructive) { store.update { $0.thirtyDayChallenge = ChallengeState() } }
            }
    }
    private var challengeCard: some View {
        Panel {
            Label("30-day challenge", systemImage: "calendar.badge.checkmark").font(.title3.bold())
            if !state.thirtyDayChallenge.isStarted {
                Text("A progressive plan with lighter recovery sessions and a final retest.").foregroundStyle(.secondary)
                Button("Set my starting point") { challengeSetup = true }.buttonStyle(.bordered)
            } else if state.thirtyDayChallenge.isCompleted {
                Text("Challenge complete!").foregroundStyle(ClubTheme.green).font(.title2.bold())
                Text("Your baseline was \(state.thirtyDayChallenge.initialMaxReps). Your final result is \(state.thirtyDayChallenge.finalMaxReps) reps.")
                Button("Start again") { resetChallenge = true }
            } else {
                let program = TrainingProgram.challenge(baseline: state.thirtyDayChallenge.initialMaxReps, day: state.thirtyDayChallenge.currentDay)
                Text("\(state.thirtyDayChallenge.completedDays) of 30 sessions complete").foregroundStyle(.secondary)
                ProgressView(value: Double(state.thirtyDayChallenge.completedDays), total: 30)
                Button("Start \(program.name)") { start(program) }.buttonStyle(.bordered)
                Button("Reset challenge", role: .destructive) { resetChallenge = true }.font(.caption)
            }
        }
    }
}

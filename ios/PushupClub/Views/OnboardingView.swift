import SwiftUI
import PushupCore

struct OnboardingView: View {
    @EnvironmentObject private var store: AppStore
    let complete: (Bool) -> Void
    @State private var daily = 25
    @State private var weekly = 100
    @State private var level = "Beginner"
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Image(systemName: "figure.strengthtraining.traditional").font(.system(size: 62)).foregroundStyle(ClubTheme.green).padding(.top, 40)
                Text("Small sets.\nStrong habits.").font(.system(.largeTitle, design: .rounded, weight: .heavy))
                Text("Welcome to Pushup Club. Track your reps, find your rhythm, and build strength at your own pace.").foregroundStyle(.secondary)
                Panel {
                    Label("Start with tap counting", systemImage: "hand.tap.fill")
                    Label("Your solo workouts stay on this phone", systemImage: "lock.fill")
                    Label("Join a club whenever you're ready", systemImage: "person.3.fill")
                }
                Panel {
                    Text("Make it your plan").font(.title3.bold())
                    Picker("Experience", selection: $level) { ForEach(["Beginner", "Intermediate", "Advanced"], id: \.self) { Text($0) } }
                    Stepper("Daily goal: \(daily) reps", value: $daily, in: 5...500, step: 5)
                    Stepper("Weekly goal: \(weekly) reps", value: $weekly, in: 10...5000, step: 10)
                    Text("You can change goals and workout days at any time in Plan.").font(.caption).foregroundStyle(.secondary)
                }
                MainButton(title: "Set up my plan", symbol: "checkmark") {
                    store.updatePreferences { $0.dailyTarget = daily; $0.weeklyTarget = weekly; $0.experienceLevel = level }
                    complete(false)
                }.accessibilityIdentifier("onboarding.complete")
                Button("Skip setup and start a workout") { complete(true) }
                    .frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("onboarding.quickStart")
                Text("Rest when you need to. You can pause or end a workout at any time.").font(.footnote).foregroundStyle(.secondary)
            }.padding(24).frame(maxWidth: 650)
                .frame(maxWidth: .infinity)
        }.background(ClubTheme.background)
    }
}

import SwiftUI
import PushupCore
import GoogleSignIn

@main
struct PushupClubApp: App {
    @StateObject private var store: AppStore
    @StateObject private var workout: WorkoutController
    @StateObject private var clubs: ClubService
    init() {
        ClubService.configureIfPresent()
        let testing = ProcessInfo.processInfo.arguments.contains("--uitesting")
        let directory = testing ? FileManager.default.temporaryDirectory.appendingPathComponent("ui-\(UUID().uuidString)") : nil
        let store = AppStore(persistence: SnapshotPersistence(directory: directory), writesWidget: !testing)
        _store = StateObject(wrappedValue: store)
        _workout = StateObject(wrappedValue: WorkoutController(store: store))
        _clubs = StateObject(wrappedValue: ClubService())
    }
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store).environmentObject(workout).environmentObject(clubs)
                .preferredColorScheme(.dark).tint(ClubTheme.green)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var workout: WorkoutController
    @EnvironmentObject private var clubs: ClubService
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab = 0
    @State private var showingWorkout = false
    @State private var pendingInvite: String?
    @State private var resetConfirm = false

    var body: some View {
        Group {
            if store.recoveryRequired {
                ContentUnavailableView {
                    Label("Your saved data needs attention", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text(store.message ?? "The saved file could not be opened. It has been preserved.")
                } actions: {
                    ShareLink("Export saved file", item: store.persistence.stateURL)
                    Button("Reset local storage", role: .destructive) { resetConfirm = true }
                }
            } else if !store.snapshot.preferences.hasCompletedOnboarding {
                OnboardingView { quickStart in
                    store.updatePreferences { $0.hasCompletedOnboarding = true }
                    if quickStart { startWorkout(nil) }
                }
            } else {
                TabView(selection: $selectedTab) {
                    NavigationStack { WorkoutHomeView(start: startWorkout) }.tabItem { Label("Workout", systemImage: "figure.strengthtraining.traditional") }.tag(0)
                    NavigationStack { HistoryView() }.tabItem { Label("History", systemImage: "chart.bar.fill") }.tag(1)
                    NavigationStack { PlanView() }.tabItem { Label("Plan", systemImage: "calendar") }.tag(2)
                    NavigationStack { ClubsView(pendingInvite: $pendingInvite) }.tabItem { Label("Clubs", systemImage: "person.3.fill") }.tag(3)
                    NavigationStack { AchievementsView() }.tabItem { Label("Trophies", systemImage: "trophy.fill") }.tag(4)
                }
            }
        }
        .fullScreenCover(isPresented: $showingWorkout) {
            ActiveWorkoutView { showingWorkout = false }
        }
        .alert("Pushup Club", isPresented: Binding(get: { store.message != nil && !store.recoveryRequired && !showingWorkout }, set: { if !$0 { store.message = nil } })) {
            Button("OK") { store.message = nil }
        } message: { Text(store.message ?? "") }
        .confirmationDialog("Reset local storage? A copy of the unreadable file will be preserved.", isPresented: $resetConfirm, titleVisibility: .visible) {
            Button("Reset local storage", role: .destructive) { store.resetUnreadableStore() }
        }
        .task { await refreshServices() }
        .onChange(of: store.snapshot.sessions) { _, _ in Task { await refreshServices() } }
        .onChange(of: store.snapshot.preferences) { _, _ in Task { await ReminderService.shared.refresh(store.snapshot) } }
        .onChange(of: store.snapshot.dailyPlans) { _, _ in Task { await ReminderService.shared.refresh(store.snapshot) } }
        .onChange(of: store.snapshot.draft == nil) { _, isNil in if isNil { showingWorkout = false } }
        .onChange(of: clubs.userID) { _, uid in if uid != nil { Task { await clubs.sync(store.snapshot) } } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { workout.pause() }
            if phase == .active { Task { await refreshServices() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in Task { await refreshServices() } }
        .onOpenURL { url in
            if let code = InviteCode.parse(url.absoluteString) { pendingInvite = code; selectedTab = 3 }
            else if url.scheme == "pushupclub", url.host == "workout" {
                guard !store.recoveryRequired else { return }
                store.updatePreferences { $0.hasCompletedOnboarding = true }; startWorkout(nil)
            } else { _ = GIDSignIn.sharedInstance.handle(url) }
        }
    }
    private func startWorkout(_ program: TrainingProgram?) {
        if store.snapshot.draft == nil { workout.start(program) }
        else if program != nil { store.message = "Resume, save or discard your current workout before starting another plan."; return }
        showingWorkout = store.snapshot.draft != nil
    }
    private func refreshServices() async {
        guard !store.recoveryRequired else { return }
        store.updateWidget(); await ReminderService.shared.refresh(store.snapshot); await clubs.sync(store.snapshot)
    }
}

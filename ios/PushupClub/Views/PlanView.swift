import SwiftUI
import UniformTypeIdentifiers
import PushupCore

struct PlanView: View {
    @EnvironmentObject private var store: AppStore
    @State private var exporting = false
    @State private var importing = false
    @State private var exportData = Data()
    @State private var imported: AppSnapshot?
    @State private var privacy = false
    @State private var permissionBusy = false
    private var preferences: Preferences { store.snapshot.preferences }
    var body: some View {
        Form {
            Section("Your targets") {
                Stepper("Daily: \(preferences.dailyTarget) reps", value: Binding(get: { preferences.dailyTarget }, set: { value in store.updatePreferences { $0.dailyTarget = value } }), in: 1...10_000)
                Stepper("Weekly: \(preferences.weeklyTarget) reps", value: Binding(get: { preferences.weeklyTarget }, set: { value in store.updatePreferences { $0.weeklyTarget = value } }), in: 10...100_000, step: 10)
            }
            Section("Counting and coaching") {
                Picker("Preferred counting", selection: Binding(get: { preferences.preferredCounterMode }, set: { value in store.updatePreferences { $0.preferredCounterMode = value } })) {
                    ForEach(CounterMode.allCases) { Text($0 == .tap ? "Tap" : "\($0.title) · experimental").tag($0) }
                }
                Toggle("Voice coach", isOn: Binding(get: { preferences.voiceCoachEnabled }, set: { value in store.updatePreferences { $0.voiceCoachEnabled = value } }))
            }
            Section {
                Toggle("Training reminders", isOn: Binding(get: { preferences.notificationsEnabled }, set: setReminders)).disabled(permissionBusy)
                Button("Send test reminder") { Task { do { try await ReminderService.shared.sendTest(); store.message = "A test reminder will appear in a few seconds." } catch { store.message = error.localizedDescription } } }
                Link("Open iPhone notification settings", destination: URL(string: UIApplication.openSettingsURLString)!)
            } header: { Text("Reminders") } footer: {
                Text("Reminders are scheduled four weeks ahead and refreshed when you open the app or change your plan. Today's reminder is skipped after you save a workout.")
            }
            Section("Workout days") {
                ForEach(store.snapshot.dailyPlans) { plan in
                    NavigationLink {
                        DayPlanEditor(plan: plan) { updated in store.update { state in if let index = state.dailyPlans.firstIndex(where: { $0.id == updated.id }) { state.dailyPlans[index] = updated } } }
                    } label: {
                        HStack { Text(plan.dayName); Spacer(); Text(plan.isEnabled ? "\(plan.dailyTarget) reps · \(plan.workoutTime)" : "Rest day").foregroundStyle(.secondary).font(.subheadline) }
                    }
                }
            }
            Section {
                Button("Export backup", systemImage: "square.and.arrow.up") {
                    do { exportData = try BackupCodec.encode(store.snapshot); exporting = true } catch { store.message = error.localizedDescription }
                }
                Button("Restore Android or iPhone backup", systemImage: "square.and.arrow.down") { importing = true }.disabled(store.snapshot.draft != nil)
                if FileManager.default.fileExists(atPath: store.persistence.safetyURL.path) { ShareLink("Export pre-restore safety backup", item: store.persistence.safetyURL) }
            } header: { Text("Your data") } footer: { Text("A restore replaces local history after saving a safety backup. Solo history is stored on this phone; club sign-in syncs leaderboard totals only.") }
            if !store.snapshot.hiddenClubMemberIDs.isEmpty {
                Section("Clubs") { Button("Unhide all athletes") { store.update { $0.hiddenClubMemberIDs = [] } } }
            }
            Section("About") {
                Button("Privacy policy") { privacy = true }
                Link("Contact support", destination: URL(string: "mailto:elevizion876@gmail.com")!)
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
            }
        }.navigationTitle("Your plan")
            .fileExporter(isPresented: $exporting, document: JSONDocument(data: exportData), contentType: .json, defaultFilename: "Pushup-Club-Backup") { result in
                if case .failure(let error) = result { store.message = error.localizedDescription }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get(), access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard size <= BackupCodec.maximumBytes else { throw BackupError.tooLarge }
                    imported = try BackupCodec.decode(Data(contentsOf: url))
                } catch { store.message = error.localizedDescription }
            }
            .confirmationDialog("Replace your history with \(imported?.sessions.count ?? 0) imported workouts?", isPresented: Binding(get: { imported != nil }, set: { if !$0 { imported = nil } }), titleVisibility: .visible) {
                if let candidate = imported {
                    Button("Replace with backup", role: .destructive) { _ = store.restore(candidate); imported = nil }
                }
            } message: { Text("Your current data will first be saved as a safety backup. Your club account stays signed in.") }
            .sheet(isPresented: $privacy) { PrivacyView() }
    }
    private func setReminders(_ enabled: Bool) {
        if !enabled { store.updatePreferences { $0.notificationsEnabled = false }; return }
        permissionBusy = true
        Task {
            defer { permissionBusy = false }
            do {
                let allowed = try await ReminderService.shared.requestPermission()
                store.updatePreferences { $0.notificationsEnabled = allowed }
                if !allowed { store.message = "Allow notifications in iPhone Settings to receive training reminders." }
            } catch { store.message = error.localizedDescription }
        }
    }
}

private struct DayPlanEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var plan: DailyPlan
    @State private var time: Date
    let save: (DailyPlan) -> Void
    init(plan: DailyPlan, save: @escaping (DailyPlan) -> Void) {
        self.save = save; _plan = State(initialValue: plan)
        let components = plan.timeComponents ?? (hour: 18, minute: 0)
        _time = State(initialValue: Calendar.current.date(bySettingHour: components.hour, minute: components.minute, second: 0, of: Date())!)
    }
    var body: some View {
        Form {
            Toggle("Training day", isOn: $plan.isEnabled)
            Stepper("Target: \(plan.dailyTarget) reps", value: $plan.dailyTarget, in: 1...10_000)
            DatePicker("Reminder time", selection: $time, displayedComponents: .hourAndMinute)
            Text("Rest days preserve your streak. Missing a scheduled workout day breaks it.").font(.footnote).foregroundStyle(.secondary)
        }.navigationTitle(plan.dayName).toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Save") {
                let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                plan.workoutTime = String(format: "%02d:%02d", c.hour ?? 18, c.minute ?? 0); save(plan); dismiss()
            } }
        }
    }
}

struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                Text(LocalizedStringKey(contents)).frame(maxWidth: .infinity, alignment: .leading).padding(24).textSelection(.enabled)
            }.navigationTitle("Privacy").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
    private var contents: String {
        guard let url = Bundle.main.url(forResource: "Privacy", withExtension: "md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return "Your solo workout data stays on this phone. Camera frames are never saved or uploaded. Optional clubs sync your nickname and aggregate counters. Contact elevizion876@gmail.com for support." }
        return text
    }
}

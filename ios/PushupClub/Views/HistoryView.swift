import SwiftUI
import Charts
import PushupCore

struct HistoryView: View {
    @EnvironmentObject private var store: AppStore
    @State private var editor: SessionEdit?
    @State private var clearConfirm = false
    private var sessions: [WorkoutSession] { store.snapshot.sessions.sorted { $0.timestamp > $1.timestamp } }
    var body: some View {
        List {
            Section("Last 7 days") {
                Chart(0..<7, id: \.self) { offset in
                    let day = Calendar.current.date(byAdding: .day, value: offset - 6, to: Date())!
                    BarMark(x: .value("Day", day, unit: .day), y: .value("Reps", Metrics.today(sessions, now: day)))
                        .foregroundStyle(ClubTheme.green).cornerRadius(5)
                        .accessibilityLabel(day.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue("\(Metrics.today(sessions, now: day)) repetitions")
                }.frame(height: 160).chartXAxis { AxisMarks(values: .stride(by: .day)) { value in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
            }
            Section("Workout history") {
                if sessions.isEmpty {
                    ContentUnavailableView("Your first set starts here", systemImage: "chart.bar", description: Text("Saved workouts will appear here. You can also add a workout manually."))
                }
                ForEach(sessions) { session in
                    Button { editor = SessionEdit(session: session) } label: {
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(session.date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline.bold()).foregroundStyle(.primary)
                                Text(session.reps.map(String.init).joined(separator: " · ") + " reps").font(.caption).foregroundStyle(.secondary)
                                if let id = session.programId {
                                    Text(TrainingProgram.programs.first { $0.id == id }?.name ?? "30-day challenge").font(.caption).foregroundStyle(ClubTheme.green)
                                }
                            }
                            Spacer(); Text("\(session.totalPushUps)").font(.title2.bold()).foregroundStyle(ClubTheme.green).monospacedDigit()
                        }.padding(.vertical, 6)
                    }.buttonStyle(.plain)
                }.onDelete { indices in
                    let ids = Set(indices.map { sessions[$0].id }); store.update { $0.sessions.removeAll { ids.contains($0.id) } }
                }
            }
            if !sessions.isEmpty {
                Section { Button("Clear workout history", role: .destructive) { clearConfirm = true } }
            }
        }.navigationTitle("History").toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Add workout", systemImage: "plus") { editor = SessionEdit(session: nil) }.accessibilityIdentifier("history.add") }
        }
        .sheet(item: $editor) { item in
            SessionEditor(session: item.session) { edited in
                store.update { state in
                    if let index = state.sessions.firstIndex(where: { $0.id == edited.id }) { state.sessions[index] = edited }
                    else { state.sessions.append(edited) }
                }
            }
        }
        .confirmationDialog("Clear all workout history and earned trophies? Your plan and challenge settings will be kept.", isPresented: $clearConfirm, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) { store.update { $0.sessions = []; $0.earnedBadgeIDs = [] } }
        }
    }
}

private struct SessionEdit: Identifiable { let id = UUID(); let session: WorkoutSession? }
private struct SessionEditor: View {
    @Environment(\.dismiss) private var dismiss
    let session: WorkoutSession?
    let save: (WorkoutSession) -> Void
    @State private var reps: String
    @State private var date: Date
    @State private var rest: Int
    init(session: WorkoutSession?, save: @escaping (WorkoutSession) -> Void) {
        self.session = session; self.save = save
        _reps = State(initialValue: session?.reps.map(String.init).joined(separator: ",") ?? "10")
        _date = State(initialValue: session?.date ?? Date()); _rest = State(initialValue: session?.restTimeSeconds ?? 30)
    }
    private var parsed: [Int]? {
        let parts = reps.split(separator: ",", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.count <= 100 else { return nil }
        let values = parts.compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard values.count == parts.count, values.allSatisfy({ (1...50_000).contains($0) }), values.reduce(0, +) <= 50_000 else { return nil }
        return values
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Workout") {
                    DatePicker("Date and time", selection: $date, in: ...Date())
                    TextField("Repetitions by set, e.g. 10,8,6", text: $reps).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("history.reps")
                    if let parsed { LabeledContent("Total", value: "\(parsed.reduce(0, +)) reps") }
                    else { Text("Enter positive rep counts separated by commas, up to 50,000 total.").font(.caption).foregroundStyle(.orange) }
                    Stepper("Rest: \(rest) seconds", value: $rest, in: 0...3600, step: 5)
                }
            }.navigationTitle(session == nil ? "Add workout" : "Edit workout").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let parsed else { return }
                        save(WorkoutSession(id: session?.id ?? UUID().uuidString, timestamp: date.milliseconds, reps: parsed, restTimeSeconds: rest, programId: session?.programId)); dismiss()
                    }.disabled(parsed == nil).accessibilityIdentifier("history.save")
                }
            }
        }
    }
}

import Foundation
import Combine
import PushupCore
import WidgetKit
import UniformTypeIdentifiers
import SwiftUI

struct JSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct SnapshotPersistence {
    let directory: URL
    var stateURL: URL { directory.appendingPathComponent("workouts-v1.json") }
    var safetyURL: URL { directory.appendingPathComponent("pre_restore_safety_backup.json") }
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PushupClub", isDirectory: true)
    }
    func load() throws -> AppSnapshot {
        guard FileManager.default.fileExists(atPath: stateURL.path) else { return AppSnapshot() }
        let state = try JSONDecoder().decode(AppSnapshot.self, from: Data(contentsOf: stateURL))
        guard state.schemaVersion == 1 else { throw BackupError.unsupportedVersion }
        return state
    }
    func save(_ state: AppSnapshot) throws { try write(JSONEncoder().encode(state), to: stateURL) }
    func writeSafetyBackup(_ state: AppSnapshot) throws { try write(BackupCodec.encode(state), to: safetyURL) }
    func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var snapshot: AppSnapshot
    @Published var message: String?
    @Published private(set) var recoveryRequired = false
    let persistence: SnapshotPersistence
    private let writesWidget: Bool
    init(persistence: SnapshotPersistence = SnapshotPersistence(), writesWidget: Bool = true) {
        self.persistence = persistence; self.writesWidget = writesWidget
        do {
            var loaded = try persistence.load()
            // Resume explicitly after a process restart; never count into an unseen workout.
            loaded.draft?.pause(at: Date().milliseconds)
            snapshot = loaded
        } catch {
            snapshot = AppSnapshot(); recoveryRequired = true
            message = "Your saved data could not be opened. It has been kept intact. Export it before resetting local storage. \(error.localizedDescription)"
        }
    }
    @discardableResult
    func update(_ change: (inout AppSnapshot) -> Void) -> Bool {
        guard !recoveryRequired else { return false }
        var candidate = snapshot; change(&candidate)
        candidate.earnedBadgeIDs.formUnion(Achievement.evaluate(snapshot: candidate).filter(\.earned).map(\.id))
        if candidate == snapshot { return true }
        let widgetChanged = candidate.sessions != snapshot.sessions || candidate.preferences.dailyTarget != snapshot.preferences.dailyTarget
        do {
            try persistence.save(candidate); snapshot = candidate
            if writesWidget && widgetChanged { updateWidget() }
            return true
        } catch { message = "Your change could not be saved. \(error.localizedDescription)"; return false }
    }
    func updatePreferences(_ change: (inout Preferences) -> Void) { update { change(&$0.preferences) } }
    func updateDraft(_ change: (inout WorkoutDraft) -> Void) {
        guard snapshot.draft != nil else { return }
        update { state in guard var draft = state.draft else { return }; change(&draft); state.draft = draft }
    }
    @discardableResult
    func saveWorkout(at now: Date = Date()) -> Bool {
        guard let draft = snapshot.draft, let session = draft.session(at: now.milliseconds) else {
            message = "Count at least one repetition before saving."; return false
        }
        return update { state in
            if !state.sessions.contains(where: { $0.id == session.id }) {
                state.sessions.append(session)
                if let id = session.programId, TrainingProgram.programs.contains(where: { $0.id == id }) {
                    state.adaptiveMultipliers[id] = TrainingProgram.nextMultiplier(current: state.adaptiveMultipliers[id] ?? 1,
                                                                                 target: draft.targets.reduce(0, +), completed: session.totalPushUps)
                }
                state.thirtyDayChallenge.record(programID: session.programId, reps: session.totalPushUps)
            }
            state.draft = nil
        }
    }
    func restore(_ imported: AppSnapshot) -> Bool {
        guard snapshot.draft == nil else { message = "Save or discard your active workout before restoring a backup."; return false }
        do { try persistence.writeSafetyBackup(snapshot) }
        catch { message = "The safety backup could not be saved. Your existing history is unchanged."; return false }
        var restored = imported
        restored.clubNickname = snapshot.clubNickname
        restored.hiddenClubMemberIDs = snapshot.hiddenClubMemberIDs
        restored.preferences.notificationsEnabled = snapshot.preferences.notificationsEnabled && imported.preferences.notificationsEnabled
        restored.draft = nil
        return update { $0 = restored }
    }
    func resetUnreadableStore() {
        do {
            if FileManager.default.fileExists(atPath: persistence.stateURL.path) {
                let preserved = persistence.directory.appendingPathComponent("unreadable-\(UUID().uuidString).json")
                try FileManager.default.copyItem(at: persistence.stateURL, to: preserved)
            }
            try persistence.save(AppSnapshot()); snapshot = AppSnapshot(); recoveryRequired = false; message = nil
        } catch { message = "Local storage could not be reset. \(error.localizedDescription)" }
    }
    func updateWidget(now: Date = Date()) {
        guard writesWidget, let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String,
              let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return }
        let payload: [String: Any] = ["today": Metrics.today(snapshot.sessions, now: now), "target": snapshot.preferences.dailyTarget,
                                      "updatedAt": now.timeIntervalSince1970, "total": snapshot.sessions.reduce(0) { $0 + $1.totalPushUps }]
        do {
            let data = try JSONSerialization.data(withJSONObject: payload)
            var summaryURL = directory.appendingPathComponent("widget-summary.json")
            try data.write(to: summaryURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try summaryURL.setResourceValues(values)
            WidgetCenter.shared.reloadAllTimelines()
        } catch { /* A widget failure never prevents saving a workout. */ }
    }
}

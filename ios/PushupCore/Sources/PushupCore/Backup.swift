import Foundation

public enum BackupError: LocalizedError {
    case tooLarge, unsupportedVersion, invalid(String)
    public var errorDescription: String? {
        switch self {
        case .tooLarge: return "This backup is larger than the 10 MB limit."
        case .unsupportedVersion: return "This backup uses a newer format. Update the app before importing it."
        case .invalid(let reason): return "This backup cannot be restored: \(reason)"
        }
    }
}

/// The version 1 JSON interchange contract is the same as Android BackupManager.
/// Native session UUIDs and earned badges are optional additions ignored by Android.
public enum BackupCodec {
    public static let maximumBytes = 10 * 1024 * 1024
    public static func encode(_ snapshot: AppSnapshot, at now: Date = Date()) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(Envelope(snapshot: snapshot, now: now))
        guard data.count <= maximumBytes else { throw BackupError.tooLarge }
        return data
    }

    public static func decode(_ data: Data) throws -> AppSnapshot {
        guard data.count <= maximumBytes else { throw BackupError.tooLarge }
        let envelope: Envelope
        do { envelope = try JSONDecoder().decode(Envelope.self, from: data) }
        catch { throw BackupError.invalid("the JSON is incomplete or has invalid field types.") }
        guard envelope.formatVersion == 1 else { throw BackupError.unsupportedVersion }
        guard envelope.app == nil || envelope.app == "Pushup Club" else { throw BackupError.invalid("unrecognized application.") }
        guard envelope.sessions.count <= 20_000 else { throw BackupError.invalid("too many workout sessions.") }
        var state = AppSnapshot()
        state.preferences = envelope.preferences
        state.preferences.hasCompletedOnboarding = true
        let plans = envelope.dailyPlans ?? []
        guard plans.count <= 7, Set(plans.map(\.dayOfWeek)).count == plans.count else { throw BackupError.invalid("duplicate training days.") }
        for plan in plans {
            guard (1...7).contains(plan.dayOfWeek), plan.timeComponents != nil,
                  (1...10_000).contains(plan.dailyTarget) else { throw BackupError.invalid("invalid training schedule.") }
        }
        state.dailyPlans = DailyPlan.defaults.map { base in plans.first { $0.dayOfWeek == base.dayOfWeek } ?? base }
        var ids = Set<String>()
        state.sessions = try envelope.sessions.map { session in
            let components = session.repsListString.split(separator: ",", omittingEmptySubsequences: false)
            guard !components.isEmpty, components.count <= 1000 else { throw BackupError.invalid("invalid set count.") }
            let reps = try components.map { value -> Int in
                guard let n = Int(value.trimmingCharacters(in: .whitespaces)), (0...50_000).contains(n) else { throw BackupError.invalid("invalid repetitions.") }
                return n
            }
            guard session.timestamp > 0, session.timestamp < 32_503_680_000_000,
                  session.setsCount == reps.count, session.totalPushUps > 0,
                  session.totalPushUps <= 50_000, session.totalPushUps == reps.reduce(0, +),
                  (0...3600).contains(session.restTimeSeconds) else { throw BackupError.invalid("inconsistent workout totals or dates.") }
            let id = session.sessionID ?? UUID().uuidString
            guard !id.isEmpty, ids.insert(id).inserted else { throw BackupError.invalid("duplicate workout identifiers.") }
            return WorkoutSession(id: id, timestamp: session.timestamp, reps: reps, restTimeSeconds: session.restTimeSeconds, programId: session.programId)
        }
        var challenge = envelope.thirtyDayChallenge ?? ChallengeState()
        guard (0...30).contains(challenge.completedDays), (0...200).contains(challenge.initialMaxReps),
              (0...50_000).contains(challenge.finalMaxReps), !challenge.isStarted || challenge.initialMaxReps > 0 else {
            throw BackupError.invalid("invalid challenge progress.")
        }
        if !challenge.isStarted { challenge = ChallengeState() }
        state.thirtyDayChallenge = challenge
        for (id, value) in envelope.adaptiveMultipliers ?? [:] {
            guard value.isFinite else { throw BackupError.invalid("invalid training multiplier.") }
            if TrainingProgram.programs.contains(where: { $0.id == id }) { state.adaptiveMultipliers[id] = min(2, max(0.6, value)) }
        }
        state.earnedBadgeIDs = Set((envelope.earnedBadgeIDs ?? []).prefix(100))
        return state
    }

    private struct Envelope: Codable {
        var app: String?
        var formatVersion: Int
        var exportedAt: Int64?
        var preferences: Preferences
        var dailyPlans: [DailyPlan]?
        var sessions: [Session]
        var thirtyDayChallenge: ChallengeState?
        var adaptiveMultipliers: [String: Double]?
        var earnedBadgeIDs: [String]?
        init(snapshot: AppSnapshot, now: Date) {
            app = "Pushup Club"; formatVersion = 1; exportedAt = now.milliseconds
            preferences = snapshot.preferences; dailyPlans = snapshot.dailyPlans
            sessions = snapshot.sessions.map(Session.init)
            thirtyDayChallenge = snapshot.thirtyDayChallenge; adaptiveMultipliers = snapshot.adaptiveMultipliers
            earnedBadgeIDs = snapshot.earnedBadgeIDs.sorted()
        }
    }
    private struct Session: Codable {
        var sessionID: String?
        var timestamp: Int64
        var totalPushUps: Int
        var setsCount: Int
        var repsListString: String
        var restTimeSeconds: Int
        var programId: String?
        init(_ session: WorkoutSession) {
            sessionID = session.id; timestamp = session.timestamp; totalPushUps = session.totalPushUps
            setsCount = session.reps.count; repsListString = session.reps.map(String.init).joined(separator: ",")
            restTimeSeconds = session.restTimeSeconds; programId = session.programId
        }
    }
}

public enum InviteCode {
    public static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    public static func make() -> String { String((0..<6).map { _ in alphabet.randomElement()! }) }
    public static func parse(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var code = trimmed
        if let url = URL(string: trimmed), url.scheme != nil {
            guard url.scheme?.lowercased() == "pushupclub", url.host?.lowercased() == "join" else { return nil }
            code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "code" }?.value
                ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        code = code.uppercased()
        guard (6...12).contains(code.count), code.utf8.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) }) else { return nil }
        return code
    }
}

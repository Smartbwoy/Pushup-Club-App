import Foundation

public enum CounterMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case tap = "TAP", camera = "CAMERA", proximity = "PROXIMITY"
    public var id: String { rawValue }
    public var title: String {
        switch self { case .tap: return "Tap"; case .camera: return "Camera"; case .proximity: return "Proximity" }
    }
}

public struct Preferences: Codable, Equatable, Sendable {
    public var weeklyTarget: Int = 100
    public var dailyTarget: Int = 25
    public var voiceCoachEnabled = false
    public var notificationsEnabled = false
    public var hasCompletedOnboarding = false
    public var experienceLevel = "Beginner"
    public var preferredCounterMode: CounterMode = .tap
    public init() {}

    enum CodingKeys: String, CodingKey {
        case weeklyTarget, dailyTarget, voiceCoachEnabled, notificationsEnabled, hasCompletedOnboarding
        case experienceLevel, preferredCounterMode
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weeklyTarget = min(100_000, max(1, try c.decodeIfPresent(Int.self, forKey: .weeklyTarget) ?? 100))
        dailyTarget = min(10_000, max(1, try c.decodeIfPresent(Int.self, forKey: .dailyTarget) ?? 25))
        voiceCoachEnabled = try c.decodeIfPresent(Bool.self, forKey: .voiceCoachEnabled) ?? false
        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? false
        hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        experienceLevel = try c.decodeIfPresent(String.self, forKey: .experienceLevel) ?? "Beginner"
        let mode = try c.decodeIfPresent(String.self, forKey: .preferredCounterMode) ?? "TAP"
        preferredCounterMode = CounterMode(rawValue: mode) ?? .tap
    }
}

public struct DailyPlan: Codable, Equatable, Identifiable, Sendable {
    public var dayOfWeek: Int // ISO weekday: Monday = 1, Sunday = 7; same as Android.
    public var dayName: String
    public var isEnabled: Bool
    public var workoutTime: String
    public var dailyTarget: Int
    public var id: Int { dayOfWeek }
    public var timeComponents: (hour: Int, minute: Int)? {
        let parts = workoutTime.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0...23).contains(h), (0...59).contains(m) else { return nil }
        return (h, m)
    }
    public static let defaults: [DailyPlan] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        .enumerated().map { i, name in
            DailyPlan(dayOfWeek: i + 1, dayName: name, isEnabled: [0, 2, 4].contains(i),
                      workoutTime: i < 5 ? "18:00" : "10:00", dailyTarget: i < 4 ? 35 : 30)
        }
}

public struct WorkoutSession: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var timestamp: Int64
    public var reps: [Int]
    public var restTimeSeconds: Int
    public var programId: String?
    public var totalPushUps: Int { reps.reduce(0, +) }
    public var date: Date { Date(timeIntervalSince1970: Double(timestamp) / 1000) }
    public init(id: String = UUID().uuidString, timestamp: Int64 = Date().milliseconds,
                reps: [Int], restTimeSeconds: Int = 30, programId: String? = nil) {
        self.id = id; self.timestamp = timestamp; self.reps = reps
        self.restTimeSeconds = restTimeSeconds; self.programId = programId
    }
}

public struct ChallengeState: Codable, Equatable, Sendable {
    public var isStarted = false
    public var initialMaxReps = 0
    public var completedDays = 0
    public var finalMaxReps = 0
    public var currentDay: Int { min(30, completedDays + 1) }
    public var isCompleted: Bool { isStarted && completedDays >= 30 }
    public init() {}
    public mutating func start(baseline: Int) {
        self = ChallengeState(); isStarted = true; initialMaxReps = min(200, max(1, baseline))
    }
    public mutating func record(programID: String?, reps: Int) {
        guard isStarted, !isCompleted, reps > 0, programID == "challenge_30_day_\(currentDay)" else { return }
        completedDays += 1
        if completedDays == 30 { finalMaxReps = reps }
    }
}

public struct AppSnapshot: Codable, Equatable, Sendable {
    public var schemaVersion = 1
    public var preferences = Preferences()
    public var dailyPlans = DailyPlan.defaults
    public var sessions: [WorkoutSession] = []
    public var thirtyDayChallenge = ChallengeState()
    public var adaptiveMultipliers: [String: Double] = [:]
    public var earnedBadgeIDs: Set<String> = []
    public var draft: WorkoutDraft?
    public var clubNickname = ""
    public var hiddenClubMemberIDs: Set<String> = []
    public init() {}
}

public extension Date {
    var milliseconds: Int64 { Int64((timeIntervalSince1970 * 1000).rounded()) }
}

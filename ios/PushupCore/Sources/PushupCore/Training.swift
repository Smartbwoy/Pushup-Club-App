import Foundation

public struct TrainingProgram: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var description: String
    public var difficulty: String
    public var sets: [Int]
    public var restTimeSeconds: Int
    public var total: Int { sets.reduce(0, +) }

    public static let programs = [
        TrainingProgram(id: "beginner", name: "Beginner Foundations", description: "Build a steady habit with manageable sets and comfortable rests.", difficulty: "Beginner", sets: [5, 5, 4, 4, 3], restTimeSeconds: 45),
        TrainingProgram(id: "fat_loss", name: "High-Intensity Endurance", description: "Short rests and higher volume for muscular endurance.", difficulty: "Intermediate", sets: [15, 12, 10, 8, 12], restTimeSeconds: 20),
        TrainingProgram(id: "military_prep", name: "Military Prep Drills", description: "Structured, high-volume repetitions for experienced athletes.", difficulty: "Advanced", sets: [25, 20, 15, 15, 10], restTimeSeconds: 30),
        TrainingProgram(id: "challenge_100", name: "100 Push-up Pyramids", description: "A five-set pyramid totalling 100 repetitions.", difficulty: "Advanced", sets: [30, 25, 20, 15, 10], restTimeSeconds: 60)
    ]

    public func adapted(multiplier: Double) -> TrainingProgram {
        let safe = min(2, max(0.6, multiplier))
        let pct = Int(((safe - 1) * 100).rounded())
        var result = self
        if pct != 0 {
            result.sets = sets.map { base in
                let scaled = Double(base) * Double(100 + pct) / 100
                return max(2, Int(pct > 0 ? ceil(scaled - 0.000001) : floor(scaled + 0.000001)))
            }
        }
        return result
    }

    public static func nextMultiplier(current: Double, target: Int, completed: Int) -> Double {
        guard target > 0, completed > 0 else { return current }
        if completed >= target + 3 { return min(2, current + 0.1) }
        if completed < Int((Double(target) * 0.75).rounded()) { return max(0.6, current - 0.1) }
        return current
    }

    public static func challenge(baseline: Int, day: Int) -> TrainingProgram {
        let day = min(30, max(1, day))
        let recovery = day % 5 == 0 && day < 30
        // Float arithmetic and positive rounding match Android's challenge generator.
        let progression: Float = (1 + Float(day - 1) / 29 * 1.6) * (recovery ? 0.65 : 1)
        let total = max(10, Int((Float(max(3, baseline)) * 2.2 * progression).rounded()))
        let weights: [Float] = [0.28, 0.26, 0.24, 0.22]
        let sets = day == 30 ? [max(1, baseline)] : weights.map { max(2, Int((Float(total) * $0).rounded())) }
        return TrainingProgram(id: "challenge_30_day_\(day)", name: day == 30 ? "Day 30 · Final retest" : "Day \(day) · \(recovery ? "Recovery" : "Build")",
                               description: day == 30 ? "Complete one comfortable maximum set, then save your result." : "Follow the sets at your own pace. Rest when you need to.",
                               difficulty: recovery ? "Recovery" : "Challenge", sets: sets, restTimeSeconds: 45)
    }
}

public enum WorkoutPhase: String, Codable, Sendable { case running, rest, paused }

public struct WorkoutDraft: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var startedAt: Int64
    public var programID: String?
    public var name: String
    public var targets: [Int]
    public var completed: [Int]
    public var setIndex = 0
    public var currentReps = 0
    public var restSeconds: Int
    public var phase: WorkoutPhase = .running
    public var restEndsAt: Int64?
    public var pausedRestSeconds: Int?
    public var total: Int { completed.reduce(0, +) + currentReps }
    public var currentTarget: Int { targets.indices.contains(setIndex) ? targets[setIndex] : 0 }
    public var isLastSet: Bool { setIndex >= targets.count - 1 }

    public init(program: TrainingProgram? = nil, manualTarget: Int = 25, at: Int64 = Date().milliseconds) {
        id = UUID().uuidString; startedAt = at; programID = program?.id
        name = program?.name ?? "Quick workout"; targets = program?.sets ?? [max(1, manualTarget)]
        completed = []; restSeconds = program?.restTimeSeconds ?? 30
    }
    public mutating func adjust(by amount: Int) {
        guard phase == .running else { return }
        currentReps = min(max(0, 50_000 - completed.reduce(0, +)), max(0, currentReps + amount))
    }
    public mutating func addSet() {
        guard targets.count < 100, programID != "challenge_30_day_30" else { return }; targets.append(max(1, currentTarget))
    }
    /// Returns true when the last set is complete. The caller saves the session once, using id.
    public mutating func endSet(at now: Int64) -> Bool {
        guard phase == .running else { return false }
        if isLastSet { return true }
        completed.append(currentReps); currentReps = 0
        phase = .rest; restEndsAt = now + Int64(restSeconds) * 1000
        return false
    }
    public func remainingRest(at now: Int64) -> Int {
        if phase == .paused { return pausedRestSeconds ?? 0 }
        guard let end = restEndsAt else { return 0 }
        return max(0, Int(ceil(Double(end - now) / 1000)))
    }
    public mutating func skipRest() {
        guard phase == .rest else { return }
        setIndex += 1; phase = .running; restEndsAt = nil; currentReps = 0
    }
    public mutating func tick(at now: Int64) {
        if phase == .rest && remainingRest(at: now) == 0 { skipRest() }
    }
    public mutating func pause(at now: Int64) {
        guard phase != .paused else { return }
        pausedRestSeconds = phase == .rest ? remainingRest(at: now) : nil
        phase = .paused; restEndsAt = nil
    }
    public mutating func resume(at now: Int64) {
        guard phase == .paused else { return }
        if let remaining = pausedRestSeconds {
            phase = .rest; restEndsAt = now + Int64(remaining) * 1000
        } else { phase = .running }
        pausedRestSeconds = nil; tick(at: now)
    }
    public func session(at now: Int64) -> WorkoutSession? {
        let reps = (completed + [currentReps]).filter { $0 > 0 }
        guard !reps.isEmpty else { return nil }
        return WorkoutSession(id: id, timestamp: now, reps: reps, restTimeSeconds: restSeconds, programId: programID)
    }
}

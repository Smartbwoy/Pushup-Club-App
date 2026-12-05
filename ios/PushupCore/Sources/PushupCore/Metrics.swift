import Foundation

public struct DailyProgress: Equatable, Sendable {
    public let completed: Int
    public let target: Int
    public var fraction: Double { min(1, Double(completed) / Double(max(1, target))) }
    public var remaining: Int { max(0, target - completed) }
    public var bonus: Int { max(0, completed - target) }
}

public enum Metrics {
    public static func today(_ sessions: [WorkoutSession], now: Date = Date(), calendar: Calendar = .current) -> Int {
        sessions.filter { calendar.isDate($0.date, inSameDayAs: now) }.reduce(0) { $0 + $1.totalPushUps }
    }
    public static func weekly(_ sessions: [WorkoutSession], now: Date = Date(), calendar: Calendar = .current) -> Int {
        let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))!
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        return sessions.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.totalPushUps }
    }
    public static func streak(_ sessions: [WorkoutSession], plans: [DailyPlan], now: Date = Date(), calendar: Calendar = .current) -> Int {
        let days = Set(sessions.filter { $0.totalPushUps > 0 && $0.date <= now }.map { calendar.startOfDay(for: $0.date) })
        guard let earliest = days.min() else { return 0 }
        let scheduled = Set(plans.filter(\.isEnabled).map(\.dayOfWeek))
        var date = calendar.startOfDay(for: now), count = 0, seen = false
        for offset in 0..<3660 {
            if date < earliest { break }
            let isoWeekday = (calendar.component(.weekday, from: date) + 5) % 7 + 1
            let required = scheduled.isEmpty || scheduled.contains(isoWeekday)
            if days.contains(date) { count += 1; seen = true }
            else if required && (seen || offset != 0) { break }
            guard let prior = calendar.date(byAdding: .day, value: -1, to: date) else { break }; date = prior
        }
        return count
    }
    public static func maxDaily(_ sessions: [WorkoutSession], calendar: Calendar = .current) -> Int {
        Dictionary(grouping: sessions, by: { calendar.startOfDay(for: $0.date) })
            .values.map { $0.reduce(0) { $0 + $1.totalPushUps } }.max() ?? 0
    }
}

public struct Achievement: Identifiable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    public var symbol: String
    public var tier: String
    public var current: Int
    public var target: Int
    public var earned: Bool
    public var fraction: Double { min(1, Double(current) / Double(target)) }
    public static func evaluate(snapshot: AppSnapshot, now: Date = Date(), calendar: Calendar = .current) -> [Achievement] {
        let sessions = snapshot.sessions
        let streak = Metrics.streak(sessions, plans: snapshot.dailyPlans, now: now, calendar: calendar)
        let maxDay = Metrics.maxDaily(sessions, calendar: calendar)
        let best = sessions.map(\.totalPushUps).max() ?? 0
        let total = sessions.reduce(0) { $0 + $1.totalPushUps }
        let definitions: [(String, String, String, String, String, Int, Int)] = [
            ("first_workout", "First Steps", "Save your first workout", "checkmark.seal.fill", "Bronze", sessions.count, 1),
            ("daily_50", "50 in a Day", "Complete 50 reps in one day", "bolt.fill", "Bronze", maxDay, 50),
            ("streak_3", "3-Day Streak", "Train on 3 scheduled days in a row", "flame.fill", "Bronze", streak, 3),
            ("single_50", "Half Century", "Complete 50 reps in one workout", "figure.strengthtraining.traditional", "Silver", best, 50),
            ("streak_7", "7-Day Streak", "Train on 7 scheduled days in a row", "flame.fill", "Silver", streak, 7),
            ("daily_100", "100 in a Day", "Complete 100 reps in one day", "star.fill", "Gold", maxDay, 100),
            ("total_1000", "1,000 Club", "Reach 1,000 lifetime push-ups", "trophy.fill", "Gold", total, 1000),
            ("streak_30", "30-Day Iron", "Train on 30 scheduled days in a row", "medal.fill", "Platinum", streak, 30),
            ("daily_200", "200 in a Day", "Complete 200 reps in one day", "crown.fill", "Platinum", maxDay, 200)
        ]
        return definitions.map { id, title, detail, symbol, tier, current, target in
            Achievement(id: id, title: title, detail: detail, symbol: symbol, tier: tier,
                        current: min(current, target), target: target, earned: current >= target || snapshot.earnedBadgeIDs.contains(id))
        }
    }
}

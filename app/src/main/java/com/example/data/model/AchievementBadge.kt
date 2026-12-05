package com.example.data.model

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

enum class BadgeTier(val label: String, val rank: Int) {
    BRONZE("BRONZE", 1),
    SILVER("SILVER", 2),
    GOLD("GOLD", 3),
    PLATINUM("PLATINUM", 4)
}

data class AchievementBadge(
    val id: String,
    val title: String,
    val criteria: String,
    val shortHint: String,
    val iconKey: String,
    val tier: BadgeTier,
    val isEarned: Boolean,
    val currentValue: Int,
    val targetValue: Int,
    val unit: String
) {
    val progressFraction: Float
        get() = if (targetValue > 0) {
            (currentValue.toFloat() / targetValue.toFloat()).coerceIn(0f, 1f)
        } else 0f
}

object AchievementBadgeEvaluator {

    fun calculateMaxDailyPushUps(sessions: List<WorkoutSession>): Int {
        if (sessions.isEmpty()) return 0
        val sdf = SimpleDateFormat("yyyyMMdd", Locale.getDefault())
        return sessions
            .groupBy { sdf.format(Date(it.timestamp)) }
            .values
            .maxOfOrNull { daySessions -> daySessions.sumOf { it.totalPushUps } }
            ?: 0
    }

    fun evaluateBadges(
        sessions: List<WorkoutSession>,
        currentStreak: Int,
        completedGoalIds: Set<String> = emptySet()
    ): List<AchievementBadge> {
        val sessionCount = sessions.size
        val totalPushUps = sessions.sumOf { it.totalPushUps }
        val personalBestSession = sessions.maxOfOrNull { it.totalPushUps } ?: 0
        val maxDailyPushUps = calculateMaxDailyPushUps(sessions)
        val safeStreak = currentStreak.coerceAtLeast(0)

        val streak3Earned = safeStreak >= 3 || "goal_streak_3" in completedGoalIds
        val streak7Earned = safeStreak >= 7 || "goal_streak_7" in completedGoalIds
        val streak30Earned = safeStreak >= 30 || "goal_streak_30" in completedGoalIds

        val rawBadges = listOf(
            AchievementBadge(
                id = "first_workout",
                title = "First Steps",
                criteria = "Log your first push-up workout session.",
                shortHint = "1 session",
                iconKey = "verified",
                tier = BadgeTier.BRONZE,
                isEarned = sessionCount >= 1,
                currentValue = sessionCount.coerceAtMost(1),
                targetValue = 1,
                unit = "session"
            ),
            AchievementBadge(
                id = "daily_50",
                title = "50 in a Day",
                criteria = "Complete 50 or more push-ups within a single calendar day.",
                shortHint = "50 reps / day",
                iconKey = "bolt",
                tier = BadgeTier.BRONZE,
                isEarned = maxDailyPushUps >= 50,
                currentValue = maxDailyPushUps.coerceAtMost(50),
                targetValue = 50,
                unit = "reps/day"
            ),
            AchievementBadge(
                id = "streak_3",
                title = "3-Day Streak",
                criteria = "Train on 3 consecutive scheduled workout days.",
                shortHint = "3 day streak",
                iconKey = "fire",
                tier = BadgeTier.BRONZE,
                isEarned = streak3Earned,
                currentValue = if (streak3Earned) 3 else safeStreak.coerceAtMost(3),
                targetValue = 3,
                unit = "days"
            ),
            AchievementBadge(
                id = "single_50",
                title = "Half Century",
                criteria = "Complete 50 push-ups in a single workout session.",
                shortHint = "50 reps / session",
                iconKey = "fitness",
                tier = BadgeTier.SILVER,
                isEarned = personalBestSession >= 50,
                currentValue = personalBestSession.coerceAtMost(50),
                targetValue = 50,
                unit = "reps/set"
            ),
            AchievementBadge(
                id = "streak_7",
                title = "7-Day Streak",
                criteria = "Maintain your workout streak for 7 consecutive scheduled days.",
                shortHint = "7 day streak",
                iconKey = "fire",
                tier = BadgeTier.SILVER,
                isEarned = streak7Earned,
                currentValue = if (streak7Earned) 7 else safeStreak.coerceAtMost(7),
                targetValue = 7,
                unit = "days"
            ),
            AchievementBadge(
                id = "daily_100",
                title = "100 in a Day",
                criteria = "Log 100 or more push-ups in a single calendar day.",
                shortHint = "100 reps / day",
                iconKey = "premium",
                tier = BadgeTier.GOLD,
                isEarned = maxDailyPushUps >= 100,
                currentValue = maxDailyPushUps.coerceAtMost(100),
                targetValue = 100,
                unit = "reps/day"
            ),
            AchievementBadge(
                id = "total_1000",
                title = "1,000 Club",
                criteria = "Reach 1,000 lifetime push-ups across all workouts.",
                shortHint = "1,000 lifetime",
                iconKey = "trophy",
                tier = BadgeTier.GOLD,
                isEarned = totalPushUps >= 1000,
                currentValue = totalPushUps.coerceAtMost(1000),
                targetValue = 1000,
                unit = "reps"
            ),
            AchievementBadge(
                id = "streak_30",
                title = "30-Day Iron",
                criteria = "Stay consistent for a 30-day workout streak.",
                shortHint = "30 day streak",
                iconKey = "medal",
                tier = BadgeTier.PLATINUM,
                isEarned = streak30Earned,
                currentValue = if (streak30Earned) 30 else safeStreak.coerceAtMost(30),
                targetValue = 30,
                unit = "days"
            ),
            AchievementBadge(
                id = "daily_200",
                title = "200 in a Day",
                criteria = "Push past 200 push-ups in a single calendar day.",
                shortHint = "200 reps / day",
                iconKey = "trophy",
                tier = BadgeTier.PLATINUM,
                isEarned = maxDailyPushUps >= 200,
                currentValue = maxDailyPushUps.coerceAtMost(200),
                targetValue = 200,
                unit = "reps/day"
            )
        )

        return rawBadges.sortedWith(
            compareByDescending<AchievementBadge> { it.isEarned }
                .thenByDescending { if (it.isEarned) it.tier.rank.toFloat() else it.progressFraction }
                .thenBy { it.tier.rank }
        )
    }
}

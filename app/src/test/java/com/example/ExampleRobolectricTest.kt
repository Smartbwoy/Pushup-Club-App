package com.example

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertRangeInfoEquals
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextReplacement
import androidx.test.core.app.ApplicationProvider
import com.example.data.backup.BackupManager
import com.example.data.challenge.ThirtyDayChallengeState
import com.example.data.model.AchievementBadgeEvaluator
import com.example.data.model.DailyPlan
import com.example.data.model.UserPreferences
import com.example.data.model.WorkoutSession
import com.example.data.repository.WorkoutRepository
import com.example.data.tracking.ActiveWorkoutDraft
import com.example.data.tracking.ActiveWorkoutDraftStore
import com.example.ui.components.AchievementBadgesShowcase
import com.example.ui.screens.DailyTargetGoalDialog
import com.example.ui.screens.DailyTargetProgressCard
import com.example.ui.theme.MyApplicationTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class ExampleRobolectricTest {

    @get:Rule
    val composeTestRule = createComposeRule()

    @Test
    fun `read string from context`() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val appName = context.getString(R.string.app_name)
        assertEquals("Pushup Club", appName)
    }

    @Test
    fun `backup export and parse roundtrips user data including preferred counter mode and daily target`() {
        val prefs = UserPreferences(
            weeklyTarget = 175,
            voiceCoachEnabled = false,
            notificationsEnabled = true,
            hasCompletedOnboarding = true,
            experienceLevel = "Intermediate",
            preferredCounterMode = UserPreferences.COUNTER_MODE_CAMERA,
            dailyTarget = 40
        )
        val plans = listOf(DailyPlan(1, "Monday", true, "07:30", 50))
        val sessions = listOf(
            WorkoutSession(
                timestamp = 1700000000000L,
                totalPushUps = 42,
                setsCount = 3,
                repsListString = "15,14,13",
                restTimeSeconds = 30,
                programId = "beginner"
            )
        )
        val challenge = ThirtyDayChallengeState(
            isStarted = true,
            initialMaxReps = 18,
            completedDays = 7,
            finalMaxReps = 0
        )
        val multipliers = mapOf("beginner" to 1.2f)

        val json = BackupManager.exportToJson(prefs, plans, sessions, challenge, multipliers)
        val parsed = BackupManager.parseBackupJson(json)
        assertNotNull(parsed)
        assertEquals(175, parsed!!.preferences.weeklyTarget)
        assertEquals(40, parsed.preferences.dailyTarget)
        assertEquals("Intermediate", parsed.preferences.experienceLevel)
        assertEquals(UserPreferences.COUNTER_MODE_CAMERA, parsed.preferences.preferredCounterMode)
        assertEquals(1, parsed.dailyPlans.size)
        assertEquals("07:30", parsed.dailyPlans[0].workoutTime)
        assertEquals(1, parsed.sessions.size)
        assertEquals(42, parsed.sessions[0].totalPushUps)
        assertEquals(18, parsed.challengeState.initialMaxReps)
        assertEquals(7, parsed.challengeState.completedDays)
        assertEquals(1.2f, parsed.adaptiveMultipliers["beginner"] ?: 0f, 0.01f)
        assertNull(BackupManager.parseBackupJson("{not-valid-backup"))

        val legacyJsonWithoutDailyTarget = json.replace(Regex(",\\s*\"dailyTarget\"\\s*:\\s*\\d+"), "")
        val legacyParsed = BackupManager.parseBackupJson(legacyJsonWithoutDailyTarget)
        assertNotNull(legacyParsed)
        assertEquals(UserPreferences.DEFAULT_DAILY_TARGET, legacyParsed!!.preferences.dailyTarget)
    }

    @Test
    fun `active workout draft store persists and expires active workout state`() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val store = ActiveWorkoutDraftStore(context)
        store.clear()

        val now = 1_700_000_000_000L
        val draft = ActiveWorkoutDraft(
            workoutState = "RUNNING",
            activeProgramId = "beginner",
            activeSets = listOf(5, 5, 4),
            completedReps = listOf(5, 3, 0),
            currentSetIndex = 1,
            currentRepCount = 3,
            restEndTimeMillis = 0L,
            updatedAtMillis = now
        )
        store.saveDraft(draft)

        val restored = store.loadValidDraft(now + 60_000L)
        assertNotNull(restored)
        assertEquals("RUNNING", restored!!.workoutState)
        assertEquals("beginner", restored.activeProgramId)
        assertEquals(listOf(5, 3, 0), restored.completedReps)
        assertEquals(1, restored.currentSetIndex)
        assertEquals(3, restored.currentRepCount)

        // Expired after 4 hours -> returns null cleanly
        assertNull(store.loadValidDraft(now + 4L * 60L * 60L * 1000L))
    }

    @Test
    fun `daily target card displays progress and allows updating goal via dialog`() {
        composeTestRule.setContent {
            MyApplicationTheme {
                var dailyGoal by remember { mutableIntStateOf(30) }
                var showDialog by remember { mutableStateOf(false) }
                val progress = WorkoutRepository.calculateDailyProgress(
                    todayPushUps = 15,
                    dailyTarget = dailyGoal
                )
                DailyTargetProgressCard(
                    progress = progress,
                    onEditTarget = { showDialog = true }
                )
                if (showDialog) {
                    DailyTargetGoalDialog(
                        currentTarget = dailyGoal,
                        onDismiss = { showDialog = false },
                        onSave = { updated ->
                            dailyGoal = updated
                            showDialog = false
                        }
                    )
                }
            }
        }

        composeTestRule.waitForIdle()
        composeTestRule.onNodeWithTag("daily_target_card").assertIsDisplayed()
        composeTestRule.onNodeWithTag("daily_target_progress_bar")
            .assertIsDisplayed()
            .assertRangeInfoEquals(ProgressBarRangeInfo(0.5f, 0f..1f))
        composeTestRule.onNodeWithText("50% COMPLETED").assertIsDisplayed()
        composeTestRule.onNodeWithText("50% of daily goal").assertIsDisplayed()
        composeTestRule.onNodeWithText("/ 30 reps").assertIsDisplayed()

        composeTestRule.onNodeWithTag("edit_daily_target_button").performClick()
        composeTestRule.waitForIdle()
        composeTestRule.onNodeWithTag("daily_target_input").performTextReplacement("60")
        composeTestRule.onNodeWithTag("save_daily_target_button").performClick()
        composeTestRule.waitForIdle()

        composeTestRule.onNodeWithTag("daily_target_progress_bar")
            .assertRangeInfoEquals(ProgressBarRangeInfo(0.25f, 0f..1f))
        composeTestRule.onNodeWithText("/ 60 reps").assertIsDisplayed()
        composeTestRule.onNodeWithText("25% COMPLETED").assertIsDisplayed()
        composeTestRule.onNodeWithText("25% of daily goal").assertIsDisplayed()
        composeTestRule.onNodeWithText("45 left today").assertIsDisplayed()
    }

    @Test
    fun `achievement badges showcase renders earned badges and opens detail dialog`() {
        val now = 1_700_000_000_000L
        val badges = AchievementBadgeEvaluator.evaluateBadges(
            sessions = listOf(
                WorkoutSession(totalPushUps = 55, setsCount = 3, repsListString = "20,20,15", restTimeSeconds = 30, timestamp = now),
                WorkoutSession(totalPushUps = 50, setsCount = 3, repsListString = "20,15,15", restTimeSeconds = 30, timestamp = now + 3_600_000L)
            ),
            currentStreak = 7
        )

        composeTestRule.setContent {
            MyApplicationTheme {
                AchievementBadgesShowcase(badges = badges)
            }
        }

        composeTestRule.waitForIdle()
        composeTestRule.onNodeWithTag("achievement_badges_showcase").assertIsDisplayed()
        composeTestRule.onNodeWithTag("earned_badges_count_pill").assertIsDisplayed()
        composeTestRule.onNodeWithText("6 / 9 EARNED").assertIsDisplayed()
        composeTestRule.onNodeWithTag("achievement_badges_row")
            .performScrollToNode(hasTestTag("badge_card_streak_7"))
        composeTestRule.onNodeWithText("7-Day Streak").assertIsDisplayed()

        composeTestRule.onNodeWithTag("achievement_badges_row")
            .performScrollToNode(hasTestTag("badge_card_daily_100"))
        composeTestRule.onNodeWithText("100 in a Day").assertIsDisplayed()
        composeTestRule.onNodeWithTag("badge_card_daily_100").performClick()
        composeTestRule.waitForIdle()
        composeTestRule.onNodeWithTag("badge_detail_dialog").assertIsDisplayed()
        composeTestRule.onNodeWithText("Log 100 or more push-ups in a single calendar day.").assertIsDisplayed()

        composeTestRule.onNodeWithTag("badge_detail_close_button").performClick()
        composeTestRule.waitForIdle()
        composeTestRule.onNodeWithTag("badge_detail_dialog").assertDoesNotExist()
    }
}

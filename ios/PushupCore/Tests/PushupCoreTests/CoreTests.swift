import XCTest
@testable import PushupCore

final class CoreTests: XCTestCase {
    var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Jamaica")!; return cal
    }
    func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    func testSevenDayWindowUsesCalendarDaysAndExcludesFutureDays() {
        let now = date("2026-12-05T17:00:00Z")
        let sessions = [
            WorkoutSession(timestamp: date("2026-11-28T23:59:00Z").milliseconds, reps: [100]),
            WorkoutSession(timestamp: date("2026-11-29T05:00:00Z").milliseconds, reps: [10]),
            WorkoutSession(timestamp: now.milliseconds, reps: [20]),
            WorkoutSession(timestamp: date("2026-12-06T05:00:00Z").milliseconds, reps: [100])
        ]
        XCTAssertEqual(Metrics.weekly(sessions, now: now, calendar: calendar), 30)
        XCTAssertEqual(Metrics.today(sessions, now: now, calendar: calendar), 20)
    }
    func testStreakPreservesRestDaysAndBreaksOnMissedScheduledDay() {
        let sessions = ["2026-11-30T17:00:00Z", "2026-12-02T17:00:00Z", "2026-12-04T17:00:00Z"].map { WorkoutSession(timestamp: date($0).milliseconds, reps: [10]) }
        XCTAssertEqual(Metrics.streak(sessions, plans: DailyPlan.defaults, now: date("2026-12-05T17:00:00Z"), calendar: calendar), 3)
        XCTAssertEqual(Metrics.streak(sessions, plans: DailyPlan.defaults, now: date("2026-12-08T17:00:00Z"), calendar: calendar), 0)
    }
    func testStreakUsesDSTCalendarArithmetic() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/New_York")!
        let sessions = ["2026-10-31T16:00:00Z", "2026-11-01T17:00:00Z", "2026-11-02T17:00:00Z"].map { WorkoutSession(timestamp: date($0).milliseconds, reps: [5]) }
        XCTAssertEqual(Metrics.streak(sessions, plans: [], now: date("2026-11-02T18:00:00Z"), calendar: cal), 3)
    }
    func testDailyProgressCapsRingAndRetainsBonus() {
        let p = DailyProgress(completed: 40, target: 25)
        XCTAssertEqual(p.fraction, 1); XCTAssertEqual(p.bonus, 15); XCTAssertEqual(p.remaining, 0)
    }
    func testWorkoutRestPauseResumeAndFinalSessionDoNotDuplicateSets() {
        var draft = WorkoutDraft(program: TrainingProgram.programs[0], at: 0)
        draft.adjust(by: 5); XCTAssertFalse(draft.endSet(at: 1000))
        draft.adjust(by: 8); XCTAssertEqual(draft.total, 5) // counting is disabled during rest.
        draft.pause(at: 11_000); XCTAssertEqual(draft.remainingRest(at: 100_000), 35)
        draft.resume(at: 100_000); draft.tick(at: 135_000)
        XCTAssertEqual(draft.setIndex, 1); XCTAssertEqual(draft.phase, .running)
        draft.adjust(by: 4)
        XCTAssertEqual(draft.session(at: 140_000)?.reps, [5, 4])
        XCTAssertEqual(draft.session(at: 140_000)?.id, draft.id)
    }
    func testEmptyWorkoutCannotBecomeSessionAndUndoCannotGoNegative() {
        var draft = WorkoutDraft(); draft.adjust(by: -1)
        XCTAssertNil(draft.session(at: 0)); XCTAssertEqual(draft.currentReps, 0)
    }
    func testRepCountLimitAndEndLastSet() {
        var draft = WorkoutDraft(); draft.adjust(by: 100_000)
        XCTAssertEqual(draft.total, 50_000); XCTAssertTrue(draft.endSet(at: 0))
        XCTAssertEqual(draft.session(at: 1)?.totalPushUps, 50_000)
    }
    func testAdaptiveProgramsMatchAndroidRoundingAndBounds() {
        let program = TrainingProgram.programs[0]
        XCTAssertEqual(program.adapted(multiplier: 1.1).sets, [6, 6, 5, 5, 4])
        XCTAssertEqual(program.adapted(multiplier: 0.9).sets, [4, 4, 3, 3, 2])
        XCTAssertEqual(TrainingProgram.nextMultiplier(current: 2, target: 20, completed: 24), 2)
        XCTAssertEqual(TrainingProgram.nextMultiplier(current: 0.6, target: 20, completed: 5), 0.6)
    }
    func testTrainingCatalogMatchesAndroidContractFixture() throws {
        struct Program: Decodable { let id: String; let sets: [Int]; let restTimeSeconds: Int }
        let url = Bundle.module.url(forResource: "android-programs", withExtension: "json", subdirectory: "Fixtures")!
        let programs = try JSONDecoder().decode([Program].self, from: Data(contentsOf: url))
        XCTAssertEqual(programs.count, TrainingProgram.programs.count)
        for expected in programs {
            let actual = try XCTUnwrap(TrainingProgram.programs.first { $0.id == expected.id })
            XCTAssertEqual(actual.sets, expected.sets); XCTAssertEqual(actual.restTimeSeconds, expected.restTimeSeconds)
        }
    }
    func testChallengeOnlyAdvancesCurrentDayAndRetestIsOneSet() {
        var challenge = ChallengeState(); challenge.start(baseline: 10)
        challenge.record(programID: "challenge_30_day_2", reps: 20)
        XCTAssertEqual(challenge.completedDays, 0)
        challenge.record(programID: "challenge_30_day_1", reps: 20)
        challenge.record(programID: "challenge_30_day_1", reps: 20)
        XCTAssertEqual(challenge.completedDays, 1)
        XCTAssertEqual(TrainingProgram.challenge(baseline: 10, day: 30).sets, [10])
        var retest = WorkoutDraft(program: TrainingProgram.challenge(baseline: 10, day: 30))
        retest.addSet(); XCTAssertEqual(retest.targets.count, 1)
        XCTAssertLessThan(TrainingProgram.challenge(baseline: 10, day: 5).total, TrainingProgram.challenge(baseline: 10, day: 4).total)
    }
    func testBadgesRemainEarnedAfterStreakBreaks() {
        var state = AppSnapshot(); state.earnedBadgeIDs.insert("streak_7")
        XCTAssertTrue(Achievement.evaluate(snapshot: state).first { $0.id == "streak_7" }!.earned)
        state.sessions = [WorkoutSession(reps: [50, 50])]
        XCTAssertTrue(Achievement.evaluate(snapshot: state).first { $0.id == "daily_100" }!.earned)
    }
    func testOpticalCounterCountdownCalibrationCooldownAndRecovery() {
        var detector = OpticalRepDetector()
        XCTAssertEqual(detector.process(luminance: 180, at: 0).countdown, 2)
        for frame in 0..<8 { _ = detector.process(luminance: 180, at: 2000 + Int64(frame) * 50) }
        XCTAssertTrue(detector.isCalibrated)
        XCTAssertTrue(detector.process(luminance: 70, at: 2500).repDetected)
        XCTAssertFalse(detector.process(luminance: 70, at: 3100).repDetected)
        _ = detector.process(luminance: 180, at: 3200)
        XCTAssertTrue(detector.process(luminance: 70, at: 3300).repDetected)
        detector.reset(); XCTAssertFalse(detector.isCalibrated)
    }
    func testOpticalCounterWarnsInLowLight() {
        var detector = OpticalRepDetector()
        XCTAssertTrue(detector.process(luminance: 10, at: 0).tooDark)
    }
    func testProximityRequiresFarNearTransitionAndDoesNotCountHeldNear() {
        var detector = ProximityRepDetector()
        XCTAssertFalse(detector.process(isNear: true, at: 0))
        XCTAssertFalse(detector.process(isNear: false, at: 100))
        XCTAssertTrue(detector.process(isNear: true, at: 200))
        XCTAssertFalse(detector.process(isNear: true, at: 1000))
    }
    func testAndroidBackupFixtureImportsHistoryAndDefaults() throws {
        let url = Bundle.module.url(forResource: "android-v1", withExtension: "json", subdirectory: "Fixtures")!
        let state = try BackupCodec.decode(Data(contentsOf: url))
        XCTAssertEqual(state.sessions.first?.reps, [5, 5, 4])
        XCTAssertEqual(state.sessions.first?.timestamp, 1_796_481_600_000)
        XCTAssertEqual(state.preferences.dailyTarget, 25)
        XCTAssertEqual(state.thirtyDayChallenge.completedDays, 2)
        XCTAssertEqual(state.dailyPlans.count, 7)
    }
    func testBackupRoundTripKeepsIDsAndChallenge() throws {
        var state = AppSnapshot(); state.sessions = [WorkoutSession(reps: [10, 15])]
        state.thirtyDayChallenge.start(baseline: 8); state.earnedBadgeIDs = ["first_workout"]
        let restored = try BackupCodec.decode(BackupCodec.encode(state))
        XCTAssertEqual(restored.sessions, state.sessions)
        XCTAssertEqual(restored.thirtyDayChallenge, state.thirtyDayChallenge)
        XCTAssertEqual(restored.earnedBadgeIDs, state.earnedBadgeIDs)
    }
    func testBackupRejectsFutureFormatAndInconsistentTotals() throws {
        var state = AppSnapshot(); state.sessions = [WorkoutSession(reps: [5])]
        var json = try JSONSerialization.jsonObject(with: BackupCodec.encode(state)) as! [String: Any]
        json["formatVersion"] = 2
        XCTAssertThrowsError(try BackupCodec.decode(JSONSerialization.data(withJSONObject: json)))
        json["formatVersion"] = 1
        var sessions = json["sessions"] as! [[String: Any]]; sessions[0]["totalPushUps"] = 500
        json["sessions"] = sessions
        XCTAssertThrowsError(try BackupCodec.decode(JSONSerialization.data(withJSONObject: json)))
        XCTAssertThrowsError(try BackupCodec.decode(Data("{}".utf8)))
        XCTAssertThrowsError(try BackupCodec.decode(Data(repeating: 0, count: BackupCodec.maximumBytes + 1)))
    }
    func testInviteLinksAndCodesAreStrictlyParsed() {
        XCTAssertEqual(InviteCode.parse("pushupclub://join?code=ABC234"), "ABC234")
        XCTAssertEqual(InviteCode.parse("pushupclub://join/abc234"), "ABC234")
        XCTAssertEqual(InviteCode.parse(" abc234 "), "ABC234")
        XCTAssertNil(InviteCode.parse("https://evil.example/ABC234"))
        XCTAssertNil(InviteCode.parse("ABC-234")); XCTAssertNil(InviteCode.parse("ABＣ234"))
        XCTAssertEqual(InviteCode.make().count, 6)
    }
}

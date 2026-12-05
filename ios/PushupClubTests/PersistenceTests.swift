import XCTest
import PushupCore
@testable import PushupClub

@MainActor
final class PersistenceTests: XCTestCase {
    private func temporary() -> SnapshotPersistence {
        SnapshotPersistence(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }
    func testWorkoutIsPersistedOnceAndResumesPausedAfterRelaunch() throws {
        let persistence = temporary(); defer { try? FileManager.default.removeItem(at: persistence.directory) }
        let store = AppStore(persistence: persistence, writesWidget: false)
        store.update { $0.draft = WorkoutDraft() }; store.updateDraft { $0.adjust(by: 5) }
        let relaunched = AppStore(persistence: persistence, writesWidget: false)
        XCTAssertEqual(relaunched.snapshot.draft?.phase, .paused)
        XCTAssertEqual(relaunched.snapshot.draft?.currentReps, 5)
        XCTAssertTrue(relaunched.saveWorkout()); XCTAssertFalse(relaunched.saveWorkout())
        XCTAssertEqual(try persistence.load().sessions.count, 1)
        XCTAssertEqual(try persistence.load().sessions.first?.totalPushUps, 5)
    }
    func testImportWritesSafetyCopyAndKeepsNicknameAndNotificationConsent() throws {
        let persistence = temporary(); defer { try? FileManager.default.removeItem(at: persistence.directory) }
        let store = AppStore(persistence: persistence, writesWidget: false)
        store.update { $0.sessions = [WorkoutSession(reps: [9])]; $0.clubNickname = "Miguel" }
        var incoming = AppSnapshot(); incoming.sessions = [WorkoutSession(reps: [20])]; incoming.preferences.notificationsEnabled = true
        XCTAssertTrue(store.restore(incoming))
        XCTAssertEqual(store.snapshot.sessions.first?.totalPushUps, 20)
        XCTAssertEqual(store.snapshot.clubNickname, "Miguel")
        XCTAssertFalse(store.snapshot.preferences.notificationsEnabled)
        let safety = try BackupCodec.decode(Data(contentsOf: persistence.safetyURL))
        XCTAssertEqual(safety.sessions.first?.totalPushUps, 9)
    }
    func testUnreadableStoreIsNeverSilentlyOverwritten() throws {
        let persistence = temporary(); defer { try? FileManager.default.removeItem(at: persistence.directory) }
        let original = Data("invalid JSON".utf8); try persistence.write(original, to: persistence.stateURL)
        let store = AppStore(persistence: persistence, writesWidget: false)
        XCTAssertTrue(store.recoveryRequired)
        XCTAssertFalse(store.update { $0.sessions.append(WorkoutSession(reps: [10])) })
        XCTAssertEqual(try Data(contentsOf: persistence.stateURL), original)
    }
    func testDiskWriteFailureDoesNotClaimWorkoutWasSaved() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("file rather than a directory".utf8).write(to: root)
        let store = AppStore(persistence: SnapshotPersistence(directory: root), writesWidget: false)
        XCTAssertFalse(store.update { $0.sessions = [WorkoutSession(reps: [8])] })
        XCTAssertTrue(store.snapshot.sessions.isEmpty); XCTAssertNotNil(store.message)
    }
    func testInterruptionStopsCountingEvenWhenPauseCannotBeWrittenToDisk() throws {
        let persistence = temporary(); defer { try? FileManager.default.removeItem(at: persistence.directory) }
        let store = AppStore(persistence: persistence, writesWidget: false)
        let controller = WorkoutController(store: store)
        controller.start(); controller.showPanel(); controller.count()
        XCTAssertEqual(store.snapshot.draft?.currentReps, 1)
        try FileManager.default.removeItem(at: persistence.directory)
        try Data("storage unavailable".utf8).write(to: persistence.directory)
        controller.pause(); controller.count()
        XCTAssertFalse(controller.running)
        XCTAssertEqual(store.snapshot.draft?.currentReps, 1)
        XCTAssertNotNil(store.message)
    }
}

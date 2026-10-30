import Testing
@testable import ContentCollectionsCore

@Suite struct OwnedCleanupTests {
    @Test func SOURCE_CLEANUP_CORE_001_failedOwnedWorkRemainsQuarantinedUntilReturn() throws {
        let main = _ContentBudgetLedger(policy:.defaults(for:.read),phase:.reading)
        let first = main.observe(.sourceDataRejected)
        let cleanup = try main.beginCleanup()
        #expect(cleanup.finish(.failed,pendingNative:false,pendingOwnedWork:true) == .failed)
        #expect(main.snapshot().primary == first)
        #expect(main.snapshot().secondary.last?.code == .cleanupFailed)
        #expect(main.snapshot().controlState == .quarantined)
        cleanup.ownedWorkReturned(); cleanup.ownedWorkReturned()
        #expect(main.snapshot().controlState == .quiescent)
        #expect(cleanup.finish(.completed,pendingNative:false) == .failed)
    }
    @Test func SOURCE_CLEANUP_CORE_002_ownedReturnCannotReleaseNativeQuarantine() throws {
        let main = _ContentBudgetLedger(policy:.defaults(for:.read),phase:.reading)
        let cleanup = try main.beginCleanup()
        #expect(cleanup.finish(.failed,pendingNative:true,pendingOwnedWork:true) == .timedOut)
        cleanup.ownedWorkReturned()
        #expect(main.snapshot().controlState == .quarantined)
    }
}

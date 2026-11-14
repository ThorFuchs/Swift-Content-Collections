import ContentCollectionsCore
import ContentCollectionsAcquisition
import JSON

/// Fixed format selection for this concrete private route. The identifier is
/// not a registered implementation-revision or completed decoder receipt.
package enum _ContentMemoryJSONProfile: String, Sendable {
    case documentV1 = "json-document-v1"
    case documentV2 = "json-document-v2"
}
private final class RootRecordIdentity: Sendable {}

/// A provisional root selection. The record, underlying native JSON region and
/// local attempt stay live together; this cannot certify a source envelope.
package final class _ContentMemoryJSONRootRecord: _ContentMemoryRecordOwner {
    private let decoded: _ContentJSONDocumentValue
    package let profileRegistration: _ContentMemoryJSONRegistry?
    package let effectiveOptionsRevision: [UInt8]?
    fileprivate let identity = RootRecordIdentity()
    private let attempt: _ContentMemorySourceAttempt
    private let region: _ContentResidentRegion
    /// Copying this handle retains the actual admitted decoder region. A native
    /// JSON value copied out of it is a plain host-owned value export.
    package var retainedValue: _ContentJSONDocumentValue { decoded }
    package var value: JSON { decoded.value }
    package var attemptID: ContentSourceAttemptID { attempt.attemptID }
    package var locator: ContentSourceRecordLocator { .documentRoot }
    package var formatProfile: _ContentMemoryJSONProfile {
        _ContentJSONEngineProfile.selected == .legacy ? .documentV1 : .documentV2
    }
    package var providerProfile: _ContentMemoryProviderProfile { attempt.grant.profile }
    package var sequence: UInt64 { 0 }
    fileprivate init(decoded: _ContentJSONDocumentValue, attempt: _ContentMemorySourceAttempt,
                     region: _ContentResidentRegion, registration: _ContentMemoryJSONRegistry?, effectiveOptionsRevision: [UInt8]?) {
        self.decoded = decoded; self.attempt = attempt; self.region = region; self.profileRegistration = registration
        self.effectiveOptionsRevision = effectiveOptionsRevision
    }
    package func belongs(to other: _ContentMemorySourceAttempt) -> Bool { attempt === other }
}

/// A finite observation created only after this extractor has drained its one
/// actual document and finalized its actual provider. It is not a source
/// envelope, an authorization grant, or proof of cross-source consistency.
package final class _ContentMemoryJSONRootCompletion: Sendable {
    private let attempt: _ContentMemorySourceAttempt
    private let identity: RootRecordIdentity
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    private let summary: _ContentMemoryByteSummary
    private let terminalEvidence: _ContentMemoryReadTerminalEvidence?
    package var attemptID: ContentSourceAttemptID { attempt.attemptID }
    package var bytes: UInt64 { summary.bytes }
    package var units: UInt64 { summary.units }
    package var observedBlob: ContentBlobID? { summary.observedBlob }
    fileprivate var expectedMemoryBytes: UInt64 { attempt.memoryByteCount }
    package var decodedDocuments: UInt64 { 1 }
    package var selectedRecords: UInt64 { 1 }
    package var declaredConsistency: ContentSourceSpecification.ConsistencyRequirement? { attempt.consistency }
    package var hasTerminalStageEvidence: Bool { terminalEvidence != nil }
    fileprivate init(attempt: _ContentMemorySourceAttempt, identity: RootRecordIdentity, region: _ContentResidentRegion,
                     budget: _ContentBudgetLedger, summary: _ContentMemoryByteSummary,
                     terminalEvidence: _ContentMemoryReadTerminalEvidence?) {
        self.attempt = attempt; self.identity = identity; self.region = region; self.budget = budget
        self.summary = summary; self.terminalEvidence = terminalEvidence
    }
    /// Matching is an operation under the original ledger, not authority to
    /// reissue the observation or turn it into a source envelope.
    package func verify(record: _ContentMemoryJSONRootRecord, budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.acquisition) }
        do {
            try region.check(budget:receiving); try receiving.checkCancellation()
            try receiving.charge(.operations,amount:1); try receiving.charge(.workUnits,amount:1)
            guard record.belongs(to:attempt) && record.identity === identity && record.sequence == 0 else {
                throw receiving.observe(.evidenceMismatch,phase:.acquisition)
            }
            if let terminalEvidence {
                try terminalEvidence.provider.verify(attempt:attempt,budget:receiving)
                try terminalEvidence.decoder.verify(attemptID:attempt.attemptID,budget:receiving)
                try receiving.charge(.workUnits,amount:32); try receiving.checkCancellation()
                guard record.effectiveOptionsRevision == terminalEvidence.decoder.effectiveOptionsRevision else {
                    throw receiving.observe(.evidenceMismatch,phase:.acquisition)
                }
            }
            try receiving.checkCancellation()
        } catch {
            if let f = error as? ContentFailure { throw receiving.forward(f) }
            if let f = error as? ContentBudgetFailure { throw receiving.forward(f.failure) }
            if error is CancellationError { throw receiving.observe(.cancelled,phase:.acquisition) }
            throw receiving.observe(.upstreamFailure,phase:.acquisition)
        }
    }
}

/// Finite coverage of the exact memory buffer captured at attempt creation.
/// This is not a public coverage receipt, source envelope or snapshot proof.
package final class _ContentMemoryJSONRootCoverage: _ContentSourceSessionObservation {
    private let completion: _ContentMemoryJSONRootCompletion
    private let record: _ContentMemoryJSONRootRecord
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    package var attemptID: ContentSourceAttemptID { completion.attemptID }
    package var observedBlob: ContentBlobID? { completion.observedBlob }
    package var sourceBytes: UInt64 { completion.bytes }
    package var providerUnits: UInt64 { completion.units }
    package var visitedDocuments: UInt64 { completion.decodedDocuments }
    package var selectedRecords: UInt64 { completion.selectedRecords }
    package var declaredConsistency: ContentSourceSpecification.ConsistencyRequirement? { completion.declaredConsistency }
    package var hasTerminalStageEvidence: Bool { completion.hasTerminalStageEvidence }
    private init(completion: _ContentMemoryJSONRootCompletion, record: _ContentMemoryJSONRootRecord,
                 region: _ContentResidentRegion, budget: _ContentBudgetLedger) {
        self.completion = completion; self.record = record; self.region = region; self.budget = budget
    }
    package static func validate(completion: _ContentMemoryJSONRootCompletion,
                                 record: _ContentMemoryJSONRootRecord,
                                 budget: _ContentBudgetLedger) throws -> Self {
        do {
            try completion.verify(record:record,budget:budget)
            guard completion.bytes == completion.expectedMemoryBytes,
                  completion.decodedDocuments == 1, completion.selectedRecords == 1 else {
                throw budget.observe(.sourceCoverageUnsatisfied,phase:.acquisition)
            }
            let region = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
            try region.check(budget:budget); try completion.verify(record:record,budget:budget)
            try budget.checkCancellation()
            return .init(completion:completion,record:record,region:region,budget:budget)
        } catch {
            if let f = error as? ContentFailure { throw budget.forward(f) }
            if let f = error as? ContentBudgetFailure { throw budget.forward(f.failure) }
            if error is CancellationError { throw budget.observe(.cancelled,phase:.acquisition) }
            throw budget.observe(.upstreamFailure,phase:.acquisition)
        }
    }
    package func verify(record: _ContentMemoryJSONRootRecord, budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.acquisition) }
        do {
            try region.check(budget:receiving)
            try completion.verify(record:record,budget:receiving)
            guard self.record === record else { throw receiving.observe(.evidenceMismatch,phase:.acquisition) }
            try receiving.checkCancellation()
        } catch {
            if let f = error as? ContentFailure { throw receiving.forward(f) }
            if let f = error as? ContentBudgetFailure { throw receiving.forward(f.failure) }
            if error is CancellationError { throw receiving.observe(.cancelled,phase:.acquisition) }
            throw receiving.observe(.upstreamFailure,phase:.acquisition)
        }
    }
    /// A session handoff checks the actual retained completion and record,
    /// including their attempt and terminal-stage owners, before accepting it.
    package func verify(header: ContentSourceHeader, budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget, header.attemptID == completion.attemptID else {
            throw receiving.observe(.evidenceMismatch,phase:.acquisition)
        }
        try verify(record:record,budget:receiving)
    }
}

/// A private one-root extractor over the actual named memory JSON read owner.
/// Returning a record is provisional. Even local counts require decoder EOF and
/// actual provider finalization. No grant, public receipt or envelope is issued.
package actor _ContentMemoryJSONRootExtractor {
    private enum State { case ready, reading, yielded, draining, exhausted, finishing, finished, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private var emittedIdentity: RootRecordIdentity?
    private let reader: _ContentMemoryJSONReadOwner
    private let registration: _ContentMemoryJSONRegistry?
    private let attempt: _ContentMemorySourceAttempt
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    private let evidenceRequired: Bool
    #if DEBUG
    private var afterRead: (@Sendable () async -> Void)?
    private var afterFinish: (@Sendable () async -> Void)?
    package func _setAfterRead(_ hook: (@Sendable () async -> Void)?) { afterRead = hook }
    package func _setAfterFinish(_ hook: (@Sendable () async -> Void)?) { afterFinish = hook }
    #endif
    package init(attempt: _ContentMemorySourceAttempt, budget: _ContentBudgetLedger, registration: _ContentMemoryJSONRegistry? = nil,
                 accountStages: Bool = false) throws {
        self.budget = budget
        self.evidenceRequired = accountStages
        try attempt.check(budget:budget); try registration?.check(budget:budget)
        let region = try _ContentResidentRegion.admit(bytes:1024,lifetime:.init(onRelease:{}),budget:budget)
        if accountStages { try budget.charge(.stages,amount:1) } // actual decoder stage
        let reader = try _ContentMemoryJSONReadOwner(attempt:attempt,budget:budget,evidenceRequired:accountStages)
        try region.check(budget:budget); try budget.checkCancellation()
        self.attempt = attempt; self.reader = reader; self.region = region; self.registration = registration
    }
    private func map(_ error: Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled,phase:.acquisition) }
        return budget.observe(.upstreamFailure,phase:.acquisition)
    }
    private func check(_ expected: State) throws {
        switch (state,expected) {
        case (.reading,.reading),(.draining,.draining),(.finishing,.finishing):
            try region.check(budget:budget); try attempt.check(budget:budget); try budget.checkCancellation()
        case (.failed(let cause),_): throw cause
        default: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        }
    }
    package func next() async throws -> _ContentMemoryJSONRootRecord? {
        let first: Bool
        switch state {
        case .ready: first = true; state = .reading
        case .yielded: first = false; state = .draining
        case .reading,.draining,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .exhausted:
            do { try region.check(budget:budget); try budget.checkCancellation(); try budget.charge(.workUnits,amount:1); return nil }
            catch { let cause=map(error); state = .failed(cause); throw cause }
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let cause): throw cause
        }
        let expected: State = first ? .reading : .draining
        do {
            try check(expected); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let decoded = try await reader.next(); try check(expected)
            #if DEBUG
            if let hook = afterRead { await hook(); try check(expected) }
            #endif
            if first {
                guard let decoded else { throw budget.observe(.incompleteSourceInput,phase:.acquisition) }
                let owned = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
                let effective = try registration.map { _ in
                    try _ContentJSONDocumentProfile.effectiveRevision(limits:decoded.effectiveLimits,budget:budget)
                }
                try owned.check(budget:budget); try check(expected)
                let record = _ContentMemoryJSONRootRecord(decoded:decoded,attempt:attempt,region:owned,
                                                          registration:registration,effectiveOptionsRevision:effective)
                emittedIdentity = record.identity; state = .yielded; return record
            }
            guard decoded == nil else { throw budget.observe(.invalidSourceReport,phase:.acquisition) }
            state = .exhausted; return nil
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); await reader.abort(); throw cause
        }
    }
    package func finish() async throws -> _ContentMemoryJSONRootCompletion {
        switch state {
        case .ready,.yielded: throw ContentFailure(code:.sourceNotExhausted,phase:.acquisition)
        case .reading,.draining,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let cause): throw cause
        case .exhausted: break
        }
        state = .finishing
        do {
            try check(.finishing); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let owned = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
            try owned.check(budget:budget); try check(.finishing)
            let result = try await reader.finish(); try check(.finishing)
            let terminalEvidence: _ContentMemoryReadTerminalEvidence?
            if evidenceRequired { terminalEvidence = try await reader.takeTerminalEvidence(); try check(.finishing) }
            else { terminalEvidence = nil }
            #if DEBUG
            if let hook = afterFinish { await hook(); try check(.finishing) }
            #endif
            try owned.check(budget:budget); try check(.finishing)
            guard let identity = emittedIdentity else { throw budget.observe(.accountingFailure,phase:.acquisition) }
            let completion = _ContentMemoryJSONRootCompletion(attempt:attempt,identity:identity,region:owned,budget:budget,
                                                              summary:result,terminalEvidence:terminalEvidence)
            state = .finished; return completion
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); await reader.abort(); throw cause
        }
    }
    package func abort() async {
        switch state {
        case .finished,.aborted: return
        case .failed: await reader.abort()
        case .ready,.reading,.yielded,.draining,.exhausted,.finishing:
            if let cause = budget.snapshot().primary { state = .failed(cause) } else { state = .aborted }
            await reader.abort()
        }
    }
}

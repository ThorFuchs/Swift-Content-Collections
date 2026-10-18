// Builtin vocabulary from the immutable S14 catalogue. No arbitrary error text is retained.
import JSON

public enum ContentFailureCategory: String, Sendable, CaseIterable {
    case usage
    case configuration
    case dependency
    case authorization
    case capability
    case data
    case resource
    case cancellation
    case conflict
    case integrity
    case io
    case internalFailure
}

public enum ContentOperationPhase: String, Sendable, CaseIterable {
    case admission
    case acquisition
    case decoding
    case extraction
    case materialization
    case schema
    case semantics
    case representation
    case sealing
    case activation
    case reading
    case exposure
    case projection
    case rendering
    case export
    case output
    case verification
    case maintenance
    case cleanup
}

public enum ContentFailureCode: String, Sendable, CaseIterable {
    case wrongValueKind
    case wrongRootMode
    case stableIdentityUnavailable
    case unknownRepresentation
    case representationUnavailable
    case generationMismatch
    case artifactIntegrityFailure
    case readScopeClosed
    case noActiveGeneration
    case readLimitExceeded
    case cancelled
    case sourceNotExhausted
    case concurrentSourceOperation
    case sourceSessionFinished
    case sourceSessionAborted
    case invalidSourceReport
    case stalledAdapter
    case incompatibleAdapterProfile
    case unsupportedSourceKind
    case incompleteSourceInput
    case extractionIncomplete
    case sourceConsistencyUnsatisfied
    case sourceCoverageUnsatisfied
    case sourcePermissionDenied
    case sourceLimitExceeded
    case unsupportedRepresentationProfile
    case candidateClosed
    case concurrentCandidateOperation
    case evidenceMismatch
    case artifactEncodingInvalid
    case artifactClosureIncomplete
    case artifactDependencyCycle
    case incompleteGeneration
    case sealUnavailable
    case unsupportedDurabilityProfile
    case activationConflict
    case generationAlreadyActivated
    case invalidActivationRequest
    case authorityTransitionInvalid
    case activationEpochExhausted
    case activationOutcomeUnknown
    case generationUnavailable
    case invalidExposurePlan
    case unsupportedLiquidProjection
    case invalidTemplateBundle
    case unsupportedOutputPlacement
    case exposureSelectionMissing
    case numericProjectionUnavailable
    case publicationCollision
    case unsupportedPublicationMedia
    case publicationUnavailable
    case exposureLimitExceeded
    case exposureIncompleteMembership
    case unsupportedLiquidSystemContract
    case untrustedTemplateBundle
    case invalidAuthoredPlan
    case unsupportedPlanVersion
    case unknownPlanField
    case duplicatePlanName
    case unresolvedPlanReference
    case planReferenceKindMismatch
    case planDependencyCycle
    case planNotSerializable
    case invalidProfileConfiguration
    case dependencyUnavailable
    case invalidCLIUsage
    case unsupportedNativeBinding
    case outputCapabilityUnavailable
    case exportSelectionMissing
    case exportIncompletePopulation
    case exportTypeMismatch
    case tabularSentinelCollision
    case tabularFormulaRejected
    case tabularControlRejected
    case outputAlreadyExists
    case outputDeliveryFailed
    case invalidOperationalPolicy
    case unsupportedRequiredProfile
    case unknownRequiredCode
    case authorityRevoked
    case unsupportedRequiredCapability
    case sourceDataRejected
    case schemaValidationRejected
    case representationDataRejected
    case representationQualificationRejected
    case limitExceeded
    case counterOverflow
    case deadlineExceeded
    case storeQuotaExceeded
    case accountingFailure
    case upstreamFailure
    case storeBusy
    case nativeServiceBusy
    case cleanupFailed
    case outputSynchronizationFailed
    public var defaultCategory: ContentFailureCategory {
        switch self {
        case .invalidCLIUsage: return .usage
        case .incompatibleAdapterProfile, .unsupportedSourceKind, .unsupportedRepresentationProfile, .invalidActivationRequest, .authorityTransitionInvalid, .invalidExposurePlan, .unsupportedLiquidProjection, .invalidTemplateBundle, .unsupportedOutputPlacement, .invalidAuthoredPlan, .unsupportedPlanVersion, .unknownPlanField, .duplicatePlanName, .unresolvedPlanReference, .planReferenceKindMismatch, .planDependencyCycle, .planNotSerializable, .invalidProfileConfiguration, .invalidOperationalPolicy, .unsupportedRequiredProfile, .unknownRequiredCode: return .configuration
        case .unsupportedLiquidSystemContract, .dependencyUnavailable: return .dependency
        case .sourcePermissionDenied, .untrustedTemplateBundle, .authorityRevoked: return .authorization
        case .sealUnavailable, .unsupportedDurabilityProfile, .unsupportedNativeBinding, .outputCapabilityUnavailable, .unsupportedRequiredCapability: return .capability
        case .wrongValueKind, .wrongRootMode, .stableIdentityUnavailable, .unknownRepresentation, .representationUnavailable, .incompleteSourceInput, .extractionIncomplete, .sourceConsistencyUnsatisfied, .sourceCoverageUnsatisfied, .incompleteGeneration, .exposureSelectionMissing, .numericProjectionUnavailable, .publicationCollision, .unsupportedPublicationMedia, .publicationUnavailable, .exportSelectionMissing, .exportIncompletePopulation, .exportTypeMismatch, .tabularSentinelCollision, .tabularFormulaRejected, .tabularControlRejected, .sourceDataRejected, .schemaValidationRejected, .representationDataRejected, .representationQualificationRejected: return .data
        case .readLimitExceeded, .sourceLimitExceeded, .activationEpochExhausted, .exposureLimitExceeded, .limitExceeded, .counterOverflow, .deadlineExceeded, .storeQuotaExceeded: return .resource
        case .cancelled: return .cancellation
        case .activationConflict, .generationAlreadyActivated: return .conflict
        case .generationMismatch, .artifactIntegrityFailure, .evidenceMismatch, .artifactEncodingInvalid, .artifactClosureIncomplete, .artifactDependencyCycle, .exposureIncompleteMembership: return .integrity
        case .readScopeClosed, .noActiveGeneration, .activationOutcomeUnknown, .generationUnavailable, .outputAlreadyExists, .outputDeliveryFailed, .storeBusy, .nativeServiceBusy, .cleanupFailed, .outputSynchronizationFailed: return .io
        case .sourceNotExhausted, .concurrentSourceOperation, .sourceSessionFinished, .sourceSessionAborted, .invalidSourceReport, .stalledAdapter, .candidateClosed, .concurrentCandidateOperation, .accountingFailure, .upstreamFailure: return .internalFailure
        }
    }
    public var messageReference: String { "scc.error." + rawValue }
}

public struct ContentFailure: Error, Sendable, Equatable {
    public struct Resource: Sendable, Equatable {
        public enum Domain: Sendable, Equatable { case content, operationTimer, json(JSONOperationDomain) }
        public let domain: Domain
        public let metric: String
        public let limit: UInt64
        public let attemptedUsage: UInt64?
        public let overflow: Bool
        package init(metric: ContentBudgetMetric, limit: UInt64, attempted: UInt64?, overflow: Bool) {
            domain = .content; self.metric = metric.rawValue; self.limit = limit
            attemptedUsage = overflow ? nil : attempted; self.overflow = overflow
        }
        package init(deadlineMilliseconds: UInt64, elapsedMilliseconds: UInt64?) {
            domain = .operationTimer; metric = "deadlineMilliseconds"; limit = deadlineMilliseconds
            attemptedUsage = elapsedMilliseconds; overflow = false
        }
        package init(json: JSONResourceViolation) {
            domain = .json(json.domain); metric = json.metric.rawValue; limit = json.limit
            attemptedUsage = json.overflow ? nil : json.attemptedUsage; overflow = json.overflow
        }
    }
    public let code: ContentFailureCode
    public let category: ContentFailureCategory
    public let phase: ContentOperationPhase
    public let sequence: UInt64
    public let resource: Resource?
    public enum Signal: String, Sendable { case sigint = "SIGINT", sigterm = "SIGTERM" }
    public let signal: Signal?
    package init(code: ContentFailureCode, phase: ContentOperationPhase, sequence: UInt64 = 1,
                 resource: Resource? = nil, signal: Signal? = nil) {
        self.code = code; category = code.defaultCategory; self.phase = phase
        self.sequence = sequence; self.resource = resource; self.signal = code == .cancelled ? signal : nil
    }
}

public struct ContentBudgetFailure: Error, Sendable, Equatable {
    public let failure: ContentFailure
    public var resource: ContentFailure.Resource? { failure.resource }
    package init(_ failure: ContentFailure) { self.failure = failure }
}

/// Independent observed facts. Only executing package owners issue snapshots.
public struct ContentOperationDisposition: Sendable, Equatable {
    public enum Candidate: String, Sendable, CaseIterable {
        case notApplicable
        case noneCreated
        case building
        case sealedInactive
        case discarded
        case unknown
    }
    public let candidate: Candidate
    public enum Activation: String, Sendable, CaseIterable {
        case notApplicable
        case notAttempted
        case notCommitted
        case committed
        case unknown
    }
    public let activation: Activation
    public enum Output: String, Sendable, CaseIterable {
        case notApplicable
        case notStarted
        case buffered
        case partial
        case publishedDurabilityUnknown
        case publishedDurable
        case unknown
    }
    public let output: Output
    public enum Cleanup: String, Sendable, CaseIterable {
        case notRequired
        case pending
        case completed
        case timedOut
        case failed
    }
    public let cleanup: Cleanup
    package init(candidate: Candidate = .notApplicable, activation: Activation = .notApplicable,
                 output: Output = .notApplicable, cleanup: Cleanup = .notRequired) {
        self.candidate = candidate; self.activation = activation; self.output = output; self.cleanup = cleanup
    }
    /// Selection consumes observed facts, never infers rollback from an exception.
    public func exitCode(primary: ContentFailure?, knownOutputFailure: Bool = false, complete: Bool) -> Int {
        if candidate == .unknown || activation == .unknown || output == .unknown { return 8 }
        if knownOutputFailure || primary?.code == .outputDeliveryFailed || primary?.code == .outputSynchronizationFailed { return 7 }
        if let primary {
            if primary.code == .cancelled {
                switch primary.signal { case .sigint: return 130; case .sigterm: return 143; case nil: return 10 }
            }
            switch primary.category {
            case .usage: return 2
            case .configuration, .dependency: return 3
            case .authorization, .capability: return 4
            case .data: return 5
            case .resource: return 6
            case .conflict: return 9
            case .cancellation: return 10
            case .integrity, .io, .internalFailure: return 7
            }
        }
        if cleanup == .failed || cleanup == .timedOut { return 7 }
        return complete ? 0 : 7
    }
}

/// Fixed, closed observations. A copied diagnostic grants no authority.
public struct ContentDiagnostic: Sendable {
    public let format = "swift-content-cli-diagnostic-v1"
    public let operation: String
    public let failure: ContentFailure
    public let disposition: ContentOperationDisposition
    public let secondaryCount: UInt64
    public var messageReference: String { failure.code.messageReference }
    public var phase: ContentOperationPhase { failure.phase }
    public var code: ContentFailureCode { failure.code }
    public var category: ContentFailureCategory { failure.category }
    public var sequence: UInt64 { failure.sequence }
    public var resource: ContentFailure.Resource? { failure.resource }
    package init(failure: ContentFailure, operationToken: [UInt8], disposition: ContentOperationDisposition, secondaryCount: UInt64) throws {
        guard operationToken.count == 16 else { throw ContentFailure(code: .invalidOperationalPolicy, phase: .admission) }
        operation = _contentHex(operationToken)
        self.failure = failure; self.disposition = disposition; self.secondaryCount = secondaryCount
    }
}

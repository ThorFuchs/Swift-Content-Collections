import XCTest
import JSON
import ContentCollectionsCore

final class PublicCoreTests: XCTestCase {
    func testPUB_001_presencePreservesNullAndEmpty() {
        let values: [ContentPresence<JSON>] = [.missing, .present(.null), .present(.string("")), .present(.array([]))]
        guard case .missing = values[0], case .present(.null) = values[1], case .present(.string("")) = values[2],
              case .present(.array(let a)) = values[3] else { XCTFail("presence collapsed"); return }
        XCTAssertTrue(a.isEmpty)
    }
    func testPUB_002_exactLogicalIdentities() {
        let a = JSONKey("é"), b = JSONKey("e\u{301}")
        XCTAssertTrue(ContentCollectionID(exact: a) != ContentCollectionID(exact: b))
        XCTAssertTrue(Set([ContentEntryID(exact: a), ContentEntryID(exact: b)]).count == 2)
        XCTAssertTrue(ContentViewID(exact: "a") == ContentViewID(exact: JSONKey("a")))
        XCTAssertTrue(ContentGenerationScopeID(exact: a).exact == a)
        XCTAssertTrue(ContentResourceID(exact: b).exact == b)
        XCTAssertTrue(ContentRepresentationName(exact: a).exact == a)
    }
    func testPUB_003_typedPathsDoNotAlias() {
        XCTAssertTrue(ContentValuePath(segments: [.property("0")]) != .init(segments: [.index(0)]))
        XCTAssertTrue(ContentEvidencePath(segments: [.property("*")]) != .init(segments: [.arrayItems]))
        XCTAssertTrue(ContentEvidencePath(segments: [.index(0)]) != .init(segments: [.arrayItems]))
        XCTAssertTrue(ContentValuePath().segments.isEmpty)
    }
    func testPUB_004_completeDefaultPolicies() {
        for root in ContentOperationalPolicy.Root.allCases {
            let p = ContentOperationalPolicy.defaults(for: root)
            XCTAssertTrue(p.caps.count == ContentBudgetMetric.allCases.count)
            XCTAssertTrue(p.cancellationQuantum == 1024); XCTAssertTrue(p.deadlineMilliseconds > 0)
        }
        let build = ContentOperationalPolicy.defaults(for: .build)
        XCTAssertTrue(build.caps[.workUnits] == 1_000_000_000)
        XCTAssertTrue(build.caps[.sourceBytes] == 536_870_912)
        XCTAssertTrue(ContentOperationalPolicy.defaults(for: .cleanup).caps[.sources] == 0)
    }
    func testPUB_005_invalidPolicyIsTypedConfigurationFailure() {
        do { _ = try ContentOperationalPolicy(caps: [:], deadlineMilliseconds: 1); XCTFail("incomplete policy accepted") }
        catch let f as ContentFailure { XCTAssertTrue(f.code == .invalidOperationalPolicy); XCTAssertTrue(f.category == .configuration); XCTAssertTrue(f.phase == .admission) }
        catch { XCTFail("wrong error type") }
    }
    func testPUB_006_zeroAndCapacityWidths() throws {
        var caps = ContentOperationalPolicy.defaults(for: .read).caps; caps[.workUnits] = 0
        XCTAssertTrue(try ContentOperationalPolicy(caps: caps, deadlineMilliseconds: 1).caps[.workUnits] == 0)
        caps[.retainedBytes] = UInt64.max
        XCTAssertThrowsError(try ContentOperationalPolicy(caps: caps, deadlineMilliseconds: 1)) { XCTAssertTrue($0 is ContentFailure) }
    }
    func testPUB_007_quantumAndDeadlineBounds() {
        let caps = ContentOperationalPolicy.defaults(for: .read).caps
        XCTAssertThrowsError(try ContentOperationalPolicy(caps: caps, deadlineMilliseconds: 0)) { XCTAssertTrue($0 is ContentFailure) }
        XCTAssertThrowsError(try ContentOperationalPolicy(caps: caps, deadlineMilliseconds: 1, cancellationQuantum: 0)) { XCTAssertTrue($0 is ContentFailure) }
        XCTAssertThrowsError(try ContentOperationalPolicy(caps: caps, deadlineMilliseconds: 1, cancellationQuantum: 1025)) { XCTAssertTrue($0 is ContentFailure) }
    }
    func testPUB_008_metricAndErrorVocabulary() {
        XCTAssertTrue(ContentBudgetMetric.workUnits.kind == .cumulative); XCTAssertTrue(ContentBudgetMetric.retainedBytes.kind == .live)
        XCTAssertTrue(ContentBudgetMetric.valueDepth.kind == .capacity)
        XCTAssertTrue(ContentFailureCode.cancelled.defaultCategory == .cancellation)
        XCTAssertTrue(ContentFailureCode.outputDeliveryFailed.messageReference == "scc.error.outputDeliveryFailed")
    }
    func testPUB_009_capabilityRecordsRemainObservations() throws {
        let evidence = try ContentCapabilityEvidence(profile: "p-v1", revision: Array(repeating: 1, count: 32), level: .sourceInspected,
            target: "arm64-apple-macosx27.0", buildRevision: Array(repeating: 2, count: 20), pinSetDigest: Array(repeating: 3, count: 32), checkEvidenceDigest: nil)
        XCTAssertTrue(evidence.level == .sourceInspected); XCTAssertTrue(evidence.checkEvidenceDigest == nil)
        XCTAssertThrowsError(try ContentCapabilityRequirement(profile: "p", revision: [], target: "t", required: true, guarantee: .hardRSS)) { XCTAssertTrue($0 is ContentFailure) }
    }
    func testPUB_010_tighteningNeverRaisesParentPolicy() throws {
        let policy = try ContentOperationalPolicy.defaults(for: .read).tightened(caps: [.records: 2],deadlineMilliseconds: 10,cancellationQuantum: 3)
        let retry = try policy.tightened(caps: [.records: 100],deadlineMilliseconds: 100,cancellationQuantum: 1024)
        XCTAssertEqual(retry.caps[.records],2); XCTAssertEqual(retry.deadlineMilliseconds,10); XCTAssertEqual(retry.cancellationQuantum,3)
        XCTAssertEqual(retry.root,.read)
    }
    func testPUB_011_exposureLimitsAreCompleteFiniteAndTightened() throws {
        let policy = ContentExposureLimits.defaults
        XCTAssertEqual(policy.caps.count,ContentExposureLimits.Metric.allCases.count)
        XCTAssertEqual(try policy.tightened([.bindings: 0]).caps[.bindings],0)
        XCTAssertEqual(try policy.tightened([.bindings: 1000]).caps[.bindings],64)
        XCTAssertThrowsError(try ContentExposureLimits(caps: [:]))
    }
    func testPUB_012_tabularAbsenceAndExactHeaders() throws {
        let a = try ContentTabularColumn(header: "é",path: .init(segments: [.property("literal.dot")]),kind: .scalar,missing: .literalText("M"),null: .literalText("N"))
        let b = try ContentTabularColumn(header: JSONKey("e\u{301}"),path: .init(),kind: .string,missing: .reject,null: .reject)
        XCTAssertEqual(try ContentTabularExportPolicy(columns: [a,b],formula: .preserveText,maximumColumns: 2,maximumFieldUTF8Bytes: 16).columns.count,2)
        XCTAssertThrowsError(try ContentTabularExportPolicy(columns: [a,a],formula: .preserveText,maximumColumns: 2,maximumFieldUTF8Bytes: 16))
        XCTAssertThrowsError(try ContentTabularColumn(header: "x",path: .init(),kind: .string,missing: .literalText(""),null: .literalText("")))
    }
    func testPUB_013_tabularHeaderFormulaAndControlAdmission() throws {
        for text in [" =x","\t@x","\u{0}","\u{7f}"] {
            let column = try ContentTabularColumn(header: JSONKey(text),path: .init(),kind: .string,missing: .reject,null: .reject)
            XCTAssertThrowsError(try ContentTabularExportPolicy(columns: [column],formula: .rejectRiskyText,maximumColumns: 1,maximumFieldUTF8Bytes: 16))
        }
        XCTAssertEqual(ContentExportFormat.allCases.count,6)
        XCTAssertEqual(ContentExportFormat.ndjsonRecordsV1.rawValue,"ndjson-records-v1")
    }
    func testPUB_014_runtimeEvidenceNeedsActualCheckReference() {
        XCTAssertThrowsError(try ContentCapabilityEvidence(profile: "p",revision: Array(repeating: 1,count: 32),level: .runtimeQualified,
            target: "mac",buildRevision: Array(repeating: 1,count: 20),pinSetDigest: Array(repeating: 1,count: 32),checkEvidenceDigest: nil))
    }
}

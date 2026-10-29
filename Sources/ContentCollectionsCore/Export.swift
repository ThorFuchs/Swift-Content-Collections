import JSON

public enum ContentExportFormat: String, Sendable, CaseIterable {
    case jsonValueV1 = "json-value-v1", jsonRecordsV1 = "json-records-v1", ndjsonRecordsV1 = "ndjson-records-v1"
    case jsonPageV1 = "json-page-v1", csvV1 = "csv-v1", tsvV1 = "tsv-v1"
}
public struct ContentTabularColumn: Sendable {
    public enum Kind: String, Sendable { case string, number, boolean, scalar, jsonCell }
    public enum Absence: Sendable { case reject, literalText(String) }
    public let header: JSONKey
    public let path: ContentValuePath
    public let kind: Kind
    public let missing: Absence
    public let null: Absence
    public init(header: JSONKey, path: ContentValuePath, kind: Kind, missing: Absence, null: Absence) throws {
        guard !header.string.isEmpty else { throw ContentFailure(code: .invalidProfileConfiguration, phase: .admission) }
        if case .literalText(let a) = missing, case .literalText(let b) = null, JSONKey(a) == JSONKey(b) {
            throw ContentFailure(code: .invalidProfileConfiguration, phase: .admission)
        }
        self.header = header; self.path = path; self.kind = kind; self.missing = missing; self.null = null
    }
}
public struct ContentTabularExportPolicy: Sendable {
    public enum Formula: String, Sendable { case rejectRiskyText, preserveText }
    public let columns: [ContentTabularColumn]
    public let formula: Formula
    public let maximumFieldUTF8Bytes: UInt64
    public init(columns: [ContentTabularColumn], formula: Formula, maximumColumns: UInt64,
                maximumFieldUTF8Bytes: UInt64) throws {
        guard !columns.isEmpty, UInt64(columns.count) <= maximumColumns, Int(exactly: maximumColumns) != nil,
              Int(exactly: maximumFieldUTF8Bytes) != nil, maximumFieldUTF8Bytes < UInt64.max,
              Set(columns.map(\.header)).count == columns.count else { throw ContentFailure(code: .invalidProfileConfiguration, phase: .admission) }
        for column in columns {
            try Self.checkText(column.header.string, formula: formula, limit: maximumFieldUTF8Bytes)
            for absence in [column.missing, column.null] {
                if case .literalText(let marker) = absence { try Self.checkText(marker, formula: formula, limit: maximumFieldUTF8Bytes) }
            }
        }
        self.columns = columns; self.formula = formula; self.maximumFieldUTF8Bytes = maximumFieldUTF8Bytes
    }
    // This is the policy's finite scalar recognizer, not a CSV writer or JSON
    // conversion path. The owning exporter must also check every actual cell.
    package static func checkText(_ text: String, formula: Formula, limit: UInt64) throws {
        guard UInt64(text.utf8.count) <= limit else { throw ContentFailure(code: .readLimitExceeded, phase: .export) }
        var initial = true
        for scalar in text.unicodeScalars {
            let v = scalar.value
            guard !(v < 32 && v != 9 && v != 10 && v != 13) && v != 127 else {
                throw ContentFailure(code: .tabularControlRejected, phase: .export)
            }
            if initial {
                if v == 32 || v == 9 || v == 10 || v == 13 { continue }
                if formula == .rejectRiskyText && (v == 61 || v == 43 || v == 45 || v == 64) {
                    throw ContentFailure(code: .tabularFormulaRejected, phase: .export)
                }
                initial = false
            }
        }
    }
}
public struct ContentExportReport: Sendable {
    public enum Selection: Sendable {
        case value(collection: ContentCollectionID, path: ContentValuePath)
        case records(ContentCollectionID), view(ContentViewID)
        case page(ContentPageContinuation.Selection)
    }
    public enum Limitation: String, Sendable { case logicalAccountingOnly, tabularTypeLoss, preserveFormulaText, selectedPage }
    public let generationID: ContentGenerationID
    public let selection: Selection
    public let format: ContentExportFormat
    public let profileRevision: ContentRevisionID
    public let policyRevision: ContentRevisionID
    public let rowCount: UInt64
    public let byteCount: UInt64
    public let workUnits: UInt64
    public let limitations: Set<Limitation>
    package init(generationID: ContentGenerationID, selection: Selection, format: ContentExportFormat,
                 profileRevision: ContentRevisionID, policyRevision: ContentRevisionID,
                 rowCount: UInt64, byteCount: UInt64, workUnits: UInt64, limitations: Set<Limitation>) throws {
        let valid: Bool
        switch selection {
        case .value: valid = format == .jsonValueV1
        case .records, .view: valid = format == .jsonRecordsV1 || format == .ndjsonRecordsV1 || format == .csvV1 || format == .tsvV1
        case .page(let selection): valid = format == .jsonPageV1 && selection != .catalog
        }
        guard valid, Int(exactly: byteCount) != nil else { throw ContentFailure(code: .invalidProfileConfiguration, phase: .export) }
        self.generationID = generationID; self.selection = selection; self.format = format; self.profileRevision = profileRevision
        self.policyRevision = policyRevision; self.rowCount = rowCount; self.byteCount = byteCount; self.workUnits = workUnits; self.limitations = limitations
    }
}
public struct PreparedContentExport: Sendable {
    public let bytes: [UInt8]
    public let report: ContentExportReport
    public var generationID: ContentGenerationID { report.generationID }
    public var format: ContentExportFormat { report.format }
    private let region: _ContentResidentRegion
    /// Exporter has completed all pages, integrity checks and actual writer
    /// calls before issuance. This carrier performs no serialization or I/O.
    package init(verifiedBytes bytes: [UInt8], report: ContentExportReport, byteLimit: UInt64, rowLimit: UInt64,
                 lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws {
        guard UInt64(bytes.count) == report.byteCount, report.byteCount <= byteLimit, report.rowCount <= rowLimit else {
            throw ContentFailure(code: .readLimitExceeded, phase: .export)
        }
        region = try .admit(bytes: report.byteCount, lifetime: lifetime, budget: budget)
        try budget.checkCancellation()
        self.bytes = bytes; self.report = report
    }
}

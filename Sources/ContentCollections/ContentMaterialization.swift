import JSON
import JSONTransform

/// A named native transform variable supplied from one declared source reference.
public struct ContentReferenceBinding: Sendable {
    public enum MissingPolicy: String, Sendable {
        /// A missing field rejects the candidate snapshot.
        case error
        /// Supply JSON null for a missing field.
        case null
    }

    public let name: String
    public let pattern: String
    public let missing: MissingPolicy

    public static func reference(_ name: String, at pattern: String, ifMissing: MissingPolicy = .error) -> Self {
        Self(name: name, pattern: pattern, missing: ifMissing)
    }
}

/// Explicit transform source: authored inline text or a file relative to the content root.
public enum ContentTransformSource: Sendable, Equatable {
    case inline(String)
    case file(String)

    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.inline(let a), .inline(let b)), (.file(let a), .file(let b)):
            a.utf8.elementsEqual(b.utf8)
        default: false
        }
    }
}

/// One records collection prepared from an already validated base records collection.
public struct ContentMaterializationDefinition: Sendable {
    public let name: String
    public let source: String
    /// Authored source in Swift-JSON's transformation language, inline or file-backed.
    public let transform: ContentTransformSource
    /// Authored output schema path, relative to the content root.
    public let schema: String
    /// Reference bindings in declaration order.
    public let bindings: [ContentReferenceBinding]
    public let compilationLimits: JSONTransformLimits
    public let executionLimits: JSONTransformLimits

    public init(_ name: String, from source: String, transform: String, schema: String,
                bindings: [ContentReferenceBinding] = [], compilationLimits: JSONTransformLimits = .init(),
                executionLimits: JSONTransformLimits) {
        self.init(name, from: source, transform: .inline(transform), schema: schema, bindings: bindings,
                  compilationLimits: compilationLimits, executionLimits: executionLimits)
    }

    public init(_ name: String, from source: String, transform: ContentTransformSource, schema: String,
                bindings: [ContentReferenceBinding] = [], compilationLimits: JSONTransformLimits = .init(),
                executionLimits: JSONTransformLimits) {
        self.name = name; self.source = source; self.transform = transform; self.schema = schema
        self.bindings = bindings
        self.compilationLimits = compilationLimits; self.executionLimits = executionLimits
    }
}

/// Inclusive, load-wide ceilings in addition to the per-definition native transform limits.
/// Retained output is a conservative sum of native logical admission peaks, not process memory.
public struct ContentMaterializationLimits: Sendable {
    public let maxDefinitions: UInt64
    public let maxSourceBytes: UInt64
    public let maxInputRecords: UInt64
    public let maxOutputRecords: UInt64
    public let maxWorkUnits: UInt64
    public let maxRetainedOutputBytes: UInt64
    public let maxBindingsPerDefinition: UInt64
    public let maxBindingDeclarationBytes: UInt64
    public let maxReferenceItemsPerEntry: UInt64
    public let maxReferenceItems: UInt64

    public init(maxDefinitions: UInt64 = 64, maxSourceBytes: UInt64 = 1 << 20,
                maxInputRecords: UInt64 = 200_000, maxOutputRecords: UInt64 = 200_000,
                maxWorkUnits: UInt64 = 256_000_000, maxRetainedOutputBytes: UInt64 = 256 << 20,
                maxBindingsPerDefinition: UInt64 = 64, maxBindingDeclarationBytes: UInt64 = 1 << 20,
                maxReferenceItemsPerEntry: UInt64 = 10_000, maxReferenceItems: UInt64 = 1_000_000) {
        self.maxDefinitions = maxDefinitions; self.maxSourceBytes = maxSourceBytes
        self.maxInputRecords = maxInputRecords; self.maxOutputRecords = maxOutputRecords
        self.maxWorkUnits = maxWorkUnits; self.maxRetainedOutputBytes = maxRetainedOutputBytes
        self.maxBindingsPerDefinition = maxBindingsPerDefinition
        self.maxBindingDeclarationBytes = maxBindingDeclarationBytes
        self.maxReferenceItemsPerEntry = maxReferenceItemsPerEntry; self.maxReferenceItems = maxReferenceItems
    }

    var values: [UInt64] {
        [maxDefinitions, maxSourceBytes, maxInputRecords, maxOutputRecords, maxWorkUnits, maxRetainedOutputBytes]
    }

    var bindingValues: [UInt64] {
        [maxBindingsPerDefinition, maxBindingDeclarationBytes, maxReferenceItemsPerEntry, maxReferenceItems]
    }

    var isValid: Bool {
        (values + bindingValues).allSatisfy { $0 < UInt64.max }
            && maxRetainedOutputBytes < UInt64(Int.max) && maxBindingsPerDefinition < UInt64(Int.max)
            && maxBindingDeclarationBytes < UInt64(Int.max) && maxReferenceItemsPerEntry < UInt64(Int.max)
    }
}

extension JSONTransformLimits {
    var isFiniteContentPolicy: Bool {
        guard (try? json.validate()) != nil else { return false }
        for metric in Metric.allCases {
            let value = self[metric]
            switch metric {
            case .inputValues, .results, .workUnits:
                if value == .max { return false }
            default:
                if value >= UInt64(Int.max) { return false }
            }
        }
        return true
    }
}

/// Pulls one exact object and confirms that execution has reached EOF.
func materializationOutput(_ program: JSONTransformProgram, input: JSON, bindings: [String: JSON] = [:], limits: JSONTransformLimits,
                           collection: String, location: ContentLocation) throws -> JSONOperationReport<JSON> {
    try program.withExecution(input: input, bindings: bindings, limits: limits) { execution in
        guard let first = try execution.next() else {
            throw ContentError(.materialization, "transform produced no output", collection: collection, location: location)
        }
        return try withExtendedLifetime(first) {
            if let _ = try execution.next() {
                throw ContentError(.materialization, "transform produced more than one output", collection: collection, location: location)
            }
            guard case .object = first.value else {
                throw ContentError(.materialization, "transform output must be an object", collection: collection, location: location)
            }
            return first.value
        }
    }
}

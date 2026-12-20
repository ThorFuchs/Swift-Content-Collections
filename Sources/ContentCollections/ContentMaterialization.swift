import JSON
import JSONTransform

/// A named native transform variable supplied from one declared source reference.
public struct ContentReferenceBinding: Sendable {
    /// What happens when the bound reference field is missing in a base record.
    public enum MissingPolicy: String, Sendable {
        /// A missing field rejects the candidate snapshot.
        case error
        /// Supply JSON null for a missing field.
        case null
    }

    /// The transform variable name, without `$`.
    public let name: String
    /// The reference pointer on the base collection, matched against its declared references.
    public let pattern: String
    /// What happens when the field is missing.
    public let missing: MissingPolicy

    /// Binds `$name` to the data of the entries referenced at `pattern`: one object for a concrete pointer, an
    /// array of objects for a pointer ending in `/*`.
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
    /// The name of the prepared records collection.
    public let name: String
    /// The base records collection the transform reads.
    public let source: String
    /// Authored source in Swift-JSON's transformation language, inline or file-backed.
    public let transform: ContentTransformSource
    /// Authored output schema path, relative to the content root.
    public let schema: String
    /// Reference bindings in declaration order.
    public let bindings: [ContentReferenceBinding]
    /// Limits for compiling the transform.
    public let compilationLimits: JSONTransformLimits
    /// Limits for each transform invocation.
    public let executionLimits: JSONTransformLimits

    /// Declares a prepared collection with an inline transform.
    public init(_ name: String, from source: String, transform: String, schema: String,
                bindings: [ContentReferenceBinding] = [], compilationLimits: JSONTransformLimits = .init(),
                executionLimits: JSONTransformLimits) {
        self.init(name, from: source, transform: .inline(transform), schema: schema, bindings: bindings,
                  compilationLimits: compilationLimits, executionLimits: executionLimits)
    }

    /// Declares a prepared collection with an inline or file-backed transform.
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
    /// Maximum number of materialization definitions.
    public let maxDefinitions: UInt64
    /// Maximum bytes of transform source across all definitions.
    public let maxSourceBytes: UInt64
    /// Maximum base records read across all definitions.
    public let maxInputRecords: UInt64
    /// Maximum prepared records produced across all definitions.
    public let maxOutputRecords: UInt64
    /// Maximum transform work across all definitions.
    public let maxWorkUnits: UInt64
    /// Maximum retained output, measured as described above.
    public let maxRetainedOutputBytes: UInt64
    /// Maximum reference bindings in one definition.
    public let maxBindingsPerDefinition: UInt64
    /// Maximum bytes of binding declarations across all definitions.
    public let maxBindingDeclarationBytes: UInt64
    /// Maximum referenced items bound for one base record.
    public let maxReferenceItemsPerEntry: UInt64
    /// Maximum referenced items bound across the load.
    public let maxReferenceItems: UInt64

    /// Creates materialization limits.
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

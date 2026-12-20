import Foundation
import JSON

/// Maps manifest format names to formats. Format targets add themselves (e.g. `.registering("yaml", ...)`).
public struct ContentFormatRegistry: Sendable {
    /// Builds a format from its manifest options object (nil when the manifest used the bare name).
    public typealias Factory = @Sendable (_ options: JSONObject?) throws -> any ContentFormat

    private var factories: [String: Factory]

    /// Creates an empty registry. Start from ``standard`` to keep the `json` format.
    public init() { factories = [:] }

    /// The formats shipped by the core target: `json` with option `layout` (`perFile` or `array`).
    public static var standard: ContentFormatRegistry {
        ContentFormatRegistry().registering("json") { options in
            var layout = JSONContentFormat.Layout.perFile
            for member in options?.members ?? [] {
                guard member.key.string == "layout" else {
                    throw ContentError(.configuration, "unknown json format option '\(member.key.string)'")
                }
                guard case .string(let text) = member.value, let parsed = JSONContentFormat.Layout(rawValue: text) else {
                    throw ContentError(.configuration, "json layout must be \"perFile\" or \"array\"")
                }
                layout = parsed
            }
            return JSONContentFormat(layout: layout)
        }
    }

    /// Returns a copy that builds format `name` with `factory`, replacing an earlier registration of that name.
    public func registering(_ name: String, _ factory: @escaping Factory) -> Self {
        var copy = self
        copy.factories[name] = factory
        return copy
    }

    func make(_ name: String, options: JSONObject?) throws -> any ContentFormat {
        guard let factory = factories[name] else {
            throw ContentError(.configuration, "unknown format '\(name)'; known formats: \(factories.keys.sorted().joined(separator: ", "))")
        }
        return try factory(options)
    }
}

extension ContentConfiguration {
    /// Decodes a `content.json` manifest (version 1). Unknown keys, duplicate keys and mistyped options are errors.
    ///
    /// - Throws: `ContentLoadFailure` with manifest diagnostics, or `CancellationError`.
    public init(manifest bytes: [UInt8], file: String = "content.json", formats: ContentFormatRegistry = .standard) throws {
        try Task.checkCancellation()
        guard bytes.count <= ContentLimits.default.maxFileBytes else {
            throw ContentLoadFailure(errors: [ContentError(.limitExceeded, "manifest exceeds bootstrap maxFileBytes",
                                                          location: ContentLocation(file: file))], truncated: false)
        }
        var reader = ManifestReader(file: file, formats: formats)
        let configuration: ContentConfiguration?
        do {
            let document = try JSONContentFormat.parse(bytes, file: file, limits: .default)
            reader.lines = document.sourceMap.map { ContentLineMap(sourceMap: $0, bytes: bytes) }
            configuration = reader.configuration(document.root)
        } catch {
            try Task.checkCancellation()
            reader.errors.append(ContentError(.configuration, "manifest is not valid JSON: \(error.message)", location: error.location))
            configuration = nil
        }
        if reader.cancelled { throw CancellationError() }
        try Task.checkCancellation()
        guard reader.errors.isEmpty, let configuration else {
            throw ContentLoadFailure(errors: reader.errors, truncated: false)
        }
        self = configuration
    }

    /// Reads and decodes a manifest file inside the content root.
    public static func manifest(_ path: String = "content.json", root: URL,
                                formats: ContentFormatRegistry = .standard) throws -> ContentConfiguration {
        try manifest(path, in: .directory(root), formats: formats)
    }

    /// Reads and decodes a manifest file from a ``ContentFileTree``.
    public static func manifest(_ path: String = "content.json", files: some ContentFileTree,
                                formats: ContentFormatRegistry = .standard) throws -> ContentConfiguration {
        try manifest(path, in: .tree(files), formats: formats)
    }

    static func manifest(_ path: String, in files: ContentFiles, formats: ContentFormatRegistry) throws -> ContentConfiguration {
        try Task.checkCancellation()
        do {
            let relative = try RelativePath(path)
            // Authored limits are not known yet. Bootstrap independently using the default file allowance.
            let bytes = try files.resolve().boundedRead(relative, maximum: ContentLimits.default.maxFileBytes,
                                                        limitMessage: "manifest exceeds bootstrap maxFileBytes")
            return try ContentConfiguration(manifest: bytes, file: relative.string, formats: formats)
        } catch let error as ContentError {
            try Task.checkCancellation()
            throw ContentLoadFailure(errors: [error], truncated: false)
        }
    }
}

/// Strict, error-collecting reader for the manifest structure.
private struct ManifestReader {
    let file: String
    let formats: ContentFormatRegistry
    var lines: ContentLineMap?
    var errors: [ContentError] = []
    var cancelled = false

    init(file: String, formats: ContentFormatRegistry) { self.file = file; self.formats = formats }

    mutating func fail(_ message: String, at path: [String], code: ContentError.Code = .configuration) {
        let components = path.map { segment -> JSONLocationComponent in
            if let index = ContentPointer.arrayIndex(segment) { return .index(index) }
            return .key(JSONKey(segment))
        }
        let pointer = path.isEmpty ? "" : "/" + path.map(ContentPointer.escape).joined(separator: "/")
        errors.append(ContentError(code, message, location: ContentLocation(file: file, line: lines?.line(for: components)), pointer: pointer))
    }

    mutating func object(_ value: JSON?, at path: [String], allowed: Set<String>) -> JSONObject? {
        guard let value else { return nil }
        guard case .object(let object) = value else { fail("expected an object", at: path); return nil }
        for member in object.members where !allowed.contains(member.key.string) {
            fail("unknown key '\(member.key.string)'", at: path + [member.key.string])
        }
        return object
    }

    mutating func string(_ value: JSON?, at path: [String], required: Bool = false) -> String? {
        guard let value else { if required { fail("required string is missing", at: path) }; return nil }
        guard case .string(let text) = value else { fail("expected a string", at: path); return nil }
        return text
    }

    mutating func bool(_ value: JSON?, at path: [String]) -> Bool? {
        guard let value else { return nil }
        guard case .boolean(let flag) = value else { fail("expected true or false", at: path); return nil }
        return flag
    }

    mutating func int(_ value: JSON?, at path: [String]) -> Int? {
        guard let value else { return nil }
        guard case .number(let number) = value, let integer = try? number.integer(as: Int.self) else {
            fail("expected an integer", at: path); return nil
        }
        return integer
    }

    mutating func uint(_ value: JSON?, at path: [String]) -> UInt64? {
        guard let value else { return nil }
        guard case .number(let number) = value, let integer = try? number.integer(as: UInt64.self), integer < UInt64.max else {
            fail("expected a nonnegative integer", at: path); return nil
        }
        return integer
    }

    mutating func array(_ value: JSON?, at path: [String]) -> [JSON]? {
        guard let value else { return nil }
        guard case .array(let items) = value else { fail("expected an array", at: path); return nil }
        return items
    }

    mutating func enumValue<T: RawRepresentable>(_ value: JSON?, at path: [String], as type: T.Type) -> T? where T.RawValue == String {
        guard let text = string(value, at: path) else { return nil }
        guard let parsed = T(rawValue: text) else { fail("unsupported value '\(text)'", at: path); return nil }
        return parsed
    }

    // MARK: Structure

    mutating func configuration(_ root: JSON) -> ContentConfiguration? {
        guard let top = object(root, at: [], allowed: ["$schema", "version", "collections", "views", "limits", "materializations", "materializationLimits", "formatAssertion"]) else {
            fail("manifest must be a JSON object", at: []); return nil
        }
        // `$schema` only lets editors find Schemas/content.schema.json; it has no effect.
        _ = string(top["$schema"], at: ["$schema"])
        let formatAssertion = bool(top["formatAssertion"], at: ["formatAssertion"]) ?? false
        if top["version"] == nil {
            fail("required key 'version' is missing", at: ["version"])
        } else if let version = int(top["version"], at: ["version"]), version != 1 {
            fail("unsupported manifest version \(version); expected 1", at: ["version"])
        }

        var collections: [ContentCollectionDefinition] = []
        if let members = object(top["collections"], at: ["collections"], allowed: Set(object(top["collections"])?.members.map(\.key.string) ?? [])) {
            for member in members.members {
                if let collection = collection(member.key.string, member.value, at: ["collections", member.key.string]) {
                    collections.append(collection)
                }
            }
        } else if top["collections"] == nil {
            fail("required key 'collections' is missing", at: ["collections"])
        }

        var views: [ContentViewDefinition] = []
        if let members = object(top["views"], at: ["views"], allowed: Set(object(top["views"])?.members.map(\.key.string) ?? [])) {
            for member in members.members {
                if let view = view(member.key.string, member.value, at: ["views", member.key.string]) { views.append(view) }
            }
        }

        var limits = ContentLimits.default
        let limitKeys = ["maxFileBytes", "maxTotalBytes", "maxFiles", "maxEntries", "maxDepth", "maxErrors",
                         "maxVisitedEntries", "maxVisitedDirectories", "maxTraversalDepth", "maxGlobMatchWork",
                         "maxReferenceWork", "maxReferenceOccurrences", "maxViewWork", "maxGroupMemberships"]
        if let object = object(top["limits"], at: ["limits"], allowed: Set(limitKeys)) {
            if let v = int(object["maxFileBytes"], at: ["limits", "maxFileBytes"]) { limits.maxFileBytes = v }
            if let v = int(object["maxTotalBytes"], at: ["limits", "maxTotalBytes"]) { limits.maxTotalBytes = v }
            if let v = int(object["maxFiles"], at: ["limits", "maxFiles"]) { limits.maxFiles = v }
            if let v = int(object["maxEntries"], at: ["limits", "maxEntries"]) { limits.maxEntries = v }
            if let v = int(object["maxDepth"], at: ["limits", "maxDepth"]) { limits.maxDepth = v }
            if let v = int(object["maxErrors"], at: ["limits", "maxErrors"]) { limits.maxErrors = v }
            if let v = int(object["maxVisitedEntries"], at: ["limits", "maxVisitedEntries"]) { limits.maxVisitedEntries = v }
            if let v = int(object["maxVisitedDirectories"], at: ["limits", "maxVisitedDirectories"]) { limits.maxVisitedDirectories = v }
            if let v = int(object["maxTraversalDepth"], at: ["limits", "maxTraversalDepth"]) { limits.maxTraversalDepth = v }
            if let v = int(object["maxGlobMatchWork"], at: ["limits", "maxGlobMatchWork"]) { limits.maxGlobMatchWork = v }
            if let v = int(object["maxReferenceWork"], at: ["limits", "maxReferenceWork"]) { limits.maxReferenceWork = v }
            if let v = int(object["maxReferenceOccurrences"], at: ["limits", "maxReferenceOccurrences"]) { limits.maxReferenceOccurrences = v }
            if let v = int(object["maxViewWork"], at: ["limits", "maxViewWork"]) { limits.maxViewWork = v }
            if let v = int(object["maxGroupMemberships"], at: ["limits", "maxGroupMemberships"]) { limits.maxGroupMemberships = v }
        }
        var materializations: [ContentMaterializationDefinition] = []
        if let members = object(top["materializations"], at: ["materializations"], allowed: Set(object(top["materializations"])?.members.map(\.key.string) ?? [])) {
            for member in members.members {
                if let definition = materialization(member.key.string, member.value, at: ["materializations", member.key.string]) {
                    materializations.append(definition)
                }
            }
        }
        let defaults = ContentMaterializationLimits()
        let names = ["maxDefinitions", "maxSourceBytes", "maxInputRecords", "maxOutputRecords", "maxWorkUnits", "maxRetainedOutputBytes", "maxBindingsPerDefinition", "maxBindingDeclarationBytes", "maxReferenceItemsPerEntry", "maxReferenceItems"]
        var materializationLimits = defaults
        if let values = object(top["materializationLimits"], at: ["materializationLimits"], allowed: Set(names)) {
            func read(_ name: String, _ fallback: UInt64) -> UInt64 {
                guard let value = uint(values[JSONKey(name)], at: ["materializationLimits", name]) else { return fallback }
                let capacities = ["maxRetainedOutputBytes", "maxBindingsPerDefinition", "maxBindingDeclarationBytes", "maxReferenceItemsPerEntry"]
                if capacities.contains(name), value >= UInt64(Int.max) {
                    fail("limit is not representable", at: ["materializationLimits", name]); return fallback
                }
                return value
            }
            materializationLimits = .init(maxDefinitions: read("maxDefinitions", defaults.maxDefinitions),
                maxSourceBytes: read("maxSourceBytes", defaults.maxSourceBytes), maxInputRecords: read("maxInputRecords", defaults.maxInputRecords),
                maxOutputRecords: read("maxOutputRecords", defaults.maxOutputRecords), maxWorkUnits: read("maxWorkUnits", defaults.maxWorkUnits),
                maxRetainedOutputBytes: read("maxRetainedOutputBytes", defaults.maxRetainedOutputBytes),
                maxBindingsPerDefinition: read("maxBindingsPerDefinition", defaults.maxBindingsPerDefinition),
                maxBindingDeclarationBytes: read("maxBindingDeclarationBytes", defaults.maxBindingDeclarationBytes),
                maxReferenceItemsPerEntry: read("maxReferenceItemsPerEntry", defaults.maxReferenceItemsPerEntry),
                maxReferenceItems: read("maxReferenceItems", defaults.maxReferenceItems))
        }
        let result = ContentConfiguration(collections: collections, materializations: materializations, views: views,
                                          limits: limits, materializationLimits: materializationLimits,
                                          formatAssertion: formatAssertion)
        validateMaterializationDeclarations(result)
        return result
    }

    /// Report authored relationship and path problems at their manifest locations.
    mutating func validateMaterializationDeclarations(_ configuration: ContentConfiguration) {
        let baseNames = Set(configuration.collections.map(\.name))
        for definition in configuration.materializations {
            let path = ["materializations", definition.name]
            if !ContentConfiguration.isValidName(definition.name) || baseNames.contains(definition.name) {
                fail("invalid or colliding output collection name", at: path)
            }
            if case .file(let text) = definition.transform {
                do { _ = try RelativePath(text) } catch { fail("invalid transform path: \(error.message)", at: path + ["transform"]) }
            }
            do { _ = try RelativePath(definition.schema) } catch { fail("invalid output schema path: \(error.message)", at: path + ["schema"]) }
            guard let source = configuration.collections.first(where: { $0.name == definition.source }), source.mode == .records else {
                fail("source must name a base records collection", at: path + ["from"]); continue
            }
            for binding in definition.bindings {
                let bindingPath = path + ["bindings", binding.name]
                func letter(_ byte: UInt8) -> Bool { byte == 95 || (65...90).contains(byte) || (97...122).contains(byte) }
                let bytes = binding.name.utf8
                if bytes.first.map(letter) != true || !bytes.dropFirst().allSatisfy({ letter($0) || (48...57).contains($0) }) {
                    fail("binding variable must be an ASCII identifier", at: bindingPath)
                }
                guard let pattern = ReferencePattern(binding.pattern) else {
                    fail("binding reference is not a valid pointer", at: bindingPath + ["reference"]); continue
                }
                let wildcards = pattern.segments.enumerated().compactMap { index, segment in
                    if case .any = segment { return index }; return nil
                }
                guard wildcards.count <= 1, wildcards.isEmpty || wildcards[0] == pattern.segments.count - 1 else {
                    fail("binding supports only a single terminal wildcard", at: bindingPath + ["reference"]); continue
                }
                let matches = source.references.filter { ReferencePattern($0.pattern)?.segments == pattern.segments }
                guard matches.count == 1, let reference = matches.first,
                      let target = configuration.collections.first(where: { $0.name == reference.collection }),
                      target.mode == .records, target.id != .none else {
                    fail("binding must select one declared reference to base records with IDs", at: bindingPath + ["reference"]); continue
                }
            }
        }
        if !configuration.materializations.isEmpty {
            let preparedNames = Set(configuration.materializations.map(\.name))
            for view in configuration.views {
                if let source = configuration.collections.first(where: { $0.name == view.from }) {
                    if source.mode != .records { fail("view source must be a records collection", at: ["views", view.name, "from"]) }
                } else if !preparedNames.contains(view.from) {
                    fail("view source must name a base or prepared records collection", at: ["views", view.name, "from"])
                }
            }
        }
    }

    mutating func materialization(_ name: String, _ value: JSON, at path: [String]) -> ContentMaterializationDefinition? {
        guard let declaration = object(value, at: path, allowed: ["from", "transform", "schema", "bindings"]) else { return nil }
        let from = string(declaration["from"], at: path + ["from"], required: true)
        let transform = string(declaration["transform"], at: path + ["transform"], required: true)
        let schema = string(declaration["schema"], at: path + ["schema"], required: true)
        var bindings: [ContentReferenceBinding] = []
        if let members = object(declaration["bindings"], at: path + ["bindings"], allowed: Set(object(declaration["bindings"])?.members.map(\.key.string) ?? [])) {
            for member in members.members {
                let bindingPath = path + ["bindings", member.key.string]
                guard let item = object(member.value, at: bindingPath, allowed: ["reference", "ifMissing"]),
                      let pattern = string(item["reference"], at: bindingPath + ["reference"], required: true) else { continue }
                let missing = enumValue(item["ifMissing"], at: bindingPath + ["ifMissing"], as: ContentReferenceBinding.MissingPolicy.self) ?? .error
                bindings.append(.reference(member.key.string, at: pattern, ifMissing: missing))
            }
        }
        guard let from, let transform, let schema else { return nil }
        return .init(name, from: from, transform: .file(transform), schema: schema, bindings: bindings, executionLimits: .init())
    }

    /// Non-reporting peek used to compute allowed keys for name-keyed maps.
    func object(_ value: JSON?) -> JSONObject? {
        if case .object(let object)? = value { return object } else { return nil }
    }

    mutating func collection(_ name: String, _ value: JSON, at path: [String]) -> ContentCollectionDefinition? {
        guard let object = object(value, at: path, allowed: ["mode", "sources", "format", "schema", "id", "defaults", "references"]) else { return nil }
        let mode = enumValue(object["mode"], at: path + ["mode"], as: ContentMode.self)
        if object["mode"] == nil { fail("required key 'mode' is missing", at: path + ["mode"]) }
        let schema = string(object["schema"], at: path + ["schema"], required: true)

        var sources: [ContentSource] = []
        if let items = array(object["sources"], at: path + ["sources"]) {
            for (index, item) in items.enumerated() {
                if let source = source(item, at: path + ["sources", String(index)]) { sources.append(source) }
            }
        } else if object["sources"] == nil {
            fail("required key 'sources' is missing", at: path + ["sources"])
        }

        let format = self.format(object["format"], at: path + ["format"])
        let id = self.id(object["id"], at: path + ["id"]) ?? .none
        var defaults: JSON?
        if let value = object["defaults"] {
            if case .object = value { defaults = value } else { fail("defaults must be an object", at: path + ["defaults"]) }
        }
        var references: [ContentReference] = []
        if let refs = self.object(object["references"]) {
            for member in refs.members {
                let refPath = path + ["references", member.key.string]
                switch member.value {
                case .string(let target): references.append(ContentReference(member.key.string, to: target))
                case .object:
                    if let ref = self.object(member.value, at: refPath, allowed: ["collection", "nullable"]),
                       let target = string(ref["collection"], at: refPath + ["collection"], required: true) {
                        references.append(ContentReference(member.key.string, to: target, nullable: bool(ref["nullable"], at: refPath + ["nullable"]) ?? false))
                    }
                default: fail("reference must be a collection name or an object", at: refPath)
                }
            }
        } else if object["references"] != nil {
            fail("references must be an object", at: path + ["references"])
        }

        guard let mode, let schema, let format else { return nil }
        return ContentCollectionDefinition(name: name, mode: mode, sources: sources, format: format, schema: schema,
                                           id: id, defaults: defaults, references: ContentReferences(references))
    }

    mutating func source(_ value: JSON, at path: [String]) -> ContentSource? {
        guard let object = object(value, at: path, allowed: ["file", "directory", "matching", "optional"]) else { return nil }
        let optional = bool(object["optional"], at: path + ["optional"]) ?? false
        switch (object["file"], object["directory"]) {
        case (let file?, nil):
            if object["matching"] != nil { fail("'matching' is only valid with 'directory'", at: path + ["matching"]) }
            return string(file, at: path + ["file"]).map { .file($0, optional: optional) }
        case (nil, let directory?):
            guard let directory = string(directory, at: path + ["directory"]) else { return nil }
            let pattern = string(object["matching"], at: path + ["matching"]) ?? "*"
            return .directory(directory, matching: pattern, optional: optional)
        default:
            fail("a source needs exactly one of 'file' or 'directory'", at: path); return nil
        }
    }

    mutating func format(_ value: JSON?, at path: [String]) -> (any ContentFormat)? {
        do {
            switch value {
            case nil: return try formats.make("json", options: nil)
            case .string(let name)?: return try formats.make(name, options: nil)
            case .object(let object)? where object.count == 1:
                guard case .object(let options) = object[0].value else {
                    fail("format options must be an object", at: path + [object[0].key.string]); return nil
                }
                return try formats.make(object[0].key.string, options: options)
            default:
                fail("format must be a name or an object with one format name", at: path); return nil
            }
        } catch is CancellationError {
            cancelled = true; return nil
        } catch let error as ContentError {
            fail(error.message, at: path); return nil
        } catch {
            fail("format could not be created", at: path); return nil
        }
    }

    mutating func id(_ value: JSON?, at path: [String]) -> ContentIDStrategy? {
        switch value {
        case nil: return nil
        case .string("none")?: return ContentIDStrategy.none
        case .string("fileStem")?: return .fileStem
        case .string("relativePathWithoutExtension")?: return .relativePathWithoutExtension
        case .object(let object)?:
            guard self.object(value, at: path, allowed: ["field"]) != nil,
                  let pointer = string(object["field"], at: path + ["field"], required: true) else { return nil }
            return .field(pointer)
        default:
            fail("id must be \"none\", \"fileStem\", \"relativePathWithoutExtension\" or {\"field\": pointer}", at: path); return nil
        }
    }

    mutating func view(_ name: String, _ value: JSON, at path: [String]) -> ContentViewDefinition? {
        guard let object = object(value, at: path, allowed: ["from", "filter", "sort", "offset", "limit", "groupBy", "groupOrder"]) else { return nil }
        let from = string(object["from"], at: path + ["from"], required: true)
        let filter = object["filter"].flatMap { self.filter($0, at: path + ["filter"]) }
        var sort: [ContentSortKey] = []
        for (index, item) in (array(object["sort"], at: path + ["sort"]) ?? []).enumerated() {
            let keyPath = path + ["sort", String(index)]
            guard let key = self.object(item, at: keyPath, allowed: ["pointer", "order", "missing"]),
                  let pointer = string(key["pointer"], at: keyPath + ["pointer"], required: true) else { continue }
            sort.append(ContentSortKey(pointer, enumValue(key["order"], at: keyPath + ["order"], as: ContentSortKey.Order.self) ?? .ascending,
                                       missing: enumValue(key["missing"], at: keyPath + ["missing"], as: ContentSortKey.MissingPlacement.self) ?? .last))
        }
        let groupOrder = enumValue(object["groupOrder"], at: path + ["groupOrder"], as: ContentViewDefinition.GroupOrder.self) ?? .firstAppearance
        guard let from else { return nil }
        return ContentViewDefinition(name, from: from, filter: filter, sort: sort,
                                     offset: int(object["offset"], at: path + ["offset"]) ?? 0,
                                     limit: int(object["limit"], at: path + ["limit"]),
                                     groupBy: string(object["groupBy"], at: path + ["groupBy"]), groupOrder: groupOrder)
    }

    mutating func filter(_ value: JSON, at path: [String]) -> ContentFilter? {
        guard case .object(let object) = value, object.count == 1 else {
            fail("a filter is an object with exactly one operator", at: path); return nil
        }
        let op = object[0].key.string, operand = object[0].value, opPath = path + [op]
        func comparison(_ valueKey: String) -> (String, JSON, ContentMissingPolicy)? {
            guard let args = self.object(operand, at: opPath, allowed: ["pointer", valueKey, "ifMissing"]),
                  let pointer = string(args["pointer"], at: opPath + ["pointer"], required: true) else { return nil }
            guard let compared = args[JSONKey(valueKey)] else { fail("required key '\(valueKey)' is missing", at: opPath + [valueKey]); return nil }
            guard args["ifMissing"] != nil else { fail("'ifMissing' (\"include\" or \"exclude\") is required", at: opPath + ["ifMissing"]); return nil }
            guard let missing = enumValue(args["ifMissing"], at: opPath + ["ifMissing"], as: ContentMissingPolicy.self) else { return nil }
            return (pointer, compared, missing)
        }
        switch op {
        case "equals": return comparison("value").map { .equals($0.0, $0.1, ifMissing: $0.2) }
        case "notEquals": return comparison("value").map { .notEquals($0.0, $0.1, ifMissing: $0.2) }
        case "oneOf":
            guard let (pointer, values, missing) = comparison("values") else { return nil }
            guard case .array(let items) = values else { fail("expected an array", at: opPath + ["values"]); return nil }
            return .oneOf(pointer, items, ifMissing: missing)
        case "exists": return string(operand, at: opPath, required: true).map { .exists($0) }
        case "missing": return string(operand, at: opPath, required: true).map { .missing($0) }
        case "all", "any":
            guard let items = array(operand, at: opPath) else { return nil }
            let parts = items.enumerated().compactMap { filter($1, at: opPath + [String($0)]) }
            guard parts.count == items.count else { return nil }
            return op == "all" ? .all(parts) : .any(parts)
        case "not": return filter(operand, at: opPath).map { .not($0) }
        default: fail("unknown filter operator '\(op)'", at: opPath); return nil
        }
    }
}

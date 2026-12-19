import JSON
import JSONSchema

/// A compiled Draft 2020-12 schema for one collection.
struct ContentSchema: Sendable {
    let path: String
    let compiled: CompiledJSONSchema
    let annotations: [JSONKey: ContentPropertyAnnotations]
    /// Whether known `format` values are asserted (``ContentConfiguration/formatAssertion``).
    var formatAssertion = false

    /// Compiles a schema file's bytes. Failures are reported as `invalidSchema`.
    static func compile(_ bytes: [UInt8], path: String, limits: ContentLimits) throws -> ContentSchema {
        let document: JSONDocument
        do { document = try JSONContentFormat.parse(bytes, file: path, limits: limits) } catch {
            try Task.checkCancellation()
            throw ContentError(error.code == .limitExceeded ? .limitExceeded : .invalidSchema,
                               "schema file is not valid JSON: \(error.message)", location: error.location)
        }
        let lines = document.sourceMap.map { ContentLineMap(sourceMap: $0, bytes: bytes) }
        let compiled: CompiledJSONSchema
        do {
            let schemaDocument = try JSONSchemaDocument(document.root)
            compiled = try JSONSchemaCompiler().compile(schemaDocument)
        } catch let failure as JSONSchemaCompilationFailure {
            try Task.checkCancellation()
            let pointer = failure.location
            let line = pointer.flatMap { p in lines?.line(for: Self.components(p.tokens, in: document.root)) }
            throw ContentError(.invalidSchema, "not a valid Draft 2020-12 schema (\(failure.category.rawValue))",
                               location: ContentLocation(file: path, line: line), pointer: pointer?.string)
        } catch {
            try Task.checkCancellation()
            throw ContentError(.invalidSchema, "not a valid Draft 2020-12 schema", location: ContentLocation(file: path))
        }
        let annotations = try authoredAnnotations(compiled.document.raw, path: path)
        return ContentSchema(path: path, compiled: compiled, annotations: annotations)
    }

    /// Reads only direct, authored property annotations from the same schema document.
    private static func authoredAnnotations(_ schema: JSON, path: String) throws -> [JSONKey: ContentPropertyAnnotations] {
        try Task.checkCancellation()
        guard case .object(let root) = schema, case .object(let properties)? = root["properties"] else { return [:] }
        var result: [JSONKey: ContentPropertyAnnotations] = [:]
        for member in properties.members {
            try Task.checkCancellation()
            guard case .object(let property) = member.value else { continue }
            func malformed(_ keyword: String, expected: String) -> ContentError {
                ContentError(.invalidSchema, "authored annotation '\(keyword)' must be \(expected)",
                             location: ContentLocation(file: path),
                             pointer: "/properties/\(ContentPointer.escape(member.key.string))/\(keyword)")
            }
            func text(_ keyword: String) throws -> String? {
                guard let value = property[keyword] else { return nil }
                guard case .string(let text) = value else { throw malformed(keyword, expected: "a string") }
                return text
            }
            let title = try text("title")
            let description = try text("description")
            let deprecated: Bool?
            if let value = property["deprecated"] {
                guard case .boolean(let flag) = value else { throw malformed("deprecated", expected: "a boolean") }
                deprecated = flag
            } else {
                deprecated = nil
            }
            if title != nil || description != nil || deprecated != nil {
                result[member.key] = ContentPropertyAnnotations(title: title, description: description, deprecated: deprecated)
            }
        }
        try Task.checkCancellation()
        return result
    }

    /// Validates one item. Returns one error per failing leaf keyword; empty when valid.
    func violations(of item: ContentDecodedItem, collection: String, location: ContentLocation) -> [ContentError] {
        let result: JSONValidationResult
        do {
            result = try compiled.validate(item.data, options: JSONSchemaOptions(formatAssertion: formatAssertion, output: .basic, diagnosticPolicy: .bestEffort))
        } catch let failure as JSONFailure where failure.category == .resource {
            return [ContentError(.limitExceeded, "schema evaluation exceeded a resource limit", collection: collection, location: location)]
        } catch {
            return [ContentError(.schemaViolation, "schema evaluation could not complete", collection: collection, location: location)]
        }
        guard !result.isValid else { return [] }

        // Basic output lists applicators (properties, allOf, $ref, ...) as well as the keywords that actually failed.
        // Keep only leaves: issues whose keyword location is not a prefix of another issue's keyword location.
        let keywordPaths = result.issues.map { $0.keywordLocation.tokens.map(\.string) }
        var errors: [ContentError] = []
        for (offset, issue) in result.issues.enumerated() {
            let path = keywordPaths[offset]
            let isParent = keywordPaths.enumerated().contains { other, otherPath in
                other != offset && otherPath.count > path.count && Array(otherPath.prefix(path.count)) == path
            }
            if isParent { continue }
            let components = Self.components(issue.instanceLocation.tokens, in: item.data)
            let line = item.lines?.line(for: components) ?? location.line
            errors.append(ContentError(.schemaViolation, Self.message(for: issue.keyword.string), collection: collection,
                                       location: ContentLocation(file: location.file, line: line, index: location.index),
                                       pointer: issue.instanceLocation.string, schemaLocation: issue.keywordLocation.string))
        }
        if errors.isEmpty {
            errors.append(ContentError(.schemaViolation, "value does not match the schema", collection: collection, location: location, pointer: ""))
        }
        return errors
    }

    /// Converts pointer tokens to typed path components by walking the value (arrays get indices).
    static func components(_ tokens: [JSONKey], in root: JSON) -> [JSONLocationComponent] {
        var current: JSON? = root
        var result: [JSONLocationComponent] = []
        for token in tokens {
            if case .array(let items) = current, let index = ContentPointer.arrayIndex(token.string) {
                result.append(.index(index)); current = index < items.count ? items[index] : nil
            } else {
                result.append(.key(token))
                if case .object(let object) = current { current = object[token] } else { current = nil }
            }
        }
        return result
    }

    static func message(for keyword: String) -> String {
        switch keyword {
        case "required": "a required property is missing"
        case "type": "value has the wrong type"
        case "additionalProperties", "unevaluatedProperties": "property is not allowed"
        case "enum": "value is not one of the allowed values"
        case "const": "value does not equal the required constant"
        case "minLength", "maxLength": "string length is out of range"
        case "minimum", "maximum", "exclusiveMinimum", "exclusiveMaximum": "number is out of range"
        case "pattern": "string does not match the required pattern"
        case "minItems", "maxItems": "array length is out of range"
        case "uniqueItems": "array items are not unique"
        case "format": "value does not match the required format"
        default: "value fails schema keyword '\(keyword)'"
        }
    }
}

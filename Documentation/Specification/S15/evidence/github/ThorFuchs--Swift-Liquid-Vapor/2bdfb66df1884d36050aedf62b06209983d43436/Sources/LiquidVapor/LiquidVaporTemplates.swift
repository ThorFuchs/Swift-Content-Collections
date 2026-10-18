// SPDX-License-Identifier: Apache-2.0
import Liquid

/// An immutable, already-parsed set of named templates. No filesystem/network access.
/// The same mapping serves root lookup and Liquid include/render partial lookup.
public struct LiquidVaporTemplates: Sendable {
    public struct Source: Sendable {
        public let name: String
        public let text: String
        public init(_ name: String, _ text: String) {
            self.name = name
            self.text = text
        }
        /// Reject malformed caller-provided bytes instead of inserting replacement characters.
        public init(_ name: String, utf8: [UInt8]) throws {
            guard let text = String(validating: utf8, as: UTF8.self) else {
                throw LiquidVaporError.invalidTemplateUTF8(name)
            }
            self.init(name, text)
        }
    }

    /// Exact caller-provided sources transformed into immutable parsed templates.
    /// A root may also appear as a partial, so its source can be counted twice in
    /// LiquidEngine's cumulative source admission; reserve that capacity here.
    public let compiled: [String: LiquidTemplate]
    public let count: Int

    public init(
        _ sources: [Source],
        syntaxMode: LiquidSyntaxMode = .lax,
        limits: LiquidLimits = .default,
        maxTemplates: Int = 512,
        maxNameUTF8Bytes: Int = 1024
    ) throws {
        try Task.checkCancellation()
        guard maxTemplates > 0 else { throw LiquidVaporError.tooManyTemplates }
        guard sources.count <= maxTemplates else { throw LiquidVaporError.tooManyTemplates }
        guard limits.sourceBytes > 0 else { throw LiquidVaporError.templateSourceCapacityExceeded }
        guard maxNameUTF8Bytes > 0 else { throw LiquidVaporError.templateNameCapacityExceeded }
        var seen: [String] = []
        var total = 0
        var longest = 0
        var pairs: [(String, LiquidTemplate)] = []
        for source in sources {
            try Task.checkCancellation()
            guard source.name.utf8.count <= maxNameUTF8Bytes else {
                throw LiquidVaporError.templateNameCapacityExceeded
            }
            try Self.validateName(source.name)
            for existing in seen {
                // Swift String equality can collapse canonically equivalent strings;
                // reject this ambiguity before constructing a [String: Value] map.
                if existing == source.name {
                    if existing.utf8.elementsEqual(source.name.utf8) {
                        throw LiquidVaporError.duplicateTemplateName(source.name)
                    }
                    throw LiquidVaporError.ambiguousTemplateAlias(source.name)
                }
                // Liquid's loader looks up both exact and .liquid-suffixed names.
                let lhs = Self.aliasRoot(existing)
                let rhs = Self.aliasRoot(source.name)
                if lhs == rhs { throw LiquidVaporError.ambiguousTemplateAlias(source.name) }
            }
            let size = source.text.utf8.count
            guard size <= limits.sourceBytes - total else {
                throw LiquidVaporError.templateSourceCapacityExceeded
            }
            total += size
            longest = max(longest, size)
            let parsed = try LiquidTemplate(source.text, syntaxMode: syntaxMode, limits: limits)
            pairs.append((source.name, parsed))
            seen.append(source.name)
        }
        // Every render hands the entire partial map to LiquidEngine, plus one
        // selected root. Reserve space for both rather than weaken its admission.
        guard longest <= limits.sourceBytes - total else {
            throw LiquidVaporError.templateSourceCapacityExceeded
        }
        self.compiled = Dictionary(uniqueKeysWithValues: pairs)
        self.count = sources.count
    }

    public func template(named name: String) throws -> LiquidTemplate {
        try Self.validateName(name)
        if let exact = compiled[name] { return exact }
        if let suffix = compiled[name + ".liquid"] { return suffix }
        throw LiquidVaporError.templateNotFound(name)
    }

    private static func aliasRoot(_ name: String) -> String {
        name.hasSuffix(".liquid") ? String(name.dropLast(7)) : name
    }

    private static func validateName(_ name: String) throws {
        if name.isEmpty { throw LiquidVaporError.emptyTemplateName }
        if name.hasPrefix("/") || name.contains("\\") || name.unicodeScalars.contains(where: { $0.value == 0 }) {
            throw LiquidVaporError.invalidTemplateName(name)
        }
        let parts = name.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw LiquidVaporError.invalidTemplateName(name)
        }
    }
}

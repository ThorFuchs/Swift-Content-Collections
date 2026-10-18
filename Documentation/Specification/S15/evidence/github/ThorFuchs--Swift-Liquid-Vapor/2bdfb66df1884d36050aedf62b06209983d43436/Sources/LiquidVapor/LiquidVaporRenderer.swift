// SPDX-License-Identifier: Apache-2.0
import Foundation
import Liquid
import Vapor

/// Vapor 5 adapter. No mutable shared request state, implicit template I/O,
/// request-data exposure, or modification to standard Liquid output semantics.
public struct LiquidVaporRenderer: ViewRenderer, Sendable {
    public let engine: LiquidEngine
    public let templates: LiquidVaporTemplates
    public let encoder: LiquidVaporContextEncoder

    public init(
        engine: LiquidEngine = .init(),
        templates: LiquidVaporTemplates,
        encoder: LiquidVaporContextEncoder = .init()
    ) {
        self.engine = engine
        self.templates = templates
        self.encoder = encoder
    }

    /// Vapor 5's ViewRenderer is selected when the Application is constructed.
    /// This implementation deliberately never projects a Request into template data.
    public func `for`(_ request: Request) -> any ViewRenderer { self }

    /// Convert an Encodable keyed model to an exact, bounded LiquidObject, then render.
    public func render<E: Encodable>(_ name: String, _ context: E) async throws -> View {
        try Task.checkCancellation()
        let parsed = try templates.template(named: name)
        let values = try encoder.encode(context)
        let output = try await engine.render(parsed, context: values, templates: templates.compiled)
        return try Self.finalizeView(output)
    }

    /// Optional API for applications that already construct a typed LiquidObject.
    /// Kept separately named because LiquidObject is intentionally not Encodable.
    public func renderLiquid(_ name: String, context: LiquidObject) async throws -> View {
        try Task.checkCancellation()
        let parsed = try templates.template(named: name)
        let output = try await engine.render(parsed, context: context, templates: templates.compiled)
        return try Self.finalizeView(output)
    }

    /// Both entry points publish through the same checked String-to-View boundary.
    static func finalizeView(_ output: String) throws -> View {
        try Task.checkCancellation()
        let data = Data(output.utf8)
        try Task.checkCancellation()
        return View(data: data)
    }
}

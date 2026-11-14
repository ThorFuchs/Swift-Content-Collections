import Foundation
import Liquid
import Testing

private func fixture() throws -> LiquidSystemEnvironment {
    let descriptor = try LiquidSystemDescriptor([.init("title", .text("Kept"))])
    let policy = try LiquidSystemPolicyIdentity(role:"host",bytes:[1,2],context:.htmlTextV1)
    let child: LiquidSystemValue = .decorated(.init(primary:.object([
        .init("key",.ordinary(.string("a"))),
        .init("é",.ordinary(.string("composed"))),
        .init("e\u{301}",.ordinary(.string("decomposed"))),
        .init("$descriptor",.ordinary(.string("literal")))
    ]),descriptor:descriptor,htmlText:.qualified("A &amp; B",policy)))
    return try LiquidSystemEnvironment([.init("items",.array([child]))])
}
private func render(_ source: String, environment: LiquidSystemEnvironment) async throws -> String {
    let template = try LiquidTemplate(source,syntaxMode:.strict2,extensionProfile:.closedSystemV1)
    return try await LiquidEngine(referenceTime:Date(timeIntervalSince1970:0)).render(template,environment:environment,registry:LiquidTemplateRegistry([]))
}

@Suite struct LiquidReleaseCompatibility {
    @Test func LIQUID_2_001_exactNamesAndOnceEncodedOutput() async throws {
        let result = try await render("{{ items[0]['é'] }}|{{ items[0]['e\u{301}'] }}|{{ items[0]['$descriptor'] }}|{{ items[0].$descriptor.title }}|{{ items[0].$htmlText }}",environment:fixture())
        #expect(result == "composed|decomposed|literal|Kept|A &amp; B")
    }
    @Test func LIQUID_2_002_selectionPreservesAndValueExtractionRemovesDecoration() async throws {
        let environment = try fixture()
        #expect(try await render("{% assign selected = items | where: 'key', 'a' | first %}{{ selected.$descriptor.title }}",environment:environment) == "Kept")
        do {
            _ = try await render("{{ items[0].$value.$descriptor }}",environment:environment)
            Issue.record("value extraction retained a descriptor")
        } catch let error as LiquidSystemError {
            #expect(error == .unavailable(property:.descriptor,state:.notAdmitted))
        }
    }
    @Test func LIQUID_2_003_missingRepresentationIsTyped() async throws {
        let value: LiquidSystemValue = .decorated(.init(primary:.ordinary(.null),plain:.notRequested,htmlText:.unavailable("withheld")))
        let environment = try LiquidSystemEnvironment([.init("v",value)])
        do { _ = try await render("{{ v.$plain }}",environment:environment); Issue.record("missing plain accepted") }
        catch let error as LiquidSystemError { #expect(error == .unavailable(property:.plain,state:.notRequested)) }
        do { _ = try await render("{{ v.$htmlText }}",environment:environment); Issue.record("unavailable HTML accepted") }
        catch let error as LiquidSystemError { #expect(error == .unavailable(property:.htmlText,state:.unavailable("withheld"))) }
    }
    @Test func LIQUID_2_004_syntaxAndAdmissionAreBounded() throws {
        #expect(throws:LiquidError.self) { try LiquidTemplate("{{ item.$unknown }}",extensionProfile:.closedSystemV1) }
        #expect(throws:LiquidError.self) { try LiquidTemplate("{{ item.$descriptor }}") }
        #expect(throws:LiquidSystemEnvironment.AdmissionError.duplicateName) {
            try LiquidSystemEnvironment([.init("x",.ordinary(.null)),.init("x",.ordinary(.null))])
        }
        #expect(throws:LiquidSystemEnvironment.AdmissionError.self) {
            try LiquidSystemEnvironment([.init("x",.ordinary(.null))],limits:.init(nodes:0))
        }
    }
    @Test func LIQUID_2_005_cancellationDoesNotPoisonFreshRender() async throws {
        let environment = try fixture()
        let cancelled = Task { () async throws -> String in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await render("{{ items[0].$descriptor.title }}",environment:environment)
        }
        do { _ = try await cancelled.value; Issue.record("cancelled render succeeded") }
        catch is CancellationError { }
        #expect(try await render("{{ items[0].$descriptor.title }}",environment:environment) == "Kept")
    }
}

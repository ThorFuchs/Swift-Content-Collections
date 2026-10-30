import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func jsonBudget(_ overrides: [ContentBudgetMetric:UInt64] = [:]) throws -> _ContentBudgetLedger {
    var caps = ContentOperationalPolicy.defaults(for:.build).caps
    for (key,value) in overrides { caps[key] = value }
    return .init(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.decoding)
}
private actor DecoderGate {
    var arrived = false
    var waiter: CheckedContinuation<Void,Never>?
    var continuation: CheckedContinuation<Void,Never>?
    func pause() async { arrived = true; waiter?.resume(); waiter=nil; await withCheckedContinuation { continuation=$0 } }
    func wait() async { if arrived { return }; await withCheckedContinuation { waiter=$0 } }
    func resume() { continuation?.resume(); continuation=nil }
}
@Suite struct JSONDocumentDecoderContracts {
    @Test func JSON_DOC_001_actualSingleDocumentAndProviderEOF() async throws {
        let b = try jsonBudget(), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:Array(#"{"b":2,"a":null}"#.utf8),maxUnit:3,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b)
        let actual = try #require(try await decoder.next())
        guard case .object(let object) = actual.value else { Issue.record("wrong root"); return }
        #expect(object.map { $0.key.string } == ["b","a"] && object.last?.value == .null)
        #expect(try await decoder.next() == nil)
        let summary = try await port.finish(); #expect(summary.bytes == 16)
        #expect(b.snapshot().spent[.workUnits,default:0] >= 8_000_000 && b.snapshot().pending[.workUnits,default:0] == 0)
    }
    @Test func JSON_DOC_002_lateGarbageAndIncompleteNeverYield() async throws {
        let cases: [(String,ContentFailureCode)] = [(#"{"a":1} !"#,.sourceDataRejected),("[1,2",.incompleteSourceInput),("",.incompleteSourceInput)]
        for (source,expected) in cases {
            let b = try jsonBudget(), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:Array(source.utf8),maxUnit:2,budget:b)
            let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b)
            do { _ = try await decoder.next(); Issue.record("bad document emitted") }
            catch let f as ContentFailure { #expect(f.code == expected) }
            await port.abort()
            do { _ = try await decoder.next(); Issue.record("failed decoder resumed") }
            catch let f as ContentFailure { #expect(f.code == expected) }
            #expect(b.snapshot().spent[.workUnits,default:0] >= 8_000_000)
        }
    }
    @Test func JSON_DOC_003_nullIsValueNotEmpty() async throws {
        let b = try jsonBudget(), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:Array("null".utf8),maxUnit:1,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b), root = try #require(try await decoder.next())
        #expect(root.value == .null)
        #expect(try await decoder.next() == nil)
        let result = try await port.finish(); #expect(result.bytes == 4)
    }
    @Test func JSON_DOC_004_abortAfterNativeReturnSuppressesResult() async throws {
        let b = try jsonBudget(), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:Array("true".utf8),maxUnit:4,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b), gate = DecoderGate()
        await decoder._setAfterNative { await gate.pause() }
        let operation = Task { try await decoder.next() }
        await gate.wait(); await decoder.abort(); await port.abort()
        #expect(b.snapshot().live[.retainedBytes,default:0] >= 33_554_432)
        await gate.resume()
        do { _ = try await operation.value; Issue.record("aborted value escaped") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        #expect(b.snapshot().spent[.workUnits,default:0] >= 8_000_000)
        #expect(b.snapshot().live[.retainedBytes,default:0] < 33_554_432)
    }
    @Test func JSON_DOC_005_lowWorkFailsBeforeNativeAdmission() async throws {
        let b = try jsonBudget([.workUnits:7_999_999]), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:Array("true".utf8),maxUnit:4,budget:b)
        do { _ = try _ContentJSONDocumentDecoder(input:input,budget:b); Issue.record("underfunded decoder admitted") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded) }
        await port.abort()
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 0)
    }
    @Test func JSON_DOC_006_outputRetainsRegionUntilLastOwner() async throws {
        let b = try jsonBudget()
        func obtain() async throws -> _ContentJSONDocumentValue {
            let (input,port) = try _ContentMemoryByteInputPort.memory(bytes:Array("[1,null]".utf8),maxUnit:2,budget:b)
            let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b)
            let value = try #require(try await decoder.next())
            #expect(try await decoder.next() == nil); _ = try await port.finish(); return value
        }
        var value: _ContentJSONDocumentValue? = try await obtain()
        b.close(); #expect(value?.value == .array([.number(JSONNumber(integer:1)),.null]))
        #expect(b.snapshot().live[.retainedBytes,default:0] >= 33_554_432)
        value = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func JSON_DOC_007_overlappingPullCannotStealValue() async throws {
        let b = try jsonBudget(), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:Array("true".utf8),maxUnit:4,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b), gate = DecoderGate()
        await decoder._setAfterNative { await gate.pause() }
        let operation = Task { try await decoder.next() }
        await gate.wait()
        do { _ = try await decoder.next(); Issue.record("concurrent parser pull accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        await gate.resume(); let value = try await operation.value
        #expect(value?.value == .boolean(true))
        await decoder._setAfterNative(nil); #expect(try await decoder.next() == nil); _ = try await port.finish()
    }
    @Test func JSON_DOC_008_duplicateKeysAndCancelledEOFFailClosed() async throws {
        let b = try jsonBudget(), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:Array(#"{"a":1,"a":2}"#.utf8),maxUnit:2,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b)
        do { _ = try await decoder.next(); Issue.record("duplicate keys accepted") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        await port.abort()
        let q = try jsonBudget(), (i,p) = try _ContentMemoryByteInputPort.memory(bytes:Array("null".utf8),maxUnit:4,budget:q)
        let d = try _ContentJSONDocumentDecoder(input:i,budget:q); _ = try await d.next(); #expect(try await d.next() == nil)
        _ = q.observe(.cancelled,phase:.decoding,signal:.sigterm)
        do { _ = try await d.next(); Issue.record("cancel became EOF") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        await p.abort()
    }

    @Test func JSON_DOC_009_effectiveNativeClampAndFullDebit() async throws {
        let b = try jsonBudget([.numericWorkUnits:31]), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:Array("true".utf8),maxUnit:4,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b)
        let limits = await decoder.nativeLimits
        #expect(limits[.numericWorkUnits] == 31 && limits[.cancellationQuantum] == 7 && limits[.workUnits] == 8_000_000)
        #expect(b.snapshot().spent[.numericWorkUnits,default:0] == 31 && b.snapshot().spent[.workUnits,default:0] == 8_000_000)
        #expect((try await decoder.next())?.value == .boolean(true)); #expect(try await decoder.next() == nil)
        _ = try await port.finish()
    }

}

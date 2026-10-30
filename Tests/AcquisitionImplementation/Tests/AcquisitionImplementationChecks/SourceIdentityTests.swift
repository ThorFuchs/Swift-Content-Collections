import Testing
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition

private func sourceIDBudget(_ caps: [ContentBudgetMetric:UInt64] = [:]) throws -> _ContentBudgetLedger {
    var values = ContentOperationalPolicy.defaults(for:.build).caps
    for (key,value) in caps { values[key] = value }
    return .init(policy:try .init(caps:values,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
@Suite struct SourceIdentityContracts {
    @Test func SOURCE_ID_001_exactScalarIdentityAndHash() throws {
        let composed = ContentSourceID(exact:"é"), decomposed = ContentSourceID(exact:"e\u{301}")
        #expect(composed != decomposed && Set([composed,decomposed]).count == 2)
        #expect(ContentSourceID(exact:"A") != ContentSourceID(exact:"a"))
        let budget = try sourceIDBudget(), admitted = try _ContentAdmittedSourceName.admit(composed,budget:budget)
        #expect(try admitted.matches(composed,budget:budget))
        #expect(try !admitted.matches(decomposed,budget:budget))
    }
    @Test func SOURCE_ID_002_emptyZeroExactAndOverflow() throws {
        for (name,cap,expected): (String,UInt64,ContentFailureCode?) in [("",4,.invalidProfileConfiguration),("a",0,.limitExceeded),("é",2,nil),("é",1,.limitExceeded)] {
            let b = try sourceIDBudget([.logicalIdentifierUTF8Bytes:cap])
            do {
                let result = try _ContentAdmittedSourceName.admit(.init(exact:name),budget:b)
                #expect(expected == nil && result.id.exact.utf8.elementsEqual(name.utf8))
            } catch let f as ContentFailure {
                #expect(f.code == expected)
                if f.code == .limitExceeded { #expect(f.resource?.metric == "logicalIdentifierUTF8Bytes" && f.resource?.limit == cap) }
            }
        }
    }
    @Test func SOURCE_ID_003_ancestorClampsAndNoForeignLedger() throws {
        let root = try sourceIDBudget([.logicalIdentifierUTF8Bytes:2]), child = try root.child([.logicalIdentifierUTF8Bytes:4])
        let own = try _ContentAdmittedSourceName.admit(.init(exact:"xy"),budget:child)
        let foreign = try sourceIDBudget()
        do { _ = try own.matches(.init(exact:"xy"),budget:foreign); Issue.record("foreign ledger accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(root.snapshot().primary == nil)
        #expect(try own.matches(.init(exact:"xy"),budget:child))
        let limitedRoot = try sourceIDBudget([.logicalIdentifierUTF8Bytes:2])
        let limitedChild = try limitedRoot.child([.logicalIdentifierUTF8Bytes:4])
        do { _ = try _ContentAdmittedSourceName.admit(.init(exact:"xyz"),budget:limitedChild); Issue.record("ancestor cap bypassed") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.limit == 2) }
    }
    @Test func SOURCE_ID_004_cancelAndRetainedOwnerAfterClose() throws {
        let b = try sourceIDBudget()
        var own: _ContentAdmittedSourceName? = try _ContentAdmittedSourceName.admit(.init(exact:"owner"),budget:b)
        b.close(); #expect(own?.id.exact == "owner" && b.snapshot().live[.retainedBytes,default:0] > 0)
        own = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
        let cancelled = try sourceIDBudget(); _ = cancelled.observe(.cancelled,phase:.admission,signal:.sigterm)
        do { _ = try _ContentAdmittedSourceName.admit(.init(exact:"owner"),budget:cancelled); Issue.record("cancelled name accepted") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }
}

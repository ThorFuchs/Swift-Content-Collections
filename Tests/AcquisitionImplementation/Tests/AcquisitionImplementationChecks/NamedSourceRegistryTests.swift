import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func namedBudget(identifier: UInt64 = 256) throws -> _ContentBudgetLedger {
    var caps = ContentOperationalPolicy.defaults(for:.build).caps; caps[.logicalIdentifierUTF8Bytes] = identifier
    return .init(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
private func named(_ name:String,_ value:UInt8) throws -> ContentSourceRegistry.Registration {
    try ContentJSONDecoder.memoryDocumentRegistration(name:name,configurationRevision:Array(repeating:value,count:32))
}
@Suite struct NamedSourceRegistryContracts {
    @Test func NAMED_REGISTRY_001_exactNamesRevisionsAndDuplicates() throws {
        let a = try named("é",1), b = try named("e\u{301}",1), c = try named("é",2)
        let registry = try ContentSourceRegistry(registrations:[a,b,c])
        #expect(a != b && a != c && Set([a,b,c]).count == 3)
        #expect(registry.contains(a) && registry.contains(b) && registry.contains(c))
        #expect(a.providerDefinitionFingerprint == b.providerDefinitionFingerprint && a.formatDefinitionFingerprint == c.formatDefinitionFingerprint)
        do { _ = try ContentSourceRegistry(registrations:[a,b,a]); Issue.record("duplicate accepted") }
        catch let f as ContentFailure { #expect(f.code == .invalidProfileConfiguration) }
    }
    @Test func NAMED_REGISTRY_002_limitsAtHostConfiguration() throws {
        do { _ = try named("",1); Issue.record("empty name accepted") }
        catch let f as ContentFailure { #expect(f.code == .invalidProfileConfiguration) }
        do { _ = try named(String(repeating:"x",count:257),1); Issue.record("oversized name accepted") }
        catch let f as ContentFailure { #expect(f.code == .invalidProfileConfiguration) }
        do { _ = try ContentJSONDecoder.memoryDocumentRegistration(name:"x",configurationRevision:[1]); Issue.record("short revision accepted") }
        catch let f as ContentFailure { #expect(f.code == .invalidProfileConfiguration) }
        let values = try (0..<65).map { try named("r\($0)",UInt8($0)) }
        _ = try ContentSourceRegistry(registrations:Array(values.prefix(64)))
        do { _ = try ContentSourceRegistry(registrations:values); Issue.record("oversized registry accepted") }
        catch let f as ContentFailure { #expect(f.code == .invalidProfileConfiguration) }
    }
    @Test func NAMED_REGISTRY_003_realSelectionRetainsHostIdentityAndOptions() async throws {
        let b = try namedBudget(), first = try named("first",1), selected = try named("second",2)
        let host = try ContentSourceRegistry(registrations:[first,selected])
        let registry = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host,selectedRegistration:selected)
        #expect(registry.selectedRegistration == selected)
        let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
            format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.completeFormatRevision,source:.init(exact:"s"),
            bytes:Array("null".utf8),maxUnit:2,budget:b)
        let record = try #require(try await opening.coordinator.next())
        #expect(record.profileRegistration?.selectedRegistration == selected && record.effectiveOptionsRevision?.count == 32)
        #expect(try await opening.coordinator.next() == nil); let coverage = try await opening.coordinator.finish(); try coverage.verify(record:record,budget:b)
    }
    @Test func NAMED_REGISTRY_004_foreignSelectionAndAncestorCapDenyBeforeOpening() throws {
        let a = try named("aa",1), other = try named("bb",1), host = try ContentSourceRegistry(registrations:[a])
        let b = try namedBudget()
        do { _ = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host,selectedRegistration:other); Issue.record("foreign selection admitted") }
        catch let f as ContentFailure { #expect(f.code == .incompatibleAdapterProfile) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 0)
        let tight = try namedBudget(identifier:1)
        do { _ = try _ContentMemoryJSONRegistry(budget:tight,hostRegistry:host,selectedRegistration:a); Issue.record("name cap bypassed") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == "logicalIdentifierUTF8Bytes") }
        #expect(tight.snapshot().spent[.sourceBytes,default:0] == 0)
    }
    @Test func NAMED_REGISTRY_005_retainedRegistrySelectionLivesAfterClose() async throws {
        let b = try namedBudget()
        func obtain() async throws -> _ContentMemoryJSONRootRecord {
            let selected = try named("host",9), host = try ContentSourceRegistry(registrations:[selected])
            let registry = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host,selectedRegistration:selected)
            let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.completeFormatRevision,source:.init(exact:"s"),
                bytes:Array("null".utf8),maxUnit:2,budget:b)
            let record = try #require(try await opening.coordinator.next()); #expect(try await opening.coordinator.next() == nil)
            _ = try await opening.coordinator.finish(); return record
        }
        var record: _ContentMemoryJSONRootRecord? = try await obtain(); b.close()
        #expect(record?.profileRegistration?.selectedRegistration?.name == "host" && b.snapshot().live[.retainedBytes,default:0] >= 33_554_432)
        record = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func NAMED_REGISTRY_006_optionalDigestBindsCompletedRegisteredBytes() async throws {
        for enabled in [false, true] {
            let b = try namedBudget(), selected = try named("host", 1)
            let host = try ContentSourceRegistry(registrations:[selected])
            let registry = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host,selectedRegistration:selected)
            var bytes = Array("null".utf8)
            let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.completeFormatRevision,source:.init(exact:"s"),
                bytes:bytes,maxUnit:2,budget:b,hashBytes:enabled)
            bytes[0] = 0x21
            let record = try #require(try await opening.coordinator.next())
            #expect(record.value == .null)
            #expect(try await opening.coordinator.next() == nil)
            let coverage = try await opening.coordinator.finish()
            try coverage.verify(record:record,budget:b)
            #expect(coverage.sourceBytes == 4 && coverage.attemptID == opening.attempt.attemptID)
            if enabled {
                #expect(coverage.observedBlob?.description == "sha256:74234e98afe7498fb5daf1f36ac2d78acc339464f950703b8c019892f982b90b")
            } else { #expect(coverage.observedBlob == nil) }
        }
    }
    @Test func NAMED_REGISTRY_007_invalidTailCannotCompleteDigest() async throws {
        let b = try namedBudget(), selected = try named("host", 1)
        let host = try ContentSourceRegistry(registrations:[selected])
        let registry = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host,selectedRegistration:selected)
        let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
            format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.completeFormatRevision,source:.init(exact:"s"),
            bytes:Array("null !".utf8),maxUnit:2,budget:b,hashBytes:true)
        do { _ = try await opening.coordinator.next(); Issue.record("invalid tail produced a record") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        do { _ = try await opening.coordinator.finish(); Issue.record("invalid tail produced completion") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        do { _ = try await opening.attempt.port.finish(); Issue.record("invalid tail produced a digest") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
    }
    @Test func NAMED_REGISTRY_008_digestCoverageRejectsForeignRecord() async throws {
        let b = try namedBudget(), selected = try named("host", 1)
        let host = try ContentSourceRegistry(registrations:[selected])
        let registry = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host,selectedRegistration:selected)
        func open() throws -> _ContentRegisteredMemoryJSONOpening {
            try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.completeFormatRevision,source:.init(exact:"s"),
                bytes:Array("null".utf8),maxUnit:2,budget:b,hashBytes:true)
        }
        let first = try open(), second = try open()
        let record = try #require(try await first.coordinator.next())
        #expect(try await first.coordinator.next() == nil)
        let coverage = try await first.coordinator.finish()
        let foreign = try #require(try await second.coordinator.next())
        do { try coverage.verify(record:foreign,budget:b); Issue.record("foreign record accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(record.attemptID != foreign.attemptID)
        _ = await second.coordinator.abort()
    }
}

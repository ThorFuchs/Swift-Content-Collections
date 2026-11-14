import Testing
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func headerBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,
                          deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}

@Suite struct SourceHeaderContracts {
    @Test func SOURCE_HEADER_001_actualRegisteredOpeningBindsProvisionalIdentities() async throws {
        let budget = try headerBudget()
        let registration = try ContentJSONDecoder.memoryDocumentRegistration(name:"host",configurationRevision:Array(repeating:7,count:32))
        let host = try ContentSourceRegistry(registrations:[registration])
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:host,selectedRegistration:registration)
        func open(_ source: String) throws -> _ContentRegisteredMemoryJSONOpening {
            try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:registration.formatProfile,formatRevision:registry.completeFormatRevision,
                source:.init(exact:source),bytes:Array("null".utf8),maxUnit:2,budget:budget)
        }
        let first = try open("é"), second = try open("e\u{301}")
        let header = try #require(first.header), other = try #require(second.header)
        #expect(header.sourceID == .init(exact:"é") && header.sourceID != other.sourceID)
        #expect(header.attemptID == first.attempt.attemptID && header.attemptID != other.attemptID)
        #expect(header.registration == registration && header.registration.name == "host")
        #expect(header.registration.providerProfile == "memory-bytes-v1")
        #expect(header.registration.formatProfile == registration.formatProfile)
        // The header is observable before even the first source pull.
        let record = try #require(try await first.coordinator.next())
        #expect(record.attemptID == header.attemptID)
        #expect(try await first.coordinator.next() == nil)
        let coverage = try await first.coordinator.finish()
        try coverage.verify(record:record,budget:budget)
        _ = await second.coordinator.abort()
    }

    @Test func SOURCE_HEADER_002_escapingAliasesRetainTheirOwnRealRegionsAfterClose() async throws {
        let budget = try headerBudget()
        func obtain() async throws -> ContentSourceHeader {
            let registration = try ContentJSONDecoder.memoryDocumentRegistration(name:"owned",configurationRevision:Array(repeating:9,count:32))
            let host = try ContentSourceRegistry(registrations:[registration])
            let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:host,selectedRegistration:registration)
            let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:registration.formatProfile,formatRevision:registry.completeFormatRevision,
                source:.init(exact:"name"),bytes:Array("null".utf8),maxUnit:2,budget:budget)
            let header = try #require(opening.header)
            _ = await opening.coordinator.abort()
            return header
        }
        var header: ContentSourceHeader? = try await obtain()
        var source: ContentSourceID? = header?.sourceID
        var registration: ContentSourceRegistry.Registration? = header?.registration
        var attempt: ContentSourceAttemptID? = header?.attemptID
        budget.close()
        #expect(header?.sourceID == .init(exact:"name") && registration?.name == "owned" && attempt != nil)
        let all = budget.snapshot().live[.retainedBytes,default:0]
        header = nil
        let aliases = budget.snapshot().live[.retainedBytes,default:0]
        #expect(aliases > 0 && aliases < all && source?.exact == "name" && registration?.name == "owned" && attempt != nil)
        source = nil
        let withoutSource = budget.snapshot().live[.retainedBytes,default:0]
        #expect(withoutSource > 0 && withoutSource < aliases && registration?.name == "owned" && attempt != nil)
        registration = nil
        let withoutRegistration = budget.snapshot().live[.retainedBytes,default:0]
        #expect(withoutRegistration > 0 && withoutRegistration < withoutSource && attempt != nil)
        attempt = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }

    @Test func SOURCE_HEADER_003_crossLedgerSelectionCannotIssue() throws {
        let owner = try headerBudget(), foreign = try headerBudget()
        let registration = ContentJSONDecoder.memoryDocumentRegistration
        let host = try ContentSourceRegistry(registrations:[registration])
        let selection = try host.admitSelection(registration,budget:owner)
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:[48],maxUnit:1,budget:foreign)
        do {
            _ = try ContentSourceHeader.registeredMemory(attempt:attempt,selection:selection,budget:foreign)
            Issue.record("foreign registration selection issued a header")
        } catch let failure as ContentFailure { #expect(failure.code == .evidenceMismatch) }
    }

    @Test func SOURCE_HEADER_004_privateUnregisteredOpeningDoesNotIssueHeader() async throws {
        let budget = try headerBudget(), registry = try _ContentMemoryJSONRegistry(budget:budget)
        let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
            format:ContentJSONDecoder.memoryDocumentRegistration.formatProfile,formatRevision:registry.formatRevision,
            source:.init(exact:"source"),bytes:[48],maxUnit:1,budget:budget)
        #expect(opening.header == nil)
        _ = await opening.coordinator.abort()
    }

    @Test func SOURCE_HEADER_005_cancellationBeforeIssuancePreservesFirstCause() async throws {
        let budget = try headerBudget(), registration = ContentJSONDecoder.memoryDocumentRegistration
        let host = try ContentSourceRegistry(registrations:[registration])
        let selection = try host.admitSelection(registration,budget:budget)
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:[48],maxUnit:1,budget:budget)
        let before = budget.snapshot().live[.retainedBytes,default:0]
        _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        do {
            _ = try ContentSourceHeader.registeredMemory(attempt:attempt,selection:selection,budget:budget)
            Issue.record("cancelled attempt issued a header")
        } catch let failure as ContentFailure {
            #expect(failure.code == .cancelled && failure.signal == .sigterm)
        }
        #expect(budget.snapshot().primary?.signal == .sigterm)
        #expect(budget.snapshot().live[.retainedBytes,default:0] == before)
        await attempt.port.abort()
    }

    @Test func SOURCE_HEADER_006_headerDoesNotRetainMemorySourceBuffer() async throws {
        let budget = try headerBudget()
        func obtain() async throws -> (ContentSourceHeader, UInt64) {
            let registration = ContentJSONDecoder.memoryDocumentRegistration
            let host = try ContentSourceRegistry(registrations:[registration])
            let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:host)
            let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:registration.formatProfile,formatRevision:registry.completeFormatRevision,
                source:.init(exact:"source"),bytes:Array(repeating:UInt8(0x20),count:1_048_576),maxUnit:1024,budget:budget)
            let header = try #require(opening.header)
            let before = budget.snapshot().live[.retainedBytes,default:0]
            #expect(before >= 1_048_576)
            _ = await opening.coordinator.abort()
            return (header,before)
        }
        let (header,before) = try await obtain()
        let after = budget.snapshot().live[.retainedBytes,default:0]
        #expect(after > 0 && before >= after && before - after >= 1_048_576)
        #expect(header.sourceID.exact == "source")
        withExtendedLifetime(header) {}
    }
}

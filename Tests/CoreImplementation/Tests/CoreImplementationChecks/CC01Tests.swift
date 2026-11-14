import Testing
import JSON
import Synchronization
@testable import ContentCollectionsCore

// These are private carrier/ledger fixtures, not accepted store generations,
// media receipts, source completions, native quarantines or CLI delivery proofs.
private enum CC01 {
    static func gen(_ byte: UInt8 = 1) throws -> ContentGenerationID { try .init(verifiedBytes: Array(repeating: byte, count: 16)) }
    static func rev(_ byte: UInt8 = 2) throws -> ContentRevisionID { try .init(verifiedBytes: Array(repeating: byte, count: 32)) }
    static func store() throws -> ContentStoreID { try .init(verifiedBytes: Array(repeating: 3, count: 16)) }
    static let scope = ContentGenerationScopeID(exact: "scope")
    static let collection = ContentCollectionID(exact: "records")
    static func ledger(_ caps: [ContentBudgetMetric: UInt64] = [:], start: ContinuousClock.Instant = .now) throws -> _ContentBudgetLedger {
        var values = ContentOperationalPolicy.defaults(for: .build).caps
        for (metric, cap) in caps { values[metric] = cap }
        return _ContentBudgetLedger(policy: try .init(caps: values, deadlineMilliseconds: 300000), phase: .reading, start: start)
    }
    static func value(_ json: JSON = .null, path: ContentValuePath = .init(), budget: _ContentBudgetLedger,
                      rootRepresentations: [JSONKey: ContentRepresentationAvailability] = [:]) throws -> ContentValue {
        let generation = try gen(), revision = try rev()
        var metadata: [ContentValuePath: _ContentNodeMetadata] = [:]
        let rootPath = path
        var stack = [(json, path)]
        while let (node, path) = stack.popLast() {
            metadata[path] = .init(descriptor: .init(id: .init(generationID: generation, ordinal: UInt64(metadata.count)),
                schemaIdentity: .init(documentRevision: revision, registryRevision: revision, profileRevision: revision), schemaAuthority: .authored,
                variantRevision: revision, semanticPlanRevision: revision, title: "", description: "", titleOrigins: [], descriptionOrigins: [],
                requiredInParent: .notApplicable, allowsNull: .known(true), annotations: [:]),representations: path == rootPath ? rootRepresentations : [:])
            switch node {
            case .object(let object): for field in object { stack.append((field.value,path.appending(.property(field.key)))) }
            case .array(let array): for index in array.indices { stack.append((array[index],path.appending(.index(UInt64(index))))) }
            default: break
            }
        }
        return try .prepare(verifiedJSON: json, address: .init(generationID: generation, collectionID: collection, path: path),
                            metadata: metadata, retention: budget.reserve(.retainedBytes, amount: 4096), generationLifetime: .init(onRelease: {}), budget: budget)
    }
    static func entry(_ ordinal: UInt64, budget: _ContentBudgetLedger) throws -> ContentEntry {
        let value = try value(.object(JSONObject()),path: .init(segments: [.index(ordinal)]), budget: budget)
        return try .init(locator: .init(generationID: gen(), collectionID: collection, ordinal: ordinal), stableID: nil, value: value)
    }
    static func binding(_ selection: ContentPageContinuation.Selection = .records(collection), generation: UInt8 = 1) throws -> _ContentPageBinding {
        try .init(storeID: store(), generationID: gen(generation), scopeID: scope, selection: selection,
                  definitionRevision: rev(), orderRevision: rev(), readProfileRevision: rev())
    }
    static func resource(_ id: JSONKey = "r", length: UInt64 = 3, media: String = "application/octet-stream") throws -> ContentResource {
        try .init(reference: .init(generationID: gen(), id: .init(exact: id), revision: .init(revision: rev())),
                  blobID: .init(verifiedBytes: Array(repeating: 4, count: 32)), mediaType: media, mediaProfileRevision: rev(),
                  byteLength: length, provenanceRevision: rev(), dependencies: [])
    }
    static func manifest(budget: _ContentBudgetLedger, profiles: [ContentGenerationManifest.EngineProfile] = []) throws -> ContentGenerationManifest {
        let revision = try rev()
        return try .init(verifiedStoreID: store(), scopeID: scope, generationID: gen(), buildID: .init(verifiedBytes: Array(repeating: 5, count: 16)),
            planRevision: revision, planArtifact: revision,
            expectedActive: .init(storeID: store(), scopeID: scope, selectionEpoch: 0, generationID: nil, authorityRevision: revision),
            engineProfiles: profiles, durabilityProfile: .init(kind: .processResident, backendProfileRevision: revision), targets: [], removedCollections: [], views: [],
            productCatalog: revision, sourceEvidence: revision, stageEvidence: revision, dependencyLedger: revision,
            authorityTransition: revision, acceptancePolicy: revision, artifacts: [],
            retention: budget.reserve(.retainedBytes,amount: 4096),lifetime: .init(onRelease: {}),budget: budget)
    }
}

@Suite struct CC01CoreContracts {
    @Test func CC01_001_residentProductsStrictUTF8LengthAndSharedLifetime() throws {
        let ledger = try CC01.ledger(), resource = try CC01.resource(), releases = Mutex(0)
        do { _ = try PreparedContentResource(verified: resource,bytes: [1,2,3],limit: 0,lifetime: .init(onRelease: {}),budget: ledger); Issue.record("zero cap accepted") }
        catch let failure as ContentFailure { #expect(failure.code == .readLimitExceeded) }
        var retained: PreparedContentResource?
        do {
            let product = try PreparedContentResource(verified: resource, bytes: [1,2,3], limit: 3,
                lifetime: .init { releases.withLock { $0 += 1 } }, budget: ledger)
            retained = product; #expect(product.bytes == [1,2,3]); #expect(ledger.snapshot().live[.retainedBytes] == 131)
        }
        ledger.close(); #expect(retained?.resource.reference.id.exact == "r"); #expect(releases.withLock { $0 } == 0)
        withExtendedLifetime(retained) {}; retained = nil
        #expect(releases.withLock { $0 } == 1); #expect(ledger.snapshot().live[.retainedBytes] == 0)
        let other = try CC01.ledger(), owner = ContentValueAddress(generationID: try CC01.gen(), collectionID: CC01.collection, path: .init())
        let revision = try CC01.rev()
        let body = try ContentBody(association: .init(owner: owner, name: "main", revision: revision, qualificationRevision: revision),
            mediaType: "text/plain", encoding: .utf8, profileRevision: revision, byteLength: 1, provenanceRevision: revision,
            dependencies: [], resources: [], budget: other)
        #expect(throws: ContentFailure.self) { try PreparedContentBody(verified: body, utf8: [255], limit: 1, lifetime: .init(onRelease: {}), budget: other) }
        let prepared = try PreparedContentBody(verified: body, utf8: [65], limit: 1, lifetime: .init(onRelease: {}), budget: other)
        #expect(prepared.text == "A"); #expect(prepared.body.owner == owner)
        let representation = ContentRepresentation(name: .init(exact: "text"), mediaType: "text/plain", byteLength: 1,
            receipt: .init(owner: owner, sourceRevision: revision, outputRevision: revision, converterRevision: revision, qualifierRevision: revision, context: .plainText))
        #expect(throws: ContentFailure.self) { try PreparedContentRepresentation(verified: representation, utf8: [], limit: 1, lifetime: .init(onRelease: {}), budget: other) }
        let text = try PreparedContentRepresentation(verified: representation, utf8: [66], limit: 1, lifetime: .init(onRelease: {}), budget: other)
        #expect(text.text == "B"); #expect(text.context == .plainText)
        withExtendedLifetime([prepared.text,text.text]) {}
    }
    @Test func CC01_002_pagesKeepOriginalPositionsAndTokenBinding() throws {
        let ledger = try CC01.ledger(), binding = try CC01.binding(), entry = try CC01.entry(7, budget: ledger)
        // A package carrier fixture only. SCCC checksum/codec execution is T05.
        let token = try ContentPageContinuation(verifiedBytes: [83,67,67,67,0,1], binding: binding, nextPosition: 9, population: 10,
            retention: ledger.reserve(.retainedBytes, amount: 1024), budget: ledger)
        let page = try ContentRecordPage(entries: [entry], continuation: token, binding: binding, population: 10, limit: 1, lifetime: .init(onRelease: {}), budget: ledger)
        #expect(page.entries.first?.locator.ordinal == 7); #expect(!page.complete); #expect(page.continuation?.nextPosition == 9)
        #expect(throws: ContentFailure.self) { try ContentRecordPage(entries: [], continuation: token, binding: binding, population: 10, limit: 1, lifetime: .init(onRelease: {}), budget: ledger) }
        #expect(throws: ContentFailure.self) { try ContentRecordPage(entries: [entry], continuation: token, binding: CC01.binding(generation: 2), population: 10, limit: 1, lifetime: .init(onRelease: {}), budget: ledger) }
        #expect(throws: ContentFailure.self) { try ContentRecordPage(entries: [entry,entry], continuation: nil, binding: binding, population: 10, limit: 2, lifetime: .init(onRelease: {}), budget: ledger) }
        let ref = try ContentViewEntryReference(locator: entry.locator, stableTarget: nil)
        let a = try ContentViewItem(viewOrdinal: 2, reference: ref, entry: entry), b = try ContentViewItem(viewOrdinal: 8, reference: ref, entry: entry)
        let view = try ContentViewPage(items: [a,b], continuation: nil, binding: CC01.binding(.view(.init(exact: "v"))), population: 9, limit: 2, lifetime: .init(onRelease: {}), budget: ledger)
        #expect(view.items.map(\.viewOrdinal) == [2,8]); #expect(view.items.map(\.entry.locator.ordinal) == [7,7])
        let empty = try ContentCatalogPage(collections: [], positions: [], continuation: nil, binding: CC01.binding(.catalog), population: 0, limit: 0, lifetime: .init(onRelease: {}), budget: ledger)
        #expect(empty.complete); #expect(empty.collections.isEmpty)
        let revision = try CC01.rev()
        let collection = try ContentCollection(id: CC01.collection,definitionRevision: revision,rootMode: .document,
            schemaIdentity: .init(documentRevision: revision,registryRevision: revision,profileRevision: revision),schemaAuthority: .authored,recordCount: nil)
        let catalog = try ContentCatalogPage(collections: [collection],positions: [0],continuation: nil,binding: CC01.binding(.catalog),population: 1,limit: 1,lifetime: .init(onRelease: {}),budget: ledger)
        #expect(catalog.collections.first?.recordCount == nil)
        #expect(throws: ContentFailure.self) { try ContentCollection(id: CC01.collection,definitionRevision: revision,rootMode: .records,
            schemaIdentity: collection.schemaIdentity,schemaAuthority: .authored,recordCount: nil) }
        ledger.close(); #expect(page.entries.first?.value.kind == .object)
    }
    @Test func PAGE_001_catalogOrderingUsesExactMeteredUTF8() throws {
        let revision = try CC01.rev()
        func collection(_ name: String) throws -> ContentCollection {
            try .init(id: .init(exact: JSONKey(name)), definitionRevision: revision, rootMode: .document,
                      schemaIdentity: .init(documentRevision: revision, registryRevision: revision, profileRevision: revision),
                      schemaAuthority: .authored, recordCount: nil)
        }
        let prefix = String(repeating: "x", count: 1024)
        let values = try [collection(prefix + "a"), collection(prefix + "b")]
        func page(_ values: [ContentCollection], _ ledger: _ContentBudgetLedger) throws -> ContentCatalogPage {
            try .init(collections: values, positions: [0,1], continuation: nil,
                      binding: CC01.binding(.catalog), population: 2, limit: 2,
                      lifetime: .init(onRelease: {}), budget: ledger)
        }
        let baseline = try CC01.ledger()
        let result = try page(values, baseline)
        let work = baseline.snapshot().spent[.workUnits, default: 0]
        #expect(result.collections.count == 2 && work >= 1026)
        let exact = try CC01.ledger([.workUnits: work, .retainedBytes: 256])
        let exactResult = try page(values, exact)
        #expect(exactResult.collections.count == 2 && exact.snapshot().live[.retainedBytes] == 256)
        let insufficient = try CC01.ledger([.workUnits: work - 1])
        #expect(throws: ContentFailure.self) { _ = try page(values, insufficient) }
        #expect(insufficient.snapshot().live[.retainedBytes, default: 0] == 0)
        let scalars = try [collection("e\u{301}"), collection("é")]
        _ = try page(scalars, CC01.ledger())
        #expect(throws: ContentFailure.self) { _ = try page(Array(scalars.reversed()), CC01.ledger()) }
        #expect(throws: ContentFailure.self) { _ = try page([scalars[0], scalars[0]], CC01.ledger()) }
    }
    @Test func PAGE_002_catalogReservationAndCancellationDoNotIssue() throws {
        let revision = try CC01.rev()
        let value = try ContentCollection(id: .init(exact: "a"), definitionRevision: revision, rootMode: .document,
            schemaIdentity: .init(documentRevision: revision, registryRevision: revision, profileRevision: revision),
            schemaAuthority: .authored, recordCount: nil)
        func page(_ ledger: _ContentBudgetLedger) throws -> ContentCatalogPage {
            try .init(collections: [value], positions: [0], continuation: nil, binding: CC01.binding(.catalog),
                      population: 1, limit: 1, lifetime: .init(onRelease: {}), budget: ledger)
        }
        let denied = try CC01.ledger([.retainedBytes: 0])
        #expect(throws: ContentFailure.self) { _ = try page(denied) }
        #expect(denied.snapshot().live[.retainedBytes, default: 0] == 0)
        let exact = try CC01.ledger([.retainedBytes: 192])
        let accepted = try page(exact)
        #expect(exact.snapshot().live[.retainedBytes] == 192)
        exact.close(); #expect(accepted.collections.count == 1)
        let cancelled = try CC01.ledger()
        _ = cancelled.observe(.cancelled, phase: .reading, signal: .sigterm)
        #expect(throws: ContentFailure.self) { _ = try page(cancelled) }
        #expect(cancelled.snapshot().primary?.code == .cancelled)
        #expect(cancelled.snapshot().live[.retainedBytes, default: 0] == 0)
    }
    @Test func PAGE_003_tokenOwnsLedgerAfterCloseWithoutPagePin() throws {
        let ledger = try CC01.ledger(), binding = try CC01.binding(), minimum: UInt64 = 6 + 512 + 5 + 7
        var token: ContentPageContinuation? = try .init(verifiedBytes: [83,67,67,67,0,1], binding: binding,
            nextPosition: 1, population: 2, retention: ledger.reserve(.retainedBytes, amount: minimum), budget: ledger)
        var alias = token
        #expect(ledger.snapshot().live[.retainedBytes] == minimum)
        ledger.close(); token = nil
        #expect(alias?.nextPosition == 1 && ledger.snapshot().live[.retainedBytes] == minimum)
        alias = nil
        #expect(ledger.snapshot().live[.retainedBytes] == 0)
    }
    @Test func PAGE_004_tokenRejectsUnderReservationAndForeignLedger() throws {
        let binding = try CC01.binding(), a = try CC01.ledger(), foreign = try CC01.ledger()
        #expect(throws: ContentFailure.self) {
            _ = try ContentPageContinuation(verifiedBytes: [83,67,67,67,0,1], binding: binding, nextPosition: 1,
                population: 2, retention: a.reserve(.retainedBytes, amount: 529), budget: a)
        }
        #expect(a.snapshot().live[.retainedBytes, default: 0] == 0)
        let donor = try CC01.ledger()
        #expect(throws: ContentFailure.self) {
            _ = try ContentPageContinuation(verifiedBytes: [83,67,67,67,0,1], binding: binding, nextPosition: 1,
                population: 2, retention: donor.reserve(.retainedBytes, amount: 1024), budget: foreign)
        }
        #expect(donor.snapshot().live[.retainedBytes, default: 0] == 0)
        let cancelled = try CC01.ledger(), lease = try cancelled.reserve(.retainedBytes, amount: 1024)
        _ = cancelled.observe(.cancelled, phase: .reading, signal: .sigterm)
        do {
            _ = try ContentPageContinuation(verifiedBytes: [], binding: binding, nextPosition: 0,
                population: 1, retention: lease, budget: cancelled)
            Issue.record("cancelled token issued")
        } catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        lease.release()
    }
    @Test func CC01_003_generationCarrierBindingDoesNotCertifyClosure() throws {
        let ledger = try CC01.ledger(), revision = try CC01.rev(), manifest = try CC01.manifest(budget: ledger)
        #expect(manifest.format == "scc-manifest-v1"); #expect(manifest.artifacts.isEmpty)
        #expect(ContentArtifactKind.allCases.count == 15)
        #expect(throws: ContentFailure.self) { try CC01.manifest(budget: ledger, profiles: [.init(name: "z", revision: revision), .init(name: "a", revision: revision)]) }
        #expect(throws: ContentFailure.self) { try ContentGenerationManifest.Target(collectionID: CC01.collection, definitionRevision: revision, rootMode: .document,
            recordCount: 0, rootArtifact: revision, schemaArtifact: revision, authorityArtifact: revision, semanticArtifact: revision, identityIndex: nil) }
        let blob = try ContentBlobID(verifiedBytes: Array(repeating: 4,count: 32))
        #expect(throws: ContentFailure.self) { try ContentArtifactRecord(verifiedRevision: revision, blobID: blob, kind: .resource, format: "raw-bytes-1", byteLength: 0,
            context: .null, dependencies: [.init(role: "r",ordinal: 1,revision: revision),.init(role: "r",ordinal: 1,revision: revision)], retention: ledger.reserve(.retainedBytes, amount: 4096), lifetime: .init(onRelease: {}), budget: ledger) }
        let verification = ContentSealVerification(semanticManifestRevision: revision, catalogLayout: .init(revision: revision, byteLength: 1),
            manifestLayout: .init(revision: revision, byteLength: 1), physicalRootSetRevision: revision, physicalRootCount: 1, verifierRevision: revision, profileRevision: revision)
        let seal = try SealedContentGeneration(verifiedManifest: manifest, manifestRevision: revision, manifestBlobID: blob, acceptanceRevision: revision, verification: verification)
        let result = try ContentActiveState(storeID: CC01.store(), scopeID: CC01.scope, selectionEpoch: 1, generationID: CC01.gen(), authorityRevision: revision)
        let receipt = try ContentActivationReceipt(verifiedRequestID: .init(verifiedBytes: Array(repeating: 6,count: 16)), seal: seal,
            predecessor: manifest.expectedActive, result: result, activationPolicyRevision: revision, commitEvidenceRevision: revision)
        #expect(receipt.predecessor.selectionEpoch == 0); #expect(receipt.result.selectionEpoch == 1)
        #expect(throws: ContentFailure.self) { try ContentActivationReceipt(verifiedRequestID: receipt.requestID, seal: seal, predecessor: result, result: result,
            activationPolicyRevision: revision, commitEvidenceRevision: revision) }
    }
    @Test func CC01_004_exposureMetadataAbsenceAndAddressChecks() throws {
        let ledger = try CC01.ledger(), value = try CC01.value(JSON.parse(#"{"v":null}"#),budget: ledger,rootRepresentations: ["text": .notRequested]), revision = try CC01.rev()
        let limits = ContentExposureLimits.defaults
        #expect(limits.caps.count == ContentExposureLimits.Metric.allCases.count)
        #expect(try limits.tightened([.bindings: 1000]).caps[.bindings] == 64)
        #expect(throws: ContentFailure.self) { try ContentExposureLimits(caps: [:]) }
        #expect(throws: ContentFailure.self) { try PreparedContentBinding.Descriptor(address: value.address, fields: [.title: .text("private")], visibility: .none) }
        let projection = try _ContentDescriptorProjection(limits:limits,budget:ledger)
        var facts = _ContentDescriptorFacts(); facts.title = .known("")
        let projected = try projection.prepare(owner:value.address,facts:facts,visibility:.publicDescriptor(fields:[.title],policyRevision:revision))
        let descriptor = try #require(projected.value)
        let binding = try PreparedContentBinding(name: "item", generationID: CC01.gen(), selection: .value(value), descriptors: [descriptor], representations: [], resources: [], pageInfo: nil, limits: limits, budget: ledger)
        let missingAddress = ContentValueAddress(generationID: try CC01.gen(), collectionID: CC01.collection,path: .init(segments: [.property("absent")]))
        let absent = try PreparedContentBinding.Descriptor(address: missingAddress, fields: [:], visibility: .publicDescriptor(fields:[],policyRevision:revision))
        #expect(throws: ContentFailure.self) { try PreparedContentBinding(name: "item",generationID: CC01.gen(),selection: .value(value),descriptors: [absent],representations: [],resources: [],pageInfo: nil,limits: limits,budget: ledger) }
        var counters = Dictionary(uniqueKeysWithValues: ContentExposureLimits.Metric.allCases.map { ($0,UInt64(0)) })
        counters[.bindings] = 2; counters[.reportEntries] = 11; counters[.representationSlots] = 1; counters[.descriptorFields] = 1
        counters[.descriptorTextUTF8Bytes] = 5
        let slot = try ContentExposureReport.Binding.Representation(owner: value.address,name: .init(exact: "text"),availability: .notRequested)
        let report = try ContentExposureReport(storeID: CC01.store(), generationID: CC01.gen(), planRevision: revision, policyRevision: revision,
            bindings: [.init(name: "omitted",outcome: .omittedMissing,selectedAddresses: [],pageInfo: nil),.init(name: "item",outcome: .present,selectedAddresses: [value.address],pageInfo: nil,representations: [slot],descriptors:[projected.report])],
            counters: counters,limitations: [.logicalAccountingOnly],limits: limits,budget: ledger)
        let exposure = try PreparedContentExposure(bindings: [binding],verifiedReport: report,limits: limits,
            retention: ledger.reserve(.retainedBytes,amount: 4096),lifetime: .init(onRelease: {}),budget: ledger)
        #expect(exposure.bindings.count == 1); #expect(exposure.report.bindings.count == 2)
        #expect(exposure.report.bindings.last?.representations.count == 1)
        #expect(throws: ContentFailure.self) { try ContentExposureReport.Binding.Representation(owner: value.address,name: .init(exact: "x"),availability: .optionalFailure(.init(code: .limitExceeded,phase: .representation))) }
        #expect(throws: ContentFailure.self) { try PreparedContentExposure(bindings: [],verifiedReport: report,limits: limits,
            retention: ledger.reserve(.retainedBytes,amount: 4096),lifetime: .init(onRelease: {}),budget: ledger) }
        let pageInfo = try ContentExposurePageInfo(binding: CC01.binding(),positions: [],continuation: nil,population: 0,limit: 0,budget: ledger)
        #expect(!pageInfo.hasMore); #expect(pageInfo.positions.isEmpty)
    }
    @Test func EXPOSURE_CARRIER_001_recordLimitDoesNotRejectValueSubtrees() throws {
        let ledger = try CC01.ledger(), value = try CC01.value(.null, budget: ledger)
        let zero = try ContentExposureLimits.defaults.tightened([.recordsPerBinding: 0])
        let valueBinding = try PreparedContentBinding(name: "item", generationID: CC01.gen(), selection: .value(value),
            descriptors: [], representations: [], resources: [], pageInfo: nil, limits: zero, budget: ledger)
        if case .value(let actual) = valueBinding.selection { #expect(actual.kind == .null) }
        else { Issue.record("value binding changed selection") }

        let entry = try CC01.entry(0, budget: ledger), binding = try CC01.binding()
        let page = try ContentRecordPage(entries: [entry], continuation: nil, binding: binding, population: 1, limit: 1,
            lifetime: .init(onRelease: {}), budget: ledger)
        do {
            _ = try PreparedContentBinding(name: "records", generationID: CC01.gen(), selection: .records(page),
                descriptors: [], representations: [], resources: [], pageInfo: nil, limits: zero, budget: ledger)
            Issue.record("zero record limit admitted a record")
        } catch let failure as ContentFailure { #expect(failure.code == .exposureLimitExceeded) }
        let exact = try ContentExposureLimits.defaults.tightened([.recordsPerBinding: 1])
        let accepted = try PreparedContentBinding(name: "records", generationID: CC01.gen(), selection: .records(page),
            descriptors: [], representations: [], resources: [], pageInfo: nil, limits: exact, budget: ledger)
        if case .records(let selected) = accepted.selection { #expect(selected.entries.count == 1) }
        else { Issue.record("record binding changed selection") }
    }
    @Test func EXPOSURE_CARRIER_002_pageReportMustMatchSelection() throws {
        let ledger = try CC01.ledger(), revision = try CC01.rev(), limits = ContentExposureLimits.defaults
        let entry = try CC01.entry(0, budget: ledger), records = try CC01.binding()
        let page = try ContentRecordPage(entries: [entry], continuation: nil, binding: records, population: 1, limit: 1,
            lifetime: .init(onRelease: {}), budget: ledger)
        let actualInfo = try ContentExposurePageInfo(binding: records, positions: [0], continuation: nil, population: 1, limit: 1, budget: ledger)
        let otherInfo = try ContentExposurePageInfo(binding: CC01.binding(.view(.init(exact: "other"))), positions: [0],
            continuation: nil, population: 1, limit: 1, budget: ledger)
        let selected = try PreparedContentBinding(name: "items", generationID: CC01.gen(), selection: .records(page),
            descriptors: [], representations: [], resources: [], pageInfo: actualInfo, limits: limits, budget: ledger)
        var counters = Dictionary(uniqueKeysWithValues: ContentExposureLimits.Metric.allCases.map { ($0, UInt64(0)) })
        counters[.bindings] = 1; counters[.reportEntries] = 1
        func report(_ info: ContentExposurePageInfo) throws -> ContentExposureReport {
            try .init(storeID: CC01.store(), generationID: CC01.gen(), planRevision: revision, policyRevision: revision,
                bindings: [.init(name: "items", outcome: .present, selectedAddresses: [entry.value.address], pageInfo: info)],
                counters: counters, limitations: [.selectedPage], limits: limits, budget: ledger)
        }
        func exposure(_ report: ContentExposureReport) throws -> PreparedContentExposure {
            try .init(bindings: [selected], verifiedReport: report, limits: limits,
                retention: ledger.reserve(.retainedBytes, amount: 4096), lifetime: .init(onRelease: {}), budget: ledger)
        }
        let accepted = try exposure(report(actualInfo))
        #expect(accepted.report.bindings[0].pageInfo?.selection == .records(CC01.collection))
        do { _ = try exposure(report(otherInfo)); Issue.record("foreign page selection admitted") }
        catch let failure as ContentFailure { #expect(failure.code == .evidenceMismatch) }
    }
    @Test func CC01_005_publicationDescriptorCollisionAndMediaGate() throws {
        let ledger = try CC01.ledger(), revision = try CC01.rev(), resource = try CC01.resource()
        let policy = ContentPublicationPolicy(verifiedRevision: revision,canonicalBaseOrigin: "https://example.invalid",canonicalPathScope: "/content/",
            accessPartitionRevision: revision,deliveryProfileRevision: revision,retentionPolicyRevision: revision)
        let suffix = "g/" + resource.generationID.description + "/r/" + String(repeating: "04",count: 32) + ".bin"
        let a = try ContentPublicationResource(verifiedResource: resource,resourceArtifact: revision,media: .attachment,mediaReceiptArtifact: nil,policy: policy,routeSuffix: suffix)
        let b = try ContentPublicationResource(verifiedResource: CC01.resource("s"),resourceArtifact: revision,media: .attachment,mediaReceiptArtifact: nil,policy: policy,routeSuffix: suffix)
        let map = try ContentPublicationMap(verifiedRevision: revision,generationID: CC01.gen(),policy: policy,resources: [a,b],limit: 2,retention: ledger.reserve(.retainedBytes,amount:4096),lifetime:.init(onRelease:{}),budget: ledger)
        #expect(map.resources.count == 2); #expect(a.sameDelivery(as: b)); #expect(a.disposition == .attachment)
        let different = try ContentPublicationResource(verifiedResource: CC01.resource("s",length: 4),resourceArtifact: revision,media: .attachment,mediaReceiptArtifact: nil,policy: policy,routeSuffix: suffix)
        #expect(throws: ContentFailure.self) { try ContentPublicationMap(verifiedRevision: revision,generationID: CC01.gen(),policy: policy,resources: [a,different],limit: 2,retention: ledger.reserve(.retainedBytes,amount:4096),lifetime:.init(onRelease:{}),budget: ledger) }
        #expect(throws: ContentFailure.self) { try ContentPublicationResource(verifiedResource: CC01.resource(media: "image/png"),resourceArtifact: revision,media: .png,mediaReceiptArtifact: nil,policy: policy,routeSuffix: "ignored") }
        let foreignPolicy = ContentPublicationPolicy(verifiedRevision: try CC01.rev(7),canonicalBaseOrigin: "https://example.invalid",canonicalPathScope: "/content/",accessPartitionRevision: revision,deliveryProfileRevision: revision,retentionPolicyRevision: revision)
        #expect(throws: ContentFailure.self) { try ContentPublicationMap(verifiedRevision: revision,generationID: CC01.gen(),policy: foreignPolicy,resources: [a],limit: 1,retention: ledger.reserve(.retainedBytes,amount:4096),lifetime:.init(onRelease:{}),budget: ledger) }
    }
    @Test func CC01_006_tabularDeclarationAndPreparedExportAreDistinctFromWriter() throws {
        let column = try ContentTabularColumn(header: "é",path: .init(segments: [.property("a.b"),.index(0)]),kind: .scalar,missing: .literalText("M"),null: .literalText("N"))
        let other = try ContentTabularColumn(header: JSONKey("e\u{301}"),path: .init(),kind: .jsonCell,missing: .reject,null: .reject)
        let policy = try ContentTabularExportPolicy(columns: [column,other],formula: .rejectRiskyText,maximumColumns: 2,maximumFieldUTF8Bytes: 8)
        #expect(policy.columns.count == 2)
        #expect(throws: ContentFailure.self) { try ContentTabularExportPolicy(columns: [column,column],formula: .preserveText,maximumColumns: 2,maximumFieldUTF8Bytes: 8) }
        #expect(throws: ContentFailure.self) { try ContentTabularColumn(header: "x",path: .init(),kind: .string,missing: .literalText("same"),null: .literalText("same")) }
        for text in [" =formula","\t+formula","\r\n@formula","\u{0}","\u{7f}"] {
            #expect(throws: ContentFailure.self) { try ContentTabularExportPolicy.checkText(text,formula: .rejectRiskyText,limit: 32) }
        }
        try ContentTabularExportPolicy.checkText("\u{a0}=notASCIIWhitespace",formula: .rejectRiskyText,limit: 64)
        try ContentTabularExportPolicy.checkText(" =deliberate",formula: .preserveText,limit: 64)
        let revision = try CC01.rev(), ledger = try CC01.ledger()
        let report = try ContentExportReport(generationID: CC01.gen(),selection: .value(collection: CC01.collection,path: .init()),format: .jsonValueV1,
            profileRevision: revision,policyRevision: revision,rowCount: 1,byteCount: 5,workUnits: 10,limitations: [.logicalAccountingOnly])
        let output = try PreparedContentExport(verifiedBytes: Array("null\n".utf8),report: report,byteLimit: 5,rowLimit: 1,lifetime: .init(onRelease: {}),budget: ledger)
        #expect(output.bytes == Array("null\n".utf8)); #expect(output.format == .jsonValueV1)
        #expect(throws: ContentFailure.self) { try PreparedContentExport(verifiedBytes: [],report: report,byteLimit: 5,rowLimit: 1,lifetime: .init(onRelease: {}),budget: ledger) }
        #expect(throws: ContentFailure.self) { try ContentExportReport(generationID: CC01.gen(),selection: .page(.records(CC01.collection)),format: .csvV1,
            profileRevision: revision,policyRevision: revision,rowCount: 0,byteCount: 0,workUnits: 0,limitations: []) }
    }
}

@Suite struct CC01OperationalContracts {
    private actor AdmissionRendezvous {
        var waiters: [CheckedContinuation<Void, Never>] = []
        func arrive() async {
            await withCheckedContinuation { continuation in
                waiters.append(continuation)
                if waiters.count == 2 { for waiter in waiters { waiter.resume() } }
            }
        }
    }
    @Test func CC01_007_exactAncestorSpentPendingAndScopeFailure() throws {
        let root = try CC01.ledger([.workUnits: 11]), child = try root.child([.workUnits: 5])
        try root.charge(.workUnits,amount: 5); try child.charge(.workUnits,amount: 3)
        try child.charge(.workUnits,amount: 2)
        #expect(root.snapshot().spent[.workUnits] == 11); #expect(child.snapshot().spent[.workUnits] == 5)
        let other = try CC01.ledger([.workUnits: 11]), restricted = try other.child([.workUnits: 5])
        try other.charge(.workUnits,amount: 5); try restricted.charge(.workUnits,amount: 3)
        #expect(throws: ContentFailure.self) { try restricted.charge(.workUnits,amount: 3) }
        #expect(other.snapshot().spent[.workUnits] == 9); #expect(restricted.snapshot().spent[.workUnits] == 3)
        #expect(throws: ContentFailure.self) { try other.child([:]) }
        let escrow = try CC01.ledger([.workUnits: 100]); try escrow.charge(.workUnits,amount: 60)
        let a = try escrow.beginAllowance([.workUnits: 20]), b = try escrow.beginAllowance([.workUnits: 20])
        #expect(escrow.snapshot().pending[.workUnits] == 40)
        #expect(throws: ContentFailure.self) { try escrow.beginAllowance([.workUnits: 1]) }
        a.close(); b.close(); #expect(escrow.snapshot().spent[.workUnits] == 100)
        let rejected = try CC01.ledger([.workUnits: 100]); try rejected.charge(.workUnits,amount: 60)
        let pending = try rejected.beginAllowance([.workUnits: 20])
        #expect(throws: ContentFailure.self) { try rejected.beginAllowance([.workUnits: 21]) }
        #expect(rejected.snapshot().pending[.workUnits] == 20); #expect(rejected.snapshot().spent[.workUnits] == 60)
        pending.close()
    }
    @Test func CC01_008_actualReportMappingAndRejectedProvenanceChallenges() throws {
        let bytes = Array("123456789012345678901234567890".utf8)
        var limits = JSONLimits.balanced; limits[.retainedBytes] = 65536
        let genuine = try JSONParser(options: .init(limits: limits)).parseWithReport(bytes)
        #expect(genuine.statistics.accountingVersion == 1); #expect(genuine.statistics.domain == .parsing)
        #expect(genuine.statistics[.workUnits] > 0)
        print("CC01_REPORT parser-v1 accountingVersion=\(genuine.statistics.accountingVersion) domain=parsing workUnits=\(genuine.statistics[.workUnits]) numericWorkUnits=\(genuine.statistics[.numericWorkUnits]) peakLogicalRetainedBytes=\(genuine.statistics.peakLogicalRetainedBytes)")
        let ledger = try CC01.ledger(), allowance = try ledger.beginAllowance([.workUnits: 10000,.numericWorkUnits: 10000])
        try ledger.charge(.sourceBytes,amount: UInt64(bytes.count))
        let product = try allowance.parseJSON(bytes,limits: limits)
        #expect(ledger.snapshot().spent[.workUnits] == genuine.statistics[.workUnits])
        #expect(ledger.snapshot().spent[.numericWorkUnits] == genuine.statistics[.numericWorkUnits])
        #expect(ledger.snapshot().spent[.sourceBytes] == UInt64(bytes.count))
        #expect(ledger.snapshot().live[.retainedBytes] == 65536)
        #expect(genuine.statistics.peakLogicalRetainedBytes < 65536)
        withExtendedLifetime(product) {}
        // These invalidate real reports on the actual adapter path; they are
        // rejection-logic fault tests, never fabricated success reports.
        for challenge: _ContentParseChallenge in [.wrongVersion,.wrongDomain,.foreignInvocation,.overReport,.duplicate] {
            let root = try CC01.ledger(), escrow = try root.beginAllowance([.workUnits: 10000,.numericWorkUnits: 10000])
            do { _ = try escrow._challengeParse(bytes,limits: limits,challenge: challenge); Issue.record("invalid binding accepted") }
            catch let failure as ContentFailure { #expect(failure.code == .accountingFailure) }
            let expected = challenge == .duplicate ? genuine.statistics[.workUnits] : 10000
            #expect(root.snapshot().spent[.workUnits] == expected); #expect(root.snapshot().pending[.workUnits] == 0)
            #expect(root.snapshot().live[.retainedBytes] == 0)
            print("CC01_REPORT_CHALLENGE \(challenge) rejected workDebit=\(expected) pending=0")
            escrow.close(); #expect(root.snapshot().spent[.workUnits] == expected)
        }
    }
    @Test func CC01_009_concurrentEscrowAdmissionCannotOverbook() async throws {
        let root = try CC01.ledger([.workUnits: 100]), rendezvous = AdmissionRendezvous()
        let accepted = await withTaskGroup(of: ContentBudgetAllowance?.self, returning: [ContentBudgetAllowance].self) { group in
            for _ in 0..<2 { group.addTask { await rendezvous.arrive(); return try? root.beginAllowance([.workUnits: 60]) } }
            var values: [ContentBudgetAllowance] = []; for await value in group { if let value { values.append(value) } }; return values
        }
        #expect(accepted.count == 1); #expect(root.snapshot().pending[.workUnits] == 60)
        for allowance in accepted { allowance.consumeRemaining(); allowance.close() }
        #expect(root.snapshot().spent[.workUnits] == 60); #expect(root.snapshot().pending[.workUnits] == 0)
        print("CC01_RENDEZVOUS ancestor-admission arrivals=2 accepted=1 spent=60 pending=0")
    }
    @Test func CC01_010_monotonicDeadlineControlAndCleanupAfterFailure() throws {
        let start = ContinuousClock.now, root = try CC01.ledger(start: start)
        #expect(root.snapshot().controlState == .admitted)
        let child = try root.child([:],deadlineMilliseconds: 1000)
        #expect(child.snapshot().deadlineMilliseconds == 1000)
        let descendant = try child.child([:],deadlineMilliseconds: 300000)
        #expect(descendant.snapshot().deadlineMilliseconds == 1000)
        try descendant.checkpoint(at: start.advanced(by: .milliseconds(999)))
        #expect(root.snapshot().controlState == .running)
        #expect(throws: ContentFailure.self) { try descendant.checkpoint(at: start.advanced(by: .milliseconds(1000))) }
        #expect(root.snapshot().primary?.code == .deadlineExceeded); #expect(root.snapshot().controlState == .stopping)
        #expect(root.snapshot().primary?.resource?.attemptedUsage == 1000)
        let cleanup = try root.beginCleanup(at: start)
        #expect(root.snapshot().controlState == .cleaning)
        try cleanup.charge(.operations,amount: 1)
        #expect(throws: ContentFailure.self) { try cleanup.charge(.sources,amount: 1) }
        #expect(root.snapshot().primary?.code == .deadlineExceeded)
        #expect(root.snapshot().secondary.last?.code == .authorityRevoked)
        #expect(cleanup.finish(.completed,pendingNative: false) == .failed)
        #expect(root.snapshot().controlState == .quiescent)
        #expect(cleanup.finish(.completed,pendingNative: false) == .failed)
        #expect(throws: ContentFailure.self) { try root.charge(.workUnits,amount: 1) }
    }
    @Test func CC01_011_cleanupDeadlineQuarantineProjectionAndFirstFailure() throws {
        let start = ContinuousClock.now, root = try CC01.ledger(), cleanup = try root.beginCleanup(at: start)
        let lease = try cleanup.reserve(bytes: 100)
        #expect(throws: ContentFailure.self) { try cleanup.checkpoint(at: start.advanced(by: .milliseconds(2000))) }
        #expect(cleanup.finish(.completed,pendingNative: true) == .timedOut)
        #expect(root.snapshot().controlState == .quarantined)
        #expect(cleanup.snapshot().live[.retainedBytes] == 100)
        lease.release(); lease.release(); #expect(cleanup.snapshot().live[.retainedBytes] == 0)
        let other = try CC01.ledger(), failed = try other.beginCleanup()
        #expect(failed.finish(.failed,pendingNative: false) == .failed)
        #expect(other.snapshot().primary?.code == .cleanupFailed)
        #expect(ContentOperationDisposition(cleanup: .pending).exitCode(primary: nil,complete: true) == 7)
    }
    @Test func CC01_012_policyTighteningAndAttestationIsNotPublicEvidence() throws {
        let policy = ContentOperationalPolicy.defaults(for: .build)
        let tight = try policy.tightened(caps: [.sourceBytes: 64,.records: 3],deadlineMilliseconds: 2000,cancellationQuantum: 7)
        #expect(tight.root == .build); #expect(tight.caps[.sourceBytes] == 64); #expect(tight.cancellationQuantum == 7)
        #expect(try tight.tightened(caps: [.sourceBytes: 100],deadlineMilliseconds: 3000).deadlineMilliseconds == 2000)
        #expect(try tight.tightened(caps: [.sourceBytes: 100]).caps[.sourceBytes] == 64)
        let root = _ContentBudgetLedger(policy: tight,phase: .acquisition)
        let local = try root.child([.sourceBytes: 32]); #expect(throws: ContentFailure.self) { try local.charge(.sourceBytes,amount: 33) }
        #expect(root.snapshot().spent[.sourceBytes] == nil)
        let revision = Array(repeating: UInt8(1),count: 32), build = Array(repeating: UInt8(2),count: 20)
        #expect(throws: ContentFailure.self) { try ContentCapabilityEvidence(profile: "p",revision: revision,level: .runtimeQualified,target: "mac",buildRevision: build,pinSetDigest: revision,checkEvidenceDigest: nil) }
        let evidence = try ContentCapabilityEvidence(profile: "p",revision: revision,level: .runtimeQualified,target: "mac",buildRevision: build,pinSetDigest: revision,checkEvidenceDigest: revision)
        let request = try ContentCapabilityRequirement(profile: "p",revision: revision,target: "mac",required: true,guarantee: .logicalBounds)
        let inspected = try ContentCapabilityEvidence(profile: "p",revision: revision,level: .sourceInspected,target: "mac",buildRevision: build,pinSetDigest: revision,checkEvidenceDigest: nil)
        #expect(throws: ContentFailure.self) { try _contentAdmitCapabilities([request],verified: [.init(hostVerified: inspected,guarantees: [.logicalBounds])],buildRevision: build,pinSetDigest: revision,budget: CC01.ledger()) }
        #expect(throws: ContentFailure.self) { try _contentAdmitCapabilities([request],verified: [],buildRevision: build,pinSetDigest: revision,budget: CC01.ledger()) }
        try _contentAdmitCapabilities([request],verified: [.init(hostVerified: evidence,guarantees: [.logicalBounds])],buildRevision: build,pinSetDigest: revision,budget: CC01.ledger())
        #expect(throws: ContentFailure.self) { try _contentAdmitCapabilities([request],verified: [.init(hostVerified: evidence,guarantees: [.logicalBounds])],
            buildRevision: Array(repeating: 3,count: 20),pinSetDigest: revision,budget: CC01.ledger()) }
        #expect(throws: ContentFailure.self) { try _contentAdmitCapabilities([request],verified: [.init(hostVerified: evidence,guarantees: [.logicalBounds])],
            buildRevision: build,pinSetDigest: Array(repeating: 3,count: 32),budget: CC01.ledger()) }
        for guarantee: ContentCapabilityRequirement.Guarantee in [.hardRSS,.nativePreemption,.hardPhysicalDiskQuota] {
            let strict = try ContentCapabilityRequirement(profile: "p",revision: revision,target: "mac",required: true,guarantee: guarantee)
            #expect(throws: ContentFailure.self) { try _contentAdmitCapabilities([strict],verified: [.init(hostVerified: evidence,guarantees: [.logicalBounds])],buildRevision: build,pinSetDigest: revision,budget: CC01.ledger()) }
        }
    }
    @Test func CC01_013_diagnosticTripwireSafeProjectionAndTruncation() throws {
        struct Secret: Error, CustomStringConvertible {
            let canary: String
            var description: String { Issue.record("Error.description must never run"); return canary }
        }
        let canaries = ["innocent-key:secret-value","https://user:pass@host/?token=secret","SELECT secret FROM credentials",
                        "/private/absolute/path","template-secret","cleanup-secret",String(decoding: [255,254],as: UTF8.self)]
        let root = try CC01.ledger()
        for canary in canaries {
            let safe = ContentFailure.project(Secret(canary: canary),phase: .decoding)
            #expect(safe.code == .upstreamFailure); #expect(safe.resource == nil)
            #expect(!String(reflecting: safe).contains(canary))
        }
        root.observe(.sourceDataRejected)
        for _ in 0..<200 { root.observe(.cleanupFailed,phase: .cleanup) }
        let snapshot = root.snapshot(), cleanup = try root.beginCleanup()
        let batch = try ContentDiagnostic.bounded(snapshot: snapshot,operationToken: Array(repeating: 1,count: 16),
            disposition: .init(candidate: .sealedInactive,activation: .committed,output: .partial),constructionBudget: cleanup)
        #expect(batch.observations.count <= 128); #expect(batch.encodedByteUpperBound <= 65536)
        #expect(batch.observations.first?.code == .sourceDataRejected); #expect(batch.observations.first?.disposition.activation == .committed)
        #expect(batch.truncationMessageReference == "scc.diagnostic.truncated"); #expect(batch.droppedCount > 0)
        #expect(cleanup.snapshot().live[.retainedBytes] == 65536)
        withExtendedLifetime(batch) {}
    }
    @Test func CC01_014_firstCauseAndIndependentLateFacts() throws {
        let root = try CC01.ledger(), first = root.observe(.limitExceeded)
        root.observe(.cancelled,signal: .sigint)
        let late = ContentOperationDisposition(candidate: .sealedInactive,activation: .committed,output: .partial,cleanup: .completed)
        #expect(root.snapshot().primary == first); #expect(late.activation == .committed)
        #expect(late.exitCode(primary: first,complete: false) == 7)
        #expect(ContentOperationDisposition(activation: .unknown,output: .partial).exitCode(primary: first,complete: false) == 8)
        #expect(ContentOperationDisposition(activation: .committed).exitCode(primary: first,complete: false) == 6)
        #expect(ContentOperationDisposition(candidate: .sealedInactive,activation: .notCommitted).exitCode(primary: .init(code: .activationConflict,phase: .activation),complete: false) == 9)
        let data = try CC01.ledger(), cause = data.observe(.sourceDataRejected)
        data.observe(.outputDeliveryFailed,phase: .output); data.observe(.cancelled,signal: .sigint)
        #expect(data.snapshot().primary == cause); #expect(late.exitCode(primary: cause,complete: false) == 7)
    }
    @Test func CC01_015_observationSequenceExhaustionCannotWrapOrDuplicate() throws {
        let root = try CC01.ledger(), first = root.observe(.sourceDataRejected)
        root._challengeSequenceExhaustion()
        root.observe(.cleanupFailed); root.observe(.cleanupFailed); root.observe(.cleanupFailed)
        let result = root.snapshot()
        #expect(result.primary == first); #expect(result.secondary.map(\.sequence) == [UInt64.max - 1,UInt64.max])
        #expect(result.secondary.last?.code == .counterOverflow); #expect(result.secondaryOverflow); #expect(result.droppedSecondaryCount == 1)
    }
    @Test func CC01_016_actualAccessCauseAndInvalidUTF8HaveSafeProjection() throws {
        do { try JSON.null.read { _ = try $0.requiredString() }; Issue.record("wrong-kind read succeeded") }
        catch let access as JSONAccessFailure { #expect(ContentFailure.project(access,phase: .reading).code == .wrongValueKind) }
        do { _ = try JSONParser().parse([UInt8(255)]); Issue.record("invalid UTF8 parsed") }
        catch {
            #expect(ContentFailure.project(error,phase: .decoding).code == .sourceDataRejected)
            #expect(ContentFailure.project(error,phase: .admission,input: .authoredControl).code == .invalidAuthoredPlan)
        }
        #expect(ContentFailure.project(CancellationError(),phase: .reading).code == .cancelled)
    }
    @Test func CC01_017_targetIntWidthIsCheckedBeforeMutation() throws {
        let root = try CC01.ledger()
        do { _ = try root.reserve(.retainedBytes,amount: UInt64(Int.max) + 1); Issue.record("unaddressable reservation accepted") }
        catch let failure as ContentFailure {
            #expect(failure.code == .limitExceeded); #expect(failure.resource?.limit == UInt64(Int.max))
        }
        #expect(root.snapshot().live.isEmpty)
        var caps = ContentOperationalPolicy.defaults(for: .read).caps; caps[.typedPathEncodedBytes] = UInt64(Int.max) + 1
        #expect(throws: ContentFailure.self) { try ContentOperationalPolicy(caps: caps,deadlineMilliseconds: 1) }
    }
    @Test func CC01_018_referencesViewsFacetsAndOptionalFailureRemainTyped() throws {
        let ledger = try CC01.ledger(), revision = try CC01.rev(), generation = try CC01.gen()
        let source = ContentValueAddress(generationID: generation,collectionID: CC01.collection,path: .init())
        let target = ContentReferenceTarget(collectionID: CC01.collection,entryID: .init(exact: "id"))
        let locator = ContentEntryLocator(generationID: generation,collectionID: CC01.collection,ordinal: 7)
        let reference = try ContentReference(source: source,relation: "parent",target: target,locator: locator,qualificationRevision: revision)
        #expect(reference.target.entryID.exact == "id")
        #expect(throws: ContentFailure.self) { try ContentReference(source: source,relation: "parent",target: target,
            locator: .init(generationID: CC01.gen(2),collectionID: CC01.collection,ordinal: 7),qualificationRevision: revision) }
        let view = ContentView(generationID: generation,id: .init(exact: "v"),definitionRevision: revision,lifetime: .generationLocal,
            duplicatePolicy: .preserveOccurrences,populationRevision: revision,memberCount: 2,memberArtifact: revision)
        #expect(view.memberCount == 2); #expect(view.duplicatePolicy == .preserveOccurrences)
        let temporal = ContentTemporalFacet(kind: .civilDate,owner: source,profileRevision: revision,year: 2026,month: 10,day: 18,
            hour: nil,minute: nil,second: nil,nanosecond: nil,fractionalDigits: 0,offsetMinutes: nil)
        let url = ContentURLFacet(owner: source,originalText: "https://example.invalid/a",serialized: "https://example.invalid/a",scheme: "https",
            host: "example.invalid",port: nil,path: "/a",query: nil,fragment: nil,profileRevision: revision,basePolicyRevision: nil)
        #expect(temporal.year == 2026); #expect(url.path == "/a")
        let resource = try CC01.resource(), association = try ContentResourceAssociation(owner: source,role: "download",resource: resource.reference,qualificationRevision: revision)
        #expect(association.resource.id.exact == "r")
        #expect(throws: ContentFailure.self) { try ContentResourceAssociation(owner: .init(generationID: CC01.gen(2),collectionID: CC01.collection,path: .init()),role: "r",resource: resource.reference,qualificationRevision: revision) }
        let descriptor = ContentDescriptor(id: .init(generationID: generation,ordinal: 0),schemaIdentity: .init(documentRevision: revision,registryRevision: revision,profileRevision: revision),
            schemaAuthority: .authored,variantRevision: revision,semanticPlanRevision: revision,title: "",description: "",titleOrigins: [],descriptionOrigins: [],requiredInParent: .notApplicable,allowsNull: .known(true),annotations: [:])
        let facets = ContentSemanticFacets(temporal: temporal,url: url,references: ["resolved": .resolved(reference),"null": .nullValue,"missing": .unresolved(target,.targetMissing)],resources: [association])
        let product = try ContentValue.prepare(verifiedJSON: .null,address: source,metadata: [.init(): .init(descriptor: descriptor,facets: facets,
            representations: ["html": .optionalFailure(.init(code: .representationDataRejected,phase: .representation)),"text": .notRequested])],
            retention: ledger.reserve(.retainedBytes,amount: 4096),generationLifetime: .init(onRelease: {}),budget: ledger)
        #expect(product.semanticFacets.references.count == 3)
        guard case .optionalFailure(let failure) = try product.representation(named: "html") else { Issue.record("optional failure lost"); return }
        #expect(failure.code == .representationDataRejected)
        #expect(throws: ContentFailure.self) { try ContentValue.prepare(verifiedJSON: .null,address: source,
            metadata: [.init(): .init(descriptor: descriptor,representations: ["bad": .optionalFailure(.init(code: .limitExceeded,phase: .representation))])],
            retention: ledger.reserve(.retainedBytes,amount: 4096),generationLifetime: .init(onRelease: {}),budget: ledger) }
    }
    @Test func CC01_019_budgetFailureProjectionPreservesOverflowWithoutNativeText() throws {
        let resource = ContentFailure.Resource(metric: .workUnits,limit: 10,attempted: nil,overflow: true)
        let failure = ContentFailure(code: .counterOverflow,phase: .materialization,resource: resource)
        let wrapper = ContentBudgetFailure(failure)
        let projected = ContentFailure.project(wrapper,phase: .cleanup)
        #expect(projected == failure); #expect(wrapper.resource?.overflow == true); #expect(wrapper.resource?.attemptedUsage == nil)
        #expect(projected.phase == .materialization); #expect(projected.resource?.metric == "workUnits")
        // Unqualified decoded error data tests only the closed classifier; it is
        // never used as a successful call report or settlement authority.
        let violation = try JSONValueDecoder().decode(JSONResourceViolation.self,from: JSON.parse(#"{"domain":"parsing","metric":"workUnits","limit":10,"attemptedUsage":null,"overflow":true}"#))
        let mapped = ContentFailure.project(JSONFailure(.resource,code: .counterOverflow,resource: violation),phase: .decoding)
        #expect(mapped.resource?.domain == .json(.parsing)); #expect(mapped.resource?.overflow == true); #expect(mapped.resource?.attemptedUsage == nil)
    }
    @Test func CC01_020_actualSiblingCancellationConsumesFullEscrow() async throws {
        let root = try CC01.ledger(), allowance = try root.beginAllowance([.workUnits: 1000,.numericWorkUnits: 1000])
        let task = Task {
            var limits = JSONLimits.balanced; limits[.retainedBytes] = 65536
            do { _ = try allowance._challengeParse(Array("null".utf8),limits: limits,challenge: .cancelAtSiblingBoundary); Issue.record("cancelled sibling succeeded") }
            catch let failure as ContentFailure { #expect(failure.code == .cancelled) }
            catch { Issue.record("unmapped cancellation") }
        }
        await task.value
        #expect(root.snapshot().spent[.workUnits] == 1000); #expect(root.snapshot().pending[.workUnits] == 0)
        #expect(root.snapshot().primary?.code == .cancelled); #expect(root.snapshot().live[.retainedBytes] == 0)
        print("CC01_REPORT_CHALLENGE actual-sibling-cancellation rejected workDebit=1000 pending=0")
    }
}

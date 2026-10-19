import Testing
import Foundation
import JSON
import JSONSchema
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

enum CC04 {
    static func root(_ caps: [ContentBudgetMetric:UInt64] = [:], start: ContinuousClock.Instant = .now) throws -> _ContentBudgetLedger {
        var chosen: [ContentBudgetMetric:UInt64] = [.workUnits:1000000000,.retainedBytes:268435456,.operations:2000000]
        for (k,v) in caps { chosen[k] = v }; return try CC03.root(chosen,start:start)
    }
    static func emit(_ id: String, _ fields: [String:Any] = [:]) throws {
        var row = fields; row["assertion"] = id
        print("CC04 " + String(decoding:try JSONSerialization.data(withJSONObject:row,options:[.sortedKeys]),as:UTF8.self))
    }
    static func id(_ text: String) throws -> _SCCKID { try .init(CC03.bytes(String(text.dropFirst(3)))) }
    static func blob(_ text: String) throws -> ContentBlobID { try .init(verifiedBytes:CC03.bytes(String(text.dropFirst(7)))) }
    static func pattern(_ start: UInt64, _ count: Int) -> [UInt8] { (0..<count).map { UInt8(truncatingIfNeeded:17+131*(start+UInt64($0))) } }
    static func raw(_ bytes: [UInt8], root: _ContentBudgetLedger) throws -> String {
        let lease = try root.reserve(.retainedBytes,amount:UInt64(bytes.count)*2+256)
        let input = _SCCVBytes(bytes,region:lease)
        return try _SCCVCodec(budget:root).rawBlob(input).id.description
    }
    static func object(_ bytes: [UInt8], owner: _SCCKOwner, id: _SCCKID? = nil) throws -> _SCCKObject {
        let lease = try owner.budget.reserve(.retainedBytes,amount:UInt64(bytes.count)*2+256)
        return try .init(id:id ?? owner.nodeID(bytes),bytes:bytes,lease:lease)
    }
    static func leaf(_ start: UInt64, _ bytes: [UInt8], owner: _SCCKOwner) throws -> _SCCKObject {
        try object([83,67,67,75,0,1,0]+owner.u64(start)+owner.u64(UInt64(bytes.count))+bytes,owner:owner)
    }
    static func branch(_ children: [_SCCKObject], lengths: [UInt64], level: Int, start: UInt64 = 0, owner: _SCCKOwner) throws -> _SCCKObject {
        var bytes: [UInt8] = [83,67,67,75,0,1,1,0,UInt8(level)]+owner.u64(start)+owner.u64(lengths.reduce(0,+))+owner.u64(UInt64(children.count))
        for (child,length) in zip(children,lengths) { bytes += owner.u64(length); bytes += child.id.bytes }
        return try object(bytes,owner:owner)
    }
    static func make(_ n: UInt64, split: Int = 65536, owner: _SCCKOwner, stage: CC04Stage) throws -> _SCCKLayout {
        let lease = try owner.budget.reserve(.retainedBytes,amount:UInt64(split)*2+256)
        defer { lease.release() }
        let builder = try _SCCKBuilder(owner:owner,total:n,stage:stage)
        var offset: UInt64 = 0
        while offset < n {
            let count = min(split,Int(n-offset)), chunk = pattern(offset,count)
            try builder.append(chunk[...]); offset += UInt64(count)
        }
        let layout = try builder.finish()
        #expect(builder._peakBuffered <= 65536); #expect(builder._peakFrontier <= 7*256)
        return layout
    }
}
/// Unqualified byte-fixture staging/fetch owner, NOT a memory store. Exact-ID
/// retained bundles own actual live reservations. Abort closes the session but
/// leaves provisional objects owned until explicit release by this test owner.
final class CC04Stage: _SCCKStage, _SCCKFetch {
    var objects: [_SCCKID:_SCCKObject] = [:]
    var fetched: [String] = []
    var puts = 0, finishes = 0, aborts = 0
    var onPut: ((_SCCKObject) throws -> Void)?
    var onFetch: ((_SCCKID) throws -> Void)?
    func put(_ object: _SCCKObject) throws {
        if let old = objects[object.id], old.bytes != object.bytes { throw ContentFailure(code:.artifactIntegrityFailure,phase:.verification) }
        objects[object.id] = object; puts += 1; try onPut?(object)
    }
    func finish() throws { finishes += 1 }
    func abort() { aborts += 1 }
    func fetch(_ id: _SCCKID, maximumBytes: UInt64) throws -> _SCCKObject? {
        fetched.append(id.description); try onFetch?(id)
        // Hostile test fixtures deliberately may violate the returned cap. The
        // actual verifier, rather than this unqualified port, enforces it.
        return objects[id]
    }
}

@Suite(.serialized) struct CC04ByteTreeTests {
    @Test func CC04_001_actual109CodesAndPinnedPublicSchemaReports() throws {
        let old = try CC03.fixture("error-catalogue-v1.json"), current = try CC03.fixture("error-catalogue-v2.json")
        let inherited = old["codes"] as! [[String:Any]], rows = current["codes"] as! [[String:Any]]
        #expect(inherited.count == 95); #expect(rows.count == 109); #expect(ContentFailureCode.allCases.count == 109)
        #expect(NSArray(array:inherited).isEqual(to:Array(rows.prefix(95))))
        var options = JSONSchemaOptions(); options.limits[.workUnits] = 64000000
        options.limits[.compileWorkUnits] = 64000000; options.limits[.evaluationWorkUnits] = 8000000
        try options.limits.validate()
        var schemas: [String:CompiledJSONSchema] = [:]
        for name in ["diagnostic-v1.schema.json","diagnostic-v2.schema.json"] {
            let json = try CC03.parsed(String(decoding:JSONSerialization.data(withJSONObject:CC03.fixture(name)),as:UTF8.self))
            let report = try JSONSchemaCompiler(options:options).compileWithReport(json)
            schemas[name] = report.result
            try CC04.emit("CC04_SCHEMA_COMPILE_"+name,["work":report.statistics[.workUnits],"domain":String(describing:report.statistics.domain),"accountingVersion":report.statistics.accountingVersion])
        }
        let fixture = try CC03.fixture("error-profile-v2-cases.json")
        for row in fixture["positive"] as! [[String:Any]] {
            let expected = row["expectedDiagnostic"] as! [String:Any]
            let code = ContentFailureCode(rawValue:expected["code"] as! String)!
            let failure = ContentFailure(code:code,phase:.verification)
            let disposition = ContentOperationDisposition(activation:code == .activationOutcomeUnknown ? .unknown : .notApplicable)
            let diagnostic = try ContentDiagnostic(failure:failure,operationToken:Array(repeating:0,count:16),disposition:disposition,secondaryCount:0)
            let actual: [String:Any] = ["format":diagnostic.format,"phase":diagnostic.phase.rawValue,"code":diagnostic.code.rawValue,"category":diagnostic.category.rawValue,"operation":diagnostic.operation,
                "messageReference":diagnostic.messageReference,"sequence":diagnostic.sequence,"resource":NSNull(),"secondaryCount":diagnostic.secondaryCount,
                "disposition":["candidate":disposition.candidate.rawValue,"activation":disposition.activation.rawValue,"output":disposition.output.rawValue,"cleanup":disposition.cleanup.rawValue]]
            #expect(NSDictionary(dictionary:actual).isEqual(to:expected))
            let exit = disposition.exitCode(primary:failure,complete:false); #expect(exit == row["expectedExit"] as! Int)
            let json = try CC03.parsed(String(decoding:JSONSerialization.data(withJSONObject:actual),as:UTF8.self))
            let report = try JSONSchemaValidator(options:options).validateWithReport(json,against:schemas["diagnostic-v2.schema.json"]!)
            #expect(report.result.isValid)
            try CC04.emit(row["id"] as! String,["actual":actual,"exit":exit,"schemaValid":report.result.isValid,"work":report.statistics[.workUnits]])
        }
        let historic: [String:Any] = ["id":"CC04_HISTORICAL_V1", "diagnostic":fixture["historicalV1Positive"]!, "schema":"diagnostic-v1.schema.json", "expectedValid":true]
        for row in [historic] + (fixture["negative"] as! [[String:Any]]) {
            let json = try CC03.parsed(String(decoding:JSONSerialization.data(withJSONObject:row["diagnostic"]!),as:UTF8.self))
            let report = try JSONSchemaValidator(options:options).validateWithReport(json,against:schemas[(row["schema"] as! String).contains("v1") ? "diagnostic-v1.schema.json" : "diagnostic-v2.schema.json"]!)
            #expect(report.result.isValid == row["expectedValid"] as! Bool)
            try CC04.emit(row["id"] as! String,["schemaValid":report.result.isValid,"work":report.statistics[.workUnits]])
        }
        // Independent durable/output/signal facts preserve existing precedence.
        let first = ContentFailure(code:.physicalObjectInvalid,phase:.reading)
        #expect(ContentOperationDisposition(activation:.unknown).exitCode(primary:first,complete:false) == 8)
        #expect(ContentOperationDisposition(output:.partial).exitCode(primary:first,complete:false) == 7)
        #expect(ContentOperationDisposition().exitCode(primary:.init(code:.cancelled,phase:.reading,signal:.sigint),complete:false) == 130)
        let root = try CC04.root(); root.observe(.physicalObjectInvalid); root.observe(.cancelled)
        #expect(root.snapshot().primary?.code == .physicalObjectInvalid)
        try CC04.emit("CC04_ERROR_PRECEDENCE",["snapshot":CC03.snapshot(root),"inheritedRows":95,"added":14])
    }
    @Test func CC04_002_sixHistoricalFramesAndAllHostileLiteralPrefixes() throws {
        let vectors = try CC03.fixture("S09-wire-vectors.json")["vectors"] as! [[String:Any]]
        var count = 0, prefixes = 0
        for row in vectors where row["kind"] as! String == "byte-node" {
            let name = row["id"] as! String, path = URL(fileURLWithPath:#filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/"+name+".bin")
            let bytes = Array(try Data(contentsOf:path)), root = try CC04.root(), owner = try _SCCKOwner(budget:root)
            let node = try owner.parse(bytes), id = try owner.nodeID(bytes)
            #expect(id.description == row["object_id"] as! String); #expect(bytes.count == row["frame_length"] as! Int); count += 1
            var observation: [String:Any] = ["id":id.description,"length":bytes.count,"level":node.level,"start":node.start,"payloadLength":node.length,"rawFrameBlob":try CC04.raw(bytes,root:root)]
            if bytes.count <= 512 { observation["frameHex"] = CC03.hex(bytes) }
            try CC04.emit("CC04_HISTORICAL_"+name,observation)
            if bytes.count <= 512 {
                for n in 0..<bytes.count {
                    let r = try CC04.root(), o = try _SCCKOwner(budget:r)
                    _ = try CC03.failure(.physicalObjectInvalid) { _ = try o.parse(Array(bytes.prefix(n))) }; prefixes += 1
                }
                try CC04.emit("CC04_PREFIX_"+name,["reachedPrefixes":bytes.count,"code":"physicalObjectInvalid"])
            }
        }
        #expect(count == 6)
        for row in try CC03.fixture("hostile-byte-tree-v1.json")["literalFrames"] as! [[String:Any]] {
            let root = try CC04.root(), owner = try _SCCKOwner(budget:root)
            _ = try CC03.failure(.physicalObjectInvalid) { _ = try owner.parse(CC03.bytes(row["wireHex"] as! String)) }
            try CC04.emit(row["id"] as! String,["code":"physicalObjectInvalid","snapshot":CC03.snapshot(root)])
        }
        try CC04.emit("CC04_PREFIX_TOTAL",["prefixes":prefixes])
    }
    @Test func CC04_003_nineStreamedVectorsAllSplitsProofsAndFullHash() throws {
        for row in try CC03.fixture("byte-tree-vectors-v1.json")["streamedCases"] as! [[String:Any]] {
            let n = (row["totalLength"] as! NSNumber).uint64Value, expectedNodes = row["nodesByLevelThenStart"] as! [[String:Any]]
            for split in row["sourceChunkCeilings"] as! [Int] {
                let root = try CC04.root(), owner = try _SCCKOwner(budget:root), stage = CC04Stage()
                var layout: _SCCKLayout? = try CC04.make(n,split:split,owner:owner,stage:stage)
                let a = layout!.anchor
                #expect(a.blob.description == row["rawBlobID"] as! String); #expect(a.root.description == row["rootID"] as! String)
                #expect(a.height == row["rootHeight"] as! Int); #expect(stage.objects.count == expectedNodes.count)
                #expect(stage.finishes == 1 && stage.aborts == 0)
                var transcript: [[String:Any]] = []
                for expected in expectedNodes {
                    let object = stage.objects[try CC04.id(expected["objectID"] as! String)]!
                    let node = try owner.parse(object.bytes)
                    #expect(node.level == expected["level"] as! Int); #expect(node.start == (expected["start"] as! NSNumber).uint64Value)
                    #expect(node.length == (expected["length"] as! NSNumber).uint64Value); #expect(object.bytes.count == expected["frameBytes"] as! Int)
                    let raw = try CC04.raw(object.bytes,root:root)
                    #expect(raw == "sha256:"+(expected["frameSHA256"] as! String))
                    if let hex = expected["frameHex"] as? String { #expect(CC03.hex(object.bytes) == hex) }
                    transcript.append(["id":object.id.description,"level":node.level,"start":node.start,"length":node.length,"frameBytes":object.bytes.count,"frameBlob":raw,"children":node.children.map { ["id":$0.id.description,"length":$0.length] as [String:Any] }])
                }
                try CC04.emit("CC04_STREAM_\(row["id"]!)_\(split)",["total":n,"raw":a.blob.description,"root":a.root.description,"height":a.height,"nodes":transcript,"snapshot":CC03.snapshot(root)])
                // Fixture IDs are sorted sets; retain actual traversal order separately.
                for range in row["ranges"] as! [[String:Any]] {
                    stage.fetched = []
                    let offset = (range["offset"] as! NSNumber).uint64Value, length = (range["length"] as! NSNumber).uint64Value
                    let prepared = try _SCCKVerifier(owner:owner,source:stage).prepare(a,offset:offset,length:length)
                    if let hex = range["expectedBytesHex"] as? String { #expect(prepared.bytes == CC03.bytes(hex)) }
                    else { #expect(prepared.bytes == CC04.pattern(offset,Int(length))) }
                    #expect(try CC04.raw(prepared.bytes,root:root) == "sha256:"+(range["expectedRawSHA256"] as! String))
                    #expect(!prepared.fullRawVerified)
                    #expect(stage.fetched.sorted() == range["expectedProofObjectIDs"] as! [String])
                    #expect(stage.fetched.count == Set(stage.fetched).count)
                    try CC04.emit("CC04_RANGE_\(row["id"]!)_\(split)_\(offset)_\(length)",["fetched":stage.fetched,"bytes":prepared.bytes.count,"bytesHex":prepared.bytes.count <= 128 ? CC03.hex(prepared.bytes) as Any : NSNull()])
                }
                // Full materialization is bounded by explicit output policy; the
                // builder itself never collects this payload. Run once per vector.
                if split == (row["sourceChunkCeilings"] as! [Int]).last! {
                    stage.fetched = []
                    let prepared = try _SCCKVerifier(owner:owner,source:stage).prepare(a,offset:0,length:n,full:true)
                    #expect(prepared.fullRawVerified); #expect(prepared.bytes.count == Int(n))
                    #expect(Set(stage.fetched) == Set(expectedNodes.map { $0["objectID"] as! String }))
                    try CC04.emit("CC04_FULL_\(row["id"]!)",["bytes":prepared.bytes.count,"fetched":stage.fetched,"rawVerified":true,"snapshot":CC03.snapshot(root)])
                }
                #expect(root.snapshot().pending[.workUnits] == 0)
                stage.objects = [:]; layout = nil
                #expect(root.snapshot().live[.retainedBytes] == 0)
            }
        }
    }
    @Test func CC04_004_shapeOnlyU64ArithmeticNoAllocation() throws {
        for row in try CC03.fixture("byte-tree-vectors-v1.json")["shapeOnlyCases"] as! [[String:Any]] {
            let n = UInt64(row["length"] as! String)!, shape = _SCCKShape(total:n)
            #expect(shape.counts.map(String.init) == row["nodeCountsByLevel"] as! [String]); #expect(shape.height <= 6)
            #expect(shape.height == row["rootHeight"] as! Int)
            #expect(shape.extent(level:shape.height,firstLeaf:0).length == n)
            let last = shape.extent(level:0,firstLeaf:shape.counts[0]-1)
            #expect(last.start+last.length == n)
            try CC04.emit("CC04_SHAPE_\(n)",["scope":"shapeOnlyNoPayloadIO","counts":shape.counts.map(String.init),"height":shape.height,"lastStart":String(last.start),"lastLength":String(last.length)])
        }
    }
}

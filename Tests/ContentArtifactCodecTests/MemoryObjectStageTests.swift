import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

@Suite struct MemoryObjectStageContracts {
    @Test func MEM_OBJ_001_actualTreeAndVerifiedFullRange() throws {
        let budget = try CC04.root(), owner = try _SCCKOwner(budget:budget)
        let stage = try _SCCMemoryObjectStage(owner:owner,maximumObjects:4,maximumBytes:200000)
        let bytes = CC04.pattern(0, 131073)
        let builder = try _SCCKBuilder(owner:owner,total:UInt64(bytes.count),stage:stage)
        try builder.append(bytes[0..<65536]); try builder.append(bytes[65536..<131072]); try builder.append(bytes[131072...])
        let layout = try builder.finish()
        let verifier = _SCCKVerifier(owner:owner,source:stage)
        let full = try verifier.prepare(layout.anchor,offset:0,length:UInt64(bytes.count),full:true)
        #expect(full.bytes == bytes && full.fullRawVerified)
        let range = try verifier.prepare(layout.anchor,offset:65530,length:15)
        #expect(range.bytes == Array(bytes[65530..<65545]) && !range.fullRawVerified)
        #expect(throws:ContentFailure.self) { try stage.put(CC04.object([1],owner:owner)) }
    }
    @Test func MEM_OBJ_002_duplicateIdentityAndConflictingBytes() throws {
        let b = try CC04.root(), owner = try _SCCKOwner(budget:b)
        let stage = try _SCCMemoryObjectStage(owner:owner,maximumObjects:1,maximumBytes:4)
        let original = try CC04.object([1,2,3,4],owner:owner)
        try stage.put(original); try stage.put(original)
        let conflict = try CC04.object([1,2,3,5],owner:owner,id:original.id)
        do { try stage.put(conflict); Issue.record("conflicting frame accepted") }
        catch let f as ContentFailure { #expect(f.code == .artifactIntegrityFailure) }
        #expect(b.snapshot().primary?.code == .artifactIntegrityFailure)
        #expect(throws:ContentFailure.self) { try stage.finish() }
    }
    @Test func MEM_OBJ_003_limitsAndAbortCannotExposePartialStage() throws {
        for (maxObjects,maxBytes): (UInt64,UInt64) in [(0,4),(1,3)] {
            let b = try CC04.root(), owner = try _SCCKOwner(budget:b)
            let stage = try _SCCMemoryObjectStage(owner:owner,maximumObjects:maxObjects,maximumBytes:maxBytes)
            let input = try CC04.object([1,2,3,4],owner:owner)
            do { try stage.put(input); Issue.record("capacity bypass") }
            catch let f as ContentFailure { #expect(f.code == .storeCapacityExceeded) }
            #expect(throws:ContentFailure.self) { try stage.fetch(input.id,maximumBytes:8) }
        }
        let b = try CC04.root(), owner = try _SCCKOwner(budget:b)
        let stage = try _SCCMemoryObjectStage(owner:owner,maximumObjects:1,maximumBytes:4)
        let input = try CC04.object([1],owner:owner); try stage.put(input); stage.abort(); stage.abort()
        #expect(throws:ContentFailure.self) { try stage.fetch(input.id,maximumBytes:4) }
    }
    @Test func MEM_OBJ_004_storedCopyOwnsItsLedgerAfterProducerReleases() throws {
        let b = try CC04.root(), owner = try _SCCKOwner(budget:b)
        var stage: _SCCMemoryObjectStage? = try .init(owner:owner,maximumObjects:1,maximumBytes:4)
        var input: _SCCKObject? = try CC04.object([1,2,3,4],owner:owner)
        let id = input!.id; try stage!.put(input!); input = nil; try stage!.finish()
        var fetched: _SCCKObject? = try stage!.fetch(id,maximumBytes:4)
        #expect(fetched?.bytes == [1,2,3,4])
        b.close(); stage?.abort(); stage = nil
        #expect(fetched?.bytes == [1,2,3,4] && b.snapshot().live[.retainedBytes,default:0] > 0)
        fetched = nil
        #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func MEM_OBJ_005_stagedBytesNeverSubstituteForVerification() throws {
        let b = try CC04.root(), owner = try _SCCKOwner(budget:b), originalStage = CC04Stage()
        let builder = try _SCCKBuilder(owner:owner,total:1,stage:originalStage)
        try builder.append([42][...]); let layout = try builder.finish()
        let original = try #require(originalStage.objects[layout.anchor.root])
        var corrupted = original.bytes; corrupted[corrupted.count - 1] ^= 1
        let forged = try CC04.object(corrupted,owner:owner,id:layout.anchor.root)
        let stage = try _SCCMemoryObjectStage(owner:owner,maximumObjects:1,maximumBytes:100)
        try stage.put(forged); try stage.finish()
        do { _ = try _SCCKVerifier(owner:owner,source:stage).prepare(layout.anchor,offset:0,length:1,full:true); Issue.record("corrupt object accepted") }
        catch let f as ContentFailure { #expect(f.code == .artifactIntegrityFailure) }
    }
    @Test func MEM_OBJ_006_cancelBeforeFinishRevokesStage() throws {
        let b = try CC04.root(), owner = try _SCCKOwner(budget:b)
        let stage = try _SCCMemoryObjectStage(owner:owner,maximumObjects:1,maximumBytes:4)
        let input = try CC04.object([1],owner:owner); try stage.put(input)
        _ = b.observe(.cancelled,phase:.reading,signal:.sigterm)
        do { try stage.finish(); Issue.record("cancelled stage finished") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        #expect(throws:ContentFailure.self) { _ = try stage.fetch(input.id,maximumBytes:4) }
        #expect(b.snapshot().primary?.code == .cancelled)
    }
    @Test func MEM_OBJ_007_actualDirectoryClosureAndTypedPreparation() throws {
        let budget = try CC06.root(), engine = try CC06.engine(budget)
        let stage = try _SCCMemoryObjectStage(owner:engine.table.physical,maximumObjects:128,maximumBytes:1048576)
        let root = try engine.root(JSON.parse(#"{"a":[null,1]}"#),stage:stage)
        let directory = try engine.build(root,stage:stage)
        let audited = try engine.validate(root:directory.root,tablePayload:directory.tablePayload,source:stage)
        #expect(audited.nodes == directory.nodes && audited.rows == directory.rows)
        let pair = try _SCCArtifactPairEngine(directory:engine).produce(directory,source:stage)
        #expect(pair.binding.nodes == directory.nodes && pair.binding.rows == directory.rows)
        let prepared = try engine.prepare(audited,path:[.property("a"),.index(0)],source:stage)
        let value = try #require(prepared)
        if case .null = value.json {} else { Issue.record("expected exact null") }
        if try engine.prepare(audited,path:[.property("missing")],source:stage) != nil { Issue.record("missing path was present") }
    }
}

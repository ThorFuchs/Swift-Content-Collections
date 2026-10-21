import ContentCollectionsCore
import JSON

/// Same-input SCCV/SCCK physical row fact. No caller-supplied digest factory.
package final class _SCCIdentityPayload {
    package let layout: _SCCKLayout
    private let stage: any _SCCKStage
    fileprivate init(_ layout: _SCCKLayout, stage: any _SCCKStage) { self.layout = layout;self.stage=stage }
    func belongs(to stage: any _SCCKStage) -> Bool { ObjectIdentifier(self.stage) == ObjectIdentifier(stage) }
}
package final class _SCCIdentityValue {
    package let ordinal: UInt64
    private let region: ContentBudgetLease
    fileprivate init(_ ordinal: UInt64, region: ContentBudgetLease) { self.ordinal=ordinal;self.region=region }
}
package final class _SCCIdentityCodec {
    package static let profile = "scc.identity.v1"
    let owner: _SCCTOwner
    package let valueCodec: _SCCVCodec
    package init(owner: _SCCTOwner, valueLimits: _SCCVLimits = .init()) throws {
        self.owner=owner;valueCodec=try .init(budget:owner.budget,limits:valueLimits)
    }
    func key(_ bytes: [UInt8]) throws {
        try owner.cap(UInt64(bytes.count),min(8192,min(owner.limits.keyBytes,min(owner.limits.logicalKeyBytes,owner.budget.snapshot().caps[.logicalIdentifierUTF8Bytes]!))))
        let region=try owner.budget.reserve(.retainedBytes,amount:UInt64(bytes.count)*4+256);defer{region.release()}
        try owner.work(UInt64(bytes.count))
        guard let text=String(validating:bytes,as:UTF8.self) else {throw owner.fail(.artifactEncodingInvalid)}
        _ = try valueCodec.json(.admission) { options in try JSON.withComposition(limits:options) { scope in try scope.admitTrusted(.string(text)) }.result }
    }
    package func encode(_ ordinal: UInt64) throws -> _SCCVEncoded {
        try owner.call();try owner.event(.row)
        // A fixed-width trusted integer has at most20 digits. The public trusted
        // constructor has this finite opaque bound; actual admit/render calls
        // below use finite native options/full escrow, never a copied converter.
        let region=try owner.budget.reserve(.retainedBytes,amount:4096);defer{region.release()}
        try owner.work(20)
        let number=JSONNumber(integer:ordinal)
        try owner.budget.checkCancellation()
        let object=try valueCodec.json(.objectBuild) { options in try JSONObject.build(limits:options) { accumulator in
            try accumulator.append("ordinal",value:.number(number))
        } }
        return try valueCodec.encode(.object(object))
    }
    package func stage(_ ordinal: UInt64, into stage: any _SCCKStage) throws -> _SCCIdentityPayload {
        let encoded=try encode(ordinal)
        let builder=try _SCCKBuilder(owner:owner.physical,total:UInt64(encoded.wire.bytes.count),stage:_SCCTStageWindow(stage,owner:owner))
        try builder.append(encoded.wire.bytes[...]);let layout=try builder.finish()
        guard layout.anchor.blob == encoded.blob.id else {throw owner.fail(.artifactIntegrityFailure)}
        return _SCCIdentityPayload(layout,stage:stage)
    }
    package func decode(_ bytes: [UInt8]) throws -> _SCCIdentityValue {
        try owner.call();try owner.event(.payload)
        let decoded=try valueCodec.decode(bytes)
        guard case .object(let object)=decoded.value, object.count == 1,
              object[0].key == JSONKey("ordinal"), case .number(let number)=object[0].value else {throw owner.fail(.artifactEncodingInvalid)}
        let resultLease=try owner.budget.reserve(.retainedBytes,amount:256)
        try owner.event(.numeric)
        let ordinal=try valueCodec.json(.ordinalInteger) { options in try number.integer(as:UInt64.self,limits:options) }
        try owner.event(.result)
        withExtendedLifetime(decoded){}
        return _SCCIdentityValue(ordinal,region:resultLease)
    }
}

/// A bounded child emission session closes only itself. The parent stage retains
/// provisional immutable objects and owns its eventual finish/abort disposition.
final class _SCCTStageWindow: _SCCKStage {
    private let parent: any _SCCKStage
    private let owner: _SCCTOwner
    private var open=true
    init(_ parent: any _SCCKStage, owner: _SCCTOwner) {self.parent=parent;self.owner=owner}
    func put(_ object: _SCCKObject) throws {
        guard open else {throw owner.fail(.accountingFailure)}
        try parent.put(object);try owner.budget.checkCancellation()
    }
    func finish() throws {guard open else {throw owner.fail(.accountingFailure)};open=false}
    func abort() {open=false}
}

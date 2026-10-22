import ContentCollectionsCore
import JSON

/// Closed physical coordinate algebra. These are observations, never completion.
package enum _SCCDirectoryKey {
    case header(UInt64), object(UInt64,[UInt8]), array(UInt64,UInt64), member(UInt64,UInt64)
    func bytes(_ owner:_SCCTOwner)throws->[UInt8] {
        let length:UInt64
        switch self {
        case .header:length=9
        case .member:length=17
        case .array:length=18
        case .object(_,let key):
            try owner.cap(UInt64(key.count),8182)
            length=try owner.add(10,UInt64(key.count))
        }
        try owner.cap(length,min(owner.limits.keyBytes,owner.budget.snapshot().caps[.physicalTableKeyBytes]!))
        guard let capacity=Int(exactly:length) else {throw owner.fail(.limitExceeded)}
        var out:[UInt8]=[];out.reserveCapacity(capacity)
        switch self {
        case .header(let n):out.append(0);try owner.integer(n,to:&out)
        case .object(let n,let key):
            try owner.cap(UInt64(key.count),8182);out.append(1);try owner.integer(n,to:&out);out.append(0);try owner.append(key[...],to:&out)
        case .array(let n,let index):out.append(1);try owner.integer(n,to:&out);out.append(1);try owner.integer(index,to:&out)
        case .member(let n,let ordinal):out.append(2);try owner.integer(n,to:&out);try owner.integer(ordinal,to:&out)
        }
        try owner.cap(UInt64(out.count),min(owner.limits.keyBytes,owner.budget.snapshot().caps[.physicalTableKeyBytes]!));return out
    }
    static func parse(_ bytes:[UInt8],owner:_SCCTOwner)throws->Self {
        guard bytes.count >= 9 else {throw owner.fail(.artifactEncodingInvalid)}
        try owner.work(UInt64(bytes.count));func u(_ at:Int)->UInt64 {bytes[at..<at+8].reduce(0){($0<<8)|UInt64($1)}}
        switch bytes[0] {
        case 0:guard bytes.count == 9 else {throw owner.fail(.artifactEncodingInvalid)};return .header(u(1))
        case 1:
            guard bytes.count >= 10 else {throw owner.fail(.artifactEncodingInvalid)}
            if bytes[9] == 0 {guard bytes.count <= 8192 else {throw owner.fail(.artifactEncodingInvalid)};return .object(u(1),Array(bytes[10...]))}
            guard bytes[9] == 1,bytes.count == 18 else {throw owner.fail(.artifactEncodingInvalid)};return .array(u(1),u(10))
        case 2:guard bytes.count == 17 else {throw owner.fail(.artifactEncodingInvalid)};return .member(u(1),u(9))
        default:throw owner.fail(.artifactEncodingInvalid)
        }
    }
}
package enum _SCCDirectoryRow: Equatable {
    case header(children:UInt64,kind:UInt64,length:UInt64,offset:UInt64,parent:UInt64?)
    case child(node:UInt64,ordinal:UInt64?)
    case member(node:UInt64,key:JSONKey)
}
package final class _SCCDirectoryValue {
    package let row:_SCCDirectoryRow
    private let decoded:_SCCVDecoded
    fileprivate init(_ row:_SCCDirectoryRow,decoded:_SCCVDecoded){self.row=row;self.decoded=decoded}
}
package final class _SCCDirectoryPayload {
    package let layout:_SCCKLayout
    package let key:[UInt8]
    package let wire:_SCCVEncoded
    private let stage:any _SCCKStage
    private let lease:ContentBudgetLease
    fileprivate init(_ layout:_SCCKLayout,key:[UInt8],wire:_SCCVEncoded,stage:any _SCCKStage,lease:ContentBudgetLease){self.layout=layout;self.key=key;self.wire=wire;self.stage=stage;self.lease=lease}
    func belongs(to stage:any _SCCKStage)->Bool {ObjectIdentifier(self.stage)==ObjectIdentifier(stage)}
}
package final class _SCCDirectoryCodec {
    package static let profile="scc.value-directory.v1"
    let owner:_SCCTOwner
    package let valueCodec:_SCCVCodec
    package init(owner:_SCCTOwner)throws {self.owner=owner;valueCodec=try .init(budget:owner.budget)}
    /// Public key admission, independent of logical-ID caps. No scalar normalization.
    func property(_ bytes:[UInt8])throws->JSONKey {
        try owner.cap(UInt64(bytes.count),min(8182,min(valueCodec.limits.keyBytes,owner.budget.snapshot().caps[.persistedJSONKeyBytes]!)))
        let region=try owner.budget.reserve(.retainedBytes,amount:UInt64(bytes.count)*4+4096);defer{region.release()}
        try owner.work(UInt64(bytes.count)*3)
        guard let text=String(validating:bytes,as:UTF8.self) else {throw owner.fail(.artifactEncodingInvalid)}
        let object=try valueCodec.json(.objectBuild){options in try JSONObject.build(limits:options){try $0.append(text,value:.null)}}
        return object[0].key
    }
    func property(_ text:String)throws->JSONKey {
        var count:UInt64=0
        for _ in text.utf8 {try owner.work(1);count=try owner.add(count,1);try owner.cap(count,8182)}
        let lease=try owner.budget.reserve(.retainedBytes,amount:count*2+256);defer{lease.release()}
        try owner.work(count);return try property(Array(text.utf8))
    }
    func equalKeys(_ a:JSONKey,_ b:JSONKey)throws->Bool {
        var left=a.string.utf8.makeIterator(),right=b.string.utf8.makeIterator()
        while true {try owner.work(1);let x=left.next(),y=right.next();if x != y{return false};if x == nil{return true}}
    }
    func matches(_ a:_SCCDirectoryRow,_ b:_SCCDirectoryRow)throws->Bool {
        try owner.work(5)
        if case .member(let x,let k)=a,case .member(let y,let l)=b{return try x==y && equalKeys(k,l)}
        return a==b
    }
    private func number(_ n:UInt64)throws->JSON {
        let lease=try owner.budget.reserve(.retainedBytes,amount:4096);defer{lease.release()}
        try owner.work(20);let value=JSON.number(JSONNumber(integer:n));try owner.budget.checkCancellation();return value
    }
    private func integer(_ value:JSON)throws->UInt64 {
        guard case .number(let n)=value else {throw owner.fail(.artifactEncodingInvalid)}
        return try valueCodec.json(.ordinalInteger){try n.integer(as:UInt64.self,limits:$0)}
    }
    private func fields(_ row:_SCCDirectoryRow,key:_SCCDirectoryKey)throws->[(String,JSON)] {
        switch (key,row) {
        case (.header,.header(let count,let kind,let length,let offset,let parent)):
            guard kind <= 6,length > 0 else {throw owner.fail(.artifactEncodingInvalid)}
            return try [("childCount",number(count)),("kind",number(kind)),("length",number(length)),("offset",number(offset)),("parentNode",parent.map{try number($0)} ?? .null)]
        case (.object(_,let bytes),.child(let node,let ordinal?)):
            _ = try property(bytes);return try [("childNode",number(node)),("memberOrdinal",number(ordinal))]
        case (.array,.child(let node,nil)):return try [("childNode",number(node)),("memberOrdinal",.null)]
        case (.member,.member(let node,let key)):
            _ = try property(key.string);return try [("childNode",number(node)),("key",.string(key.string))]
        default:throw owner.fail(.artifactEncodingInvalid)
        }
    }
    package func encode(_ row:_SCCDirectoryRow,key:[UInt8])throws->_SCCVEncoded {
        try owner.call();try owner.event(.row)
        let region=try owner.budget.reserve(.retainedBytes,amount:valueCodec.regionBytes);defer{region.release()}
        let k=try _SCCDirectoryKey.parse(key,owner:owner),fields=try fields(row,key:k)
        let object=try valueCodec.json(.objectBuild){options in try JSONObject.build(limits:options){a in for (key,value) in fields {try owner.work(1);try a.append(key,value:value)}}}
        return try valueCodec.encode(.object(object))
    }
    package func decode(_ bytes:[UInt8],key:[UInt8])throws->_SCCDirectoryValue {
        try owner.call();let k=try _SCCDirectoryKey.parse(key,owner:owner),decoded=try valueCodec.decode(bytes)
        guard case .object(let o)=decoded.value else {throw owner.fail(.artifactEncodingInvalid)}
        func names(_ expected:[String])throws {
            guard o.count == expected.count else {throw owner.fail(.artifactEncodingInvalid)}
            for (i,n) in expected.enumerated(){try owner.work(1);guard o[i].key == JSONKey(n) else {throw owner.fail(.artifactEncodingInvalid)}}
        }
        let row:_SCCDirectoryRow
        switch k {
        case .header:
            try names(["childCount","kind","length","offset","parentNode"])
            let count=try integer(o[0].value),kind=try integer(o[1].value),length=try integer(o[2].value),offset=try integer(o[3].value)
            let parent:UInt64? = o[4].value == .null ? nil : try integer(o[4].value)
            guard kind <= 6,length > 0 else {throw owner.fail(.artifactEncodingInvalid)}
            row = .header(children:count,kind:kind,length:length,offset:offset,parent:parent)
        case .object(_,let bytes):
            _ = try property(bytes);try names(["childNode","memberOrdinal"])
            row = .child(node:try integer(o[0].value),ordinal:try integer(o[1].value))
        case .array:
            try names(["childNode","memberOrdinal"]);guard o[1].value == .null else {throw owner.fail(.artifactEncodingInvalid)}
            row = .child(node:try integer(o[0].value),ordinal:nil)
        case .member:
            try names(["childNode","key"]);guard case .string(let text)=o[1].value else {throw owner.fail(.artifactEncodingInvalid)}
            row = .member(node:try integer(o[0].value),key:try property(text))
        }
        try owner.event(.result);return .init(row,decoded:decoded)
    }
    package func stage(_ row:_SCCDirectoryRow,key:[UInt8],into stage:any _SCCKStage)throws->_SCCDirectoryPayload {
        let lease=try owner.budget.reserve(.retainedBytes,amount:UInt64(key.count)*2+512)
        let encoded=try encode(row,key:key),builder=try _SCCKBuilder(owner:owner.physical,total:UInt64(encoded.wire.bytes.count),stage:_SCCTStageWindow(stage,owner:owner))
        try builder.append(encoded.wire.bytes[...]);let layout=try builder.finish()
        guard layout.anchor.blob == encoded.blob.id else {throw owner.fail(.artifactIntegrityFailure)}
        return .init(layout,key:key,wire:encoded,stage:stage,lease:lease)
    }
}

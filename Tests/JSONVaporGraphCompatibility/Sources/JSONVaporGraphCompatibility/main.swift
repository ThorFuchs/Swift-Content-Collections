import ContentCollectionsAcquisition
import ContentCollectionsCore
import ContentCollectionsFormats
import Foundation
import JSON
import JSONVapor

enum ProbeFailure: Error { case assertion(String) }

let first = ContentCollectionID(exact: JSONKey("é"))
let second = ContentCollectionID(exact: JSONKey("e\u{301}"))
guard first != second else { throw ProbeFailure.assertion("exact scalar identity") }
print("JSON_VAPOR_GRAPH_001 exact Content scalar identities")

let registration = ContentJSONDecoder.memoryDocumentRegistration
guard registration.formatProfile == "json-document-v2", registration.formatDefinitionFingerprint == [
    0x7a, 0x88, 0xb7, 0x60, 0x20, 0xb3, 0x1c, 0x5d, 0x7c, 0xfc, 0xcb, 0x61, 0xb2, 0xe0, 0x7d, 0xcb,
    0xdd, 0xd3, 0xe6, 0x66, 0xd0, 0xf8, 0xb1, 0x67, 0x7b, 0x93, 0xab, 0xcf, 0x67, 0xfb, 0x3e, 0xa9,
] else { throw ProbeFailure.assertion("selected Content source profile") }
let registry = try ContentSourceRegistry(registrations: [registration])
guard registry.contains(registration) else { throw ProbeFailure.assertion("source registration") }
print("JSON_VAPOR_GRAPH_002 Content JSON 1.9 source profile and registration")

let codec = JSONVaporCodec()
let input = Data(#"{"n":9007199254740993,"missingIsNotNull":null}"#.utf8)
let value = try codec.parse(input)
let encoded = try codec.serialize(value)
guard try codec.parse(encoded) == value,
      String(decoding: encoded, as: UTF8.self).contains("9007199254740993") else {
    throw ProbeFailure.assertion("exact JSONVapor roundtrip")
}
print("JSON_VAPOR_GRAPH_003 exact JSONVapor parse and write")

do {
    _ = try codec.parse(Data(#"{"valid":true} trailing"#.utf8))
    throw ProbeFailure.assertion("malformed tail accepted")
} catch let error as ProbeFailure { throw error }
catch { print("JSON_VAPOR_GRAPH_004 malformed tail rejected") }

import ContentCollections
import EditionReader
import Foundation

// The smallest client: the published library, a directory and the typed reader. No database and no other example code.
//
//   ReadFiles PROJECT EXPECTED     compares every passage with a reading that was written by hand

struct Expected: Decodable, Equatable {
    let id: String, text: String, source: String, personName: String?, personSource: String?
}

guard CommandLine.arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: ReadFiles PROJECT EXPECTED\n".utf8))
    exit(64)
}
let store = ContentStore(root: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
let reader = try EditionReader(try await store.reload())
let expected = try JSONDecoder().decode([String: [Expected]].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))

var isEqual = Set(expected.keys) == Set(reader.editions)
for edition in reader.editions {
    let passages = try reader.passages(in: edition).map {
        Expected(id: $0.id, text: $0.text, source: $0.source, personName: $0.person?.name, personSource: $0.person?.source)
    }
    let matches = passages == expected[edition]
    print("\(edition): \(passages.count) passages, \(matches ? "as expected" : "different from the expected reading")")
    isEqual = isEqual && matches
}
exit(isEqual ? 0 : 1)

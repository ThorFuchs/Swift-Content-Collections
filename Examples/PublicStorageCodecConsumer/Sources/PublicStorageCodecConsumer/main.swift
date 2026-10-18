import ContentCollectionsStorage
import ContentCollectionsCore
import JSON

let id = ContentCollectionID(exact: "public-link-control")
precondition(id == ContentCollectionID(exact: "public-link-control"))
let presence: ContentPresence<JSON> = .present(.null)
if case .present(.null) = presence { print("EXT_STORAGE_001 actual Storage import/link and public dependency control") }
else { fatalError("public control failed") }
print("EXT_STORAGE_002 no public codec or accepted Storage service is claimed")

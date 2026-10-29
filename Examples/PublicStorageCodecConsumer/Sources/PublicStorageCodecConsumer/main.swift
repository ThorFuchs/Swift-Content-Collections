import ContentCollectionsStorage
import ContentCollectionsCore
import JSON

let id = ContentCollectionID(exact: "public-link-control")
precondition(id == ContentCollectionID(exact: "public-link-control"))
let presence: ContentPresence<JSON> = .present(.null)
if case .present(.null) = presence { print("EXT_STORAGE_001 actual Storage import/link and public dependency control") }
else { fatalError("public control failed") }
let request = ContentExposureBindingRequest(name:"é",selection:.value(collection:id,path:.init(segments:[.property("e\u{301}")])) ,missing:.omitIfMissing)
precondition(request.name == JSONKey("é"))
if case .value(let collection,let path) = request.selection {
    precondition(collection == id && path.segments == [.property("e\u{301}")])
} else { fatalError("concrete selection lost") }
if case .omitIfMissing = request.missing {} else { fatalError("missing policy lost") }
print("EXT_STORAGE_002 native request data only; no accepted Storage service")
func nativePlanSignatures(_ revision: ContentRevisionID) {
    let plan = ContentExposurePlan(bindings:[request],hostPolicyRevision:revision)
    let _: ContentExposureLimits = plan.limits
    let _: ContentDescriptorVisibility = plan.descriptorVisibility
    let _: ContentRevisionID = plan.hostPolicyRevision
}

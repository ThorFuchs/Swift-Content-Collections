import ContentCollectionsSchema
import ContentCollectionsCore
import JSON

@main struct SchemaConsumer {
    static func main() throws {
        let compiler = ContentSchemaCompiler()
        let permissive = try compiler.compile(.init(authored:.boolean(true)))
        let null = try permissive.evaluate(.null)
        precondition(null.isValid && null.diagnosticsComplete && null.rootTitle == "")
        print("EXT_SCHEMA_001 real public compile/evaluate and root candidate")
        let authored = try JSON.parse(#"{"type":"integer","title":"e\u0301","description":""}"#)
        let exact = try compiler.compile(.init(authored:authored)).evaluate(JSON.number(parsing:"9007199254740993.000"))
        precondition(exact.isValid && exact.rootTitle!.utf8.elementsEqual("e\u{301}".utf8))
        print("EXT_SCHEMA_002 actual exact number and annotation route")
        let rejecting = try compiler.compile(.init(authored:.boolean(false)))
        let invalid = try rejecting.evaluate(.null)
        precondition(!invalid.isValid && invalid.failure?.code == .schemaValidationRejected && invalid.rootTitle == nil)
        precondition(rejecting.snapshot().pending[.workUnits,default:0] == 0)
        print("EXT_SCHEMA_003 false verdict is measured terminal data rejection")
        do {
            _ = try compiler.compile(.init(authored:JSON.parse(#"{"allOf":[true]}"#)))
            fatalError("unsupported profile accepted")
        } catch let f as ContentFailure { precondition(f.code == .unsupportedRequiredProfile) }
        print("EXT_SCHEMA_004 full descriptor/profile gate remains closed")
        permissive.close(); precondition(null.isValid)
        print("EXT_SCHEMA_005 actual output retains its owned region after close")
    }
}

// Compile the existing public identity read surface; no public issuer is
// fabricated to exercise the currently package-only identity pipeline.
func schemaIdentityReadSurface(_ identity: ContentSchemaIdentity) {
    let _: ContentRevisionID = identity.documentRevision
    let _: ContentRevisionID = identity.registryRevision
    let _: ContentRevisionID = identity.profileRevision
}

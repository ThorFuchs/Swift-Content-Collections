import ContentCollectionsCore

enum ConsumerFailure: Error { case missingCollapsed, presentLost }

@main struct PublicCoreConsumer {
    static func main() throws {
        let missing: ContentPresence<Int> = .missing
        let present: ContentPresence<Int> = .present(7)
        guard case .missing = missing else { throw ConsumerFailure.missingCollapsed }
        guard case .present(let value) = present, value == 7 else { throw ConsumerFailure.presentLost }
        print("PublicCoreConsumer: explicit missing/present assertions reached")
    }
}

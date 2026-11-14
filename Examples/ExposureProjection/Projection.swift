import ContentCollectionsCore
import ContentCollectionsStorage
import JSON

/// Public request data only. A real host must supply its own policy revision;
/// this does not admit a plan, open a reader, or issue an exposure.
public func articleRequest(hostPolicyRevision: ContentRevisionID) -> ContentExposurePlan {
    ContentExposurePlan(bindings: [
        ContentExposureBindingRequest(
            name: "article",
            selection: .value(collection: .init(exact: "articles"), path: .init()),
            missing: .required
        )
    ], hostPolicyRevision: hostPolicyRevision)
}

public enum ArticleProjectionError: Error {
    case bindingUnavailable
    case wrongSelection
    case titleIsNotText
}

/// The exposure must be issued by the future qualified preparer. This function
/// uses its public read surface; it cannot create or upgrade such an exposure.
/// The text case retains its ContentValue owner instead of returning an
/// unaccounted copied payload.
public enum ProjectedTitle: Sendable {
    case missing
    case null
    case text(ContentValue)
}

public func projectTitle(from exposure: PreparedContentExposure) throws -> ProjectedTitle {
    guard let binding = exposure.bindings.first(where: { $0.name == JSONKey("article") }) else {
        throw ArticleProjectionError.bindingUnavailable
    }
    guard case .value(let article) = binding.selection else { throw ArticleProjectionError.wrongSelection }
    switch try article.member("title") {
    case .missing: return .missing
    case .present(let title):
        switch title.kind {
        case .null: return .null
        case .string: return .text(title)
        default: throw ArticleProjectionError.titleIsNotText
        }
    }
}

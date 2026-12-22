import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsTOML
import ContentCollectionsYAML
import Foundation
import Liquid

/// One prepared article as Swift sees it. The schema of `articles` guarantees these fields.
public struct Article: Decodable, Sendable, Equatable {
    public let headline: String
    public let date: String
    public let authorName: String
    /// Nil if the author has no website. The transform turns a missing field and an explicit null into null.
    public let authorURL: String?
    public let tagLabels: [String]
    public let draft: Bool
    public let tagCount: Int

    public init(headline: String, date: String, authorName: String, authorURL: String?, tagLabels: [String], draft: Bool, tagCount: Int) {
        self.headline = headline; self.date = date; self.authorName = authorName; self.authorURL = authorURL
        self.tagLabels = tagLabels; self.draft = draft; self.tagCount = tagCount
    }
}

public enum BlogProject {
    public static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../content").standardizedFileURL

    public static var formats: ContentFormatRegistry {
        .standard.registeringYAML().registeringTOML().registeringMarkdown(frontmatter: ["yaml": .yaml])
    }
}

public enum ArticleCards {
    /// Renders the `publishedArticles` view. Liquid reads the same prepared records as `Article`.
    public static func render(_ snapshot: ContentSnapshot) async throws -> String {
        let projection = try ContentLiquid(snapshot: snapshot)
        let markdown = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["articles"])
        let environment = try projection.residentEnvironment(descriptors: ["articles"], markdown: markdown)
        let template = try LiquidTemplate("{% for article in views.publishedArticles %}{% render 'card' with article as article %}{% endfor %}",
                                          extensionProfile: .closedSystemV1)
        let partial = """
            <article><h2>{{ article.headline | escape }}</h2>
            <p>{{ article.headline.$descriptor.title | escape }}; {{ article.date }}; by {{ article.authorName | escape }}{% if article.authorURL %} (<a href="{{ article.authorURL | escape }}">site</a>){% endif %}; tags={{ article.tagLabels | join: ", " | escape }}; count={{ article.tagCount }}</p>
            {{ article.body.$html }}</article>

            """
        let registry = try LiquidTemplateRegistry([.init("card", .raw(partial))])
        return try await projection.engine().render(template, environment: environment, registry: registry)
    }
}

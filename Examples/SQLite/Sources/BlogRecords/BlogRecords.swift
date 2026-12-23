import ContentCollections
import SQLiteContent
import SQLiteSwift

/// A blog whose authors, tags and posts are rows of a database, while manifest, schemas and transform are resources.
///
/// The queries read the complete editorial records, flags included. They are not a permission check: which records are
/// public is decided afterwards, by the same `PublicBlog` that serves the file-based blog.
public enum BlogRecords {
    public static let authors = RecordQuery(
        "authors", file: "records/authors.json",
        sql: "SELECT slug, name, website, email, withdrawn FROM authors ORDER BY slug",
        columns: [.init("slug", .text), .init("name", .text), .init("website", .text, ifNull: .omit),
                  .init("email", .text, ifNull: .omit), .init("withdrawn", .boolean)],
        tables: ["authors"])

    public static let tags = RecordQuery(
        "tags", file: "records/tags.json",
        sql: "SELECT slug, label, withdrawn FROM tags ORDER BY slug",
        columns: [.init("slug", .text), .init("label", .text), .init("withdrawn", .boolean)],
        tables: ["tags"])

    /// Posts up to and including a date. `position` can repeat, so the unique `slug` completes the order.
    ///
    /// The author stays an ID. An inner join would drop a post whose author is missing, and nobody would notice. The
    /// loader reports the same mistake as `danglingReference`.
    public static func posts(until date: String) -> RecordQuery {
        RecordQuery(
            "posts", file: "records/posts.json",
            sql: """
                SELECT slug, title, date, author, tags, draft, withdrawn, view_count AS viewCount, editor_note AS editorNote
                FROM posts WHERE date <= ? ORDER BY position, slug
                """,
            bindings: [.text(Array(date.utf8))], columns: postColumns, tables: ["posts"])
    }

    public static let postColumns: [RecordColumn] = [
        .init("slug", .text), .init("title", .text), .init("date", .text), .init("author", .text), .init("tags", .json),
        .init("draft", .boolean), .init("withdrawn", .boolean),
        .init("viewCount", .integer, ifNull: .omit), .init("editorNote", .text, ifNull: .omit),
    ]

    /// `price` is a decimal number in a TEXT column. Declared as JSON, it reaches the schema as an exact number.
    public static let products = RecordQuery(
        "products", file: "records/products.json",
        sql: "SELECT sku, name, price, stock, note FROM products ORDER BY sku",
        columns: [.init("sku", .text), .init("name", .text), .init("price", .json),
                  .init("stock", .integer, ifNull: .omit), .init("note", .text, ifNull: .omit)],
        tables: ["products"])

    public static func capture(until date: String = "9999-12-31") -> ContentCapture {
        ContentCapture(queries: [authors, tags, posts(until: date)])
    }

    /// The resources of this project, to be stored next to the records.
    public static let files: [String: [UInt8]] = texts.mapValues { Array($0.utf8) }

    static let texts = [
        "content.json": """
            {"version":1,
             "collections":{
              "posts":{"mode":"records","sources":[{"file":"records/posts.json"}],"format":{"json":{"layout":"array"}},
               "schema":"schemas/post.schema.json","id":{"field":"/slug"},"references":{"/author":"authors","/tags/*":"tags"}},
              "authors":{"mode":"records","sources":[{"file":"records/authors.json"}],"format":{"json":{"layout":"array"}},
               "schema":"schemas/author.schema.json","id":{"field":"/slug"}},
              "tags":{"mode":"records","sources":[{"file":"records/tags.json"}],"format":{"json":{"layout":"array"}},
               "schema":"schemas/tag.schema.json","id":{"field":"/slug"}}},
             "materializations":{
              "articles":{"from":"posts","transform":"transforms/article.jq","schema":"schemas/article.schema.json",
               "bindings":{"author":{"reference":"/author"},"tags":{"reference":"/tags/*"}}}},
             "views":{
              "recentPosts":{"from":"posts","sort":[{"pointer":"/date","order":"descending"}],"limit":5}}}
            """,
        "schemas/post.schema.json": """
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object",
             "required":["slug","title","date","author","tags","draft","withdrawn"],"additionalProperties":false,
             "properties":{"slug":{"type":"string"},"title":{"type":"string"},
              "date":{"type":"string","pattern":"^\\\\d{4}-\\\\d{2}-\\\\d{2}$"},"author":{"type":"string"},
              "tags":{"type":"array","items":{"type":"string"},"uniqueItems":true},
              "draft":{"type":"boolean"},"withdrawn":{"type":"boolean"},
              "viewCount":{"type":"integer","minimum":0},"editorNote":{"type":"string"}}}
            """,
        "schemas/author.schema.json": """
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object",
             "required":["slug","name","withdrawn"],"additionalProperties":false,
             "properties":{"slug":{"type":"string"},"name":{"type":"string"},"website":{"type":"string"},
              "email":{"type":"string"},"withdrawn":{"type":"boolean"}}}
            """,
        "schemas/tag.schema.json": """
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object",
             "required":["slug","label","withdrawn"],"additionalProperties":false,
             "properties":{"slug":{"type":"string"},"label":{"type":"string"},"withdrawn":{"type":"boolean"}}}
            """,
        "schemas/article.schema.json": """
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object",
             "required":["headline","date","authorName","tagLabels"],"additionalProperties":false,
             "properties":{"headline":{"type":"string"},"date":{"type":"string"},"authorName":{"type":"string"},
              "tagLabels":{"type":"array","items":{"type":"string"}}}}
            """,
        "transforms/article.jq": "{headline:.title, date:.date, authorName:$author.name, tagLabels:($tags | map(.label))}\n",
    ]
}

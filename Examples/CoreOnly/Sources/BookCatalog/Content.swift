import ContentCollections

/// A small synthetic catalog, held in memory as three source revisions.
///
/// Revision 1 is valid. Revision 2 adds a book whose author does not exist. Revision 3 adds that author.
public enum CatalogContent {
    static let manifest = #"""
    {
      "version": 1,
      "collections": {
        "site": { "mode": "document", "sources": [{ "file": "site.json" }], "schema": "schemas/site.schema.json" },
        "authors": {
          "mode": "records",
          "sources": [{ "directory": "authors", "matching": "*.json" }],
          "schema": "schemas/author.schema.json",
          "id": { "field": "/slug" }
        },
        "books": {
          "mode": "records",
          "sources": [{ "file": "books.json" }],
          "format": { "json": { "layout": "array" } },
          "schema": "schemas/book.schema.json",
          "id": { "field": "/id" },
          "references": { "/author": "authors" }
        }
      },
      "views": {
        "byYear": { "from": "books", "sort": [{ "pointer": "/year" }, { "pointer": "/title" }] }
      }
    }
    """#

    static let siteSchema = #"""
    {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title"],
     "properties":{"title":{"type":"string"}},"additionalProperties":false}
    """#
    static let authorSchema = #"""
    {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["slug","name"],
     "properties":{"slug":{"type":"string"},"name":{"type":"string"}},"additionalProperties":false}
    """#
    static let bookSchema = #"""
    {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["id","title","author","year"],
     "properties":{"id":{"type":"string"},"title":{"type":"string"},"author":{"type":"string"},"year":{"type":"integer"}},
     "additionalProperties":false}
    """#

    static let base: [String: String] = [
        "content.json": manifest,
        "schemas/site.schema.json": siteSchema,
        "schemas/author.schema.json": authorSchema,
        "schemas/book.schema.json": bookSchema,
        "site.json": #"{"title":"Example Library"}"#,
        "authors/ann.json": #"{"slug":"ann","name":"Ann Example"}"#,
        "authors/bo.json": #"{"slug":"bo","name":"Bo Sample"}"#,
    ]
    static let books = #"""
    [{"id":"b1","title":"Tables and Trees","author":"ann","year":2021},
     {"id":"b2","title":"Small Snapshots","author":"bo","year":2019},
     {"id":"b3","title":"Atomic Updates","author":"ann","year":2019}
    """#

    /// The valid first revision.
    public static func revision1() throws -> ContentMemoryFileTree {
        try ContentMemoryFileTree(texts: base.merging(["books.json": books + "]"]) { $1 })
    }

    /// Adds book b4 by `cy`, an author that does not exist yet: a dangling reference.
    public static func revision2() throws -> ContentMemoryFileTree {
        try ContentMemoryFileTree(texts: base.merging([
            "books.json": books + #", {"id":"b4","title":"Recovering Gracefully","author":"cy","year":2020}]"#,
        ]) { $1 })
    }

    /// Revision 2 plus the missing author: valid again.
    public static func revision3() throws -> ContentMemoryFileTree {
        try ContentMemoryFileTree(texts: base.merging([
            "books.json": books + #", {"id":"b4","title":"Recovering Gracefully","author":"cy","year":2020}]"#,
            "authors/cy.json": #"{"slug":"cy","name":"Cy Placeholder"}"#,
        ]) { $1 })
    }
}

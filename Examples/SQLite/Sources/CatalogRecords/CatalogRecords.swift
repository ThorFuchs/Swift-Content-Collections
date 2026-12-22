import SQLiteContent

/// The book catalog of `Examples/CoreOnly` with books and authors from tables.
///
/// The queries name the public columns. `authors.email` and `books.shelf_note` never leave the database, and the
/// schemas refuse any field beyond the public ones.
public enum CatalogRecords {
    public static let authors = RecordQuery(
        "authors", file: "records/authors.json", sql: "SELECT slug, name FROM authors WHERE withdrawn = 0 ORDER BY slug",
        columns: [.init("slug", .text), .init("name", .text)], tables: ["authors"])

    public static let books = RecordQuery(
        "books", file: "records/books.json", sql: "SELECT id, title, author, year FROM books ORDER BY year, id",
        columns: [.init("id", .text), .init("title", .text), .init("author", .text), .init("year", .integer)], tables: ["books"])

    public static let capture = ContentCapture(queries: [authors, books])

    public static let files: [String: [UInt8]] = [
        "content.json": #"""
            {"version":1,
             "collections":{
              "site":{"mode":"document","sources":[{"file":"site.json"}],"schema":"schemas/site.schema.json"},
              "authors":{"mode":"records","sources":[{"file":"records/authors.json"}],"format":{"json":{"layout":"array"}},
               "schema":"schemas/author.schema.json","id":{"field":"/slug"}},
              "books":{"mode":"records","sources":[{"file":"records/books.json"}],"format":{"json":{"layout":"array"}},
               "schema":"schemas/book.schema.json","id":{"field":"/id"},"references":{"/author":"authors"}}},
             "views":{"byYear":{"from":"books","sort":[{"pointer":"/year"},{"pointer":"/title"}]}}}
            """#,
        "site.json": #"{"title":"Example Library"}"#,
        "schemas/site.schema.json": #"""
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title"],
             "properties":{"title":{"type":"string"}},"additionalProperties":false}
            """#,
        "schemas/author.schema.json": #"""
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["slug","name"],
             "properties":{"slug":{"type":"string"},"name":{"type":"string"}},"additionalProperties":false}
            """#,
        "schemas/book.schema.json": #"""
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["id","title","author","year"],
             "properties":{"id":{"type":"string"},"title":{"type":"string"},"author":{"type":"string"},"year":{"type":"integer"}},
             "additionalProperties":false}
            """#,
    ].mapValues { Array($0.utf8) }
}

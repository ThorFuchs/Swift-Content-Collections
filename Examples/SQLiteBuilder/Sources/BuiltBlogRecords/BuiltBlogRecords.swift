import BlogRecords
import SQL
import SQLiteContent
import SQLSQLiteAdapter

struct Posts: Sendable {
    let slug = Field<String>("slug"), title = Field<String>("title"), date = Field<String>("date")
    let author = Field<String>("author"), tags = Field<String>("tags"), position = Field<Int64>("position")
    let draft = Field<Int64>("draft"), withdrawn = Field<Int64>("withdrawn")
    let viewCount = Field<Int64?>("view_count"), editorNote = Field<String?>("editor_note")
}

struct Authors: Sendable {
    let slug = Field<String>("slug"), name = Field<String>("name"), website = Field<String?>("website")
    let email = Field<String?>("email"), withdrawn = Field<Int64>("withdrawn")
}

/// The author and post queries of `BlogRecords`, built with Swift-SQL.
///
/// Only the SQL text and its bindings come from the builder. The adapter converts the bindings, the capture runs the
/// queries within its own transaction and limits, and `RecordQuery` checks the rows as it does for handwritten SQL.
public enum BuiltBlogRecords {
    public static func authors() throws -> RecordQuery {
        let a = Table("authors", schema: Authors())
        let select = Select { a.slug; a.column(\.name); a.website; a.email; a.withdrawn }
            .from(a).orderBy { a.slug.asc() }
        return RecordQuery("authors", file: BlogRecords.authors.file, query: SQLiteQuery(try select.emit(profile: .f2c)),
                           columns: BlogRecords.authors.columns, tables: ["authors"])
    }

    /// Posts dated between two days, both included.
    public static func posts(from first: String, until last: String) throws -> RecordQuery {
        RecordQuery("posts", file: "records/posts.json", query: try postsStatement(from: first, until: last),
                    columns: BlogRecords.postColumns, tables: ["posts"])
    }

    /// The statement alone, for a caller that runs it in its own transaction with `SQLiteQuery.query(in:limits:)`.
    public static func postsStatement(from first: String, until last: String) throws -> SQLiteQuery {
        let p = Table("posts", schema: Posts())
        let select = Select {
            p.slug; p.title; p.date; p.author; p.tags; p.draft; p.withdrawn
            p.viewCount.as("viewCount"); p.editorNote.as("editorNote")
        }
        .from(p)
        .where(p.date.greaterThanOrEqual(Bind(.text(first))).and(p.date.lessThanOrEqual(Bind(.text(last)))))
        .orderBy { p.position.asc(); p.slug.asc() }
        return SQLiteQuery(try select.emit(profile: .f2c))
    }
}

extension RecordQuery {
    /// A record query whose statement and bindings come from the Swift-SQL adapter, unchanged.
    public init(_ name: String, file: String, query: SQLiteQuery, columns: [RecordColumn], tables: Set<String>, functions: Set<String> = []) {
        self.init(name, file: file, sql: query.sql, bindings: query.bindings, columns: columns, tables: tables, functions: functions)
    }
}

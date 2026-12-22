import SQLiteSwift

extension ContentDatabase.Change {
    public static func author(_ slug: String, _ name: String, website: String? = nil, email: String? = nil, withdrawn: Bool = false) -> Self {
        Self("INSERT OR REPLACE INTO authors (slug, name, website, email, withdrawn) VALUES (?, ?, ?, ?, ?)",
             [.text(slug), .text(name), text(website), text(email), .integer(withdrawn ? 1 : 0)])
    }

    public static func tag(_ slug: String, _ label: String, withdrawn: Bool = false) -> Self {
        Self("INSERT OR REPLACE INTO tags (slug, label, withdrawn) VALUES (?, ?, ?)",
             [.text(slug), .text(label), .integer(withdrawn ? 1 : 0)])
    }

    /// `tags` is a JSON array of tag slugs, stored as text.
    public static func post(_ slug: String, _ title: String, date: String, author: String, tags: String = "[]", position: Int64 = 0,
                            draft: Bool = false, withdrawn: Bool = false, viewCount: Int64? = nil, editorNote: String? = nil) -> Self {
        Self("""
            INSERT OR REPLACE INTO posts (slug, title, date, author, tags, position, draft, withdrawn, view_count, editor_note)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
             [.text(slug), .text(title), .text(date), .text(author), .text(tags), .integer(position), .integer(draft ? 1 : 0),
              .integer(withdrawn ? 1 : 0), viewCount.map { .integer($0) } ?? .null, text(editorNote)])
    }

    /// `price` is the decimal text, such as `4.90`.
    public static func product(_ sku: String, _ name: String, price: String, stock: Int64? = nil, note: String? = nil) -> Self {
        Self("INSERT OR REPLACE INTO products (sku, name, price, stock, note) VALUES (?, ?, ?, ?, ?)",
             [.text(sku), .text(name), .text(price), stock.map { .integer($0) } ?? .null, text(note)])
    }

    /// `shelfNote` is for the editors only.
    public static func book(_ id: String, _ title: String, author: String, year: Int64, shelfNote: String? = nil) -> Self {
        Self("INSERT OR REPLACE INTO books (id, title, author, year, shelf_note) VALUES (?, ?, ?, ?, ?)",
             [.text(id), .text(title), .text(author), .integer(year), text(shelfNote)])
    }

    private static func text(_ value: String?) -> SQLiteValue { value.map { .text($0) } ?? .null }
}

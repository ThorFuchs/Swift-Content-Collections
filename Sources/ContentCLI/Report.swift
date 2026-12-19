// Compiled only with the `CLI` package trait (on by default); see ADR 0021.
#if CLI
import ContentCollections
import Foundation
import JSON

/// Text and JSON rendering for the CLI.
enum Report {
    // MARK: Text

    enum Style: String {
        case red = "31", green = "32", yellow = "33", bold = "1", dim = "2"
    }

    static func paint(_ text: String, _ style: Style, _ color: Bool) -> String {
        color ? "\u{1B}[\(style.rawValue)m\(text)\u{1B}[0m" : text
    }

    /// `path:line: error: message` — the format editors and Xcode turn into links.
    /// Paths are shown relative to the current directory by prefixing the `--root` the user gave.
    static func errorLine(_ error: ContentError, root: String?, color: Bool) -> String {
        var head = ""
        if let location = error.location {
            head = display(location.file, root: root)
            if let line = location.line { head += ":\(line)" }
            head += ": "
        }
        var message = error.message
        if let index = error.location?.index, error.location?.line == nil { message += " (item \(index))" }
        var details = [error.code.rawValue]
        if let collection = error.collection { details.append("collection \(collection)") }
        if let pointer = error.pointer { details.append("at \(pointer.isEmpty ? "/" : pointer)") }
        if let schemaLocation = error.schemaLocation { details.append("schema \(schemaLocation.isEmpty ? "/" : schemaLocation)") }
        return "\(head)\(paint("error:", .red, color)) \(message) \(paint("[\(details.joined(separator: "; "))]", .dim, color))\n"
    }

    static func display(_ file: String, root: String?) -> String {
        guard let root, root != ".", !root.isEmpty else { return file }
        return root.hasSuffix("/") ? root + file : root + "/" + file
    }

    static func failureSummary(_ failure: ContentLoadFailure, color: Bool) -> String {
        let count = failure.errors.count
        let files = Set(failure.errors.compactMap { $0.location?.file }).count
        var text = "\(count)\(failure.truncated ? "+" : "") error\(count == 1 ? "" : "s")"
        if files > 0 { text += " in \(files) file\(files == 1 ? "" : "s")" }
        if failure.truncated { text += " (stopped at the error limit; raise limits.maxErrors to see more)" }
        return paint("✗ ", .red, color) + paint(text, .bold, color) + "\n"
    }

    static func summary(_ snapshot: ContentSnapshot, color: Bool) -> String {
        var rows: [(String, String)] = []
        for name in snapshot.collectionNames {
            if let records = try? snapshot.records(name) {
                rows.append((name, "records   \(records.count) entr\(records.count == 1 ? "y" : "ies")"))
            } else {
                rows.append((name, "document"))
            }
        }
        for name in snapshot.viewNames {
            guard let view = try? snapshot.view(name) else { continue }
            let detail = view.groups.map { "\($0.count) group\($0.count == 1 ? "" : "s")" }
                ?? "\(view.entries.count) entr\(view.entries.count == 1 ? "y" : "ies")"
            rows.append(("view \(name)", "from \(view.collection), \(detail)"))
        }
        let width = rows.map(\.0.count).max() ?? 0
        var text = paint("✓ ", .green, color) + paint("Content is valid", .bold, color)
            + paint(" · generation \(snapshot.generation.hex.prefix(12))", .dim, color) + "\n"
        for (name, detail) in rows {
            text += "  \(name.padding(toLength: width, withPad: " ", startingAt: 0))  \(detail)\n"
        }
        return text
    }

    // MARK: JSON

    static func json(_ value: JSON, pretty: Bool = false) -> String {
        let options = JSONWritingOptions(indentation: pretty ? 2 : nil, numberStyle: .preserved)
        return ((try? JSONWriter(options: options).writeString(value)) ?? "null") + "\n"
    }

    static func object(_ members: [(String, JSON?)]) -> JSON {
        let kept = members.compactMap { key, value in value.map { JSONMember(key, value: $0) } }
        // Distinct keys chosen here; construction only fails on JSON limits, which these reports cannot reach.
        return (try? JSONObject(members: kept)).map(JSON.object) ?? .null
    }

    static func string(_ text: String?) -> JSON? { text.map { .string($0) } }
    static func number(_ value: Int?) -> JSON? { value.map { .number(JSONNumber(integer: $0)) } }

    static func validReport(_ snapshot: ContentSnapshot) -> JSON {
        let collections: [JSON] = snapshot.collectionNames.map { name in
            let records = try? snapshot.records(name)
            return object([("name", .string(name)), ("mode", .string(records == nil ? "document" : "records")),
                           ("entries", number(records?.count ?? 1))])
        }
        let views: [JSON] = snapshot.viewNames.compactMap { name in
            guard let view = try? snapshot.view(name) else { return nil }
            return object([("name", .string(name)), ("from", .string(view.collection)),
                           ("entries", number(view.entries.count)), ("groups", number(view.groups?.count))])
        }
        return object([("valid", .boolean(true)), ("generation", .string(snapshot.generation.hex)),
                       ("collections", .array(collections)), ("views", .array(views))])
    }

    static func invalidReport(_ failure: ContentLoadFailure) -> JSON {
        let errors: [JSON] = failure.errors.map { error in
            object([("code", .string(error.code.rawValue)), ("message", .string(error.message)),
                    ("collection", string(error.collection)), ("file", string(error.location?.file)),
                    ("line", number(error.location?.line)), ("index", number(error.location?.index)),
                    ("pointer", string(error.pointer)), ("schemaLocation", string(error.schemaLocation))])
        }
        return object([("valid", .boolean(false)), ("errors", .array(errors)), ("truncated", .boolean(failure.truncated))])
    }

    static func entry(_ entry: ContentEntry) -> JSON {
        object([("id", string(entry.id)), ("source", .string(entry.location.file)), ("data", entry.data),
                ("html", string(entry.body?.html))])
    }

    static func collection(_ name: String, in snapshot: ContentSnapshot) throws -> JSON {
        if let records = try? snapshot.records(name) { return .array(records.map(entry)) }
        return entry(try snapshot.document(name))
    }

    static func view(_ view: ContentView) throws -> JSON {
        guard let groups = view.groups else { return .array(view.entries.map(entry)) }
        return .array(groups.map { object([("key", $0.key), ("entries", .array($0.entries.map(entry)))]) })
    }

    static func snapshot(_ snapshot: ContentSnapshot) throws -> JSON {
        var collections: [(String, JSON?)] = []
        for name in snapshot.collectionNames { collections.append((name, try collection(name, in: snapshot))) }
        var views: [(String, JSON?)] = []
        for name in snapshot.viewNames { views.append((name, try view(try snapshot.view(name)))) }
        return object([("generation", .string(snapshot.generation.hex)), ("collections", object(collections)), ("views", object(views))])
    }
}
#endif

import BlogImport
import BlogPublication
import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsTOML
import ContentCollectionsYAML
import DirectoryCapture
import Foundation
import PublicationControl
import SQLiteContent

// Globals of main.swift are initialized only when the program runs, so what the tests share lives here.
let exampleRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../..").standardizedFileURL
let contentRoot = ProcessInfo.processInfo.environment["CONTENT_ROOT"].map { URL(fileURLWithPath: $0) }
    ?? exampleRoot.deletingLastPathComponent().appendingPathComponent("Blog/content")
/// A database that `ImportBlog` in ../SQLite wrote. If set, it replaces the content directory.
let contentDatabase = ProcessInfo.processInfo.environment["CONTENT_DATABASE"]
let templateRoot = exampleRoot.appendingPathComponent("templates")

/// Publishes prepared generations: see `PublicationStore` for what a failed refresh keeps and what it drops.
typealias Site = PublicationStore<PreparedGeneration>

/// content.json, re-read on every refresh, may use json, yaml, toml and markdown (with yaml frontmatter).
let contentFormats = ContentFormatRegistry.standard.registeringYAML().registeringTOML().registeringMarkdown(frontmatter: ["yaml": .yaml])

extension PublicationStore where Output == PreparedGeneration {
    /// A site over an editorial project on disk. Each refresh copies the directory first and works on the copy.
    init(root: URL, templates: [String: String] = [:]) {
        self.init(capture: { try ContentMemoryFileTree.capture(root) }, templates: templates)
    }

    /// A site over a content database. Each refresh opens it read-only, copies one revision and closes it again, so
    /// nothing is read from it while a page renders.
    init(database path: String, templates: [String: String] = [:]) {
        self.init(capture: { try await BlogImport.capture.capture(contentsOf: path, mode: .live).files }, templates: templates)
    }

    init(capture: @escaping Capture, templates: [String: String] = [:]) {
        self.init(capture: capture, authorize: { try await .read($0, formats: contentFormats) }, prepare: { files, authorization in
            try PreparedGeneration(try await .load(files, authorization: authorization, formats: contentFormats), templates: templates)
        })
    }
}

func loadTemplates() throws -> [String: String] {
    var templates: [String: String] = [:]
    for name in try FileManager.default.contentsOfDirectory(atPath: templateRoot.path) where name.hasSuffix(".liquid") {
        templates[String(name.dropLast(".liquid".count))] = try String(contentsOf: templateRoot.appendingPathComponent(name), encoding: .utf8)
    }
    return templates
}

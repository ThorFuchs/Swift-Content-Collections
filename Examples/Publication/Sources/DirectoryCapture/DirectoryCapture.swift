import ContentCollections
import Foundation

extension ContentMemoryFileTree {
    /// Copies the regular files below `directory` into memory, so that everything one refresh reads comes from the
    /// same copy. Hidden files and symbolic links are left out.
    ///
    /// This does not make a directory atomic: if something writes while the copy is made, the copy can mix two
    /// states. Switch between complete directories if that matters.
    public static func capture(_ directory: URL, limits: ContentLimits = .default) throws -> ContentMemoryFileTree {
        try ContentMemoryFileTree(captureFiles(directory, limits: limits))
    }

    /// The same copy as bytes by path, for a host that checks or combines files before it builds a tree.
    public static func captureFiles(_ directory: URL, limits: ContentLimits = .default) throws -> [String: [UInt8]] {
        var files: [String: [UInt8]] = [:]
        var pending = [(url: directory, path: "")]
        var total = 0, visited = 0
        while let (url, path) = pending.popLast() {
            try Task.checkCancellation()
            let names: [String]
            do { names = try FileManager.default.contentsOfDirectory(atPath: url.path) }
            catch { throw ContentError(.readFailed, "directory cannot be listed", location: ContentLocation(file: path.isEmpty ? "." : path)) }
            for name in names where !name.hasPrefix(".") {
                let child = path.isEmpty ? name : path + "/" + name
                let location = ContentLocation(file: child)
                visited += 1
                guard visited <= limits.maxVisitedEntries else { throw ContentError(.limitExceeded, "capture exceeds maxVisitedEntries", location: location) }
                let item = url.appendingPathComponent(name)
                let attributes = try? FileManager.default.attributesOfItem(atPath: item.path)
                switch attributes?[.type] as? FileAttributeType {
                case .typeDirectory?:
                    pending.append((item, child))
                case .typeRegular?:
                    let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
                    guard size <= limits.maxFileBytes else { throw ContentError(.limitExceeded, "capture exceeds maxFileBytes", location: location) }
                    guard total + size <= limits.maxTotalBytes else { throw ContentError(.limitExceeded, "capture exceeds maxTotalBytes", location: location) }
                    guard files.count < limits.maxFiles else { throw ContentError(.limitExceeded, "capture exceeds maxFiles", location: location) }
                    guard let bytes = try? Data(contentsOf: item) else { throw ContentError(.readFailed, "file cannot be read", location: location) }
                    // The file may have grown since its size was read.
                    guard bytes.count <= limits.maxFileBytes, total + bytes.count <= limits.maxTotalBytes else {
                        throw ContentError(.limitExceeded, "capture exceeds its byte limits", location: location)
                    }
                    total += bytes.count
                    files[child] = Array(bytes)
                default:
                    continue
                }
            }
        }
        return files
    }
}

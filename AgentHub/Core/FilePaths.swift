import Foundation

/// URL helpers that mirror Python's Path.resolve() + is_relative_to().
enum FilePaths {
    static let fm = FileManager.default

    static func resolve(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
    }

    /// Join a relative (or absolute) path string onto `root` and standardize `..`.
    static func join(root: URL, path: String) -> URL {
        if path.hasPrefix("/") || path.hasPrefix("~") {
            return resolve(URL(fileURLWithPath: (path as NSString).expandingTildeInPath))
        }
        return resolve(URL(fileURLWithPath: path, relativeTo: rootHasTrailingSlash(root)))
    }

    /// `URL(fileURLWithPath:relativeTo:)` is more reliable when the base ends with `/`.
    private static func rootHasTrailingSlash(_ root: URL) -> URL {
        var path = root.path
        if !path.hasSuffix("/") { path += "/" }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    static func isInside(_ url: URL, root: URL) -> Bool {
        let path = resolve(url).path
        let base = resolve(root).path
        if path == base { return true }
        let prefix = base.hasSuffix("/") ? base : base + "/"
        return path.hasPrefix(prefix)
    }

    static func ensureDir(_ url: URL) throws {
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
    }

    static func writeText(_ url: URL, _ text: String) throws {
        try ensureDir(url.deletingLastPathComponent())
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    static func appendText(_ url: URL, _ text: String) throws {
        try ensureDir(url.deletingLastPathComponent())
        if !fm.fileExists(atPath: url.path) {
            try writeText(url, text)
            return
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        if let data = text.data(using: .utf8) {
            try handle.write(contentsOf: data)
        }
    }

    static func readText(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    static func exists(_ url: URL) -> Bool {
        fm.fileExists(atPath: url.path)
    }

    static func listDir(_ url: URL) throws -> [URL] {
        try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func listFilesRecursively(_ url: URL) -> [URL] {
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var files: [URL] = []
        for case let file as URL in enumerator {
            let isFile = (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            if isFile { files.append(file) }
        }
        return files.sorted { $0.path < $1.path }
    }

    static func fileSize(_ url: URL) -> Int {
        (try? fm.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    }
}

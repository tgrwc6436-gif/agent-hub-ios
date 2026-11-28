import Foundation

/// Per-agent filesystem view with enforced read/write isolation.
///
/// Write: only inside workspace/agents/<agent_id>/
/// Read:  workspace/shared/ and every workspace/agents/*/
/// Shared-area mutations must go through `proposeSharedWrite` and user approval.
final class ScopedWorkspaceView {
    let root: URL
    let agentId: String
    let sharedDir: URL
    let agentsDir: URL
    let ownDir: URL
    private let store: ProposalStore

    init(root: URL, agentId: String) throws {
        let id = try AgentID.validate(agentId)
        self.root = FilePaths.resolve(root)
        self.agentId = id
        self.sharedDir = FilePaths.resolve(self.root.appendingPathComponent("shared", isDirectory: true))
        self.agentsDir = FilePaths.resolve(self.root.appendingPathComponent("agents", isDirectory: true))
        self.ownDir = FilePaths.resolve(self.agentsDir.appendingPathComponent(id, isDirectory: true))
        self.store = ProposalStore(root: self.root)
    }

    func resolve(_ path: String) throws -> URL {
        let resolved = FilePaths.join(root: root, path: path)
        guard FilePaths.isInside(resolved, root: root) else {
            throw WorkspaceError.pathEscapesRoot(path)
        }
        return resolved
    }

    func resolve(_ url: URL) throws -> URL {
        let resolved = FilePaths.resolve(url)
        guard FilePaths.isInside(resolved, root: root) else {
            throw WorkspaceError.pathEscapesRoot(url.path)
        }
        return resolved
    }

    private func assertReadable(_ resolved: URL) throws {
        if FilePaths.isInside(resolved, root: sharedDir) || FilePaths.isInside(resolved, root: agentsDir) {
            return
        }
        throw WorkspaceError.readDenied(resolved.path)
    }

    private func assertWritable(_ resolved: URL) throws {
        if FilePaths.isInside(resolved, root: ownDir) {
            return
        }
        throw WorkspaceError.writeDenied(agentID: agentId, ownDir: ownDir.path)
    }

    func readText(_ path: String) throws -> String {
        let url = try resolve(path)
        try assertReadable(url)
        return try FilePaths.readText(url)
    }

    @discardableResult
    func writeText(_ path: String, _ data: String) throws -> URL {
        let url = try resolve(path)
        try assertWritable(url)
        try FilePaths.writeText(url, data)
        return url
    }

    @discardableResult
    func appendText(_ path: String, _ data: String) throws -> URL {
        let url = try resolve(path)
        try assertWritable(url)
        try FilePaths.appendText(url, data)
        return url
    }

    @discardableResult
    func mkdir(_ path: String) throws -> URL {
        let url = try resolve(path)
        try assertWritable(url)
        try FilePaths.ensureDir(url)
        return url
    }

    func listDir(_ path: String) throws -> [URL] {
        let url = try resolve(path)
        try assertReadable(url)
        var isDir: ObjCBool = false
        guard FilePaths.fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            throw WorkspaceError.notADirectory(url.path)
        }
        return try FilePaths.listDir(url)
    }

    func exists(_ path: String) throws -> Bool {
        let url = try resolve(path)
        try assertReadable(url)
        return FilePaths.exists(url)
    }

    func ownPath(_ parts: String...) -> String {
        var url = ownDir
        for part in parts { url.appendPathComponent(part) }
        return "agents/\(agentId)/" + parts.joined(separator: "/")
    }

    @discardableResult
    func proposeSharedWrite(
        relPath: String,
        content: String,
        summary: String,
        mode: String = "write"
    ) throws -> Proposal {
        try store.submit(
            agentId: agentId,
            relPath: relPath,
            content: content,
            summary: summary,
            mode: mode
        )
    }
}

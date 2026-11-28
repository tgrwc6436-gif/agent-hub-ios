import Foundation

/// Controller-managed shared-area write proposals.
///
/// Agents never write `workspace/shared/` themselves. They submit a proposal
/// which stays pending until the user approves or rejects it.
final class ProposalStore {
    static let protectedFiles: Set<String> = ["thread.jsonl", "decisions.md"]
    static let allowedModes: Set<String> = ["write", "append"]

    let root: URL
    let path: URL
    private let lock = NSLock()

    init(root: URL) {
        self.root = FilePaths.resolve(root)
        self.path = self.root.appendingPathComponent("proposals.json")
    }

    /// Resolve a proposed path and require it to stay inside workspace/shared/.
    /// Accepts `summary.md` or `shared/summary.md`. Rejects absolute paths,
    /// `../` traversal, the shared directory itself, and protected files.
    static func resolveSharedTarget(root: URL, relPath: String) throws -> (URL, String) {
        let raw = relPath.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/")
        if raw.isEmpty {
            throw WorkspaceError.invalidProposal("rel_path is required")
        }
        if raw.hasPrefix("/") || raw.hasPrefix("~") || (raw as NSString).isAbsolutePath {
            throw WorkspaceError.invalidProposal("absolute paths are not allowed")
        }
        var parts = raw.split(separator: "/").map(String.init)
        if parts.contains("..") || parts.contains("") || raw.hasPrefix("..") {
            throw WorkspaceError.invalidProposal("path traversal is not allowed")
        }
        if parts.first == "shared" {
            parts.removeFirst()
        }
        parts = parts.filter { $0 != "." }
        if parts.isEmpty {
            throw WorkspaceError.invalidProposal("target must be a file under shared/, not the directory itself")
        }
        if parts.contains("..") || parts.contains(".") {
            throw WorkspaceError.invalidProposal("path traversal is not allowed")
        }

        let shared = FilePaths.resolve(root.appendingPathComponent("shared", isDirectory: true))
        var candidate = shared
        for part in parts { candidate.appendPathComponent(part) }
        candidate = FilePaths.resolve(candidate)
        guard FilePaths.isInside(candidate, root: shared) else {
            throw WorkspaceError.invalidProposal("target escapes shared/: \(relPath)")
        }
        if candidate.path == shared.path {
            throw WorkspaceError.invalidProposal("target must be a file under shared/, not the directory itself")
        }
        var rel = candidate.path
        let prefix = shared.path.hasSuffix("/") ? shared.path : shared.path + "/"
        if rel.hasPrefix(prefix) {
            rel = String(rel.dropFirst(prefix.count))
        } else if rel == shared.path {
            rel = ""
        }
        if Self.protectedFiles.contains(candidate.lastPathComponent) || Self.protectedFiles.contains(rel) {
            throw WorkspaceError.invalidProposal("protected shared file cannot be proposed: \(rel)")
        }
        return (candidate, rel)
    }

    func ensure() throws {
        lock.lock()
        defer { lock.unlock() }
        if !FilePaths.exists(path) {
            try save(ProposalFile(nextId: 1, proposals: []))
        }
    }

    func list(status: String? = nil) throws -> [Proposal] {
        lock.lock()
        defer { lock.unlock() }
        let rows = try load().proposals
        if let status { return rows.filter { $0.status == status } }
        return rows
    }

    func get(_ proposalId: Int) throws -> Proposal {
        lock.lock()
        defer { lock.unlock() }
        if let found = try load().proposals.first(where: { $0.id == proposalId }) {
            return found
        }
        throw WorkspaceError.proposalNotFound(proposalId)
    }

    func submit(
        agentId: String,
        relPath: String,
        content: String,
        summary: String,
        mode: String = "write"
    ) throws -> Proposal {
        let mode = mode.lowercased()
        guard Self.allowedModes.contains(mode) else {
            throw WorkspaceError.invalidProposal("mode must be one of write, append")
        }
        let trimmedSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedSummary.isEmpty {
            throw WorkspaceError.invalidProposal("summary is required")
        }
        let (_, rel) = try Self.resolveSharedTarget(root: root, relPath: relPath)
        lock.lock()
        defer { lock.unlock() }
        var data = try load()
        var record = Proposal(
            id: data.nextId,
            agentId: agentId,
            relPath: rel,
            mode: mode,
            content: content,
            summary: trimmedSummary,
            status: "pending",
            createdAt: TimeStamp.now(),
            resolvedAt: nil,
            reason: ""
        )
        data.nextId = record.id + 1
        data.proposals.append(record)
        try save(data)
        return record
    }

    @discardableResult
    func resolve(proposalId: Int, status: String, reason: String = "") throws -> Proposal {
        guard status == "approved" || status == "rejected" else {
            throw WorkspaceError.invalidProposal("invalid resolution status: \(status)")
        }
        lock.lock()
        defer { lock.unlock() }
        var data = try load()
        guard let index = data.proposals.firstIndex(where: { $0.id == proposalId }) else {
            throw WorkspaceError.proposalNotFound(proposalId)
        }
        if data.proposals[index].status != "pending" {
            throw WorkspaceError.proposalAlreadyResolved(proposalId, data.proposals[index].status)
        }
        data.proposals[index].status = status
        data.proposals[index].resolvedAt = TimeStamp.now()
        data.proposals[index].reason = reason
        try save(data)
        return data.proposals[index]
    }

    private func load() throws -> ProposalFile {
        if !FilePaths.exists(path) {
            return ProposalFile(nextId: 1, proposals: [])
        }
        let text = try FilePaths.readText(path).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return ProposalFile(nextId: 1, proposals: []) }
        return try JSONUtil.decode(ProposalFile.self, from: text)
    }

    private func save(_ data: ProposalFile) throws {
        try FilePaths.ensureDir(path.deletingLastPathComponent())
        try FilePaths.writeText(path, JSONUtil.encodePretty(data))
    }
}

import Foundation

/// User / controller facade over a single on-disk workspace.
///
/// Agents never write `shared/` through this type. The hub / user is the only
/// writer of shared files, the registry, and proposal approvals.
final class Hub {
    let root: URL
    let shared: URL
    let agentsDir: URL
    let registryPath: URL
    let threadPath: URL
    let decisionsPath: URL
    let guidelinesPath: URL
    let summaryPath: URL
    let proposals: ProposalStore

    static let defaultGuidelines = """
    # Agent Hub Guidelines

    This is the shared, user-owned workspace.

    - You may **read** everything under `shared/` and under every `agents/*/` directory.
    - You may **write only** inside your own `agents/<your-id>/` directory
      (`memory.md`, `notes/`, `replies/`).
    - Do not try to modify `shared/`, another agent's folder, or paths with `../`.
      Direct writes to `shared/` are rejected with a permission error.
    - To add or change a public file under `shared/`, submit a write proposal
      (`proposeSharedWrite`). It stays pending until the user approves or
      rejects it. `thread.jsonl` and `decisions.md` cannot be proposed.
    - The human user makes every final decision. Recorded decisions live in
      `shared/decisions.md` and in the unified thread.
    """

    static let defaultDecisions = """
    # Decisions

    Final decisions are recorded here by the user. Agents may read this file
    but cannot change it.
    """

    static let defaultSummary = """
    # Shared Summary

    经用户批准后，智能体提交的公共摘要会出现在这里。
    """

    /// On-device workspace inside the app sandbox (Application Support).
    static func defaultRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("AgentHub/workspace", isDirectory: true)
    }

    init(root: URL) {
        self.root = FilePaths.resolve(root)
        self.shared = self.root.appendingPathComponent("shared", isDirectory: true)
        self.agentsDir = self.root.appendingPathComponent("agents", isDirectory: true)
        self.registryPath = self.root.appendingPathComponent("hub.json")
        self.threadPath = self.shared.appendingPathComponent("thread.jsonl")
        self.decisionsPath = self.shared.appendingPathComponent("decisions.md")
        self.guidelinesPath = self.shared.appendingPathComponent("guidelines.md")
        self.summaryPath = self.shared.appendingPathComponent("summary.md")
        self.proposals = ProposalStore(root: self.root)
    }

    var isInitialized: Bool {
        var sharedDir: ObjCBool = false
        var agentsIsDir: ObjCBool = false
        return FilePaths.fm.fileExists(atPath: shared.path, isDirectory: &sharedDir)
            && sharedDir.boolValue
            && FilePaths.fm.fileExists(atPath: agentsDir.path, isDirectory: &agentsIsDir)
            && agentsIsDir.boolValue
            && FilePaths.exists(registryPath)
    }

    @discardableResult
    func initialize() throws -> URL {
        try FilePaths.ensureDir(shared)
        try FilePaths.ensureDir(agentsDir)
        if !FilePaths.exists(guidelinesPath) {
            try FilePaths.writeText(guidelinesPath, Self.defaultGuidelines)
        }
        if !FilePaths.exists(decisionsPath) {
            try FilePaths.writeText(decisionsPath, Self.defaultDecisions)
        }
        if !FilePaths.exists(summaryPath) {
            try FilePaths.writeText(summaryPath, Self.defaultSummary)
        }
        if !FilePaths.exists(threadPath) {
            try FilePaths.writeText(threadPath, "")
        }
        if !FilePaths.exists(registryPath) {
            try saveRegistry(RegistryFile(agents: []))
        }
        try proposals.ensure()
        return root
    }

    func requireInit() throws {
        if !isInitialized {
            throw WorkspaceError.notInitialized(root.path)
        }
    }

    func view(for agentId: String) throws -> ScopedWorkspaceView {
        try ScopedWorkspaceView(root: root, agentId: agentId)
    }

    // MARK: Registry

    private func loadRegistry() throws -> RegistryFile {
        if !FilePaths.exists(registryPath) {
            return RegistryFile(agents: [])
        }
        let text = try FilePaths.readText(registryPath)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return RegistryFile(agents: [])
        }
        return try JSONUtil.decode(RegistryFile.self, from: text)
    }

    private func saveRegistry(_ data: RegistryFile) throws {
        try FilePaths.writeText(registryPath, JSONUtil.encodePretty(data))
    }

    func listAgents() throws -> [AgentRecord] {
        try requireInit()
        return try loadRegistry().agents
    }

    @discardableResult
    func addAgent(_ agentId: String, kind: String, role: String = "") throws -> AgentRecord {
        try requireInit()
        let agentId = try AgentID.validate(agentId)
        let kind = try AgentKind.validate(kind)
        var data = try loadRegistry()
        if data.agents.contains(where: { $0.id == agentId }) {
            throw WorkspaceError.agentExists(agentId)
        }
        let own = agentsDir.appendingPathComponent(agentId, isDirectory: true)
        try FilePaths.ensureDir(own.appendingPathComponent("notes", isDirectory: true))
        try FilePaths.ensureDir(own.appendingPathComponent("replies", isDirectory: true))
        let memory = own.appendingPathComponent("memory.md")
        if !FilePaths.exists(memory) {
            try FilePaths.writeText(
                memory,
                "# Memory — \(agentId)\n\nRole: \(role.isEmpty ? "(none)" : role)\nKind: \(kind)\n"
            )
        }
        let record = AgentRecord(
            id: agentId,
            kind: kind,
            role: role,
            createdAt: TimeStamp.now(),
            endpoint: kind == "http" ? "" : nil,
            authConfigured: kind == "http" ? false : nil
        )
        data.agents.append(record)
        try saveRegistry(data)
        return record
    }

    // MARK: Thread

    func thread() throws -> [ThreadEntry] {
        try requireInit()
        if !FilePaths.exists(threadPath) { return [] }
        let text = try FilePaths.readText(threadPath)
        var entries: [ThreadEntry] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            entries.append(try JSONUtil.decode(ThreadEntry.self, from: trimmed))
        }
        return entries
    }

    @discardableResult
    func appendThread(_ entry: ThreadEntry) throws -> ThreadEntry {
        var record = entry
        let existing = try thread()
        record.id = existing.last.map { $0.id + 1 } ?? 1
        if record.ts.isEmpty { record.ts = TimeStamp.now() }
        try FilePaths.appendText(threadPath, JSONUtil.encodeLine(record))
        return record
    }

    @discardableResult
    func post(_ message: String) throws -> PostResult {
        try requireInit()
        let message = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if message.isEmpty { throw WorkspaceError.emptyMessage }
        let user = try appendThread(ThreadEntry(id: 0, type: "user", ts: TimeStamp.now(), message: message))
        let agents = try listAgents()
        var replies: [ThreadEntry] = []
        var proposals: [Proposal] = []
        for meta in agents {
            let connector = try ConnectorFactory.make(agentId: meta.id, kind: meta.kind, role: meta.role)
            let context = AgentContext(
                message: message,
                thread: try thread(),
                agentId: meta.id,
                role: meta.role,
                agents: agents.map(\.id)
            )
            let workspace = try view(for: meta.id)
            let reply = try connector.respond(context: context, workspace: workspace)
            let recorded = try appendThread(reply.toThreadEntry())
            replies.append(recorded)
            if let proposal = reply.proposal {
                proposals.append(proposal)
            }
        }
        return PostResult(user: user, replies: replies, proposals: proposals)
    }

    @discardableResult
    func decide(_ decision: String) throws -> ThreadEntry {
        try requireInit()
        let decision = decision.trimmingCharacters(in: .whitespacesAndNewlines)
        if decision.isEmpty { throw WorkspaceError.emptyDecision }
        let ts = TimeStamp.now()
        try FilePaths.appendText(decisionsPath, "\n## \(ts)\n\n\(decision)\n")
        return try appendThread(ThreadEntry(id: 0, type: "decision", ts: ts, decision: decision))
    }

    // MARK: Proposals

    func listProposals(status: String? = nil) throws -> [Proposal] {
        try requireInit()
        return try proposals.list(status: status)
    }

    func pendingCount() throws -> Int {
        try listProposals(status: "pending").count
    }

    @discardableResult
    func approveProposal(_ proposalId: Int) throws -> Proposal {
        try requireInit()
        let pending = try proposals.get(proposalId)
        if pending.status != "pending" {
            throw WorkspaceError.proposalAlreadyResolved(proposalId, pending.status)
        }
        let (target, rel) = try ProposalStore.resolveSharedTarget(root: root, relPath: pending.relPath)
        if pending.mode == "append" {
            try FilePaths.appendText(target, pending.content)
        } else {
            try FilePaths.writeText(target, pending.content)
        }
        let record = try proposals.resolve(proposalId: proposalId, status: "approved")
        _ = try appendThread(
            ThreadEntry(
                id: 0,
                type: "approval",
                ts: TimeStamp.now(),
                agentId: record.agentId,
                proposalId: record.id,
                relPath: rel,
                mode: pending.mode,
                summary: record.summary
            )
        )
        return record
    }

    @discardableResult
    func rejectProposal(_ proposalId: Int, reason: String = "") throws -> Proposal {
        try requireInit()
        let record = try proposals.resolve(proposalId: proposalId, status: "rejected", reason: reason)
        _ = try appendThread(
            ThreadEntry(
                id: 0,
                type: "rejection",
                ts: TimeStamp.now(),
                agentId: record.agentId,
                proposalId: record.id,
                relPath: record.relPath,
                mode: record.mode,
                summary: record.summary,
                reason: reason
            )
        )
        return record
    }

    // MARK: Files

    func safeUnder(base: URL, relPath: String) throws -> URL {
        let rel = relPath.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/")
        let baseResolved = FilePaths.resolve(base)
        if rel.isEmpty || rel == "." { return baseResolved }
        if rel.hasPrefix("/") || rel.hasPrefix("~") || (rel as NSString).isAbsolutePath {
            throw WorkspaceError.pathEscapesRoot(rel)
        }
        let parts = rel.split(separator: "/").map(String.init)
        if parts.contains("..") {
            throw WorkspaceError.pathEscapesRoot(rel)
        }
        var target = baseResolved
        for part in parts where part != "." {
            target.appendPathComponent(part)
        }
        target = FilePaths.resolve(target)
        guard FilePaths.isInside(target, root: baseResolved) else {
            throw WorkspaceError.pathEscapesRoot(rel)
        }
        return target
    }

    func listFileEntries(scope: String, agentId: String? = nil) throws -> [FileEntry] {
        try requireInit()
        let base: URL
        if scope == "shared" {
            base = FilePaths.resolve(shared)
        } else if scope == "agent" {
            guard let agentId else { throw WorkspaceError.invalidAgentID("") }
            let id = try AgentID.validate(agentId)
            base = FilePaths.resolve(agentsDir.appendingPathComponent(id, isDirectory: true))
            guard FilePaths.isInside(base, root: FilePaths.resolve(agentsDir)) else {
                throw WorkspaceError.pathEscapesRoot(id)
            }
        } else {
            throw WorkspaceError.invalidProposal("scope must be 'shared' or 'agent'")
        }
        guard FilePaths.exists(base) else { return [] }
        return FilePaths.listFilesRecursively(base).map { url in
            let rel = String(url.path.dropFirst(FilePaths.resolve(base).path.count))
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return FileEntry(path: rel, size: FilePaths.fileSize(url))
        }
    }

    func readFile(scope: String, relPath: String, agentId: String? = nil) throws -> String {
        try requireInit()
        let base: URL
        if scope == "shared" {
            base = shared
        } else if scope == "agent" {
            guard let agentId else { throw WorkspaceError.invalidAgentID("") }
            base = agentsDir.appendingPathComponent(try AgentID.validate(agentId), isDirectory: true)
        } else {
            throw WorkspaceError.invalidProposal("scope must be 'shared' or 'agent'")
        }
        let target = try safeUnder(base: base, relPath: relPath)
        if !FilePaths.exists(target) {
            throw WorkspaceError.fileNotFound(relPath)
        }
        return try FilePaths.readText(target)
    }
}

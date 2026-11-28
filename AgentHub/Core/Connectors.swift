import Foundation

/// Abstract connector. Real APIs can be plugged in later; this prototype
/// only ships local stubs and never makes network calls.
protocol AgentConnector {
    var agentId: String { get }
    var role: String { get }
    func respond(context: AgentContext, workspace: ScopedWorkspaceView) throws -> AgentReply
}

enum ConnectorFactory {
    static func make(agentId: String, kind: String, role: String) throws -> any AgentConnector {
        let kind = try AgentKind.validate(kind)
        if kind == "http" {
            return HttpAgentConnector(agentId: agentId, role: role)
        }
        return StubConnector(agentId: agentId, role: role, kind: kind)
    }
}

enum WorkspaceReader {
    static func readSharedAndPeers(_ workspace: ScopedWorkspaceView) throws -> (
        threadText: String,
        guidelines: String,
        decisions: String,
        peerNotes: [String: String]
    ) {
        var threadText = ""
        var guidelines = ""
        var decisions = ""
        var peerNotes: [String: String] = [:]

        if try workspace.exists("shared/thread.jsonl") {
            threadText = try workspace.readText("shared/thread.jsonl")
        }
        if try workspace.exists("shared/guidelines.md") {
            guidelines = try workspace.readText("shared/guidelines.md")
        }
        if try workspace.exists("shared/decisions.md") {
            decisions = try workspace.readText("shared/decisions.md")
        }
        if try workspace.exists("agents") {
            for entry in try workspace.listDir("agents") {
                let otherId = entry.lastPathComponent
                let latest = "agents/\(otherId)/notes/latest.md"
                let memory = "agents/\(otherId)/memory.md"
                if try workspace.exists(latest) {
                    peerNotes[otherId] = try workspace.readText(latest)
                } else if try workspace.exists(memory) {
                    peerNotes[otherId] = try workspace.readText(memory)
                }
            }
        }
        return (threadText, guidelines, decisions, peerNotes)
    }

    @discardableResult
    static func writeOwnRecords(
        workspace: ScopedWorkspaceView,
        context: AgentContext,
        content: String,
        kind: String,
        extra: [String: String] = [:]
    ) throws -> (note: String, reply: String) {
        let ts = TimeStamp.fileName()
        let agentId = workspace.agentId
        let noteRel = "agents/\(agentId)/notes/\(ts).md"
        let latestRel = "agents/\(agentId)/notes/latest.md"
        let replyRel = "agents/\(agentId)/replies/\(ts).json"
        let memoryRel = "agents/\(agentId)/memory.md"

        let noteBody = """
        # Note \(ts)

        - agent: \(agentId)
        - kind: \(kind)
        - role: \(context.role.isEmpty ? "(none)" : context.role)
        - time: \(TimeStamp.now())

        ## User message

        \(context.message)

        ## Reply

        \(content)

        """
        try workspace.writeText(noteRel, noteBody)
        try workspace.writeText(latestRel, noteBody)

        let replyJSON = """
        {
          "agent_id": \(jsonString(agentId)),
          "kind": \(jsonString(kind)),
          "ts": \(jsonString(TimeStamp.now())),
          "message": \(jsonString(context.message)),
          "content": \(jsonString(content))
        }

        """
        try workspace.writeText(replyRel, replyJSON)

        var prev = ""
        if try workspace.exists(memoryRel) {
            prev = try workspace.readText(memoryRel)
        }
        let memory = """
        # Memory — \(agentId)

        Last updated: \(TimeStamp.now())

        ## Latest exchange

        **User:** \(context.message)

        **Self:** \(content)

        ---

        \(prev)
        """
        try workspace.writeText(memoryRel, memory)
        return (noteRel, replyRel)
    }

    private static func jsonString(_ value: String) -> String {
        let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
        return String(data: data ?? Data("\"\"".utf8), encoding: .utf8) ?? "\"\""
    }
}

struct StubConnector: AgentConnector {
    let agentId: String
    let role: String
    let kind: String

    init(agentId: String, role: String = "", kind: String = "stub") {
        self.agentId = agentId
        self.role = role
        self.kind = kind.isEmpty ? "stub" : kind
    }

    func respond(context: AgentContext, workspace: ScopedWorkspaceView) throws -> AgentReply {
        let snap = try WorkspaceReader.readSharedAndPeers(workspace)
        let threadLines = snap.threadText.split(whereSeparator: \.isNewline).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let peerIDs = snap.peerNotes.keys.filter { $0 != workspace.agentId }.sorted()
        let peerSummary = peerIDs.isEmpty ? "(none yet)" : peerIDs.joined(separator: ", ")
        var previewBits: [String] = []
        for pid in peerIDs {
            let text = (snap.peerNotes[pid] ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ")
            let clipped = text.count > 120 ? String(text.prefix(120)) : text
            previewBits.append("\(pid): \(clipped)")
        }
        let peersPreview = previewBits.isEmpty ? "(no peer notes yet)" : previewBits.joined(separator: " | ")
        let roleBit = context.role.isEmpty ? "" : " as \(context.role)"
        let content = "[\(kind):\(agentId)\(roleBit)] received: '\(context.message)'. Read shared thread (\(threadLines.count) line(s)) and guidelines. Other agents visible: \(peerSummary). Peer notes: \(peersPreview)."

        let records = try WorkspaceReader.writeOwnRecords(
            workspace: workspace,
            context: context,
            content: content,
            kind: kind
        )
        return AgentReply(
            agentId: agentId,
            content: content,
            kind: kind,
            notePath: records.note,
            replyPath: records.reply,
            proposal: nil
        )
    }
}

/// Skeleton for a future HTTP backend. `live` is unused and no request is sent.
struct HttpAgentConnector: AgentConnector {
    let agentId: String
    let role: String
    let endpoint: String?
    let live: Bool

    init(agentId: String, role: String = "", endpoint: String? = nil, live: Bool = false) {
        self.agentId = agentId
        self.role = role
        self.endpoint = endpoint
        self.live = live
    }

    func respond(context: AgentContext, workspace: ScopedWorkspaceView) throws -> AgentReply {
        if live {
            throw WorkspaceError.invalidProposal(
                "HttpAgentConnector.live is disabled in this prototype; no outbound HTTP calls are made."
            )
        }
        let snap = try WorkspaceReader.readSharedAndPeers(workspace)
        let peerIDs = snap.peerNotes.keys.filter { $0 != workspace.agentId }.sorted()
        let content = "[http-skeleton:\(agentId)] no outbound HTTP call was made. Set endpoint and implement the hook later to plug in a real API. User said: '\(context.message)'. Peers visible: \(peerIDs.isEmpty ? "(none)" : peerIDs.joined(separator: ", "))."

        let records = try WorkspaceReader.writeOwnRecords(
            workspace: workspace,
            context: context,
            content: content,
            kind: "http"
        )
        return AgentReply(
            agentId: agentId,
            content: content,
            kind: "http",
            notePath: records.note,
            replyPath: records.reply,
            proposal: nil
        )
    }
}

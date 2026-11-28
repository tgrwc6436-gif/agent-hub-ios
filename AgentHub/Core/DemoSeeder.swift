import Foundation

/// Pre-seeds a short, chat-like demo (Grok / Claude / Muse) with no hanging
/// pending approvals, so first launch feels like a conversation.
enum DemoSeeder {
    static let markerName = ".demo_seeded"
    static let versionMarkerName = ".demo_seeded_v2"
    static let conversationVersion = "2"

    static let legacyUserMessage = "设计一个共享的智能体工作区。"
    static let legacyDecision = "采用按目录隔离的权限模型，共享区写入须经用户审批。"

    static func needsSeed(_ hub: Hub) -> Bool {
        let marker = hub.root.appendingPathComponent(markerName)
        if FilePaths.exists(marker) { return false }
        let agents = (try? hub.listAgents()) ?? []
        let thread = (try? hub.thread()) ?? []
        return agents.isEmpty && thread.isEmpty
    }

    /// Fresh seed, or a one-time migration off the old approval-heavy demo.
    static func prepare(_ hub: Hub) throws {
        if needsSeed(hub) {
            try seed(hub)
            return
        }
        try migrateIfNeeded(hub)
    }

    static func seed(_ hub: Hub) throws {
        try hub.initialize()
        if (try hub.listAgents()).isEmpty {
            try hub.addAgent("grok", kind: "grok", role: "research")
            try hub.addAgent("claude", kind: "claude", role: "review")
            try hub.addAgent("muse", kind: "muse", role: "notes")
        }
        if (try hub.thread()).isEmpty {
            try writeConversation(hub)
        }
        try writeMarkers(hub)
    }

    static func migrateIfNeeded(_ hub: Hub) throws {
        let versionMarker = hub.root.appendingPathComponent(versionMarkerName)
        if FilePaths.exists(versionMarker) { return }

        let thread = (try? hub.thread()) ?? []
        let userMessages = thread.filter { $0.type == "user" }.compactMap(\.message)
        let agentIDs = Set(((try? hub.listAgents()) ?? []).map(\.id))
        let onlyDemoAgents = !agentIDs.isEmpty && agentIDs.isSubset(of: ["grok", "claude", "muse"])
        let extraUser = userMessages.contains { $0 != legacyUserMessage }
        let isPureLegacyDemo = onlyDemoAgents && !extraUser && (
            userMessages.isEmpty || userMessages == [legacyUserMessage]
        )

        if isPureLegacyDemo {
            try resetLegacyDemo(hub)
            try seed(hub)
            return
        }

        try dismissDemoPendingProposals(hub)
        try FilePaths.writeText(versionMarker, "migrated \(TimeStamp.now())\n")
    }

    private static func writeConversation(_ hub: Hub) throws {
        // Append thread entries directly. `hub.post` would invoke stub connectors
        // and (historically) leave pending approval cards on first launch.
        _ = try hub.appendThread(userEntry("先认识一下，我们之后就在这里一起聊。"))
        _ = try hub.appendThread(agentEntry(
            id: "grok",
            kind: "grok",
            text: "好。我是 Grok，之后可以帮你查资料、把问题理清楚。"
        ))
        _ = try hub.appendThread(agentEntry(
            id: "claude",
            kind: "claude",
            text: "我是 Claude。你把想法说出来就行，需要我看的时候叫我一声。"
        ))
        _ = try hub.appendThread(agentEntry(
            id: "muse",
            kind: "muse",
            text: "我是 Muse。想记下什么，跟我说就好。"
        ))
    }

    private static func resetLegacyDemo(_ hub: Hub) throws {
        try FilePaths.writeText(hub.threadPath, "")
        try FilePaths.writeText(
            hub.proposals.path,
            JSONUtil.encodePretty(ProposalFile(nextId: 1, proposals: []))
        )
        try FilePaths.writeText(hub.summaryPath, Hub.defaultSummary)
        try FilePaths.writeText(hub.decisionsPath, Hub.defaultDecisions)
        let fm = FileManager.default
        try? fm.removeItem(at: hub.root.appendingPathComponent(markerName))
        try? fm.removeItem(at: hub.root.appendingPathComponent(versionMarkerName))
    }

    /// Silently resolve leftover stub approval cards without adding rejection
    /// events to the conversation the user already has.
    private static func dismissDemoPendingProposals(_ hub: Hub) throws {
        let pending = (try? hub.listProposals(status: "pending")) ?? []
        for proposal in pending where isDemoStubProposal(proposal) {
            _ = try? hub.proposals.resolve(
                proposalId: proposal.id,
                status: "rejected",
                reason: "legacy demo cleanup"
            )
        }
    }

    static func isDemoStubProposal(_ proposal: Proposal) -> Bool {
        let summary = proposal.summary
        if summary.contains("shared/summary.md") { return true }
        if summary.contains("提议将本轮摘要") { return true }
        if summary.contains("HTTP 骨架") { return true }
        if proposal.relPath == "summary.md" && summary.contains("提议") { return true }
        return false
    }

    private static func writeMarkers(_ hub: Hub) throws {
        try FilePaths.writeText(
            hub.root.appendingPathComponent(markerName),
            "seeded \(TimeStamp.now())\n"
        )
        try FilePaths.writeText(
            hub.root.appendingPathComponent(versionMarkerName),
            "conversation \(conversationVersion) \(TimeStamp.now())\n"
        )
    }

    private static func userEntry(_ text: String) -> ThreadEntry {
        ThreadEntry(id: 0, type: "user", ts: TimeStamp.now(), message: text)
    }

    private static func agentEntry(id: String, kind: String, text: String) -> ThreadEntry {
        ThreadEntry(id: 0, type: "agent", ts: TimeStamp.now(), content: text, agentId: id, kind: kind)
    }
}

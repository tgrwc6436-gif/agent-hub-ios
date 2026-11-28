import XCTest
@testable import AgentHub

final class AgentHubTests: XCTestCase {
    var root: URL!
    var hub: Hub!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("agent-hub-ios-\(UUID().uuidString)", isDirectory: true)
        hub = Hub(root: root)
        try hub.initialize()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testAddAgentsGrokClaudeMuse() throws {
        let grok = try hub.addAgent("grok", kind: "grok", role: "research")
        let claude = try hub.addAgent("claude", kind: "claude", role: "review")
        let muse = try hub.addAgent("muse", kind: "muse", role: "notes")
        XCTAssertEqual(try hub.listAgents().map(\.id), ["grok", "claude", "muse"])
        XCTAssertEqual(grok.kind, "grok")
        XCTAssertEqual(claude.kind, "claude")
        XCTAssertEqual(muse.kind, "muse")
        for agentId in ["grok", "claude", "muse"] {
            let own = root.appendingPathComponent("agents/\(agentId)", isDirectory: true)
            XCTAssertTrue(FileManager.default.fileExists(atPath: own.appendingPathComponent("memory.md").path))
            var isDir: ObjCBool = false
            XCTAssertTrue(FileManager.default.fileExists(atPath: own.appendingPathComponent("notes").path, isDirectory: &isDir) && isDir.boolValue)
            XCTAssertTrue(FileManager.default.fileExists(atPath: own.appendingPathComponent("replies").path, isDirectory: &isDir) && isDir.boolValue)
        }
        XCTAssertThrowsError(try hub.addAgent("grok", kind: "grok")) { error in
            XCTAssertEqual(error as? WorkspaceError, .agentExists("grok"))
        }
    }

    func testPostMessageProducesUnifiedThreadReplies() throws {
        try hub.addAgent("grok", kind: "grok")
        try hub.addAgent("claude", kind: "claude")
        try hub.addAgent("muse", kind: "muse")
        let result = try hub.post("Design a shared agent workspace.")
        XCTAssertEqual(result.user.type, "user")
        XCTAssertEqual(result.user.message, "Design a shared agent workspace.")
        XCTAssertEqual(result.replies.count, 3)
        XCTAssertEqual(result.replies.map(\.agentId), ["grok", "claude", "muse"])
        XCTAssertEqual(try hub.thread().map(\.type), ["user", "agent", "agent", "agent"])
        XCTAssertTrue(result.replies.allSatisfy { $0.content?.contains("Design a shared agent workspace.") == true })
        let claude = result.replies.first { $0.agentId == "claude" }
        XCTAssertTrue(claude?.content?.contains("grok") == true)
        let muse = result.replies.first { $0.agentId == "muse" }
        XCTAssertTrue(muse?.content?.contains("grok") == true)
        XCTAssertTrue(muse?.content?.contains("claude") == true)
        XCTAssertEqual(result.proposals.count, 0)
        XCTAssertEqual(try hub.listProposals(status: "pending").count, 0)
    }

    func testAgentCanWriteInsideOwnDirectory() throws {
        try hub.addAgent("grok", kind: "grok")
        let grok = try hub.view(for: "grok")
        let path = try grok.writeText("agents/grok/notes/own.md", "hello from grok")
        XCTAssertEqual(try String(contentsOf: path, encoding: .utf8), "hello from grok")
        try grok.appendText(grok.ownPath("notes", "own.md"), "\nmore")
        XCTAssertTrue(try grok.readText("agents/grok/notes/own.md").contains("more"))
        try grok.mkdir("agents/grok/notes/subdir")
        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("agents/grok/notes/subdir").path, isDirectory: &isDir) && isDir.boolValue)
        let connector = StubConnector(agentId: "grok", role: "research", kind: "grok")
        let reply = try connector.respond(
            context: AgentContext(message: "ping", thread: try hub.thread(), agentId: "grok", role: "research", agents: ["grok"]),
            workspace: grok
        )
        XCTAssertNotNil(reply.notePath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(reply.notePath!).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(reply.replyPath!).path))
    }

    func testAgentCannotWriteSharedOrAnotherAgentDir() throws {
        try hub.addAgent("grok", kind: "grok")
        try hub.addAgent("claude", kind: "claude")
        let grok = try hub.view(for: "grok")
        XCTAssertThrowsError(try grok.writeText("shared/hack.md", "nope"))
        XCTAssertThrowsError(try grok.writeText("shared/thread.jsonl", "tamper"))
        XCTAssertThrowsError(try grok.writeText("shared/decisions.md", "tamper"))
        XCTAssertThrowsError(try grok.appendText("shared/guidelines.md", "tamper"))
        XCTAssertThrowsError(try grok.writeText("shared/summary.md", "tamper"))
        XCTAssertThrowsError(try grok.writeText("agents/claude/notes/stolen.md", "nope"))
        XCTAssertThrowsError(try grok.writeText("agents/claude/memory.md", "nope"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("shared/hack.md").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("agents/claude/notes/stolen.md").path))
    }

    func testPathTraversalWritesAreRejected() throws {
        try hub.addAgent("grok", kind: "grok")
        try hub.addAgent("claude", kind: "claude")
        let grok = try hub.view(for: "grok")
        XCTAssertThrowsError(try grok.writeText("agents/grok/../../shared/pwned.md", "nope"))
        XCTAssertThrowsError(try grok.writeText("agents/grok/../claude/notes/pwned.md", "nope"))
        XCTAssertThrowsError(try grok.writeText(root.appendingPathComponent("shared/abs.md").path, "nope"))
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("agent-hub-ios-outside.md")
        try? FileManager.default.removeItem(at: outside)
        XCTAssertThrowsError(try grok.writeText(outside.path, "nope"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("shared/pwned.md").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("agents/claude/notes/pwned.md").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: outside.path))
    }

    func testAgentsCanReadSharedAndOtherOutputs() throws {
        try hub.addAgent("grok", kind: "grok")
        try hub.addAgent("claude", kind: "claude")
        _ = try hub.post("First hello")
        let grok = try hub.view(for: "grok")
        XCTAssertTrue(try grok.readText("shared/thread.jsonl").contains("First hello"))
        XCTAssertTrue(try grok.readText("shared/guidelines.md").lowercased().contains("write only"))
        XCTAssertTrue(try grok.readText("shared/decisions.md").contains("Decisions"))
        XCTAssertTrue(try grok.readText("agents/claude/notes/latest.md").contains("First hello"))
        XCTAssertTrue(try grok.exists("agents/claude/memory.md"))
        XCTAssertFalse(try grok.listDir("agents/claude/replies").isEmpty)
    }

    func testProposeSharedWriteDoesNotTouchShared() throws {
        try hub.addAgent("grok", kind: "grok")
        let before = try String(contentsOf: root.appendingPathComponent("shared/summary.md"), encoding: .utf8)
        let view = try hub.view(for: "grok")
        let prop = try view.proposeSharedWrite(
            relPath: "summary.md",
            content: "\n## proposed\n\nhello public\n",
            summary: "update the shared summary",
            mode: "append"
        )
        XCTAssertEqual(prop.status, "pending")
        XCTAssertEqual(prop.agentId, "grok")
        XCTAssertEqual(prop.relPath, "summary.md")
        XCTAssertEqual(prop.mode, "append")
        let after = try String(contentsOf: root.appendingPathComponent("shared/summary.md"), encoding: .utf8)
        XCTAssertEqual(before, after)
        XCTAssertEqual(try hub.listProposals(status: "pending").count, 1)
    }

    func testProposalPathTraversalAndProtectedFilesAreRejected() throws {
        try hub.addAgent("grok", kind: "grok")
        let view = try hub.view(for: "grok")
        let badPaths = [
            "../agents/claude/hack.md",
            "foo/../../shared/thread.jsonl",
            "/tmp/outside.md",
            "shared/../agents/grok/x.md",
            "thread.jsonl",
            "decisions.md",
            "shared/thread.jsonl",
            ""
        ]
        for rel in badPaths {
            XCTAssertThrowsError(try view.proposeSharedWrite(relPath: rel, content: "x", summary: "bad path", mode: "write"), "should reject \(rel)")
        }
        XCTAssertTrue(try hub.listProposals().isEmpty)
    }

    func testRejectingProposalLeavesSharedUntouched() throws {
        try hub.addAgent("grok", kind: "grok")
        let shared = root.appendingPathComponent("shared", isDirectory: true)
        var snapshot: [String: String] = [:]
        for file in FilePaths.listFilesRecursively(shared) {
            snapshot[file.lastPathComponent] = try String(contentsOf: file, encoding: .utf8)
        }
        let prop = try hub.view(for: "grok").proposeSharedWrite(
            relPath: "summary.md",
            content: "SHOULD NOT APPEAR",
            summary: "reject me",
            mode: "append"
        )
        let record = try hub.rejectProposal(prop.id, reason: "not needed")
        XCTAssertEqual(record.status, "rejected")
        for file in FilePaths.listFilesRecursively(shared) where file.lastPathComponent != "thread.jsonl" {
            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), snapshot[file.lastPathComponent])
        }
        let summary = try String(contentsOf: root.appendingPathComponent("shared/summary.md"), encoding: .utf8)
        XCTAssertFalse(summary.contains("SHOULD NOT APPEAR"))
        XCTAssertEqual(try hub.thread().last?.type, "rejection")
        XCTAssertEqual(try hub.thread().last?.proposalId, prop.id)
    }

    func testApprovingProposalWritesSharedAndLogsThread() throws {
        try hub.addAgent("grok", kind: "grok")
        let prop = try hub.view(for: "grok").proposeSharedWrite(
            relPath: "summary.md",
            content: "\n## approved digest\n\npublic text\n",
            summary: "append a digest",
            mode: "append"
        )
        let record = try hub.approveProposal(prop.id)
        XCTAssertEqual(record.status, "approved")
        let text = try String(contentsOf: root.appendingPathComponent("shared/summary.md"), encoding: .utf8)
        XCTAssertTrue(text.contains("public text"))
        let last = try hub.thread().last
        XCTAssertEqual(last?.type, "approval")
        XCTAssertEqual(last?.proposalId, prop.id)
        XCTAssertEqual(last?.relPath, "summary.md")
        XCTAssertThrowsError(try hub.approveProposal(prop.id))
    }

    func testProtectedFilesCannotBeProposed() throws {
        try hub.addAgent("grok", kind: "grok")
        let view = try hub.view(for: "grok")
        XCTAssertThrowsError(try view.proposeSharedWrite(relPath: "thread.jsonl", content: "x", summary: "no", mode: "write"))
        XCTAssertThrowsError(try view.proposeSharedWrite(relPath: "decisions.md", content: "x", summary: "no", mode: "append"))
        XCTAssertThrowsError(try view.proposeSharedWrite(relPath: "shared/decisions.md", content: "x", summary: "no", mode: "write"))
    }


    private func seedLegacyStubProposals() throws {
        for agentId in ["grok", "claude", "muse"] {
            _ = try hub.view(for: agentId).proposeSharedWrite(
                relPath: "summary.md",
                content: "\n## digest from \(agentId)\n",
                summary: "\(agentId) 提议将本轮摘要追加到 shared/summary.md",
                mode: "append"
            )
        }
    }

    func testDemoSeederStartsWithConversationAndNoPending() throws {
        try DemoSeeder.seed(hub)
        XCTAssertEqual(try hub.listAgents().map(\.id), ["grok", "claude", "muse"])
        let thread = try hub.thread()
        XCTAssertEqual(thread.map(\.type), ["user", "agent", "agent", "agent"])
        XCTAssertEqual(thread.first?.message, "先认识一下，我们之后就在这里一起聊。")
        XCTAssertEqual(thread.map(\.agentId), [nil, "grok", "claude", "muse"])
        XCTAssertEqual(try hub.listProposals().count, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(DemoSeeder.versionMarkerName).path))
    }

    func testDemoSeederMigratesLegacyWorkspace() throws {
        try hub.addAgent("grok", kind: "grok", role: "research")
        try hub.addAgent("claude", kind: "claude", role: "review")
        try hub.addAgent("muse", kind: "muse", role: "notes")
        _ = try hub.post(DemoSeeder.legacyUserMessage)
        _ = try hub.decide(DemoSeeder.legacyDecision)
        try seedLegacyStubProposals()
        let pending = try hub.listProposals(status: "pending")
        if let first = pending.first {
            _ = try hub.approveProposal(first.id)
        }
        try FilePaths.writeText(root.appendingPathComponent(DemoSeeder.markerName), "seeded legacy\n")
        XCTAssertGreaterThan((try hub.listProposals(status: "pending")).count, 0)

        try DemoSeeder.prepare(hub)

        let thread = try hub.thread()
        XCTAssertEqual(thread.map(\.type), ["user", "agent", "agent", "agent"])
        XCTAssertEqual(thread.first?.message, "先认识一下，我们之后就在这里一起聊。")
        XCTAssertFalse(thread.contains { $0.type == "decision" || $0.type == "approval" })
        XCTAssertEqual(try hub.listProposals(status: "pending").count, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(DemoSeeder.versionMarkerName).path))
    }

    func testDemoSeederPreservesUserMessagesAndDismissesPending() throws {
        try hub.addAgent("grok", kind: "grok", role: "research")
        try hub.addAgent("claude", kind: "claude", role: "review")
        try hub.addAgent("muse", kind: "muse", role: "notes")
        _ = try hub.post(DemoSeeder.legacyUserMessage)
        _ = try hub.decide(DemoSeeder.legacyDecision)
        try seedLegacyStubProposals()
        _ = try hub.appendThread(
            ThreadEntry(id: 0, type: "user", ts: TimeStamp.now(), message: "这是我后来补的一句话")
        )
        try FilePaths.writeText(root.appendingPathComponent(DemoSeeder.markerName), "seeded legacy\n")
        XCTAssertGreaterThan((try hub.listProposals(status: "pending")).count, 0)

        try DemoSeeder.prepare(hub)

        let userMessages = try hub.thread().filter { $0.type == "user" }.compactMap(\.message)
        XCTAssertTrue(userMessages.contains("这是我后来补的一句话"))
        XCTAssertTrue(userMessages.contains(DemoSeeder.legacyUserMessage))
        XCTAssertEqual(try hub.listProposals(status: "pending").count, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(DemoSeeder.versionMarkerName).path))
    }
}

import Foundation
import SwiftUI
import UIKit

/// UI-facing store around the on-device `Hub`. All mutations refresh published state.
/// Core permission logic stays inside `Hub` / `ScopedWorkspaceView`.
@MainActor
final class HubStore: ObservableObject {
    @Published var thread: [ThreadEntry] = []
    @Published var agents: [AgentRecord] = []
    @Published var proposals: [Proposal] = []
    @Published var sharedFiles: [FileEntry] = []
    @Published var errorMessage: String?
    @Published var selectedAgentID: String?
    /// `nil` means the full conversation (全部智能体).
    @Published var conversationFocus: String?

    let hub: Hub

    var pendingCount: Int {
        proposals.filter { $0.status == "pending" }.count
    }

    var pendingProposals: [Proposal] {
        proposals.filter { $0.status == "pending" }
    }

    var proposalHistory: [Proposal] {
        proposals.filter { $0.status != "pending" }.reversed()
    }

    var visibleSharedFiles: [FileEntry] {
        sharedFiles.filter { $0.path.lowercased() != "thread.jsonl" }
    }

    var focusedThread: [ThreadEntry] {
        guard let focus = conversationFocus else { return thread }
        return thread.filter { entry in
            switch entry.type {
            case "user", "decision":
                return true
            case "agent", "approval", "rejection":
                return entry.agentId == focus
            default:
                return true
            }
        }
    }

    var focusedPending: [Proposal] {
        guard let focus = conversationFocus else { return pendingProposals }
        return pendingProposals.filter { $0.agentId == focus }
    }

    var focusTitle: String {
        if let focus = conversationFocus {
            return MuseCopy.displayName(for: focus)
        }
        return "全部智能体"
    }

    init(hub: Hub? = nil, seedIfNeeded: Bool = true) {
        if let hub {
            self.hub = hub
        } else {
            self.hub = Hub(root: Hub.defaultRoot())
        }
        do {
            try self.hub.initialize()
            if seedIfNeeded {
                try DemoSeeder.prepare(self.hub)
            }
            try refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refresh() throws {
        thread = try hub.thread()
        agents = try hub.listAgents()
        proposals = try hub.listProposals()
        sharedFiles = try hub.listFileEntries(scope: "shared")
        if let selected = selectedAgentID, !agents.contains(where: { $0.id == selected }) {
            selectedAgentID = agents.first?.id
        }
        if let focus = conversationFocus, !agents.contains(where: { $0.id == focus }) {
            conversationFocus = nil
        }
    }

    func run(_ work: () throws -> Void) {
        do {
            try work()
            try refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func post(_ message: String) {
        run { _ = try hub.post(message) }
    }

    func decide(_ decision: String) {
        run { _ = try hub.decide(decision) }
    }

    func addAgent(id: String, kind: String, role: String) {
        run {
            _ = try hub.addAgent(id, kind: kind, role: role)
            selectedAgentID = id
        }
    }

    func approve(_ id: Int) {
        run { _ = try hub.approveProposal(id) }
    }

    func reject(_ id: Int, reason: String = "") {
        run { _ = try hub.rejectProposal(id, reason: reason) }
    }

    func agent(for id: String) -> AgentRecord? {
        agents.first { $0.id == id }
    }

    func kind(for id: String) -> String? {
        agent(for: id)?.kind
    }

    func agentFiles(_ agentId: String) -> [FileEntry] {
        (try? hub.listFileEntries(scope: "agent", agentId: agentId)) ?? []
    }

    /// Notes and memory only — skip raw reply JSON in the reader UI.
    func readableAgentFiles(_ agentId: String) -> [FileEntry] {
        agentFiles(agentId).filter { file in
            let path = file.path.lowercased()
            if path.hasPrefix("replies/") { return false }
            return path.hasSuffix(".md") || path == "memory.md"
        }
    }

    func readShared(_ path: String) throws -> String {
        try hub.readFile(scope: "shared", relPath: path)
    }

    func readAgent(_ agentId: String, path: String) throws -> String {
        try hub.readFile(scope: "agent", relPath: path, agentId: agentId)
    }

    func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }
}

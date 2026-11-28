import Foundation

struct AgentRecord: Codable, Identifiable, Hashable, Equatable {
    var id: String
    var kind: String
    var role: String
    var createdAt: String
    var endpoint: String?
    var authConfigured: Bool?

    enum CodingKeys: String, CodingKey {
        case id, kind, role, endpoint
        case createdAt = "created_at"
        case authConfigured = "auth_configured"
    }
}

struct ThreadEntry: Codable, Identifiable, Equatable {
    var id: Int
    var type: String
    var ts: String
    var message: String?
    var content: String?
    var decision: String?
    var agentId: String?
    var kind: String?
    var notePath: String?
    var replyPath: String?
    var proposalId: Int?
    var relPath: String?
    var mode: String?
    var summary: String?
    var reason: String?

    enum CodingKeys: String, CodingKey {
        case id, type, ts, message, content, decision, kind, mode, summary, reason
        case agentId = "agent_id"
        case notePath = "note_path"
        case replyPath = "reply_path"
        case proposalId = "proposal_id"
        case relPath = "rel_path"
    }
}

struct Proposal: Codable, Identifiable, Equatable {
    var id: Int
    var agentId: String
    var relPath: String
    var mode: String
    var content: String
    var summary: String
    var status: String
    var createdAt: String
    var resolvedAt: String?
    var reason: String

    enum CodingKeys: String, CodingKey {
        case id, mode, content, summary, status, reason
        case agentId = "agent_id"
        case relPath = "rel_path"
        case createdAt = "created_at"
        case resolvedAt = "resolved_at"
    }
}

struct FileEntry: Identifiable, Hashable, Equatable {
    var path: String
    var size: Int
    var id: String { path }
}

struct AgentReply: Equatable {
    var agentId: String
    var content: String
    var kind: String
    var notePath: String?
    var replyPath: String?
    var proposal: Proposal?

    func toThreadEntry() -> ThreadEntry {
        ThreadEntry(
            id: 0,
            type: "agent",
            ts: TimeStamp.now(),
            content: content,
            agentId: agentId,
            kind: kind,
            notePath: notePath,
            replyPath: replyPath,
            proposalId: proposal?.id
        )
    }
}

struct AgentContext {
    var message: String
    var thread: [ThreadEntry]
    var agentId: String
    var role: String
    var agents: [String]
}

struct PostResult: Equatable {
    var user: ThreadEntry
    var replies: [ThreadEntry]
    var proposals: [Proposal]
}

/// Registry stored at workspace/hub.json. The array preserves add-order
/// so agents are invoked sequentially the same way they were registered.
struct RegistryFile: Codable, Equatable {
    var agents: [AgentRecord]
}

struct ProposalFile: Codable, Equatable {
    var nextId: Int
    var proposals: [Proposal]

    enum CodingKeys: String, CodingKey {
        case proposals
        case nextId = "next_id"
    }
}

enum JSONUtil {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    static let pretty: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static let decoder = JSONDecoder()

    static func encodePretty<T: Encodable>(_ value: T) throws -> String {
        let data = try pretty.encode(value)
        var text = String(data: data, encoding: .utf8) ?? "{}"
        if !text.hasSuffix("\n") { text += "\n" }
        return text
    }

    static func encodeLine<T: Encodable>(_ value: T) throws -> String {
        let data = try encoder.encode(value)
        return (String(data: data, encoding: .utf8) ?? "{}") + "\n"
    }

    static func decode<T: Decodable>(_ type: T.Type, from text: String) throws -> T {
        guard let data = text.data(using: .utf8) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "not utf-8"))
        }
        return try decoder.decode(type, from: data)
    }
}

import Foundation

/// Errors for path isolation, proposals, and hub operations.
enum WorkspaceError: Error, LocalizedError, Equatable {
    case invalidAgentID(String)
    case pathEscapesRoot(String)
    case readDenied(String)
    case writeDenied(agentID: String, ownDir: String)
    case notInitialized(String)
    case agentExists(String)
    case unknownKind(String)
    case emptyMessage
    case emptyDecision
    case invalidProposal(String)
    case proposalNotFound(Int)
    case proposalAlreadyResolved(Int, String)
    case fileNotFound(String)
    case notADirectory(String)

    var errorDescription: String? {
        switch self {
        case .invalidAgentID(let id):
            return "无效的智能体 ID：\(id)"
        case .pathEscapesRoot(let path):
            return "路径越出工作区：\(path)"
        case .readDenied(let path):
            return "禁止读取该路径：\(path)"
        case .writeDenied(let agentID, let ownDir):
            return "禁止写入：智能体 \(agentID) 只能写入 \(ownDir)"
        case .notInitialized(let root):
            return "工作区尚未初始化：\(root)"
        case .agentExists(let id):
            return "智能体已存在：\(id)"
        case .unknownKind(let kind):
            return "未知的智能体类型：\(kind)"
        case .emptyMessage:
            return "消息不能为空"
        case .emptyDecision:
            return "决策不能为空"
        case .invalidProposal(let reason):
            return reason
        case .proposalNotFound(let id):
            return "找不到提案 #\(id)"
        case .proposalAlreadyResolved(let id, let status):
            return "提案 #\(id) 已经是 \(status) 状态"
        case .fileNotFound(let path):
            return "找不到文件：\(path)"
        case .notADirectory(let path):
            return "不是目录：\(path)"
        }
    }
}

enum TimeStamp {
    static func now() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [
            .withInternetDateTime,
            .withDashSeparatorInDate,
            .withColonSeparatorInTime,
            .withTimeZone
        ]
        formatter.timeZone = TimeZone.current
        return formatter.string(from: Date())
    }

    static func fileName() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        return formatter.string(from: Date())
    }
}

enum AgentKind {
    static let known = ["grok", "claude", "muse", "codex", "http"]

    static func validate(_ raw: String) throws -> String {
        let kind = raw.lowercased()
        guard known.contains(kind) else { throw WorkspaceError.unknownKind(raw) }
        return kind
    }
}

enum AgentID {
    static func validate(_ raw: String) throws -> String {
        if raw.isEmpty { throw WorkspaceError.invalidAgentID(raw) }
        if raw == "." || raw == ".." || raw.hasPrefix(".") {
            throw WorkspaceError.invalidAgentID(raw)
        }
        if raw.count > 64 { throw WorkspaceError.invalidAgentID(raw) }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        if raw.unicodeScalars.contains(where: { !allowed.contains($0) }) {
            throw WorkspaceError.invalidAgentID(raw)
        }
        return raw
    }
}

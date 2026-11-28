import SwiftUI
import UIKit

enum MuseTheme {
    static let bg = Color(red: 0.07, green: 0.07, blue: 0.08)
    static let card = Color(red: 0.12, green: 0.12, blue: 0.14)
    static let pill = Color(red: 0.16, green: 0.16, blue: 0.19)
    static let composer = Color(red: 0.11, green: 0.11, blue: 0.13)
    static let text = Color(red: 0.961, green: 0.961, blue: 0.969)
    static let secondary = Color(red: 0.596, green: 0.596, blue: 0.635)
    static let muted = Color(red: 0.431, green: 0.431, blue: 0.471)
    static let accent = Color(red: 0.290, green: 0.565, blue: 1.0)
    static let accentDeep = Color(red: 0.231, green: 0.510, blue: 0.965)
    static let approve = Color(red: 0.204, green: 0.780, blue: 0.349)
    static let reject = Color(red: 1.0, green: 0.412, blue: 0.380)
    static let pending = Color(red: 0.961, green: 0.620, blue: 0.043)
    static let hairline = Color.white.opacity(0.08)
    static let userBubble = Color(red: 0.16, green: 0.20, blue: 0.30)
    static let decisionTint = Color(red: 0.82, green: 0.69, blue: 0.38)
}

enum MuseCopy {
    static func displayName(for agentId: String) -> String {
        let known: [String: String] = [
            "grok": "Grok",
            "claude": "Claude",
            "muse": "Muse",
            "codex": "Codex"
        ]
        if let name = known[agentId.lowercased()] { return name }
        guard let first = agentId.first else { return agentId }
        return String(first).uppercased() + agentId.dropFirst()
    }

    static func friendlyRole(_ role: String) -> String {
        switch role.lowercased() {
        case "research": return "研究"
        case "review": return "审阅"
        case "notes": return "笔记"
        case "remote": return "远程"
        case "": return ""
        default: return role
        }
    }

    static func documentTitle(_ path: String) -> String {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        switch name.lowercased() {
        case "summary.md": return "共享摘要"
        case "decisions.md": return "决策记录"
        case "guidelines.md": return "协作指引"
        case "thread.jsonl": return "对话记录"
        default:
            return name.replacingOccurrences(of: ".md", with: "")
                .replacingOccurrences(of: ".txt", with: "")
        }
    }

    static func agentBody(_ raw: String, agentName _: String = "") -> String {
        var text = raw
        var proposalLine: String?
        if let range = text.range(of: " 已提交共享写入提案") {
            proposalLine = "我想更新共享摘要，等你确认后再改。"
            text = String(text[..<range.lowerBound])
        } else if let range = text.range(of: "已提交共享写入提案") {
            proposalLine = "我想更新共享摘要，等你确认后再改。"
            text = String(text[..<range.lowerBound])
        }

        let looksLikeStub = text.contains("received:") && (text.contains("Read shared thread") || text.contains("guidelines"))
        if looksLikeStub {
            var parts: [String] = ["我先看过大家刚才的对话。"]
            if let visible = substring(in: text, after: "Other agents visible: ", until: ".") {
                if visible != "(none yet)" && visible != "(none)" {
                    let names = visible.split(separator: ",").map { displayName(for: $0.trimmingCharacters(in: .whitespaces)) }
                    if !names.isEmpty {
                        parts.append("也读到了\(names.joined(separator: "、"))的最新笔记。")
                    }
                }
            }
            if let proposalLine = proposalLine {
                parts.append(proposalLine)
            }
            return parts.joined()
        }

        if text.lowercased().contains("no outbound http") {
            var parts = ["这次没有发出外部请求，我已记下你的话。"]
            if let proposalLine = proposalLine { parts.append(proposalLine) }
            return parts.joined()
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let proposalLine = proposalLine, trimmed.isEmpty { return proposalLine }
        if let proposalLine = proposalLine { return trimmed + "\n\n" + proposalLine }
        return trimmed
    }

    static func approvalBody(_ entry: ThreadEntry) -> String {
        let name = displayName(for: entry.agentId ?? "")
        let doc = documentTitle(entry.relPath ?? "")
        if entry.type == "rejection" {
            var text = "已拒绝 \(name) 更新「\(doc)」。"
            if let reason = entry.reason, !reason.isEmpty {
                text += "\n原因：\(reason)"
            }
            return text
        }
        var text = "已同意 \(name) 更新「\(doc)」。"
        if let summary = entry.summary, !summary.isEmpty {
            let looksStub = summary.contains("shared/summary.md")
                || summary.contains("提议将本轮摘要")
                || summary.contains("HTTP 骨架")
            if !looksStub {
                let friendly = summary.replacingOccurrences(of: "shared/summary.md", with: "共享摘要")
                    .replacingOccurrences(of: "summary.md", with: "共享摘要")
                text += "\n\(friendly)"
            }
        }
        return text
    }

    private static func substring(in text: String, after start: String, until end: String) -> String? {
        guard let startRange = text.range(of: start) else { return nil }
        let rest = text[startRange.upperBound...]
        if let endRange = rest.range(of: end) {
            return String(rest[..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return String(rest).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct AgentAvatar: View {
    let agentId: String
    var kind: String? = nil
    var size: CGFloat = 28

    var body: some View {
        let style = Self.style(for: agentId, kind: kind)
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: style.colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            if let letter = style.letter {
                Text(letter)
                    .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                    .foregroundStyle(style.iconColor)
            } else {
                Image(systemName: style.symbol)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(style.iconColor)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private struct Style {
        var colors: [Color]
        var symbol: String
        var iconColor: Color
        var letter: String?
    }

    private static func style(for agentId: String, kind: String?) -> Style {
        let key = (kind ?? agentId).lowercased()
        let idKey = agentId.lowercased()
        if idKey == "grok" || key == "grok" {
            return Style(
                colors: [Color(red: 0.16, green: 0.17, blue: 0.32), Color(red: 0.42, green: 0.45, blue: 0.58)],
                symbol: "sparkle",
                iconColor: Color(red: 0.86, green: 0.88, blue: 0.94),
                letter: nil
            )
        }
        if idKey == "claude" || key == "claude" {
            return Style(
                colors: [Color(red: 0.72, green: 0.34, blue: 0.22), Color(red: 0.93, green: 0.64, blue: 0.28)],
                symbol: "sun.max.fill",
                iconColor: Color(red: 1.0, green: 0.95, blue: 0.88),
                letter: nil
            )
        }
        if idKey == "muse" || key == "muse" {
            return Style(
                colors: [Color(red: 0.98, green: 0.88, blue: 0.80), Color(red: 0.96, green: 0.70, blue: 0.60)],
                symbol: "face.smiling",
                iconColor: Color(red: 0.45, green: 0.28, blue: 0.22),
                letter: nil
            )
        }
        if idKey == "codex" || key == "codex" {
            return Style(
                colors: [Color(red: 0.15, green: 0.28, blue: 0.30), Color(red: 0.30, green: 0.62, blue: 0.58)],
                symbol: "chevron.left.forwardslash.chevron.right",
                iconColor: Color.white.opacity(0.92),
                letter: nil
            )
        }
        let pair = gradient(for: agentId)
        let letter = String(agentId.prefix(1)).uppercased()
        return Style(colors: [pair.0, pair.1], symbol: "circle", iconColor: .white, letter: letter)
    }

    private static func gradient(for id: String) -> (Color, Color) {
        let palette: [(Color, Color)] = [
            (Color(red: 0.35, green: 0.32, blue: 0.62), Color(red: 0.55, green: 0.48, blue: 0.86)),
            (Color(red: 0.18, green: 0.36, blue: 0.48), Color(red: 0.36, green: 0.66, blue: 0.72)),
            (Color(red: 0.42, green: 0.26, blue: 0.40), Color(red: 0.72, green: 0.42, blue: 0.58)),
            (Color(red: 0.22, green: 0.38, blue: 0.30), Color(red: 0.46, green: 0.68, blue: 0.48))
        ]
        var hash = 0
        for scalar in id.unicodeScalars {
            hash = 31 &* hash &+ Int(scalar.value)
        }
        return palette[abs(hash) % palette.count]
    }
}

struct MuseCard: ViewModifier {
    var borderColor: Color = MuseTheme.hairline

    func body(content: Content) -> some View {
        content
            .background(MuseTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(borderColor, lineWidth: 0.8)
            )
    }
}

struct FileReaderView: View {
    let title: String
    let content: String

    var body: some View {
        ScrollView {
            Text(displayContent)
                .font(.body)
                .foregroundStyle(MuseTheme.text)
                .lineSpacing(5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(20)
        }
        .background(MuseTheme.bg)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(MuseTheme.bg, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private var displayContent: String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = trimmed.components(separatedBy: "\n")
        if let first = lines.first, first.hasPrefix("# ") {
            let heading = String(first.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if heading == title || MuseCopy.documentTitle(heading.lowercased() + ".md") == title {
                return lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return trimmed
    }
}

struct FileListView: View {
    let title: String
    let files: [FileEntry]
    let emptyText: String
    let load: (String) throws -> String

    var body: some View {
        if files.isEmpty {
            Text(emptyText)
                .font(.subheadline)
                .foregroundStyle(MuseTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
        } else {
            ForEach(files) { file in
                NavigationLink {
                    FileReaderView(title: MuseCopy.documentTitle(file.path), content: loadContent(file.path))
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "doc.text")
                            .foregroundStyle(MuseTheme.accent)
                        Text(MuseCopy.documentTitle(file.path))
                            .foregroundStyle(MuseTheme.text)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(MuseTheme.muted)
                    }
                    .frame(minHeight: 44)
                }
            }
        }
    }

    private func loadContent(_ path: String) -> String {
        do {
            return try load(path)
        } catch {
            return "暂时无法打开：\(error.localizedDescription)"
        }
    }
}

import SwiftUI

struct ThreadTimelineView: View {
    let entries: [ThreadEntry]
    let pending: [Proposal]
    let agents: [AgentRecord]
    var onOpenAgent: (String) -> Void
    var onApprove: (Int) -> Void
    var onReject: (Int) -> Void

    /// Chat is the product: only user and agent messages appear in the stream.
    /// Approval, rejection, and decision events stay in the confirmations sheet.
    private var chatEntries: [ThreadEntry] {
        entries.filter { $0.type == "user" || $0.type == "agent" }
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            if chatEntries.isEmpty && pending.isEmpty {
                emptyState
                    .padding(.top, 80)
            }
            ForEach(chatEntries) { entry in
                threadRow(entry)
                    .id("entry-\(entry.id)")
            }
            ForEach(pending) { proposal in
                InlineApprovalCard(
                    proposal: proposal,
                    kind: agents.first(where: { $0.id == proposal.agentId })?.kind,
                    onApprove: { onApprove(proposal.id) },
                    onReject: { onReject(proposal.id) }
                )
                .id("pending-\(proposal.id)")
            }
            Color.clear.frame(height: 4).id("chat-bottom")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(MuseTheme.secondary)
            Text("开始一段对话")
                .font(.title3.weight(.semibold))
                .foregroundStyle(MuseTheme.text)
            Text("写一句你想说的话，大家会一起看到。")
                .font(.subheadline)
                .foregroundStyle(MuseTheme.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }

    @ViewBuilder
    private func threadRow(_ entry: ThreadEntry) -> some View {
        switch entry.type {
        case "user":
            UserBubble(text: entry.message ?? "")
        case "agent":
            AgentMessageRow(
                entry: entry,
                kind: agents.first(where: { $0.id == entry.agentId })?.kind,
                role: agents.first(where: { $0.id == entry.agentId })?.role ?? "",
                onOpen: { if let id = entry.agentId { onOpenAgent(id) } }
            )
        default:
            EmptyView()
        }
    }
}

struct UserBubble: View {
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: 56)
            Text(text)
                .font(.body)
                .foregroundStyle(MuseTheme.text)
                .lineSpacing(4)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(MuseTheme.userBubble, in: UnevenRoundedRectangle(
                    topLeadingRadius: 18,
                    bottomLeadingRadius: 18,
                    bottomTrailingRadius: 6,
                    topTrailingRadius: 18,
                    style: .continuous
                ))
                .textSelection(.enabled)
        }
    }
}

struct AgentMessageRow: View {
    let entry: ThreadEntry
    let kind: String?
    let role: String
    var onOpen: () -> Void

    var body: some View {
        let name = MuseCopy.displayName(for: entry.agentId ?? "")
        HStack(alignment: .bottom, spacing: 8) {
            Button(action: onOpen) {
                AgentAvatar(agentId: entry.agentId ?? "", kind: kind, size: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看\(name)")
            .padding(.bottom, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Button(action: onOpen) {
                        Text(name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MuseTheme.secondary)
                    }
                    .buttonStyle(.plain)
                    if !MuseCopy.friendlyRole(role).isEmpty {
                        Text(MuseCopy.friendlyRole(role))
                            .font(.caption2)
                            .foregroundStyle(MuseTheme.muted)
                    }
                }
                Text(MuseCopy.agentBody(entry.content ?? "", agentName: name))
                    .font(.body)
                    .foregroundStyle(MuseTheme.text)
                    .lineSpacing(5)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(MuseTheme.card, in: UnevenRoundedRectangle(
                        topLeadingRadius: 18,
                        bottomLeadingRadius: 6,
                        bottomTrailingRadius: 18,
                        topTrailingRadius: 18,
                        style: .continuous
                    ))
                    .textSelection(.enabled)
            }
            Spacer(minLength: 48)
        }
    }
}

struct DecisionCard: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(MuseTheme.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }
}

struct SystemEventCard: View {
    let entry: ThreadEntry

    var body: some View {
        Text(MuseCopy.approvalBody(entry))
            .font(.footnote)
            .foregroundStyle(MuseTheme.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }
}

struct InlineApprovalCard: View {
    let proposal: Proposal
    let kind: String?
    var onApprove: () -> Void
    var onReject: () -> Void
    @State private var expanded = false

    var body: some View {
        let name = MuseCopy.displayName(for: proposal.agentId)
        let doc = MuseCopy.documentTitle(proposal.relPath)
        let previewLimit = 180
        let long = proposal.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let needsExpand = long.count > previewLimit
        let summary = visibleSummary(proposal.summary)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                AgentAvatar(agentId: proposal.agentId, kind: kind, size: 28)
                Text("\(name)想更新\(doc)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MuseTheme.text)
                Spacer()
            }

            if let summary, !summary.isEmpty {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(MuseTheme.text)
                    .lineSpacing(3)
            }

            if !long.isEmpty, !looksLikeStubDigest(long) {
                Text(expanded || !needsExpand ? long : String(long.prefix(previewLimit)) + "…")
                    .font(.footnote)
                    .foregroundStyle(MuseTheme.secondary)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if needsExpand {
                    Button(expanded ? "收起" : "展开全文") {
                        withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MuseTheme.accent)
                    .frame(minHeight: 32, alignment: .leading)
                }
            }

            HStack(spacing: 10) {
                Button(action: onReject) {
                    Text("拒绝")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MuseTheme.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(MuseTheme.pill, in: Capsule())
                }
                .buttonStyle(.plain)
                Button(action: onApprove) {
                    Text("同意")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(MuseTheme.approve, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(MuseTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(MuseTheme.hairline, lineWidth: 0.8)
        )
    }

    private func visibleSummary(_ summary: String) -> String? {
        let raw = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { return nil }
        if raw.contains("shared/summary.md") { return nil }
        if raw.contains("提议将本轮摘要") { return nil }
        if raw.contains("HTTP 骨架") { return nil }
        let cleaned = raw
            .replacingOccurrences(of: "shared/summary.md", with: "共享摘要")
            .replacingOccurrences(of: "summary.md", with: "共享摘要")
            .replacingOccurrences(of: "共享区", with: "共享摘要")
            .replacingOccurrences(of: "提案", with: "")
            .replacingOccurrences(of: "写入", with: "")
            .replacingOccurrences(of: "审批", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    private func looksLikeStubDigest(_ content: String) -> Bool {
        content.contains("用户消息：") && content.contains("received:")
    }
}

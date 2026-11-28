import SwiftUI

/// Agent switcher sheet. Type name kept for the Xcode project.
struct AgentsTabView: View {
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    @State private var showAdd = false
    var onOpenNotes: (String) -> Void = { _ in }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    switchRow(
                        title: "全部对话",
                        subtitle: "查看每一位智能体的回复",
                        selected: store.conversationFocus == nil,
                        avatars: { stackedAvatars }
                    ) {
                        store.conversationFocus = nil
                        dismiss()
                    }

                    ForEach(store.agents) { agent in
                        agentRow(agent)
                    }

                    Button {
                        showAdd = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(MuseTheme.accent)
                                .frame(width: 36, height: 36)
                                .background(MuseTheme.pill, in: Circle())
                            Text("添加智能体")
                                .font(.body.weight(.medium))
                                .foregroundStyle(MuseTheme.text)
                            Spacer()
                        }
                        .padding(12)
                        .modifier(MuseCard())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(16)
            }
            .background(MuseTheme.bg)
            .navigationTitle("对话对象")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(MuseTheme.bg, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddAgentSheet { id, kind, role in
                    store.addAgent(id: id, kind: kind, role: role)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(MuseTheme.bg)
        .tint(MuseTheme.accent)
    }

    private var stackedAvatars: some View {
        HStack(spacing: -8) {
            ForEach(Array(store.agents.prefix(3).enumerated()), id: \.element.id) { index, agent in
                AgentAvatar(agentId: agent.id, kind: agent.kind, size: 28)
                    .overlay(Circle().stroke(MuseTheme.card, lineWidth: 1.5))
                    .zIndex(Double(3 - index))
            }
        }
    }

    private func agentRow(_ agent: AgentRecord) -> some View {
        let selected = store.conversationFocus == agent.id
        return VStack(spacing: 0) {
            Button {
                store.conversationFocus = agent.id
                store.selectedAgentID = agent.id
                dismiss()
            } label: {
                switchRow(
                    title: MuseCopy.displayName(for: agent.id),
                    subtitle: MuseCopy.friendlyRole(agent.role).isEmpty ? agent.kind : MuseCopy.friendlyRole(agent.role),
                    selected: selected,
                    avatars: {
                        AgentAvatar(agentId: agent.id, kind: agent.kind, size: 36)
                    }
                )
            }
            .buttonStyle(.plain)

            Button {
                store.selectedAgentID = agent.id
                onOpenNotes(agent.id)
            } label: {
                Text("查看笔记")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MuseTheme.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 60)
                    .padding(.bottom, 12)
                    .padding(.top, 2)
            }
            .buttonStyle(.plain)
        }
        .background(MuseTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(selected ? MuseTheme.accent.opacity(0.5) : MuseTheme.hairline, lineWidth: 0.8)
        )
    }

    private func switchRow<Avatar: View>(
        title: String,
        subtitle: String,
        selected: Bool,
        @ViewBuilder avatars: () -> Avatar,
        action: (() -> Void)? = nil
    ) -> some View {
        let content = HStack(spacing: 12) {
            avatars()
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(MuseTheme.text)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(MuseTheme.secondary)
                }
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(MuseTheme.accent)
            }
        }
        .padding(12)
        .frame(minHeight: 56)

        if let action = action {
            return AnyView(
                Button(action: action) {
                    content
                }
                .buttonStyle(.plain)
                .background(MuseTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(selected ? MuseTheme.accent.opacity(0.5) : MuseTheme.hairline, lineWidth: 0.8)
                )
            )
        }
        return AnyView(content)
    }
}

struct AgentDetailSheet: View {
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    let agent: AgentRecord

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        AgentAvatar(agentId: agent.id, kind: agent.kind, size: 56)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(MuseCopy.displayName(for: agent.id))
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(MuseTheme.text)
                            if !MuseCopy.friendlyRole(agent.role).isEmpty {
                                Text(MuseCopy.friendlyRole(agent.role))
                                    .font(.subheadline)
                                    .foregroundStyle(MuseTheme.secondary)
                            }
                        }
                        Spacer()
                    }
                    .padding(.bottom, 4)

                    let files = store.readableAgentFiles(agent.id)
                    if files.isEmpty {
                        Text("还没有笔记。")
                            .foregroundStyle(MuseTheme.secondary)
                    } else {
                        ForEach(files) { file in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(noteTitle(file.path))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MuseTheme.secondary)
                                Text(noteBody(file.path))
                                    .font(.body)
                                    .foregroundStyle(MuseTheme.text)
                                    .lineSpacing(5)
                                    .textSelection(.enabled)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .modifier(MuseCard())
                        }
                    }
                }
                .padding(16)
            }
            .background(MuseTheme.bg)
            .navigationTitle("笔记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(MuseTheme.bg, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(MuseTheme.bg)
        .tint(MuseTheme.accent)
    }

    private func noteTitle(_ path: String) -> String {
        let last = path.split(separator: "/").last.map(String.init) ?? path
        if last == "memory.md" { return "记忆" }
        if last == "latest.md" { return "最新笔记" }
        if last.hasSuffix(".md") { return "笔记" }
        return "记录"
    }

    private func noteBody(_ path: String) -> String {
        do {
            let raw = try store.readAgent(agent.id, path: path)
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return "暂时无法打开这篇笔记。"
        }
    }
}

struct AddAgentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var agentID = ""
    @State private var kind = "grok"
    @State private var role = ""

    var onAdd: (String, String, String) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                labeledField("名字") {
                    TextField(
                        "",
                        text: $agentID,
                        prompt: Text("例如 muse").foregroundStyle(MuseTheme.muted)
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(MuseTheme.text)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("类型")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MuseTheme.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(AgentKind.known, id: \.self) { item in
                            let label = item == "http" ? "HTTP" : MuseCopy.displayName(for: item)
                            Button {
                                kind = item
                            } label: {
                                Text(label)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(kind == item ? Color.white : MuseTheme.text)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(kind == item ? MuseTheme.accent : MuseTheme.pill, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    }
                }
                labeledField("角色（可选）") {
                    TextField(
                        "",
                        text: $role,
                        prompt: Text("例如 研究").foregroundStyle(MuseTheme.muted)
                    )
                    .foregroundStyle(MuseTheme.text)
                }
                Text("目前使用本地模拟，不会调用任何外部接口。")
                    .font(.footnote)
                    .foregroundStyle(MuseTheme.muted)
                Spacer()
            }
            .padding(20)
            .background(MuseTheme.bg)
            .navigationTitle("添加智能体")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(MuseTheme.bg, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加") {
                        onAdd(
                            agentID.trimmingCharacters(in: .whitespacesAndNewlines),
                            kind,
                            role.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        dismiss()
                    }
                    .disabled(agentID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(MuseTheme.bg)
        .tint(MuseTheme.accent)
    }

    private func labeledField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(MuseTheme.secondary)
            content()
                .padding(12)
                .background(MuseTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(MuseTheme.hairline, lineWidth: 0.8)
                )
        }
    }
}

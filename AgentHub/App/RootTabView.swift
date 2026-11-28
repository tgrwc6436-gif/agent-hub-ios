import SwiftUI

/// Main conversation surface. The type name is kept so the Xcode project
/// does not need to be edited; the engineering TabView is gone.
struct RootTabView: View {
    @EnvironmentObject private var store: HubStore
    @State private var draft = ""
    @State private var showShared = false
    @State private var showSwitcher = false
    @State private var showApprovals = false
    @State private var showDecision = false
    @State private var showAddAgent = false
    @State private var detailAgentID: String?

    var body: some View {
        ZStack {
            MuseTheme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                conversation
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ComposerBar(
                draft: $draft,
                prompt: composerPrompt,
                onSend: send,
                onDecision: { showDecision = true },
                onAddAgent: { showAddAgent = true },
                onSharedDocs: { showShared = true }
            )
        }
        .preferredColorScheme(.dark)
        .tint(MuseTheme.accent)
        .sheet(isPresented: $showShared) {
            SharedTabView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showSwitcher) {
            AgentsTabView(onOpenNotes: { agentId in
                showSwitcher = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    detailAgentID = agentId
                }
            })
            .environmentObject(store)
        }
        .sheet(isPresented: $showApprovals) {
            ApprovalsTabView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showDecision) {
            DecisionSheet { text in
                store.decide(text)
            }
        }
        .sheet(isPresented: $showAddAgent) {
            AddAgentSheet { id, kind, role in
                store.addAgent(id: id, kind: kind, role: role)
            }
        }
        .sheet(item: detailAgentItem) { agent in
            AgentDetailSheet(agent: agent)
                .environmentObject(store)
        }
        .alert("出错了", isPresented: errorBinding, actions: {
            Button("好", role: .cancel) { store.errorMessage = nil }
        }, message: {
            Text(store.errorMessage ?? "")
        })
    }

    private var header: some View {
        ZStack {
            centerPill
            HStack {
                Spacer()
                if store.pendingCount > 0 {
                    Button {
                        showApprovals = true
                    } label: {
                        Text("\(store.pendingCount)")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(MuseTheme.secondary)
                            .frame(minWidth: 20, minHeight: 20)
                            .padding(.horizontal, 6)
                            .background(MuseTheme.pill, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("有 \(store.pendingCount) 条待确认的更新")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(MuseTheme.bg.opacity(0.94))
    }

    private var centerPill: some View {
        Button {
            showSwitcher = true
        } label: {
            HStack(spacing: 8) {
                avatarCluster
                Text(store.focusTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MuseTheme.text)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(MuseTheme.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(MuseTheme.pill, in: Capsule())
            .overlay(Capsule().stroke(MuseTheme.hairline, lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("切换对话，当前：\(store.focusTitle)")
    }

    @ViewBuilder
    private var avatarCluster: some View {
        if let focus = store.conversationFocus {
            AgentAvatar(agentId: focus, kind: store.kind(for: focus), size: 24)
        } else {
            HStack(spacing: -8) {
                ForEach(Array(store.agents.prefix(3).enumerated()), id: \.element.id) { index, agent in
                    AgentAvatar(agentId: agent.id, kind: agent.kind, size: 22)
                        .overlay(Circle().stroke(MuseTheme.bg, lineWidth: 1.5))
                        .zIndex(Double(3 - index))
                }
            }
        }
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                ThreadTimelineView(
                    entries: store.focusedThread,
                    pending: store.focusedPending,
                    agents: store.agents,
                    onOpenAgent: { detailAgentID = $0 },
                    onApprove: { id in
                        store.haptic(.medium)
                        store.approve(id)
                    },
                    onReject: { id in
                        store.haptic(.light)
                        store.reject(id)
                    }
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onAppear { scrollToBottom(proxy) }
            .onChange(of: store.thread.count) { _, _ in scrollToBottom(proxy) }
            .onChange(of: store.pendingCount) { _, _ in scrollToBottom(proxy) }
            .onChange(of: store.conversationFocus) { _, _ in scrollToBottom(proxy) }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.25)) {
                proxy.scrollTo("chat-bottom", anchor: .bottom)
            }
        }
    }

    private var composerPrompt: String {
        if let focus = store.conversationFocus {
            return "发消息给\(MuseCopy.displayName(for: focus))…"
        }
        return "发消息…"
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        store.post(text)
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )
    }

    private var detailAgentItem: Binding<AgentRecord?> {
        Binding(
            get: {
                guard let id = detailAgentID else { return nil }
                return store.agent(for: id)
            },
            set: { newValue in
                detailAgentID = newValue?.id
            }
        )
    }
}

struct ComposerBar: View {
    @Binding var draft: String
    var prompt: String = "发消息…"
    var onSend: () -> Void
    var onDecision: () -> Void
    var onAddAgent: () -> Void
    var onSharedDocs: () -> Void

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Menu {
                Button(action: onDecision) {
                    Label("记录最终决策", systemImage: "checkmark.seal")
                }
                Button(action: onAddAgent) {
                    Label("添加智能体", systemImage: "plus")
                }
                Button(action: onSharedDocs) {
                    Label("查看共享文档", systemImage: "doc.text")
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MuseTheme.text)
                    .frame(width: 32, height: 32)
                    .background(MuseTheme.pill, in: Circle())
            }
            .accessibilityLabel("更多操作")

            TextField(
                "",
                text: $draft,
                prompt: Text(prompt).foregroundStyle(MuseTheme.muted),
                axis: .vertical
            )
            .lineLimit(1...4)
            .foregroundStyle(MuseTheme.text)
            .tint(MuseTheme.accent)
            .submitLabel(.send)
            .onSubmit(onSend)
            .padding(.vertical, 6)

            Button(action: onSend) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(canSend ? Color.white : MuseTheme.muted)
                    .frame(width: 34, height: 34)
                    .background(canSend ? MuseTheme.accent : MuseTheme.pill, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel("发送")
        }
        .padding(.leading, 8)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .background(MuseTheme.composer, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.8)
        )
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(MuseTheme.bg)
    }
}

struct DecisionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    var onSave: (String) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("写下你的最终决定。它会记在对话和决策记录里，智能体只能阅读，不能修改。")
                    .font(.subheadline)
                    .foregroundStyle(MuseTheme.secondary)
                    .lineSpacing(4)
                TextField(
                    "",
                    text: $text,
                    prompt: Text("例如：采用按目录隔离的权限模型").foregroundStyle(MuseTheme.muted),
                    axis: .vertical
                )
                .lineLimit(4...10)
                .foregroundStyle(MuseTheme.text)
                .padding(14)
                .background(MuseTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(MuseTheme.hairline, lineWidth: 0.8)
                )
                Spacer()
            }
            .padding(20)
            .background(MuseTheme.bg)
            .navigationTitle("记录最终决策")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(MuseTheme.bg, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("记下") {
                        onSave(text)
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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
}

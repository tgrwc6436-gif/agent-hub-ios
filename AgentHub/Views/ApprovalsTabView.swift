import SwiftUI

/// Approvals sheet. Type name kept for the Xcode project.
struct ApprovalsTabView: View {
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("待确认")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MuseTheme.secondary)
                    if store.pendingProposals.isEmpty {
                        Text("暂时没有等待你确认的申请。")
                            .font(.subheadline)
                            .foregroundStyle(MuseTheme.secondary)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(store.pendingProposals) { proposal in
                            InlineApprovalCard(
                                proposal: proposal,
                                kind: store.kind(for: proposal.agentId),
                                onApprove: {
                                    store.haptic(.medium)
                                    store.approve(proposal.id)
                                },
                                onReject: {
                                    store.haptic(.light)
                                    store.reject(proposal.id)
                                }
                            )
                        }
                    }

                    Text("历史")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MuseTheme.secondary)
                        .padding(.top, 8)

                    if store.proposalHistory.isEmpty {
                        Text("还没有处理过的申请。")
                            .font(.subheadline)
                            .foregroundStyle(MuseTheme.secondary)
                    } else {
                        ForEach(store.proposalHistory) { proposal in
                            historyRow(proposal)
                        }
                    }
                }
                .padding(16)
            }
            .background(MuseTheme.bg)
            .navigationTitle("待确认")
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

    private func historyRow(_ proposal: Proposal) -> some View {
        let approved = proposal.status == "approved"
        return HStack(alignment: .top, spacing: 10) {
            AgentAvatar(agentId: proposal.agentId, kind: store.kind(for: proposal.agentId), size: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(MuseCopy.displayName(for: proposal.agentId))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MuseTheme.text)
                    Text(approved ? "已同意" : "已拒绝")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(approved ? MuseTheme.approve : MuseTheme.reject)
                }
                Text("更新「\(MuseCopy.documentTitle(proposal.relPath))」")
                    .font(.caption)
                    .foregroundStyle(MuseTheme.secondary)
                if !proposal.summary.isEmpty {
                    Text(
                        proposal.summary
                            .replacingOccurrences(of: "shared/summary.md", with: "共享摘要")
                            .replacingOccurrences(of: "summary.md", with: "共享摘要")
                    )
                    .font(.footnote)
                    .foregroundStyle(MuseTheme.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .modifier(MuseCard())
    }
}

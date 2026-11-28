import SwiftUI

/// 共享空间 / 文档 sheet. The type name is unchanged for the Xcode project.
struct SharedTabView: View {
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    @State private var selection = "summary.md"
    @State private var showDecision = false

    private let documents: [(path: String, title: String)] = [
        ("summary.md", "共享摘要"),
        ("decisions.md", "决策记录"),
        ("guidelines.md", "协作指引")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("文档", selection: $selection) {
                    ForEach(documents, id: \.path) { item in
                        Text(item.title).tag(item.path)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)

                ScrollView {
                    Text(documentText)
                        .font(.body)
                        .foregroundStyle(MuseTheme.text)
                        .lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                }

                if selection == "decisions.md" {
                    Button {
                        showDecision = true
                    } label: {
                        Text("记录新决策")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(MuseTheme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
            }
            .background(MuseTheme.bg)
            .navigationTitle("共享空间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(MuseTheme.bg, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(isPresented: $showDecision) {
                DecisionSheet { text in
                    store.decide(text)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(MuseTheme.bg)
        .tint(MuseTheme.accent)
    }

    private var documentText: String {
        do {
            let raw = try store.readShared(selection)
            return display(raw)
        } catch {
            return "这篇文档还是空的。"
        }
    }

    private func display(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = trimmed.components(separatedBy: "\n")
        if let first = lines.first, first.hasPrefix("# ") {
            return lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed.isEmpty ? "这篇文档还是空的。" : trimmed
    }
}

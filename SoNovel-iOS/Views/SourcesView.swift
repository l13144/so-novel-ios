import SwiftUI

struct SourcesView: View {
    @EnvironmentObject private var store: AppStore
    @State private var checked = false

    var body: some View {
        NavigationStack {
            Group {
                if store.isLoadingSources && store.sources.isEmpty {
                    ProgressView("正在加载书源…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if store.sources.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "globe")
                            .font(.system(size: 44))
                            .foregroundStyle(Color.soPrimary.opacity(0.45))
                        Text("未获取到书源")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("重新加载") {
                            Task { await store.loadSources(checkAvailability: checked) }
                        }
                        .buttonStyle(.bordered)
                        .tint(.soPrimary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        Section {
                            ForEach(store.sources) { source in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(source.displayName)
                                            .font(.subheadline.weight(.medium))
                                        Spacer()
                                        statusBadge(source)
                                    }
                                    if let url = source.url, !url.isEmpty {
                                        Text(url)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    if let comment = source.comment, !comment.isEmpty {
                                        Text(comment)
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(2)
                                    }
                                    if let delay = source.delay, delay > 0 {
                                        Text("延迟 \(delay) ms")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 4)
                                .listRowBackground(Color.clear)
                            }
                        } header: {
                            Text("共 \(store.sources.count) 个启用书源 · 可用 \(store.sources.filter(\.isAvailable).count) 个")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("书源")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(checked ? "已检测" : "检测可用性") {
                        checked.toggle()
                        Task { await store.loadSources(checkAvailability: checked) }
                    }
                    .disabled(store.isLoadingSources)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .task { await store.loadSources(checkAvailability: checked) }
        }
    }

    private func statusBadge(_ source: SourceInfo) -> some View {
        let available = checked ? source.isAvailable : !(source.disabled ?? false)
        return HStack(spacing: 4) {
            Circle()
                .fill(available ? Color.green : Color.red)
                .frame(width: 7, height: 7)
            Text(available ? "可用" : (checked ? "不可用" : "已禁用"))
                .font(.caption2)
                .foregroundStyle(available ? Color.green : Color.red)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background((available ? Color.green : Color.red).opacity(0.1), in: Capsule())
    }
}

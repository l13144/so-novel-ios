import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var concurrencyText = ""
    @State private var searchLimitText = ""
    @State private var testing = false

    var body: some View {
        NavigationStack {
            Form {
                Section("服务状态") {
                    Button {
                        testConnection()
                    } label: {
                        HStack {
                            Image(systemName: "checkmark.circle")
                            Text(testing ? "正在检测…" : "测试连接")
                        }
                    }
                    .disabled(testing)

                    LabeledContent("状态", value: statusText)
                        .foregroundStyle(store.serverConfig != nil ? Color.green : Color.red)
                    LabeledContent("版本", value: "1.12.1")

                    if store.serverConfig == nil, !sanitizedError.isEmpty {
                        Text(sanitizedError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section("下载偏好") {
                    Picker("导出格式", selection: Binding(
                        get: { store.preferences.format },
                        set: { store.preferences.format = $0; store.savePreferences() }
                    )) {
                        ForEach(DownloadFormat.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("内容语言", selection: Binding(
                        get: { store.preferences.language },
                        set: { store.preferences.language = $0; store.savePreferences() }
                    )) {
                        ForEach(ContentLanguage.allCases) { Text($0.label).tag($0) }
                    }
                    HStack {
                        Text("并发数")
                        Spacer()
                        TextField("默认", text: $concurrencyText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                            .onChange(of: concurrencyText) { _, newValue in
                                let value = Int(newValue)
                                store.preferences.concurrency = (value != nil && value! > 0) ? value : nil
                                store.savePreferences()
                            }
                    }
                    HStack {
                        Text("每页结果数")
                        Spacer()
                        TextField("默认", text: $searchLimitText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                            .onChange(of: searchLimitText) { _, newValue in
                                let value = Int(newValue)
                                store.preferences.searchLimit = (value != nil && value! > 0) ? value : nil
                                store.savePreferences()
                            }
                    }
                    Toggle("搜索联想建议", isOn: Binding(
                        get: { store.preferences.showSuggestions },
                        set: { store.preferences.showSuggestions = $0; store.savePreferences() }
                    ))
                }

                Section("关于 So Novel") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("So Novel 是一款通用的网页内容采集与导出工具，可高效提取网页中的结构化信息，并灵活导出为 EPUB、TXT、PDF 等标准电子文档格式。")
                        Text("适用于学习采集、资料整理、格式转换与电子书制作，让零散的网页内容沉淀为便于阅读、检索与长期保存的文档。")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineSpacing(4)
                    .padding(.vertical, 4)

                    Label("结构化提取 · 自动整理正文与章节", systemImage: "doc.text.magnifyingglass")
                    Label("多格式导出 · EPUB / TXT / PDF", systemImage: "doc.on.doc")
                    Label("书库管理 · 一次采集，随时取回", systemImage: "books.vertical")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .navigationTitle("设置")
            .onAppear {
                concurrencyText = store.preferences.concurrency.map(String.init) ?? ""
                searchLimitText = store.preferences.searchLimit.map(String.init) ?? ""
            }
        }
    }

    private var statusText: String {
        store.serverConfig != nil ? "已连接" : "未连接"
    }

    /// 隐藏服务地址等内部信息，仅保留可读的错误原因
    private var sanitizedError: String {
        guard let error = store.connectionError, !error.isEmpty else { return "" }
        var text = error
        if !store.preferences.serverURL.isEmpty {
            text = text.replacingOccurrences(of: store.preferences.serverURL, with: "服务")
        }
        return text.replacingOccurrences(of: "https://w.lizong.top", with: "服务")
    }

    private func testConnection() {
        testing = true
        Task {
            await store.connect()
            testing = false
            if store.serverConfig != nil {
                store.showToast("连接正常")
            }
        }
    }
}

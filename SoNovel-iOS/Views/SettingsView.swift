import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var serverInput = ""
    @State private var concurrencyText = ""
    @State private var searchLimitText = ""
    @State private var testing = false

    var body: some View {
        NavigationStack {
            Form {
                Section("服务器") {
                    TextField("http://192.168.1.10:7765", text: $serverInput)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .keyboardType(.URL)
                    Button {
                        commitServer()
                    } label: {
                        HStack {
                            Image(systemName: "checkmark.circle")
                            Text(testing ? "正在连接…" : "保存并测试连接")
                        }
                    }
                    .disabled(testing)

                    if let config = store.serverConfig {
                        LabeledContent("状态", value: "已连接")
                            .foregroundStyle(Color.green)
                        LabeledContent("版本", value: config.version ?? "—")
                        if let path = config.downloadPath, !path.isEmpty {
                            LabeledContent("下载目录", value: path)
                        }
                        if let c = config.concurrency {
                            LabeledContent("服务端并发上限", value: c > 0 ? "\(c)" : "默认 50")
                        }
                    } else if let error = store.connectionError {
                        Text(error)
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

                Section {
                    Text("iOS 客户端需要连接正在运行的 so-novel Web 服务。可在 Mac / NAS 上用 Docker 启动：\n\ndocker run -d --name sonovel -p 7765:7765 -e JAVA_OPTS='-Dmode=web' ghcr.io/freeok/sonovel:latest\n\n然后在此处填写 Mac 或 NAS 的局域网 IP，例如 http://192.168.1.10:7765。iPhone 与服务器需在同一网络，或配置远程访问。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } header: {
                    Text("如何连接")
                }
            }
            .navigationTitle("设置")
            .onAppear {
                serverInput = store.preferences.serverURL
                concurrencyText = store.preferences.concurrency.map(String.init) ?? ""
                searchLimitText = store.preferences.searchLimit.map(String.init) ?? ""
            }
        }
    }

    private func commitServer() {
        let trimmed = serverInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.preferences.serverURL = trimmed
        store.savePreferences()
        testing = true
        Task {
            await store.connect()
            testing = false
            if store.serverConfig != nil {
                store.showToast("已连接到 so-novel 服务")
            }
        }
    }
}

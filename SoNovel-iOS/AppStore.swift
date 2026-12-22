import Foundation

@MainActor
final class AppStore: ObservableObject {
    static let shared = AppStore()

    private let api = APIClient.shared
    private let defaults = UserDefaults.standard

    @Published var preferences: ClientPreferences
    @Published var serverConfig: ServerConfig?
    @Published var connectionError: String?

    @Published var searchResults: [SearchResult] = []
    @Published var searchHistory: [String] = []
    @Published var isSearching = false

    @Published var localBooks: [LocalBookItem] = []
    @Published var sources: [SourceInfo] = []
    @Published var isLoadingSources = false

    @Published var isDownloading = false
    @Published var downloadBookName: String = ""
    @Published var downloadProgress: Double = 0
    @Published var downloadProgressText: String = ""

    @Published var toast: String?
    @Published var sharedFileURL: URL?
    @Published var readerDocument: ReaderDocument?

    private init() {
        var prefs = ClientPreferences()
        prefs.serverURL = UserDefaults.standard.string(forKey: "serverURL") ?? "https://w.lizong.top"
        prefs.format = DownloadFormat(rawValue: UserDefaults.standard.string(forKey: "format") ?? "") ?? .serverDefault
        prefs.language = ContentLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .auto
        if defaults.object(forKey: "concurrency") != nil {
            let v = defaults.integer(forKey: "concurrency")
            if v > 0 { prefs.concurrency = v }
        }
        if defaults.object(forKey: "searchLimit") != nil {
            let v = defaults.integer(forKey: "searchLimit")
            if v > 0 { prefs.searchLimit = v }
        }
        prefs.showSuggestions = !defaults.bool(forKey: "suggestionsDisabled")
        self.preferences = prefs
        self.searchHistory = defaults.stringArray(forKey: "searchHistory") ?? []
    }

    func savePreferences() {
        defaults.set(preferences.serverURL, forKey: "serverURL")
        defaults.set(preferences.format.rawValue, forKey: "format")
        defaults.set(preferences.language.rawValue, forKey: "language")
        if let c = preferences.concurrency { defaults.set(c, forKey: "concurrency") }
        else { defaults.removeObject(forKey: "concurrency") }
        if let l = preferences.searchLimit { defaults.set(l, forKey: "searchLimit") }
        else { defaults.removeObject(forKey: "searchLimit") }
        defaults.set(!preferences.showSuggestions, forKey: "suggestionsDisabled")
        api.baseURL = preferences.serverURL
    }

    func showToast(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if toast == message { toast = nil }
        }
    }

    // MARK: - 连接与配置

    func connect() async {
        connectionError = nil
        do {
            serverConfig = try await api.fetchConfig()
            await loadLocalBooks()
        } catch {
            serverConfig = nil
            connectionError = error.localizedDescription
        }
    }

    // MARK: - 搜索

    func search(_ keyword: String) async {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return }
        isSearching = true
        defer { isSearching = false }
        do {
            searchResults = try await api.search(keyword: kw, limit: preferences.searchLimit)
            searchHistory = [kw] + searchHistory.filter { $0 != kw }
            if searchHistory.count > 12 { searchHistory = Array(searchHistory.prefix(12)) }
            defaults.set(searchHistory, forKey: "searchHistory")
            if searchResults.isEmpty { showToast("没有找到相关书籍") }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func suggestions(for keyword: String) async -> [String] {
        guard preferences.showSuggestions, !keyword.isEmpty else { return [] }
        return (try? await api.suggestions(for: keyword)) ?? []
    }

    // MARK: - 书库与书源

    func loadLocalBooks() async {
        localBooks = (try? await api.fetchLocalBooks())?.sorted {
            ($0.timestamp ?? 0) > ($1.timestamp ?? 0)
        } ?? []
    }

    func loadSources(checkAvailability: Bool = false) async {
        isLoadingSources = true
        defer { isLoadingSources = false }
        do {
            sources = try await api.fetchSources(checkAvailability: checkAvailability)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func deleteBook(_ book: LocalBookItem) async {
        do {
            try await api.deleteBook(filename: book.name)
            await loadLocalBooks()
            showToast("已删除 \(book.name)")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 取回并解析为内置阅读器文档，点书即可直接阅读
    func openBook(_ book: LocalBookItem) async {
        do {
            let data = try await api.fetchBookFile(filename: book.name)
            readerDocument = try BookParser.parse(data: data, filename: book.name)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 从 so-novel 服务器取回文件，写入临时目录并唤起系统分享面板（可「存储到文件」或「用图书打开」）
    func importBookToiPhone(_ book: LocalBookItem) async {
        do {
            let data = try await api.fetchBookFile(filename: book.name)
            let tempDir = FileManager.default.temporaryDirectory
            let fileURL = tempDir.appendingPathComponent(book.name)
            try data.write(to: fileURL)
            sharedFileURL = fileURL
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - 下载编排（SSE 实时进度 + /book-fetch 触发）

    func download(_ book: SearchResult) async {
        guard !isDownloading, let url = book.url else { return }
        isDownloading = true
        downloadBookName = book.displayName
        downloadProgress = 0
        downloadProgressText = "正在连接进度流…"

        let streamTask = Task { @MainActor in
            do {
                for try await event in api.progressStream() {
                    if let total = event.total, total > 0, let index = event.index {
                        downloadProgress = min(1, Double(index) / Double(total))
                        downloadProgressText = "\(index) / \(total) 章"
                    }
                }
            } catch {
                // SSE 中断不应影响下载本身
            }
        }

        defer {
            streamTask.cancel()
            isDownloading = false
            downloadProgress = 0
            downloadProgressText = ""
        }

        do {
            try? await Task.sleep(nanoseconds: 300_000_000)
            try await api.triggerDownload(
                bookURL: url,
                format: preferences.format,
                language: preferences.language,
                concurrency: preferences.concurrency
            )
            downloadProgress = 1
            await loadLocalBooks()
            showToast("《\(book.displayName)》已下载到服务器")
        } catch {
            showToast(error.localizedDescription)
        }
    }
}

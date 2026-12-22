import Foundation

// MARK: - 服务端统一响应包装 {"code":200,"message":"OK","data":...}
struct APIEnvelope<T: Decodable>: Decodable {
    let code: Int
    let message: String?
    let data: T?
}

// MARK: - /search/aggregated
struct SearchResult: Codable, Identifiable, Hashable {
    let sourceId: Int?
    let sourceName: String?
    let url: String?
    let bookName: String?
    let author: String?
    let intro: String?
    let category: String?
    let latestChapter: String?
    let lastUpdateTime: String?
    let status: String?
    let wordCount: String?

    var id: String {
        "\(sourceId ?? 0)|\(url ?? bookName ?? UUID().uuidString)"
    }

    var displayName: String { bookName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "未命名书籍" }
    var displayAuthor: String { author?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "佚名" }
}

// MARK: - /local-books
struct LocalBookItem: Codable, Identifiable, Hashable {
    let name: String
    let size: Int64?
    let timestamp: Int64?

    var id: String { name }

    var formattedSize: String {
        let bytes = Double(size ?? 0)
        guard bytes > 0 else { return "—" }
        if bytes < 1024 { return "\(Int(bytes)) B" }
        if bytes < 1024 * 1024 { return String(format: "%.1f KB", bytes / 1024) }
        return String(format: "%.2f MB", bytes / (1024 * 1024))
    }

    var formattedDate: String {
        guard let ts = timestamp else { return "—" }
        let date = Date(timeIntervalSince1970: Double(ts) / 1000.0)
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = Locale(identifier: "zh_CN")
        return formatter.string(from: date)
    }

    var fileExtension: String {
        (name as NSString).pathExtension.lowercased()
    }
}

// MARK: - /sources
struct SourceInfo: Codable, Identifiable, Hashable {
    let id: Int?
    let name: String?
    let url: String?
    let comment: String?
    let needProxy: Bool?
    let disabled: Bool?
    let delay: Int?
    let code: Int?

    var displayName: String { name ?? "未命名书源" }
    var isAvailable: Bool { code == 200 }
}

// MARK: - /config
struct ServerConfig: Codable {
    let version: String?
    let downloadPath: String?
    let extName: String?
    let language: String?
    let searchLimit: Int?
    let concurrency: Int?
    let webPort: Int?
}

// MARK: - /suggestion  (返回 JSON 数组而非 envelope)
// 直接解析 [String]

// MARK: - /download-progress SSE
struct DownloadProgressEvent: Decodable {
    let type: String?
    let total: Int?
    let index: Int64?
}

// MARK: - 客户端偏好设置
enum DownloadFormat: String, CaseIterable, Identifiable {
    case serverDefault = ""
    case epub
    case txt
    case html
    case pdf

    var id: String { rawValue }
    var label: String {
        switch self {
        case .serverDefault: return "跟随服务器配置"
        case .epub: return "EPUB"
        case .txt: return "TXT"
        case .html: return "HTML"
        case .pdf: return "PDF"
        }
    }
}

enum ContentLanguage: String, CaseIterable, Identifiable {
    case auto = ""
    case zhCN = "zh-CN"
    case zhTW = "zh-TW"
    case zhHant = "zh-Hant"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return "自动"
        case .zhCN: return "简体中文"
        case .zhTW: return "繁体中文(台湾)"
        case .zhHant: return "繁体中文"
        }
    }
}

struct ClientPreferences {
    var serverURL: String = "http://localhost:7765"
    var format: DownloadFormat = .serverDefault
    var language: ContentLanguage = .auto
    var concurrency: Int? = nil
    var searchLimit: Int? = nil
    var showSuggestions: Bool = true
}

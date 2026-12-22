import Foundation

enum APIError: LocalizedError {
    case invalidURL(String)
    case server(code: Int, message: String)
    case transport(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL(let value):
            return "无效的服务器地址：\(value)"
        case .server(let code, let message):
            return "服务器返回 \(code)：\(message)"
        case .transport(let message):
            return "网络请求失败：\(message)"
        case .invalidResponse:
            return "服务器响应格式异常"
        }
    }
}

/// so-novel Web 服务 API 客户端
/// 对应服务端：com.pcdd.sonovel.web.WebServer
final class APIClient {
    static let shared = APIClient()

    private let decoder = JSONDecoder()
    private let session = URLSession(configuration: .default)

    private init() {}

    var baseURL: String {
        get {
            UserDefaults.standard.string(forKey: "serverURL") ?? "http://localhost:7765"
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "serverURL")
        }
    }

    // MARK: - URL 构造

    func makeURL(_ path: String, query: [URLQueryItem] = []) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let components = URLComponents(string: trimmed + path) else {
            throw APIError.invalidURL(baseURL)
        }
        var result = components
        if !query.isEmpty { result.queryItems = query }
        guard let url = result.url else { throw APIError.invalidURL(baseURL) }
        return url
    }

    private func decodeEnvelope<T: Decodable>(_ data: Data) throws -> T {
        let envelope: APIEnvelope<T>
        do {
            envelope = try decoder.decode(APIEnvelope<T>.self, from: data)
        } catch {
            throw APIError.invalidResponse
        }
        guard envelope.code == 200 else {
            throw APIError.server(code: envelope.code, message: envelope.message ?? "未知错误")
        }
        guard let payload = envelope.data else {
            throw APIError.invalidResponse
        }
        return payload
    }

    private func errorMessage(from data: Data) -> String {
        if let envelope = try? decoder.decode(APIEnvelope<Optional<AnyCodable>>.self, from: data) {
            return envelope.message ?? "请求失败"
        }
        return String(data: data, encoding: .utf8) ?? "请求失败"
    }

    private func fetchData(_ path: String, query: [URLQueryItem] = []) async throws -> Data {
        let url = try makeURL(path, query: query)
        do {
            let (body, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
            if http.statusCode != 200 {
                throw APIError.server(code: http.statusCode, message: errorMessage(from: body))
            }
            return body
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
    }

    private func getJSON<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        try decodeEnvelope(try await fetchData(path, query: query))
    }

    /// 只校验响应码（适用于 data 为 null 的接口）
    private func requestOK(_ path: String, query: [URLQueryItem] = []) async throws {
        let data = try await fetchData(path, query: query)
        guard let envelope = try? decoder.decode(APIEnvelope<AnyCodable?>.self, from: data) else {
            throw APIError.invalidResponse
        }
        guard envelope.code == 200 else {
            throw APIError.server(code: envelope.code, message: envelope.message ?? "请求失败")
        }
    }

    // MARK: - 接口清单

    /// GET /config
    func fetchConfig() async throws -> ServerConfig {
        let url = try makeURL("/config")
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw APIError.invalidResponse
        }
        return try decoder.decode(ServerConfig.self, from: data)
    }

    /// GET /search/aggregated?kw=&searchLimit=
    func search(keyword: String, limit: Int? = nil) async throws -> [SearchResult] {
        var query = [URLQueryItem(name: "kw", value: keyword)]
        if let limit = limit, limit > 0 {
            query.append(URLQueryItem(name: "searchLimit", value: String(limit)))
        }
        return try await getJSON("/search/aggregated", query: query)
    }

    /// GET /suggestion?kw=  (直接返回字符串数组，无 envelope)
    func suggestions(for keyword: String) async throws -> [String] {
        let url = try makeURL("/suggestion", query: [URLQueryItem(name: "kw", value: keyword)])
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            return []
        }
        return (try? decoder.decode([String].self, from: data)) ?? []
    }

    /// GET /sources  与  /sources/check
    func fetchSources(checkAvailability: Bool = false) async throws -> [SourceInfo] {
        try await getJSON(checkAvailability ? "/sources/check" : "/sources")
    }

    /// GET /local-books
    func fetchLocalBooks() async throws -> [LocalBookItem] {
        try await getJSON("/local-books")
    }

    /// GET /book-fetch?url=&format=&language=&concurrency=
    /// 注意：该请求会在服务端完成整本抓取后才返回，应通过 SSE 监听进度
    func triggerDownload(
        bookURL: String,
        format: DownloadFormat,
        language: ContentLanguage,
        concurrency: Int?
    ) async throws {
        var query = [URLQueryItem(name: "url", value: bookURL)]
        if !format.rawValue.isEmpty {
            query.append(URLQueryItem(name: "format", value: format.rawValue))
        }
        if !language.rawValue.isEmpty {
            query.append(URLQueryItem(name: "language", value: language.rawValue))
        }
        if let concurrency = concurrency, concurrency > 0 {
            query.append(URLQueryItem(name: "concurrency", value: String(concurrency)))
        }
        let url = try makeURL("/book-fetch", query: query)
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        if http.statusCode != 200 {
            throw APIError.server(code: http.statusCode, message: errorMessage(from: data))
        }
    }

    /// GET /book-delete?filename=
    func deleteBook(filename: String) async throws {
        try await requestOK("/book-delete", query: [URLQueryItem(name: "filename", value: filename)])
    }

    /// GET /book-download?filename=
    func fetchBookFile(filename: String) async throws -> Data {
        let url = try makeURL("/book-download", query: [URLQueryItem(name: "filename", value: filename)])
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
            if http.statusCode != 200 {
                throw APIError.server(code: http.statusCode, message: errorMessage(from: data))
            }
            return data
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
    }

    /// GET /download-progress  (SSE: data: {"type":"download-progress","index":50,"total":300})
    func progressStream() -> AsyncThrowingStream<DownloadProgressEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let url = try makeURL("/download-progress")
                    let (bytes, response) = try await session.bytes(for: URLRequest(url: url))
                    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                        throw APIError.invalidResponse
                    }
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data: ") else { continue }
                        let payload = String(line.dropFirst("data: ".count))
                        guard let data = payload.data(using: .utf8),
                              let event = try? decoder.decode(DownloadProgressEvent.self, from: data),
                              event.type == "download-progress" else { continue }
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// 用于解码 {code, message, data: null} 的占位类型
struct AnyCodable: Codable {}

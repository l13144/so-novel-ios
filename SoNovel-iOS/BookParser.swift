import Foundation
import zlib

// MARK: - 轻量 ZIP 读取（EPUB 本质是 ZIP，支持 Stored / Deflate）

private struct ZIPEntry {
    let name: String
    let method: UInt16
    let compressedSize: UInt32
    let uncompressedSize: UInt32
    let localHeaderOffset: UInt32
}

private final class SimpleZIP {
    private let data: Data
    private let entries: [String: ZIPEntry]

    init(data: Data) throws {
        self.data = data
        self.entries = try SimpleZIP.parseDirectory(data)
    }

    var allNames: [String] { Array(entries.keys) }

    func data(for name: String) -> Data? {
        guard let entry = entries[name] else { return nil }
        let local = Int(entry.localHeaderOffset)
        guard local + 30 <= data.count else { return nil }
        let nameLen = Int(SimpleZIP.u16(data, local + 26))
        let extraLen = Int(SimpleZIP.u16(data, local + 28))
        let start = local + 30 + nameLen + extraLen
        let compEnd = start + Int(entry.compressedSize)
        guard compEnd <= data.count else { return nil }

        let compressed = data.subdata(in: start..<compEnd)
        if entry.method == 0 {
            return compressed
        }
        if entry.method == 8 {
            return SimpleZIP.inflate(compressed, expected: Int(entry.uncompressedSize))
        }
        return nil
    }

    private static func parseDirectory(_ data: Data) throws -> [String: ZIPEntry] {
        guard data.count >= 22 else { throw BookParserError.invalidBook }
        let minPos = max(0, data.count - 65557)
        var eocd = -1
        for pos in stride(from: data.count - 22, through: minPos, by: -1) {
            if u32(data, pos) == 0x06054b50 { eocd = pos; break }
        }
        guard eocd >= 0 else { throw BookParserError.invalidBook }
        let count = Int(u16(data, eocd + 10))
        let cdSize = Int(u32(data, eocd + 12))
        let cdStart = Int(u32(data, eocd + 16))
        guard cdStart + cdSize <= data.count else { throw BookParserError.invalidBook }

        var result: [String: ZIPEntry] = [:]
        var cursor = cdStart
        for _ in 0..<count {
            guard cursor + 46 <= data.count, u32(data, cursor) == 0x02014b50 else { break }
            let method = u16(data, cursor + 10)
            let compSize = u32(data, cursor + 20)
            let uncompSize = u32(data, cursor + 24)
            let nameLen = Int(u16(data, cursor + 28))
            let extraLen = Int(u16(data, cursor + 30))
            let commentLen = Int(u16(data, cursor + 32))
            let localOffset = u32(data, cursor + 42)
            let nameStart = cursor + 46
            guard nameStart + nameLen <= data.count else { break }
            let name = String(data: data.subdata(in: nameStart..<(nameStart + nameLen)), encoding: .utf8) ?? ""
            if !name.isEmpty && !name.contains("..") {
                result[name] = ZIPEntry(
                    name: name, method: method, compressedSize: compSize,
                    uncompressedSize: uncompSize, localHeaderOffset: localOffset
                )
            }
            cursor = nameStart + nameLen + extraLen + commentLen
        }
        guard !result.isEmpty else { throw BookParserError.invalidBook }
        return result
    }

    private static func inflate(_ compressed: Data, expected: Int) -> Data? {
        guard expected > 0 else { return Data() }
        return compressed.withUnsafeBytes { raw -> Data? in
            guard let inPtr = raw.baseAddress?.assumingMemoryBound(to: Bytef.self) else { return nil }
            var stream = z_stream()
            stream.next_in = UnsafeMutablePointer(mutating: inPtr)
            stream.avail_in = uInt(compressed.count)
            guard inflateInit2_(&stream, -15, "1.2.11", Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
                return nil
            }
            defer { inflateEnd(&stream) }

            var output = [UInt8](repeating: 0, count: expected)
            let status = output.withUnsafeMutableBytes { outRaw -> Int32 in
                stream.next_out = outRaw.baseAddress?.assumingMemoryBound(to: Bytef.self)
                stream.avail_out = uInt(expected)
                return zlib.inflate(&stream, 4) // Z_FINISH
            }
            guard status == Z_STREAM_END || status == Z_OK else { return nil }
            return Data(output.prefix(Int(stream.total_out)))
        }
    }

    private static func u16(_ data: Data, _ offset: Int) -> UInt16 {
        guard offset + 2 <= data.count else { return 0 }
        return data.withUnsafeBytes { $0.load(fromByteOffset: offset, as: UInt16.self).littleEndian }
    }

    private static func u32(_ data: Data, _ offset: Int) -> UInt32 {
        guard offset + 4 <= data.count else { return 0 }
        return data.withUnsafeBytes { $0.load(fromByteOffset: offset, as: UInt32.self).littleEndian }
    }
}

// MARK: - 阅读器数据模型

enum BookParserError: LocalizedError {
    case invalidBook
    case noChapters

    var errorDescription: String? {
        switch self {
        case .invalidBook: return "无法解析该电子书文件"
        case .noChapters: return "未找到可阅读的章节"
        }
    }
}

struct ReaderChapter: Identifiable {
    let id = UUID()
    let title: String
    let html: String
    let baseURL: URL?
}

struct ReaderDocument: Identifiable {
    let id = UUID()
    let title: String
    let chapters: [ReaderChapter]
}

// MARK: - EPUB / TXT 解析

enum BookParser {
    static func parse(data: Data, filename: String) throws -> ReaderDocument {
        let title = (filename as NSString).deletingPathExtension
        let lower = filename.lowercased()
        if lower.hasSuffix(".epub") {
            return try parseEPUB(data: data, fallbackTitle: title)
        }
        return try parseTXT(data: data, fallbackTitle: title)
    }

    private static func parseEPUB(data: Data, fallbackTitle: String) throws -> ReaderDocument {
        let zip = try SimpleZIP(data: data)
        guard let container = zip.data(for: "META-INF/container.xml"),
              let containerXML = String(data: container, encoding: .utf8),
              let opfPath = firstCapture(in: containerXML, pattern: #"full-path="([^"]+)""#) else {
            throw BookParserError.invalidBook
        }

        let opfDir = (opfPath as NSString).deletingLastPathComponent
        guard let opfData = zip.data(for: opfPath),
              let opfXML = String(data: opfData, encoding: .utf8) else {
            throw BookParserError.invalidBook
        }

        // 解析 manifest: id -> href
        var manifest: [String: String] = [:]
        for match in matches(in: opfXML, pattern: #"<(?:[a-zA-Z0-9]+:)?item\b[^>]*>"#) {
            let tag = (opfXML as NSString).substring(with: match.range)
            guard let id = firstCapture(in: tag, pattern: #"id="([^"]+)""#),
                  let href = firstCapture(in: tag, pattern: #"href="([^"]+)""#) else { continue }
            manifest[id] = href
        }

        // 按 spine 顺序取章节
        var spineIDs: [String] = []
        for match in matches(in: opfXML, pattern: #"<(?:[a-zA-Z0-9]+:)?itemref\b[^>]*>"#) {
            let tag = (opfXML as NSString).substring(with: match.range)
            if let idref = firstCapture(in: tag, pattern: #"idref="([^"]+)""#) {
                spineIDs.append(idref)
            }
        }
        if spineIDs.isEmpty { spineIDs = Array(manifest.keys) }

        // 解压全部条目到临时目录，保证相对图片/样式可用
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SoNovelReader-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for name in zip.allNames {
            guard let content = zip.data(for: name) else { continue }
            let dest = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: dest)
        }

        var chapters: [ReaderChapter] = []
        for idref in spineIDs {
            guard let href = manifest[idref] else { continue }
            let decodedHref = href.removingPercentEncoding ?? href
            let relative = opfDir.isEmpty ? decodedHref : "\(opfDir)/\(decodedHref)"
            let clean = (relative as NSString).standardizingPath
            guard !clean.hasPrefix("..") else { continue }
            let fileURL = root.appendingPathComponent(clean)
            guard let html = try? String(contentsOf: fileURL, encoding: .utf8) else { continue }
            let heading = extractHeading(from: html) ?? (decodedHref as NSString).deletingPathExtension
            chapters.append(ReaderChapter(title: heading, html: html, baseURL: fileURL.deletingLastPathComponent()))
        }
        guard !chapters.isEmpty else { throw BookParserError.noChapters }
        let bookTitle = firstCapture(in: opfXML, pattern: #"<dc:title[^>]*>([^<]+)</dc:title>"#) ?? fallbackTitle
        return ReaderDocument(title: bookTitle.trimmingCharacters(in: .whitespacesAndNewlines), chapters: chapters)
    }

    private static func parseTXT(data: Data, fallbackTitle: String) throws -> ReaderDocument {
        var text = String(data: data, encoding: .utf8)
        if text == nil {
            let gb18030 = String.Encoding(rawValue: 0x80000628)
            text = String(data: data, encoding: gb18030) ?? String(data: data, encoding: .isoLatin1)
        }
        guard let content = text, !content.isEmpty else { throw BookParserError.invalidBook }

        let pattern = #"(?m)^\s*(第[零一二三四五六七八九十百千万两0-9]+[章节卷回集篇][^\r\n]{0,60}|Chapter\s+\d+[^\r\n]{0,60}|序章[^\r\n]{0,40}|楔子[^\r\n]{0,40}|尾声[^\r\n]{0,40})\s*$"#
        let matches = self.matches(in: content, pattern: pattern)
        var chapters: [ReaderChapter] = []

        if matches.count > 1 {
            for (i, m) in matches.enumerated() {
                let title = (content as NSString).substring(with: m.range).trimmingCharacters(in: .whitespacesAndNewlines)
                let bodyStart = m.range.location + m.range.length
                let bodyEnd = i + 1 < matches.count ? matches[i + 1].range.location : content.utf16.count
                guard bodyEnd > bodyStart else { continue }
                let body = (content as NSString).substring(with: NSRange(location: bodyStart, length: bodyEnd - bodyStart))
                chapters.append(ReaderChapter(title: title, html: htmlFromPlainText(body), baseURL: nil))
            }
        } else {
            let chunkSize = 3000
            var offset = content.startIndex
            var index = 1
            while offset < content.endIndex {
                let end = content.index(offset, offsetBy: chunkSize, limitedBy: content.endIndex) ?? content.endIndex
                let body = String(content[offset..<end])
                chapters.append(ReaderChapter(title: "第 \(index) 节", html: htmlFromPlainText(body), baseURL: nil))
                offset = end
                index += 1
            }
        }
        guard !chapters.isEmpty else { throw BookParserError.noChapters }
        return ReaderDocument(title: fallbackTitle, chapters: chapters)
    }

    private static func htmlFromPlainText(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        let paragraphs = escaped.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { "<p>\($0)</p>" }
        return "<html><body>\(paragraphs.joined(separator: "\n"))</body></html>"
    }

    private static func extractHeading(from html: String) -> String? {
        for pattern in [#"<title[^>]*>([\s\S]*?)</title>"#, #"<h[12][^>]*>([\s\S]*?)</h[12]>"#] {
            if let raw = firstCapture(in: html, pattern: pattern) {
                let plain = stripTags(raw).trimmingCharacters(in: .whitespacesAndNewlines)
                if !plain.isEmpty { return plain }
            }
        }
        return nil
    }

    private static func stripTags(_ text: String) -> String {
        text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func matches(in text: String, pattern: String) -> [NSTextCheckingResult] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
    }
}

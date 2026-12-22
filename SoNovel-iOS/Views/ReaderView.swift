import SwiftUI
import WebKit

private struct ReaderWebView: UIViewRepresentable {
    let html: String
    let baseURL: URL?

    func makeUIView(context: Context) -> WKWebView {
        let web = WKWebView(frame: .zero)
        web.scrollView.contentInsetAdjustmentBehavior = .automatic
        web.isOpaque = false
        web.backgroundColor = .clear
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        let key = html + "|" + (baseURL?.absoluteString ?? "")
        guard context.coordinator.lastKey != key else { return }
        context.coordinator.lastKey = key
        if let base = baseURL {
            web.loadHTMLString(html, baseURL: base)
        } else {
            web.loadHTMLString(html, baseURL: nil)
        }
        web.scrollView.setContentOffset(.zero, animated: false)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var lastKey: String? }
}

struct ReaderView: View {
    let document: ReaderDocument
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var fontSize: CGFloat = 18
    @State private var darkMode = false
    @State private var showTOC = false

    private var chapter: ReaderChapter? {
        guard index >= 0 && index < document.chapters.count else { return nil }
        return document.chapters[index]
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                if let chapter {
                    ReaderWebView(
                        html: styledHTML(chapter.html, fontSize: fontSize, dark: darkMode),
                        baseURL: chapter.baseURL
                    )
                    .ignoresSafeArea(edges: .bottom)
                }

                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        Button {
                            if index > 0 { index -= 1 }
                        } label: {
                            Image(systemName: "chevron.left")
                                .frame(width: 34, height: 34)
                        }
                        .disabled(index <= 0)

                        Button {
                            showTOC = true
                        } label: {
                            VStack(spacing: 2) {
                                Text(chapter?.title ?? "目录")
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                Text("\(index + 1) / \(document.chapters.count)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }

                        Button {
                            if index < document.chapters.count - 1 { index += 1 }
                        } label: {
                            Image(systemName: "chevron.right")
                                .frame(width: 34, height: 34)
                        }
                        .disabled(index >= document.chapters.count - 1)

                        Divider().frame(height: 22)

                        Button { fontSize = max(14, fontSize - 2) } label: {
                            Text("A-").font(.caption.weight(.semibold)).frame(width: 30)
                        }
                        Button { fontSize = min(28, fontSize + 2) } label: {
                            Text("A+").font(.caption.weight(.semibold)).frame(width: 30)
                        }
                        Button { darkMode.toggle() } label: {
                            Image(systemName: darkMode ? "sun.max" : "moon")
                                .frame(width: 30)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(.regularMaterial)
                }
            }
            .navigationTitle(document.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("返回") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showTOC = true
                    } label: {
                        Image(systemName: "list.bullet")
                    }
                }
            }
            .sheet(isPresented: $showTOC) {
                NavigationStack {
                    List {
                        ForEach(Array(document.chapters.enumerated()), id: \.offset) { i, ch in
                            Button {
                                index = i
                                showTOC = false
                            } label: {
                                HStack {
                                    Text(ch.title).lineLimit(2)
                                    Spacer()
                                    if i == index {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Color.soPrimary)
                                    }
                                }
                            }
                        }
                    }
                    .navigationTitle("目录")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") { showTOC = false }
                        }
                    }
                }
            }
        }
        .preferredColorScheme(darkMode ? .dark : .light)
    }

    private func styledHTML(_ raw: String, fontSize: CGFloat, dark: Bool) -> String {
        let bg = dark ? "#1c1c1e" : "#fbf9f4"
        let fg = dark ? "#e5e5ea" : "#2c2c2e"
        let css = """
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        html,body{margin:0;padding:16px 18px 60px;background:\(bg);color:\(fg);
          font-family:-apple-system,"PingFang SC","Songti SC",serif;
          font-size:\(Int(fontSize))px;line-height:1.85;word-break:break-word;}
        img{max-width:100%;height:auto;}
        h1,h2,h3{line-height:1.4;margin:1.2em 0 .6em;}
        p{margin:0 0 .9em;text-indent:2em;}
        table{max-width:100%;}
        a{color:#8e8e93;}
        </style>
        """
        if let range = raw.range(of: "<head[^>]*>", options: .regularExpression) {
            var s = raw
            s.insert(contentsOf: css, at: range.upperBound)
            return s
        }
        return "<html><head>\(css)</head><body>\(raw)</body></html>"
    }
}

import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: AppStore
    @State private var query = ""
    @State private var suggestions: [String] = []
    @State private var selectedBook: SearchResult?
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 搜索输入
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索书名或作者", text: $query)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .focused($isFocused)
                        .submitLabel(.search)
                        .onSubmit { submit(query) }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            suggestions = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.top, 8)

                // 联想词列表
                if !suggestions.isEmpty && isFocused {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(suggestions, id: \.self) { item in
                            Button {
                                query = item
                                isFocused = false
                                submit(item)
                            } label: {
                                HStack {
                                    Image(systemName: "arrow.up.left")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(item)
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 9)
                            }
                            Divider().padding(.leading, 44)
                        }
                    }
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                }

                // 搜索历史
                if !store.searchHistory.isEmpty && store.searchResults.isEmpty && !isFocused {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(store.searchHistory, id: \.self) { item in
                                Button(item) {
                                    query = item
                                    submit(item)
                                }
                                .font(.caption)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.soPrimary.opacity(0.1), in: Capsule())
                                .foregroundStyle(Color.soPrimary)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.top, 12)
                }

                // 下载进度横幅
                if store.isDownloading {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "arrow.down.circle.dotted")
                                .foregroundStyle(Color.soPrimary)
                            Text("正在下载《\(store.downloadBookName)》")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Text(store.downloadProgressText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: store.downloadProgress)
                            .tint(.soPrimary)
                    }
                    .padding(12)
                    .background(Color.soPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                }

                // 结果列表
                if store.isSearching {
                    Spacer()
                    ProgressView("正在聚合搜索书源…")
                        .foregroundStyle(.secondary)
                    Spacer()
                } else if store.searchResults.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "book.closed")
                            .font(.system(size: 44))
                            .foregroundStyle(Color.soPrimary.opacity(0.45))
                        Text("搜索全网书源，一键导出电子书")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("下载的书籍保存在 so-novel 服务器，可在「书库」中取回到 iPhone")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                    }
                    Spacer()
                } else {
                    List {
                        ForEach(store.searchResults) { book in
                            BookResultCard(book: book)
                                .contentShape(Rectangle())
                                .onTapGesture { selectedBook = book }
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("So Novel")
            .background(Color(uiColor: .systemGroupedBackground))
            .sheet(item: $selectedBook) { book in
                DownloadSheet(book: book)
                    .environmentObject(store)
                    .presentationDetents([.medium])
            }
        }
        .task(id: query) {
            guard !query.isEmpty else {
                suggestions = []
                return
            }
            suggestions = await store.suggestions(for: query)
        }
    }

    private func submit(_ keyword: String) {
        isFocused = false
        suggestions = []
        Task { await store.search(keyword) }
    }
}

private struct BookResultCard: View {
    let book: SearchResult

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.displayName)
                        .font(.headline)
                        .lineLimit(2)
                    Text(book.displayAuthor)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let source = book.sourceName {
                    Text(source)
                        .font(.caption2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.soPrimary.opacity(0.12), in: Capsule())
                        .foregroundStyle(Color.soPrimary)
                }
            }

            HStack(spacing: 8) {
                if let category = book.category, !category.isEmpty {
                    Label(category, systemImage: "tag")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let status = book.status, !status.isEmpty {
                    Text(status)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let count = book.wordCount, !count.isEmpty {
                    Text(count)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if let intro = book.intro, !intro.isEmpty {
                Text(intro)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if let latest = book.latestChapter, !latest.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.caption2)
                    Text("最新：\(latest)")
                        .font(.caption2)
                        .lineLimit(1)
                }
                .foregroundStyle(Color.soPrimaryLight)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(.background, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct DownloadSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let book: SearchResult

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("下载到服务器")
                .font(.title3.weight(.semibold))
            VStack(alignment: .leading, spacing: 4) {
                Text(book.displayName)
                    .font(.headline)
                Text("\(book.displayAuthor) · \(book.sourceName ?? "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Text("导出格式")
                Spacer()
                Text(store.preferences.format.label)
                    .foregroundStyle(Color.soPrimary)
            }
            .font(.subheadline)
            HStack {
                Text("内容语言")
                Spacer()
                Text(store.preferences.language.label)
                    .foregroundStyle(Color.soPrimary)
            }
            .font(.subheadline)
            Text("格式与并发可在「设置」中调整，下载进度会实时显示。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                dismiss()
                Task { await store.download(book) }
            } label: {
                Label("开始下载", systemImage: "arrow.down.to.line")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.soPrimary)
            .disabled(store.isDownloading)
        }
        .padding(20)
    }
}

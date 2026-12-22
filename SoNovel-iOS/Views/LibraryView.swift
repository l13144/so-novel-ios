import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var store: AppStore
    @State private var bookToDelete: LocalBookItem?

    var body: some View {
        NavigationStack {
            Group {
                if store.localBooks.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "books.vertical")
                            .font(.system(size: 44))
                            .foregroundStyle(Color.soPrimary.opacity(0.45))
                        Text("服务器书库为空")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("在「搜索」中下载书籍后会显示在这里，点击即可直接阅读")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(store.localBooks) { book in
                            HStack(spacing: 12) {
                                Button {
                                    Task { await store.openBook(book) }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: formatIcon(book.fileExtension))
                                            .font(.title2)
                                            .foregroundStyle(Color.soPrimary)
                                            .frame(width: 38, height: 38)
                                            .background(Color.soPrimary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(book.name)
                                                .font(.subheadline.weight(.medium))
                                                .lineLimit(2)
                                            HStack(spacing: 8) {
                                                Text(book.formattedSize)
                                                Text(book.formattedDate)
                                            }
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Menu {
                                    Button {
                                        Task { await store.openBook(book) }
                                    } label: {
                                        Label("立即阅读", systemImage: "book.open")
                                    }
                                    Button {
                                        Task { await store.importBookToiPhone(book) }
                                    } label: {
                                        Label("下载到 iPhone 并分享", systemImage: "square.and.arrow.down")
                                    }
                                    Button(role: .destructive) {
                                        bookToDelete = book
                                    } label: {
                                        Label("从服务器删除", systemImage: "trash")
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .foregroundStyle(Color.soPrimary)
                                }
                            }
                            .padding(.vertical, 6)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("服务器书库")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await store.loadLocalBooks() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .alert("删除文件", isPresented: Binding(
                get: { bookToDelete != nil },
                set: { if !$0 { bookToDelete = nil } }
            )) {
                Button("取消", role: .cancel) { bookToDelete = nil }
                Button("删除", role: .destructive) {
                    if let book = bookToDelete {
                        Task { await store.deleteBook(book) }
                    }
                    bookToDelete = nil
                }
            } message: {
                Text("确定从 so-novel 服务器删除「\(bookToDelete?.name ?? "")」吗？此操作不可撤销。")
            }
            .task { await store.loadLocalBooks() }
        }
    }

    private func formatIcon(_ ext: String) -> String {
        switch ext {
        case "epub": return "book.closed"
        case "pdf": return "doc.richtext"
        case "txt": return "doc.text"
        case "html": return "doc.html"
        default: return "doc"
        }
    }
}

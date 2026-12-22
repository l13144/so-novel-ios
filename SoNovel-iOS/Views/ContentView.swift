import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        TabView {
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                .tag(0)

            LibraryView()
                .tabItem { Label("书库", systemImage: "books.vertical") }
                .tag(1)

            SourcesView()
                .tabItem { Label("书源", systemImage: "globe") }
                .tag(2)

            SettingsView()
                .tabItem { Label("设置", systemImage: "slider.horizontal.3") }
                .tag(3)
        }
        .tint(.soPrimary)
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                Text(toast)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.78), in: Capsule())
                    .padding(.horizontal, 24)
                    .padding(.bottom, 88)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.easeOut, value: store.toast)
            }
        }
        .sheet(isPresented: Binding(
            get: { store.sharedFileURL != nil },
            set: { if !$0 { store.sharedFileURL = nil } }
        )) {
            if let url = store.sharedFileURL {
                ShareSheet(items: [url])
            }
        }
        .fullScreenCover(item: $store.readerDocument) { document in
            ReaderView(document: document)
        }
        .task {
            await store.connect()
        }
    }
}

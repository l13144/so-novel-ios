import SwiftUI

@main
struct SoNovelApp: App {
    @StateObject private var store = AppStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}

extension Color {
    static let soPrimary = Color(red: 0.365, green: 0.365, blue: 0.506)
    static let soPrimaryLight = Color(red: 0.482, green: 0.482, blue: 0.616)
}

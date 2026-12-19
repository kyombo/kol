import SwiftUI

@main
struct CineVaultApp: App {
    @StateObject private var session = Session()
    @StateObject private var library = Library()
    @StateObject private var offline = Offline()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .environmentObject(library)
                .environmentObject(offline)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

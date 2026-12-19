import SwiftUI

struct RootView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var library: Library

    var body: some View {
        Group {
            if session.signedIn {
                MainTabs()
            } else {
                AuthView()
            }
        }
        .background(Theme.bg)
        .onChange(of: session.token) { newValue in
            if newValue.isEmpty { library.clear() }
        }
    }
}

struct MainTabs: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var library: Library
    @EnvironmentObject var offline: Offline
    @Environment(\.scenePhase) private var scenePhase

    private func refresh() async {
        await library.load(session)
        if !library.offline {
            await offline.syncImages(library.allMovies, session: session)
            if library.access.canDownload {
                await offline.processQueue(library.allMovies, session: session)      // movies sent from the PC ("To iPhone")
            }
        }
    }

    var body: some View {
        TabView {
            BrowseView()
                .tabItem { Label("Home", systemImage: "house.fill") }
            SearchView()
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
            MyListView()
                .tabItem { Label("My List", systemImage: "plus.rectangle.on.rectangle") }
            AccountView()
                .tabItem { Label("Account", systemImage: "person.crop.circle") }
        }
        .task {
            await refresh()
        }
        .task {
            // while the app is open, look every minute for movies sent from the PC
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if !library.offline && !offline.running && library.access.canDownload {
                    await offline.processQueue(library.allMovies, session: session)
                }
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                Task { await refresh() }
            }
        }
    }
}

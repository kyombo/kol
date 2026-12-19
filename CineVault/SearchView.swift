import SwiftUI

/// Search by title, genre or VJ, with genre and VJ filters.
struct SearchView: View {
    @EnvironmentObject var library: Library
    @State private var query = ""
    @State private var genre = ""
    @State private var vj = ""

    private func matches(_ c: Card) -> Bool {
        if !query.isEmpty {
            let hit = c.title.localizedCaseInsensitiveContains(query)
                || c.genres.localizedCaseInsensitiveContains(query)
                || c.vj.localizedCaseInsensitiveContains(query)
            if !hit { return false }
        }
        if !genre.isEmpty && !c.movie.genreList.contains(genre) { return false }
        if !vj.isEmpty {
            if vj == library.nonTranslatedName {
                if !c.vj.isEmpty { return false }
            } else if c.vj != vj {
                return false
            }
        }
        return true
    }

    private var results: [Card] {
        return library.cards.filter { matches($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Picker("Genre", selection: $genre) {
                            Text("All genres").tag("")
                            ForEach(library.genres, id: \.self) { g in
                                Text(g).tag(g)
                            }
                        }
                        .pickerStyle(.menu)
                        Picker("VJ", selection: $vj) {
                            Text("All VJs").tag("")
                            ForEach(library.vjs, id: \.self) { v in
                                Text(v).tag(v)
                            }
                            Text(library.nonTranslatedName).tag(library.nonTranslatedName)
                        }
                        .pickerStyle(.menu)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    CardGrid(cards: results)
                    if results.isEmpty && library.loaded {
                        Text("Nothing found.")
                            .font(.footnote)
                            .foregroundColor(Theme.muted)
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.vertical, 10)
            }
            .background(Theme.bg)
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Title, genre or VJ")
            .navigationDestination(for: Card.self) { card in
                DetailView(card: card)
            }
        }
    }
}

struct MyListView: View {
    @EnvironmentObject var library: Library

    private var mine: [Card] {
        return library.cards.filter { library.isInList($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if mine.isEmpty {
                    Text("Your list is empty. Open a movie and press My List.")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
                        .padding(30)
                } else {
                    CardGrid(cards: mine)
                        .padding(.vertical, 10)
                }
            }
            .background(Theme.bg)
            .navigationTitle("My List")
            .navigationDestination(for: Card.self) { card in
                DetailView(card: card)
            }
        }
    }
}

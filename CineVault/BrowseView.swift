import SwiftUI

/// Home: a banner that slides through titles, then the shelves.
struct BrowseView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var library: Library
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if library.offline {
                        HStack(spacing: 8) {
                            Image(systemName: "wifi.slash")
                            Text("PC not reachable. Showing the movies saved on this iPhone.")
                                .font(.footnote)
                        }
                        .foregroundColor(Theme.gold)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }
                    if !library.hero.isEmpty {
                        HeroBanner(cards: library.hero) { card in
                            path.append(card)
                        }
                    } else {
                        Text("VYREL MOVIE STORE")
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundColor(Theme.accent)
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                    }
                    ForEach(library.shelves) { shelf in
                        ShelfRow(shelf: shelf)
                    }
                }
                .padding(.bottom, 30)
            }
            .background(Theme.bg)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Card.self) { card in
                DetailView(card: card)
            }
            .refreshable {
                await library.load(session)
            }
            .overlay {
                if !library.loaded {
                    VStack(spacing: 12) {
                        if let e = library.error {
                            Text(e)
                                .font(.footnote)
                                .foregroundColor(Theme.muted)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 30)
                            Button("Try again") {
                                Task { await library.load(session) }
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        } else {
                            ProgressView()
                        }
                    }
                } else if library.shelves.isEmpty {
                    Text(library.offline
                         ? "No movies are saved on this iPhone yet. On your home Wi-Fi open Account and press Download all movies."
                         : "No movies yet. Add movies in Vyrel Movie Store on the PC.")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
                        .padding(30)
                }
            }
        }
    }
}

struct HeroBanner: View {
    let cards: [Card]
    let onOpen: (Card) -> Void
    @State private var index = 0
    private let timer = Timer.publish(every: 8, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $index) {
            ForEach(Array(cards.enumerated()), id: \.offset) { pair in
                HeroSlide(card: pair.element, onOpen: onOpen)
                    .tag(pair.offset)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .frame(height: 460)
        .onReceive(timer) { _ in
            if cards.count > 1 {
                withAnimation {
                    index = (index + 1) % cards.count
                }
            }
        }
    }
}

struct HeroSlide: View {
    let card: Card
    let onOpen: (Card) -> Void
    @EnvironmentObject var session: Session
    @EnvironmentObject var library: Library

    private var info: String {
        var parts: [String] = []
        if card.year > 0 { parts.append(String(card.year)) }
        if card.isSeries {
            parts.append("\(card.episodes.count) episodes")
        } else if !card.movie.durationText.isEmpty {
            parts.append(card.movie.durationText)
        }
        let g = card.movie.genreList.prefix(2)
        if !g.isEmpty { parts.append(g.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            CoverImage(card: card, wide: true)
            LinearGradient(colors: [Color.clear, Color.clear, Theme.bg],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 8) {
                if !card.vj.isEmpty {
                    VjBadge(name: card.vj)
                }
                Text(card.title)
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundColor(.white)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if card.rating > 0 { RatingBadge(rating: card.rating) }
                    Text(info)
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
                }
                Button {
                    onOpen(card)
                } label: {
                    Label("Play", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 36)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onOpen(card)
        }
    }
}

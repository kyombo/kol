import SwiftUI
import UIKit

/// A coloured cover with the title, for a movie that has no picture.
struct CoverPlaceholder: View {
    let title: String

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.coverColor(title), Theme.bar],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundColor(.white)
                .padding(10)
        }
    }
}

/// The poster (or wide banner picture) of a card, loaded from the PC.
struct CoverImage: View {
    let card: Card
    let wide: Bool
    @EnvironmentObject var session: Session

    private var pictureId: Int? {
        if wide {
            if let w = card.wideArt { return w.id }
        }
        let a = card.art
        return a.hasPoster ? a.id : nil
    }

    private var pictureIsWide: Bool {
        return wide && card.wideArt != nil
    }

    var body: some View {
        Color.clear.overlay(content).clipped()
    }

    @ViewBuilder
    private var content: some View {
        if let id = pictureId {
            if let ui = LocalFiles.cachedImage(id: id, wide: pictureIsWide) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else if let url = session.imageURL(id: id, wide: pictureIsWide) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        CoverPlaceholder(title: card.title)
                    }
                }
            } else {
                CoverPlaceholder(title: card.title)
            }
        } else {
            CoverPlaceholder(title: card.title)
        }
    }
}

struct VjBadge: View {
    let name: String

    var body: some View {
        Text(name)
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(.white)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Theme.vjColor(name))
            .clipShape(Capsule())
    }
}

struct RatingBadge: View {
    let rating: Double

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "star.fill").font(.system(size: 8))
            Text(String(format: "%.1f", rating)).font(.system(size: 10, weight: .bold))
        }
        .foregroundColor(Theme.gold)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.65))
        .clipShape(Capsule())
    }
}

/// A poster card as on the PC shelves: VJ badge, rating, title, year (or seasons).
struct PosterCard: View {
    let card: Card
    var width: CGFloat = 124

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                CoverImage(card: card, wide: false)
                    .frame(width: width, height: width * 1.5)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                VStack {
                    HStack(alignment: .top) {
                        if !card.vj.isEmpty {
                            VjBadge(name: card.vj)
                        }
                        Spacer()
                        if card.rating > 0 {
                            RatingBadge(rating: card.rating)
                        }
                    }
                    Spacer()
                    if card.newEpisodes > 0 {
                        HStack {
                            Text("NEW EPISODES")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Theme.accent)
                                .clipShape(Capsule())
                            Spacer()
                        }
                    }
                }
                .padding(6)
            }
            .frame(width: width, height: width * 1.5)
            Text(card.title)
                .font(.caption.weight(.semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Text(card.subtitle)
                .font(.caption2)
                .foregroundColor(Theme.muted)
                .lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
    }
}

/// A horizontal row of poster cards with a title.
struct ShelfRow: View {
    let shelf: Shelf

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(shelf.title)
                .font(.title3.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(shelf.cards) { c in
                        NavigationLink(value: c) {
                            PosterCard(card: c)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

/// A grid of poster cards (search, My List).
struct CardGrid: View {
    let cards: [Card]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12, alignment: .top)], spacing: 16) {
            ForEach(cards) { c in
                NavigationLink(value: c) {
                    PosterCard(card: c, width: 110)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var filled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(filled ? Theme.accent : Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .opacity(configuration.isPressed ? 0.7 : 1.0)
    }
}

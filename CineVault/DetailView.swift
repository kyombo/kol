import SwiftUI

struct PlayItem: Identifiable {
    let movie: Movie
    var preview = false          // no watch pass: only the first seconds play
    var id: Int { return movie.id }
}

/// A movie or a series: banner, buttons, description and (for a series) seasons and episodes.
struct DetailView: View {
    let card: Card
    @EnvironmentObject var session: Session
    @EnvironmentObject var library: Library
    @State private var season = 0
    @State private var playing: PlayItem?
    @State private var showPass = false
    @State private var passFocus = "watch"
    @State private var notice: String?
    @EnvironmentObject var offline: Offline

    private var playTarget: Movie {
        if !card.isSeries { return card.movie }
        for ep in card.episodes {
            let s = library.progress[ep.id] ?? 0
            if s >= 30 && !library.isFinished(ep, seconds: s) { return ep }
        }
        return card.episodes.first ?? card.movie
    }

    private var playLabel: String {
        let t = playTarget
        let s = library.progress[t.id] ?? 0
        let resume = s >= 30 && !library.isFinished(t, seconds: s)
        var text = resume ? "Resume" : "Play"
        if card.isSeries {
            text += " S" + String(t.season) + " E" + String(t.episode)
        }
        return text
    }

    private var info: String {
        var parts: [String] = []
        if card.year > 0 { parts.append(String(card.year)) }
        if card.isSeries {
            parts.append(card.subtitle)
        } else if !card.movie.durationText.isEmpty {
            parts.append(card.movie.durationText)
        }
        let g = card.movie.genres.trimmingCharacters(in: .whitespaces)
        if !g.isEmpty { parts.append(g) }
        return parts.joined(separator: " · ")
    }

    private var seasonEpisodes: [Movie] {
        return card.episodes.filter { $0.season == season }
    }

    private var playableTargets: [Movie] {
        let all: [Movie] = card.isSeries ? card.episodes : [card.movie]
        return all.filter { $0.canPlay }
    }

    private var savedCount: Int {
        return playableTargets.filter { offline.have.contains($0.id) }.count
    }

    @ViewBuilder
    private var downloadRow: some View {
        if !playableTargets.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if offline.running {
                    Text("Downloading " + offline.currentTitle + " (" + String(offline.done + 1) + " of " + String(offline.total) + ")")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
                    ProgressView(value: offline.fraction).tint(Theme.accent)
                    Button("Stop") { offline.stop() }
                        .buttonStyle(PrimaryButtonStyle(filled: false))
                } else if savedCount == playableTargets.count {
                    Button {
                        let ids = playableTargets.map { $0.id }
                        offline.remove(ids)
                        if card.movie.id < 0 { library.removeImported(ids) }
                    } label: {
                        Label(card.movie.id < 0 ? "Imported - tap to delete from this iPhone" : "Saved on iPhone - tap to remove",
                              systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle(filled: false))
                } else if library.offline {
                    Text("Connect to your home Wi-Fi and open Vyrel Movie Store to download this.")
                        .font(.footnote)
                        .foregroundColor(Theme.muted)
                } else {
                    Button {
                        startDownload()
                    } label: {
                        Label(card.isSeries ? "Download all episodes" : "Download to iPhone", systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(PrimaryButtonStyle(filled: false))
                    if !library.access.canDownload {
                        Text("Downloading needs a download pass.")
                            .font(.caption)
                            .foregroundColor(Theme.muted)
                    }
                }
                if card.isSeries && savedCount > 0 && savedCount < playableTargets.count && !offline.running {
                    Text(String(savedCount) + " of " + String(playableTargets.count) + " episodes saved on this iPhone")
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
                if let m = offline.message, !offline.running {
                    Text(m).font(.caption).foregroundColor(Theme.muted)
                }
            }
        }
    }

    private func startDownload() {
        if !library.access.canDownload {
            passFocus = "download"
            showPass = true
            return
        }
        offline.download(playableTargets, session: session)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ZStack(alignment: .bottom) {
                    CoverImage(card: card, wide: true)
                        .frame(height: 260)
                    LinearGradient(colors: [Color.clear, Theme.bg], startPoint: .center, endPoint: .bottom)
                        .frame(height: 260)
                }
                .frame(height: 260)

                VStack(alignment: .leading, spacing: 12) {
                    if !card.vj.isEmpty {
                        VjBadge(name: card.vj)
                    }
                    Text(card.title)
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundColor(.white)
                    HStack(spacing: 8) {
                        if card.rating > 0 { RatingBadge(rating: card.rating) }
                        Text(info)
                            .font(.footnote)
                            .foregroundColor(Theme.muted)
                    }
                    HStack(spacing: 10) {
                        Button {
                            play(playTarget)
                        } label: {
                            Label(playLabel, systemImage: "play.fill")
                        }
                        .buttonStyle(PrimaryButtonStyle())

                        if card.movie.id >= 0 {
                            Button {
                                library.toggleList(card, session: session)
                            } label: {
                                Label(library.isInList(card) ? "In My List" : "My List",
                                      systemImage: library.isInList(card) ? "checkmark" : "plus")
                            }
                            .buttonStyle(PrimaryButtonStyle(filled: false))
                        }
                    }
                    downloadRow
                    if !card.desc.isEmpty {
                        Text(card.desc)
                            .font(.subheadline)
                            .foregroundColor(Color(white: 0.85))
                    }
                    if card.isSeries {
                        episodesSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
        }
        .background(Theme.bg)
        .ignoresSafeArea(edges: .top)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if season == 0 {
                season = playTarget.season
            }
        }
        .fullScreenCover(item: $playing) { item in
            PlayerScreen(movie: item.movie, preview: item.preview) {
                playing = nil
                passFocus = "watch"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showPass = true }
            }
        }
        .sheet(isPresented: $showPass) {
            PassView(focus: passFocus)
        }
        .alert("Vyrel Movie Store", isPresented: Binding(get: { notice != nil }, set: { newValue in
            if !newValue { notice = nil }
        })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(notice ?? "")
        }
    }

    @ViewBuilder
    private var episodesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if card.seasons.count > 1 {
                Picker("Season", selection: $season) {
                    ForEach(card.seasons, id: \.self) { s in
                        Text("Season " + String(s)).tag(s)
                    }
                }
                .pickerStyle(.segmented)
            } else {
                Text("Episodes")
                    .font(.title3.bold())
                    .foregroundColor(.white)
            }
            ForEach(seasonEpisodes) { ep in
                Button {
                    play(ep)
                } label: {
                    EpisodeRow(movie: ep)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
    }

    private func play(_ m: Movie) {
        if !m.canPlay {
            let kind = m.ext.isEmpty ? "This file" : "A ." + m.ext.uppercased() + " file"
            notice = kind + " cannot be played on an iPhone. The app plays MP4, M4V, MOV, MKV, AVI and WMV videos."
            return
        }
        if library.offline && !offline.have.contains(m.id) {
            notice = "This movie is not saved on your iPhone and the PC is not reachable. Connect to your home Wi-Fi to watch it or download it."
            return
        }
        playing = PlayItem(movie: m, preview: m.id >= 0 && !library.access.canWatch)
    }
}

struct EpisodeRow: View {
    let movie: Movie
    @EnvironmentObject var library: Library
    @EnvironmentObject var offline: Offline

    private var fraction: Double {
        let s = library.progress[movie.id] ?? 0
        if movie.minutes <= 0 || s <= 0 { return 0 }
        return min(1.0, Double(s) / Double(movie.minutes * 60))
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("E" + String(movie.episode))
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                Text("Episode " + String(movie.episode))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                if !movie.durationText.isEmpty {
                    Text(movie.durationText)
                        .font(.caption)
                        .foregroundColor(Theme.muted)
                }
                if fraction > 0 {
                    ProgressView(value: fraction)
                        .tint(Theme.accent)
                }
            }
            Spacer()
            if offline.have.contains(movie.id) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundColor(Theme.gold)
            }
            Image(systemName: movie.canPlay ? "play.circle.fill" : "exclamationmark.circle")
                .font(.system(size: 26))
                .foregroundColor(movie.canPlay ? Theme.accent : Theme.muted)
        }
        .padding(10)
        .background(Theme.card.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

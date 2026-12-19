import SwiftUI
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers

/// A video chosen in the Photos picker, copied to a temporary file so the app can keep it.
struct PickedVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            var ext = received.file.pathExtension
            if ext.isEmpty { ext = "mov" }
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + "." + ext)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return PickedVideo(url: dest)
        }
    }
}

/// Videos the person added from this iPhone (Photos or Files). They get a negative number so they never clash with the PC's movies,
/// are kept inside the app, and play with no PC and no Wi-Fi.
enum ImportStore {
    private static var file: URL { return LocalFiles.root.appendingPathComponent("imported.json") }

    static func load() -> [Movie] {
        guard let data = try? Data(contentsOf: file),
              let list = try? JSONDecoder().decode([Movie].self, from: data) else { return [] }
        return list
    }

    private static func save(_ list: [Movie]) {
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: file, options: .atomic)
        }
    }

    private static func nowText() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.string(from: Date())
    }

    /// Copies (or moves) one video into the app and records it. Throws a readable message when it cannot.
    static func add(file source: URL, title: String, moveSource: Bool) async throws -> Movie {
        var ext = source.pathExtension.lowercased()
        if ext.isEmpty { ext = "mov" }
        if !Movie.allExts.contains(ext) {
            throw APIError.message("." + ext.uppercased() + " files are not supported. The app plays MP4, M4V, MOV, MKV, AVI and WMV.")
        }
        let size = ((try? FileManager.default.attributesOfItem(atPath: source.path))?[.size] as? NSNumber)?.int64Value ?? 0
        if LocalFiles.freeBytes() < size + 500_000_000 {
            throw APIError.message("Not enough free space on this iPhone for this video.")
        }
        let id = min(-1, (load().map { $0.id }.min() ?? 0) - 1)
        let dest = LocalFiles.videoFile(id: id, ext: ext)
        try await Task.detached(priority: .utility) {
            try? FileManager.default.removeItem(at: dest)
            if moveSource {
                do { try FileManager.default.moveItem(at: source, to: dest) }
                catch { try FileManager.default.copyItem(at: source, to: dest) }
            } else {
                try FileManager.default.copyItem(at: source, to: dest)
            }
        }.value

        var minutes = 0
        let asset = AVURLAsset(url: dest)
        if let d = try? await asset.load(.duration), d.seconds.isFinite, d.seconds > 0 {
            minutes = max(1, Int((d.seconds / 60).rounded()))
        }
        let movie = Movie(id: id, title: title, year: 0, rating: 0, minutes: minutes, genres: "", desc: "Added from this iPhone.",
                          vj: "", views: 0, added: nowText(), series: "", seriesKey: "", season: 0, episode: 0, ext: ext,
                          playable: true, available: true, hasPoster: false, realPoster: false, hasWide: false)
        var list = load()
        list.insert(movie, at: 0)
        save(list)
        return movie
    }

    static func remove(ids: [Int]) {
        let keep = load().filter { !ids.contains($0.id) }
        save(keep)
        for id in ids { LocalFiles.removeVideo(id: id) }
    }

    static func titleStamp(_ n: Int) -> String {
        let f = DateFormatter()
        f.dateFormat = "d MMM HH:mm"
        return "Phone video " + f.string(from: Date()) + (n > 1 ? " (" + String(n) + ")" : "")
    }
}

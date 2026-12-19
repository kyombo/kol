import Foundation
import SwiftUI
import UIKit

/// Where the app keeps everything it saved from the PC (videos, pictures, the movie list). It all stays inside the app.
enum LocalFiles {
    static let root: URL = {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var dir = base.appendingPathComponent("CineVault", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        return dir
    }()

    private static func folder(_ name: String) -> URL {
        let d = root.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static var videos: URL { return folder("videos") }
    static var images: URL { return folder("images") }
    static var libraryFile: URL { return root.appendingPathComponent("library.json") }

    static func videoFile(id: Int, ext: String) -> URL {
        return videos.appendingPathComponent(String(id) + "." + ext)
    }

    static func existingVideo(id: Int) -> URL? {
        for ext in Movie.allExts {
            let u = videoFile(id: id, ext: ext)
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        return nil
    }

    static func imageFile(id: Int, wide: Bool) -> URL {
        return images.appendingPathComponent(String(id) + (wide ? "_wide.jpg" : "_poster.jpg"))
    }

    static func downloadedIds() -> Set<Int> {
        var out = Set<Int>()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: videos.path)) ?? []
        for n in names {
            let base = (n as NSString).deletingPathExtension
            if let id = Int(base) { out.insert(id) }
        }
        return out
    }

    static func videosSize() -> Int64 {
        var total: Int64 = 0
        let names = (try? FileManager.default.contentsOfDirectory(atPath: videos.path)) ?? []
        for n in names {
            let p = videos.appendingPathComponent(n).path
            if let attrs = try? FileManager.default.attributesOfItem(atPath: p),
               let size = attrs[.size] as? NSNumber {
                total += size.int64Value
            }
        }
        return total
    }

    static func removeVideo(id: Int) {
        for ext in Movie.allExts {
            try? FileManager.default.removeItem(at: videoFile(id: id, ext: ext))
        }
    }

    static func removeAllVideos() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: videos.path)) ?? []
        for n in names where !n.hasPrefix("-") {      // videos imported from the iPhone have negative numbers: keep them
            try? FileManager.default.removeItem(at: videos.appendingPathComponent(n))
        }
    }

    static func freeBytes() -> Int64 {
        if let v = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let c = v.volumeAvailableCapacityForImportantUsage {
            return c
        }
        return Int64.max
    }

    private static let imageCache = NSCache<NSString, UIImage>()

    static func cachedImage(id: Int, wide: Bool) -> UIImage? {
        let key = (String(id) + (wide ? "w" : "p")) as NSString
        if let c = imageCache.object(forKey: key) { return c }
        let path = imageFile(id: id, wide: wide).path
        if FileManager.default.fileExists(atPath: path), let img = UIImage(contentsOfFile: path) {
            imageCache.setObject(img, forKey: key)
            return img
        }
        return nil
    }
}

/// Downloads one big file from the PC with progress.
final class FileFetcher: NSObject, URLSessionDownloadDelegate {
    private var urlSession: URLSession!
    private var continuation: CheckedContinuation<Void, Error>?
    private var progress: ((Double) -> Void)?
    private var destination: URL?
    private var failure: Error?
    private var task: URLSessionDownloadTask?

    override init() {
        super.init()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 90
        cfg.timeoutIntervalForResource = 60 * 60 * 24
        urlSession = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }

    func fetch(_ url: URL, to dest: URL, progress: @escaping (Double) -> Void) async throws {
        self.destination = dest
        self.progress = progress
        self.failure = nil
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            self.continuation = c
            let t = self.urlSession.downloadTask(with: url)
            self.task = t
            t.resume()
        }
    }

    func cancel() {
        task?.cancel()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesExpectedToWrite > 0 {
            progress?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            switch http.statusCode {
            case 403:
                failure = APIError.message("You need an active pass to download.")
            case 404:
                failure = APIError.message("The video file was not found on the PC. Plug in its disk and try again.")
            default:
                failure = APIError.message("The PC answered with error \(http.statusCode).")
            }
            return
        }
        guard let dest = destination else { return }
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.moveItem(at: location, to: dest)
        } catch {
            failure = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let c = continuation
        continuation = nil
        if let e = error {
            c?.resume(throwing: e)
        } else if let f = failure {
            c?.resume(throwing: f)
        } else {
            c?.resume()
        }
    }
}

/// Saves the movies of the PC on this iPhone so they play without the PC.
@MainActor
final class Offline: ObservableObject {
    @Published var have: Set<Int> = LocalFiles.downloadedIds()
    @Published var bytes: Int64 = LocalFiles.videosSize()
    @Published var running = false
    @Published var currentTitle = ""
    @Published var fraction = 0.0
    @Published var done = 0
    @Published var total = 0
    @Published var message: String?

    private var stopRequested = false
    private let fetcher = FileFetcher()

    func refresh() {
        have = LocalFiles.downloadedIds()
        bytes = LocalFiles.videosSize()
    }

    func remove(_ ids: [Int]) {
        for id in ids { LocalFiles.removeVideo(id: id) }
        refresh()
    }

    func removeAll() {
        LocalFiles.removeAllVideos()
        refresh()
    }

    func stop() {
        stopRequested = true
        fetcher.cancel()
    }

    // MARK: pictures (small: all of them are saved whenever the PC is reachable)

    func syncImages(_ movies: [Movie], session: Session) async {
        for m in movies {
            if m.hasPoster { await saveImage(m.id, wide: false, session: session) }
            if m.hasWide { await saveImage(m.id, wide: true, session: session) }
        }
    }

    private func saveImage(_ id: Int, wide: Bool, session: Session) async {
        let file = LocalFiles.imageFile(id: id, wide: wide)
        if FileManager.default.fileExists(atPath: file.path) { return }
        guard let url = session.imageURL(id: id, wide: wide) else { return }
        guard let result = try? await URLSession.shared.data(from: url) else { return }
        if let http = result.1 as? HTTPURLResponse, http.statusCode == 200, !result.0.isEmpty {
            try? result.0.write(to: file)
        }
    }

    // MARK: videos

    /// Downloads every playable movie in the list that is not on the iPhone yet, one after the other.
    func download(_ movies: [Movie], session: Session, onFinish: (@MainActor () -> Void)? = nil) {
        if running {
            message = "A download is already running."
            return
        }
        let todo = movies.filter { $0.canPlay && $0.available && !have.contains($0.id) }
        if todo.isEmpty {
            message = "Nothing new to download."
            return
        }
        running = true
        stopRequested = false
        message = nil
        done = 0
        total = todo.count
        UIApplication.shared.isIdleTimerDisabled = true
        Task {
            var failed = 0
            var lastError = ""
            var noSpace = false
            for m in todo {
                if stopRequested { break }
                if LocalFiles.freeBytes() < 1_500_000_000 {
                    noSpace = true
                    break
                }
                currentTitle = m.title
                fraction = 0
                await saveImage(m.id, wide: false, session: session)
                guard let url = session.streamURL(id: m.id) else {
                    failed += 1
                    continue
                }
                do {
                    try await fetcher.fetch(url, to: LocalFiles.videoFile(id: m.id, ext: m.ext.lowercased().replacingOccurrences(of: ".", with: ""))) { f in
                        Task { @MainActor in
                            self.fraction = f
                        }
                    }
                    done += 1
                    refresh()
                } catch {
                    if stopRequested { break }
                    failed += 1
                    lastError = error.localizedDescription
                }
            }
            running = false
            currentTitle = ""
            UIApplication.shared.isIdleTimerDisabled = false
            refresh()
            onFinish?()
            if stopRequested {
                message = "Download stopped. " + String(done) + " saved."
            } else if noSpace {
                message = "The iPhone storage is almost full. " + String(done) + " saved."
            } else if failed > 0 {
                message = String(done) + " saved, " + String(failed) + " could not be downloaded. " + lastError
            } else {
                message = "All done: " + String(done) + " saved on this iPhone."
            }
        }
    }

    // MARK: "To iPhone" on the PC

    private struct QueueResponse: Decodable {
        let ids: [Int]
    }

    /// Movies the PC asked this iPhone to save: download them by themselves; saved ones leave the PC's queue.
    func processQueue(_ movies: [Movie], session: Session) async {
        if running { return }
        guard let r: QueueResponse = try? await session.get("/api/queue") else { return }
        if r.ids.isEmpty { return }
        refresh()
        let saved = r.ids.filter { have.contains($0) }
        if !saved.isEmpty {
            session.postQuiet("/api/queue/done", ["ids": saved])
        }
        let wanted = Set(r.ids).subtracting(saved)
        if wanted.isEmpty { return }
        let todo = movies.filter { wanted.contains($0.id) && $0.canPlay && $0.available }
        // a movie the iPhone cannot play (or that is missing on the PC) would never download: take it off the queue
        let skip = wanted.subtracting(Set(todo.map { $0.id }))
        if !skip.isEmpty {
            session.postQuiet("/api/queue/done", ["ids": Array(skip)])
        }
        if todo.isEmpty { return }
        download(todo, session: session) { [weak self] in
            guard let self = self else { return }
            let nowSaved = todo.map { $0.id }.filter { self.have.contains($0) }
            if !nowSaved.isEmpty {
                session.postQuiet("/api/queue/done", ["ids": nowSaved])
            }
        }
    }
}

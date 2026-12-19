import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct AccountView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var library: Library
    @EnvironmentObject var offline: Offline
    @State private var showPass = false
    @State private var passFocus = "watch"
    @State private var confirmDelete = false
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var showFiles = false
    @State private var importing = false
    @State private var importMessage: String?

    private var importTypes: [UTType] {
        var t: [UTType] = [.movie, .video, .audiovisualContent]
        for e in ["mkv", "avi", "wmv", "flv", "webm", "ts", "mpg"] {
            if let u = UTType(filenameExtension: e) { t.append(u) }
        }
        return t
    }

    private func finishImport(ok: Int, bad: Int, lastError: String) {
        importing = false
        var text = ok > 0 ? String(ok) + " video" + (ok == 1 ? "" : "s") + " added. Find them on Home under \"Imported on this iPhone\"." : ""
        if bad > 0 {
            text += (text.isEmpty ? "" : " ") + String(bad) + " could not be added. " + lastError
        }
        importMessage = text
    }

    private func importPhotos(_ items: [PhotosPickerItem]) {
        if items.isEmpty { return }
        importing = true
        importMessage = nil
        Task {
            var ok = 0
            var bad = 0
            var lastError = ""
            for item in items {
                do {
                    guard let v = try await item.loadTransferable(type: PickedVideo.self) else {
                        bad += 1
                        continue
                    }
                    let m = try await ImportStore.add(file: v.url, title: ImportStore.titleStamp(ok + 1), moveSource: true)
                    library.addImported(m)
                    ok += 1
                } catch {
                    bad += 1
                    lastError = error.localizedDescription
                }
            }
            pickedItems = []
            offline.refresh()
            finishImport(ok: ok, bad: bad, lastError: lastError)
        }
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, !urls.isEmpty else { return }
        importing = true
        importMessage = nil
        Task {
            var ok = 0
            var bad = 0
            var lastError = ""
            for url in urls {
                let access = url.startAccessingSecurityScopedResource()
                do {
                    let title = url.deletingPathExtension().lastPathComponent
                    let m = try await ImportStore.add(file: url, title: title, moveSource: false)
                    library.addImported(m)
                    ok += 1
                } catch {
                    bad += 1
                    lastError = error.localizedDescription
                }
                if access { url.stopAccessingSecurityScopedResource() }
            }
            offline.refresh()
            finishImport(ok: ok, bad: bad, lastError: lastError)
        }
    }

    private var passText: String {
        let a = library.access
        if !a.needsPass { return "Free (no pass needed)" }
        if a.active { return a.ends.isEmpty ? "Active" : "Active until " + prettyDate(a.ends) }
        return "No pass (30-second previews only)"
    }

    private var downloadPassText: String {
        let a = library.access
        if !a.needsPass { return "Free" }
        if a.downloadActive { return a.downloadEnds.isEmpty ? "Active" : "Active until " + prettyDate(a.downloadEnds) }
        return "No download pass"
    }

    private var playable: [Movie] {
        return library.allMovies.filter { $0.canPlay && $0.available }
    }

    private var missing: Int {
        return playable.filter { !offline.have.contains($0.id) }.count
    }

    private var cannotPlay: Int {
        return library.allMovies.filter { !$0.canPlay }.count
    }

    private var sizeText: String {
        return ByteCountFormatter.string(fromByteCount: offline.bytes, countStyle: .file)
    }

    private func prettyDate(_ iso: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        guard let d = f.date(from: iso) else { return iso }
        let out = DateFormatter()
        out.dateStyle = .medium
        out.timeStyle = .short
        return out.string(from: d)
    }

    private func downloadAll() {
        if !library.access.canDownload {
            passFocus = "download"
            showPass = true
            return
        }
        offline.download(library.allMovies, session: session)
    }

    var body: some View {
        NavigationStack {
            List {
                if session.sessionExpired {
                    Section(footer: Text("The PC did not accept the saved sign-in. Your saved movies still play. Sign in again when the PC is open.")) {
                        Button("Sign in again") {
                            session.signOut()
                        }
                    }
                    .listRowBackground(Theme.card)
                }

                Section {
                    row("Name", session.name)
                    row("User name", session.username)
                    row("Watch pass", passText)
                    row("Download pass", downloadPassText)
                    if library.access.needsPass {
                        Button("Get a pass") {
                            passFocus = "watch"
                            showPass = true
                        }
                    }
                }
                .listRowBackground(Theme.card)

                Section(header: Text("Movies on this iPhone"),
                        footer: Text("Do this on your home Wi-Fi with Vyrel Movie Store open on the PC. Keep this app open while it downloads (the screen stays on). Saved movies play without the PC.")) {
                    row("Saved", String(offline.have.filter { $0 >= 0 }.count) + " of " + String(playable.count) + " movies")
                    row("Space used", sizeText)
                    if offline.running {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(offline.currentTitle + "  (" + String(offline.done + 1) + " of " + String(offline.total) + ")")
                                .font(.footnote)
                                .foregroundColor(.white)
                            ProgressView(value: offline.fraction).tint(Theme.accent)
                        }
                        Button("Stop downloading", role: .destructive) { offline.stop() }
                    } else {
                        Button("Download all movies to this iPhone") { downloadAll() }
                            .disabled(library.offline || missing == 0)
                    }
                    if let m = offline.message, !offline.running {
                        Text(m).font(.footnote).foregroundColor(Theme.muted)
                    }
                    if cannotPlay > 0 {
                        Text(String(cannotPlay) + " movies are in a format the app cannot play.")
                            .font(.footnote)
                            .foregroundColor(Theme.muted)
                    }
                    if !offline.have.isEmpty && !offline.running {
                        Button("Delete all downloads", role: .destructive) { confirmDelete = true }
                    }
                }
                .listRowBackground(Theme.card)

                Section(header: Text("PC")) {
                    row("Address", session.baseURL)
                    Button(session.offlineChosen ? "Connect to the PC" : "Refresh movie list") {
                        session.offlineChosen = false
                        Task {
                            await library.load(session)
                            if !library.offline {
                                await offline.syncImages(library.allMovies, session: session)
                            }
                        }
                    }
                }
                .listRowBackground(Theme.card)

                Section(header: Text("Import from this iPhone"),
                        footer: Text("Copies a video into the app so it plays with no PC and no Wi-Fi. Photos and Files both work. MKV, AVI and WMV play too.")) {
                    PhotosPicker(selection: $pickedItems, matching: .videos) {
                        Label("Import from Photos", systemImage: "photo.on.rectangle")
                    }
                    .disabled(importing)
                    Button {
                        showFiles = true
                    } label: {
                        Label("Import from Files", systemImage: "folder")
                    }
                    .disabled(importing)
                    if importing {
                        HStack(spacing: 8) {
                            ProgressView().tint(Theme.accent)
                            Text("Copying video to the app...").font(.footnote).foregroundColor(Theme.muted)
                        }
                    }
                    if let m = importMessage, !importing {
                        Text(m).font(.footnote).foregroundColor(Theme.muted)
                    }
                }
                .listRowBackground(Theme.card)

                Section {
                    Button("Sign out", role: .destructive) {
                        session.signOut()
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("Account")
            .sheet(isPresented: $showPass) {
                PassView(focus: passFocus)
            }
            .onChange(of: pickedItems) { items in
                importPhotos(items)
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: importTypes, allowsMultipleSelection: true) { result in
                importFiles(result)
            }
            .confirmationDialog("Delete all movies saved on this iPhone?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete all downloads", role: .destructive) {
                    offline.removeAll()
                    Task { await library.load(session) }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundColor(.white)
            Spacer()
            Text(value)
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.trailing)
        }
    }
}

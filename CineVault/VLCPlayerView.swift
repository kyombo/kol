import SwiftUI
import AVFoundation
import VLCKitSPM

struct VLCTrack: Identifiable, Hashable {
    let id: Int32
    let name: String
}

/// A view that tells us when it is really on screen: VLC must draw into a view that is already in the window.
final class VLCHostView: UIView {
    var onWindow: (() -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { onWindow?() }
    }
}

/// Plays MKV, AVI, WMV and other files the iPhone's own player cannot open, using VLC.
@MainActor
final class VLCModel: ObservableObject {
    let player = VLCMediaPlayer()
    let videoView = VLCHostView()

    @Published var playing = false
    @Published var buffering = true
    @Published var position = 0.0
    @Published var length = 0.0
    @Published var error: String?
    @Published var status = "starting"
    @Published var previewEnded = false
    private var previewLimit: Double?
    var note = ""
    private var pendingURL: URL?
    @Published var audioTracks: [VLCTrack] = []
    @Published var subtitleTracks: [VLCTrack] = []
    @Published var audioIndex: Int32 = -1
    @Published var subtitleIndex: Int32 = -1
    var scrubbing = false

    private var timer: Timer?
    private var movieId = 0
    private var onSave: ((Int, Int) -> Void)?
    private var resumeAt = 0.0
    private var resumeApplied = false
    private var ticks = 0
    private var lastSaved = 0.0

    init() {
        videoView.backgroundColor = .black
        player.drawable = videoView
        videoView.onWindow = { [weak self] in
            Task { @MainActor in self?.beginIfReady() }
        }
    }

    private func beginIfReady() {
        guard let url = pendingURL, videoView.window != nil else { return }
        pendingURL = nil
        player.drawable = videoView
        let media = VLCMedia(url: url)
        media.addOption(":network-caching=5000")      // slower links (Tailscale relay) need a bigger buffer
        media.addOption(":file-caching=2000")
        player.media = media
        player.play()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func start(url: URL, movieId: Int, resumeAt: Double, previewLimit: Double? = nil, onSave: @escaping (Int, Int) -> Void) {
        self.movieId = movieId
        self.onSave = onSave
        self.resumeAt = resumeAt
        self.previewLimit = previewLimit
        self.resumeApplied = resumeAt <= 5
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // the video still plays
        }
        pendingURL = url
        status = "waiting for the screen"
        beginIfReady()
    }

    private func tick() {
        ticks += 1
        let state = player.state
        var stateName = "other"
        switch state {
        case .opening: stateName = "opening"
        case .buffering: stateName = "buffering"
        case .playing: stateName = "playing"
        case .paused: stateName = "paused"
        case .stopped: stateName = "stopped"
        case .ended: stateName = "ended"
        case .error: stateName = "error"
        default: break
        }
        status = note + "VLC " + stateName + " " + String(player.time.intValue / 1000) + "s / " + String(Int((player.media?.length.intValue ?? 0) / 1000)) + "s"
        if ticks == 60 && state != .playing && error == nil {
            error = "The video does not start. Check that Vyrel Movie Store is open on the PC and the phone is on the same Wi-Fi."
        }
        playing = player.isPlaying
        switch state {
        case .opening, .buffering:
            buffering = !player.isPlaying
        case .error:
            buffering = false
            if error == nil { error = "This video cannot be played." }
        case .ended:
            buffering = false
            position = 0
            onSave?(movieId, 0)
            timer?.invalidate()
            timer = nil
            return
        default:
            buffering = false
        }
        let len = Double(player.media?.length.intValue ?? 0) / 1000
        if len > 0 { length = len }
        let now = Double(player.time.intValue) / 1000
        if !resumeApplied && player.isPlaying && length > 0 {
            resumeApplied = true
            if resumeAt < length - 60 { seek(to: resumeAt) }
            return
        }
        if let limit = previewLimit, now >= limit {
            player.pause()
            previewEnded = true
            timer?.invalidate()
            timer = nil
            return
        }
        if !scrubbing && now >= 0 { position = now }
        if now > 0 && (now - lastSaved >= 10 || lastSaved > now) {
            lastSaved = now
            onSave?(movieId, Int(now))
        }
        if ticks % 4 == 1 { refreshTracks() }
    }

    private func refreshTracks() {
        let names = (player.audioTrackNames as? [String]) ?? []
        let idx = (player.audioTrackIndexes as? [NSNumber])?.map { $0.int32Value } ?? []
        var a: [VLCTrack] = []
        for (i, n) in names.enumerated() where i < idx.count && idx[i] >= 0 {
            a.append(VLCTrack(id: idx[i], name: n))
        }
        let sNames = (player.videoSubTitlesNames as? [String]) ?? []
        let sIdx = (player.videoSubTitlesIndexes as? [NSNumber])?.map { $0.int32Value } ?? []
        var s: [VLCTrack] = []
        for (i, n) in sNames.enumerated() where i < sIdx.count {
            s.append(VLCTrack(id: sIdx[i], name: n))
        }
        if a != audioTracks { audioTracks = a }
        if s != subtitleTracks { subtitleTracks = s }
        audioIndex = player.currentAudioTrackIndex
        subtitleIndex = player.currentVideoSubTitleIndex
    }

    func togglePlay() {
        if player.isPlaying { player.pause() } else { player.play() }
        playing = player.isPlaying
    }

    func seek(to seconds: Double) {
        let s = max(0, seconds)
        player.time = VLCTime(int: Int32(s * 1000))
        position = s
    }

    func skip(_ seconds: Double) {
        seek(to: position + seconds)
    }

    func selectAudio(_ i: Int32) {
        player.currentAudioTrackIndex = i
        audioIndex = i
    }

    func selectSubtitle(_ i: Int32) {
        player.currentVideoSubTitleIndex = i
        subtitleIndex = i
    }

    func stop() {
        var seconds = Double(player.time.intValue) / 1000
        if seconds < 0 { seconds = 0 }
        if length > 0 && seconds > length - 60 { seconds = 0 }
        if movieId != 0 { onSave?(movieId, Int(seconds)) }
        timer?.invalidate()
        timer = nil
        player.stop()
        player.drawable = nil
    }
}

private struct VLCSurface: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { return view }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct VLCPlayerView: View {
    @ObservedObject var model: VLCModel
    @State private var controls = true
    @State private var hideTask: DispatchWorkItem?

    private func clock(_ s: Double) -> String {
        let t = Int(max(0, s))
        let h = t / 3600, m = (t % 3600) / 60, sec = t % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%d:%02d", m, sec)
    }

    private func scheduleHide() {
        hideTask?.cancel()
        let w = DispatchWorkItem { withAnimation { controls = false } }
        hideTask = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
    }

    var body: some View {
        ZStack {
            VLCSurface(view: model.videoView)
                .ignoresSafeArea()
            Color.black.opacity(0.001)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation { controls.toggle() }
                    if controls { scheduleHide() }
                }
            VStack {
                Spacer()
                Text(model.status)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.7))
                    .padding(.bottom, 4)
            }
            .allowsHitTesting(false)
            if model.buffering {
                ProgressView().tint(.white).scaleEffect(1.4)
            }
            if controls {
                VStack {
                    HStack {
                        Spacer()
                        trackMenu
                    }
                    .padding(.trailing, 14)
                    .padding(.top, 14)
                    Spacer()
                    HStack(spacing: 34) {
                        Button { model.skip(-10); scheduleHide() } label: { icon("gobackward.10", 28) }
                        Button { model.togglePlay(); scheduleHide() } label: { icon(model.playing ? "pause.fill" : "play.fill", 40) }
                        Button { model.skip(10); scheduleHide() } label: { icon("goforward.10", 28) }
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Slider(value: Binding(get: { model.position },
                                              set: { model.position = $0 }),
                               in: 0...max(model.length, 1),
                               onEditingChanged: { editing in
                            model.scrubbing = editing
                            if !editing { model.seek(to: model.position) }
                            scheduleHide()
                        })
                        .tint(Theme.accent)
                        HStack {
                            Text(clock(model.position))
                            Spacer()
                            Text(clock(model.length))
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.white)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 14)
                }
                .background(LinearGradient(colors: [.black.opacity(0.5), .clear, .black.opacity(0.6)],
                                           startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false))
            }
        }
        .onAppear { scheduleHide() }
    }

    private func icon(_ name: String, _ size: CGFloat) -> some View {
        Image(systemName: name)
            .font(.system(size: size))
            .foregroundColor(.white)
            .frame(width: 56, height: 56)
    }

    @ViewBuilder private var trackMenu: some View {
        if model.audioTracks.count > 1 || !model.subtitleTracks.isEmpty {
            Menu {
                if model.audioTracks.count > 1 {
                    Section("Audio") {
                        ForEach(model.audioTracks) { t in
                            Button {
                                model.selectAudio(t.id)
                            } label: {
                                if t.id == model.audioIndex { Label(t.name, systemImage: "checkmark") } else { Text(t.name) }
                            }
                        }
                    }
                }
                if !model.subtitleTracks.isEmpty {
                    Section("Subtitles") {
                        ForEach(model.subtitleTracks) { t in
                            Button {
                                model.selectSubtitle(t.id)
                            } label: {
                                if t.id == model.subtitleIndex { Label(t.name, systemImage: "checkmark") } else { Text(t.name) }
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "captions.bubble")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Circle())
            }
        }
    }
}

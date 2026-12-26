import SwiftUI
import AVFoundation
import MediaPlayer
import CoreImage

struct Song: Identifiable {
    let url: URL
    var title: String
    var artist = ""
    var art: UIImage?
    var id: URL { url }
}

/// Compatibility facade used by the existing SwiftUI screens.
/// Playback implementation is delegated to the dedicated audio layer.
@MainActor
final class Player: NSObject, ObservableObject {
    @Published var songs: [Song] = []
    @Published var current: Song?
    @Published var playing = false
    @Published var time = 0.0
    @Published var shuffle = false {
        didSet { if shuffle != oldValue { shuffle ? rebuildShuffleBag() : shuffleBag.removeAll() } }
    }
    @Published var repeatMode = 1 // 0 off, 1 all, 2 one
    @Published var tint = Color.purple
    @Published private(set) var playbackError: String?

    private let engine = AudioEngine()
    private let audioSession = AudioSessionManager()
    private let nowPlaying = NowPlayingManager()
    private let remoteCommands = RemoteCommandManager()
    private var shuffleBag: [URL] = []
    private var shuffleHistory: [URL] = []
    private var wasPlayingBeforeInterruption = false
    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    var duration: Double { engine.duration }

    override init() {
        super.init()
        configureAudioLayer()
    }

    deinit {
        remoteCommands.removeAll()
        nowPlaying.clear()
    }

    private func configureAudioLayer() {
        do {
            try audioSession.configure()
        } catch {
            playbackError = error.localizedDescription
            NSLog("[Lenny] %@", error.localizedDescription)
        }

        audioSession.onInterruptionBegan = { [weak self] in
            guard let self else { return }
            self.wasPlayingBeforeInterruption = self.playing
            self.pause()
        }
        audioSession.onInterruptionEndedShouldResume = { [weak self] in
            guard let self, self.wasPlayingBeforeInterruption else { return }
            self.wasPlayingBeforeInterruption = false
            self.resume()
        }
        audioSession.onOutputDisconnected = { [weak self] in self?.pause() }

        engine.onPlaybackEnded = { [weak self] in self?.handlePlaybackEnded() }
        engine.onFailure = { [weak self] error in
            self?.playbackError = error.localizedDescription
            self?.playing = false
            self?.refreshNowPlaying()
        }
        engine.onStateChanged = { [weak self] in self?.synchronizeEngineState() }

        remoteCommands.install(
            onPlay: { [weak self] in self?.resume() },
            onPause: { [weak self] in self?.pause() },
            onNext: { [weak self] in self?.next() },
            onPrevious: { [weak self] in self?.next(-1) },
            onSeek: { [weak self] position in self?.seek(position) }
        )
    }

    func scan() async {
        let types = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "flac", "caf"]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var found: [Song] = []

        for url in files where types.contains(url.pathExtension.lowercased()) {
            var song = Song(url: url, title: url.deletingPathExtension().lastPathComponent)
            let metadata = (try? await AVURLAsset(url: url).load(.commonMetadata)) ?? []
            for item in metadata {
                if item.commonKey == .commonKeyTitle, let value = try? await item.load(.stringValue) {
                    song.title = value
                }
                if item.commonKey == .commonKeyArtist, let value = try? await item.load(.stringValue) {
                    song.artist = value
                }
                if item.commonKey == .commonKeyArtwork, let data = try? await item.load(.dataValue) {
                    song.art = UIImage(data: data)?.preparingThumbnail(of: CGSize(width: 600, height: 600))
                }
            }
            found.append(song)
        }

        songs = found.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        if let current, !songs.contains(where: { $0.url == current.url }) {
            self.current = nil
            engine.stop()
            nowPlaying.clear()
        }
        rebuildShuffleBag()
    }

    func add(_ urls: [URL]) {
        for url in urls {
            let hasScopedAccess = url.startAccessingSecurityScopedResource()
            defer { if hasScopedAccess { url.stopAccessingSecurityScopedResource() } }

            let destination = folder.appendingPathComponent(url.lastPathComponent)
            guard !FileManager.default.fileExists(atPath: destination.path) else { continue }
            do {
                try FileManager.default.copyItem(at: url, to: destination)
            } catch {
                playbackError = "Could not import \(url.lastPathComponent): \(error.localizedDescription)"
                NSLog("[Lenny] Import failed: %@", error.localizedDescription)
            }
        }
        Task { await scan() }
    }

    func play(_ song: Song) {
        start(song, recordShuffleHistory: true)
    }

    private func start(_ song: Song, recordShuffleHistory: Bool) {
        playbackError = nil
        do {
            try audioSession.activate()
        } catch {
            playbackError = error.localizedDescription
            NSLog("[Lenny] %@", error.localizedDescription)
            return
        }

        let previousURL = current?.url
        if shuffle && recordShuffleHistory {
            recordShuffleSelection(song.url, previousURL: previousURL)
        }
        current = song
        time = 0
        tint = song.art?.average ?? .purple
        engine.load(song.url, autoplay: true)
        refreshNowPlaying()
    }

    func resume() {
        guard current != nil else {
            if let first = songs.first { play(first) }
            return
        }
        do {
            try audioSession.activate()
            engine.play()
            synchronizeEngineState()
        } catch {
            playbackError = error.localizedDescription
            NSLog("[Lenny] %@", error.localizedDescription)
        }
    }

    func pause() {
        engine.pause()
        synchronizeEngineState()
    }

    func toggle() {
        if playing { pause() } else { resume() }
    }

    func seek(_ seconds: Double) {
        engine.seek(to: seconds) { [weak self] succeeded in
            guard let self else { return }
            if !succeeded { self.playbackError = self.engine.errorMessage }
            self.synchronizeEngineState()
        }
    }

    /// step < 0 moves backward; step > 0 moves forward.
    func next(_ step: Int = 1) {
        guard !songs.isEmpty, let current,
              let currentIndex = songs.firstIndex(where: { $0.url == current.url }) else {
            if let first = songs.first { play(first) }
            return
        }

        if step < 0 {
            if shuffle, let previousURL = shuffleHistory.popLast(),
               let previousSong = songs.first(where: { $0.url == previousURL }) {
                start(previousSong, recordShuffleHistory: false)
                return
            }
            let previousIndex = (currentIndex - 1 + songs.count) % songs.count
            play(songs[previousIndex])
            return
        }

        if shuffle {
            if shuffleBag.isEmpty { rebuildShuffleBag() }
            guard let nextURL = shuffleBag.popLast(),
                  let nextSong = songs.first(where: { $0.url == nextURL }) else { return }
            play(nextSong)
            return
        }

        let nextIndex = (currentIndex + 1) % songs.count
        play(songs[nextIndex])
    }

    private func handlePlaybackEnded() {
        guard let current else { stopPlaybackAndClearSystemInfo(); return }
        if repeatMode == 2 {
            engine.seek(to: 0) { [weak self] finished in
                guard let self, finished else { return }
                self.resume()
            }
            return
        }

        if shuffle {
            if shuffleBag.isEmpty {
                guard repeatMode == 1 else { stopPlaybackAndClearSystemInfo(); return }
                rebuildShuffleBag(excluding: current.url)
            }
            guard let nextURL = shuffleBag.popLast(),
                  let nextSong = songs.first(where: { $0.url == nextURL }) else {
                stopPlaybackAndClearSystemInfo()
                return
            }
            play(nextSong)
            return
        }

        guard let index = songs.firstIndex(where: { $0.url == current.url }) else {
            stopPlaybackAndClearSystemInfo()
            return
        }
        let nextIndex = index + 1
        if nextIndex < songs.count {
            play(songs[nextIndex])
        } else if repeatMode == 1, let first = songs.first {
            play(first)
        } else {
            stopPlaybackAndClearSystemInfo()
        }
    }

    private func stopPlaybackAndClearSystemInfo() {
        engine.stop()
        playing = false
        time = 0
        nowPlaying.clear()
        audioSession.deactivate()
    }

    private func rebuildShuffleBag(excluding url: URL? = nil) {
        let currentURL = url ?? current?.url
        shuffleBag = songs.map(\.url).filter { $0 != currentURL }.shuffled()
    }

    private func recordShuffleSelection(_ url: URL, previousURL: URL?) {
        if let previous = previousURL, previous != url {
            shuffleHistory.append(previous)
            if shuffleHistory.count > max(1, songs.count * 2) { shuffleHistory.removeFirst() }
        }
        shuffleBag.removeAll { $0 == url }
    }

    private func synchronizeEngineState() {
        time = engine.currentTime
        playing = engine.isPlaying
        refreshNowPlaying()
    }

    private func refreshNowPlaying() {
        guard let current else { nowPlaying.clear(); return }
        nowPlaying.update(
            title: current.title,
            artist: current.artist,
            duration: engine.duration,
            elapsedTime: engine.currentTime,
            isPlaying: engine.isPlaying,
            artwork: current.art
        )
    }
}

extension UIImage {
    var average: Color? {
        guard let ci = CIImage(image: self),
              let output = CIFilter(name: "CIAreaAverage", parameters: [
                kCIInputImageKey: ci,
                kCIInputExtentKey: CIVector(cgRect: ci.extent)
              ])?.outputImage else { return nil }

        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext().render(
            output,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        UIColor(
            red: CGFloat(pixel[0]) / 255,
            green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255,
            alpha: 1
        ).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)

        return Color(
            hue: Double(hue),
            saturation: Double(max(saturation, 0.5)),
            brightness: Double(max(brightness, 0.7))
        )
    }
}

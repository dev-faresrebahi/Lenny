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

final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var songs: [Song] = []
    @Published var current: Song?
    @Published var playing = false
    @Published var time = 0.0
    @Published var shuffle = false
    @Published var repeatMode = 1 // 0 off, 1 all, 2 one
    @Published var tint = Color.purple
    private var audio: AVAudioPlayer?
    private var bag: [URL] = []
    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var duration: Double { audio?.duration ?? 0 }

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in self?.resume(); return .success }
        c.pauseCommand.addTarget { [weak self] _ in self?.pause(); return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in self?.next(); return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in self?.next(-1); return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            if let e = e as? MPChangePlaybackPositionCommandEvent { self?.seek(e.positionTime) }
            return .success
        }
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            if n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue { self?.pause() }
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            if n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { self?.pause() }
        }
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, self.playing else { return }
            self.time = self.audio?.currentTime ?? 0
        }
    }

    func scan() async {
        let types = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "flac", "caf"]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var found: [Song] = []
        for url in files where types.contains(url.pathExtension.lowercased()) {
            var song = Song(url: url, title: url.deletingPathExtension().lastPathComponent)
            let meta = (try? await AVURLAsset(url: url).load(.commonMetadata)) ?? []
            for item in meta {
                if item.commonKey == .commonKeyTitle, let v = try? await item.load(.stringValue) { song.title = v }
                if item.commonKey == .commonKeyArtist, let v = try? await item.load(.stringValue) { song.artist = v }
                if item.commonKey == .commonKeyArtwork, let d = try? await item.load(.dataValue) {
                    song.art = UIImage(data: d)?.preparingThumbnail(of: CGSize(width: 600, height: 600))
                }
            }
            found.append(song)
        }
        let sorted = found.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        await MainActor.run { self.songs = sorted }
    }

    func add(_ urls: [URL]) {
        for u in urls {
            let scoped = u.startAccessingSecurityScopedResource()
            let dest = folder.appendingPathComponent(u.lastPathComponent)
            if !FileManager.default.fileExists(atPath: dest.path) { try? FileManager.default.copyItem(at: u, to: dest) }
            if scoped { u.stopAccessingSecurityScopedResource() }
        }
        Task { await scan() }
    }

    func play(_ song: Song) {
        guard let a = try? AVAudioPlayer(contentsOf: song.url) else { return }
        audio?.stop()
        audio = a
        a.delegate = self
        current = song
        time = 0
        tint = song.art?.average ?? .purple
        resume()
    }
    func resume() {
        guard let audio else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        playing = audio.play()
        info()
    }
    func pause() { audio?.pause(); playing = false; info() }
    func toggle() {
        if playing { pause() }
        else if current != nil { resume() }
        else if let first = songs.first { play(first) }
    }
    func seek(_ t: Double) { audio?.currentTime = t; time = t; info() }
    func next(_ step: Int = 1) {
        guard let current, let i = songs.firstIndex(where: { $0.url == current.url }) else { return }
        if shuffle && step > 0 {
            if bag.isEmpty { bag = songs.map(\.url).filter { $0 != current.url }.shuffled() }
            if let u = bag.popLast(), let s = songs.first(where: { $0.url == u }) { play(s); return }
        }
        play(songs[(i + step + songs.count) % songs.count])
    }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if repeatMode == 2, let current { play(current) }
        else if repeatMode == 0, !shuffle, current?.url == songs.last?.url { playing = false; time = 0; info() }
        else { next() }
    }
    private func info() {
        guard let current else { return }
        var i: [String: Any] = [
            MPMediaItemPropertyTitle: current.title,
            MPMediaItemPropertyArtist: current.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: audio?.currentTime ?? 0,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
        if let art = current.art { i[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: art.size) { _ in art } }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = i
    }
}

extension UIImage {
    var average: Color? {
        guard let ci = CIImage(image: self),
              let out = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)])?.outputImage else { return nil }
        var p = [UInt8](repeating: 0, count: 4)
        CIContext().render(out, toBitmap: &p, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0
        UIColor(red: CGFloat(p[0]) / 255, green: CGFloat(p[1]) / 255, blue: CGFloat(p[2]) / 255, alpha: 1).getHue(&h, saturation: &s, brightness: &b, alpha: nil)
        return Color(hue: Double(h), saturation: Double(max(s, 0.5)), brightness: Double(max(b, 0.7)))
    }
}

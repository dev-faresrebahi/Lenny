import AVFoundation
import Combine
import Foundation

/// Owns the AVPlayer instance and all item/time observers.
@MainActor
final class AudioEngine: ObservableObject {
    enum EngineError: LocalizedError {
        case itemFailed(String)
        case invalidSeek

        var errorDescription: String? {
            switch self {
            case .itemFailed(let message): return message
            case .invalidSeek: return "The requested playback position is invalid."
            }
        }
    }

    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var isReady = false
    @Published private(set) var errorMessage: String?

    var onPlaybackEnded: (() -> Void)?
    var onFailure: ((Error) -> Void)?
    var onStateChanged: (() -> Void)?

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var itemStatusObservation: NSKeyValueObservation?
    private var shouldAutoplayWhenReady = false

    init() {
        player.actionAtItemEnd = .pause
        installPeriodicTimeObserver()
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        itemStatusObservation?.invalidate()
    }

    func load(_ url: URL, autoplay: Bool = true) {
        removeCurrentItemObservers()
        currentTime = 0
        duration = 0
        isPlaying = false
        isReady = false
        errorMessage = nil
        shouldAutoplayWhenReady = autoplay

        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)

        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch observedItem.status {
                case .readyToPlay:
                    self.isReady = true
                    let seconds = CMTimeGetSeconds(observedItem.duration)
                    self.duration = seconds.isFinite && seconds > 0 ? seconds : 0
                    if self.shouldAutoplayWhenReady { self.play() }
                    self.onStateChanged?()
                case .failed:
                    let error = observedItem.error ?? EngineError.itemFailed("The audio file could not be played.")
                    self.errorMessage = error.localizedDescription
                    self.isReady = false
                    self.isPlaying = false
                    self.onFailure?(error)
                    self.onStateChanged?()
                case .unknown:
                    break
                @unknown default:
                    break
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isPlaying = false
                self.currentTime = self.duration
                self.onPlaybackEnded?()
                self.onStateChanged?()
            }
        }
    }

    func play() {
        guard isReady, player.currentItem != nil else { return }
        player.play()
        isPlaying = true
        onStateChanged?()
    }

    func pause() {
        player.pause()
        isPlaying = false
        onStateChanged?()
    }

    func stop() {
        player.pause()
        player.seek(to: .zero)
        currentTime = 0
        isPlaying = false
        onStateChanged?()
    }

    func seek(to seconds: Double, completion: ((Bool) -> Void)? = nil) {
        guard seconds.isFinite, seconds >= 0 else {
            let error = EngineError.invalidSeek
            errorMessage = error.localizedDescription
            onFailure?(error)
            completion?(false)
            return
        }
        let upperBound = duration > 0 ? min(seconds, duration) : seconds
        let target = CMTime(seconds: upperBound, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if finished { self.currentTime = upperBound }
                self.onStateChanged?()
                completion?(finished)
            }
        }
    }

    private func installPeriodicTimeObserver() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            let seconds = CMTimeGetSeconds(time)
            Task { @MainActor [weak self] in
                guard let self, seconds.isFinite, seconds >= 0 else { return }
                self.currentTime = seconds
                if let item = self.player.currentItem {
                    let total = CMTimeGetSeconds(item.duration)
                    if total.isFinite && total > 0 { self.duration = total }
                }
                self.isPlaying = self.player.timeControlStatus == .playing
                self.onStateChanged?()
            }
        }
    }

    private func removeCurrentItemObservers() {
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
    }
}

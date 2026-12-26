import AVFoundation
import Foundation

/// Configures the app's playback audio session and reports system audio events.
@MainActor
final class AudioSessionManager {
    enum SessionError: LocalizedError {
        case configurationFailed(Error)
        case activationFailed(Error)

        var errorDescription: String? {
            switch self {
            case .configurationFailed(let error): return "Audio session setup failed: \(error.localizedDescription)"
            case .activationFailed(let error): return "Audio session activation failed: \(error.localizedDescription)"
            }
        }
    }

    var onInterruptionBegan: (() -> Void)?
    var onInterruptionEndedShouldResume: (() -> Void)?
    var onOutputDisconnected: (() -> Void)?

    private let session = AVAudioSession.sharedInstance()
    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor [weak self] in self?.handleInterruption(notification) }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: session,
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor [weak self] in self?.handleRouteChange(notification) }
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    func configure() throws {
        do {
            try session.setCategory(.playback, mode: .default, options: [])
        } catch {
            throw SessionError.configurationFailed(error)
        }
    }

    func activate() throws {
        do {
            try session.setActive(true)
        } catch {
            throw SessionError.activationFailed(error)
        }
    }

    func deactivate() {
        do {
            try session.setActive(false, options: [.notifyOthersOnDeactivation])
        } catch {
            NSLog("[Lenny] Audio session deactivation failed: %@", error.localizedDescription)
        }
    }

    private func handleInterruption(_ notification: Notification) {
        guard
            let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: rawType)
        else { return }

        switch type {
        case .began:
            onInterruptionBegan?()
        case .ended:
            let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
            if options.contains(.shouldResume) { onInterruptionEndedShouldResume?() }
        @unknown default:
            break
        }
    }

    private func handleRouteChange(_ notification: Notification) {
        guard
            let rawReason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
            let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason)
        else { return }

        if reason == .oldDeviceUnavailable { onOutputDisconnected?() }
    }
}

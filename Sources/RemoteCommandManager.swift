import MediaPlayer

/// Installs and owns all system remote-command targets.
@MainActor
final class RemoteCommandManager {
    private let center = MPRemoteCommandCenter.shared()
    private var registrations: [(command: MPRemoteCommand, token: Any)] = []

    func install(
        onPlay: @escaping () -> Void,
        onPause: @escaping () -> Void,
        onNext: @escaping () -> Void,
        onPrevious: @escaping () -> Void,
        onSeek: @escaping (Double) -> Void
    ) {
        removeAll()
        register(center.playCommand) { _ in onPlay(); return .success }
        register(center.pauseCommand) { _ in onPause(); return .success }
        register(center.nextTrackCommand) { _ in onNext(); return .success }
        register(center.previousTrackCommand) { _ in onPrevious(); return .success }
        register(center.changePlaybackPositionCommand) { event in
            guard let position = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            onSeek(position.positionTime)
            return .success
        }
        setEnabled(true)
    }

    func setEnabled(_ enabled: Bool) {
        center.playCommand.isEnabled = enabled
        center.pauseCommand.isEnabled = enabled
        center.nextTrackCommand.isEnabled = enabled
        center.previousTrackCommand.isEnabled = enabled
        center.changePlaybackPositionCommand.isEnabled = enabled
    }

    func removeAll() {
        registrations.forEach { $0.command.removeTarget($0.token) }
        registrations.removeAll()
        setEnabled(false)
    }

    private func register(_ command: MPRemoteCommand, handler: @escaping (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus) {
        let token = command.addTarget(handler: handler)
        registrations.append((command, token))
    }

    deinit {
        registrations.forEach { $0.command.removeTarget($0.token) }
    }
}

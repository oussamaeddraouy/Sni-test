import AVFoundation
import AVKit
import MediaPlayer
import SwiftUI

@MainActor
final class DirectPlayer: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var source: URL?
    @Published private(set) var title = ""
    @Published private(set) var speed: Float = 1
    @Published private(set) var playing = false
    @Published private(set) var loading = false
    @Published var errorKey: String?
    @Published private(set) var position: Double = 0
    @Published private(set) var duration: Double = 0
    private var timeObserver: Any?
    private var observations: [NSKeyValueObservation] = []
    private var commandTargets: [(MPRemoteCommand, Any)] = []
    private var endObserver: NSObjectProtocol?
    private var ownsNowPlaying = false
    var beforePlay: (() -> Void)?

    init() {
        player.allowsExternalPlayback = true
        player.automaticallyWaitsToMinimizeStalling = true
    }

    func open(_ url: URL) {
        stop()
        beforePlay?()
        source = url
        ownsNowPlaying = true
        title = url.lastPathComponent.removingPercentEncoding ?? url.host ?? "Media"
        if title.isEmpty { title = url.host ?? "Media" }
        speed = 1
        errorKey = nil
        loading = true
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        configureAudio()
        observations = [
            player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.updateStatus() }
            },
            item.observe(\.status, options: [.initial, .new]) { [weak self, weak item] _, _ in
                DispatchQueue.main.async {
                    guard let self, let item, self.player.currentItem === item else { return }
                    if item.status == .failed {
                        self.errorKey = "player.failed"
                        self.loading = false
                    }
                    self.updateStatus()
                }
            }
        ]
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main) { [weak self] _ in
            Task { @MainActor in self?.updateClock() }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.updateStatus() }
        }
        installRemoteCommands()
        player.playImmediately(atRate: speed)
        updateNowPlaying()
    }

    func play() {
        guard source != nil else { return }
        beforePlay?()
        ownsNowPlaying = true
        if commandTargets.isEmpty { installRemoteCommands() }
        configureAudio()
        player.playImmediately(atRate: speed)
    }
    func pause() { player.pause(); updateStatus() }
    func toggle() { if playing { pause() } else { play() } }
    func yieldToWeb() {
        guard source != nil else { return }
        ownsNowPlaying = false
        player.pause()
        for (command, target) in commandTargets { command.removeTarget(target) }
        commandTargets.removeAll()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        updateStatus()
    }
    func changeSpeed(_ value: Float) {
        speed = value
        if playing { player.rate = value }
        updateNowPlaying()
    }
    func seek(_ seconds: Double) {
        guard seconds.isFinite, seconds >= 0 else { return }
        let bounded = duration > 0 ? min(seconds, duration) : seconds
        player.seek(to: CMTime(seconds: bounded, preferredTimescale: 600))
    }
    func skip(_ delta: Double) {
        guard duration > 0 else { return }
        seek(max(position + delta, 0))
    }

    func stop() {
        guard source != nil else { return }
        let shouldDeactivateAudio = ownsNowPlaying
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver); self.timeObserver = nil }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver); self.endObserver = nil }
        observations.removeAll()
        for (command, target) in commandTargets { command.removeTarget(target) }
        commandTargets.removeAll()
        player.replaceCurrentItem(with: nil)
        if ownsNowPlaying { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }
        ownsNowPlaying = false
        source = nil
        position = 0
        duration = 0
        playing = false
        loading = false
        errorKey = nil
        if shouldDeactivateAudio {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func configureAudio() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            errorKey = "player.audioSession"
        }
    }

    private func updateStatus() {
        guard source != nil else { return }
        let wasPlaying = playing
        playing = player.timeControlStatus == .playing
        if playing && !wasPlaying {
            beforePlay?()
            if !ownsNowPlaying {
                ownsNowPlaying = true
                if commandTargets.isEmpty { installRemoteCommands() }
                configureAudio()
            }
        }
        loading = player.currentItem?.status != .failed &&
            (player.currentItem?.status == .unknown || player.timeControlStatus == .waitingToPlayAtSpecifiedRate)
        updateClock()
    }

    private func updateClock() {
        guard source != nil else { return }
        let seconds = player.currentTime().seconds
        let length = player.currentItem?.duration.seconds ?? 0
        position = seconds.isFinite ? max(0, seconds) : 0
        duration = length.isFinite ? max(0, length) : 0
        updateNowPlaying()
    }

    private func updateNowPlaying() {
        guard source != nil, ownsNowPlaying else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: player.rate,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: speed,
            MPNowPlayingInfoPropertyIsLiveStream: duration == 0 && player.currentItem?.status == .readyToPlay
        ]
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPRemoteCommandCenter.shared().changePlaybackPositionCommand.isEnabled = duration > 0
        MPRemoteCommandCenter.shared().skipForwardCommand.isEnabled = duration > 0
        MPRemoteCommandCenter.shared().skipBackwardCommand.isEnabled = duration > 0
    }

    private func installRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        func add(_ command: MPRemoteCommand, handler: @escaping (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus) {
            command.isEnabled = true
            commandTargets.append((command, command.addTarget(handler: handler)))
        }
        add(center.playCommand) { [weak self] _ in Task { @MainActor in self?.play() }; return .success }
        add(center.pauseCommand) { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        add(center.togglePlayPauseCommand) { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.preferredIntervals = [15]
        add(center.skipForwardCommand) { [weak self] _ in Task { @MainActor in self?.skip(15) }; return .success }
        add(center.skipBackwardCommand) { [weak self] _ in Task { @MainActor in self?.skip(-15) }; return .success }
        add(center.changePlaybackPositionCommand) { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let time = event.positionTime
            Task { @MainActor in self?.seek(time) }
            return .success
        }
    }
}

@MainActor
struct NativePlayerSurface: UIViewControllerRepresentable {
    let player: AVPlayer
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.showsPlaybackControls = true
        controller.videoGravity = .resizeAspect
        return controller
    }
    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }
}

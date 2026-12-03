import AVFoundation
import Flutter
import MediaPlayer
import UIKit

/// The `audio` channel (ARQ-28, ARQ-73): narration playback with `NarrationPlayer`
/// (AVAudioEngine). Methods on `postilla/audio`: `load(path, title, subtitle)` → duration in ms,
/// `play`, `pause`, `seek(ms)`, `stop`, `position` → ms, `notificationPermission`,
/// `requestNotificationPermission`. Events on `postilla/audio/events`, every 100 ms while
/// playing and on every change: `position` (ms), `playing` and `ended`.
final class AudioChannel: NSObject, FlutterStreamHandler {
  private let player = NarrationPlayer()
  private var sink: FlutterEventSink?
  private var timer: Timer?
  private var interruption: NSObjectProtocol?
  private var routeChange: NSObjectProtocol?
  private var title = ""
  private var subtitle = "Postilla"
  private var durationMs = 0
  private var sessionActive = false
  private var ranOnSpeaker = false
  private lazy var artwork: MPMediaItemArtwork? = Self.loadAppIconArtwork()

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    FlutterMethodChannel(name: "postilla/audio", binaryMessenger: messenger).setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
    FlutterEventChannel(name: "postilla/audio/events", binaryMessenger: messenger).setStreamHandler(self)
    player.changed = { [weak self] in
      guard let self else { return }
      self.timer?.invalidate()
      if self.player.ended {
        self.clearNowPlaying()
      } else {
        self.updateNowPlaying()
      }
      self.send()
    }
    player.disconnected = { [weak self] in
      guard let self else { return false }
      return self.onSpeaker && !self.ranOnSpeaker
    }
    // A call or Siri takes the session: pause where it is (resuming is the reader's, LEI-15).
    interruption = NotificationCenter.default.addObserver(
      forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
    ) { [weak self] note in
      guard let self,
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
            AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
      self.pausePlayback()
    }
    routeChange = NotificationCenter.default.addObserver(
      forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
    ) { [weak self] note in
      guard let self else { return }
      if let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
         AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable {
        self.pausePlayback()
      }
      self.ranOnSpeaker = self.onSpeaker
    }
    setupRemoteCommands()
  }

  deinit {
    if let interruption { NotificationCenter.default.removeObserver(interruption) }
    if let routeChange { NotificationCenter.default.removeObserver(routeChange) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "load":
      timer?.invalidate()
      player.stop()
      clearNowPlaying()
      do {
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        let path = args?["path"] as? String ?? ""
        title = args?["title"] as? String ?? ""
        let sub = args?["subtitle"] as? String ?? ""
        subtitle = sub.isEmpty ? "Postilla" : sub
        durationMs = try player.load(URL(fileURLWithPath: path))
        result(durationMs)
      } catch {
        result(FlutterError(code: "playback", message: error.localizedDescription, details: nil))
      }
    case "play":
      do {
        try startPlayback()
        result(nil)
      } catch {
        result(FlutterError(code: "playback", message: error.localizedDescription, details: nil))
      }
    case "pause":
      pausePlayback()
      result(nil)
    case "seek":
      seekPlayback(to: args?["ms"] as? Int ?? 0)
      result(nil)
    case "stop":
      timer?.invalidate()
      player.stop()
      clearNowPlaying()
      result(nil)
    case "position":
      result(player.positionMs)
    case "notificationPermission", "requestNotificationPermission":
      result(true)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func startPlayback() throws {
    try AVAudioSession.sharedInstance().setActive(true)
    try player.play()
    sessionActive = true
    ranOnSpeaker = onSpeaker
    startTimer()
    updateNowPlaying()
    send()
  }

  private var onSpeaker: Bool {
    AVAudioSession.sharedInstance().currentRoute.outputs.contains {
      $0.portType == .builtInSpeaker || $0.portType == .builtInReceiver
    }
  }

  private func pausePlayback() {
    player.pause()
    timer?.invalidate()
    updateNowPlaying()
    send()
  }

  private func seekPlayback(to ms: Int) {
    let clamped = min(max(ms, 0), durationMs)
    player.seek(clamped)
    if !player.ended {
      updateNowPlaying()
      send()
    }
  }

  private func setupRemoteCommands() {
    let center = MPRemoteCommandCenter.shared()
    center.nextTrackCommand.isEnabled = false
    center.previousTrackCommand.isEnabled = false
    center.playCommand.isEnabled = true
    center.pauseCommand.isEnabled = true
    center.togglePlayPauseCommand.isEnabled = true
    center.skipBackwardCommand.isEnabled = true
    center.skipBackwardCommand.preferredIntervals = [10]
    center.skipForwardCommand.isEnabled = true
    center.skipForwardCommand.preferredIntervals = [10]
    center.changePlaybackPositionCommand.isEnabled = true

    center.playCommand.addTarget { [weak self] _ in
      guard let self, self.sessionActive else { return .noActionableNowPlayingItem }
      do {
        try self.startPlayback()
        return .success
      } catch {
        return .commandFailed
      }
    }
    center.pauseCommand.addTarget { [weak self] _ in
      guard let self, self.sessionActive else { return .noActionableNowPlayingItem }
      self.pausePlayback()
      return .success
    }
    center.togglePlayPauseCommand.addTarget { [weak self] _ in
      guard let self, self.sessionActive else { return .noActionableNowPlayingItem }
      if self.player.playing {
        self.pausePlayback()
      } else {
        do {
          try self.startPlayback()
        } catch {
          return .commandFailed
        }
      }
      return .success
    }
    center.skipBackwardCommand.addTarget { [weak self] event in
      guard let self, self.sessionActive else { return .noActionableNowPlayingItem }
      let sec = (event as? MPSkipIntervalCommandEvent)?.interval ?? 10
      self.seekPlayback(to: self.player.positionMs - Int(sec * 1000))
      return .success
    }
    center.skipForwardCommand.addTarget { [weak self] event in
      guard let self, self.sessionActive else { return .noActionableNowPlayingItem }
      let sec = (event as? MPSkipIntervalCommandEvent)?.interval ?? 10
      self.seekPlayback(to: self.player.positionMs + Int(sec * 1000))
      return .success
    }
    center.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let self, self.sessionActive,
            let e = event as? MPChangePlaybackPositionCommandEvent else { return .noActionableNowPlayingItem }
      self.seekPlayback(to: Int(e.positionTime * 1000))
      return .success
    }
  }

  private func updateNowPlaying() {
    guard sessionActive else { return }
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: title,
      MPMediaItemPropertyArtist: subtitle,
      MPMediaItemPropertyPlaybackDuration: Double(durationMs) / 1000.0,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(player.positionMs) / 1000.0,
      MPNowPlayingInfoPropertyPlaybackRate: player.playing ? 1.0 : 0.0,
      MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
    ]
    if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  private func clearNowPlaying() {
    sessionActive = false
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  private static func loadAppIconArtwork() -> MPMediaItemArtwork? {
    let icons = (Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])?["CFBundlePrimaryIcon"] as? [String: Any]
    let names = (icons?["CFBundleIconFiles"] as? [String]) ?? []
    let image = names.lazy.compactMap { UIImage(named: $0) }.first
      ?? UIImage(named: "AppIcon60x60")
      ?? UIImage(named: "AppIcon")
    guard let image else { return nil }
    return MPMediaItemArtwork(boundsSize: image.size) { _ in image }
  }

  private func startTimer() {
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.send() }
  }

  private func send() {
    sink?(["position": player.positionMs, "playing": player.playing, "ended": player.ended])
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }
}

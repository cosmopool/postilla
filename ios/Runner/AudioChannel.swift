import AVFoundation
import Flutter

/// The `audio` channel (ARQ-28, ARQ-73): narration playback with AVAudioPlayer, which plays the
/// Ogg Opus narration (checked on macOS 26 Core Audio). Methods on `postilla/audio`:
/// `load(path)` → duration in ms, `play`, `pause`, `seek(ms)`, `stop`, `position` → ms. Events on
/// `postilla/audio/events`, every 100 ms while playing and on every change: `position` (ms),
/// `playing` and `ended`.
final class AudioChannel: NSObject, FlutterStreamHandler, AVAudioPlayerDelegate {
  private var player: AVAudioPlayer?
  private var sink: FlutterEventSink?
  private var timer: Timer?
  private var ended = false

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    FlutterMethodChannel(name: "postilla/audio", binaryMessenger: messenger).setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
    FlutterEventChannel(name: "postilla/audio/events", binaryMessenger: messenger).setStreamHandler(self)
  }

  private func handle(_ call: FlutterMethodCall, _ result: FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "load":
      stop()
      do {
        // Plays with the ring/silent switch off too; pausing in the background is the Reader's (LEI-15).
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        let p = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: args?["path"] as? String ?? ""))
        p.delegate = self
        p.prepareToPlay()
        player = p
        result(Int(p.duration * 1000))
      } catch {
        result(FlutterError(code: "playback", message: error.localizedDescription, details: nil))
      }
    case "play":
      try? AVAudioSession.sharedInstance().setActive(true)
      ended = false
      player?.play()
      startTimer()
      send()
      result(nil)
    case "pause":
      player?.pause()
      timer?.invalidate()
      send()
      result(nil)
    case "seek":
      player?.currentTime = Double(args?["ms"] as? Int ?? 0) / 1000
      ended = false
      send()
      result(nil)
    case "stop":
      stop()
      result(nil)
    case "position":
      result(Int((player?.currentTime ?? 0) * 1000))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func startTimer() {
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.send() }
  }

  private func stop() {
    timer?.invalidate()
    player?.stop()
    player = nil
  }

  private func send() {
    guard let p = player else { return }
    sink?(["position": Int(p.currentTime * 1000), "playing": p.isPlaying, "ended": ended])
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    timer?.invalidate()
    ended = true
    send()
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

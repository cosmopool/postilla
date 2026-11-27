import AVFoundation
import Flutter

/// The `audio` channel (ARQ-28, ARQ-73): narration playback with `NarrationPlayer`
/// (AVAudioEngine). Methods on `postilla/audio`: `load(path)` → duration in ms, `play`, `pause`,
/// `seek(ms)`, `stop`, `position` → ms. Events on `postilla/audio/events`, every 100 ms while
/// playing and on every change: `position` (ms), `playing` and `ended`.
final class AudioChannel: NSObject, FlutterStreamHandler {
  private let player = NarrationPlayer()
  private var sink: FlutterEventSink?
  private var timer: Timer?
  private var interruption: NSObjectProtocol?

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    FlutterMethodChannel(name: "postilla/audio", binaryMessenger: messenger).setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
    FlutterEventChannel(name: "postilla/audio/events", binaryMessenger: messenger).setStreamHandler(self)
    player.changed = { [weak self] in
      self?.timer?.invalidate()
      self?.send()
    }
    // A call or Siri takes the session: pause where it is (resuming is the reader's, LEI-15).
    interruption = NotificationCenter.default.addObserver(
      forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
    ) { [weak self] note in
      guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
            AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
      self?.player.pause()
      self?.timer?.invalidate()
      self?.send()
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "load":
      timer?.invalidate()
      do {
        // Plays with the ring/silent switch off too; pausing in the background is the Reader's (LEI-15).
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        result(try player.load(URL(fileURLWithPath: args?["path"] as? String ?? "")))
      } catch {
        result(FlutterError(code: "playback", message: error.localizedDescription, details: nil))
      }
    case "play":
      do {
        try AVAudioSession.sharedInstance().setActive(true)
        try player.play()
        startTimer()
        send()
        result(nil)
      } catch {
        result(FlutterError(code: "playback", message: error.localizedDescription, details: nil))
      }
    case "pause":
      player.pause()
      timer?.invalidate()
      send()
      result(nil)
    case "seek":
      player.seek(args?["ms"] as? Int ?? 0)
      send()
      result(nil)
    case "stop":
      timer?.invalidate()
      player.stop()
      result(nil)
    case "position":
      result(player.positionMs)
    default:
      result(FlutterMethodNotImplemented)
    }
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

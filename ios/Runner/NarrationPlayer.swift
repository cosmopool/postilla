import AVFoundation

/// Narration playback on AVAudioEngine (ARQ-28, roadmap decision of 2026-11-27): `AVAudioFile`
/// decodes the Ogg Opus narration and an `AVAudioPlayerNode` plays it from an exact sample.
/// AVAudioPlayer is not used: its seek in this Ogg Opus keeps playing from 0:00 while
/// `currentTime` reports the target.
///
/// The position is the segment's first frame plus the frames the node has played since, so it
/// counts what was played, not what was asked for. Pause stops the node and the engine and keeps
/// the position; Play schedules the file again from there. Flutter-free, so a macOS check can
/// drive it with the engine in manual rendering mode.
final class NarrationPlayer {
  let engine: AVAudioEngine
  private let node = AVAudioPlayerNode()
  private var file: AVAudioFile?
  private var start: AVAudioFramePosition = 0 // the first frame of the scheduled segment
  private var played: AVAudioFramePosition = 0
  private var generation = 0 // a completion from a segment stopped since is stale
  private(set) var playing = false
  private(set) var ended = false
  /// Called on the main queue when the file plays to its end, or the engine stops by itself and
  /// doesn't start again.
  var changed: (() -> Void)?
  var disconnected: () -> Bool = { false }
  private var observer: NSObjectProtocol?

  init(engine: AVAudioEngine = AVAudioEngine()) {
    self.engine = engine
    engine.attach(node)
    // A route or format change (headphones or AirPods connected) stops the engine: start it
    // again and play on from the position, unless it is a disconnection, which pauses (LEI-15).
    observer = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
    ) { [weak self] _ in
      guard let self, self.playing else { return }
      if !self.disconnected() {
        let ms = self.positionMs
        do {
          try self.engine.start()
          self.seek(ms)
          return
        } catch {}
      }
      self.pause()
      self.changed?()
    }
  }

  deinit {
    if let observer { NotificationCenter.default.removeObserver(observer) }
    stop()
  }

  /// Opens the file; returns its duration in ms.
  func load(_ url: URL) throws -> Int {
    stop()
    let f = try AVAudioFile(forReading: url)
    file = f
    engine.connect(node, to: engine.mainMixerNode, format: f.processingFormat)
    engine.prepare()
    start = 0
    ended = false
    return Int(Double(f.length) / f.processingFormat.sampleRate * 1000)
  }

  var sampleRate: Double { file?.processingFormat.sampleRate ?? 48000 }

  /// The frame being played: the segment's first frame plus what the node played of it, as last
  /// seen while the engine ran.
  var frame: AVAudioFramePosition {
    guard let f = file else { return 0 }
    guard playing else { return start }
    if let t = node.lastRenderTime, let p = node.playerTime(forNodeTime: t), p.sampleTime > 0 {
      played = p.sampleTime
    }
    return min(start + played, f.length)
  }

  var positionMs: Int { Int(Double(frame) / sampleRate * 1000) }

  func play() throws {
    guard let f = file, !playing else { return }
    if ended || start >= f.length { start = 0 }
    if !engine.isRunning { try engine.start() }
    schedule(from: start)
    node.play()
    playing = true
    ended = false
  }

  func pause() {
    guard playing else { return }
    start = frame
    halt()
    engine.pause()
  }

  /// Moves to `ms`; keeps playing if it was.
  func seek(_ ms: Int) {
    guard let f = file else { return }
    let target = min(max(AVAudioFramePosition(Double(ms) / 1000 * sampleRate), 0), f.length)
    let was = playing
    if was { halt() }
    if target >= f.length {
      start = f.length
      ended = was
      if was {
        engine.pause()
        changed?()
      }
      return
    }
    start = target
    ended = false
    if was {
      schedule(from: start)
      node.play()
      playing = true
    }
  }

  func stop() {
    halt()
    engine.stop()
    file = nil
    start = 0
  }

  /// Stops the node; whatever it had scheduled is dropped.
  private func halt() {
    generation += 1
    node.stop()
    playing = false
  }

  private func schedule(from frame: AVAudioFramePosition) {
    guard let f = file else { return }
    let count = AVAudioFrameCount(f.length - frame)
    guard count > 0 else { return }
    generation += 1
    played = 0
    let g = generation
    node.scheduleSegment(f, startingFrame: frame, frameCount: count, at: nil, completionCallbackType: .dataRendered) { [weak self] _ in
      DispatchQueue.main.async {
        guard let self, self.generation == g, self.playing else { return }
        self.start = f.length
        self.playing = false
        self.ended = true
        self.node.stop()
        self.engine.pause()
        self.changed?()
      }
    }
  }
}

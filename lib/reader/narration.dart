// Narration playback (LEI-14, LEI-15, ARQ-28): the `audio` platform channel (ARQ-73), the
// position → sentence mapping, and the dock's transport.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../strings.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// The `audio` channel: Kotlin's ExoPlayer, Swift's AVAudioEngine. A failed call is logged by
/// its caller and leaves the transport hidden; nothing here throws.
///
/// The platform has one player for the whole app: the `Narration` that loaded last owns it. A
/// Reader replaced by "Próxima história" is disposed after the next one loaded, so only the
/// owner may stop it. The event channel has one listener too (cancelling a stream removes it, the
/// newer stream's included), so there is one subscription, and only the owner hears it: the next
/// story's `load` already sends events to the old one, which the next owner's `listen` cancels
/// before opening its own.
class Narration {
  static const _methods = MethodChannel('postilla/audio');
  static const _events = EventChannel('postilla/audio/events');
  static Narration? _owner;
  static StreamSubscription<Object?>? _sub;

  /// Loads `path` and takes the player; its duration in ms, or 0 when it couldn't be loaded.
  Future<int> load(String path, {String title = '', String subtitle = ''}) async {
    _owner = this;
    try {
      return await _methods.invokeMethod<int>('load', {'path': path, 'title': title, 'subtitle': subtitle}) ?? 0;
    } on PlatformException {
      return 0;
    } on MissingPluginException {
      return 0; // no audio channel on this platform
    }
  }

  Future<bool> hasNotificationPermission() async {
    try {
      return await _methods.invokeMethod<bool>('notificationPermission') ?? true;
    } on PlatformException {
      return true;
    } on MissingPluginException {
      return true;
    }
  }

  Future<bool> requestNotificationPermission() async {
    try {
      return await _methods.invokeMethod<bool>('requestNotificationPermission') ?? true;
    } on PlatformException {
      return true;
    } on MissingPluginException {
      return true;
    }
  }

  /// Where the player is now, in ms (what the integration tests compare with the marked
  /// sentence's times); 0 without a player.
  Future<int> position() async {
    try {
      return await _methods.invokeMethod<int>('position') ?? 0;
    } on PlatformException {
      return 0;
    } on MissingPluginException {
      return 0;
    }
  }

  Future<void> play() => _call('play');
  Future<void> pause() => _call('pause');
  Future<void> seek(int ms) => _call('seek', {'ms': ms});
  Future<void> stop() => _call('stop');

  Future<void> _call(String method, [Object? args]) async {
    try {
      await _methods.invokeMethod<void>(method, args);
    } on PlatformException {
      // A transport tap that fails does nothing (OFF-05's spirit: no error state).
    } on MissingPluginException {
      // No audio channel on this platform: nothing to stop.
    }
  }

  /// The position (ms), whether it plays, and whether it reached the end, as they change.
  Future<void> listen(void Function(int ms, bool playing, bool ended) on) async {
    await _sub?.cancel();
    _sub = _events.receiveBroadcastStream().listen((e) {
      if (_owner != this) return;
      final m = (e as Map).cast<String, Object?>();
      on((m['position'] as num? ?? 0).toInt(), m['playing'] == true, m['ended'] == true);
    });
  }

  /// Stops the player and its events, if this one still owns them.
  Future<void> dispose() async {
    if (_owner != this) return;
    _owner = null;
    final sub = _sub;
    _sub = null;
    final stopped = stop();
    await sub?.cancel();
    await stopped;
  }
}

/// The sentence being read at `ms`: the last whose start is at or before it, by binary search
/// over the story's sentence starts in reading order (ARQ-28); -1 before the first.
int sentenceAt(List<int> starts, int ms) {
  var lo = 0, hi = starts.length - 1, found = -1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (starts[mid] <= ms) {
      found = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return found;
}

/// The dock's transport (LEI-15): "Frase anterior", Play/Pause and "Ouvir de novo", three 44 px
/// targets in a fixed order that appear whole, so a second tap on the same spot always pauses.
class Transport extends StatelessWidget {
  const Transport({
    super.key,
    required this.playing,
    required this.started,
    required this.canGoBack,
    required this.onPlay,
    required this.onPrevious,
    required this.onAgain,
  });
  final bool playing;
  final bool started; // a sentence is marked: before the first Play both side buttons are off
  final bool canGoBack; // not on the story's first sentence
  final VoidCallback onPlay, onPrevious, onAgain;

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Semantics(
      container: true,
      label: ui.narrationGroup,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconBtn(Glyphs.skipBack, label: ui.previousSentence, onTap: started && canGoBack ? onPrevious : null),
        Pressable(
          onTap: onPlay,
          semanticLabel: playing ? ui.pauseNarration : (started ? ui.resumeNarration : ui.playFromHere),
          color: t.ink,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(child: Glyph(playing ? Glyphs.pause : Glyphs.play, size: 20, color: t.onInk, fill: true)),
          ),
        ),
        IconBtn(Glyphs.rotateCcw, label: ui.listenAgain, onTap: started ? onAgain : null),
      ]),
    );
  }
}

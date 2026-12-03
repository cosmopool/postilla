// Reader (LEI-01..12) and Reader with translation (TRA-01..09). Every paragraph
// is measured on open and only the ones near the screen are built (ARQ-52); the
// story's forms are resolved in batch to lemmas (ARQ-53). The split screen syncs scrolling by paragraph,
// led by the last half touched (TRA-07, ARQ-56).
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport, RenderSliver, ScrollDirection, SliverLayoutDimensions;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../db/db.dart';
import '../dictionary/dictionary.dart';
import '../library/library.dart' show genreName;
import '../settings/settings.dart';
import '../strings.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'narration.dart';
import 'paragraph.dart';
import 'titlepage.dart';

/// Opens the Reader full screen, without the tab bar (NAV-02), at the story's progress (BIB-09).
void openReader(BuildContext context, Story story, List<Story> catalog, Lists lists, IndexState state) {
  Navigator.of(context, rootNavigator: true).push(
    PushRoute(
      ReaderPage(story: story, catalog: catalog, lists: lists, state: state, targetFile: story.targetFile, nativeFile: story.nativeFile),
      settings: const RouteSettings(name: 'reader'),
    ),
  );
}

void warmReaderFonts() {
  final s = settings.value;
  for (final style in [T.reader(s.textSize, s.leading), T.lead, T.title, T.titleLg]) {
    TextPainter(text: TextSpan(text: 'Così è già più facile, però: «sì» — l’ultimo.', style: style), textDirection: TextDirection.ltr)
      ..layout()
      ..dispose();
  }
}

/// Next story (LEI-10): continuation of the work; else the next one at the same
/// level in catalog order that isn't `read`; else the first of the next level that isn't
/// (never two above).
Story nextStory(Story s, List<Story> catalog, {Set<StoryId> read = const {}}) {
  if (s.work.isNotEmpty) {
    for (final c in catalog) {
      if (c.work == s.work && c.part == s.part + 1) return c;
    }
  }
  final i = catalog.indexWhere((c) => c.id == s.id);
  for (var j = i + 1; j < catalog.length; j++) {
    if (catalog[j].level == s.level && !read.contains(catalog[j].id)) return catalog[j];
  }
  for (final c in catalog) {
    if (c.level.v == s.level.v + 1 && !read.contains(c.id)) return c;
  }
  return Story.nil;
}

/// Reader word: paragraph and index of the word in it.
typedef WordPos = ({int p, int w});

/// Split screen reading line: 24 px from the top of each half.
const _readingLine = 24.0;

/// The space under each paragraph.
const _paraGap = 16.0;

/// A half's paragraphs as measured (ARQ-52): what for (`key`), each one's top in the paragraph
/// list, its text's height and the painter that laid it out.
class _Measure {
  const _Measure(this.key, this.tops, this.heights, this.painters);
  final Object key;
  final List<double> tops;
  final List<double> heights;
  final List<TextPainter> painters; // each paragraph's text, laid out: handed to it when built

  double? extentOf(int i, SliverLayoutDimensions _) => i < heights.length ? heights[i] + _paraGap : null;
  static const none = _Measure(Object(), [], [], []);
}

enum _Part { bar, title, end, transport, translation, divider }

class _Paragraphs extends SliverChildBuilderDelegate {
  _Paragraphs(super.builder, {required super.childCount, required this.extent})
    : super(addRepaintBoundaries: false); // each paragraph is its own layer
  final double extent;

  @override
  double estimateMaxScrollOffset(int firstIndex, int lastIndex, double leadingScrollOffset, double trailingScrollOffset) => extent;
}

class ReaderPage extends StatefulWidget {
  const ReaderPage({
    super.key,
    required this.story,
    required this.catalog,
    required this.lists,
    required this.state,
    this.targetFile = true,
    this.nativeFile = true,
  });
  final Story story;
  final List<Story> catalog;
  final Lists lists;
  final IndexState state;

  /// Whether the story has its target and native files on the device (BIB-12, ARQ-23).
  final bool targetFile, nativeFile;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with TickerProviderStateMixin, WidgetsBindingObserver {
  List<Paragraph> _paras = const [];
  Map<String, List<EntryRef>> _lemmas = const {};
  bool _loaded = false;
  late ReaderOpening _opening = readerOpening(widget.state, targetFile: widget.targetFile, nativeFile: widget.nativeFile);
  bool _targetOnly = false; // "Ler sem tradução" during the wait (BIB-12)
  late Story _story = widget.story; // as the index has it once a wait ends

  // Highlight: paragraph, start and end word (-1 = none).
  int _selP = -1, _selS = -1, _selE = -1, _anchor = -1;
  bool _handles = false;
  WordPos? _pressed;
  WordPos? _focusWord; // keyboard (LEI-12)

  // Split screen
  late final AnimationController _open = AnimationController(vsync: this, duration: Motion.slow, reverseDuration: Motion.base);
  late final AnimationController _snap = AnimationController(vsync: this, duration: Motion.base);
  final _ratio = ValueNotifier(0.5); // Italian's share; drives the split's heights without a rebuild
  bool _dragging = false;
  int _actP = -1, _actS = -1; // active sentence (TRA-05), and the sentence narration marks (LEI-15)

  // Narration (LEI-14, LEI-15)
  final _narration = Narration();
  bool _audio = false; // the narration is on the device and loaded: the transport shows
  bool _playing = false;
  bool _following = false; // the text scrolls to the marked sentence; a manual scroll stops it
  int _cur = -1; // the marked sentence, in reading order; -1 before the first Play
  bool _started = false;
  bool _seekOnPlay = false;
  int _lastMs = -1;
  int _durMs = 0;
  final _played = ValueNotifier(0.0);
  int _longP = -1;
  List<int> _starts = const []; // every sentence's start_ms, in reading order
  List<(int, int)> _order = const []; // every sentence's (paragraph, sentence), in reading order
  ({int p, int s, bool pt})? _pressedSentence;
  int _leader = 0; // 0 Italian · 1 Portuguese
  bool _syncing = false;
  int _focusPara = 0;

  Map<StoryId, Progress> _allProgress = const {};
  Progress _progress = Progress.nil;
  List<int> _ordinals = const [];
  int _sentences = 0;
  bool _restored = false;
  bool _finishedHere = false;
  bool _narrationMode = false;
  bool _moreOpen = false;
  final _endKey = GlobalKey();

  final _itScroll = ScrollController();
  final _ptScroll = ScrollController();
  final _itList = GlobalKey(); // each half's paragraph list, for where it starts in the scroll
  final _ptList = GlobalKey();
  final _titleKey = GlobalKey();

  /// Each half's paragraphs as measured: the top of each in its list and its text's height, and
  /// what they were measured for (width, style, text scale, the paragraphs) (ARQ-52).
  _Measure _itM = _Measure.none, _ptM = _Measure.none;
  List<GlobalKey> _itKeys = const [];
  List<GlobalKey> _ptKeys = const [];

  /// Each paragraph's last widget and what it was built from: a rebuild of the page reuses
  /// the same instance, which Flutter skips, so a new focus or narrated sentence rebuilds only
  /// the paragraphs whose marks changed.
  List<(Object, Widget)?> _itMemo = const [], _ptMemo = const [];
  final _parts = List<(Object, Widget)?>.filled(_Part.values.length, null);
  bool _titleOff = false;
  bool _sheetOpen = false;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _ratio.value = settings.value.split / 100;
    dbArrivalOpened(widget.story.id); // "Chegou agora" goes away (ARQ-26)
    _load();
    indexChanged.addListener(_recheck);
    dictChanged.addListener(_relookup);
    narrationReady.addListener(_prepareNarration);
    WidgetsBinding.instance.addObserver(this);
    _itScroll.addListener(_onItScroll);
    // Only the split's heights follow each frame of the animation (an AnimatedBuilder); the page
    // rebuilds when it starts and ends, where `_split` changes.
    _open.addStatusListener((_) => setState(() {}));
  }

  /// Every target-language word of `paras`, as written, and a sentence's capitalized first
  /// word also lowercased: the keys of the lemma batch (ARQ-53, ARQ-61).
  static List<String> _forms(List<Paragraph> paras) => {
        for (final p in paras)
          for (var i = 0; i < p.words.length; i++) ...[
            p.it.substring(p.words[i].start, p.words[i].end),
            if (opensSentence(p, i)) lowerFirst(p.it.substring(p.words[i].start, p.words[i].end)),
          ],
      }.toList();

  /// Lemmas of word `i` of `para`: a sentence's capitalized first word by its lowercase form
  /// first ("La" → the article, not the abbreviation), then as written (ARQ-61).
  List<EntryRef> _refsOf(Paragraph para, int i) {
    final text = para.it.substring(para.words[i].start, para.words[i].end);
    if (opensSentence(para, i)) {
      final lower = _lemmas[lowerFirst(text)] ?? const <EntryRef>[];
      if (lower.isNotEmpty) return lower;
    }
    return _lemmas[text] ?? const <EntryRef>[];
  }

  /// A newer `dict.db` came in (ARQ-24): the batch is looked up again; the text stays as it
  /// was opened, and an entry already on screen keeps what it shows (OFF-23).
  Future<void> _relookup() async {
    if (_paras.isEmpty) return;
    final lemmas = await dbLemmasOf(_forms(_paras));
    if (mounted) setState(() => _lemmas = lemmas);
  }

  Future<void> _load() async {
    final paras = await dbParagraphs(widget.story.id);
    final lemmas = await dbLemmasOf(_forms(paras));
    final all = await dbProgress();
    if (paras.isEmpty) appLog('reader: story ${widget.story.id.v} has no text');
    if (!mounted) return;
    final ordinals = <int>[];
    var sentences = 0;
    for (final p in paras) {
      ordinals.add(sentences);
      sentences += p.itSents.length;
    }
    var progress = all[widget.story.id] ?? Progress.nil;
    if (paras.isNotEmpty && progress.openedAt > 0) {
      final p = min(progress.paragraph, paras.length - 1);
      final s = min(progress.sentence, max(0, paras[p].itSents.length - 1));
      progress = progress.copyWith(paragraph: p, sentence: s, ordinal: ordinals[p] + s, sentences: sentences);
    }
    setState(() {
      _paras = paras;
      _lemmas = lemmas;
      _itKeys = [for (final _ in paras) GlobalKey()];
      _ptKeys = [for (final _ in paras) GlobalKey()];
      _itMemo = List.filled(paras.length, null);
      _ptMemo = List.filled(paras.length, null);
      _ordinals = ordinals;
      _sentences = sentences;
      _allProgress = all;
      _progress = progress;
      _restored = progress.paragraph == 0;
      _loaded = true;
    });
    if (progress.openedAt > 0 && paras.isNotEmpty) _save(progress.copyWith(openedAt: DateTime.now().millisecondsSinceEpoch));
    // The first-read hint shows once (LEI-11).
    WidgetsBinding.instance.addPostFrameCallback((_) => markHintSeen('reader'));
    _prepareNarration();
  }

  // ---------------------------------------------------------------- narration

  /// A narrated story's audio, when it is on the device (LEI-14): loads it and shows the
  /// transport, whole. When it isn't, the download runs and `narrationReady` calls this again;
  /// until then nothing shows narration.
  Future<void> _prepareNarration() async {
    if (_audio || _story.audioMs == 0 || _paras.isEmpty || _paras.first.times.isEmpty) return;
    final path = await dbNarration(widget.story.id);
    if (path.isEmpty || !mounted || _audio) return;
    final author = widget.lists.author(_story.author);
    final dur = await _narration.load(
      path,
      title: _story.title,
      subtitle: author.isEmpty ? 'Postilla' : author,
    );
    if (dur <= 0 || !mounted) return;
    _durMs = dur;
    _narration.listen(_onPosition);
    setState(() {
      _order = [
        for (var p = 0; p < _paras.length; p++)
          for (var s = 0; s < _paras[p].times.length; s++) (p, s),
      ];
      _starts = [for (final (p, s) in _order) _paras[p].times[s].$1];
      _audio = true;
      final g = _progress.marked && _cur < 0 && _actP < 0 ? _order.indexOf((_progress.paragraph, _progress.sentence)) : -1;
      if (g >= 0) {
        _cur = g;
        _actP = _progress.paragraph;
        _actS = _progress.sentence;
        _seekOnPlay = true;
        _narrationMode = true;
        _played.value = (_starts[g] / _durMs).clamp(0.0, 1.0);
      }
    });
  }

  /// The player's position: the sentence it reads is marked while it plays (LEI-15).
  void _onPosition(int ms, bool playing, bool ended) {
    if (!mounted) return;
    if (_durMs > 0) _played.value = (ms / _durMs).clamp(0.0, 1.0);
    if (playing != _playing) setState(() => _playing = playing);
    if (playing || (_started && ms != _lastMs)) {
      _lastMs = ms;
      final g = sentenceAt(_starts, ms);
      if (g >= 0 && g != _cur) _mark(g);
    }
    if (ended) _finish();
  }

  /// Marks sentence `g` (TRA-05's look, both halves) and, while following, scrolls to it.
  void _mark(int g) {
    final (p, s) = _order[g];
    setState(() {
      _cur = g;
      _actP = p;
      _actS = s;
      _narrationMode = true;
    });
    _saveAt(p, s, marked: true);
    if (!_following) return;
    // Now, not after the frame: a paragraph that isn't built yet is scrolled to before this frame
    // builds, so the frame that marks the sentence also shows it.
    _reveal(0, p, s);
    if (_split) _reveal(1, p, s);
  }

  /// Plays from the start of sentence `g`, following it.
  Future<void> _playFrom(int g) async {
    _following = true;
    _seekOnPlay = false;
    _lastMs = _starts[g];
    _played.value = (_starts[g] / _durMs).clamp(0.0, 1.0);
    if (!_started) setState(() => _started = true);
    _mark(g);
    await _narration.seek(_starts[g]);
    await _narration.play();
  }

  /// Play ↔ Pause. The first Play starts at the paragraph at the top of the screen; after a
  /// pause, Play resumes there and scrolls back to the mark (§11 #35).
  Future<void> _togglePlay() async {
    if (_playing) {
      await _narration.pause();
      return;
    }
    if (_cur < 0) {
      final g = _order.indexWhere((o) => o.$1 >= _focusPara);
      await _playFrom(g < 0 ? 0 : g);
      return;
    }
    if (_seekOnPlay) {
      await _playFrom(_cur);
      return;
    }
    if (!_started) setState(() => _started = true);
    _following = true;
    _mark(_cur);
    await _narration.play();
  }


  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _audio && _started) {
      _syncFromPlayer();
    }
  }

  Future<void> _syncFromPlayer() async {
    final ms = await _narration.position();
    if (!mounted || !_audio || !_started) return;
    if (_durMs > 0) _played.value = (ms / _durMs).clamp(0.0, 1.0);
    _lastMs = ms;
    final g = sentenceAt(_starts, ms);
    if (g >= 0 && g != _cur) {
      _mark(g);
    } else if (_following && _cur >= 0) {
      final (p, s) = _order[_cur];
      _reveal(0, p, s);
      if (_split) _reveal(1, p, s);
    }
  }

  /// While it waits (BIB-12), a sync that wrote the index may have brought the files: the
  /// text replaces the wait by itself. Once the text shows, it keeps this version (OFF-23).
  Future<void> _recheck() async {
    if (!_waiting) return;
    final st = await dbIndexState();
    final s = (await dbStories()).firstWhere((x) => x.id == widget.story.id, orElse: () => Story.nil);
    if (!mounted || !_waiting || s.id.v.isEmpty) return;
    final opening = readerOpening(st, targetFile: s.targetFile, nativeFile: s.nativeFile);
    if (opening == _opening) return;
    setState(() {
      _story = s;
      _opening = opening;
    });
    if (opening == ReaderOpening.text || _paras.isEmpty) _load();
  }

  @override
  void dispose() {
    indexChanged.removeListener(_recheck);
    dictChanged.removeListener(_relookup);
    narrationReady.removeListener(_prepareNarration);
    WidgetsBinding.instance.removeObserver(this);
    _narration.dispose(); // leaving the Reader stops playback (LEI-15)
    _played.dispose();
    _open.dispose();
    _ratio.dispose();
    _snap.dispose();
    _itScroll.dispose();
    _ptScroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _split => _open.value > 0 || _open.isAnimating;

  // ---------------------------------------------------------------- scroll and sync

  void _onItScroll() {
    // A manual scroll stops the following until the next Play or transport button (LEI-15).
    if (_following && !_syncing && _itScroll.position.userScrollDirection != ScrollDirection.idle) _following = false;
    final title = _titleKey.currentContext?.findRenderObject() as RenderBox?;
    final off = title != null && _itScroll.offset > title.size.height + 40;
    final focus = _paraAtLine(0);
    if (off != _titleOff || focus != _focusPara) {
      setState(() {
        _titleOff = off;
        _focusPara = focus;
      });
    }
  }

  /// `paras` laid out at `width`, unless `m` was measured for the same `key`. The painters go to
  /// the paragraphs as they are built, so a paragraph scrolling or jumping into view (narration,
  /// keyboard) doesn't lay its text out again. A replaced measurement's painters are left to the
  /// garbage collector: paragraphs built before the change may still hold them for a frame.
  static _Measure _measured(_Measure m, Object key, List<Paragraph> paras, String Function(Paragraph) text, TextStyle style, Color ink, Locale locale, TextScaler scaler, double width) {
    if (m.key == key) return m;
    final painters = [for (final p in paras) paragraphPainter(text(p), style, ink, locale, scaler, width)];
    final heights = [for (final tp in painters) tp.height];
    final tops = <double>[];
    var y = 0.0;
    for (final h in heights) {
      tops.add(y);
      y += h + _paraGap;
    }
    return _Measure(key, tops, heights, painters);
  }

  /// Where a half's paragraph list starts in its scroll (below the title page), or -1 before
  /// its first layout.
  double _listStart(int pane) {
    final list = (pane == 0 ? _itList : _ptList).currentContext?.findRenderObject() as RenderSliver?;
    return list == null || list.geometry == null ? -1 : list.constraints.precedingScrollExtent;
  }

  /// The last paragraph whose top is at or above `y`, by binary search; 0 above the first.
  static int _paraAt(List<double> tops, double y) {
    var lo = 0, hi = tops.length - 1, i = 0;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (tops[mid] <= y) {
        i = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return i;
  }

  /// The paragraph on a half's reading line.
  int _paraAtLine(int pane) {
    final sc = pane == 0 ? _itScroll : _ptScroll;
    final start = _listStart(pane);
    if (!sc.hasClients || start < 0) return 0;
    return _paraAt((pane == 0 ? _itM : _ptM).tops, sc.offset + _readingLine - start);
  }

  /// The leading half reports the paragraph on the reading line and the fraction
  /// already scrolled; the other goes to the same paragraph and fraction (ARQ-56).
  void _sync(int from) {
    if (!_split || _syncing) return;
    final to = 1 - from;
    final (srcSc, dstSc) = from == 0 ? (_itScroll, _ptScroll) : (_ptScroll, _itScroll);
    final (src, dst) = from == 0 ? (_itM, _ptM) : (_ptM, _itM);
    final srcStart = _listStart(from), dstStart = _listStart(to);
    if (!srcSc.hasClients || !dstSc.hasClients || srcStart < 0 || dstStart < 0) return;
    if (src.tops.isEmpty || dst.tops.length != src.tops.length) return;
    final line = srcSc.offset + _readingLine - srcStart;
    final i = _paraAt(src.tops, line);
    final frac = src.heights[i] <= 0 ? 0.0 : ((line - src.tops[i]) / src.heights[i]).clamp(0.0, 1.0);
    final target = (dstStart + dst.tops[i] + frac * dst.heights[i] - _readingLine).clamp(0.0, dstSc.position.maxScrollExtent);
    _syncing = true;
    dstSc.jumpTo(target);
    _syncing = false;
  }

  bool _onScroll(int pane, ScrollNotification n) {
    // The user's first scroll clears the highlight (LEI-06).
    if (n is ScrollStartNotification && n.dragDetails != null && _selP >= 0 && !_handles) {
      setState(() => _selP = _selS = _selE = -1);
    }
    if (n is ScrollUpdateNotification && pane == _leader && !_syncing) _sync(pane);
    if ((n is ScrollUpdateNotification || n is ScrollEndNotification) && n.depth == 0 && pane == _leader && !_syncing && !_playing && _restored) {
      _scrolled();
    }
    return false;
  }

  void _save(Progress p) {
    if (p == _progress) return;
    setState(() => _progress = p);
    dbProgressSet(widget.story.id, p);
  }

  int get _openedAt => _progress.openedAt > 0 ? _progress.openedAt : DateTime.now().millisecondsSinceEpoch;

  void _saveAt(int p, int s, {required bool marked}) {
    if (_finishedHere || p >= _ordinals.length) return;
    _save(_progress.copyWith(paragraph: p, sentence: s, ordinal: _ordinals[p] + s, sentences: _sentences, marked: marked, read: false, openedAt: _openedAt));
  }

  void _finish() {
    _finishedHere = true;
    _save(Progress(sentences: _sentences, read: true, openedAt: _openedAt));
  }

  bool get _endOnScreen {
    final box = _endKey.currentContext?.findRenderObject();
    final viewport = box == null ? null : RenderAbstractViewport.maybeOf(box);
    if (viewport == null || !_itScroll.hasClients) return false;
    return _itScroll.offset >= viewport.getOffsetToReveal(box!, 1.0).offset;
  }

  void _scrolled() {
    if (_paras.isEmpty) return;
    if (_narrationMode) setState(() => _narrationMode = false);
    if (_endOnScreen) {
      _finish();
    } else {
      _saveAt(_paraAtLine(0), 0, marked: false);
    }
  }

  void _restore() {
    if (_restored || !mounted || _waiting || _failed) return;
    final start = _listStart(0);
    final p = _progress.paragraph;
    if (_itScroll.hasClients && start >= 0 && p < _itM.tops.length) {
      _syncing = true;
      _itScroll.jumpTo((start + _itM.tops[p] - _readingLine).clamp(0.0, _itScroll.position.maxScrollExtent));
      _syncing = false;
    }
    setState(() => _restored = true);
  }

  int get _percent {
    if (_sentences == 0) return 0;
    final (p, s) = _narrationMode && _cur >= 0 ? _order[_cur] : (min(_focusPara, _ordinals.length - 1), 0);
    return readPercent(_ordinals[p] + s, _sentences);
  }

  // ---------------------------------------------------------------- tap and expression

  RenderParagraphBox? _box(List<GlobalKey> keys, int p) =>
      keys.length > p ? keys[p].currentContext?.findRenderObject() as RenderParagraphBox? : null;

  void _down(int p, Offset pos) {
    final box = _box(_itKeys, p);
    if (box == null) return;
    final tapWord = settings.value.tapWord;
    final w = tapWord ? box.wordAt(pos, exact: _split) : -1;
    setState(() {
      _pressed = w >= 0 ? (p: p, w: w) : null;
      _pressedSentence = w < 0 ? (p: p, s: box.sentenceAt(pos), pt: false) : null;
      _focusWord = null;
    });
  }

  void _cancel() => setState(() {
    _pressed = null;
    _pressedSentence = null;
    _longP = -1;
    if (_handles) {
      _selP = _selS = _selE = -1;
      _handles = false;
    }
  });

  void _tapIt(int p, Offset pos) {
    final box = _box(_itKeys, p);
    _cancel();
    if (box == null) return;
    final w = settings.value.tapWord ? box.wordAt(pos, exact: _split) : -1;
    if (w >= 0) {
      _openWord(p, w, w);
    } else {
      _tapSentence(p, box.sentenceAt(pos), fromPt: false);
    }
  }

  void _tapPt(int p, Offset pos) {
    final box = _box(_ptKeys, p);
    _cancel();
    if (box == null) return;
    _tapSentence(p, box.sentenceAt(pos), fromPt: true);
  }

  void _tapSentence(int p, int s, {required bool fromPt}) {
    if (_selP >= 0) setState(() => _selP = _selS = _selE = -1);
    if (s < 0) return;
    final g = _audio ? _order.indexOf((p, s)) : -1;
    if (_playing && g >= 0) {
      _playFrom(g);
      return;
    }
    if (p == _actP && s == _actS) {
      setState(() => _actP = _actS = -1);
      return;
    }
    setState(() {
      _actP = p;
      _actS = s;
      if (g >= 0) {
        _cur = g;
        _seekOnPlay = !_started;
        _narrationMode = true;
      }
    });
    if (g >= 0) {
      _played.value = (_starts[g] / _durMs).clamp(0.0, 1.0);
      _saveAt(p, s, marked: true);
    }
    if (g >= 0 && _started) {
      _lastMs = _starts[g];
      _narration.seek(_starts[g]);
    }
    _announceSentence(p, s, fromPt);
    if (_split) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(fromPt ? 0 : 1, p, s));
  }

  void _announceSentence(int p, int s, bool fromPt) {
    final para = _paras[p];
    final it = fromPt || !_split;
    final sents = it ? para.itSents : para.ptSents;
    if (s >= sents.length) return;
    final text = (it ? para.it : para.pt).substring(sents[s].start, sents[s].end);
    SemanticsService.sendAnnouncement(View.of(context), '${ui.sentenceIn(p + 1, s + 1)}. $text', TextDirection.ltr);
  }

  /// Scrolls a half the minimum to show sentence `s` of paragraph `p`. A paragraph not built yet
  /// is brought into view by its measured place first, and the sentence on the next frame.
  void _reveal(int pane, int p, int s, {bool again = true}) {
    final (sc, keys, m) = pane == 0 ? (_itScroll, _itKeys, _itM) : (_ptScroll, _ptKeys, _ptM);
    final start = _listStart(pane);
    if (!sc.hasClients || start < 0 || p >= m.tops.length) return;
    final top = start + m.tops[p];
    final box = _box(keys, p);
    final r = box != null ? box.sentenceRect(s).shift(Offset(0, top)) : Rect.fromLTWH(0, top, 0, m.heights[p]);
    final view = sc.position.viewportDimension;
    double? to;
    if (r.top < sc.offset) to = r.top - 8;
    if (r.bottom > sc.offset + view) to = r.bottom - view + 8;
    if (to != null) {
      _syncing = true;
      sc.jumpTo(to.clamp(0.0, sc.position.maxScrollExtent));
      _syncing = false;
    }
    if (box == null && again) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(pane, p, s, again: false));
  }

  void _longStart(int p, Offset pos) {
    final box = _box(_itKeys, p);
    if (box == null) return;
    final w = box.nearestWord(pos);
    if (w < 0) return;
    HapticFeedback.selectionClick();
    if (settings.value.tapWord) {
      setState(() {
        _longP = p;
        _anchor = w;
        _pressed = null;
        _pressedSentence = (p: p, s: box.sentenceOfWord(w), pt: false);
      });
      return;
    }
    setState(() {
      _pressed = null;
      _pressedSentence = null;
      _selP = p;
      _selS = _selE = _anchor = w;
      _handles = true;
    });
  }

  void _longMove(int p, Offset pos) {
    final box = _box(_itKeys, p);
    final waiting = _longP == p && _selP < 0;
    if (box == null || (_selP != p && !waiting)) return;
    var w = box.nearestWord(pos);
    if (w < 0 || (waiting && w == _anchor)) return;
    // In split screen, the expression stays inside the sentence (TRA-06).
    if (_split) {
      final s = box.sentenceOfWord(_anchor);
      while (w > _anchor && box.sentenceOfWord(w) != s) {
        w--;
      }
      while (w < _anchor && box.sentenceOfWord(w) != s) {
        w++;
      }
    }
    setState(() {
      _selP = p;
      _handles = true;
      _pressedSentence = null;
      _selS = min(_anchor, w);
      _selE = max(_anchor, w);
    });
  }

  void _longEnd() {
    final longP = _longP;
    _longP = -1;
    if (longP >= 0 && _selP < 0) {
      final s = _box(_itKeys, longP)?.sentenceOfWord(_anchor) ?? -1;
      _cancel();
      _tapSentence(longP, s, fromPt: false);
      return;
    }
    if (_selP < 0) return;
    setState(() => _handles = false);
    _openWord(_selP, _selS, _selE);
  }

  /// Highlights and, after 150 ms, pushes the entry, the choice page or the notice.
  Future<void> _openWord(int p, int s, int e) async {
    if (_playing) _narration.pause();
    final para = _paras[p];
    setState(() {
      _selP = p;
      _selS = s;
      _selE = e;
      _focusWord = null;
    });
    final text = para.it.substring(para.words[s].start, para.words[e].end);
    final grifo = Motion.of(context, Motion.fast);
    var refs = s == e ? _refsOf(para, s) : await dbLemmas(text);
    if (refs.isEmpty && s != e) {
      // Expression without its own entry: one row per word that has an entry (DIC-07).
      final all = <EntryRef>[];
      for (var i = s; i <= e; i++) {
        for (final r in _refsOf(para, i)) {
          if (!all.contains(r)) all.add(r);
        }
      }
      refs = all;
    }
    await Future.delayed(grifo);
    if (!mounted) return;
    final box = _box(_itKeys, p);
    final sIdx = box?.sentenceOfWord(s) ?? -1;
    final sent = sIdx >= 0 ? para.itSents[sIdx] : Span(0, para.it.length);
    final story = StoryContext(
      title: widget.story.title,
      paragraph: p,
      sentence: para.it.substring(sent.start, sent.end),
      hlStart: para.words[s].start - sent.start,
      hlEnd: para.words[e].end - sent.start,
      form: text,
    );
    await openLookup(context, refs: refs, backLabel: ui.backToStory, story: story, root: true);
    if (!mounted) return;
    // Back: in split screen, the word's sentence becomes active in both halves.
    if (_split && sIdx >= 0 && refs.isNotEmpty) {
      setState(() {
        _actP = p;
        _actS = sIdx;
      });
    }
  }

  // ---------------------------------------------------------------- translation

  void _toggleTranslation() {
    final opening = !_split || _open.status == AnimationStatus.reverse;
    setState(() {
      // A tapped sentence goes; the narration's mark stays (LEI-15).
      final (p, s) = _cur >= 0 ? _order[_cur] : (-1, -1);
      _actP = p;
      _actS = s;
      _leader = 0;
    });
    if (opening) {
      _ratio.value = settings.value.split / 100;
      _open.duration = Motion.of(context, Motion.slow);
      _open.forward().whenComplete(() => _sync(0));
      if (!settings.value.hints.contains('split')) WidgetsBinding.instance.addPostFrameCallback((_) => markHintSeen('split'));
      // The bottom half arrives already aligned to the focused paragraph.
      WidgetsBinding.instance.addPostFrameCallback((_) => _sync(0));
    } else {
      _open.reverseDuration = Motion.of(context, Motion.base);
      _open.reverse();
    }
    SemanticsService.sendAnnouncement(View.of(context), opening ? ui.translationOpened : ui.translationClosed, TextDirection.ltr);
  }

  void _dragDivider(DragUpdateDetails d, double height) {
    if (!_dragging) setState(() => _dragging = true);
    var r = _ratio.value + d.delta.dy / height;
    // Below 50% the divider resists (30% of the movement).
    if (r < 0.5) r = _ratio.value + d.delta.dy / height * 0.3;
    _ratio.value = r.clamp(0.42, 1.0);
    _sync(0);
  }

  void _dropDivider() {
    setState(() => _dragging = false);
    if (_ratio.value > 0.82) {
      // Releasing with the Italian above 82% closes the translation (TRA-03).
      _toggleTranslation();
      return;
    }
    final target = _ratio.value < 0.575 ? 0.5 : 0.65;
    final from = _ratio.value;
    _snap
      ..duration = Motion.of(context, Motion.base)
      ..reset();
    final anim = CurvedAnimation(parent: _snap, curve: Motion.standard);
    void tick() => _ratio.value = from + (target - from) * anim.value;
    _snap.addListener(tick);
    _snap.forward().whenComplete(() {
      _snap.removeListener(tick);
      setSplit((target * 100).round());
      _sync(0);
    });
  }

  void _stepDivider(int dir) {
    final target = dir > 0 ? 0.65 : 0.5;
    _ratio.value = target;
    setSplit((target * 100).round());
  }

  // ---------------------------------------------------------------- keyboard (LEI-12)

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    if (_paras.isEmpty) return KeyEventResult.ignored;
    final f = _focusWord ?? (p: 0, w: -1);
    WordPos? next;
    if (e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.arrowDown) {
      next = f.w + 1 < _paras[f.p].words.length ? (p: f.p, w: f.w + 1) : (f.p + 1 < _paras.length ? (p: f.p + 1, w: 0) : f);
    } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft || e.logicalKey == LogicalKeyboardKey.arrowUp) {
      next = f.w > 0 ? (p: f.p, w: f.w - 1) : (f.p > 0 ? (p: f.p - 1, w: _paras[f.p - 1].words.length - 1) : (p: 0, w: 0));
    } else if (e.logicalKey == LogicalKeyboardKey.home) {
      next = (p: 0, w: 0);
    } else if (e.logicalKey == LogicalKeyboardKey.end) {
      next = (p: _paras.length - 1, w: _paras.last.words.length - 1);
    } else if ((e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.space) && f.w >= 0) {
      _openWord(f.p, f.w, f.w);
      return KeyEventResult.handled;
    }
    if (next == null) return KeyEventResult.ignored;
    _focus.requestFocus(); // so Enter opens the word, not whatever button had focus
    setState(() => _focusWord = next);
    _showWord(next);
    return KeyEventResult.handled;
  }

  /// Brings the keyboard's word into view; a paragraph not built yet is first scrolled to by its
  /// measured place.
  void _showWord(WordPos w, {bool again = true}) {
    final box = _box(_itKeys, w.p);
    if (box != null) {
      Scrollable.ensureVisible(_itKeys[w.p].currentContext!, alignment: 0.3, duration: Motion.of(context, Motion.fast));
      box.showOnScreen(rect: box.wordRect(w.w));
      return;
    }
    final start = _listStart(0);
    if (!again || start < 0 || !_itScroll.hasClients) return;
    _itScroll.jumpTo((start + _itM.tops[w.p] - _itScroll.position.viewportDimension * 0.3).clamp(0.0, _itScroll.position.maxScrollExtent));
    WidgetsBinding.instance.addPostFrameCallback((_) => _showWord(w, again: false));
  }

  // ---------------------------------------------------------------- Aa sheet

  Future<void> _readingSheet() async {
    setState(() => _sheetOpen = true);
    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: Motion.sheet(context),
      isScrollControlled: true,
      builder: (ctx) {
        watchSettings(ctx);
        final t = ctx.tk;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: t.inkFaint, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(nav.reading, style: T.heading.copyWith(color: t.ink)),
                      ),
                    ),
                    IconBtn(Glyphs.x, label: ui.closeReading, onTap: () => Navigator.pop(ctx)),
                  ],
                ),
                const SizedBox(height: 12),
                const ReadingControls(),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
    if (mounted) setState(() => _sheetOpen = false);
  }

  Future<void> _moreSheet() async {
    setState(() => _moreOpen = true);
    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: Motion.sheet(context),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: ctx.tk.inkFaint, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 8),
              ListRow(
                title: ui.restartFromStart,
                compact: true,
                onTap: () {
                  Navigator.pop(ctx);
                  _restart();
                },
              ),
              ListRow(
                title: ui.markAsRead,
                compact: true,
                onTap: _progress.read
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        _markRead();
                      },
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() => _moreOpen = false);
  }

  Future<void> _restart() async {
    if (_audio) await _narration.pause();
    if (!mounted) return;
    setState(() {
      _cur = _actP = _actS = -1;
      _selP = _selS = _selE = -1;
      _seekOnPlay = false;
      _following = false;
      _narrationMode = false;
    });
    _played.value = 0;
    _syncing = true;
    if (_itScroll.hasClients) _itScroll.jumpTo(0);
    if (_ptScroll.hasClients) _ptScroll.jumpTo(0);
    _syncing = false;
    _finishedHere = false;
    _save(Progress(sentences: _sentences, openedAt: _openedAt));
  }

  Future<void> _markRead() async {
    if (_audio) await _narration.pause();
    if (!mounted) return;
    setState(() {
      _following = false;
      _narrationMode = false;
    });
    if (_itScroll.hasClients) {
      _syncing = true;
      _itScroll.jumpTo(_itScroll.position.maxScrollExtent);
      _syncing = false;
      _sync(0);
    }
    _finish();
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final s = watchSettings(context);
    final t = context.tk;
    final split = _split;
    final text = _loaded && !_waiting && !_failed;
    if (text && !_restored) WidgetsBinding.instance.addPostFrameCallback((_) => _restore());
    return Scaffold(
      body: SafeArea(
        // No autofocus: a pushed page's focus starts on its back button (ACE-02). Keys still reach
        // this node from any focused child, and moving through words brings focus here (LEI-12).
        child: Focus(
          focusNode: _focus,
          onKeyEvent: _key,
          child: Column(
            children: [
              _memo(_parts, _Part.bar.index, (s, split || _titleOff || _failed, split || _titleOff, _sheetOpen, _moreOpen, text), () => CompactBar(
                backLabel: ui.backToLibrary,
                title: widget.story.title,
                titleVisible: split || _titleOff || _failed,
                scrolled: split || _titleOff,
                actions: [
                  IconBtn(Glyphs.aLargeSmall, label: ui.readingSettings, selected: _sheetOpen, onTap: _readingSheet),
                  if (text) IconBtn(Glyphs.ellipsis, label: ui.moreOptions, selected: _moreOpen, onTap: _moreSheet),
                ],
              )),
              Expanded(
                child: !_loaded
                    ? const SizedBox()
                    : _waiting
                    ? _wait(s)
                    : _failed
                    ? ReaderError(onBack: () => Navigator.of(context).maybePop())
                    : LayoutBuilder(
                        builder: (context, c) {
                          final h = c.maxHeight;
                          // Built once per page build: each animation frame only resizes them.
                          final itPane = _itPane(t, s, split, c.maxWidth);
                          final ptPane = _ptPane(t, s, c.maxWidth);
                          return AnimatedBuilder(
                            animation: Listenable.merge([_open, _ratio]),
                            builder: (context, _) {
                              final itShare = 1 - _open.value * (1 - _ratio.value);
                              final itH = (h * itShare).clamp(0.0, h);
                              return Column(
                                children: [
                                  SizedBox(height: itH, child: itPane),
                                  // The Portuguese half is built with the story, offstage while closed: opening
                                  // the translation only moves it into view.
                                  if (_canTranslate || split)
                                    Offstage(
                                      offstage: !split,
                                      child: SizedBox(
                                        height: h - itH,
                                        child: ClipRect(
                                          child: OverflowBox(
                                            alignment: Alignment.topCenter,
                                            // Room for the divider and the split hint while the half opens.
                                            maxHeight: max(h - itH, 120),
                                            child: Column(
                                              children: [
                                                _memo(_parts, _Part.divider.index, (s, t, h, (_ratio.value * 100).round(), _dragging, Motion.of(context, Motion.fast)),
                                                    () => _divider(t, h)),
                                                Expanded(child: ptPane),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          );
                        },
                      ),
              ),
              if (text) _dock(t, s, split),
            ],
          ),
        ),
      ),
    );
  }

  ParagraphColors _colors(Tokens t, {bool pt = false}) => ParagraphColors(
    ink: pt ? t.inkMuted : t.ink,
    sentenceInk: t.ink,
    selectedBg: t.wordSelectedBg,
    selectedLine: t.wordSelectedLine,
    hoverBg: t.wordHoverBg,
    sentenceBg: t.sentenceBg,
    sentencePressBg: t.sentencePressBg,
    gutter: t.sentenceLine,
    focus: t.focus,
  );

  Widget _itPane(Tokens t, Settings s, bool split, double width) {
    final story = widget.story;
    final meta = titleMeta(story, widget.lists, widget.state, s.navIt);
    final style = T.reader(s.textSize, s.leading);
    final colors = _colors(t);
    // The text column: the width less 20 px gutters, at most 34 em, centered.
    final col = max(0.0, min(width - 40, 34 * style.fontSize!));
    final side = (width - col) / 2;
    final scaler = MediaQuery.textScalerOf(context);
    final m = _itM = _measured(_itM, (col, style, colors.ink, scaler, _paras), _paras, (p) => p.it, style, colors.ink, const Locale('it'), scaler, col);
    return Column(
      children: [
        // Half header: only with the translation open.
        if (split)
          SizeTransition(
            sizeFactor: _open,
            child: SizedBox(
              height: 32,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    MicroLabel(ui.italian),
                    const Spacer(),
                    Semantics(
                      label: ui.paragraphN(_focusPara + 1),
                      excludeSemantics: true,
                      child: Text(
                        '¶ ${_focusPara + 1} de ${_paras.length}',
                        style: T.meta.copyWith(color: t.inkMuted, fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: Listener(
            onPointerDown: (_) => _leader = 0,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) => _onScroll(0, n),
              child: CustomScrollView(
                controller: _itScroll,
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 8, side, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _memo(_parts, _Part.title.index, (s, meta, split, _audio), () => KeyedSubtree(
                            key: _titleKey,
                            child: TitlePage(
                              story: story,
                              meta: meta,
                              split: split,
                              below: Colophon(story: story, lists: widget.lists, narrated: _audio),
                            ),
                          )),
                          if (!_hintSeenAtOpen)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(ui.firstReadHint, style: T.meta.copyWith(color: t.inkMuted)),
                            ),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    sliver: _paraList(_itList, m, (i) => _itPara(i, style, colors, split, m.painters[i])),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 0, side, split ? 0 : 32),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _memo(_parts, _Part.end.index, (s, t, _allProgress), () => _end(t, s)),
                          // Room for the last paragraph to reach the reading line.
                          if (split) const SizedBox(height: 240),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// A half's paragraphs, built only near the screen: each sized by its measured height plus the
  /// gap under it, so the scroll knows every paragraph's place without building it (ARQ-52).
  Widget _paraList(GlobalKey key, _Measure m, Widget Function(int) para) => SliverVariedExtentList(
    key: key,
    itemExtentBuilder: m.extentOf,
    delegate: _Paragraphs(
      (_, i) => para(i),
      childCount: m.heights.length,
      extent: m.tops.isEmpty ? 0 : m.tops.last + m.heights.last + _paraGap,
    ),
  );

  /// Whether the hint had already been seen before opening this story.
  late final bool _hintSeenAtOpen = settings.value.hints.contains('reader');

  Widget _divider(Tokens t, double height) {
    final pct = (_ratio.value * 100).round();
    return Semantics(
      label: ui.splitHandle,
      value: ui.splitValue(pct),
      increasedValue: ui.splitValue(65),
      decreasedValue: ui.splitValue(50),
      slider: true,
      onIncrease: () => _stepDivider(1),
      onDecrease: () => _stepDivider(-1),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (d) => _dragDivider(d, height),
        onVerticalDragEnd: (_) => _dropDivider(),
        onVerticalDragCancel: _dropDivider,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: _dragging ? t.surface2 : t.surface,
            border: Border(top: BorderSide(color: t.rule)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Align(alignment: Alignment.centerLeft, child: MicroLabel(ui.portuguese)),
              ),
              SizedBox(
                width: 64,
                child: Center(
                  child: AnimatedContainer(
                    duration: Motion.of(context, Motion.fast),
                    width: _dragging ? 48 : 40,
                    height: 4,
                    decoration: BoxDecoration(color: _dragging ? t.ink : t.inkFaint, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: AnimatedOpacity(
                    opacity: _dragging ? 1 : 0,
                    duration: Motion.of(context, Motion.fast),
                    child: Text('$pct / ${100 - pct}', style: T.meta.copyWith(color: t.inkMuted)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ptPane(Tokens t, Settings s, double width) {
    final colors = _colors(t, pt: true);
    final style = T.lead;
    final col = max(0.0, width - 40);
    final scaler = MediaQuery.textScalerOf(context);
    final m = _ptM = _measured(_ptM, (col, style, colors.ink, scaler, _paras), _paras, (p) => p.pt, style, colors.ink, const Locale('pt', 'BR'), scaler, col);
    return ColoredBox(
      color: t.surface,
      child: Column(
        children: [
          if (!_splitHintSeenAtOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(ui.firstSplitHint, style: T.meta.copyWith(color: t.inkMuted)),
            ),
          Expanded(
            child: Listener(
              onPointerDown: (_) => _leader = 1,
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) => _onScroll(1, n),
                child: CustomScrollView(
                  controller: _ptScroll,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      sliver: _paraList(_ptList, m, (i) => _ptPara(i, style, colors, m.painters[i])),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 240)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _memo(List<(Object, Widget)?> memo, int i, Object from, Widget Function() build) {
    final m = memo[i];
    if (m != null && m.$1 == from) return m.$2;
    final w = build();
    memo[i] = (from, w);
    return w;
  }

  Widget _itPara(int i, TextStyle style, ParagraphColors colors, bool split, TextPainter painter) {
    final marks = ParagraphMarks(
      selStart: _selP == i ? _selS : -1,
      selEnd: _selP == i ? _selE : -1,
      handles: _handles && _selP == i,
      pressedWord: _pressed?.p == i ? _pressed!.w : -1,
      sentence: _actP == i ? _actS : -1,
      pressedSentence: _pressedSentence != null && !_pressedSentence!.pt && _pressedSentence!.p == i ? _pressedSentence!.s : -1,
      focusWord: _focusWord?.p == i ? _focusWord!.w : -1,
      gutter: split && _focusPara == i,
    );
    final longPress = Duration(milliseconds: settings.value.longPressMs);
    return _memo(_itMemo, i, (marks, style, colors, painter, longPress, ui.markSentence), () => Padding(
      padding: const EdgeInsets.only(bottom: _paraGap),
      child: ParagraphGestures(
        longPress: longPress,
        onDown: (pos) => _down(i, pos),
        onCancel: _cancel,
        onTapUp: (pos) => _tapIt(i, pos),
        onLongStart: (pos) => _longStart(i, pos),
        onLongMove: (pos) => _longMove(i, pos),
        onLongEnd: _longEnd,
        child: ParagraphText(
          key: _itKeys[i],
          text: _paras[i].it,
          style: style,
          words: _paras[i].words,
          sentences: _paras[i].itSents,
          locale: const Locale('it'),
          colors: colors,
          marks: marks,
          painter: painter,
          onActivateWord: (w) => _openWord(i, w, w),
          onMarkSentence: (w) => _tapSentence(i, _box(_itKeys, i)?.sentenceOfWord(w) ?? -1, fromPt: false),
          markSentenceLabel: ui.markSentence,
        ),
      ),
    ));
  }

  Widget _ptPara(int i, TextStyle style, ParagraphColors colors, TextPainter painter) {
    final marks = ParagraphMarks(
      sentence: _actP == i ? _actS : -1,
      pressedSentence: _pressedSentence != null && _pressedSentence!.pt && _pressedSentence!.p == i ? _pressedSentence!.s : -1,
      gutter: _focusPara == i,
    );
    return _memo(_ptMemo, i, (marks, style, colors, painter), () => Padding(
      padding: const EdgeInsets.only(bottom: _paraGap),
      child: ParagraphGestures(
        onDown: (pos) {
          final box = _box(_ptKeys, i);
          if (box != null) setState(() => _pressedSentence = (p: i, s: box.sentenceAt(pos), pt: true));
        },
        onCancel: _cancel,
        onTapUp: (pos) => _tapPt(i, pos),
        child: ParagraphText(
          key: _ptKeys[i],
          text: _paras[i].pt,
          style: style,
          words: const [],
          sentences: _paras[i].ptSents,
          locale: const Locale('pt', 'BR'),
          colors: colors,
          marks: marks,
          painter: painter,
        ),
      ),
    ));
  }

  late final bool _splitHintSeenAtOpen = settings.value.hints.contains('split');

  Widget _end(Tokens t, Settings s) {
    final next = nextStory(widget.story, widget.catalog, read: {
      for (final e in _allProgress.entries)
        if (e.value.read) e.key,
    });
    return Container(
      margin: const EdgeInsets.only(top: 40),
      padding: const EdgeInsets.only(top: 24),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MicroLabel(ui.endOfStory, key: _endKey, header: true),
          if (next.id.v.isNotEmpty) ...[
            const SizedBox(height: 16),
            Pressable(
              onTap: () => _goTo(next),
              radius: 20,
              color: t.surface,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    MicroLabel(ui.nextStory),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        LevelBadge(next.level.v, name: next.level.name),
                        const SizedBox(width: 8),
                        Text(
                          '${genreName(widget.lists, widget.state, next.genre, s.navIt)} · ${ui.minutes(next.minutes)}',
                          style: T.meta.copyWith(color: t.inkMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      next.title,
                      style: T.heading.copyWith(color: t.ink),
                      locale: const Locale('it'),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      next.subtitle,
                      style: T.small.copyWith(color: t.inkMuted),
                      locale: const Locale('it'),
                    ),
                    const SizedBox(height: 12),
                    Btn(ui.startReading, block: true, onTap: () => _goTo(next)),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Btn(ui.backToLibrary, kind: BtnKind.ghost, block: true, onTap: () => Navigator.of(context).maybePop()),
        ],
      ),
    );
  }

  Future<void> _goTo(Story next) async {
    final stories = await dbStories();
    final state = await dbIndexState();
    if (!mounted) return;
    final story = stories.firstWhere((s) => s.id == next.id, orElse: () => next);
    Navigator.of(context).pushReplacement(
      PushRoute(
        ReaderPage(story: story, catalog: stories, lists: widget.lists, state: state, targetFile: story.targetFile, nativeFile: story.nativeFile),
        settings: const RouteSettings(name: 'reader'),
      ),
    );
  }

  bool get _waiting => _opening != ReaderOpening.text;

  /// The story could not be read (LEI-16): no text and nothing on its way.
  bool get _failed => _loaded && !_waiting && _paras.isEmpty;

  /// Translation available: the story has one (TRA-10) and the learner did not
  /// choose "Ler sem tradução" while it was still arriving (BIB-12).
  bool get _canTranslate => _story.hasNative && !_targetOnly;

  Widget _wait(Settings s) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
    child: TitlePage(
      story: widget.story,
      meta: titleMeta(widget.story, widget.lists, widget.state, s.navIt),
      split: false,
      below: ReaderWait(
        targetHere: _opening == ReaderOpening.waitNative,
        onReadTargetOnly: () => setState(() {
          _opening = ReaderOpening.text;
          _targetOnly = true;
        }),
        onBack: () => Navigator.of(context).maybePop(),
      ),
    ),
  );

  Widget _dock(Tokens t, Settings s, bool split) {
    final hiding = split && _open.status != AnimationStatus.reverse;
    final dock = Container(
      color: t.bg,
      // The transport's glyphs, not its 44 px targets, align to the 20 px gutter.
      padding: const EdgeInsets.fromLTRB(8, 0, 12, 4),
      height: 60,
      child: Row(children: [
        if (_audio)
          _memo(_parts, _Part.transport.index, (s, _playing, _cur >= 0, _cur > 0), () => Transport(
            playing: _playing,
            started: _cur >= 0,
            canGoBack: _cur > 0,
            onPlay: _togglePlay,
            onPrevious: () => _playFrom(_cur - 1),
            onAgain: () => _playFrom(_cur),
          )),
        // With the transport and a large text size the button would overflow: it shrinks instead.
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => Row(children: [
              Expanded(child: s.readerPct ? _pct(t) : const SizedBox()),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: c.maxWidth),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _memo(_parts, _Part.translation.index, (s, hiding, _canTranslate),
                      () => TranslationButton(hiding: hiding, enabled: _canTranslate, onTap: _toggleTranslation)),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
    if (!s.readerBar) return dock;
    Widget line(double v) => Align(
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(widthFactor: v, heightFactor: 1, child: ColoredBox(color: t.accent)),
    );
    return Stack(
      children: [
        dock,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 2,
          child: ExcludeSemantics(
            child: _narrationMode && _audio
                ? ValueListenableBuilder<double>(valueListenable: _played, builder: (_, v, _) => line(v))
                : line(_percent / 100),
          ),
        ),
      ],
    );
  }

  Widget _pct(Tokens t) {
    final n = _percent;
    final label = _progress.read ? ui.storyRead : ui.percentRead(n);
    final width = MediaQuery.sizeOf(context).width;
    final shown = !_audio
        ? label
        : width < 360
        ? ''
        : width < 386 && !_progress.read
        ? '$n%'
        : label;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(left: _audio ? 6 : 12),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            shown,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: T.meta.copyWith(color: t.inkMuted, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ),
    );
  }
}

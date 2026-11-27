// The `.tilla` reader (postilla-backend docs/tilla.md, "Reader rules"). `parseTilla` is the only
// code that reads the format: it checks every rule and returns a trusted `Tilla`, or
// `Tilla.nil` with the reason in the log. Past it, nothing re-checks a file.
import 'dart:convert';
import 'dart:typed_data';

import 'db.dart';

/// One sentence. `words` are UTF-16 units of `text` (the file's UTF-8 byte spans, converted
/// once here), so `text.substring(w.start, w.end)` is the word as written.
class Sentence {
  const Sentence(this.text, this.words, this.startMs, this.endMs);
  final String text;
  final List<Span> words;
  final int startMs; // 0 without narration
  final int endMs;
}

/// One translation of one story, as its `.tilla` holds it.
class Tilla {
  const Tilla({
    this.id = const StoryId(''),
    this.lang = const LangId(''),
    this.original = const LangId(''),
    this.title = '',
    this.subtitle = '',
    this.level = const Level(0),
    this.genre = const GenreId(''),
    this.tags = const [],
    this.work = '',
    this.part = 0,
    this.author = const AuthorId(''),
    this.adapted = false,
    this.license = '',
    this.words = 0,
    this.bandWords = const [0, 0, 0, 0],
    this.audioMs = 0,
    this.opusSha256 = '',
    this.opusSize = 0,
    this.paragraphs = const [],
  });
  final StoryId id;
  final LangId lang;
  final LangId original; // the language the story was written in
  final String title;
  final String subtitle;
  final Level level;
  final GenreId genre;
  final List<TagId> tags; // in the order the file lists them
  final String work; // '' outside a work
  final int part; // 0 outside a work
  final AuthorId author; // '' for a story written for Postilla
  final bool adapted;
  final String license;
  final int words;
  final List<int> bandWords; // NVdB bands 0..3; all 0 outside Italian
  final int audioMs; // 0: not narrated
  final String opusSha256; // hex; '' when not narrated
  final int opusSize;
  final List<List<Sentence>> paragraphs; // paragraph p, sentence s lines up across translations

  static const nil = Tilla();
}

/// Reads a `.tilla` (already gunzipped and checked against its sha256). A file that breaks a
/// reader rule gives `Tilla.nil`, and the caller keeps what it had.
Tilla parseTilla(Uint8List bytes) {
  try {
    return _Reader(bytes).tilla();
  } on _Reject catch (e) {
    appLog('tilla: ${e.reason}');
    return Tilla.nil;
  }
}

class _Reject {
  const _Reject(this.reason);
  final String reason;
}

Never _reject(String reason) => throw _Reject(reason);

class _Reader {
  _Reader(this.b) : bd = ByteData.sublistView(b);
  final Uint8List b;
  final ByteData bd;
  int p = 0;

  // Rule 2: every length fits in the file.
  int _take(int n) {
    if (p + n > b.length) _reject('cut short at byte $p (needs $n more)');
    final at = p;
    p += n;
    return at;
  }

  int u8() => b[_take(1)];
  int u16() => bd.getUint16(_take(2));
  int u32() => bd.getUint32(_take(4));
  Uint8List bytes(int n) => Uint8List.sublistView(b, _take(n), p);

  Uint8List strBytes() => bytes(u32());

  // Rule 3: every str is valid UTF-8.
  String str(String field) {
    final raw = strBytes();
    try {
      return utf8.decode(raw);
    } on FormatException {
      _reject('$field: not UTF-8');
    }
  }

  // Rule 3: non-empty ASCII followed only by zero bytes.
  LangId lang(String field) {
    final raw = bytes(8);
    var n = 0;
    while (n < 8 && raw[n] != 0) {
      if (raw[n] > 0x7f) _reject('$field: not ASCII');
      n++;
    }
    if (n == 0) _reject('$field: empty');
    for (var i = n; i < 8; i++) {
      if (raw[i] != 0) _reject('$field: bytes after the zero padding');
    }
    return LangId(ascii.decode(Uint8List.sublistView(raw, 0, n)));
  }

  Tilla tilla() {
    // Rule 1.
    if (b.length < 6 || b[0] != 0x54 || b[1] != 0x49 || b[2] != 0x4c || b[3] != 0x4c || b[4] != 0x41) {
      _reject('not a .tilla');
    }
    p = 5;
    final version = u8();
    if (version != 1) _reject('version $version');

    final idHex = _hex(bytes(16));
    final id = StoryId('${idHex.substring(0, 8)}-${idHex.substring(8, 12)}-${idHex.substring(12, 16)}-'
        '${idHex.substring(16, 20)}-${idHex.substring(20)}');
    final language = lang('lang');
    final original = lang('original');
    final title = str('title');
    final subtitle = str('subtitle');
    final level = u8();
    final genre = str('genre');
    final tags = [for (var i = u16(); i > 0; i--) TagId(str('tag'))];
    final work = str('work');
    final part = u16();
    final author = str('author');
    final adapted = u8();
    final license = str('license');
    final words = u16();
    final bands = [u16(), u16(), u16(), u16()];
    final audioMs = u32();
    final opus = bytes(32);
    final opusSize = u32();

    // Rule 4.
    if (level < 1 || level > 6) _reject('level $level');
    if (adapted > 1) _reject('adapted $adapted');
    if (work.isEmpty != (part == 0)) _reject('work "$work" with part $part');

    // Rule 5: at least one paragraph, one sentence each, no empty text.
    final paragraphCount = u16();
    if (paragraphCount == 0) _reject('no paragraphs');
    var wordTotal = 0, prevStart = 0;
    var timed = false;
    final paragraphs = <List<Sentence>>[];
    for (var pi = 0; pi < paragraphCount; pi++) {
      final sentenceCount = u16();
      if (sentenceCount == 0) _reject('paragraph $pi: no sentences');
      final sentences = <Sentence>[];
      for (var si = 0; si < sentenceCount; si++) {
        final where = 'paragraph $pi, sentence $si';
        final raw = strBytes();
        if (raw.isEmpty) _reject('$where: empty');
        final String text;
        try {
          text = utf8.decode(raw);
        } on FormatException {
          _reject('$where: not UTF-8');
        }
        final units = _utf16Offsets(raw);
        final spans = <Span>[];
        var prevEnd = 0;
        for (var wi = u16(); wi > 0; wi--) {
          // Rule 6: in order, not overlapping, inside the text, on character boundaries.
          final start = u16(), end = u16();
          if (start >= end || end > raw.length || start < prevEnd) _reject('$where: word $start..$end');
          if (units[start] < 0 || units[end] < 0) _reject('$where: word $start..$end splits a character');
          spans.add(Span(units[start], units[end]));
          prevEnd = end;
        }
        wordTotal += spans.length;
        final startMs = u32(), endMs = u32();
        if (startMs != 0 || endMs != 0) timed = true;
        // Rule 8, per sentence (checked against the header once every sentence is read).
        if (startMs > endMs || endMs > audioMs || startMs < prevStart) _reject('$where: times $startMs..$endMs');
        prevStart = startMs;
        sentences.add(Sentence(text, spans, startMs, endMs));
      }
      paragraphs.add(sentences);
    }
    // Rule 2: nothing after the last paragraph.
    if (p != b.length) _reject('${b.length - p} bytes after the last paragraph');

    // Rule 7.
    if (wordTotal != words) _reject('words $words, spans $wordTotal');
    final bandSum = bands.reduce((a, c) => a + c);
    if (language.v == 'it' ? bandSum != words : bandSum != 0) _reject('band_words $bands for ${language.v}');

    // Rule 8: the three narration fields are all zero exactly when every time is.
    final opusZero = opus.every((x) => x == 0);
    if ((audioMs == 0) == timed || (opusSize == 0) == timed || opusZero == timed) {
      _reject('narration fields $audioMs/$opusSize${opusZero ? '/no sha' : ''} with${timed ? '' : 'out'} times');
    }

    return Tilla(
      id: id,
      lang: language,
      original: original,
      title: title,
      subtitle: subtitle,
      level: Level(level),
      genre: GenreId(genre),
      tags: tags,
      work: work,
      part: part,
      author: AuthorId(author),
      adapted: adapted == 1,
      license: license,
      words: words,
      bandWords: bands,
      audioMs: audioMs,
      opusSha256: timed ? _hex(opus) : '',
      opusSize: opusSize,
      paragraphs: paragraphs,
    );
  }
}

/// For each byte offset 0..len of valid UTF-8, its UTF-16 offset, or -1 inside a character.
List<int> _utf16Offsets(Uint8List s) {
  final out = List<int>.filled(s.length + 1, -1);
  var u = 0;
  for (var i = 0; i < s.length;) {
    out[i] = u;
    final lead = s[i];
    final n = lead < 0x80 ? 1 : (lead < 0xe0 ? 2 : (lead < 0xf0 ? 3 : 4));
    u += n == 4 ? 2 : 1; // a 4-byte character is a surrogate pair
    i += n;
  }
  out[s.length] = u;
  return out;
}

String _hex(Uint8List b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

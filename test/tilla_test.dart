// The `.tilla` reader (postilla-backend docs/tilla.md): the files staging publishes, and every
// reader rule broken one at a time.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/db/tilla.dart';

const fixtures = 'test/fixtures/staging';

/// The staging feed's records: (id, lang, sha256) of every published translation.
List<(String, String, String)> feed() {
  final b = File('$fixtures/api/stories').readAsBytesSync();
  String hex(int from, int to) => [for (final x in b.sublist(from, to)) x.toRadixString(16).padLeft(2, '0')].join();
  return [
    for (var r = 9; r + 61 <= b.length; r += 61)
      (
        '${hex(r, r + 4)}-${hex(r + 4, r + 6)}-${hex(r + 6, r + 8)}-${hex(r + 8, r + 10)}-${hex(r + 10, r + 16)}',
        String.fromCharCodes(b.sublist(r + 16, r + 24).where((c) => c != 0)),
        hex(r + 25, r + 57),
      ),
  ];
}

Uint8List published(String id, String lang, String sha) =>
    Uint8List.fromList(gzip.decode(File('$fixtures/files/stories/$id/$lang/$sha.tilla.gz').readAsBytesSync()));

Tilla read(String id, String lang) {
  final (_, _, sha) = feed().firstWhere((r) => r.$1 == id && r.$2 == lang);
  return parseTilla(published(id, lang, sha));
}

const treno = 'd0159518-99cc-46f0-bef2-b5b6f6f9a76d';
const pinocchio = 'f16c1a4c-fbf8-4434-8c2e-1fc10ccf99a5';

// ---------------------------------------------------------------- a writer for broken files

/// One sentence as the file stores it: spans in UTF-8 bytes of `text`.
typedef S = ({String text, List<(int, int)> words, int start, int end});

S sentence(String text, {List<(int, int)>? words, int start = 0, int end = 0}) {
  final b = utf8.encode(text);
  final spans = <(int, int)>[];
  for (var i = 0; i < b.length;) {
    if (b[i] == 0x20 || b[i] == 0x2e) {
      i++;
      continue;
    }
    final s = i;
    while (i < b.length && b[i] != 0x20 && b[i] != 0x2e) {
      i++;
    }
    spans.add((s, i));
  }
  return (text: text, words: words ?? spans, start: start, end: end);
}

/// A valid Italian `.tilla`, one field at a time overridable, as bytes. `raw` replaces the
/// encoded bytes of a field by name, for breaks the typed fields can't express.
Uint8List tilla({
  String magic = 'TILLA',
  int version = 1,
  String lang = 'it',
  String title = 'Il treno',
  int level = 1,
  String work = '',
  int part = 0,
  int adapted = 0,
  int? words,
  List<int>? bands,
  int audioMs = 0,
  int opusByte = 0,
  int opusSize = 0,
  List<List<S>>? paragraphs,
  Map<String, List<int>> raw = const {},
  List<int> trailing = const [],
}) {
  paragraphs ??= [
    [sentence('Marta arriva.'), sentence('Il binario è vuoto.')],
  ];
  final count = paragraphs.expand((p) => p).fold(0, (n, s) => n + s.words.length);
  words ??= count;
  bands ??= lang == 'it' ? [0, words, 0, 0] : [0, 0, 0, 0];
  final out = BytesBuilder();
  void u8(int v) => out.addByte(v);
  void u16(int v) => out.add([v >> 8 & 0xff, v & 0xff]);
  void u32(int v) => out.add([v >> 24 & 0xff, v >> 16 & 0xff, v >> 8 & 0xff, v & 0xff]);
  void str(String name, String v) {
    if (raw.containsKey(name)) return out.add(raw[name]!);
    final b = utf8.encode(v);
    u32(b.length);
    out.add(b);
  }

  void langField(String name, String v) => out.add(raw[name] ?? [...ascii.encode(v), ...List.filled(8 - v.length, 0)]);

  out.add(ascii.encode(magic));
  u8(version);
  out.add([for (var i = 0; i < 16; i++) 0xd0 + i]);
  langField('lang', lang);
  langField('original', 'it');
  str('title', title);
  str('subtitle', 'Un viaggio.');
  u8(level);
  str('genre', 'quotidiano');
  u16(2);
  str('tag0', 'treno');
  str('tag1', 'emilia-romagna');
  str('work', work);
  u16(part);
  str('author', '');
  u8(adapted);
  str('license', 'LicenseRef-Postilla');
  u16(words);
  bands.forEach(u16);
  u32(audioMs);
  out.add(List.filled(32, opusByte));
  u32(opusSize);
  u16(paragraphs.length);
  for (final p in paragraphs) {
    u16(p.length);
    for (final s in p) {
      str('text', s.text);
      u16(s.words.length);
      for (final (a, b) in s.words) {
        u16(a);
        u16(b);
      }
      u32(s.start);
      u32(s.end);
    }
  }
  out.add(trailing);
  return out.toBytes();
}

/// A narrated variant of the default file: 2 sentences, 0–900 and 900–2000 ms of 2000.
Uint8List narrated({List<(int, int)> times = const [(0, 900), (900, 2000)], int audioMs = 2000, int opusSize = 4096}) =>
    tilla(audioMs: audioMs, opusByte: 7, opusSize: opusSize, paragraphs: [
      [
        sentence('Marta arriva.', start: times[0].$1, end: times[0].$2),
        sentence('Il binario è vuoto.', start: times[1].$1, end: times[1].$2),
      ],
    ]);

void main() {
  test('every translation staging publishes parses, as its feed record names it', () {
    final records = feed();
    expect(records.length, 16);
    for (final (id, lang, sha) in records) {
      final bytes = published(id, lang, sha);
      expect(sha256.convert(bytes).toString(), sha);
      final t = parseTilla(bytes);
      expect((t.id.v, t.lang.v, t.original.v), (id, lang, 'it'), reason: '$id $lang');
      expect(t.paragraphs, isNotEmpty);
      expect(t.paragraphs.expand((p) => p).fold(0, (n, s) => n + s.words.length), t.words);
      // Italian is narrated and counted in bands; pt-BR is neither.
      if (lang == 'it') {
        expect(t.bandWords.reduce((a, b) => a + b), t.words);
        expect((t.audioMs > 0, t.opusSize > 0, t.opusSha256.length), (true, true, 64));
      } else {
        expect(t.bandWords, [0, 0, 0, 0]);
        expect((t.audioMs, t.opusSize, t.opusSha256), (0, 0, ''));
      }
    }
  });

  test('the two translations of a story line up sentence by sentence and share the story fields', () {
    for (final id in feed().map((r) => r.$1).toSet()) {
      final it = read(id, 'it'), pt = read(id, 'pt-BR');
      expect([for (final p in pt.paragraphs) p.length], [for (final p in it.paragraphs) p.length]);
      expect(pt.tags, it.tags);
      expect((pt.level, pt.genre, pt.work, pt.part, pt.author, pt.adapted, pt.license),
          (it.level, it.genre, it.work, it.part, it.author, it.adapted, it.license));
    }
  });

  test('the header of a real story', () {
    final t = read(treno, 'it');
    expect((t.title, t.subtitle), ('Il treno per Bologna', 'Marta va a trovare la nonna dopo due anni.'));
    // Tags in the order story.json lists them.
    expect((t.level, t.genre.v), (const Level(2), 'viaggio'));
    expect(t.tags.map((x) => x.v), ['treno', 'emilia-romagna']);
    expect((t.work, t.part, t.author.v, t.adapted, t.license), ('', 0, '', false, 'LicenseRef-Postilla'));
    expect(read(treno, 'pt-BR').title, 'O trem para Bolonha');
    final p = read(pinocchio, 'it');
    expect((p.work, p.part, p.author.v, p.adapted, p.license), ('Pinocchio', 1, 'collodi', true, 'public-domain'));
  });

  test('word spans are UTF-16 units of the sentence, around accents and joined apostrophes', () {
    final s = read(treno, 'it').paragraphs.expand((p) => p).firstWhere((s) => s.text.startsWith('Il binario'));
    expect(s.text, "Il binario è quasi vuoto e l'aria sa di caffè.");
    expect([for (final w in s.words) s.text.substring(w.start, w.end)],
        ['Il', 'binario', 'è', 'quasi', 'vuoto', 'e', "l'aria", 'sa', 'di', 'caffè']);
  });

  test('narration times come through, and the sentences follow each other', () {
    final t = read(treno, 'it');
    final all = t.paragraphs.expand((p) => p).toList();
    expect(all.first.startMs, 0);
    for (var i = 0; i < all.length; i++) {
      expect(all[i].startMs <= all[i].endMs && all[i].endMs <= t.audioMs, isTrue);
      if (i > 0) expect(all[i].startMs >= all[i - 1].startMs, isTrue);
    }
    final m = parseTilla(narrated());
    expect(m.paragraphs.single.map((s) => (s.startMs, s.endMs)), [(0, 900), (900, 2000)]);
    expect((m.audioMs, m.opusSize, m.opusSha256), (2000, 4096, '07' * 32));
  });

  test('the test writer makes valid files, so each break below is the only one', () {
    expect(parseTilla(tilla()).title, 'Il treno');
    expect(parseTilla(tilla(lang: 'pt-BR')).lang.v, 'pt-BR');
    expect(parseTilla(tilla(work: 'Pinocchio', part: 1, adapted: 1)).work, 'Pinocchio');
    expect(parseTilla(narrated()).audioMs, 2000);
  });

  group("the backend's golden files (postilla-backend test/golden/, copied by tool/fetch_fixtures.dart)", () {
    Tilla golden(String name) => parseTilla(File('test/fixtures/golden/$name').readAsBytesSync());
    List<String> wordsOf(Sentence s) => [for (final w in s.words) s.text.substring(w.start, w.end)];

    test('the narrated Italian: header, bands and the sentence times the writer wrote', () {
      final t = golden('tilla-it-narrated.tilla');
      expect((t.lang.v, t.title, t.level, t.work, t.part, t.author.v, t.adapted, t.license),
          ('it', 'Il gatto e la porta', const Level(3), 'Fiabe italiane', 2, 'calvino', true, 'CC-BY-SA-4.0'));
      expect(t.tags.map((x) => x.v), ['animali', 'casa']);
      expect(t.bandWords.reduce((a, b) => a + b), t.words);
      expect(t.audioMs, 6200);
      expect(t.paragraphs.expand((p) => p).map((s) => (s.startMs, s.endMs)), [(0, 1800), (1800, 4100), (4300, 6200)]);
      expect(wordsOf(t.paragraphs[0][0]), ["C'era", 'una', 'volta', 'un', 'gatto']);
    });

    test('its Portuguese: not narrated, no bands, and it lines up with the Italian', () {
      final it = golden('tilla-it-narrated.tilla'), pt = golden('tilla-pt-BR.tilla');
      expect((pt.lang.v, pt.audioMs, pt.opusSize, pt.opusSha256), ('pt-BR', 0, 0, ''));
      expect(pt.bandWords, [0, 0, 0, 0]);
      expect([for (final p in pt.paragraphs) p.length], [for (final p in it.paragraphs) p.length]);
      expect(wordsOf(pt.paragraphs[0][1]), contains('beira-mar'));
    });

    test("a standalone story: the word rule's edge cases come out as the backend splits them", () {
      final t = golden('tilla-it-standalone.tilla');
      expect((t.level, t.work, t.part, t.author.v, t.adapted, t.license), (const Level(1), '', 0, '', false, 'LicenseRef-Postilla'));
      expect(t.tags, isEmpty);
      final s = t.paragraphs.expand((p) => p).toList();
      // A leading apostrophe before a digit separates; a comma between digits does too.
      expect(wordsOf(s[0]), ['Negli', 'anni', '80', 'la', 'città', 'aveva', '3', '5', 'milioni', 'di', 'abitanti']);
      // The closed lists: 'sto takes its leading apostrophe, po' its final one.
      expect(wordsOf(s[1]), ["'Sto", 'caffè', 'è', 'un', "po'", 'amaro']);
      // A hyphen between letters joins; digits stand alone.
      expect(wordsOf(s[2]), ['Arrivò', 'il', 'treno', 'delle', '18', 'da', 'Bologna-centrale']);
    });
  });

  group('a file that breaks a reader rule is rejected, as Tilla.nil', () {
    final cases = <String, Uint8List Function()>{
      // 1. magic and version
      'magic': () => tilla(magic: 'TILLB'),
      'version 2': () => tilla(version: 2),
      'version 0': () => tilla(version: 0),
      // 2. lengths fit, nothing after the last paragraph
      'empty file': () => Uint8List(0),
      'cut in the header': () => Uint8List.sublistView(tilla(), 0, 40),
      'cut in the last sentence': () {
        final b = tilla();
        return Uint8List.sublistView(b, 0, b.length - 3);
      },
      'a trailing byte': () => tilla(trailing: [0]),
      'a string longer than the file': () => tilla(raw: {'title': [0x7f, 0, 0, 0, 0x41]}),
      // 3. UTF-8 and language tags
      'invalid UTF-8 in a string': () => tilla(raw: {'title': [0, 0, 0, 2, 0xc3, 0x28]}),
      'empty lang': () => tilla(raw: {'lang': List.filled(8, 0)}),
      'non-zero byte after lang': () => tilla(raw: {'lang': [0x69, 0x74, 0, 0x41, 0, 0, 0, 0]}),
      'non-ASCII lang': () => tilla(raw: {'original': [0x69, 0xe8, 0, 0, 0, 0, 0, 0]}),
      // 4. level, adapted, work and part
      'level 0': () => tilla(level: 0),
      'level 7': () => tilla(level: 7),
      'adapted 2': () => tilla(adapted: 2),
      'work without part': () => tilla(work: 'Pinocchio'),
      'part without work': () => tilla(part: 1),
      // 5. at least one paragraph and sentence, no empty text
      'no paragraphs': () => tilla(paragraphs: [], words: 0),
      'an empty paragraph': () => tilla(paragraphs: [
            [sentence('Marta arriva.')],
            [],
          ]),
      'an empty sentence': () => tilla(paragraphs: [
            [sentence('Marta arriva.'), sentence('', words: [])],
          ]),
      // 6. spans in order, inside the text, on character boundaries
      'start == end': () => tilla(paragraphs: [
            [sentence('Marta arriva.', words: [(0, 5), (6, 6)])],
          ]),
      'end past the text': () => tilla(paragraphs: [
            [sentence('Marta arriva.', words: [(0, 5), (6, 14)])],
          ]),
      'overlapping words': () => tilla(paragraphs: [
            [sentence('Marta arriva.', words: [(0, 5), (4, 12)])],
          ]),
      'out of order': () => tilla(paragraphs: [
            [sentence('Marta arriva.', words: [(6, 12), (0, 5)])],
          ]),
      'a span inside a character': () => tilla(paragraphs: [
            // "è" is 2 bytes at 11..13: ending at 12 splits it.
            [sentence('Il binario è vuoto.', words: [(0, 2), (3, 10), (11, 12)])],
          ]),
      // 7. word counts and bands
      'words disagrees with the spans': () => tilla(words: 7, bands: [0, 7, 0, 0]),
      'Italian bands short of words': () => tilla(bands: [0, 1, 0, 0]),
      'bands outside Italian': () => tilla(lang: 'pt-BR', bands: [0, 6, 0, 0]),
      // 8. narration
      'audio length without times': () => tilla(audioMs: 2000, opusByte: 7, opusSize: 4096),
      'times without audio length': () => narrated(audioMs: 0, opusSize: 0),
      'opus size missing': () => narrated(opusSize: 0),
      'end before start': () => narrated(times: [(0, 900), (1500, 1000)]),
      'end after the audio': () => narrated(times: [(0, 900), (900, 2500)]),
      'starts going backwards': () => narrated(times: [(500, 900), (100, 2000)]),
    };
    for (final MapEntry(key: name, value: bytes) in cases.entries) {
      test(name, () {
        final t = parseTilla(bytes());
        expect(t.id.v, '');
        expect(t.paragraphs, isEmpty);
      });
    }
  });
}

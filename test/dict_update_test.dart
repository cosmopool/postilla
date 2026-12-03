// Dictionary updates (ARQ-24, ARQ-11..13, OFF-21, OFF-23): a sync reads `dict/latest`, downloads a
// new build, checks it and swaps it in live; against a fake bucket serving a small build made here
// with postilla-content's CONTRACT.md schema.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/main.dart';
import 'package:postilla/settings/settings.dart';
import 'package:sqlite3/sqlite3.dart';

import 'content.dart';
import 'fake_server.dart';

/// A dictionary build: `meta.version` as given, and one lemma, `nuovissimo`, the bundled build
/// doesn't have. Returns its `.db.gz` bytes.
Uint8List build(String version, {String word = 'nuovissimo', String buildDate = ''}) {
  final dir = Directory.systemTemp.createTempSync('postilla-dict');
  final db = sqlite3.open('${dir.path}/dict.db');
  db.execute('''
    CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
    CREATE TABLE entry (id INTEGER PRIMARY KEY, word TEXT NOT NULL, word_norm TEXT NOT NULL,
                        pos TEXT NOT NULL, band INTEGER NOT NULL, data TEXT NOT NULL);
    CREATE TABLE form (form TEXT NOT NULL, form_norm TEXT NOT NULL, entry_id INTEGER NOT NULL);
    CREATE INDEX entry_word ON entry(word);
    CREATE INDEX entry_word_norm ON entry(word_norm);
    CREATE INDEX form_form ON form(form);
    CREATE INDEX form_form_norm ON form(form_norm);
  ''');
  db.execute("INSERT INTO meta VALUES ('version', ?), ('wiktionary_dump', '2026-11-01'), ('license', 'CC-BY-SA-4.0'), ('attribution', 'Wiktionary')", [version]);
  if (buildDate.isNotEmpty) db.execute("INSERT INTO meta VALUES ('build_date', ?)", [buildDate]);
  db.execute("INSERT INTO entry VALUES (1, ?, ?, 'aggettivo', 1, '{}')", [word, word]);
  db.execute('INSERT INTO form VALUES (?, ?, 1)', [word, word]);
  db.close();
  final gz = Uint8List.fromList(gzip.encode(File('${dir.path}/dict.db').readAsBytesSync()));
  dir.deleteSync(recursive: true);
  return gz;
}

String sha(List<int> b) => sha256.convert(b).toString();

/// Serves `gz` as the bucket's current dictionary; returns its sha256.
String publish(FakeServer s, Uint8List gz, {String? latest}) {
  final h = sha(gz);
  s.objects['/files/dict/$h.db.gz'] = gz;
  s.objects['/files/dict/latest'] = utf8.encode(latest ?? '$h ${gz.length}\n');
  return h;
}

/// The downloaded builds on the device: `<files>/dict/*.db`.
List<String> builds(Directory dir) {
  final d = Directory('${dir.path}/dict');
  if (!d.existsSync()) return const [];
  return [for (final f in d.listSync().whereType<File>()) f.uri.pathSegments.last]..sort();
}

void main() {
  late FakeServer server;
  late Directory dir;
  late String bundled; // the seed's build; those made here are 1.99.x, which no release has
  setUp(() async {
    server = await FakeServer.start();
    dir = await openTestDbs(api: server.api, files: server.files);
    bundled = (await dbContentInfo()).dictVersion;
  });
  tearDown(() => server.close());

  test('a new build is downloaded, checked and swapped in live; the next lookup uses it', () async {
    expect(await dbLemmas('nuovissimo'), isEmpty);
    expect((await dbContentInfo()).dictVersion, bundled);
    final gz = build('1.99.0');
    final h = publish(server, gz);
    final swaps = dictChanged.value;

    await dbSync();
    await Future<void>.delayed(const Duration(milliseconds: 50)); // the isolate's event
    expect(dictChanged.value, swaps + 1, reason: 'an open Reader rebuilds its lemma batch on it');
    expect(server.hits, contains('/files/dict/$h.db.gz'));
    expect((await dbLemmas('nuovissimo')).single.lemma, 'nuovissimo');
    expect((await dbContentInfo()).dictVersion, '1.99.0');
    expect(builds(dir), ['$h.db']);
    expect((await dbIndexState()).unknownFormat, isFalse);

    // The same build again: nothing is downloaded, nothing swapped.
    server.hits.clear();
    await dbSync();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(dictChanged.value, swaps + 1);
    expect(server.hits.where((p) => p.startsWith('/files/dict/') && p.endsWith('.db.gz')), isEmpty);
  });

  testWidgets('Settings › Sobre, already open, shows the new build and its build date after a swap (AJU-04)', (t) async {
    t.view.physicalSize = const Size(402 * 3, 1400 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.runAsync(loadSettings);
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await t.tap(find.text('Ajustes').last);
    for (var i = 0; i < 10; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Versão $bundled'), findsOneWidget);
    await t.runAsync(() async {
      publish(server, build('1.99.0', buildDate: '2026-12-01'));
      await dbSync();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    for (var i = 0; i < 10; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Versão 1.99.0'), findsOneWidget);
    expect(find.text('Compilado em 01/12/2026 · Wikizionario de 01/11/2026'), findsOneWidget);
  });

  test('after a restart the downloaded build is the one in use', () async {
    final h = publish(server, build('1.99.0'));
    await dbSync();
    await openTestDbs(api: server.api, files: server.files, fixture: false, dir: dir);
    expect((await dbContentInfo()).dictVersion, '1.99.0');
    expect((await dbLemmas('nuovissimo')).single.lemma, 'nuovissimo');
    server.hits.clear();
    await dbSync();
    expect(server.hits, isNot(contains('/files/dict/$h.db.gz')));
  });

  test('a build that fails its size or sha256 is discarded; the old one stays and the next sync tries again', () async {
    final gz = build('1.99.0');
    final h = sha(gz);
    // Bytes of another build under this sha256, then a size dict/latest doesn't promise.
    server.objects['/files/dict/$h.db.gz'] = build('1.99.0', word: 'altro');
    server.objects['/files/dict/latest'] = utf8.encode('$h ${gz.length}\n');
    await dbSync();
    expect((await dbContentInfo()).dictVersion, bundled);
    expect(builds(dir), isEmpty);

    server.objects['/files/dict/$h.db.gz'] = gz;
    await dbSync();
    expect((await dbContentInfo()).dictVersion, '1.99.0');
  });

  test('an interrupted download resumes with Range on the next sync', () async {
    final gz = build('1.99.0');
    final h = publish(server, gz);
    server.cut['/files/dict/$h.db.gz'] = gz.length ~/ 2;
    await dbSync();
    expect((await dbContentInfo()).dictVersion, bundled);

    await dbSync();
    expect(server.ranges['/files/dict/$h.db.gz'], ['bytes=${gz.length ~/ 2}-']);
    expect((await dbContentInfo()).dictVersion, '1.99.0');
  });

  test('a download that stalls is given up after the timeout, and the next sync resumes it', () async {
    await openTestDbs(api: server.api, files: server.files, fixture: false, dir: dir, timeout: const Duration(milliseconds: 300));
    final gz = build('1.99.0');
    final h = publish(server, gz);
    server.stall['/files/dict/$h.db.gz'] = gz.length ~/ 2;
    await dbSync().timeout(const Duration(seconds: 5));
    expect((await dbContentInfo()).dictVersion, bundled);

    await dbSync().timeout(const Duration(seconds: 5));
    expect(server.ranges['/files/dict/$h.db.gz'], ['bytes=${gz.length ~/ 2}-']);
    expect((await dbContentInfo()).dictVersion, '1.99.0');
  });

  test('a feed that fails (backend down, 429) still checks the dictionary in the bucket (OFF-27, ARQ-10)', () async {
    publish(server, build('1.99.0'));
    server.answer['/api/stories'] = () => null;
    await dbSync();
    expect((await dbContentInfo()).dictVersion, '1.99.0');

    server.answer['/api/stories'] = () => (status: 429, body: 'slow down\n'.codeUnits, headers: const {'Retry-After': '60'});
    await dbSync();
    publish(server, build('1.99.1'));
    server.hits.clear();
    await dbSync();
    expect(server.hits.where((h) => h.startsWith('/api/')), isEmpty);
    expect((await dbContentInfo()).dictVersion, '1.99.1');
  });

  test('a build of a major this app does not read is not used, and sets the unknown-format flag (ARQ-13)', () async {
    publish(server, build('2.0.0'));
    await dbSync();
    expect((await dbContentInfo()).dictVersion, bundled);
    expect(await dbLemmas('nuovissimo'), isEmpty);
    expect(builds(dir), isEmpty);
    expect((await dbIndexState()).unknownFormat, isTrue);
  });

  test("the notice a rejected build raised stays while dict/latest can't be read; a 404 is an answer (OFF-26, ARQ-29)", () async {
    publish(server, build('2.0.0'));
    await dbSync();
    expect((await dbIndexState()).unknownFormat, isTrue);

    server.answer['/files/dict/latest'] = () => null;
    await dbSync();
    expect((await dbIndexState()).unknownFormat, isTrue);
    server.answer['/files/dict/latest'] = () => (status: 503, body: 'unavailable\n'.codeUnits, headers: const <String, String>{});
    await dbSync();
    expect((await dbIndexState()).unknownFormat, isTrue);

    server.answer.remove('/files/dict/latest');
    server.objects.remove('/files/dict/latest');
    await dbSync();
    expect((await dbIndexState()).unknownFormat, isFalse);
  });

  test('a dict/latest that is not the contract line changes nothing', () async {
    for (final bad in ['nonsense\n', '${'a' * 64}\n', '${'A' * 64} 10\n', '${'a' * 64} -1\n']) {
      server.objects['/files/dict/latest'] = utf8.encode(bad);
      await dbSync();
      expect((await dbContentInfo()).dictVersion, bundled, reason: bad);
    }
    expect(server.hits.where((p) => p.endsWith('.db.gz')), isEmpty);
  });

  test('with no dict/latest at all (404, or no network), the bundled build keeps working', () async {
    await dbSync();
    expect((await dbContentInfo()).dictVersion, bundled);
    expect((await dbLemmas("l'aria")).first.lemma, 'aria');
  });
}

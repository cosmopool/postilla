// Sync (OFF-20..27, ARQ-20..23, ARQ-26, ARQ-29): the feed and the files staging publishes,
// served by a fake backend and bucket, applied to an empty index.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';

import 'content.dart';
import 'fake_server.dart';

const treno = 'd0159518-99cc-46f0-bef2-b5b6f6f9a76d';
const trieste = '92bf590f-8a4d-4857-9701-68851b3e6e97';

/// The `.tilla` files on the device, as `<id>/<lang>/<sha256>`.
Set<String> filesOn(Directory dir) {
  final root = Directory('${dir.path}/stories');
  if (!root.existsSync()) return {};
  return {
    for (final f in root.listSync(recursive: true).whereType<File>())
      f.path.substring(root.path.length + 1).replaceAll('.tilla', ''),
  };
}

/// What the fixture feed names, as `<id>/<lang>/<sha256>`.
Set<String> published(FakeServer s) => {
      for (final r in s.feed)
        '${_id(r)}/${FakeServer.langOf(r)}/${[for (final b in r.sublist(25, 57)) b.toRadixString(16).padLeft(2, '0')].join()}',
    };

String _id(Uint8List r) {
  final h = [for (final b in r.sublist(0, 16)) b.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

String shaOf(FakeServer s, String id, String lang) =>
    published(s).firstWhere((k) => k.startsWith('$id/$lang/')).split('/').last;

String fileKey(String id, String lang, String sha) => '/files/stories/$id/$lang/$sha.tilla.gz';

void main() {
  late FakeServer server;
  late Directory dir;
  setUp(() async {
    server = await FakeServer.start();
    dir = await openTestDbs(api: server.api, files: server.files, fixture: false);
  });
  tearDown(() => server.close());

  test('a first sync applies every story, its files, the lists and the cursor', () async {
    expect(await dbStories(), isEmpty);
    expect(await dbSync(), isTrue);

    expect(server.sinces, [0]);
    expect(filesOn(dir), published(server));
    final stories = await dbStories();
    expect(stories.length, 8);
    final t = stories.firstWhere((s) => s.id.v == treno);
    expect((t.title, t.level.v, t.genre.v, t.words, t.hasNative), ('Il treno per Bologna', 2, 'viaggio', t.words, true));
    expect(t.tags.map((x) => x.v), ['emilia-romagna', 'treno']); // by id (BIB-01)
    expect(t.audioMs, greaterThan(0));
    expect(await dbParagraphs(t.id), isNotEmpty);
    // Every story is new: counted once each and marked "Chegou agora" (ARQ-26).
    expect(stories.every((s) => s.arrived), isTrue);
    final st = await dbIndexState();
    expect((st.cursor, st.newCount, st.unknownFormat), (16, 8, false));
    // The feed returned records, so the lists came too (ARQ-27).
    expect((await dbLists()).tags.length, 15);
  });

  test('nothing new: one feed call and the dictionary pointer, no file, no list', () async {
    await dbSync();
    server.hits.clear();
    expect(await dbSync(), isFalse);
    expect(server.hits, ['/api/stories', '/files/dict/latest']);
    expect(server.sinces.last, 16);
  });

  test('a record whose sha256 is already on the device downloads nothing (ARQ-21)', () async {
    await dbSync();
    await dbNewCountReset();
    // A language switch back to the same pair asks the whole feed again (ARQ-22).
    await dbSetLanguages(const LangId('it'), const LangId('pt-BR'));
    expect((await dbIndexState()).resync, isTrue);
    server.hits.clear();
    await dbSync();
    expect(server.hits.where((h) => h.startsWith('/files/stories/')), isEmpty);
    final st = await dbIndexState();
    expect((st.cursor, st.newCount, st.resync), (16, 0, false));
  });

  test('a story whose file fails is skipped; later ones apply and the cursor waits below it (ARQ-22)', () async {
    // Lettera da Trieste's records are cursors 11 and 12 in staging's feed.
    final bad = fileKey(trieste, 'pt-BR', shaOf(server, trieste, 'pt-BR'));
    server.answer[bad] = () => FakeServer.ok(FakeServer.fixture(fileKey(treno, 'pt-BR', shaOf(server, treno, 'pt-BR')))); // wrong bytes
    expect(await dbSync(), isTrue);
    var stories = await dbStories();
    expect(stories.length, 7);
    expect(stories.any((s) => s.id.v == trieste), isFalse, reason: 'its Italian waits with its Portuguese (OFF-22)');
    expect(filesOn(dir).where((f) => f.startsWith(trieste)), isEmpty);
    expect((await dbIndexState()).cursor, 10);

    // Dropped mid-download: still skipped.
    server.answer[bad] = () => null;
    await dbSync();
    expect((await dbIndexState()).cursor, 10);

    // Fixed: the next sync asks from the cursor, applies it and moves past it.
    server.answer.remove(bad);
    await dbSync();
    expect(server.sinces.last, 10);
    stories = await dbStories();
    expect(stories.length, 8);
    expect((await dbIndexState()).cursor, 16);
    expect(stories.firstWhere((s) => s.id.v == trieste).arrived, isTrue);
  });

  test('a republished translation replaces its file and row; not a new story', () async {
    await dbSync();
    await dbNewCountReset();
    await dbArrivalOpened(const StoryId(treno));
    final old = shaOf(server, treno, 'it');
    final tilla = Uint8List.fromList(gzip.decode(FakeServer.fixture(fileKey(treno, 'it', old))));
    tilla[38 + 4 + 3] = 'T'.codeUnitAt(0); // "Il treno" → "Il Treno"
    final sha = sha256.convert(tilla).toString();
    server.answer[fileKey(treno, 'it', sha)] = () => FakeServer.ok(gzip.encode(tilla));
    server.feed.add(FakeServer.record(treno, 'it', 1, sha, 17));

    expect(await dbSync(), isTrue);
    final t = (await dbStories()).firstWhere((s) => s.id.v == treno);
    expect(t.title, 'Il Treno per Bologna');
    expect((t.arrived, (await dbIndexState()).newCount, (await dbIndexState()).cursor), (false, 0, 17));
    expect(filesOn(dir), containsAll(['$treno/it/$sha', '$treno/pt-BR/${shaOf(server, treno, 'pt-BR')}']));
    expect(filesOn(dir), isNot(contains('$treno/it/$old')), reason: 'the superseded file is deleted');
  });

  test('a removed story leaves the device; a removed one it never had is ignored (OFF-25)', () async {
    await dbSync();
    server.feed.addAll([
      FakeServer.record(treno, 'it', 2, '', 17),
      FakeServer.record(treno, 'pt-BR', 2, '', 18),
      FakeServer.record('00000000-0000-7000-8000-000000000000', 'it', 2, '', 19),
    ]);
    expect(await dbSync(), isTrue);
    final stories = await dbStories();
    expect(stories.length, 7);
    expect(stories.any((s) => s.id.v == treno), isFalse);
    expect(filesOn(dir).where((f) => f.startsWith(treno)), isEmpty);
    expect(await dbParagraphs(const StoryId(treno)), isEmpty);
    expect((await dbIndexState()).cursor, 19);
  });

  group('a format the app doesn\'t read stops the sync and sets the unknown-format flag (OFF-26)', () {
    final cases = <String, void Function(FakeServer)>{
      'feed version 2': (s) => s.answer['/api/stories'] = () => FakeServer.ok(FakeServer.feedBody(s.feed, version: 2)),
      'change 3': (s) => s.feed.add(FakeServer.record(treno, 'it', 3, '', 17)),
      '.tilla version 2': (s) {
        final key = fileKey(treno, 'it', shaOf(s, treno, 'it'));
        final t = Uint8List.fromList(gzip.decode(FakeServer.fixture(key)))..[5] = 2;
        // Its sha256 no longer matches, so give it a record that names the new one.
        final sha = sha256.convert(t).toString();
        s.answer[fileKey(treno, 'it', sha)] = () => FakeServer.ok(gzip.encode(t));
        s.feed.add(FakeServer.record(treno, 'it', 1, sha, 17));
      },
    };
    for (final MapEntry(key: name, value: setUpCase) in cases.entries) {
      test(name, () async {
        await dbSync();
        final before = await dbStories();
        setUpCase(server);
        await dbSync();
        final st = await dbIndexState();
        expect((st.unknownFormat, st.cursor), (true, 16));
        expect((await dbStories()).map((s) => s.title), before.map((s) => s.title));

        // An app that reads everything the feed sends clears it.
        server.answer.clear();
        server.feed.removeWhere((r) => FakeServer.cursorOf(r) > 16);
        await dbSync();
        expect((await dbIndexState()).unknownFormat, isFalse);
      });
    }
  });

  test('while the notice is up, each sync reads the lists again, and only lists it reads clear it (OFF-26)', () async {
    server.answer['/api/tags'] = () => FakeServer.ok(FakeServer.fixture('/api/tags')..[4] = 2);
    await dbSync();
    expect((await dbIndexState()).unknownFormat, isTrue);

    server.hits.clear();
    await dbSync();
    expect(server.hits, contains('/api/tags'));
    expect((await dbIndexState()).unknownFormat, isTrue);

    server.answer['/api/tags'] = () => (status: 500, body: 'database is locked\n'.codeUnits, headers: const <String, String>{});
    await dbSync();
    expect((await dbIndexState()).unknownFormat, isTrue);

    server.answer.remove('/api/tags');
    await dbSync();
    expect((await dbIndexState()).unknownFormat, isFalse);
    expect((await dbLists()).tags.length, 15);
  });

  test('a broken feed body changes nothing and sets no flag', () async {
    server.answer['/api/stories'] = () => FakeServer.ok(FakeServer.feedBody(server.feed).sublist(0, 100));
    expect(await dbSync(), isFalse);
    expect(await dbStories(), isEmpty);
    expect((await dbIndexState()).unknownFormat, isFalse);
  });

  test('a 429 on the feed: no call to the backend until Retry-After, files untouched (OFF-27)', () async {
    server.answer['/api/stories'] = () => (status: 429, body: 'slow down\n'.codeUnits, headers: const {'Retry-After': '60'});
    expect(await dbSync(), isFalse);
    server.answer.remove('/api/stories');
    server.hits.clear();
    expect(await dbSync(), isFalse);
    expect(server.hits, ['/files/dict/latest']);
  });

  test('an answer that stalls is given up after the timeout, and the next sync runs (OFF-05, ARQ-20)', () async {
    await openTestDbs(api: server.api, files: server.files, fixture: false, dir: dir, timeout: const Duration(milliseconds: 300));
    server.answer['/api/stories'] = () => Completer<Answer?>().future;
    expect(await dbSync().timeout(const Duration(seconds: 5)), isFalse);
    server.answer.remove('/api/stories');
    expect(await dbSync().timeout(const Duration(seconds: 5)), isTrue);
    expect((await dbStories()).length, 8);
  });

  test('a trigger while a sync runs is dropped (ARQ-20)', () async {
    final first = dbSync(), second = dbSync();
    expect(await second, isFalse);
    expect(await first, isTrue);
    expect(server.sinces, [0]);
  });

  test('switching languages mid-sync stops it before it writes the old pair\'s cursor, then syncs the new pair', () async {
    // The switch lands while the feed is on its way, before any story is written.
    server.answer['/api/stories'] = () {
      server.answer['/api/stories'] = () => FakeServer.ok(FakeServer.feedBody(const []));
      dbSetLanguages(const LangId('it'), const LangId('en'));
      return FakeServer.ok(FakeServer.feedBody(server.feed));
    };
    await dbSync();
    final st = await dbIndexState();
    expect((st.native.v, st.cursor, st.resync), ('en', 0, false));
    expect(await dbStories(), isEmpty);
  });

  test('a narration that can\'t be written leaves the databases answering, and the next open downloads it again (OFF-04, LEI-14)', () async {
    await dbSync();
    final opus = Directory('assets/seed/prod/audio').listSync().whereType<File>().firstWhere((f) => f.uri.pathSegments.last.startsWith('$treno.it.'));
    final key = '/files/stories/$treno/it/${opus.uri.pathSegments.last.split('.')[2]}.opus';
    server.objects[key] = opus.readAsBytesSync();
    final fileWhereAudioFolderGoes = File('${dir.path}/audio')..writeAsStringSync('');
    expect(await dbNarration(const StoryId(treno)), '');
    while (!server.hits.contains(key)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect((await dbStories().timeout(const Duration(seconds: 5))).length, 8);
    expect(await dbProgressSet(const StoryId(treno), const Progress(paragraph: 1, openedAt: 1)).timeout(const Duration(seconds: 5)), isTrue);

    fileWhereAudioFolderGoes.deleteSync();
    final ready = narrationReady.value;
    expect(await dbNarration(const StoryId(treno)), '');
    for (var i = 0; i < 300 && narrationReady.value == ready; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(File(await dbNarration(const StoryId(treno))).lengthSync(), opus.lengthSync());
  });

  test('at start, story files the index doesn\'t name are deleted (ARQ-23)', () async {
    await dbSync();
    final stray = File('${dir.path}/stories/$treno/it/${'0' * 64}.tilla')..writeAsStringSync('left by a crash');
    final tmp = File('${dir.path}/tmp/half.tilla.gz')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('half');
    await openTestDbs(api: server.api, files: server.files, fixture: false, dir: dir);
    expect(stray.existsSync(), isFalse);
    expect(tmp.existsSync(), isFalse);
    expect(filesOn(dir), published(server));
    expect((await dbStories()).length, 8);
  });
}

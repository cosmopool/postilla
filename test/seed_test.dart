// The seed (OFF-10, OFF-11, ARQ-14, ARQ-25): first launch applies the stories, narrations, lists
// and cursor the build ships, through the sync's apply; a later, newer seed goes in like a feed
// page; an older one changes nothing.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/main.dart';
import 'package:sqlite3/sqlite3.dart';

import 'content.dart';
import 'fake_server.dart';

const seedDir = 'assets/seed/prod';
const treno = 'd0159518-99cc-46f0-bef2-b5b6f6f9a76d';

Map<String, dynamic> seed() => jsonDecode(File('$seedDir/seed.json').readAsStringSync()) as Map<String, dynamic>;

Map<String, Uint8List> files() => {
      for (final sub in ['lists', 'stories', 'audio'])
        for (final f in Directory('$seedDir/$sub').listSync().whereType<File>()) '$sub/${f.uri.pathSegments.last}': f.readAsBytesSync(),
    };

/// The seed cut at `cursor`: what an older build shipped.
String olderSeed(int cursor) {
  final s = seed();
  return jsonEncode({
    ...s,
    'cursor': cursor,
    'stories': [for (final r in (s['stories'] as List).cast<Map<String, dynamic>>()) if (r['cursor'] as int <= cursor) r],
  });
}

Set<String> filesUnder(Directory dir, String sub) {
  final root = Directory('${dir.path}/$sub');
  if (!root.existsSync()) return {};
  return {for (final f in root.listSync(recursive: true).whereType<File>()) f.path.substring(root.path.length + 1)};
}

void main() {
  late Directory dir;
  setUp(() async => dir = await openTestDbs(fixture: false));

  test('first launch: every story, narration and list of the seed, at its cursor, none of them "new"', () async {
    expect(await dbApplySeed(jsonEncode(seed()), files()), isTrue);
    final stories = await dbStories();
    expect(stories.length, 8);
    expect(stories.every((s) => s.targetFile && s.nativeFile && s.hasNative), isTrue);
    expect(stories.any((s) => s.arrived), isFalse);
    final st = await dbIndexState();
    expect((st.cursor, st.newCount, st.unknownFormat), (seed()['cursor'], 0, false));
    expect((await dbLists()).tags.length, 15);
    for (final s in stories) {
      expect(await dbParagraphs(s.id), isNotEmpty, reason: s.title);
    }
    // Every .tilla and every narration under ARQ-23's names.
    final recs = (seed()['stories'] as List).cast<Map<String, dynamic>>();
    expect(filesUnder(dir, 'stories'), {for (final r in recs) '${r['id']}/${r['lang']}/${r['sha256']}.tilla'});
    expect(filesUnder(dir, 'audio'), {
      for (final r in recs)
        if ((r['opus_sha256'] as String).isNotEmpty) '${r['id']}/${r['lang']}/${r['opus_sha256']}.opus',
    });
  });

  test('the same seed again, or an older one, changes nothing (an app update never goes back)', () async {
    await dbApplySeed(jsonEncode(seed()), files());
    final before = (await dbStories()).map((s) => s.title).toList();
    expect(await dbApplySeed(jsonEncode(seed()), files()), isTrue);
    expect(await dbApplySeed(olderSeed(6), files()), isTrue);
    expect((await dbStories()).map((s) => s.title).toList(), before);
    expect((await dbIndexState()).cursor, seed()['cursor']);
  });

  test('a newer seed after an app update goes in like a feed page: only the records above the cursor, which stays for the sync', () async {
    await dbApplySeed(olderSeed(10), files());
    expect((await dbStories()).length, 5);
    expect((await dbIndexState()).cursor, 10);
    await dbApplySeed(jsonEncode(seed()), files());
    expect((await dbStories()).length, 8);
    expect((await dbIndexState()).cursor, 10);
    expect((await dbStories()).any((s) => s.arrived), isFalse);
  });

  test("after an app update, the next sync still brings the removals the newer seed doesn't carry (OFF-25)", () async {
    final server = await FakeServer.start();
    addTearDown(server.close);
    await openTestDbs(api: server.api, files: server.files, fixture: false, dir: dir);
    await dbApplySeed(olderSeed(10), files());
    expect((await dbStories()).any((s) => s.id.v == treno), isTrue);
    server.feed.addAll([FakeServer.record(treno, 'it', 2, '', 17), FakeServer.record(treno, 'pt-BR', 2, '', 18)]);
    final s = seed();
    final withoutTreno = jsonEncode({
      ...s,
      'cursor': 18,
      'stories': [for (final r in (s['stories'] as List).cast<Map<String, dynamic>>()) if (r['id'] != treno) r],
    });
    await dbApplySeed(withoutTreno, files());
    await dbSync();
    expect((await dbStories()).length, 7);
    expect((await dbStories()).any((s) => s.id.v == treno), isFalse);
    expect((await dbIndexState()).cursor, 18);
  });

  test('a language switch cold-started before its resync still syncs from the start (AJU-08)', () async {
    final server = await FakeServer.start();
    addTearDown(server.close);
    await openTestDbs(api: server.api, files: server.files, fixture: false, dir: dir);
    await dbApplySeed(jsonEncode(seed()), files());
    await dbSetLanguages(const LangId('it'), const LangId('en'));
    await openTestDbs(api: server.api, files: server.files, fixture: false, dir: dir);
    if ((await dbIndexState()).cursor < (seed()['cursor'] as int)) await dbApplySeed(jsonEncode(seed()), files());
    await dbSync();
    expect(server.sinces, [0]);
    final st = await dbIndexState();
    expect((st.native.v, st.resync), ('en', false));
  });

  test("a narration that isn't its sha256 isn't installed; its story still is", () async {
    final f = files();
    final key = f.keys.firstWhere((k) => k.startsWith('audio/'));
    f[key] = Uint8List.fromList([...f[key]!.sublist(1), 0]);
    expect(await dbApplySeed(jsonEncode(seed()), f), isFalse);
    expect((await dbStories()).length, 8);
    expect(filesUnder(dir, 'audio').length, f.keys.where((k) => k.startsWith('audio/')).length - 1);
  });

  test("a narration the seed couldn't write is written from the seed at the next launch (OFF-10, OFF-21)", () async {
    final key = files().keys.firstWhere((k) => k.startsWith('audio/'));
    final [id, lang, sha, _] = key.substring('audio/'.length).split('.');
    final path = '${dir.path}/audio/$id/$lang/$sha.opus';
    Directory(path).createSync(recursive: true);
    expect(await dbApplySeed(jsonEncode(seed()), files()), isFalse);

    Directory(path).deleteSync();
    await openTestDbs(fixture: false, dir: dir);
    if ((await dbIndexState()).cursor < (seed()['cursor'] as int)) await dbApplySeed(jsonEncode(seed()), files());
    expect(File(path).readAsBytesSync(), files()[key]);
    expect((await dbIndexState()).cursor, seed()['cursor']);
  });

  test('databases that can\'t be opened end startup with a failure, not a wait (OFF-12)', () async {
    final run = Directory.systemTemp.createTempSync('postilla-run');
    Directory('${run.path}/user.db').createSync();
    final opened = await dbOpen(
      userPath: '${run.path}/user.db',
      dictPath: '${run.path}/dict.db',
      dictSha: '',
      indexPath: '${run.path}/stories-index.db',
      filesPath: run.path,
      apiUrl: 'http://127.0.0.1:9/api',
      filesUrl: 'http://127.0.0.1:9/files',
    ).timeout(const Duration(seconds: 5));
    expect(opened, isFalse);
    expect(await dbStories().timeout(const Duration(seconds: 5)), isEmpty);
  });

  testWidgets('databases that can\'t be opened end startup on a screen of their own, with "Tentar de novo" (OFF-12)', (t) async {
    final support = Directory.systemTemp.createTempSync('postilla-boot');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    m.setMockMethodCallHandler(paths, (_) async => support.path);
    m.setMockMessageHandler('flutter/assets', (key) async {
      final f = File(utf8.decode(key!.buffer.asUint8List()));
      return f.existsSync() ? ByteData.sublistView(f.readAsBytesSync()) : null;
    });
    addTearDown(() {
      m.setMockMethodCallHandler(paths, null);
      m.setMockMessageHandler('flutter/assets', null);
    });
    Directory('${support.path}/dict').createSync();
    sqlite3.open('${support.path}/dict/${'a' * 64}.db')
      ..execute('CREATE TABLE meta (key TEXT, value TEXT)')
      ..execute("INSERT INTO meta VALUES ('version', '99.0.0')")
      ..close();
    Directory('${support.path}/user.db').createSync();

    await t.pumpWidget(const PostillaApp());
    for (var i = 0; i < 200 && find.text('Tentar de novo').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 25)));
      await t.pump();
    }
    expect(find.text('Não foi possível abrir os dados do app'), findsOneWidget);
    expect(find.text('Se faltar espaço no aparelho, libere um pouco e toque em Tentar de novo.'), findsOneWidget);
    expect(find.text('Não foi possível preparar o dicionário.'), findsNothing);
    expect(find.text('Tentar de novo'), findsOneWidget);
  });

  test('a restart keeps what the seed installed: the sweep deletes only files the index does not name', () async {
    await dbApplySeed(jsonEncode(seed()), files());
    final stories = filesUnder(dir, 'stories'), audio = filesUnder(dir, 'audio');
    File('${dir.path}/audio/stray/it/${'0' * 64}.opus')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('left by a crash');
    await openTestDbs(fixture: false, dir: dir);
    expect(filesUnder(dir, 'stories'), stories);
    expect(filesUnder(dir, 'audio'), audio);
  });
}

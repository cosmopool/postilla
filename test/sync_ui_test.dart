// Sync as the learner sees it (OFF-20, OFF-23, OFF-24, BIB-12, BIB-13): the Library syncs
// whenever it becomes visible, cards appear as stories apply, and the status line speaks.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/library/card.dart';
import 'package:postilla/main.dart';
import 'package:postilla/reader/paragraph.dart';
import 'package:postilla/reader/reader.dart';
import 'package:postilla/settings/settings.dart';

import 'content.dart';
import 'fake_server.dart';

const treno = 'd0159518-99cc-46f0-bef2-b5b6f6f9a76d';

/// Waits until the fake server has been quiet for a while (the sync finished), pumping frames.
Future<void> settleSync(WidgetTester t, FakeServer s) async {
  var quiet = 0, seen = -1;
  for (var i = 0; i < 200 && quiet < 5; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await t.pump(const Duration(milliseconds: 30));
    quiet = s.hits.length == seen ? quiet + 1 : 0;
    seen = s.hits.length;
  }
  await settle(t);
}

void main() {
  late FakeServer server;
  setUp(() async {
    server = await FakeServer.start();
    await openTestDbs(api: server.api, files: server.files, fixture: false);
    await loadSettings();
  });
  tearDown(() => server.close());

  testWidgets('a first visit syncs: the cards and the new-stories count arrive', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settleSync(t, server);
    expect(server.sinces, [0]);
    expect((await t.runAsync(dbStories))!.length, 8);
    expect(find.byType(StoryCard), findsWidgets); // the list builds only what's on screen
    expect(find.textContaining('8 histórias novas'), findsOneWidget);
    expect(find.text('Chegou agora'), findsWidgets);
  });

  testWidgets('coming back to the Library syncs again; leaving zeroes the count (BIB-13)', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settleSync(t, server);
    await t.tap(find.text('Dicionário'));
    await settle(t);
    await t.tap(find.text('Biblioteca'));
    await settleSync(t, server);
    expect(server.sinces, [0, 16], reason: server.hits.where((h) => !h.startsWith('/files')).join(' '));
    expect(find.textContaining('histórias novas'), findsNothing);
    expect(find.textContaining('8 histórias'), findsOneWidget);
  });

  testWidgets('back from the Reader, the Library syncs again (OFF-20)', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settleSync(t, server);
    await t.dragUntilVisible(find.text('Il treno per Bologna'), find.byType(CustomScrollView).first, const Offset(0, -200));
    await t.tap(find.text('Il treno per Bologna'));
    await settleSync(t, server);
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(server.sinces, [0], reason: 'opening a story does not sync');
    await t.binding.handlePopRoute();
    await settleSync(t, server);
    expect(find.byType(ReaderPage), findsNothing);
    expect(server.sinces, [0, 16]);
  });

  testWidgets('Ajustes › Sobre, already open, follows a sync: the story count and the cursor (AJU-04, OFF-13)', (t) async {
    t.view.physicalSize = const Size(402 * 3, 1400 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    addTearDown(() => currentTab.value = AppTab.library);
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settleSync(t, server);
    await t.tap(find.text('Ajustes').last);
    await settle(t);
    expect(find.text('8 no aparelho'), findsOneWidget);
    expect(find.text('Sincronização 16'), findsOneWidget);

    server.feed.addAll([FakeServer.record(treno, 'it', 2, '', 17), FakeServer.record(treno, 'pt-BR', 2, '', 18)]);
    await t.runAsync(dbSync);
    await settleSync(t, server);
    expect(find.text('7 no aparelho'), findsOneWidget);
    expect(find.text('Sincronização 18'), findsOneWidget);
  });

  testWidgets('a sync that ends under the Reader builds neither the Library nor Ajustes again; each shows it back on screen (OFF-23, AJU-04)', (t) async {
    t.view.physicalSize = const Size(402 * 3, 1400 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    addTearDown(() => currentTab.value = AppTab.library);
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settleSync(t, server);
    await t.dragUntilVisible(find.text('Il treno per Bologna'), find.byType(CustomScrollView).first, const Offset(0, -200));
    await t.tap(find.text('Il treno per Bologna'));
    await settleSync(t, server);
    expect(find.byType(ReaderPage), findsOneWidget);
    Map<Element, Widget> covered() => {
          for (final f in [find.byType(StoryCard, skipOffstage: false), find.textContaining(RegExp(r'^\d+ no aparelho$'), skipOffstage: false)])
            for (final e in f.evaluate()) e: e.widget,
        };
    final before = covered();
    expect(before.values.whereType<Text>(), isNotEmpty, reason: 'Ajustes is built in its tab, showing the count');

    const other = '1a28d377-a67c-4447-bbb5-1aa13498d13d';
    server.feed.addAll([FakeServer.record(other, 'it', 2, '', 17), FakeServer.record(other, 'pt-BR', 2, '', 18)]);
    await t.runAsync(dbSync);
    await settleSync(t, server);
    for (final MapEntry(key: e, value: w) in before.entries) {
      expect(e.mounted && identical(e.widget, w), isTrue, reason: '${w.runtimeType} under the Reader was built again');
    }

    await t.binding.handlePopRoute();
    await settleSync(t, server);
    expect(find.textContaining('7 histórias', skipOffstage: false), findsOneWidget);
    await t.tap(find.text('Ajustes').last);
    await settle(t);
    expect(find.text('7 no aparelho'), findsOneWidget);
    expect(find.text('Sincronização 18'), findsOneWidget);
  });

  testWidgets('back in the foreground on the Library: a republished story changes its card live (OFF-23)', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settleSync(t, server);
    final key = '/files/stories/$treno/it/';
    final old = server.hits.firstWhere((h) => h.startsWith(key));
    final tilla = Uint8List.fromList(gzip.decode(FakeServer.fixture(old)));
    tilla[38 + 4 + 3] = 'T'.codeUnitAt(0); // "Il treno" → "Il Treno"
    final sha = sha256.convert(tilla).toString();
    server.answer['$key$sha.tilla.gz'] = () => FakeServer.ok(gzip.encode(tilla));
    server.feed.add(FakeServer.record(treno, 'it', 1, sha, 17));

    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(t);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await settleSync(t, server);
    expect(server.sinces.last, 16);
    await t.dragUntilVisible(find.text('Il Treno per Bologna'), find.byType(CustomScrollView).first, const Offset(0, -200));
    expect(find.text('Il Treno per Bologna'), findsOneWidget);
    expect(find.text('Il treno per Bologna'), findsNothing);
  });

  testWidgets('after a language switch, a story waits for its files and opens by itself (BIB-12)', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settleSync(t, server);
    // Switch the translations to English and hold the feed, so the sync is still running.
    await t.runAsync(() => dbSetLanguages(const LangId('it'), const LangId('en')));
    final held = Completer<void>();
    server.answer['/api/stories'] = () async {
      await held.future;
      return FakeServer.ok(FakeServer.feedBody(server.feed.where((r) => FakeServer.langOf(r) == 'it')));
    };
    await t.tap(find.text('Dicionário'));
    await settle(t);
    await t.tap(find.text('Biblioteca'));
    await settleSync(t, server);

    await t.dragUntilVisible(find.text('Il treno per Bologna'), find.byType(CustomScrollView).first, const Offset(0, -200));
    await t.tap(find.text('Il treno per Bologna'));
    await settle(t);
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(find.text('O português ainda está chegando'), findsOneWidget);
    expect(find.byType(ParagraphText), findsNothing);

    // The sync ends: no English translation exists, so the story opens in Italian alone.
    held.complete();
    await settleSync(t, server);
    expect(find.text('O português ainda está chegando'), findsNothing);
    expect(find.byType(ParagraphText), findsWidgets);
    expect((await t.runAsync(dbIndexState))!.resync, isFalse);
  });

  testWidgets('a language switch made while a sync runs is synced by it, and the wait ends by itself (AJU-08, BIB-12)', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settleSync(t, server);
    final held = Completer<void>();
    server.answer['/api/stories'] = () async {
      await held.future;
      server.answer.remove('/api/stories');
      return FakeServer.ok(FakeServer.feedBody(const []));
    };
    await t.tap(find.text('Dicionário'));
    await settle(t);
    await t.tap(find.text('Biblioteca'));
    await settleSync(t, server);

    await t.tap(find.text('Dicionário'));
    await settle(t);
    await t.runAsync(() => dbSetLanguages(const LangId('it'), const LangId('en')));
    await t.tap(find.text('Biblioteca'));
    await settleSync(t, server);
    await t.dragUntilVisible(find.text('Il treno per Bologna'), find.byType(CustomScrollView).first, const Offset(0, -200));
    await t.tap(find.text('Il treno per Bologna'));
    await settle(t);
    expect(find.text('O português ainda está chegando'), findsOneWidget);

    held.complete();
    await settleSync(t, server);
    expect(find.text('O português ainda está chegando'), findsNothing);
    expect(find.byType(ParagraphText), findsWidgets);
    expect((await t.runAsync(dbIndexState))!.resync, isFalse);
    expect(server.sinces, [0, 0]);
  });
}

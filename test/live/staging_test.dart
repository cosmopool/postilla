// End-to-end against the real staging backend and bucket: the sync a `dev` install runs.
// Needs the network, so it only runs on demand:
//
//   flutter test --run-skipped -t live test/live/
@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';

import '../content.dart';

const api = 'https://staging-api.postilla.kaiodelphino.com';
const files = 'https://staging-content.postilla.kaiodelphino.com';

void main() {
  test('a fresh install syncs every story staging publishes, and reads each one', () async {
    final dir = await openTestDbs(api: api, files: files, fixture: false);
    expect(await dbSync(), isTrue);

    final st = await dbIndexState();
    final stories = await dbStories();
    expect(st.cursor, greaterThanOrEqualTo(16));
    expect(stories.length, greaterThanOrEqualTo(8));
    expect((st.unknownFormat, st.newCount), (false, stories.length));
    for (final s in stories) {
      final paras = await dbParagraphs(s.id);
      expect(paras, isNotEmpty, reason: s.title);
      if (s.hasNative) expect(paras.every((p) => p.ptSents.length == p.itSents.length), isTrue, reason: s.title);
    }
    final l = await dbLists();
    expect(l.tags.length, greaterThanOrEqualTo(15));
    expect(l.languages.map((x) => x.id.v), containsAll(['it', 'pt-BR']));
    final onDisk = Directory('${dir.path}/stories').listSync(recursive: true).whereType<File>().length;
    expect(onDisk, greaterThanOrEqualTo(16));

    // A second sync finds nothing new.
    expect(await dbSync(), isFalse);
    expect((await dbIndexState()).cursor, st.cursor);
  });

  test('a dev install starts from the fixture and syncs on from staging\'s cursor', () async {
    await openTestDbs(api: api, files: files);
    final before = (await dbStories()).length;
    await dbSync();
    final st = await dbIndexState();
    expect(st.cursor, greaterThanOrEqualTo(16));
    expect(st.unknownFormat, isFalse);
    // Anything staging published after the fixture arrives; nothing that was there leaves.
    expect((await dbStories()).length, greaterThanOrEqualTo(before));
    expect(await dbParagraphs(const StoryId('d0159518-99cc-46f0-bef2-b5b6f6f9a76d')), isNotEmpty);
  });
}

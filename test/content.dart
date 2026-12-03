// Real data for the tests (ARQ-93): the production seed as `make fetch` writes it into
// assets/seed/prod/ (its dictionary inflated once per run into a temporary folder, its stories,
// narrations and lists applied the way first launch applies them), and, for the UI tests whose
// cases the real catalogue lacks, the invented catalogue in test/fixtures/ on top of it.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';

const _seed = 'assets/seed/prod';

Map<String, dynamic> _seedJson() => jsonDecode(File('$_seed/seed.json').readAsStringSync()) as Map<String, dynamic>;

String _dictSha() => (_seedJson()['dict'] as Map<String, dynamic>)['gz_sha256'] as String;

/// The seed's dictionary, inflated once per run (test files run in parallel: each writes under
/// a unique name and renames into place, so none opens a half-written file).
String _dict(Directory cache) {
  final target = '${cache.path}/dict-${_dictSha()}.db';
  if (!File(target).existsSync()) {
    final part = File('$target.$pid.part')..writeAsBytesSync(gzip.decode(File('$_seed/dict.db.gz').readAsBytesSync()));
    part.renameSync(target);
  }
  return target;
}

/// The seed's files by the names dbApplySeed takes.
Map<String, Uint8List> _seedFiles() => {
      for (final sub in ['lists', 'stories', 'audio'])
        for (final f in Directory('$_seed/$sub').listSync().whereType<File>()) '$sub/${f.uri.pathSegments.last}': f.readAsBytesSync(),
    };

/// Applies the production seed to the open databases, as first launch does (OFF-11, ARQ-25).
Future<bool> applyTestSeed() => dbApplySeed(File('$_seed/seed.json').readAsStringSync(), _seedFiles());

/// Opens the database isolate with a fresh `user` and story index in `dir` (a new temporary
/// folder by default; pass the returned one to reopen the same databases), on the production
/// seed's dictionary. With `fixture`, the seed is applied (its 8 stories, files, narrations and
/// lists, at its cursor), then the invented catalogue is added (test/fixtures/index_fixture.json).
/// The backend and the bucket are `api` and `files` (a FakeServer's); by default nothing listens
/// there.
Future<Directory> openTestDbs({
  String api = 'http://127.0.0.1:9/api',
  String files = 'http://127.0.0.1:9/files',
  bool fixture = true,
  Directory? dir,
  Duration timeout = const Duration(seconds: 15),
}) async {
  final cache = Directory('${Directory.systemTemp.path}/postilla-test-content')..createSync(recursive: true);
  final run = dir ?? Directory.systemTemp.createTempSync('postilla-run');
  await dbOpen(
    userPath: '${run.path}/user.db',
    dictPath: _dict(cache),
    dictSha: _dictSha(),
    indexPath: '${run.path}/stories-index.db',
    filesPath: run.path,
    apiUrl: api,
    filesUrl: files,
    timeout: timeout,
  );
  if (!fixture) return run;
  await applyTestSeed();
  await dbLoadIndexFixture(File('test/fixtures/index_fixture.json').readAsStringSync());
  return run;
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(_dbCaughtUp);
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}

Future<void> _dbCaughtUp() async {
  await Future<void>.delayed(const Duration(milliseconds: 20));
  await dbIndexState();
}

// Real data for the tests (ARQ-93): the dictionary package from assets/content/, inflated once
// per run into a temporary folder, and the debug fixture with its real stories' files
// (assets/dev/), loaded the way the `dev` flavor loads them.
import 'dart:convert';
import 'dart:io';

import 'package:postilla/db/db.dart';

// The file name carries the version from lock.json, so a new package never reuses a stale cache.
String _inflate(String name, Directory dir) {
  final lock = jsonDecode(File('assets/content/lock.json').readAsStringSync()) as Map<String, dynamic>;
  final target = '${dir.path}/$name-${(lock[name] as Map<String, dynamic>)['version']}.db';
  if (!File(target).existsSync()) {
    // Test files run in parallel: write under a unique name and rename into place,
    // so no run ever opens a half-written file.
    final part = File('$target.$pid.part')..writeAsBytesSync(gzip.decode(File('assets/content/$name.db.gz').readAsBytesSync()));
    part.renameSync(target);
  }
  return target;
}

/// Opens the database isolate with the production dictionary, a fresh `user` and a fresh
/// story index, in `dir` (a new temporary folder by default; pass the returned one to reopen
/// the same databases). With `fixture`, the index is filled from the debug fixture
/// (assets/dev/) and its real stories' files are installed beside it. The backend and the
/// bucket are `api` and `files` (a FakeServer's); by default nothing listens there.
Future<Directory> openTestDbs({
  String api = 'http://127.0.0.1:9/api',
  String files = 'http://127.0.0.1:9/files',
  bool fixture = true,
  Directory? dir,
}) async {
  final cache = Directory('${Directory.systemTemp.path}/postilla-test-content')..createSync(recursive: true);
  final run = dir ?? Directory.systemTemp.createTempSync('postilla-run');
  await dbOpen(
    userPath: '${run.path}/user.db',
    dictPath: _inflate('dict', cache),
    dictSha: ((jsonDecode(File('assets/content/lock.json').readAsStringSync()) as Map<String, dynamic>)['dict'] as Map<String, dynamic>)['gz_sha256'] as String,
    indexPath: '${run.path}/stories-index.db',
    filesPath: run.path,
    apiUrl: api,
    filesUrl: files,
  );
  if (!fixture) return run;
  final json = File('assets/dev/index_fixture.json').readAsStringSync();
  await dbLoadIndexFixture(json, files: {
    for (final f in ((jsonDecode(json) as Map<String, dynamic>)['files'] as List).cast<String>())
      f: File('assets/dev/stories/$f').readAsBytesSync(),
  });
  return run;
}

// Real data for the tests (ARQ-93): the dictionary package from assets/content/, inflated once
// per run into a temporary folder, and the story files staging publishes (test/fixtures/).
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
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

/// Puts every `.tilla` staging publishes where the app keeps story files (ARQ-23), and
/// returns each one's sha256 by (story id, lang).
Map<(String, String), String> _installStories(Directory files) {
  final shas = <(String, String), String>{};
  for (final f in Directory('test/fixtures/staging/files/stories').listSync(recursive: true).whereType<File>()) {
    final [id, lang, name] = f.uri.pathSegments.sublist(f.uri.pathSegments.length - 3);
    final tilla = gzip.decode(f.readAsBytesSync());
    final sha = sha256.convert(tilla).toString();
    assert(name == '$sha.tilla.gz');
    File('${files.path}/stories/$id/$lang/$sha.tilla')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(tilla);
    shas[(id, lang)] = sha;
  }
  return shas;
}

/// Opens the database isolate with the production dictionary, a fresh `user` and a fresh
/// story index, in `dir` (a new temporary folder by default; pass the returned one to reopen
/// the same databases). With `fixture`, the index is filled from the debug fixture
/// (assets/dev/), whose real stories point at the files staging publishes, installed beside
/// the index. The backend and the bucket are `api` and `files` (a FakeServer's); by default
/// nothing listens there.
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
    indexPath: '${run.path}/stories-index.db',
    filesPath: run.path,
    apiUrl: api,
    filesUrl: files,
  );
  if (!fixture) return run;
  final shas = _installStories(run);
  final json = jsonDecode(File('assets/dev/index_fixture.json').readAsStringSync()) as Map<String, dynamic>;
  for (final s in json['stories'] as List) {
    final story = s as Map<String, dynamic>;
    for (final t in story['translations'] as List) {
      final tr = t as Map<String, dynamic>;
      tr['sha256'] = shas[(story['id'], tr['lang'])] ?? tr['sha256'];
    }
  }
  await dbLoadIndexFixture(jsonEncode(json));
  return run;
}

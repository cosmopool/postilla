// Bancos reais para os testes (ARQ-93): os pacotes de assets/content/,
// descompactados uma vez por execução numa pasta temporária.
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

/// Opens the database isolate with the production content, a fresh `user` and
/// a fresh story index filled from the debug fixture (assets/dev/).
Future<void> openTestDbs() async {
  final cache = Directory('${Directory.systemTemp.path}/postilla-test-content')..createSync(recursive: true);
  final run = Directory.systemTemp.createTempSync('postilla-run');
  await dbOpen(
    userPath: '${run.path}/user.db',
    dictPath: _inflate('dict', cache),
    storiesPath: _inflate('stories', cache),
    indexPath: '${run.path}/stories-index.db',
  );
  await dbLoadIndexFixture(File('assets/dev/index_fixture.json').readAsStringSync());
}

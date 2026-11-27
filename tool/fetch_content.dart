// Downloads each flavor's seed exactly as `content.lock` pins it (ARQ-14) into
// assets/seed/<flavor>/, checking every file: dict.db.gz by sha256 and size, each .tilla.gz by the
// sha256 of the .tilla, each .opus by sha256 and size. Copies the list bodies from seed/<flavor>/,
// and writes seed.json, what the app reads at first launch (ARQ-25). The dictionary is cached in
// content/ by its sha256, so a lock that keeps it downloads it once. Runs before `flutter build`
// and `flutter test`:
//
//   dart run tool/fetch_content.dart        (or: make fetch)
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

Future<Uint8List> get(HttpClient http, String url) async {
  final res = await (await http.getUrl(Uri.parse(url))).close();
  final body = await res.fold(BytesBuilder(copy: false), (b, d) => b..add(d));
  if (res.statusCode != 200) throw HttpException('${res.statusCode}', uri: Uri.parse(url));
  return body.takeBytes();
}

/// The pinned `dict.db.gz`, from the cache or the bucket, checked by size and sha256.
Future<File> dict(HttpClient http, String bucket, String sha, int size) async {
  final cached = File('content/dict-$sha.db.gz');
  if (cached.existsSync() && cached.lengthSync() == size && sha256.convert(cached.readAsBytesSync()).toString() == sha) return cached;
  final gz = await get(http, '$bucket/dict/$sha.db.gz');
  if (gz.length != size || sha256.convert(gz).toString() != sha) throw StateError('dict/$sha.db.gz: size or sha256 mismatch');
  cached
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(gz);
  return cached;
}

/// The unpacked database's `meta.version`, sha256 and size: what the app checks at first launch.
(String, String, int) unpacked(File gz) {
  final db = File('${gz.path}.unpacked')..writeAsBytesSync(gzip.decode(gz.readAsBytesSync()));
  final bytes = db.readAsBytesSync();
  final d = sqlite3.open(db.path, mode: OpenMode.readOnly);
  final rs = d.select("SELECT value FROM meta WHERE key = 'version'");
  d.close();
  db.deleteSync();
  return (rs.first['value'] as String, sha256.convert(bytes).toString(), bytes.length);
}

Future<void> main() async {
  final lock = jsonDecode(File('content.lock').readAsStringSync()) as Map<String, dynamic>;
  final http = HttpClient()..userAgent = 'postilla-fetch';
  try {
    for (final MapEntry(key: flavor, value: s as Map<String, dynamic>) in lock.entries) {
      final bucket = s['bucket'] as String;
      final out = Directory('assets/seed/$flavor');
      if (out.existsSync()) out.deleteSync(recursive: true);
      for (final sub in ['stories', 'audio', 'lists']) {
        Directory('${out.path}/$sub').createSync(recursive: true);
      }

      final d = s['dict'] as Map<String, dynamic>;
      final gz = await dict(http, bucket, d['gz_sha256'] as String, d['gz_size'] as int);
      gz.copySync('${out.path}/dict.db.gz');
      final (version, dbSha, dbSize) = unpacked(gz);

      final stories = <Map<String, Object>>[];
      for (final r in (s['stories'] as List).cast<Map<String, dynamic>>()) {
        final id = r['id'] as String, lang = r['lang'] as String, sha = r['sha256'] as String;
        final tgz = await get(http, '$bucket/stories/$id/$lang/$sha.tilla.gz');
        if (sha256.convert(gzip.decode(tgz)).toString() != sha) throw StateError('$id $lang: .tilla sha256 mismatch');
        File('${out.path}/stories/$id.$lang.$sha.tilla.gz').writeAsBytesSync(tgz);
        final opus = r['opus_sha256'] as String;
        if (opus.isNotEmpty) {
          final o = await get(http, '$bucket/stories/$id/$lang/$opus.opus');
          if (o.length != r['opus_size'] || sha256.convert(o).toString() != opus) throw StateError('$id $lang: .opus mismatch');
          File('${out.path}/audio/$id.$lang.$opus.opus').writeAsBytesSync(o);
        }
        stories.add({...r.cast<String, Object>()});
      }
      for (final list in ['languages', 'genres', 'tags', 'authors']) {
        File('seed/$flavor/$list').copySync('${out.path}/lists/$list');
      }
      File('${out.path}/seed.json').writeAsStringSync(jsonEncode({
        'cursor': s['cursor'],
        'dict': {'gz_sha256': d['gz_sha256'], 'gz_size': d['gz_size'], 'version': version, 'db_sha256': dbSha, 'db_size': dbSize},
        'stories': stories,
      }));
      stdout.writeln('$flavor: dict $version, ${stories.length} translations, cursor ${s['cursor']} → ${out.path}');
    }
  } finally {
    http.close();
  }
}

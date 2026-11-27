// The bundled seed (OFF-10, OFF-11, ARQ-25): on first launch the dictionary in
// `assets/seed/<flavor>/dict.db.gz` is decompressed into `<support>/content/`, checked by the
// sha256 of the `.gz` and of the `.db`; the file only gets its final name after being checked,
// so a `.db` that is present is always complete. The seed's stories go in through dbApplySeed.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'db.dart';

/// The seed this build ships (OFF-10, ARQ-14): `assets/seed/<flavor>/seed.json`, which
/// `tool/fetch_content.dart` writes from `content.lock`.
class Seed {
  const Seed(this.flavor, this.json, this.cursor, this.dictGzSha, this.dictVersion, this.dictDbSha, this.dictDbSize, this.files);
  final String flavor;
  final String json; // seed.json as it is, for dbApplySeed
  final int cursor;
  final String dictGzSha; // names the build in the bucket and in `state` (ARQ-24)
  final String dictVersion;
  final String dictDbSha;
  final int dictDbSize; // the space it takes unpacked (OFF-12)
  final List<String> files; // `lists/…`, `stories/…`, `audio/…`, as dbApplySeed names them

  String get dir => 'assets/seed/$flavor';
  String dictFileName() => 'dict-$dictGzSha.db';
}

/// What startup needs to know: where the dictionary is, or why it isn't.
class ContentState {
  const ContentState({this.dictPath = '', this.missingBytes = 0, this.failed = false});
  final String dictPath;
  final int missingBytes; // > 0: ran out of space (OFF-12)
  final bool failed;
  bool get ready => dictPath.isNotEmpty;
}

Future<Seed> loadSeed(AssetBundle bundle, String flavor) async {
  final json = await bundle.loadString('assets/seed/$flavor/seed.json');
  final m = jsonDecode(json) as Map<String, dynamic>;
  final d = m['dict'] as Map<String, dynamic>;
  return Seed(flavor, json, m['cursor'] as int, d['gz_sha256'] as String, d['version'] as String, d['db_sha256'] as String, d['db_size'] as int, [
    for (final l in ['languages', 'genres', 'tags', 'authors']) 'lists/$l',
    for (final r in (m['stories'] as List).cast<Map<String, dynamic>>()) ...[
      'stories/${r['id']}.${r['lang']}.${r['sha256']}.tilla.gz',
      if ((r['opus_sha256'] as String).isNotEmpty) 'audio/${r['id']}.${r['lang']}.${r['opus_sha256']}.opus',
    ],
  ]);
}

/// The seed's story, narration and list files, for dbApplySeed.
Future<Map<String, Uint8List>> seedFiles(AssetBundle bundle, Seed seed) async => {
      for (final f in seed.files) f: (await bundle.load('${seed.dir}/$f')).buffer.asUint8List(),
    };

/// Whether a build of `version` is newer than one of `than` (SemVer, numbers only).
bool newerVersion(String version, String than) {
  final a = [for (final x in version.split('.')) int.tryParse(x) ?? 0], b = [for (final x in than.split('.')) int.tryParse(x) ?? 0];
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// Unpacks the seed's `dict.db` into `dir` when it isn't there, checking the `.gz`'s sha256
/// first (ARQ-11) and the database's after, and deletes older builds. Runs off the UI isolate.
Future<ContentState> prepareContent(AssetBundle bundle, Directory dir, Seed seed) async {
  dir.createSync(recursive: true);
  final target = '${dir.path}/${seed.dictFileName()}';
  if (!File(target).existsSync()) {
    final gz = await bundle.load('${seed.dir}/dict.db.gz');
    final bytes = TransferableTypedData.fromList([gz.buffer.asUint8List(gz.offsetInBytes, gz.lengthInBytes)]);
    final result = await Isolate.run(() => _inflate(bytes, target, seed.dictGzSha, seed.dictDbSha));
    if (result == _Inflate.noSpace) return ContentState(missingBytes: seed.dictDbSize);
    if (result == _Inflate.failed) return const ContentState(failed: true);
  }
  // Earlier builds go right away (ARQ-24).
  for (final f in dir.listSync().whereType<File>()) {
    if (f.path == target) continue;
    try {
      f.deleteSync();
    } catch (e) {
      appLog('content: failed to delete ${f.path}: $e');
    }
  }
  return ContentState(dictPath: target);
}

enum _Inflate { ok, noSpace, failed }

_Inflate _inflate(TransferableTypedData gz, String target, String gzSha, String sha) {
  final part = File('$target.part');
  try {
    final input = gz.materialize().asUint8List();
    if (sha256.convert(input).toString() != gzSha) {
      appLog('content: sha256 mismatch for the bundled $target.gz');
      return _Inflate.failed;
    }
    final out = part.openSync(mode: FileMode.write);
    final digest = _DigestSink();
    final hash = sha256.startChunkedConversion(digest);
    final sink = _FileSink(out, hash);
    final conv = gzip.decoder.startChunkedConversion(sink);
    const chunk = 1 << 16;
    for (var i = 0; i < input.length; i += chunk) {
      conv.add(input.sublist(i, i + chunk > input.length ? input.length : i + chunk));
    }
    conv.close();
    out.closeSync();
    if (digest.value.toString() != sha) {
      appLog('content: sha256 mismatch for $target');
      part.deleteSync();
      return _Inflate.failed;
    }
    part.renameSync(target);
    return _Inflate.ok;
  } on FileSystemException catch (e) {
    appLog('content: $e');
    try {
      if (part.existsSync()) part.deleteSync();
    } catch (_) {}
    // ENOSPC: 28 on Linux/Android, 28 on Darwin.
    return e.osError?.errorCode == 28 ? _Inflate.noSpace : _Inflate.failed;
  } catch (e) {
    appLog('content: $e');
    return _Inflate.failed;
  }
}

class _FileSink implements Sink<List<int>> {
  _FileSink(this.file, this.hash);
  final RandomAccessFile file;
  final ByteConversionSink hash;
  @override
  void add(List<int> data) {
    file.writeFromSync(data);
    hash.add(data);
  }

  @override
  void close() => hash.close();
}

class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}

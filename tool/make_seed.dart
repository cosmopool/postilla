// Pins each flavor's seed (ARQ-14, OFF-10) from its live environment: `prod` from production,
// `dev` from staging. Writes `content.lock` (the feed cursor; every published record at or below
// it for `it` and `pt-BR`, with its `.tilla` sha256 and, for a narrated one, its `.opus`
// sha256 and size; `dict.db.gz`'s sha256 and size from `dict/latest`) and the four list bodies
// beside it in `seed/<flavor>/`. `make fetch` then downloads exactly those files.
//
//   dart run tool/make_seed.dart        (or: make seed)
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const environments = {
  'prod': ('https://api.postilla.kaiodelphino.com', 'https://content.postilla.kaiodelphino.com'),
  'dev': ('https://staging-api.postilla.kaiodelphino.com', 'https://staging-content.postilla.kaiodelphino.com'),
};

Future<Uint8List> get(HttpClient http, String url) async {
  final res = await (await http.getUrl(Uri.parse(url))).close();
  final body = await res.fold(BytesBuilder(copy: false), (b, d) => b..add(d));
  if (res.statusCode != 200) throw HttpException('${res.statusCode}', uri: Uri.parse(url));
  return body.takeBytes();
}

String hex(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

String uuid(List<int> b) {
  final h = hex(b);
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// A `.tilla`'s narration fields (backend docs/tilla.md, Header): opus sha256 (hex, '' when not
/// narrated) and size.
(String, int) narration(Uint8List t) {
  final bd = ByteData.sublistView(t);
  var p = 6 + 16 + 8 + 8;
  void str() => p += 4 + bd.getUint32(p);
  str(); // title
  str(); // subtitle
  p += 1; // level
  str(); // genre
  for (var n = bd.getUint16((p += 2) - 2); n > 0; n--) {
    str(); // tags
  }
  str(); // work
  p += 2; // part
  str(); // author
  p += 1; // adapted
  str(); // license
  p += 2 + 8; // words, band_words
  final audioMs = bd.getUint32(p);
  final opus = hex(t.sublist(p + 4, p + 36));
  final size = bd.getUint32(p + 36);
  return (audioMs == 0 ? '' : opus, size);
}

Future<void> main() async {
  final http = HttpClient()..userAgent = 'postilla-seed';
  final lock = <String, Object>{};
  try {
    for (final MapEntry(key: flavor, value: (api, bucket)) in environments.entries) {
      final dir = Directory('seed/$flavor')..createSync(recursive: true);
      for (final list in ['languages', 'genres', 'tags', 'authors']) {
        File('${dir.path}/$list').writeAsBytesSync(await get(http, '$api/$list'));
      }
      final feed = await get(http, '$api/stories?since=0&lang=it,pt-BR');
      final bd = ByteData.sublistView(feed);
      var cursor = 0;
      final stories = <Map<String, Object>>[];
      for (var r = 9; r + 61 <= feed.length; r += 61) {
        cursor = bd.getUint32(r + 57);
        if (feed[r + 24] != 1) continue; // removed: not in the seed
        final id = uuid(feed.sublist(r, r + 16));
        final lang = String.fromCharCodes(feed.sublist(r + 16, r + 24).where((c) => c != 0));
        final sha = hex(feed.sublist(r + 25, r + 57));
        final tilla = Uint8List.fromList(gzip.decode(await get(http, '$bucket/stories/$id/$lang/$sha.tilla.gz')));
        if (sha256.convert(tilla).toString() != sha) throw StateError('$id $lang: sha256 mismatch');
        final (opus, opusSize) = narration(tilla);
        stories.add({'id': id, 'lang': lang, 'sha256': sha, 'cursor': bd.getUint32(r + 57), 'opus_sha256': opus, 'opus_size': opusSize});
      }
      final latest = utf8.decode(await get(http, '$bucket/dict/latest')).trim().split(' ');
      lock[flavor] = {
        'api': api,
        'bucket': bucket,
        'cursor': cursor,
        'dict': {'gz_sha256': latest[0], 'gz_size': int.parse(latest[1])},
        'stories': stories,
      };
      stdout.writeln('$flavor: cursor $cursor, ${stories.length} translations, dict ${latest[0].substring(0, 12)}…');
    }
  } finally {
    http.close();
  }
  File('content.lock').writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(lock)}\n');
}

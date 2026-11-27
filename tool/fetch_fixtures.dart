// Saves what staging publishes into test/fixtures/staging/, the bytes the tests read and the
// fake server serves: the list bodies, the whole feed and every `.tilla.gz` it names. Paths
// mirror the server and the bucket, so a fixture is found by the URL the app would ask for.
// It also copies the backend's golden `.tilla` files (../postilla-backend/test/golden/, the bytes
// its writer must reproduce) into test/fixtures/golden/, so both repos test the same files.
// Run by hand after publishing to staging or changing the goldens, and commit the result:
//
//   dart run tool/fetch_fixtures.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const api = 'https://staging-api.postilla.kaiodelphino.com';
const files = 'https://staging-content.postilla.kaiodelphino.com';
const out = 'test/fixtures/staging';
const backendGolden = '../postilla-backend/test/golden';
const golden = 'test/fixtures/golden';

/// The backend's golden `.tilla` files, copied as they are.
void copyGolden() {
  final from = Directory(backendGolden);
  if (!from.existsSync()) {
    stderr.writeln('$backendGolden: missing; golden files not copied');
    return;
  }
  final to = Directory(golden)..createSync(recursive: true);
  for (final f in from.listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (!name.endsWith('.tilla')) continue;
    f.copySync('${to.path}/$name');
    stdout.writeln('golden/$name (${f.lengthSync()} bytes)');
  }
}

Future<Uint8List> get(HttpClient http, String url) async {
  final res = await (await http.getUrl(Uri.parse(url))).close();
  final body = await res.fold(BytesBuilder(copy: false), (b, d) => b..add(d));
  if (res.statusCode != 200) throw HttpException('${res.statusCode}', uri: Uri.parse(url));
  return body.takeBytes();
}

void save(String path, Uint8List bytes) {
  final f = File('$out/$path')..parent.createSync(recursive: true);
  f.writeAsBytesSync(bytes);
  stdout.writeln('$path (${bytes.length} bytes)');
}

Future<void> main() async {
  copyGolden();
  final http = HttpClient()..userAgent = 'postilla-fixtures';
  try {
    for (final list in ['languages', 'genres', 'tags', 'authors']) {
      save('api/$list', await get(http, '$api/$list'));
    }
    // FEED: magic(4) version(1) count(u32), then 61-byte records:
    // id(16) lang(8) change(1) sha256(32) cursor(u32).
    final feed = await get(http, '$api/stories?since=0&lang=it,pt-BR');
    save('api/stories', feed);
    final bd = ByteData.sublistView(feed);
    final count = bd.getUint32(5);
    for (var i = 0; i < count; i++) {
      final r = 9 + 61 * i;
      final hex = [for (final b in feed.sublist(r, r + 16)) b.toRadixString(16).padLeft(2, '0')].join();
      final id = '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
          '${hex.substring(16, 20)}-${hex.substring(20)}';
      final lang = String.fromCharCodes(feed.sublist(r + 16, r + 24).where((c) => c != 0));
      if (feed[r + 24] != 1) continue; // removed: no file
      final sha = [for (final b in feed.sublist(r + 25, r + 57)) b.toRadixString(16).padLeft(2, '0')].join();
      final key = 'stories/$id/$lang/$sha.tilla.gz';
      final gz = await get(http, '$files/$key');
      if (sha256.convert(gzip.decode(gz)).toString() != sha) throw StateError('$key: sha256 mismatch');
      save('files/$key', gz);
    }
  } finally {
    http.close();
  }
}

// A local stand-in for the backend and the bucket (ARQ-90): serves what staging publishes,
// from test/fixtures/staging/, on one loopback port. `api/<path>` answers `<api>/<path>`
// (query ignored) and `files/<key>` answers `<files>/<key>`. A test changes an answer with
// `answer[path]` and reads what was asked in `hits`.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

typedef Answer = ({int status, List<int> body, Map<String, String> headers});

class FakeServer {
  FakeServer._(this._server);
  final HttpServer _server;

  /// Overrides by request path (`/api/tags`, `/files/stories/…`): the answer, or null to drop
  /// the connection. A Future holds the answer back until it completes.
  final answer = <String, FutureOr<Answer?> Function()>{};

  /// Every request path, in order.
  final hits = <String>[];

  String get api => 'http://127.0.0.1:${_server.port}/api';
  String get files => 'http://127.0.0.1:${_server.port}/files';

  static Future<FakeServer> start() async {
    final s = FakeServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    s._server.listen(s._serve);
    return s;
  }

  Future<void> close() {
    for (final s in _stalled) {
      s.destroy();
    }
    return _server.close(force: true);
  }

  static Answer ok(List<int> body) => (status: 200, body: body, headers: const {});

  /// The fixture body for a request path, as staging served it.
  static Uint8List fixture(String path) => File('test/fixtures/staging$path').readAsBytesSync();

  /// The feed's records (61 bytes each). By default staging's; a test may add or replace them.
  /// `/api/stories` answers like the backend: the records above `since` in the asked languages.
  List<Uint8List> feed = [
    for (var b = fixture('/api/stories'), r = 9; r + 61 <= b.length; r += 61) Uint8List.sublistView(b, r, r + 61),
  ];

  /// Every `since` the feed was asked for, in order.
  final sinces = <int>[];

  /// Files served from memory by path (`/files/dict/<sha>.db.gz`), beside the fixtures.
  final objects = <String, List<int>>{};

  /// One-time cuts by path: the next answer sends this many bytes of its body, under a
  /// content-length for all of it, then drops the connection.
  final cut = <String, int>{};
  final stall = <String, int>{};
  final _stalled = <Socket>[];

  /// The `Range` header of every request that had one, by path.
  final ranges = <String, List<String>>{};

  static Uint8List feedBody(Iterable<Uint8List> records, {int version = 1}) {
    final list = records.toList();
    final b = BytesBuilder()
      ..add('FEED'.codeUnits)
      ..addByte(version)
      ..add([list.length >> 24 & 0xff, list.length >> 16 & 0xff, list.length >> 8 & 0xff, list.length & 0xff]);
    list.forEach(b.add);
    return b.toBytes();
  }

  /// One feed record: `id` as written, `lang`, `change` (1 published, 2 removed), `sha` in hex
  /// (all zero when empty), `cursor`.
  static Uint8List record(String id, String lang, int change, String sha, int cursor) {
    final hex = id.replaceAll('-', '');
    final sh = sha.isEmpty ? '0' * 64 : sha;
    return Uint8List.fromList([
      for (var i = 0; i < 32; i += 2) int.parse(hex.substring(i, i + 2), radix: 16),
      ...lang.codeUnits, ...List.filled(8 - lang.length, 0),
      change,
      for (var i = 0; i < 64; i += 2) int.parse(sh.substring(i, i + 2), radix: 16),
      cursor >> 24 & 0xff, cursor >> 16 & 0xff, cursor >> 8 & 0xff, cursor & 0xff,
    ]);
  }

  static int cursorOf(Uint8List record) => ByteData.sublistView(record).getUint32(57);
  static String langOf(Uint8List record) => String.fromCharCodes(record.sublist(16, 24).where((c) => c != 0));

  Future<void> _serve(HttpRequest req) async {
    final path = req.uri.path;
    hits.add(path);
    final override = answer[path];
    Answer? a;
    if (override != null) {
      a = await override();
    } else if (path == '/api/stories') {
      final since = int.parse(req.uri.queryParameters['since'] ?? '0');
      final langs = (req.uri.queryParameters['lang'] ?? '').split(',');
      sinces.add(since);
      a = ok(feedBody(feed.where((r) => cursorOf(r) > since && langs.contains(langOf(r)))));
    } else {
      final f = File('test/fixtures/staging$path');
      final body = objects[path] ?? (f.existsSync() ? f.readAsBytesSync() : null);
      a = body == null ? (status: 404, body: 'no such key\n'.codeUnits, headers: const <String, String>{}) : ok(body);
      // `Range: bytes=<from>-`, as R2 answers it: 206 with the rest.
      final range = req.headers.value('range');
      if (range != null) (ranges[path] ??= []).add(range);
      final from = range == null ? null : int.tryParse(RegExp(r'^bytes=(\d+)-$').firstMatch(range)?.group(1) ?? '');
      if (body != null && from != null && from < body.length) {
        a = (status: 206, body: body.sublist(from), headers: {'content-range': 'bytes $from-${body.length - 1}/${body.length}'});
      }
    }
    if (a == null) {
      (await req.response.detachSocket(writeHeaders: false)).destroy();
      return;
    }
    req.response.statusCode = a.status;
    a.headers.forEach(req.response.headers.set);
    final stalls = stall.containsKey(path);
    final n = cut.remove(path) ?? stall.remove(path);
    if (n != null && n < a.body.length) {
      req.response.contentLength = a.body.length;
      final socket = await req.response.detachSocket(); // writes the head, content-length for all of it
      socket.add(a.body.sublist(0, n));
      await socket.flush();
      stalls ? _stalled.add(socket) : socket.destroy();
      return;
    }
    req.response.add(a.body);
    await req.response.close();
  }
}

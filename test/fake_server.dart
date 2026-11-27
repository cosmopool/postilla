// A local stand-in for the backend and the bucket (ARQ-90): serves what staging publishes,
// from test/fixtures/staging/, on one loopback port. `api/<path>` answers `<api>/<path>`
// (query ignored) and `files/<key>` answers `<files>/<key>`. A test changes an answer with
// `answer[path]` and reads what was asked in `hits`.
import 'dart:io';
import 'dart:typed_data';

typedef Answer = ({int status, List<int> body, Map<String, String> headers});

class FakeServer {
  FakeServer._(this._server);
  final HttpServer _server;

  /// Overrides by request path (`/api/tags`, `/files/stories/…`): the answer, or null to drop
  /// the connection.
  final answer = <String, Answer? Function()>{};

  /// Every request path, in order.
  final hits = <String>[];

  String get api => 'http://127.0.0.1:${_server.port}/api';
  String get files => 'http://127.0.0.1:${_server.port}/files';

  static Future<FakeServer> start() async {
    final s = FakeServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    s._server.listen(s._serve);
    return s;
  }

  Future<void> close() => _server.close(force: true);

  static Answer ok(List<int> body) => (status: 200, body: body, headers: const {});

  /// The fixture body for a request path, as staging served it.
  static Uint8List fixture(String path) => File('test/fixtures/staging$path').readAsBytesSync();

  Future<void> _serve(HttpRequest req) async {
    final path = req.uri.path;
    hits.add(path);
    final override = answer[path];
    Answer? a;
    if (override != null) {
      a = override();
    } else {
      final f = File('test/fixtures/staging$path');
      a = f.existsSync() ? ok(f.readAsBytesSync()) : (status: 404, body: 'no such key\n'.codeUnits, headers: const {});
    }
    if (a == null) {
      (await req.response.detachSocket(writeHeaders: false)).destroy();
      return;
    }
    req.response.statusCode = a.status;
    a.headers.forEach(req.response.headers.set);
    req.response.add(a.body);
    await req.response.close();
  }
}

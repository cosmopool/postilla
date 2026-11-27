// Sync with the backend and the bucket (OFF-20, ARQ-20..29), on the database isolate. Every
// body is parsed at the boundary (ARQ-48, ARQ-29); network and server errors go to the log and
// leave the index as it was (OFF-05).
part of 'db.dart';

/// A response: its status and body. Status 0: nothing came back (no network, dropped
/// connection, or skipped because of a 429's Retry-After).
class _Got {
  const _Got(this.status, this.body);
  final int status;
  final Uint8List body;
  static final none = _Got(0, Uint8List(0));
}

/// GET `url`. A backend call (`backend`) honors and records a 429's Retry-After (ARQ-29).
Future<_Got> _get(Dbs d, String url, {bool backend = true}) async {
  if (backend && DateTime.now().isBefore(d.retryAfter)) {
    appLog('sync: $url skipped until ${d.retryAfter} (429)');
    return _Got.none;
  }
  try {
    final res = await (await d.http.getUrl(Uri.parse(url))).close();
    final body = await res.fold(BytesBuilder(copy: false), (b, x) => b..add(x));
    final got = _Got(res.statusCode, body.takeBytes());
    if (got.status == 429 && backend) {
      final h = res.headers.value('retry-after') ?? '';
      final secs = int.tryParse(h);
      DateTime? at;
      try {
        at = secs != null ? DateTime.now().add(Duration(seconds: secs)) : HttpDate.parse(h);
      } on HttpException {
        at = null;
      }
      d.retryAfter = at ?? DateTime.now().add(const Duration(seconds: 60));
    }
    if (got.status != 200) {
      // 4xx bodies are a one-line English reason (handoff); they only go to the log.
      appLog('sync: $url → ${got.status} ${utf8.decode(got.body, allowMalformed: true).trim()}');
    }
    return got;
  } catch (e) {
    appLog('sync: $url: $e');
    return _Got.none;
  }
}

/// What reading a body gave: its records, an unknown format (OFF-26), or a broken body.
enum _Format { ok, unknown, broken }

/// Thrown inside a body parser; caught at its boundary.
class _Broken {
  const _Broken(this.reason);
  final String reason;
}

/// A big-endian cursor over a body (the backend's encoding: `str` is a u32 length, then UTF-8).
class _Body {
  _Body(this.b) : bd = ByteData.sublistView(b);
  final Uint8List b;
  final ByteData bd;
  int p = 0;

  int _take(int n) {
    if (p + n > b.length) throw _Broken('cut short at byte $p');
    final at = p;
    p += n;
    return at;
  }

  int u8() => b[_take(1)];
  int u16() => bd.getUint16(_take(2));
  int u32() => bd.getUint32(_take(4));
  String str() {
    final n = u32();
    final at = _take(n);
    try {
      return utf8.decode(Uint8List.sublistView(b, at, at + n));
    } on FormatException {
      throw _Broken('not UTF-8 at byte $at');
    }
  }

  void end() {
    if (p != b.length) throw _Broken('${b.length - p} bytes after the last record');
  }
}

/// The languages of a `GNRS`/`TAGS` record's name columns, in order (`pt_br` is `pt-BR`).
const _nameLangs = ['it', 'pt-BR', 'en'];

/// One list body as `list` rows: (kind, id, lang, name, target, translate).
(_Format, List<List<Object>>) _parseList(Uint8List body, String magic, String kind) {
  final r = _Body(body);
  try {
    final m = String.fromCharCodes(Uint8List.sublistView(body, r._take(4), 4));
    if (m != magic) return (_Format.broken, const []);
    final version = r.u8();
    if (version != 1) {
      appLog('sync: $magic version $version');
      return (_Format.unknown, const []);
    }
    final rows = <List<Object>>[];
    for (var n = r.u16(); n > 0; n--) {
      final id = r.str();
      switch (kind) {
        case 'genre' || 'tag':
          for (final lang in _nameLangs) {
            rows.add([kind, id, lang, r.str(), 0, 0]);
          }
        case 'author':
          rows.add([kind, id, '', r.str(), 0, 0]);
        case 'language':
          final name = r.str();
          final target = r.u8(), translate = r.u8();
          if (target > 1 || translate > 1) throw const _Broken('target/translate not 0 or 1');
          rows.add([kind, id, '', name, target, translate]);
      }
    }
    r.end();
    return (_Format.ok, rows);
  } on _Broken catch (e) {
    appLog('sync: $magic: ${e.reason}');
    return (_Format.broken, const []);
  }
}

/// Fetches the four lists and replaces the cached ones in one transaction (ARQ-27), only when
/// all four came back whole. An unknown version sets the unknown-format flag (ARQ-29).
Future<_Format> _refreshLists(Dbs d) async {
  const lists = [('languages', 'LANG', 'language'), ('genres', 'GNRS', 'genre'), ('tags', 'TAGS', 'tag'), ('authors', 'AUTH', 'author')];
  final rows = <List<Object>>[];
  for (final (path, magic, kind) in lists) {
    final got = await _get(d, '${d.api}/$path');
    if (got.status != 200) return _Format.broken;
    final (format, r) = _parseList(got.body, magic, kind);
    if (format == _Format.unknown) _setState(d.index, _stUnknownFormat, 1);
    if (format != _Format.ok) return format;
    rows.addAll(r);
  }
  d.index.execute('BEGIN');
  try {
    d.index.execute('DELETE FROM list');
    final ins = d.index.prepare('INSERT INTO list (kind, id, lang, name, target, translate) VALUES (?, ?, ?, ?, ?, ?)');
    for (final row in rows) {
      ins.execute(row);
    }
    ins.close();
    d.index.execute('COMMIT');
  } catch (_) {
    d.index.execute('ROLLBACK');
    rethrow;
  }
  return _Format.ok;
}

/// Refreshes the genre, tag, author and language lists now (sync calls the same code after a
/// feed that returned records). False when anything kept the cached lists.
Future<bool> dbRefreshLists() => _run((d) async => await _refreshLists(d) == _Format.ok, false);

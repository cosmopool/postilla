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
  HttpClientRequest? req;
  try {
    req = await d.http.getUrl(Uri.parse(url));
    final res = await req.close().timeout(d.timeout);
    final body = await res.timeout(d.timeout).fold(BytesBuilder(copy: false), (b, x) => b..add(x));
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
    req?.abort();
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
Future<_Format> _refreshLists(Dbs d, [Future<Uint8List?> Function(String path)? body]) async {
  body ??= (path) async {
    final got = await _get(d, '${d.api}/$path');
    return got.status == 200 ? got.body : null;
  };
  const lists = [('languages', 'LANG', 'language'), ('genres', 'GNRS', 'genre'), ('tags', 'TAGS', 'tag'), ('authors', 'AUTH', 'author')];
  final rows = <List<Object>>[];
  for (final (path, magic, kind) in lists) {
    final got = await body(path);
    if (got == null) return _Format.broken;
    final (format, r) = _parseList(got, magic, kind);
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
/// feed that returned records, and while the unknown-format notice is up). False when anything
/// kept the cached lists.
Future<bool> dbRefreshLists() => _run((d) async => await _refreshLists(d) == _Format.ok, false);

// ---------------------------------------------------------------- the feed

/// One `FEED` record: one translation (ARQ-21).
class _Rec {
  const _Rec(this.id, this.lang, this.removed, this.sha, this.cursor);
  final String id; // UUID as written
  final String lang;
  final bool removed; // change 2; otherwise 1, published
  final String sha; // hex; all zero when removed
  final int cursor;
}

String _uuid(Uint8List b) {
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

(_Format, List<_Rec>) _parseFeed(Uint8List body) {
  final r = _Body(body);
  try {
    if (body.length < 5 || String.fromCharCodes(Uint8List.sublistView(body, 0, 4)) != 'FEED') {
      throw const _Broken('not a feed');
    }
    r.p = 4;
    final version = r.u8();
    if (version != 1) {
      appLog('sync: FEED version $version');
      return (_Format.unknown, const []);
    }
    final count = r.u32();
    if (body.length != 9 + 61 * count) throw _Broken('${body.length} bytes for $count records');
    final recs = <_Rec>[];
    for (var i = 0; i < count; i++) {
      final at = r._take(61);
      final rec = Uint8List.sublistView(body, at, at + 61);
      final lang = String.fromCharCodes(rec.sublist(16, 24).where((c) => c != 0));
      final change = rec[24];
      if (change != 1 && change != 2) {
        appLog('sync: FEED change $change');
        return (_Format.unknown, const []);
      }
      recs.add(_Rec(_uuid(rec.sublist(0, 16)), lang, change == 2,
          [for (final x in rec.sublist(25, 57)) x.toRadixString(16).padLeft(2, '0')].join(), r.bd.getUint32(at + 57)));
    }
    return (_Format.ok, recs);
  } on _Broken catch (e) {
    appLog('sync: FEED: ${e.reason}');
    return (_Format.broken, const []);
  }
}

// ---------------------------------------------------------------- applying a story

String _tillaPath(String id, String lang, String sha) => 'stories/$id/$lang/$sha.tilla';

/// What became of one story in a sync.
enum _Story { applied, failed, unknown }

/// Where a story's `.tilla.gz` bytes come from: the bucket (a sync) or the bundled seed. Null
/// when they couldn't be had.
typedef _Fetch = Future<Uint8List?> Function(String id, String lang, String sha);

/// From `<bucket>/stories/<id>/<lang>/<sha256>.tilla.gz` (ARQ-20).
_Fetch _fromBucket(Dbs d) => (id, lang, sha) async {
      final res = await _get(d, '${d.bucket}/stories/$id/$lang/$sha.tilla.gz', backend: false);
      return res.status == 200 ? res.body : null;
    };

/// Gets, checks and parses a story's published translations, moves the files into place and
/// writes the story in one transaction (OFF-22, ARQ-23). `removed` takes the story off the
/// device. False from `stillPair` (the language pair changed) stops before any write. A story
/// new to the device counts as arrived (ARQ-26) unless `arrive` is false (the seed).
Future<_Story> _applyStory(Dbs d, String id, List<_Rec> recs, bool Function() stillPair, _Fetch fetch, {bool arrive = true}) async {
  final remove = recs.last.removed; // the latest record decides
  final had = d.index.select('SELECT lang, sha256, opus_sha256 FROM translation WHERE story_id = ?', [id]);
  final onDevice = {for (final r in had) r['lang'] as String: r['sha256'] as String};
  final opusOnDevice = {for (final r in had) r['lang'] as String: r['opus_sha256'] as String};

  if (remove) {
    if (onDevice.isEmpty) return _Story.applied; // never had it: ignored (ARQ-21)
    if (!stillPair()) return _Story.failed;
    _tx(d.index, () {
      for (final t in ['translation', 'translation_tag', 'arrival']) {
        d.index.execute('DELETE FROM $t WHERE story_id = ?', [id]);
      }
    });
    _deleteQuietly(Directory('${d.files}/stories/$id'));
    _deleteQuietly(Directory('${d.files}/audio/$id'));
    return _Story.applied;
  }

  // The published translations this story still needs; same sha and file here: applied.
  final latest = <String, _Rec>{for (final r in recs.where((r) => !r.removed)) r.lang: r};
  final needed = [
    for (final r in latest.values)
      if (onDevice[r.lang] != r.sha || !File('${d.files}/${_tillaPath(id, r.lang, r.sha)}').existsSync()) r,
  ];
  if (needed.isEmpty) return _Story.applied;

  final tmp = Directory('${d.files}/tmp')..createSync(recursive: true);
  final got = <(_Rec, Tilla, File)>[];
  try {
    for (final r in needed) {
      final gz = await fetch(id, r.lang, r.sha);
      if (gz == null) return _Story.failed;
      final Uint8List bytes;
      try {
        bytes = Uint8List.fromList(gzip.decode(gz));
      } on FormatException catch (e) {
        appLog('sync: $id ${r.lang}: not gzip: $e');
        return _Story.failed;
      }
      if (sha256.convert(bytes).toString() != r.sha) {
        appLog('sync: $id ${r.lang}: sha256 mismatch');
        return _Story.failed;
      }
      // A .tilla version the app doesn't read is an unknown format, not a bad file (ARQ-29).
      if (bytes.length >= 6 && String.fromCharCodes(bytes.sublist(0, 5)) == 'TILLA' && bytes[5] != 1) {
        appLog('sync: $id ${r.lang}: .tilla version ${bytes[5]}');
        return _Story.unknown;
      }
      final t = parseTilla(bytes);
      if (t.paragraphs.isEmpty || t.id.v != id || t.lang.v != r.lang) {
        appLog('sync: $id ${r.lang}: rejected (${t.id.v} ${t.lang.v})');
        return _Story.failed;
      }
      final f = File('${tmp.path}/$id.${r.lang}.${r.sha}.tilla')..writeAsBytesSync(bytes);
      got.add((r, t, f));
    }
    if (!stillPair()) return _Story.failed;

    // Every file checked: move them into place together, then one transaction.
    for (final (r, _, f) in got) {
      final to = File('${d.files}/${_tillaPath(id, r.lang, r.sha)}')..parent.createSync(recursive: true);
      f.renameSync(to.path);
    }
    final isNew = onDevice.isEmpty;
    _tx(d.index, () {
      final ins = d.index.prepare('''INSERT OR REPLACE INTO translation (story_id, lang, sha256, file, title, subtitle,
          level, genre, work, part, author, adapted, license, words, band0, band1, band2, band3, audio_ms,
          opus_sha256, opus_size) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''');
      for (final (r, t, _) in got) {
        ins.execute([
          id, r.lang, r.sha, _tillaPath(id, r.lang, r.sha), t.title, t.subtitle, t.level.v, t.genre.v, t.work, //
          t.part, t.author.v, t.adapted ? 1 : 0, t.license, t.words, ...t.bandWords, t.audioMs, t.opusSha256, t.opusSize,
        ]);
      }
      ins.close();
      // Tags are story-level: every translation carries the same ones.
      d.index.execute('DELETE FROM translation_tag WHERE story_id = ?', [id]);
      for (final tag in got.first.$2.tags) {
        d.index.execute('INSERT OR IGNORE INTO translation_tag (story_id, tag) VALUES (?, ?)', [id, tag.v]);
      }
      if (isNew && arrive) {
        d.index.execute('INSERT OR IGNORE INTO arrival (story_id) VALUES (?)', [id]);
        final n = d.index.select('SELECT value FROM state WHERE key = ?', [_stNewCount]);
        _setState(d.index, _stNewCount, (n.isEmpty ? 0 : int.tryParse(n.first['value'] as String) ?? 0) + 1);
      }
    });
    // Superseded files go after the commit (ARQ-23).
    for (final (r, t, _) in got) {
      final old = onDevice[r.lang];
      if (old != null && old != r.sha) _deleteQuietly(File('${d.files}/${_tillaPath(id, r.lang, old)}'));
      // A new narration replaces the old file; an edit that kept the audio keeps it (ARQ-28).
      final oldOpus = opusOnDevice[r.lang] ?? '';
      if (oldOpus.isNotEmpty && oldOpus != t.opusSha256) _deleteQuietly(File('${d.files}/audio/$id/${r.lang}/$oldOpus.opus'));
    }
    return _Story.applied;
  } finally {
    for (final (_, _, f) in got) {
      _deleteQuietly(f);
    }
  }
}

void _tx(Database db, void Function() body) {
  db.execute('BEGIN');
  try {
    body();
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}

void _deleteQuietly(FileSystemEntity f) {
  try {
    if (f.existsSync()) f.deleteSync(recursive: true);
  } catch (e) {
    appLog('sync: failed to delete ${f.path}: $e');
  }
}

/// At start: deletes `tmp/` and every story and narration file the index doesn't name (ARQ-23),
/// what a crash between moving files and the commit leaves behind.
void _sweep(Dbs d) {
  _deleteQuietly(Directory('${d.files}/tmp'));
  final named = <String>{};
  for (final r in d.index.select('SELECT story_id, lang, sha256, opus_sha256 FROM translation')) {
    final id = r['story_id'] as String, lang = r['lang'] as String, opus = r['opus_sha256'] as String;
    named.add(_tillaPath(id, lang, r['sha256'] as String));
    if (opus.isNotEmpty) named.add('audio/$id/$lang/$opus.opus');
  }
  for (final dir in ['stories', 'audio']) {
    final root = Directory('${d.files}/$dir');
    if (!root.existsSync()) continue;
    for (final f in root.listSync(recursive: true).whereType<File>()) {
      if (!named.contains(f.path.substring(d.files.length + 1))) _deleteQuietly(f);
    }
  }
}

// ---------------------------------------------------------------- the sync

/// One sync (OFF-20): the feed since the stored cursor in the current language pair, each
/// story applied on its own, the cursor moved past what applied (ARQ-22), then the lists
/// when the feed returned records (ARQ-27) or the unknown-format notice is up (OFF-26).
/// A trigger while one runs is dropped (ARQ-20).
/// True when the index changed.
Future<bool> dbSync() => _run((d) async {
      if (d.syncing) return false;
      d.syncing = true;
      try {
        var changed = false;
        while (true) {
          final st = _indexState(d.index);
          changed = await _sync(d) || changed;
          final now = _indexState(d.index);
          if (now.target == st.target && now.native == st.native) return changed;
        }
      } finally {
        d.syncing = false;
        d.events.send(null); // the flags and the count, as the sync left them
      }
    }, false);

Future<bool> _sync(Dbs d) async {
  final st = _indexState(d.index);
  bool stillPair() {
    final now = _indexState(d.index);
    return now.target == st.target && now.native == st.native;
  }

  final got = await _get(d, '${d.api}/stories?since=${st.cursor}&lang=${st.target.v},${st.native.v}');
  final (format, recs) = got.status == 200 ? _parseFeed(got.body) : (_Format.broken, const <_Rec>[]);
  if (format == _Format.unknown) _setState(d.index, _stUnknownFormat, 1);
  if (format == _Format.broken && await _updateDict(d) == _Format.unknown) _setState(d.index, _stUnknownFormat, 1);
  if (format != _Format.ok) return false;

  final byStory = <String, List<_Rec>>{};
  for (final r in recs) {
    (byStory[r.id] ??= []).add(r);
  }
  final done = <String>{};
  var changed = false, allApplied = true;
  for (final MapEntry(key: id, value: rs) in byStory.entries) {
    final before = d.index.select('SELECT 1 FROM translation WHERE story_id = ? LIMIT 1', [id]).isNotEmpty;
    final outcome = await _applyStory(d, id, rs, stillPair, _fromBucket(d));
    if (!stillPair()) return changed; // a language switch: its own sync starts from 0
    if (outcome == _Story.unknown) {
      _setState(d.index, _stUnknownFormat, 1);
      return changed;
    }
    if (outcome == _Story.failed) {
      allApplied = false;
      continue;
    }
    done.add(id);
    final after = d.index.select('SELECT 1 FROM translation WHERE story_id = ? LIMIT 1', [id]).isNotEmpty;
    changed = changed || before != after || rs.any((r) => !r.removed);
    // ARQ-22: the highest cursor at or below which every record applied.
    var cursor = st.cursor;
    for (final r in recs) {
      if (!done.contains(r.id)) break;
      cursor = r.cursor;
    }
    _setState(d.index, _stCursor, cursor);
    d.events.send(null); // its card appears or changes now (OFF-23)
  }

  // Then the dictionary pointer (OFF-20), then the lists.
  final dict = await _updateDict(d);
  if (dict == _Format.unknown) _setState(d.index, _stUnknownFormat, 1);
  var known = dict == _Format.ok;
  if (recs.isNotEmpty || st.unknownFormat) {
    final lists = await _refreshLists(d);
    known = known && lists == _Format.ok;
    changed = changed || lists == _Format.ok;
  }
  if (known) _setState(d.index, _stUnknownFormat, 0);
  if (allApplied && stillPair()) _setState(d.index, _stResync, 0);
  return changed;
}

// ---------------------------------------------------------------- the dictionary

/// The `dict.db` major this app reads (ARQ-13): a build of another major is not used.
const _dictMajor = 1;

/// Streams `url` onto `part`, resuming with `Range` from the bytes it already has. A cut
/// connection keeps what arrived, for the next sync to resume. True when the body was read to
/// its end.
Future<bool> _download(Dbs d, String url, File part) async {
  final have = part.existsSync() ? part.lengthSync() : 0;
  HttpClientRequest? req;
  IOSink? out;
  try {
    req = await d.http.getUrl(Uri.parse(url));
    if (have > 0) req.headers.set('range', 'bytes=$have-');
    final res = await req.close().timeout(d.timeout);
    if (res.statusCode != 200 && res.statusCode != 206) {
      await res.timeout(d.timeout).drain<void>();
      appLog('sync: $url → ${res.statusCode}');
      return false;
    }
    // A 200 to a Range request is the whole file again.
    out = part.openWrite(mode: res.statusCode == 206 ? FileMode.append : FileMode.write);
    await out.addStream(res.timeout(d.timeout));
    return true;
  } catch (e) {
    req?.abort();
    appLog('sync: $url: $e');
    return false;
  } finally {
    try {
      await out?.close();
    } catch (_) {}
  }
}

/// Checks `dict/latest` and, for a new build, downloads it, checks its size and sha256, unpacks
/// it, checks its major, and swaps it in between two queries (ARQ-24). Returns `unknown` for a
/// major this app doesn't read, `broken` when it couldn't finish (the next sync tries again).
Future<_Format> _updateDict(Dbs d) async {
  final latest = await _get(d, '${d.bucket}/dict/latest', backend: false);
  if (latest.status == 404) return _Format.ok; // no pointer to follow: the current build stays
  if (latest.status != 200) return _Format.broken;
  final m = RegExp(r'^([0-9a-f]{64}) ([0-9]{1,12})\n?$').firstMatch(latin1.decode(latest.body));
  if (m == null) {
    appLog('sync: dict/latest is not "<sha256> <size>"');
    return _Format.broken;
  }
  final sha = m.group(1)!, size = int.parse(m.group(2)!);
  if (sha == d.dictSha) return _Format.ok;
  if (_stateOf(d.index, _stDictRejected) == sha) return _Format.unknown;

  final dir = Directory('${d.files}/dict')..createSync(recursive: true);
  final part = File('${dir.path}/$sha.db.gz.part');
  for (final f in dir.listSync().whereType<File>()) {
    if (f.path.endsWith('.part') && f.path != part.path) _deleteQuietly(f); // an older build's
  }
  if (part.existsSync() && part.lengthSync() > size) _deleteQuietly(part);
  if (!part.existsSync() || part.lengthSync() < size) {
    // Cut short: what arrived stays for the next sync to resume.
    if (!await _download(d, '${d.bucket}/dict/$sha.db.gz', part)) return _Format.broken;
  }
  if (part.lengthSync() != size) {
    // A whole answer of the wrong size is the wrong file (OFF-21): download it afresh.
    appLog('sync: dict/$sha.db.gz is ${part.lengthSync()} bytes, not $size');
    _deleteQuietly(part);
    return _Format.broken;
  }
  if ((await sha256.bind(part.openRead()).first).toString() != sha) {
    appLog('sync: dict/$sha.db.gz: sha256 mismatch');
    _deleteQuietly(part);
    return _Format.broken;
  }

  final staging = File('${dir.path}/$sha.db.staging');
  try {
    await part.openRead().transform(gzip.decoder).pipe(staging.openWrite());
  } catch (e) {
    // Not gzip, or no space (OFF-12's ~90 MB): the next sync tries again.
    appLog('sync: dict/$sha.db.gz: $e');
    _deleteQuietly(staging);
    return _Format.broken;
  }
  var version = '';
  try {
    final probe = _openDict(staging.path);
    final rs = probe.select("SELECT value FROM meta WHERE key = 'version'");
    version = rs.isEmpty ? '' : rs.first['value'] as String;
    probe.close();
  } catch (e) {
    appLog('sync: dict/$sha.db.gz: not a dictionary: $e');
  }
  if (int.tryParse(version.split('.').first) != _dictMajor) {
    appLog('sync: dict $version: this app reads major $_dictMajor');
    _deleteQuietly(staging);
    _deleteQuietly(part);
    if (version.isEmpty) return _Format.broken;
    _setState(d.index, _stDictRejected, sha); // not downloaded again on every sync
    return _Format.unknown;
  }
  final target = File('${dir.path}/$sha.db');
  staging.renameSync(target.path);
  _deleteQuietly(part);

  // The swap, with no wait in it: no query runs between the close and the open (OFF-23).
  final old = d.dict, oldSha = d.dictSha;
  d.dict = _openDict(target.path);
  d.dictSha = sha;
  d.trie = null; // "Did you mean" rebuilds on next use (ARQ-66)
  old.close();
  _setState(d.index, _stDict, sha);
  final previous = File('${dir.path}/$oldSha.db');
  if (previous.existsSync()) {
    _deleteQuietly(previous);
  } else if (d.bundledDict.startsWith('${d.files}/')) {
    _deleteQuietly(File(d.bundledDict)); // the unpacked package, now replaced
  }
  d.events.send('dict');
  appLog('sync: dict $version ($sha) in use');
  return _Format.ok;
}

String _stateOf(Database index, String key) {
  final rs = index.select('SELECT value FROM state WHERE key = ?', [key]);
  return rs.isEmpty ? '' : rs.first['value'] as String;
}

// ---------------------------------------------------------------- the seed

/// Applies the seed the app ships (ARQ-25, OFF-11): `seed` is its `seed.json` (the cursor and
/// every record's sha256 and narration), `files` its bytes by name: `lists/<list>`,
/// `stories/<id>.<lang>.<sha256>.tilla.gz`, `audio/<id>.<lang>.<opus_sha256>.opus`. Records above
/// the stored cursor go in like a feed page, through the same apply as a sync, but count as no
/// arrival (ARQ-26); every `.opus` is checked by size and sha256 (OFF-21) and kept under
/// `audio/<id>/<lang>/` (ARQ-23). A seed at or below the stored cursor changes nothing, so an app
/// update never takes content back. True when it applied every record.
Future<bool> dbApplySeed(String seed, Map<String, Uint8List> files) => _run((d) async {
      final s = jsonDecode(seed) as Map<String, dynamic>;
      final cursor = s['cursor'] as int;
      final st = _indexState(d.index);
      if (cursor <= st.cursor && st.cursor > 0) return true;
      final firstLaunch = _stateOf(d.index, _stCursor).isEmpty;
      final recs = [
        for (final r in (s['stories'] as List).cast<Map<String, dynamic>>())
          if (r['cursor'] as int > st.cursor) (rec: _Rec(r['id'] as String, r['lang'] as String, false, r['sha256'] as String, r['cursor'] as int), opus: r['opus_sha256'] as String, opusSize: r['opus_size'] as int),
      ]..sort((a, b) => a.rec.cursor.compareTo(b.rec.cursor));
      final lists = await _refreshLists(d, (path) async => files['lists/$path']);
      if (lists != _Format.ok) appLog('seed: lists not applied ($lists)');

      final byStory = <String, List<_Rec>>{};
      for (final r in recs) {
        (byStory[r.rec.id] ??= []).add(r.rec);
      }
      Future<Uint8List?> local(String id, String lang, String sha) async => files['stories/$id.$lang.$sha.tilla.gz'];
      final done = <String>{};
      for (final MapEntry(key: id, value: rs) in byStory.entries) {
        if (await _applyStory(d, id, rs, () => true, local, arrive: false) == _Story.applied) done.add(id);
      }

      var narrations = true;
      for (final r in recs) {
        if (r.opus.isEmpty || !done.contains(r.rec.id)) continue;
        final bytes = files['audio/${r.rec.id}.${r.rec.lang}.${r.opus}.opus'];
        if (bytes == null || bytes.length != r.opusSize || sha256.convert(bytes).toString() != r.opus) {
          appLog('seed: ${r.rec.id} ${r.rec.lang}: narration missing or not its sha256');
          narrations = false;
          continue;
        }
        final tmp = File('${d.files}/tmp/${r.opus}.opus')..parent.createSync(recursive: true);
        final to = File('${d.files}/audio/${r.rec.id}/${r.rec.lang}/${r.opus}.opus')..parent.createSync(recursive: true);
        tmp.writeAsBytesSync(bytes);
        tmp.renameSync(to.path);
      }

      if (firstLaunch) {
        // ARQ-22's rule: the cursor stops below the first record whose story didn't apply.
        var applied = st.cursor;
        for (final r in recs) {
          if (!done.contains(r.rec.id)) break;
          applied = r.rec.cursor;
        }
        if (recs.every((r) => done.contains(r.rec.id))) applied = cursor;
        _setState(d.index, _stCursor, applied);
      }
      d.events.send(null);
      return lists == _Format.ok && narrations && done.length == byStory.length;
    }, false);

// ---------------------------------------------------------------- narration

/// The target translation's narration (LEI-14, ARQ-28): its path when it is on the device. When
/// it isn't, starts downloading `<bucket>/stories/<id>/<lang>/<opus_sha256>.opus` in the
/// background and returns '': reading never waits for it. The file is checked against
/// `opus_size` and `opus_sha256` before it is moved into place; then `narrationReady` bumps. A
/// failed download is silent and is tried again on the next open. '' too for a story without
/// narration.
Future<String> dbNarration(StoryId id) => _run((d) {
      final lang = _indexState(d.index).target.v;
      final rs = d.index.select('SELECT opus_sha256, opus_size FROM translation WHERE story_id = ? AND lang = ?', [id.v, lang]);
      if (rs.isEmpty) return '';
      final sha = rs.first['opus_sha256'] as String, size = rs.first['opus_size'] as int;
      if (sha.isEmpty) return '';
      final f = File('${d.files}/audio/${id.v}/$lang/$sha.opus');
      if (f.existsSync()) return f.path;
      if (d.fetching.add(f.path)) {
        unawaited(_fetchNarration(d, '${d.bucket}/stories/${id.v}/$lang/$sha.opus', sha, size, f).whenComplete(() => d.fetching.remove(f.path)));
      }
      return '';
    }, '');

Future<void> _fetchNarration(Dbs d, String url, String sha, int size, File to) async {
  final got = await _get(d, url, backend: false);
  if (got.status != 200) return;
  if (got.body.length != size || sha256.convert(got.body).toString() != sha) {
    appLog('narration: $url: size or sha256 mismatch');
    return;
  }
  final tmp = File('${d.files}/tmp/$sha.opus');
  try {
    tmp.parent.createSync(recursive: true);
    tmp.writeAsBytesSync(got.body);
    to.parent.createSync(recursive: true);
    tmp.renameSync(to.path);
  } catch (e) {
    appLog('narration: $url: $e');
    _deleteQuietly(tmp);
    return;
  }
  d.events.send('narration');
}

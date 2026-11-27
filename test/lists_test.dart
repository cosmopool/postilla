// Genres, tags, authors and languages from the backend (ARQ-27, ARQ-29), against a fake
// server serving what staging publishes.
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';

import 'content.dart';
import 'fake_server.dart';

const lists = ['/api/languages', '/api/genres', '/api/tags', '/api/authors'];

void main() {
  late FakeServer server;
  setUp(() async {
    server = await FakeServer.start();
    await openTestDbs(api: server.api, files: server.files);
  });
  tearDown(() => server.close());

  test('the four lists replace the cached ones', () async {
    // The debug fixture's lists, before.
    expect((await dbLists()).author(const AuthorId('carlo-collodi')), 'Carlo Collodi');

    expect(await dbRefreshLists(), isTrue);
    expect(server.hits.toSet(), lists.toSet());
    final l = await dbLists();
    expect(l.languages.map((x) => (x.id.v, x.name, x.target, x.translate)),
        [('en', 'English', false, false), ('it', 'Italiano', true, false), ('pt-BR', 'Português brasileiro', false, true)]);
    expect(l.tags.length, 15);
    expect([for (final lang in ['it', 'pt-BR', 'en']) l.tag(const TagId('citta'), LangId(lang))], ['Città', 'Cidade', 'City']);
    expect(l.genres.length, 7);
    expect(l.genre(const GenreId('mistero'), const LangId('pt-BR')), 'Mistério');
    expect(l.authors, {const AuthorId('collodi'): 'Carlo Collodi'});
    // Rows the backend no longer lists are gone (BIB-11 covers the ids that used them).
    expect(l.genre(const GenreId('favola'), const LangId('pt-BR')), '');
    expect((await dbIndexState()).unknownFormat, isFalse);
  });

  test('an unknown list version keeps every cached list and sets the unknown-format flag', () async {
    final before = await dbLists();
    server.answer['/api/tags'] = () {
      final b = FakeServer.fixture('/api/tags')..[4] = 2;
      return FakeServer.ok(b);
    };
    expect(await dbRefreshLists(), isFalse);
    final after = await dbLists();
    expect(after.tags.length, before.tags.length);
    expect(after.authors, before.authors);
    expect((await dbIndexState()).unknownFormat, isTrue);
  });

  test('a body that breaks its format keeps the cached lists, with no unknown-format flag', () async {
    final before = await dbLists();
    final broken = <String, List<int> Function()>{
      'cut short': () => FakeServer.fixture('/api/genres').sublist(0, 40),
      'a trailing byte': () => [...FakeServer.fixture('/api/genres'), 0],
      'the wrong magic': () => FakeServer.fixture('/api/tags'), // TAGS where GNRS goes
      'not UTF-8': () {
        final b = FakeServer.fixture('/api/genres');
        return b..[11] = 0xff; // first byte of the first id
      },
    };
    for (final MapEntry(key: why, value: body) in broken.entries) {
      server.answer['/api/genres'] = () => FakeServer.ok(body());
      expect(await dbRefreshLists(), isFalse, reason: why);
      expect((await dbLists()).genres.length, before.genres.length, reason: why);
    }
    expect((await dbIndexState()).unknownFormat, isFalse);
  });

  test('a list the server fails or drops keeps the cached lists', () async {
    final before = await dbLists();
    server.answer['/api/authors'] = () => (status: 500, body: 'database is locked\n'.codeUnits, headers: const <String, String>{});
    expect(await dbRefreshLists(), isFalse);
    server.answer['/api/authors'] = () => null;
    expect(await dbRefreshLists(), isFalse);
    expect((await dbLists()).authors, before.authors);
    expect((await dbIndexState()).unknownFormat, isFalse);
  });

  test('a 429 holds every backend call until its Retry-After has passed (OFF-27)', () async {
    server.answer['/api/languages'] = () => (status: 429, body: 'slow down\n'.codeUnits, headers: const {'Retry-After': '1'});
    expect(await dbRefreshLists(), isFalse);
    final asked = server.hits.length;
    expect(await dbRefreshLists(), isFalse);
    expect(server.hits.length, asked, reason: 'nothing is asked before Retry-After');

    server.answer.remove('/api/languages');
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    expect(await dbRefreshLists(), isTrue);
    expect((await dbLists()).tags.length, 15);
  });

  test('no server at all: the lists stay and nothing throws (OFF-05)', () async {
    await openTestDbs(); // nothing listens on the default URLs
    final before = await dbLists();
    expect(await dbRefreshLists(), isFalse);
    expect((await dbLists()).tags.length, before.tags.length);
  });
}

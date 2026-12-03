// Integração (ARQ-90): dirige os widgets com os bancos reais do lock e um
// `user` novo por execução.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/dictionary/dictionary.dart';
import 'package:postilla/library/card.dart';
import 'package:postilla/main.dart';
import 'package:postilla/reader/paragraph.dart';
import 'package:postilla/reader/reader.dart';
import 'package:postilla/settings/languages.dart';
import 'package:postilla/settings/settings.dart';
import 'package:postilla/strings.dart';
import 'package:postilla/ui/widgets.dart';

import 'content.dart';

void main() {
  setUpAll(() async {
    await openTestDbs();
    await loadSettings();
  });

  testWidgets('Biblioteca: catálogo, busca sem acento e filtro de nível', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
    expect(find.byType(StoryCard), findsWidgets);
    expect(find.text('Todas as histórias'.toUpperCase()), findsOneWidget);

    await t.enterText(find.byType(TextField), 'caffe al banco');
    await settle(t);
    expect(find.text('Un caffè al banco'), findsOneWidget);
    expect(find.text('Il treno per Bologna'), findsNothing);
    expect(find.text('Resultados'.toUpperCase()), findsOneWidget);

    await t.enterText(find.byType(TextField), 'xyzzy');
    await settle(t);
    expect(find.text('Nenhuma história encontrada'), findsOneWidget);
    await t.tap(find.text('Limpar busca').last);
    await settle(t);

    // Nível sheet: B2 filters the list live; "Ver 1 história" closes the sheet.
    await t.tap(find.text('Nível'));
    await settle(t);
    await t.tap(find.text('B2'));
    await settle(t);
    await t.tap(find.textContaining(RegExp(r'^Ver \d+ histór')));
    await settle(t);
    expect(find.byType(StoryCard), findsWidgets);
    expect(find.text('Limpar filtros'), findsOneWidget);
    expect(find.text('B2'), findsWidgets); // the facet summarizes its one value
  });

  testWidgets('Card: kicker com "+N", autor, narração, "Sem tradução" e "Chegou agora"', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
    // Pinocchio (a real story in the fixture): author, its published narration, arrived through a sync.
    await t.enterText(find.byType(TextField), 'capitolo primo');
    await settle(t);
    expect(find.text('Carlo Collodi'), findsOneWidget);
    expect(find.text('3:01'), findsOneWidget);
    expect(find.text('Chegou agora'), findsWidgets);
    // La roba (an invented story): no Portuguese translation (TRA-10).
    await t.enterText(find.byType(TextField), 'la roba');
    await settle(t);
    expect(find.text('Sem tradução'), findsOneWidget);
    // La nonna e il basilico: genre + the first 2 of 3 tags by id (cucina,
    // famiglia, nonna), then "+1".
    await t.enterText(find.byType(TextField), 'nonna e il basilico');
    await settle(t);
    expect(find.text('FAMÍLIA · COZINHA · FAMÍLIA · +1'), findsOneWidget);
  });

  testWidgets('Leitor: segurar uma palavra abre o verbete do lema, com "Na história" (LEI-02)', (t) async {
    t.view.physicalSize = const Size(402 * 3, 874 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
    await t.enterText(find.byType(TextField), 'treno per bologna');
    await settle(t);
    await t.tap(find.text('Il treno per Bologna'));
    await settle(t);
    expect(find.byType(ReaderPage), findsOneWidget);

    // Segura o centro da palavra "serrande" (parágrafo 2) pelo RenderBox.
    final words = (await t.runAsync(() async {
      final stories = await dbStories();
      return dbParagraphs(stories.firstWhere((s) => s.title == 'Il treno per Bologna').id);
    }))!;
    // Only the paragraphs near the screen are built (ARQ-52): scroll to it.
    final para = find.byWidgetPredicate((w) => w is ParagraphText && w.text == words[1].it);
    await t.scrollUntilVisible(para, 200, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    final box = t.renderObject<RenderParagraphBox>(para);
    final i = words[1].words.indexWhere((w) => words[1].it.substring(w.start, w.end) == 'serrande');
    final center = box.wordRect(i).center;
    await t.longPressAt(t.getTopLeft(para) + center);
    await settle(t);

    expect(find.byType(EntryPage), findsOneWidget);
    expect(find.text('serranda'), findsWidgets);
    expect(find.text('Na história'.toUpperCase()), findsOneWidget);
  });

  testWidgets('Dicionário: na Flexão de braccio, cada plural diz a que significados vale (DIC-01)', (t) async {
    t.view.physicalSize = const Size(402 * 3, 874 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    addTearDown(() => currentTab.value = AppTab.library);
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
    await t.tap(find.text('Dicionário'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'braccio');
    await settle(t);
    await t.tap(find.descendant(of: find.byType(ListRow), matching: find.text('braccio')).first);
    await settle(t);

    final note = find.text('Os números são os dos significados.');
    await t.scrollUntilVisible(note, 200, scrollable: find.descendant(of: find.byType(EntryPage), matching: find.byType(Scrollable)).first);
    // The form, a gap (a WidgetSpan: U+FFFC in the plain text), then its senses' numbers.
    expect(find.text('braccia\u{FFFC}1'), findsOneWidget);
    expect(find.text('bracci\u{FFFC}2–5'), findsOneWidget);
  });

  testWidgets('Android back follows the tab on screen: on a tab root it leaves the app, with an entry open it closes it (NAV-04)', (t) async {
    var left = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') left++;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    addTearDown(() => currentTab.value = AppTab.library);
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
    await t.tap(find.text('Dicionário'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'finestrino');
    await settle(t);
    await t.tap(find.descendant(of: find.byType(ListRow), matching: find.text('finestrino')).first);
    await settle(t);
    expect(find.byType(EntryPage), findsOneWidget);

    await t.tap(find.text('Biblioteca'));
    await settle(t);
    expect(await t.binding.handlePopRoute(), isFalse);
    expect(left, 1);

    await t.tap(find.text('Ajustes').last);
    await settle(t);
    await t.tap(find.text('Aprendo'));
    await settle(t);
    expect(await t.binding.handlePopRoute(), isTrue);
    await settle(t);
    expect(find.text('IDIOMAS'), findsOneWidget);
    await t.tap(find.text('Dicionário'));
    await settle(t);
    expect(find.byType(EntryPage), findsOneWidget);
    expect(await t.binding.handlePopRoute(), isTrue);
    await settle(t);
    expect(find.byType(EntryPage), findsNothing);
    expect(left, 1);
  });

  for (final (name, features) in [
    ('iOS Reduce Motion', const FakeAccessibilityFeatures(reduceMotion: true)),
    ('Android "Remove animations"', const FakeAccessibilityFeatures(disableAnimations: true)),
  ]) {
    testWidgets('with $name a pushed page is in place at once, and the edge swipe still takes it back (ACE-01, NAV-04)', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue = features;
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      addTearDown(() => currentTab.value = AppTab.library);
      await t.pumpWidget(const PostillaApp(home: Shell()));
      await settle(t);
      await t.tap(find.text('Ajustes').last);
      await settle(t);

      await t.tap(find.text('Aprendo'));
      await t.pump();
      expect(t.getTopLeft(find.byType(LanguagePicker)).dx, 0);

      final width = t.getSize(find.byType(LanguagePicker)).width;
      final swipe = await t.startGesture(const Offset(4, 400));
      for (var i = 0; i < 10; i++) {
        await swipe.moveBy(Offset(width / 15, 0));
        await t.pump(const Duration(milliseconds: 16));
      }
      await swipe.up();
      await t.pump();
      expect(find.byType(LanguagePicker), findsNothing);
      expect(find.text('IDIOMAS'), findsOneWidget);
    });
  }

  testWidgets('an unknown genre is "Altro" with Navigation in Italian: card, Gênero, search and "Próxima história" (BIB-06, BIB-11)', (t) async {
    t.view.physicalSize = const Size(402 * 3, 874 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await openTestDbs(fixture: false);
      await applyTestSeed();
      final fixture = jsonDecode(File('test/fixtures/index_fixture.json').readAsStringSync()) as Map<String, dynamic>;
      await dbLoadIndexFixture(jsonEncode({
        'state': <String, Object>{},
        'lists': <Object>[],
        'stories': [for (final s in fixture['stories'] as List) if ((s as Map)['genre'] == 'sconosciuto') s],
        'arrivals': <Object>[],
      }));
      setImmersion(navIt: true);
    });
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);

    await t.enterText(find.byType(TextField), 'cinecitta');
    await settle(t);
    expect(find.textContaining('ALTRO'), findsOneWidget);
    await t.tap(find.text('Gênero'));
    await settle(t);
    expect(find.text('Altro'), findsOneWidget);
    expect(find.text('Outros'), findsNothing);
    await t.tap(find.text('Ver 1 história'));
    await settle(t);

    await t.enterText(find.byType(TextField), 'altro');
    await settle(t);
    expect(find.text('Cinecittà'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'ultimo autobus');
    await settle(t);
    await t.tap(find.text("L'ultimo autobus"));
    await settle(t);
    final next = t.widget<ReaderPage>(find.byType(ReaderPage)).catalog.firstWhere((s) => s.title == 'Cinecittà');
    await t.scrollUntilVisible(find.text('Começar a ler'), 300, scrollable: find.byType(Scrollable).first);
    await settle(t);
    expect(find.text('Cinecittà'), findsOneWidget);
    expect(find.text('Altro · ${ui.minutes(next.minutes)}'), findsOneWidget);

    await t.runAsync(() async {
      setImmersion(navIt: false);
      await openTestDbs();
    });
  });

  test('próxima história: obra, mesmo nível, nível seguinte', () {
    Story s(String id, int level, {String work = '', int part = 0}) => Story(
        id: StoryId(id), title: id, subtitle: '', level: Level(level), genre: const GenreId('g'), work: work, part: part, words: 1);
    final a1a = s('a1a', 1), a1b = s('a1b', 1), a2 = s('a2', 2), b1p1 = s('p1', 3, work: 'P', part: 1), b1x = s('b1x', 3);
    final b2 = s('b2', 4), b1p2 = s('p2', 4, work: 'P', part: 2);
    final cat = [a1a, a1b, a2, b1p1, b1x, b2, b1p2];
    expect(nextStory(a1a, cat).id, a1b.id);
    expect(nextStory(a1b, cat).id, a2.id);
    expect(nextStory(b1p1, cat).id, b1p2.id);
    expect(nextStory(b2, cat).id, b1p2.id);
    expect(nextStory(b1p2, cat).id.v, '');
    expect(nextStory(a1a, cat, read: {a1b.id}).id, a2.id);
    expect(nextStory(a1b, cat, read: {a2.id}).id.v, '');
    expect(nextStory(a2, cat, read: {b1p1.id}).id, b1x.id);
    expect(nextStory(b1p1, cat, read: {b1p2.id}).id, b1p2.id);
  });

  test('card kicker: genre + the first 2 tags + "+N"; unknown genre "Outros", unknown tag hidden', () {
    const lists = Lists(
      genres: {GenreId('viaggio'): {LangId('pt-BR'): 'Viagem', LangId('it'): 'Viaggio'}},
      tags: {
        TagId('treno'): {LangId('pt-BR'): 'Trem', LangId('it'): 'Treno'},
        TagId('roma'): {LangId('pt-BR'): 'Roma', LangId('it'): 'Roma'},
        TagId('mare'): {LangId('pt-BR'): 'Mar', LangId('it'): 'Mare'},
        TagId('notte'): {LangId('pt-BR'): 'Noite', LangId('it'): 'Notte'},
      },
    );
    Story s(String genre, List<String> tags) => Story(
        id: const StoryId('x'),
        title: '',
        subtitle: '',
        level: const Level(1),
        genre: GenreId(genre),
        tags: [for (final t in tags) TagId(t)],
        words: 1);
    const pt = LangId('pt-BR'), it = LangId('it');
    expect(cardKicker(s('viaggio', []), lists, pt, 'Outros'), (text: 'Viagem', more: 0));
    expect(cardKicker(s('viaggio', ['treno', 'roma']), lists, it, 'Altro'), (text: 'Viaggio · Treno · Roma', more: 0));
    expect(cardKicker(s('viaggio', ['treno', 'roma', 'mare', 'notte']), lists, pt, 'Outros'),
        (text: 'Viagem · Trem · Roma', more: 2));
    expect(cardKicker(s('nuovo', ['ignoto', 'mare']), lists, pt, 'Outros'), (text: 'Outros · Mar', more: 0));
    expect(clock(485000), '8:05');
  });

  test('reading time: words ÷ the level\'s speed, rounded up (A1 60 … C2 160)', () {
    expect(const Level(1).minutes(60), 1);
    expect(const Level(1).minutes(61), 2);
    expect(const Level(2).minutes(149), 2);
    expect(const Level(6).minutes(1600), 10);
    expect(const Level(5).name, 'C1');
    expect(const Level(7).minutes(100), 0);
  });
}

import 'dart:math';

// Reader title page, colophon, wait, local error and choice page (LEI-02,
// LEI-13, LEI-16, TRA-10, BIB-12), with the real databases of the lock.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/dictionary/dictionary.dart';
import 'package:postilla/main.dart';
import 'package:postilla/reader/paragraph.dart';
import 'package:postilla/reader/reader.dart';
import 'package:postilla/reader/titlepage.dart';
import 'package:postilla/settings/settings.dart';
import 'package:postilla/strings.dart';
import 'package:postilla/ui/theme.dart';
import 'package:postilla/ui/widgets.dart';

import 'content.dart';

const lists = Lists(
  genres: {
    GenreId('viaggio'): {LangId('pt-BR'): 'Viagem', LangId('it'): 'Viaggio'},
  },
  tags: {
    TagId('treno'): {LangId('pt-BR'): 'Trem', LangId('it'): 'Treno'},
  },
  authors: {AuthorId('collodi'): 'Carlo Collodi'},
);

/// The real "Il treno per Bologna" with the header fields the fixture would carry.
Future<Story> treno(WidgetTester t, {bool hasNative = true, String license = 'CC-BY-SA-4.0'}) async {
  final all = (await t.runAsync(dbStories))!;
  final s = all.firstWhere((s) => s.title == 'Il treno per Bologna');
  return Story(
    id: s.id,
    title: s.title,
    subtitle: s.subtitle,
    level: s.level,
    genre: s.genre,
    tags: const [TagId('treno'), TagId('sconosciuto')],
    author: const AuthorId('collodi'),
    adapted: true,
    license: license,
    words: 149,
    bandWords: const [12, 100, 25, 12],
    hasNative: hasNative,
  );
}

Future<void> openPage(WidgetTester t, Story story, {IndexState state = IndexState.nil, bool targetFile = true, bool nativeFile = true}) async {
  t.view.physicalSize = const Size(402 * 3, 874 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(PostillaApp(
    home: ReaderPage(story: story, catalog: [story], lists: lists, state: state, targetFile: targetFile, nativeFile: nativeFile),
  ));
  // The database isolate answers in real time, which a loaded machine stretches:
  // wait for an outcome (text, local error or wait) instead of a fixed time.
  bool done() =>
      find.byType(ParagraphText).evaluate().isNotEmpty ||
      find.textContaining('Não foi possível').evaluate().isNotEmpty ||
      find.textContaining('ainda está chegando').evaluate().isNotEmpty;
  for (var i = 0; i < 100 && !done(); i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 50));
  }
  await settle(t);
}

void main() {
  setUpAll(() async {
    await openTestDbs();
    await loadSettings();
  });

  test('coverage: bands 1–3 over all words, rounded down; nothing without band data', () {
    expect(coveragePercent(const [12, 100, 25, 12], 149), 91);
    expect(coveragePercent(const [0, 0, 0, 0], 149), -1);
    expect(coveragePercent(const [1, 1, 0, 0], 0), -1);
  });

  test('license names: SPDX table, public domain, unknown as is', () {
    expect(licenseName('CC-BY-SA-4.0'), 'CC BY-SA 4.0');
    expect(licenseName('public-domain'), 'Domínio público');
    expect(licenseName('MIT'), 'MIT');
  });

  test('title meta: unknown genre is "Outros", unknown tag is left out (BIB-11)', () {
    const s = Story(
      id: StoryId('x'),
      title: '',
      subtitle: '',
      level: Level(1),
      genre: GenreId('nuovo'),
      tags: [TagId('treno'), TagId('sconosciuto')],
      words: 1,
    );
    expect(titleMeta(s, lists, IndexState.nil, false), 'Outros · Trem');
    expect(titleMeta(s, lists, IndexState.nil, true), 'Outros · Treno');
  });

  test('opening: text unless a resync is still bringing the files (BIB-12)', () {
    const on = IndexState(resync: true);
    expect(readerOpening(IndexState.nil, targetFile: false, nativeFile: false), ReaderOpening.text);
    expect(readerOpening(on, targetFile: true, nativeFile: true), ReaderOpening.text);
    expect(readerOpening(on, targetFile: true, nativeFile: false), ReaderOpening.waitNative);
    expect(readerOpening(on, targetFile: false, nativeFile: false), ReaderOpening.waitStory);
  });

  test('choice page count reads as words', () {
    expect(ui.formLeadsTo(2), 'Esta forma leva a duas palavras.');
    expect(ui.formLeadsTo(3), 'Esta forma leva a três palavras.');
    expect(ui.formLeadsTo(12), 'Esta forma leva a 12 palavras.');
  });

  testWidgets('title page: meta, colophon rows, then the text (LEI-13)', (t) async {
    await openPage(t, await treno(t));
    expect(find.text('Viagem · Trem'), findsOneWidget);
    expect(find.text('TEXTO'), findsOneWidget);
    expect(find.text('Carlo Collodi · adaptado'), findsOneWidget);
    expect(find.text('Licença CC BY-SA 4.0'), findsOneWidget);
    expect(find.text('2 min'), findsOneWidget);
    expect(find.text('91% das palavras são do vocabulário básico'), findsOneWidget);
    expect(find.text('Nuovo vocabolario di base, De Mauro (NVdB)'), findsOneWidget);
    expect(find.text('TRADUÇÃO'), findsNothing);
    expect(find.byType(ParagraphText), findsWidgets);
    await t.tap(find.text('Mostrar tradução'));
    await settle(t);
    expect(find.text(ui.portuguese.toUpperCase()), findsOneWidget);
  });

  testWidgets('a story written for Postilla has no "Texto" row', (t) async {
    await openPage(t, await treno(t, license: 'LicenseRef-Postilla'));
    expect(find.text('TEXTO'), findsNothing);
    expect(find.text('LEITURA'), findsOneWidget);
  });

  testWidgets('no native translation: colophon row and a disabled button (TRA-10)', (t) async {
    await openPage(t, await treno(t, hasNative: false));
    expect(find.text('Ainda não existe em português'), findsOneWidget);
    await t.tap(find.text('Mostrar tradução'));
    await settle(t);
    expect(find.text(ui.portuguese.toUpperCase()), findsNothing);
    expect(find.bySemanticsLabel('Mostrar tradução'), findsOneWidget);
  });

  Offset sentenceWord(WidgetTester t, Paragraph p, int sentence) {
    final para = find.byWidgetPredicate((w) => w is ParagraphText && w.text == p.it);
    final box = t.renderObject<RenderParagraphBox>(para);
    return t.getTopLeft(para) + box.wordRect(p.words.indexWhere((x) => x.start >= p.itSents[sentence].start)).center;
  }

  Future<void> tall(WidgetTester t) async {
    t.view.physicalSize = const Size(402 * 3, 1600 * 3);
    await settle(t);
  }

  Future<String> marking(WidgetTester t, Offset at) async {
    t.takeAnnouncements();
    await t.tapAt(at);
    await settle(t);
    return t.takeAnnouncements().map((a) => a.message).join(' | ');
  }

  testWidgets('marking a sentence announces it in Italian with the translation closed, and in the other half\'s language beside it (ACE-03, ACE-05)', (t) async {
    final story = await treno(t);
    final p = (await t.runAsync(() => dbParagraphs(story.id)))!.first;
    String it(int s) => p.it.substring(p.itSents[s].start, p.itSents[s].end);
    String pt(int s) => p.pt.substring(p.ptSents[s].start, p.ptSents[s].end);
    await openPage(t, story);
    await tall(t);

    expect(await marking(t, sentenceWord(t, p, 1)), '${ui.paragraphN(1)}, 2. ${it(1)}');

    await t.tap(find.text('Mostrar tradução'));
    await settle(t);
    expect(await marking(t, sentenceWord(t, p, 0)), '${ui.paragraphN(1)}, 1. ${pt(0)}');
  });

  testWidgets('in a story with no translation, marking a sentence announces it in Italian (ACE-03, ACE-05, TRA-10)', (t) async {
    final story = await treno(t, hasNative: false);
    final p = (await t.runAsync(() => dbParagraphs(story.id)))!.first;
    await openPage(t, story);
    await tall(t);

    expect(await marking(t, sentenceWord(t, p, 1)), '${ui.paragraphN(1)}, 2. ${p.it.substring(p.itSents[1].start, p.itSents[1].end)}');
  });

  testWidgets('a story with no text shows the local error (LEI-16)', (t) async {
    const ghost = Story(id: StoryId('00000000-0000-0000-0000-000000000000'), title: 'Fantasma', subtitle: '', level: Level(1), genre: GenreId('viaggio'), words: 10);
    await openPage(t, ghost);
    expect(find.text('Não foi possível abrir esta história'), findsOneWidget);
    expect(find.text('Escolha outra na biblioteca.'), findsOneWidget);
    expect(find.text('Voltar à biblioteca'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsNothing);
    expect(find.text('Mostrar tradução'), findsNothing);
  });

  testWidgets('wait with the target here: "Ler sem tradução" opens target-only (BIB-12)', (t) async {
    await openPage(t, await treno(t), state: const IndexState(resync: true), nativeFile: false);
    expect(find.text('O português ainda está chegando'), findsOneWidget);
    expect(find.byType(ParagraphText), findsNothing);
    expect(find.text('Viagem · Trem'), findsOneWidget);
    await t.tap(find.text('Ler sem tradução'));
    await settle(t);
    expect(find.byType(ParagraphText), findsWidgets);
    await t.tap(find.text('Mostrar tradução'));
    await settle(t);
    expect(find.text(ui.portuguese.toUpperCase()), findsNothing);
  });

  testWidgets('wait with the target missing: story-level copy, only "Voltar à biblioteca"', (t) async {
    await openPage(t, await treno(t), state: const IndexState(resync: true), targetFile: false, nativeFile: false);
    expect(find.text('Esta história ainda está chegando'), findsOneWidget);
    expect(find.text('Você trocou de idioma. Quando os arquivos terminarem de baixar, ela abre sozinha.'), findsOneWidget);
    expect(find.text('Ler sem tradução'), findsNothing);
    expect(find.text('Voltar à biblioteca'), findsOneWidget);
  });

  testWidgets('choice page from a story: form, count, one row per lemma and class (LEI-02)', (t) async {
    const story = StoryContext(title: 'T', paragraph: 0, sentence: 'parte', hlStart: 0, hlEnd: 5, form: 'parte');
    await t.pumpWidget(const PostillaApp(
      home: ChoicePage(
        refs: [EntryRef('partire', 'verbo', 'verbo intransitivo'), EntryRef('parte', 'sostantivo', 'sostantivo femminile')],
        backLabel: 'Voltar à história',
        story: story,
      ),
    ));
    await settle(t);
    expect(find.text('Dicionário'), findsOneWidget);
    expect(find.text('Esta forma leva a duas palavras.'), findsOneWidget);
    expect(find.text('partire'), findsOneWidget);
    expect(find.text('verbo intransitivo'), findsOneWidget);
    expect(find.text('sostantivo femminile'), findsOneWidget);
  });

  testWidgets('each word is a screen reader button over the word, after a scroll, a text size change and a narrower screen (ACE-03)', (t) async {
    final sem = t.ensureSemantics();
    final size = settings.value.textSize;
    addTearDown(() => setReading(size: size));
    await openPage(t, await treno(t));
    final paras = (await t.runAsync(() => dbParagraphs(t.widget<ReaderPage>(find.byType(ReaderPage)).story.id)))!;
    final i = paras[1].words.indexWhere((w) => paras[1].it.substring(w.start, w.end) == 'serrande');
    final para = find.byWidgetPredicate((w) => w is ParagraphText && w.text == paras[1].it);
    final word = find.semantics.byLabel('serrande');
    await t.scrollUntilVisible(para, 200, scrollable: find.byType(Scrollable).first);
    await settle(t);

    // The word's node covers the word as painted.
    void expectOverWord() => expect(word.evaluate().single.rect, t.renderObject<RenderParagraphBox>(para).wordRect(i));
    expectOverWord();
    await t.drag(find.byType(Scrollable).first, const Offset(0, -100));
    await settle(t);
    expectOverWord();
    setReading(size: 4);
    await settle(t);
    expectOverWord();
    t.view.physicalSize = const Size(340 * 3, 874 * 3); // narrower: the lines break elsewhere
    await settle(t);
    expectOverWord();

    // Activated by the screen reader, it opens its entry.
    await t.ensureVisible(para);
    await settle(t);
    t.semantics.tap(word);
    await settle(t);
    expect(find.byType(EntryPage), findsOneWidget);
    expect(find.text('serranda'), findsWidgets);
    sem.dispose();
  });

  testWidgets('a sentence\'s capitalized first word opens its lowercase lemma: "La" is the article, not the abbreviation (ARQ-61)', (t) async {
    final sem = t.ensureSemantics();
    final all = (await t.runAsync(dbStories))!;
    await openPage(t, all.firstWhere((s) => s.title == 'La chiave sotto il vaso'));
    final paras = (await t.runAsync(() => dbParagraphs(t.widget<ReaderPage>(find.byType(ReaderPage)).story.id)))!;
    final (p, i) = [
      for (var p = 0; p < paras.length; p++)
        for (var i = 0; i < paras[p].words.length; i++)
          if (paras[p].it.substring(paras[p].words[i].start, paras[p].words[i].end) == 'La' && opensSentence(paras[p], i)) (p, i),
    ].first;
    final para = find.byWidgetPredicate((w) => w is ParagraphText && w.text == paras[p].it);
    await t.scrollUntilVisible(para, 200, scrollable: find.byType(Scrollable).first);
    await settle(t);
    final rect = t.renderObject<RenderParagraphBox>(para).wordRect(i);
    t.semantics.tap(find.semantics.byPredicate((n) => n.label == 'La' && n.rect == rect));
    await settle(t);
    expect(find.textContaining('abbreviazione'), findsNothing);
    expect(find.textContaining('articolo'), findsWidgets);
    sem.dispose();
  });

  testWidgets('every paragraph gets exactly its text\'s height, at every text size and width (ARQ-52)', (t) async {
    final size = settings.value.textSize;
    addTearDown(() => setReading(size: size));
    await openPage(t, await treno(t));
    await t.tap(find.text('Mostrar tradução'));
    await settle(t);
    // The list sizes each paragraph by a height measured before it is built; a wrong one would
    // squeeze or stretch the paragraph and its text would run into the next.
    Future<void> check(String when) async {
      for (final scroll in find.byType(Scrollable).evaluate().toList()) {
        for (var step = 0; step < 30; step++) {
          for (final e in find.byType(ParagraphText, skipOffstage: false).evaluate()) {
            final box = e.renderObject! as RenderParagraphBox;
            expect(box.size.height, box.getMinIntrinsicHeight(box.size.width), reason: '$when: ${(e.widget as ParagraphText).text.substring(0, 20)}');
          }
          final pos = (scroll as StatefulElement).state as ScrollableState;
          if (pos.position.pixels >= pos.position.maxScrollExtent) break;
          pos.position.jumpTo(min(pos.position.pixels + 200, pos.position.maxScrollExtent));
          await t.pump();
        }
        ((scroll as StatefulElement).state as ScrollableState).position.jumpTo(0);
        await t.pump();
      }
    }

    await check('default size');
    setReading(size: 4);
    await settle(t);
    await check('largest size');
    setReading(size: 0);
    await settle(t);
    await check('smallest size');
    t.view.physicalSize = const Size(340 * 3, 874 * 3);
    await settle(t);
    await check('narrower screen');
  });

  testWidgets('reading sheet updates text size across multiple steps, line spacing selector and sheet theme', (t) async {
    final prev = settings.value;
    addTearDown(() {
      setReading(size: prev.textSize, leading: prev.leading);
      setTheme(prev.theme);
    });
    setReading(size: 1, leading: 1);
    setTheme(ThemeMode.light);

    await openPage(t, await treno(t));
    await t.tap(find.bySemanticsLabel(ui.readingSettings));
    await settle(t);

    final dec = find.descendant(of: find.byType(ReadingControls), matching: find.text('A')).first;
    final inc = find.descendant(of: find.byType(ReadingControls), matching: find.text('A')).last;

    expect(settings.value.textSize, 1);
    await t.tap(inc);
    await settle(t);
    expect(settings.value.textSize, 2);
    await t.tap(inc);
    await settle(t);
    expect(settings.value.textSize, 3);
    await t.tap(inc);
    await settle(t);
    expect(settings.value.textSize, 4);

    await t.tap(dec);
    await settle(t);
    expect(settings.value.textSize, 3);
    await t.tap(dec);
    await settle(t);
    expect(settings.value.textSize, 2);

    Segmented seg(String label) => t.widget<Segmented>(
      find.byWidgetPredicate((w) => w is Segmented && w.label == label),
    );

    expect(seg(ui.lineSpacing).selected, 1);
    await t.tap(find.text(ui.loose));
    await settle(t);
    expect(settings.value.leading, 2);
    expect(seg(ui.lineSpacing).selected, 2);

    await t.tap(find.text(ui.compact));
    await settle(t);
    expect(settings.value.leading, 0);
    expect(seg(ui.lineSpacing).selected, 0);

    Material sheetMaterial() => t.widget<Material>(
      find.descendant(of: find.byType(BottomSheet), matching: find.byType(Material)).first,
    );

    expect(seg(ui.theme).selected, 0);
    expect(sheetMaterial().color, Tokens.light.bg);

    await t.tap(find.text(ui.dark));
    await settle(t);
    expect(settings.value.theme, ThemeMode.dark);
    expect(seg(ui.theme).selected, 1);
    expect(sheetMaterial().color, Tokens.darkTokens.bg);

    await t.tap(find.text(ui.light));
    await settle(t);
    expect(settings.value.theme, ThemeMode.light);
    expect(seg(ui.theme).selected, 0);
    expect(sheetMaterial().color, Tokens.light.bg);
  });
}

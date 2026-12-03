import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/library/card.dart';
import 'package:postilla/main.dart';
import 'package:postilla/reader/paragraph.dart';
import 'package:postilla/reader/reader.dart';
import 'package:postilla/settings/settings.dart';
import 'package:postilla/ui/icons.dart';
import 'package:postilla/ui/widgets.dart' show ListRow, SectionHeader;

import 'app_test.dart' show settle;
import 'content.dart';
import 'narration_test.dart' show FakePlayer, label, marked, treno;

const title = 'Il treno per Bologna';
const caffe = 'Un caffè al banco';
const chiave = 'La chiave sotto il vaso';
const trieste = 'Lettera da Trieste';
const end = 'FIM DA HISTÓRIA';

void main() {
  late FakePlayer player;
  late Directory dir;
  setUp(() async {
    dir = await openTestDbs();
    await loadSettings();
    player = FakePlayer()..install();
  });

  Future<void> app(WidgetTester t, {double width = 402, double height = 874}) async {
    t.view.physicalSize = Size(width * 3, height * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
  }

  Future<List<Paragraph>> open(WidgetTester t, [String name = title]) async {
    await t.enterText(find.byType(TextField), name.toLowerCase());
    await settle(t);
    await t.tap(find.text(name));
    await settle(t);
    final story = t.widget<ReaderPage>(find.byType(ReaderPage)).story;
    return (await t.runAsync(() => dbParagraphs(story.id)))!;
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await settle(t);
  }

  Finder pane() => find.descendant(of: find.byType(ReaderPage), matching: find.byType(Scrollable)).first;

  double offset(WidgetTester t) => t.state<ScrollableState>(pane()).position.pixels;

  Future<void> scroll(WidgetTester t, double dy) async {
    final g = await t.startGesture(t.getCenter(pane()));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(Offset(0, dy / 10));
      await t.pump(const Duration(milliseconds: 16));
    }
    await t.pump(const Duration(milliseconds: 200));
    await g.up();
    await settle(t);
  }

  Future<void> scrollToEnd(WidgetTester t) async {
    for (var i = 0; i < 30 && find.text(end).evaluate().isEmpty; i++) {
      await scroll(t, -800);
    }
    await scroll(t, -800);
  }

  int atLine(WidgetTester t, List<Paragraph> paras) {
    final line = t.getTopLeft(pane()).dy + 24.5;
    var at = -1;
    for (final e in find.byType(ParagraphText).evaluate()) {
      final w = e.widget as ParagraphText;
      final p = paras.indexWhere((x) => x.it == w.text);
      if (w.locale.languageCode == 'it' && p >= 0 && (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy <= line) {
        at = max(at, p);
      }
    }
    return at;
  }

  int percent(List<Paragraph> paras, int p, int s) {
    var before = s, all = 0;
    for (var i = 0; i < paras.length; i++) {
      if (i < p) before += paras[i].itSents.length;
      all += paras[i].itSents.length;
    }
    return min(99, before * 100 ~/ all);
  }

  (List<(int, int)>, List<int>) sentences(List<Paragraph> paras) {
    final order = [
      for (var p = 0; p < paras.length; p++)
        for (var s = 0; s < paras[p].times.length; s++) (p, s),
    ];
    return (order, [for (final (p, s) in order) paras[p].times[s].$1]);
  }

  Finder card([String name = title]) => find.ancestor(of: find.text(name), matching: find.byType(StoryCard));
  Finder inCard(Finder f, [String name = title]) => find.descendant(of: card(name), matching: f);
  Finder line(Finder of) => find.descendant(of: of, matching: find.byType(FractionallySizedBox));
  Finder check() => find.byWidgetPredicate((w) => w is Glyph && w.glyph == Glyphs.check);

  Future<void> more(WidgetTester t, String action) async {
    await t.tap(label('Mais opções'));
    await settle(t);
    await t.tap(find.text(action));
    await settle(t);
  }

  Future<void> tapSentence(WidgetTester t, List<Paragraph> paras, int p, int s) async {
    final para = find.byWidgetPredicate((w) => w is ParagraphText && w.text == paras[p].it);
    final box = t.renderObject<RenderParagraphBox>(para);
    final word = paras[p].words.indexWhere((w) => w.start >= paras[p].itSents[s].start);
    await t.tapAt(t.getTopLeft(para) + box.wordRect(word).center);
    await settle(t);
  }

  testWidgets('a scroll saves each paragraph that reaches the reading line: the card shows its percentage and the story reopens there', (t) async {
    await app(t);
    final paras = await open(t);
    await back(t);
    expect(inCard(find.textContaining('%')), findsNothing, reason: 'opening alone saves nothing');
    expect(line(card()), findsNothing);

    await t.tap(find.text(title));
    await settle(t);
    await scroll(t, -1000);
    final p = atLine(t, paras);
    expect(p, greaterThan(0));
    await back(t);
    final n = percent(paras, p, 0);
    expect(inCard(find.text('$n%')), findsOneWidget);
    expect(t.widget<FractionallySizedBox>(line(card())).widthFactor, n / 100);

    await t.tap(find.text(title));
    await settle(t);
    expect(atLine(t, paras), p);
  });

  testWidgets('a story whose paragraphs vary in length reopens at its saved paragraph, and a scroll there saves it', (t) async {
    await app(t, width: 600);
    final paras = await open(t, trieste);
    final story = t.widget<ReaderPage>(find.byType(ReaderPage)).story;
    await back(t);
    await t.runAsync(() => dbProgressSet(story.id, const Progress(paragraph: 10, openedAt: 1)));
    await t.tap(find.text(trieste));
    await settle(t);
    expect(atLine(t, paras), 10);
    await scroll(t, -20);
    await back(t);
    expect(inCard(find.text('${percent(paras, 10, 0)}%'), trieste), findsOneWidget);
  });

  testWidgets('the narration length joins the reading time on its line, so a story reopened at its saved paragraph stays there when its narration loads', (t) async {
    await app(t, width: 600);
    final paras = await open(t);
    final story = t.widget<ReaderPage>(find.byType(ReaderPage)).story;
    await back(t);
    await t.runAsync(() => dbProgressSet(story.id, const Progress(paragraph: 3, openedAt: 1)));
    player.prepared = Completer<void>();
    await t.tap(find.text(title));
    await settle(t);
    expect(find.textContaining('narração de', skipOffstage: false), findsNothing);
    final para = find.byWidgetPredicate((w) => w is ParagraphText && w.text == paras[3].it);
    final top = t.getTopLeft(para).dy;
    player.prepared!.complete();
    await settle(t);
    expect(find.textContaining('narração de', skipOffstage: false), findsOneWidget);
    expect(t.getTopLeft(para).dy, top);
  });

  testWidgets('"Marcar como lida" from the title page reaches the end when paragraph lengths vary', (t) async {
    final sem = t.ensureSemantics();
    await app(t, width: 600);
    await open(t, trieste);
    await more(t, 'Marcar como lida');
    expect(find.text(end), findsOneWidget);
    sem.dispose();
  });

  testWidgets('leaving the Reader while the text still moves keeps the paragraph it reached', (t) async {
    await app(t);
    final paras = await open(t, chiave);
    await t.fling(pane(), const Offset(0, -600), 4000);
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(t.state<ScrollableState>(pane()).position.isScrollingNotifier.value, isTrue, reason: 'the text still moves');
    final p = atLine(t, paras);
    expect(p, greaterThan(0));
    await back(t);
    final shown = inCard(find.textContaining('%'), chiave);
    expect(shown, findsOneWidget, reason: 'the progress is saved');
    expect(int.parse(t.widget<Text>(shown).data!.replaceAll('%', '')), greaterThanOrEqualTo(percent(paras, p, 0)));
  });

  testWidgets('after a tap marks a sentence, the dock line follows the paragraph on the reading line while the finger still drags', (t) async {
    await app(t);
    final paras = await open(t);
    await tapSentence(t, paras, 0, 1);
    final g = await t.startGesture(t.getCenter(pane()));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -100));
      await t.pump(const Duration(milliseconds: 16));
    }
    final p = atLine(t, paras);
    expect(p, greaterThan(0));
    expect(t.widget<FractionallySizedBox>(line(find.byType(ReaderPage))).widthFactor, percent(paras, p, 0) / 100);
    await g.up();
    await settle(t);
  });

  testWidgets('the sentence the narration marks is the progress: the story reopens with it marked and Play goes on from its start', (t) async {
    final sem = t.ensureSemantics();
    await app(t);
    final paras = await open(t);
    final (order, starts) = sentences(paras);
    await t.tap(label('Ouvir narração a partir daqui'));
    await settle(t);
    player.pos = starts[3] + 50;
    player.at(player.pos);
    await settle(t);
    await t.tap(label('Pausar narração'));
    await settle(t);
    await back(t);
    final (p, s) = order[3];
    expect(inCard(find.text('${percent(paras, p, s)}%')), findsOneWidget);

    await t.tap(find.text(title));
    await settle(t);
    expect(marked(t, paras, order), 3);
    player.calls.clear();
    await t.tap(label('Continuar narração'));
    await settle(t);
    expect(player.calls, containsAllInOrder(['seek ${starts[3]}', 'play']));
    sem.dispose();
  });

  testWidgets('a tap marks the sentence Play starts from, and it is the progress', (t) async {
    final sem = t.ensureSemantics();
    await app(t);
    final paras = await open(t);
    final (order, _) = sentences(paras);
    await tapSentence(t, paras, 0, 1);
    final g = marked(t, paras, order);
    expect(g, 1);
    await back(t);
    final (p, s) = order[g];
    expect(inCard(find.text('${percent(paras, p, s)}%')), findsOneWidget);

    await t.tap(find.text(title));
    await settle(t);
    expect(marked(t, paras, order), g);
    expect(label('Continuar narração'), findsOneWidget);
    sem.dispose();
  });

  testWidgets('without the narration on the device a tap only marks: nothing is saved', (t) async {
    Directory('${dir.path}/audio/$treno').deleteSync(recursive: true);
    await app(t);
    final paras = await open(t);
    await tapSentence(t, paras, 0, 1);
    expect(find.byWidgetPredicate((w) => w is ParagraphText && w.locale.languageCode == 'it' && w.marks.sentence == 1), findsOneWidget);
    await back(t);
    expect(inCard(find.textContaining('%')), findsNothing);
  });

  testWidgets('a scroll that brings the end block fully on screen makes the story "Lida"; that session saves nothing more, and the story reopens at the title page', (t) async {
    final sem = t.ensureSemantics();
    await app(t);
    final paras = await open(t);
    await scrollToEnd(t);
    final last = paras.length - 1, s = paras[last].itSents.length - 1;
    await tapSentence(t, paras, last, s);
    expect(find.byWidgetPredicate((w) => w is ParagraphText && w.text == paras[last].it && w.marks.sentence == s), findsOneWidget);
    await scroll(t, 700);
    await back(t);
    expect(inCard(find.text('Lida')), findsOneWidget);
    expect(inCard(check()), findsOneWidget);
    expect(line(card()), findsNothing);

    await t.tap(find.text(title));
    await settle(t);
    expect(offset(t), 0);
    expect(label('Ouvir narração a partir daqui'), findsOneWidget, reason: 'nothing is marked');
    sem.dispose();
  });

  testWidgets('a completed story reopened is in progress again from its first saved progress, in "Continuar lendo", and "Lida" again at its end', (t) async {
    await app(t);
    final paras = await open(t);
    await scrollToEnd(t);
    await back(t);
    expect(inCard(find.text('Lida')), findsOneWidget);

    await t.tap(find.text(title));
    await settle(t);
    await scroll(t, -600);
    final p = atLine(t, paras);
    await back(t);
    expect(inCard(find.text('Lida')), findsNothing);
    expect(inCard(find.text('${percent(paras, p, 0)}%')), findsOneWidget);
    await t.enterText(find.byType(TextField), '');
    await settle(t);
    expect(find.descendant(of: find.byType(ContinueCard), matching: find.text(title)), findsOneWidget);

    await t.tap(find.text(title));
    await settle(t);
    await scrollToEnd(t);
    await back(t);
    await t.enterText(find.byType(TextField), title.toLowerCase());
    await settle(t);
    expect(inCard(find.text('Lida')), findsOneWidget);
  });

  testWidgets('the narration reaching its end makes the story "Lida"', (t) async {
    final sem = t.ensureSemantics();
    await app(t);
    await open(t);
    await t.tap(label('Ouvir narração a partir daqui'));
    await settle(t);
    player.pos = 41924;
    player.sink?.success({'position': 41924, 'playing': false, 'ended': true});
    await settle(t);
    await back(t);
    expect(inCard(find.text('Lida')), findsOneWidget);
    sem.dispose();
  });

  testWidgets('"Marcar como lida" scrolls to the end and makes the story "Lida"; on a read story it does nothing', (t) async {
    final sem = t.ensureSemantics();
    await app(t);
    await open(t);
    await scroll(t, -500);
    await more(t, 'Marcar como lida');
    expect(find.text(end), findsOneWidget);

    await more(t, 'Marcar como lida');
    expect(find.text('Recomeçar do início'), findsOneWidget, reason: 'the disabled row leaves the sheet open');
    await t.binding.handlePopRoute();
    await settle(t);
    await back(t);
    expect(inCard(find.text('Lida')), findsOneWidget);
    sem.dispose();
  });

  testWidgets('"Recomeçar do início" goes back to the title page and a read story is in progress again, at 0%', (t) async {
    final sem = t.ensureSemantics();
    await app(t);
    await open(t);
    await more(t, 'Marcar como lida');
    await more(t, 'Recomeçar do início');
    expect(offset(t), 0);
    await back(t);
    expect(inCard(find.text('0%')), findsOneWidget);
    expect(inCard(find.text('Lida')), findsNothing);
    expect(t.widget<FractionallySizedBox>(line(card())).widthFactor, 0);
    sem.dispose();
  });

  testWidgets('after the end, "Recomeçar do início" makes that session save again', (t) async {
    final sem = t.ensureSemantics();
    await app(t);
    final paras = await open(t);
    await scrollToEnd(t);
    await more(t, 'Recomeçar do início');
    await scroll(t, -500);
    final p = atLine(t, paras);
    await back(t);
    expect(inCard(find.text('${percent(paras, p, 0)}%')), findsOneWidget);
    sem.dispose();
  });

  testWidgets('"Continuar lendo" holds the story in progress opened last, out of the list, and goes away with a search', (t) async {
    await app(t);
    int count() => int.parse(t
        .widgetList<Text>(find.descendant(of: find.byType(SectionHeader), matching: find.byType(Text)))
        .map((w) => w.data ?? '')
        .firstWhere((d) => int.tryParse(d) != null));
    final all = count();
    expect(find.byType(ContinueCard), findsNothing);

    await open(t);
    await scroll(t, -500);
    await back(t);
    await open(t, caffe);
    await scroll(t, -300);
    await back(t);
    await t.enterText(find.byType(TextField), '');
    await settle(t);
    expect(find.descendant(of: find.byType(ContinueCard), matching: find.text(caffe)), findsOneWidget);
    expect(count(), all - 1);

    await open(t);
    await back(t);
    await t.enterText(find.byType(TextField), '');
    await settle(t);
    expect(find.descendant(of: find.byType(ContinueCard), matching: find.text(title)), findsOneWidget);

    await t.enterText(find.byType(TextField), 'caffe');
    await settle(t);
    expect(find.byType(ContinueCard), findsNothing);
    expect(card(caffe), findsOneWidget);
  });

  testWidgets('a read story never takes "Continuar lendo"', (t) async {
    final sem = t.ensureSemantics();
    await app(t);
    await open(t);
    await more(t, 'Marcar como lida');
    await back(t);
    await t.enterText(find.byType(TextField), '');
    await settle(t);
    expect(find.byType(ContinueCard), findsNothing);
    sem.dispose();
  });

  testWidgets('a story republished shorter reopens on its last paragraph and sentence', (t) async {
    await t.runAsync(() => dbProgressSet(
          const StoryId(treno),
          const Progress(paragraph: 999, sentence: 99, ordinal: 5000, sentences: 9000, openedAt: 1),
        ));
    await app(t);
    final paras = await open(t);
    await back(t);
    final last = paras.length - 1;
    expect(inCard(find.text('${percent(paras, last, paras[last].itSents.length - 1)}%')), findsOneWidget);
  });

  testWidgets('Ajustes shows or hides the bar and the percentage in the Library and in the Reader, and keeps the choice', (t) async {
    final sem = t.ensureSemantics();
    await app(t, height: 1400);
    final paras = await open(t);
    expect(find.textContaining('% lido'), findsNothing, reason: 'the Reader\'s percentage starts hidden');
    expect(line(find.byType(ReaderPage)), findsOneWidget);
    await scroll(t, -600);
    final n = percent(paras, atLine(t, paras), 0);
    await back(t);
    expect(inCard(find.text('$n%')), findsOneWidget);
    expect(line(card()), findsOneWidget);

    await t.tap(find.text('Ajustes').last);
    await settle(t);
    await t.tap(find.widgetWithText(ListRow, 'Biblioteca'));
    await settle(t);
    await t.tap(find.text('Esconder').first);
    await settle(t);
    await t.tap(find.text('Esconder').last);
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    await t.tap(find.text('Leitura'));
    await settle(t);
    await t.scrollUntilVisible(find.text('Esconder').last, 200, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('Esconder').first);
    await settle(t);
    await t.tap(find.text('Mostrar').last);
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    await t.tap(find.text('Biblioteca').last);
    await settle(t);
    expect(inCard(find.text('$n%')), findsNothing);
    expect(find.bySemanticsLabel('$n% lido'), findsNothing);
    expect(line(card()), findsNothing);

    await t.tap(find.text(title));
    await settle(t);
    expect(find.text('$n% lido'), findsOneWidget);
    expect(line(find.byType(ReaderPage)), findsNothing);

    await t.runAsync(() async {
      applySettings(const Settings());
      await loadSettings();
    });
    expect(
      (settings.value.libraryBar, settings.value.libraryPct, settings.value.readerBar, settings.value.readerPct),
      (false, false, false, true),
    );
    sem.dispose();
  });

  testWidgets('on a narrow screen with the transport the dock drops "lido", then the number, and keeps its name', (t) async {
    final sem = t.ensureSemantics();
    setProgressView(readerPct: true);
    await app(t);
    await open(t);
    expect(find.text('0% lido'), findsOneWidget);
    t.view.physicalSize = const Size(370 * 3, 874 * 3);
    await settle(t);
    expect(find.text('0%'), findsOneWidget);
    expect(label('0% lido'), findsOneWidget);
    t.view.physicalSize = const Size(350 * 3, 874 * 3);
    await settle(t);
    expect(find.text('0%'), findsNothing);
    expect(label('0% lido'), findsOneWidget);
    sem.dispose();
  });
}

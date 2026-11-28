// Narration playback (LEI-14, LEI-15, ARQ-28) in the real Reader on a seeded story, whose
// narration the seed installed. The `audio` platform channel is the system boundary: a fake
// records the calls and sends positions back, as ExoPlayer and AVAudioPlayer would.
import 'dart:io';

import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/dictionary/dictionary.dart';
import 'package:postilla/main.dart';
import 'package:postilla/reader/narration.dart';
import 'package:postilla/reader/paragraph.dart';
import 'package:postilla/reader/reader.dart';
import 'package:postilla/settings/settings.dart';
import 'package:postilla/strings.dart';
import 'package:postilla/ui/widgets.dart' show ListRow;

import 'app_test.dart' show settle;
import 'content.dart';

const treno = 'd0159518-99cc-46f0-bef2-b5b6f6f9a76d';

/// The fake player: the calls it got, and the sink positions go back through. Like the native
/// side (AudioChannel.kt, AudioChannel.swift) it is one player for the whole app with one event
/// sink: `load` replaces what it holds, `stop` unloads it (`play` does nothing until the next
/// `load`), and a cancelled event stream drops the sink. It keeps a position like the real
/// ones: `seek` sets it, `play` and `pause` start and stop it, `position` reports it, and
/// `advance` moves it while playing, sending the events ExoPlayer and AVAudioEngine send.
class FakePlayer {
  final calls = <String>[];
  MockStreamHandlerEventSink? sink;
  int pos = 0;
  bool playing = false;
  String loaded = ''; // the file the player holds; '' once stopped

  void install() {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('postilla/audio'), (call) async {
      final ms = (call.arguments as Map?)?['ms'];
      calls.add(ms == null ? call.method : '${call.method} $ms');
      switch (call.method) {
        case 'load':
          loaded = (call.arguments as Map)['path'] as String;
          pos = 0;
          playing = false;
          return 41924;
        case 'seek':
          pos = ms as int;
        case 'play':
          playing = loaded.isNotEmpty;
        case 'pause':
          playing = false;
        case 'stop':
          loaded = '';
          pos = 0;
          playing = false;
          return null;
        case 'position':
          return pos;
      }
      _send();
      return null;
    });
    m.setMockStreamHandler(const EventChannel('postilla/audio/events'), MockStreamHandler.inline(onListen: (_, s) {
      sink = s;
    }, onCancel: (_) => sink = null));
  }

  void at(int ms, {bool playing = true}) => sink?.success({'position': ms, 'playing': playing, 'ended': false});

  void _send() => sink?.success({'position': pos, 'playing': playing, 'ended': false});

  /// The sound moves on `ms` while it plays.
  void advance(int ms) {
    if (!playing) return;
    pos += ms;
    _send();
  }
}

/// The marked sentence in reading order (`order` lists every sentence's paragraph and index),
/// or -1: the Italian paragraph whose mark is set.
int marked(WidgetTester t, List<Paragraph> paras, List<(int, int)> order) {
  // Every built paragraph, on screen or just past it (only those near the screen are built).
  for (final e in find.byType(ParagraphText, skipOffstage: false).evaluate()) {
    final w = e.widget as ParagraphText;
    if (w.locale.languageCode != 'it' || w.marks.sentence < 0) continue;
    return order.indexOf((paras.indexWhere((p) => p.it == w.text), w.marks.sentence));
  }
  return -1;
}

/// The sentence mark of each Italian paragraph on screen.
List<int> marks(WidgetTester t) => [
      for (final e in find.byType(ParagraphText, skipOffstage: false).evaluate())
        if ((e.widget as ParagraphText).locale.languageCode == 'it') (e.widget as ParagraphText).marks.sentence,
    ];

Finder label(String l) => find.bySemanticsLabel(l);

void main() {
  late FakePlayer player;
  late Directory dir;
  setUp(() async {
    dir = await openTestDbs();
    await loadSettings();
    player = FakePlayer()..install();
  });

  Future<List<Paragraph>> openTreno(WidgetTester t) async {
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
    return (await t.runAsync(() => dbParagraphs(const StoryId(treno))))!;
  }

  testWidgets('the transport shows whole once the narration is loaded; before Play nothing is marked', (t) async {
    final s = t.ensureSemantics();
    await openTreno(t);
    expect(player.calls.first, 'load');
    expect(label('Ouvir narração a partir daqui'), findsOneWidget);
    expect(label('Frase anterior'), findsOneWidget);
    expect(label('Ouvir de novo'), findsOneWidget);
    // Both side buttons are off before the first Play.
    expect(t.getSemantics(label('Ouvir de novo')).flagsCollection.isEnabled, Tristate.isFalse);
    expect(marks(t).every((m) => m == -1), isTrue);
    // The colophon says how long the narration is, now that it is here (LEI-13).
    expect(find.text('narração de 0:41'), findsOneWidget);
    s.dispose();
  });

  testWidgets('Play starts at the top paragraph; the sentence being read is marked; Pause keeps the mark', (t) async {
    final s = t.ensureSemantics();
    final paras = await openTreno(t);
    await t.tap(label('Ouvir narração a partir daqui'));
    await settle(t);
    expect(player.calls, containsAllInOrder(['seek ${paras[0].times[0].$1}', 'play']));

    // The player reads the second sentence: it is marked.
    player.at(paras[0].times[1].$1 + 50);
    await settle(t);
    expect(marks(t).first, 1);
    expect(label('Pausar narração'), findsOneWidget);

    await t.tap(label('Pausar narração'));
    player.at(paras[0].times[1].$1 + 60, playing: false);
    await settle(t);
    expect(player.calls.last, 'pause');
    expect(marks(t).first, 1, reason: 'the mark stays: it is what "Ouvir de novo" plays');
    expect(label('Continuar narração'), findsOneWidget);

    // "Ouvir de novo" plays the marked sentence from its start; "Frase anterior" the one before.
    await t.tap(label('Ouvir de novo'));
    await settle(t);
    expect(player.calls, containsAllInOrder(['seek ${paras[0].times[1].$1}', 'play']));
    await t.tap(label('Frase anterior'));
    await settle(t);
    expect(player.calls, containsAllInOrder(['seek ${paras[0].times[0].$1}', 'play']));
    s.dispose();
  });

  // The sound against the text: what the player plays must always be what the text marks.

  /// Every sentence of the story in reading order: (paragraph, sentence), and its start_ms.
  (List<(int, int)>, List<int>) sentencesOf(List<Paragraph> paras) {
    final order = [
      for (var p = 0; p < paras.length; p++)
        for (var s = 0; s < paras[p].times.length; s++) (p, s),
    ];
    return (order, [for (final (p, s) in order) paras[p].times[s].$1]);
  }

  /// Delivers the player's last event to the Reader (channel messages travel on real async time,
  /// which `pump` alone does not run) and draws the frame.
  Future<void> heard(WidgetTester t) async {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump();
  }

  /// Lets the sound play `ms` in 100 ms steps; at every step the marked sentence is the one whose
  /// time holds the player's position.
  Future<void> heardIsMarked(WidgetTester t, FakePlayer player, List<Paragraph> paras, int ms) async {
    final (order, starts) = sentencesOf(paras);
    for (var i = 0; i < ms ~/ 100; i++) {
      player.advance(100);
      await heard(t);
      expect(marked(t, paras, order), sentenceAt(starts, player.pos), reason: 'mark vs sound at ${player.pos} ms');
    }
  }

  /// Plays from the start until the player is inside sentence `g`.
  Future<void> playInto(WidgetTester t, FakePlayer player, List<Paragraph> paras, int g) async {
    final (order, starts) = sentencesOf(paras);
    await t.tap(label('Ouvir narração a partir daqui'));
    await settle(t);
    while (sentenceAt(starts, player.pos) < g) {
      player.advance(100);
      await heard(t);
    }
    player.advance(300); // into the sentence, past its start
    await settle(t);
    expect(marked(t, paras, order), g);
  }

  testWidgets('"Ouvir de novo" plays the marked sentence from its start, and the mark follows the sound', (t) async {
    final s = t.ensureSemantics();
    final paras = await openTreno(t);
    final (order, starts) = sentencesOf(paras);
    await playInto(t, player, paras, 2);

    await t.tap(label('Ouvir de novo'));
    await settle(t);
    expect(player.pos, starts[2], reason: 'the sound goes back to the start of the marked sentence');
    expect(player.playing, isTrue);
    expect(marked(t, paras, order), 2, reason: 'the mark stays on it');
    // On into the next paragraph: every step, the text marks what is heard.
    await heardIsMarked(t, player, paras, starts[4] + 500 - starts[2]);
    expect(marked(t, paras, order), greaterThanOrEqualTo(4));

    // Paused, it plays the same sentence again from its start.
    final m = marked(t, paras, order);
    await t.tap(label('Pausar narração'));
    await settle(t);
    player.advance(1000); // nothing moves while paused
    await t.tap(label('Ouvir de novo'));
    await settle(t);
    expect((player.pos, player.playing, marked(t, paras, order)), (starts[m], true, m));
    await heardIsMarked(t, player, paras, 1500);
    s.dispose();
  });

  testWidgets('"Frase anterior" plays the sentence before the marked one, across paragraphs, and the mark follows the sound', (t) async {
    final s = t.ensureSemantics();
    final paras = await openTreno(t);
    final (order, starts) = sentencesOf(paras);
    // The first sentence of the second paragraph: the one before is the last of the first.
    final g = order.indexOf((1, 0));
    await playInto(t, player, paras, g);

    await t.tap(label('Frase anterior'));
    await settle(t);
    expect(player.pos, starts[g - 1], reason: 'the sound goes to the start of the sentence before');
    expect(order[marked(t, paras, order)], (0, paras[0].times.length - 1), reason: 'the mark moves back across the paragraph');
    await heardIsMarked(t, player, paras, 1500);

    // Back again and again, down to the story's first sentence, where it turns off.
    while (marked(t, paras, order) > 0) {
      final m = marked(t, paras, order);
      await t.tap(label('Frase anterior'));
      await settle(t);
      expect((player.pos, marked(t, paras, order)), (starts[m - 1], m - 1));
    }
    expect(t.getSemantics(label('Frase anterior')).flagsCollection.isEnabled, Tristate.isFalse);
    await heardIsMarked(t, player, paras, 1000);
    s.dispose();
  });

  testWidgets('a long press on a word pauses and opens the entry; leaving the Reader stops playback', (t) async {
    final s = t.ensureSemantics();
    final paras = await openTreno(t);
    await t.tap(label('Ouvir narração a partir daqui'));
    player.at(paras[0].times[0].$1 + 10);
    await settle(t);

    final para = find.byType(ParagraphText).first;
    final box = t.renderObject<RenderParagraphBox>(para);
    await t.longPressAt(t.getTopLeft(para) + box.wordRect(0).center);
    await settle(t);
    expect(player.calls, contains('pause'));

    // Back from the entry, then from the Reader (the system back).
    await t.binding.handlePopRoute();
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(ReaderPage), findsNothing);
    expect(player.calls.last, 'stop');
    s.dispose();
  });

  testWidgets('the app leaving the foreground pauses (LEI-15, §11 #31)', (t) async {
    final s = t.ensureSemantics();
    final paras = await openTreno(t);
    await t.tap(label('Ouvir narração a partir daqui'));
    player.at(paras[0].times[0].$1 + 10);
    await settle(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await settle(t);
    expect(player.calls.last, 'pause');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    s.dispose();
  });

  testWidgets('a narrated story whose audio is not on the device shows no trace of narration (LEI-14)', (t) async {
    Directory('${dir.path}/audio/$treno').deleteSync(recursive: true);
    final s = t.ensureSemantics();
    await openTreno(t);
    expect(player.calls, isNot(contains('load')));
    expect(label('Ouvir narração a partir daqui'), findsNothing);
    expect(find.textContaining('narração de'), findsNothing);
    s.dispose();
  });
  // One Reader after another (LEI-10, LEI-15): the one that leaves must not stop the next one's
  // narration or cut its position events; every Reader opens with a fresh transport and plays its
  // own story.

  /// The Reader on top: its story and its paragraphs.
  Future<(Story, List<Paragraph>)> top(WidgetTester t) async {
    final story = t.widget<ReaderPage>(find.byType(ReaderPage)).story;
    return (story, (await t.runAsync(() => dbParagraphs(story.id)))!);
  }

  /// A Reader that just opened: the transport on Play, both side buttons off, nothing marked,
  /// nothing playing.
  void expectFresh(WidgetTester t, FakePlayer player) {
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(label('Ouvir narração a partir daqui'), findsOneWidget);
    expect(label('Pausar narração'), findsNothing);
    expect(t.getSemantics(label('Ouvir de novo')).flagsCollection.isEnabled, Tristate.isFalse);
    expect(t.getSemantics(label('Frase anterior')).flagsCollection.isEnabled, Tristate.isFalse);
    expect(marks(t).every((m) => m == -1), isTrue);
    expect(player.playing, isFalse);
  }

  /// Play: the player holds this story's narration and plays from its first sentence, and the
  /// mark follows the sound for 2 s.
  Future<void> expectPlays(WidgetTester t, FakePlayer player, Story story, List<Paragraph> paras) async {
    await t.tap(label('Ouvir narração a partir daqui'));
    await settle(t);
    expect(player.loaded, contains(story.id.v), reason: 'the player holds ${story.title}');
    expect((player.pos, player.playing), (paras[0].times[0].$1, true), reason: '${story.title} plays from its start');
    await heardIsMarked(t, player, paras, 2000);
    expect(label('Pausar narração'), findsOneWidget);
  }

  /// The end card's "Próxima história", while the current story plays.
  Future<Story> playThenNext(WidgetTester t, FakePlayer player) async {
    final first = t.widget<ReaderPage>(find.byType(ReaderPage));
    await t.tap(label('Ouvir narração a partir daqui'));
    await settle(t);
    player.advance(500);
    final next = nextStory(first.story, first.catalog);
    expect(next.audioMs, greaterThan(0), reason: 'the recommended story is narrated');
    // The end card is built only once it nears the screen (ARQ-52).
    await t.scrollUntilVisible(find.text('Começar a ler'), 300, scrollable: find.byType(Scrollable).first);
    await settle(t);
    await t.tap(find.text('Começar a ler').last);
    await settle(t);
    expect(t.widget<ReaderPage>(find.byType(ReaderPage)).story.id, next.id);
    return next;
  }

  /// The production seed alone: every story in the catalogue has its text and narration here,
  /// so "Próxima história" leads to a narrated one.
  Future<void> seedOnly(WidgetTester t) => t.runAsync(() async {
        await openTestDbs(fixture: false);
        await applyTestSeed();
      });

  testWidgets('the story "Próxima história" opens plays its narration; the translation and the highlight work', (t) async {
    final s = t.ensureSemantics();
    await seedOnly(t);
    await openTreno(t);
    await playThenNext(t, player);
    final (story, paras) = await top(t);
    expectFresh(t, player);
    await expectPlays(t, player, story, paras);

    // The translation opens while it plays; the mark stays and keeps following the sound.
    final (order, _) = sentencesOf(paras);
    final m = marked(t, paras, order);
    await t.tap(find.text('Mostrar tradução'));
    await settle(t);
    expect(find.text(ui.portuguese.toUpperCase()), findsOneWidget);
    expect(player.playing, isTrue, reason: 'the translation does not stop the narration');
    expect(marked(t, paras, order), m, reason: 'opening the translation keeps the mark');
    await heardIsMarked(t, player, paras, 1000);

    // A long press on a word highlights it, pauses and opens the entry.
    // The first Italian word a finger can reach, past the title page.
    await t.dragFrom(const Offset(200, 300), const Offset(0, -300));
    await settle(t);
    final italian = find.byWidgetPredicate((w) => w is ParagraphText && w.locale.languageCode == 'it');
    Finder? para;
    var (word, at) = (-1, Offset.zero);
    for (var i = 0; i < italian.evaluate().length && para == null; i++) {
      final box = t.renderObject<RenderParagraphBox>(italian.at(i));
      final words = paras.firstWhere((x) => x.it == t.widget<ParagraphText>(italian.at(i)).text).words.length;
      for (var w = 0; w < words; w++) {
        final c = t.getTopLeft(italian.at(i)) + box.wordRect(w).center;
        if (t.hitTestOnBinding(c).path.any((e) => e.target == box)) {
          (para, word, at) = (italian.at(i), w, c);
          break;
        }
      }
    }
    expect(para, isNotNull, reason: 'an Italian word on screen');
    await t.longPressAt(at);
    await t.pump();
    expect(t.widget<ParagraphText>(para!).marks.selStart, word, reason: 'the pressed word is highlighted');
    await settle(t);
    expect(find.byWidgetPredicate((w) => w is EntryPage || w is ChoicePage), findsOneWidget, reason: 'the entry opens');
    expect(player.playing, isFalse, reason: 'opening a word pauses the narration');
    s.dispose();
  });

  testWidgets('back to the Library while it plays, another story opens fresh and plays its own narration', (t) async {
    final s = t.ensureSemantics();
    await seedOnly(t);
    await openTreno(t);
    final next = await playThenNext(t, player);
    await t.tap(label('Ouvir narração a partir daqui'));
    await settle(t);
    player.advance(800);
    await settle(t);

    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(ReaderPage), findsNothing);
    expect(player.playing, isFalse, reason: 'leaving the Reader stops playback');

    final third = (await t.runAsync(dbStories))!.firstWhere((x) => x.audioMs > 0 && x.id.v != treno && x.id != next.id);
    await t.enterText(find.byType(TextField), third.title);
    await settle(t);
    await t.tap(find.text(third.title).last);
    await settle(t);
    final (story, paras) = await top(t);
    expect(story.id, third.id);
    expectFresh(t, player);
    await expectPlays(t, player, story, paras);
    s.dispose();
  });

  // Gestures (LEI-02, LEI-03, LEI-05, AJU-09, DIC-06, DIC-08, DIC-11; ADR 0006).

  Offset sentenceWord(WidgetTester t, Paragraph p, int sentence) {
    final para = find.byWidgetPredicate((w) => w is ParagraphText && w.text == p.it);
    final box = t.renderObject<RenderParagraphBox>(para);
    return t.getTopLeft(para) + box.wordRect(p.words.indexWhere((x) => x.start >= p.itSents[sentence].start)).center;
  }

  Offset namedWord(WidgetTester t, Paragraph p, String word) {
    final para = find.byWidgetPredicate((w) => w is ParagraphText && w.text == p.it);
    final box = t.renderObject<RenderParagraphBox>(para);
    return t.getTopLeft(para) + box.wordRect(p.words.indexWhere((x) => p.it.substring(x.start, x.end) == word)).center;
  }

  testWidgets('a tap marks the sentence and never opens the entry; a second tap unmarks it; Play starts from the marked one', (t) async {
    final s = t.ensureSemantics();
    final paras = await openTreno(t);
    await t.tapAt(sentenceWord(t, paras[0], 1));
    await settle(t);
    expect(marks(t).first, 1);
    expect(find.byWidgetPredicate((w) => w is EntryPage || w is ChoicePage), findsNothing);
    expect(player.calls, isNot(contains('play')));

    await t.tapAt(sentenceWord(t, paras[0], 1));
    await settle(t);
    expect(marks(t).first, -1);

    await t.tapAt(sentenceWord(t, paras[0], 2));
    await settle(t);
    await t.tap(label('Continuar narração'));
    await settle(t);
    expect(player.calls, containsAllInOrder(['seek ${paras[0].times[2].$1}', 'play']));
    s.dispose();
  });

  testWidgets('while it plays, a tap on a sentence moves the sound to its start', (t) async {
    final s = t.ensureSemantics();
    final paras = await openTreno(t);
    await t.tap(label('Ouvir narração a partir daqui'));
    await settle(t);
    await t.tapAt(sentenceWord(t, paras[0], 2));
    await settle(t);
    expect(player.calls, containsAllInOrder(['seek ${paras[0].times[2].$1}', 'play']));
    expect(player.playing, isTrue);
    expect(marks(t).first, 2);
    s.dispose();
  });

  testWidgets('the narration line shows from the first Play and follows the sound', (t) async {
    final s = t.ensureSemantics();
    await openTreno(t);
    final line = find.descendant(of: find.byType(ReaderPage), matching: find.byType(FractionallySizedBox));
    expect(line, findsNothing);
    await t.tap(label('Ouvir narração a partir daqui'));
    await settle(t);
    player.at(41924 ~/ 2);
    await heard(t);
    expect(t.widget<FractionallySizedBox>(line).widthFactor, closeTo(0.5, 0.01));
    s.dispose();
  });

  testWidgets('with "Toque no texto" = Palavra, a tap opens the word and a long press marks the sentence', (t) async {
    await t.runAsync(() async => setGestures(tapWord: true));
    final paras = await openTreno(t);
    await t.longPressAt(sentenceWord(t, paras[0], 1));
    await settle(t);
    expect(marks(t).first, 1);
    expect(find.byWidgetPredicate((w) => w is EntryPage || w is ChoicePage), findsNothing);
    await t.tapAt(namedWord(t, paras[0], 'stazione'));
    await settle(t);
    expect(find.byWidgetPredicate((w) => w is EntryPage || w is ChoicePage), findsOneWidget);
  });

  /// A definition word of the top entry that has an entry itself, and where it is on screen.
  Future<(String, Offset)> definitionWord(WidgetTester t) async {
    final prose = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Prose');
    for (final e in find.descendant(of: prose, matching: find.byType(RichText)).evaluate()) {
      final rp = e.renderObject! as RenderParagraph;
      final text = rp.text.toPlainText();
      for (final m in RegExp(r"\p{L}{4,}", unicode: true).allMatches(text)) {
        final refs = (await t.runAsync(() => dbLemmas(m[0]!)))!;
        if (refs.length != 1) continue;
        final box = rp.getBoxesForSelection(TextSelection(baseOffset: m.start, extentOffset: m.end)).first.toRect();
        return (m[0]!, rp.localToGlobal(box.center));
      }
    }
    return ('', Offset.zero);
  }

  testWidgets('in an entry a tap on a definition word stacks its entry; "Voltar à história" shows from two entries and goes back', (t) async {
    final paras = await openTreno(t);
    await t.longPressAt(namedWord(t, paras[0], 'stazione'));
    await settle(t);
    expect(find.byType(EntryPage), findsOneWidget);
    expect(find.text(ui.backToStory), findsNothing);

    final (word, at) = await definitionWord(t);
    expect(word, isNotEmpty, reason: 'a definition word with one entry');
    await t.tapAt(at);
    await settle(t);
    expect(find.byType(EntryPage, skipOffstage: false), findsNWidgets(2));
    expect(find.text(ui.backToStory), findsOneWidget);

    await t.tap(find.text(ui.backToStory));
    await settle(t);
    expect(find.byType(EntryPage, skipOffstage: false), findsNothing);
    expect(find.byType(ReaderPage), findsOneWidget);
  });

  testWidgets('the entry search opens over the entry, and a suggestion stacks its entry', (t) async {
    final s = t.ensureSemantics();
    final paras = await openTreno(t);
    await t.longPressAt(namedWord(t, paras[0], 'stazione'));
    await settle(t);
    await t.tap(label(ui.searchItalian));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'finestrino');
    await settle(t);
    await t.tap(find.descendant(of: find.byType(ListRow), matching: find.text('finestrino')).first);
    await settle(t);
    expect(find.byType(EntryPage, skipOffstage: false), findsNWidgets(2));
    expect(find.text('finestrino'), findsWidgets);
    expect(find.text(ui.backToStory), findsOneWidget);
    s.dispose();
  });
}

// Narration playback (LEI-14, LEI-15, ARQ-28) in the real Reader on a seeded story, whose
// narration the seed installed. The `audio` platform channel is the system boundary: a fake
// records the calls and sends positions back, as ExoPlayer and AVAudioPlayer would.
import 'dart:io';

import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/main.dart';
import 'package:postilla/reader/paragraph.dart';
import 'package:postilla/reader/reader.dart';
import 'package:postilla/settings/settings.dart';

import 'app_test.dart' show settle;
import 'content.dart';

const treno = 'd0159518-99cc-46f0-bef2-b5b6f6f9a76d';

/// The fake player: the calls it got, and the sink positions go back through.
class FakePlayer {
  final calls = <String>[];
  MockStreamHandlerEventSink? sink;

  void install() {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('postilla/audio'), (call) async {
      final ms = (call.arguments as Map?)?['ms'];
      calls.add(ms == null ? call.method : '${call.method} $ms');
      return call.method == 'load' ? 41924 : null;
    });
    m.setMockStreamHandler(const EventChannel('postilla/audio/events'), MockStreamHandler.inline(onListen: (_, s) {
      sink = s;
    }));
  }

  void at(int ms, {bool playing = true}) => sink?.success({'position': ms, 'playing': playing, 'ended': false});
}

/// The sentence mark of each Italian paragraph on screen.
List<int> marks(WidgetTester t) => [
      for (final e in find.byType(ParagraphText).evaluate())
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

  testWidgets('a tap on a word pauses and opens the entry; leaving the Reader stops playback', (t) async {
    final s = t.ensureSemantics();
    final paras = await openTreno(t);
    await t.tap(label('Ouvir narração a partir daqui'));
    player.at(paras[0].times[0].$1 + 10);
    await settle(t);

    final para = find.byType(ParagraphText).first;
    final box = t.renderObject<RenderParagraphBox>(para);
    await t.tapAt(t.getTopLeft(para) + box.wordRect(0).center);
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
}

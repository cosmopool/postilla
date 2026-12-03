// Device test (ARQ-92, testing rules): narration against the real player (LEI-15, ARQ-28), on a
// simulator or phone:
//
//   flutter test integration_test/narration_test.dart --flavor dev -d <device>
//
// "Ouvir de novo" and "Frase anterior" must play the sentence the text marks: right after the
// tap, the real player's position is at that sentence's start_ms (from the .tilla, the timing that
// ties the narration to the text), and while it keeps playing, the mark always names the sentence
// whose [start_ms, end_ms] holds the position.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/library/card.dart';
import 'package:postilla/main.dart' as app;
import 'package:postilla/reader/narration.dart';
import 'package:postilla/reader/paragraph.dart';

const treno = 'd0159518-99cc-46f0-bef2-b5b6f6f9a76d';

/// How far past a sentence's start the player may be when the test reads it after a tap: the
/// seek, the play call and the test's own read, on a simulator.
const slack = 900;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final player = Narration();

  /// Pumps real time until `done`, or fails after `seconds`.
  Future<void> until(WidgetTester t, bool Function() done, {int seconds = 30, String what = ''}) async {
    for (var i = 0; i < seconds * 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
      if (done()) return;
    }
    fail('timed out waiting for $what');
  }

  Finder label(String l) => find.bySemanticsLabel(l);

  testWidgets('"Ouvir de novo" and "Frase anterior" play the marked sentence', (t) async {
    final semantics = t.ensureSemantics();
    app.main();
    await until(t, () => find.byType(StoryCard).evaluate().isNotEmpty, seconds: 120, what: 'the Library');
    await t.dragUntilVisible(find.text('Il treno per Bologna'), find.byType(CustomScrollView).first, const Offset(0, -200));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Il treno per Bologna'));
    await until(t, () => label('Ouvir narração a partir daqui').evaluate().isNotEmpty, what: 'the transport');

    // The story's sentences in reading order, with their times.
    final paras = await dbParagraphs(const StoryId(treno));
    final order = [
      for (var p = 0; p < paras.length; p++)
        for (var s = 0; s < paras[p].times.length; s++) (p: p, s: s, start: paras[p].times[s].$1, end: paras[p].times[s].$2),
    ];
    final starts = [for (final o in order) o.start];

    /// The marked sentence, in reading order: the Italian paragraph whose mark is set.
    int marked() {
      for (final e in find.byType(ParagraphText).evaluate()) {
        final w = e.widget as ParagraphText;
        if (w.locale.languageCode != 'it' || w.marks.sentence < 0) continue;
        final p = paras.indexWhere((x) => x.it == w.text);
        return order.indexWhere((o) => o.p == p && o.s == w.marks.sentence);
      }
      return -1;
    }

    /// While it plays, the mark is the sentence that holds the position (checked for `ms`).
    Future<void> markFollowsSound(int ms) async {
      for (var i = 0; i < ms ~/ 100; i++) {
        await t.pump(const Duration(milliseconds: 100));
        final pos = await player.position();
        final sound = sentenceAt(starts, pos);
        // The mark moves on the next position event: allow one event's lag at a boundary.
        if (marked() != sound) {
          await t.pump(const Duration(milliseconds: 150));
          expect(marked(), sentenceAt(starts, await player.position()), reason: 'mark vs sound at $pos ms');
        }
      }
    }

    // Play from the start and let it reach the third sentence.
    await t.tap(label('Ouvir narração a partir daqui'));
    await until(t, () => marked() >= 2, what: 'the third sentence');
    final k = marked();

    // "Ouvir de novo": the same sentence, from its start.
    await t.tap(label('Ouvir de novo'));
    await t.pump(const Duration(milliseconds: 200));
    var pos = await player.position();
    expect(marked(), k, reason: 'the mark stays on the sentence played again');
    expect(pos, inInclusiveRange(order[k].start, order[k].start + slack), reason: 'sound at the start of sentence $k');
    await markFollowsSound(1500);

    // "Frase anterior": the sentence before the marked one, from its start.
    final m = marked();
    await t.tap(label('Frase anterior'));
    await t.pump(const Duration(milliseconds: 200));
    pos = await player.position();
    expect(marked(), m - 1, reason: 'the mark moves to the sentence before');
    expect(pos, inInclusiveRange(order[m - 1].start, order[m - 1].start + slack), reason: 'sound at the start of sentence ${m - 1}');
    await markFollowsSound(1500);

    // Paused, the mark stays and the sound stops where it is.
    await t.tap(label('Pausar narração'));
    await t.pump(const Duration(milliseconds: 300));
    final stopped = await player.position();
    await t.pump(const Duration(milliseconds: 500));
    expect(await player.position(), stopped);
    expect(marked(), sentenceAt(starts, stopped));
    semantics.dispose();
  });
}

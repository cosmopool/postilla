// The paragraph on the reading line (ARQ-52, ARQ-56, TRA-07): the Reader with translation's
// counter names it, and the Portuguese half keeps the same paragraph there while the Italian
// scrolls, before and after the text size changes. Real databases and the real seed.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/main.dart';
import 'package:postilla/reader/paragraph.dart';
import 'package:postilla/reader/reader.dart';
import 'package:postilla/settings/settings.dart';

import 'app_test.dart' show settle;
import 'content.dart';

/// The paragraphs of one half, top to bottom, as on screen.
List<Rect> rectsOf(WidgetTester t, String lang) => [
      for (final e in find.byType(ParagraphText, skipOffstage: false).evaluate())
        if ((e.widget as ParagraphText).locale.languageCode == lang) t.getRect(find.byWidget(e.widget)),
    ];

/// The viewport of the half whose paragraphs are in `lang`.
Rect viewportOf(WidgetTester t, String lang) {
  final para = find.byWidgetPredicate((w) => w is ParagraphText && w.locale.languageCode == lang).first;
  return t.getRect(find.ancestor(of: para, matching: find.byType(Scrollable)).first);
}

/// The paragraph that holds `y`, or null when a paragraph edge is within `margin` of it (the
/// reading line sits a few points under the viewport's top; near an edge either is fair).
int? holding(List<Rect> rects, double y, {double margin = 14}) {
  for (var i = 0; i < rects.length; i++) {
    final top = rects[i].top, next = i + 1 < rects.length ? rects[i + 1].top : double.infinity;
    if ((y - top).abs() < margin || (y - next).abs() < margin) return null;
    if (y >= top && y < next) return i;
  }
  return null;
}

/// The number the counter shows: "¶ N de M".
int counter(WidgetTester t) {
  final text = find.textContaining('¶ ').evaluate().single.widget as Text;
  return int.parse(RegExp(r'¶ (\d+)').firstMatch(text.data!)!.group(1)!) - 1;
}

void main() {
  setUp(() async {
    await openTestDbs();
    await loadSettings();
  });

  /// Opens the seed's longest story in the Reader with translation.
  Future<int> openSplit(WidgetTester t) async {
    t.view.physicalSize = const Size(402 * 3, 874 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final stories = (await t.runAsync(dbStories))!..sort((a, b) => b.words.compareTo(a.words));
    // The longest with a translation whose text is on the device (the invented test stories have none).
    late final Story story;
    late final List<Paragraph> paras;
    for (final s in stories.where((s) => s.hasNative)) {
      final ps = await t.runAsync(() => dbParagraphs(s.id).catchError((_) => <Paragraph>[]));
      if (ps != null && ps.isNotEmpty) {
        (story, paras) = (s, ps);
        break;
      }
    }
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
    await t.enterText(find.byType(TextField), story.title);
    await settle(t);
    await t.tap(find.text(story.title).last);
    await settle(t);
    expect(find.byType(ReaderPage), findsOneWidget);
    await t.tap(find.text('Mostrar tradução'));
    await settle(t);
    return paras.length;
  }

  /// Scrolls the Italian half down in steps; after each, the counter names the Italian paragraph
  /// on the reading line and the Portuguese half has the same paragraph there.
  Future<void> scrollAndCheck(WidgetTester t, int count) async {
    var checked = 0;
    for (var step = 0; step < 40; step++) {
      final it = viewportOf(t, 'it'), pt = viewportOf(t, 'pt');
      final i = holding(rectsOf(t, 'it'), it.top + 32);
      final p = holding(rectsOf(t, 'pt'), pt.top + 32);
      if (i != null) {
        expect(counter(t), i, reason: 'counter at step $step');
        checked++;
        if (p != null) expect(p, i, reason: 'the Portuguese half at step $step');
      }
      if (counter(t) == count - 1 && step > 0) break;
      await t.dragFrom(it.center, const Offset(0, -90));
      await settle(t);
    }
    expect(checked, greaterThan(3), reason: 'enough steps away from a paragraph edge');
  }

  testWidgets('the counter and the Portuguese half follow the Italian paragraph on the reading line', (t) async {
    final count = await openSplit(t);
    await scrollAndCheck(t, count);
  });

  testWidgets('after the text size changes, they still follow it', (t) async {
    final count = await openSplit(t);
    // Some scrolling first, so the Reader has measured the paragraphs at the old size.
    await t.dragFrom(viewportOf(t, 'it').center, const Offset(0, -200));
    await settle(t);
    setReading(size: 4);
    await settle(t);
    await t.dragFrom(viewportOf(t, 'it').center, const Offset(0, 400));
    await settle(t);
    await scrollAndCheck(t, count);
  });
}

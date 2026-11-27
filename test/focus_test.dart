// Focus on navigation (ACE-02): a pushed page's focus starts on its back button; going back
// returns it to the control that opened the page.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/dictionary/dictionary.dart';
import 'package:postilla/library/card.dart';
import 'package:postilla/main.dart';
import 'package:postilla/reader/reader.dart';
import 'package:postilla/settings/settings.dart';
import 'package:postilla/ui/widgets.dart';

import 'app_test.dart' show settle;
import 'content.dart';

/// Whether the focused node sits inside a widget `finder` finds.
bool focusedIn(WidgetTester t, Finder finder) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  for (final e in finder.evaluate()) {
    var inside = false;
    focused.visitAncestorElements((a) => !(inside = a == e));
    if (inside || focused == e) return true;
  }
  return false;
}

Finder backButton(String label) => find.byWidgetPredicate((w) => w is IconBtn && w.label == label);

void main() {
  setUpAll(() async {
    await openTestDbs();
    await loadSettings();
  });

  testWidgets('opening a story focuses the Reader\'s back button; going back focuses its card again', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
    await t.enterText(find.byType(TextField), 'treno per bologna');
    await settle(t);
    final card = find.ancestor(of: find.text('Il treno per Bologna'), matching: find.byType(StoryCard));
    await t.tap(find.text('Il treno per Bologna'));
    await settle(t);
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(focusedIn(t, backButton('Voltar à biblioteca')), isTrue);

    await t.tap(backButton('Voltar à biblioteca'));
    await settle(t);
    expect(find.byType(ReaderPage), findsNothing);
    expect(focusedIn(t, card), isTrue);
  });

  testWidgets('keyboard reading still works from the back button: arrows move through words, Enter opens one (LEI-12)', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
    await t.enterText(find.byType(TextField), 'treno per bologna');
    await settle(t);
    await t.tap(find.text('Il treno per Bologna'));
    await settle(t);
    expect(focusedIn(t, backButton('Voltar à biblioteca')), isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle(t);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    // The second word, "arriva", opened on top of the Reader; Enter did not take the back button.
    expect(find.byType(ReaderPage, skipOffstage: false), findsOneWidget);
    expect(find.byType(EntryPage), findsOneWidget);
    expect(find.text('arrivare'), findsWidgets);
  });

  testWidgets('the same in Settings: a pushed page starts on its back button and returns to its row', (t) async {
    await t.pumpWidget(const PostillaApp(home: Shell()));
    await settle(t);
    await t.tap(find.text('Ajustes'));
    await settle(t);
    final row = find.text('Aprendo');
    final rowControl = find.ancestor(of: row, matching: find.byType(Pressable));
    await t.tap(row);
    await settle(t);
    final back = find.byWidgetPredicate((w) => w is IconBtn && w.glyph.name == 'chevronLeft');
    expect(back, findsOneWidget);
    expect(focusedIn(t, back), isTrue);

    await t.tap(back);
    await settle(t);
    expect(focusedIn(t, rowControl), isTrue);
  });
}

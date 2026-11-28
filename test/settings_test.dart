import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postilla/db/db.dart';
import 'package:postilla/main.dart';
import 'package:postilla/settings/about.dart';
import 'package:postilla/settings/languages.dart';
import 'package:postilla/settings/settings.dart';
import 'package:postilla/ui/icons.dart';

import 'content.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}

const _langs = [
  Language(LangId('en'), 'English'),
  Language(LangId('it'), 'Italiano', target: true),
  Language(LangId('pt-BR'), 'Português', translate: true),
  Language(LangId('pt-PT'), 'Português europeu', translate: true), // no UI strings
  Language(LangId('es'), 'Español', target: true, translate: true),
];

void main() {
  group('language choices (AJU-08)', () {
    test('target lists learnable languages and keeps the stored one', () {
      expect(targetChoices(_langs, const LangId('it')).map((l) => l.id.v), ['it', 'es']);
      expect(targetChoices(_langs, const LangId('en')).map((l) => l.id.v), ['en', 'it', 'es']);
    });

    test('native lists every translated language, minus the target (§11 #32)', () {
      expect(nativeChoices(_langs, const LangId('it')).map((l) => l.id.v), ['pt-BR', 'pt-PT', 'es']);
      expect(nativeChoices(_langs, const LangId('es')).map((l) => l.id.v), ['pt-BR', 'pt-PT']);
    });

    test('picking a target keeps the native while it is still a choice', () {
      expect(pairAfterTarget(_langs, const LangId('es'), const LangId('pt-BR')), (const LangId('es'), const LangId('pt-BR')));
      expect(pairAfterTarget(_langs, const LangId('it'), const LangId('es')), (const LangId('it'), const LangId('es')));
      // The native can't equal the target: it moves to the first native choice.
      expect(pairAfterTarget(_langs, const LangId('es'), const LangId('es')), (const LangId('es'), const LangId('pt-BR')));
    });

    test('a language shows by its own name, or its id when unknown', () {
      expect(languageName(_langs, const LangId('it')), 'Italiano');
      expect(languageName(_langs, const LangId('scn')), 'scn');
    });
  });

  test('dump date reads day first', () {
    expect(dumpDateLabel('2026-10-01'), '01/10/2026');
    expect(dumpDateLabel(''), '');
  });

  group('Settings screen', () {
    setUpAll(() async {
      await openTestDbs();
      await loadSettings();
    });

    testWidgets('opens with Idiomas and ends with the app colophon', (t) async {
      t.view.physicalSize = const Size(402 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(const PostillaApp(home: Shell()));
      await settle(t);
      await t.tap(find.text('Ajustes').last);
      await settle(t);

      final idiomas = t.getTopLeft(find.text('IDIOMAS')).dy;
      expect(idiomas, lessThan(t.getTopLeft(find.text('Leitura')).dy));
      expect(find.text('Aprendo'), findsOneWidget);
      expect(find.text('Italiano'), findsOneWidget);
      expect(find.text('Traduções em'), findsOneWidget);
      expect(find.textContaining('Ao trocar, as histórias no novo idioma'), findsOneWidget);

      expect(t.getTopLeft(find.text('SOBRE')).dy, greaterThan(t.getTopLeft(find.text('Imersão')).dy));
      expect(find.text('APP'), findsOneWidget);
      expect(find.text('Versão 0.1.0'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^\d+ no aparelho$')), findsOneWidget); // the debug fixture's count
      expect(find.text('Sincronização 16'), findsOneWidget); // staging's cursor
      expect(find.textContaining('Wikizionario de '), findsOneWidget);
      expect(find.textContaining('Wikizionario, en.wiktionary e WikDict'), findsOneWidget);
    });

    testWidgets('Aprendo opens the picker with the current language checked', (t) async {
      await t.pumpWidget(const PostillaApp(home: Shell()));
      await settle(t);
      await t.tap(find.text('Ajustes').last);
      await settle(t);
      await t.tap(find.text('Aprendo'));
      await settle(t);
      expect(find.byWidgetPredicate((w) => w is Glyph && w.glyph == Glyphs.check), findsOneWidget);
      await t.tap(find.text('Italiano'));
      await settle(t);
      expect(find.text('IDIOMAS'), findsOneWidget);
    });

    testWidgets('Leitura sets "Toque no texto" and the long press, and both survive a restart (AJU-09)', (t) async {
      t.view.physicalSize = const Size(402 * 3, 1400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(const PostillaApp(home: Shell()));
      await settle(t);
      await t.tap(find.text('Ajustes').last);
      await settle(t);
      await t.tap(find.text('Leitura'));
      await settle(t);
      expect(find.text('Toque no texto'), findsOneWidget);
      expect(find.textContaining('Tocar marca a frase'), findsOneWidget);
      expect(find.text('Mais rápida'), findsOneWidget);
      expect(find.text('Mais lenta'), findsOneWidget);

      await t.tap(find.text('Palavra'));
      await settle(t);
      await t.tap(find.text('500 ms'));
      await settle(t);
      expect(find.textContaining('Tocar abre o verbete'), findsOneWidget);
      expect(settings.value.tapWord, isTrue);
      expect(settings.value.longPressMs, 500);

      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        applySettings(const Settings());
        await loadSettings();
      });
      expect(settings.value.tapWord, isTrue, reason: 'read back from the user database');
      expect(settings.value.longPressMs, 500);
      await t.runAsync(() async => setGestures(tapWord: false, longPressMs: 300));
    });
  });
}

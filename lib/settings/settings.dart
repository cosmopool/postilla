// App-wide settings (ARQ-42): an immutable struct in a
// ValueNotifier at the root. Changing a setting writes to `user` and swaps the value.
// Screens: Settings (root: Idiomas, Library, Reading, Immersion, About), Library, Reading and Immersion.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../db/db.dart';
import '../strings.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'about.dart';
import 'languages.dart';

class Settings {
  const Settings({
    this.textSize = 1,
    this.leading = 1,
    this.theme = ThemeMode.system,
    this.navIt = false,
    this.uiIt = false,
    this.dictIt = false,
    this.glossIt = false,
    this.split = 50,
    this.hints = const {},
    this.tapWord = false,
    this.longPressMs = 300,
    this.notificationAsked = false,
    this.libraryBar = true,
    this.libraryPct = true,
    this.readerBar = true,
    this.readerPct = false,
  });

  final int textSize; // 0…4 (LEI-08)
  final int leading; // 0 compact · 1 standard · 2 loose
  final ThemeMode theme;
  final bool navIt, uiIt, dictIt, glossIt; // Immersion (AJU-02)
  final int split; // 50 or 65 (TRA-02)
  final Set<String> hints; // first-use hints already seen (LEI-11)
  final bool tapWord;
  final int longPressMs;
  final bool notificationAsked;
  final bool libraryBar, libraryPct, readerBar, readerPct;

  static const longPressSteps = [200, 300, 400, 500, 600];

  Settings copyWith({
    int? textSize,
    int? leading,
    ThemeMode? theme,
    bool? navIt,
    bool? uiIt,
    bool? dictIt,
    bool? glossIt,
    int? split,
    Set<String>? hints,
    bool? tapWord,
    int? longPressMs,
    bool? notificationAsked,
    bool? libraryBar,
    bool? libraryPct,
    bool? readerBar,
    bool? readerPct,
  }) => Settings(
    textSize: textSize ?? this.textSize,
    leading: leading ?? this.leading,
    theme: theme ?? this.theme,
    navIt: navIt ?? this.navIt,
    uiIt: uiIt ?? this.uiIt,
    dictIt: dictIt ?? this.dictIt,
    glossIt: glossIt ?? this.glossIt,
    split: split ?? this.split,
    hints: hints ?? this.hints,
    tapWord: tapWord ?? this.tapWord,
    longPressMs: longPressMs ?? this.longPressMs,
    notificationAsked: notificationAsked ?? this.notificationAsked,
    libraryBar: libraryBar ?? this.libraryBar,
    libraryPct: libraryPct ?? this.libraryPct,
    readerBar: readerBar ?? this.readerBar,
    readerPct: readerPct ?? this.readerPct,
  );

  int get italianAreas => [navIt, uiIt, dictIt, glossIt].where((x) => x).length;

  static Settings fromStore(Map<String, Object?> m) {
    final r = (m['reading'] as Map?) ?? const {};
    final i = (m['immersion'] as Map?) ?? const {};
    final g = (m['gestures'] as Map?) ?? const {};
    final pr = (m['progress'] as Map?) ?? const {};
    final lp = g['longPressMs'] as int?;
    return Settings(
      textSize: (r['size'] as int?) ?? 1,
      leading: (r['leading'] as int?) ?? 1,
      theme: ThemeMode.values[((m['theme'] as int?) ?? 0).clamp(0, 2)],
      navIt: (i['nav'] as bool?) ?? false,
      uiIt: (i['ui'] as bool?) ?? false,
      dictIt: (i['dict'] as bool?) ?? false,
      glossIt: (i['gloss'] as bool?) ?? false,
      split: (m['split'] as int?) == 65 ? 65 : 50,
      hints: {for (final h in (m['hints'] as List?) ?? const []) h as String},
      tapWord: g['tap'] == 'word',
      longPressMs: longPressSteps.contains(lp) ? lp! : 300,
      notificationAsked: m['notifAsked'] == true,
      libraryBar: pr['libraryBar'] != false,
      libraryPct: pr['libraryPct'] != false,
      readerBar: pr['readerBar'] != false,
      readerPct: pr['readerPct'] == true,
    );
  }
}

/// Immersion presets (AJU-03): navigation, labels, dictionary, glosses.
enum Preset {
  beginner(false, false, false, false),
  intermediate(false, false, true, false),
  full(true, true, true, true);

  const Preset(this.nav, this.ui, this.dict, this.gloss);
  final bool nav, ui, dict, gloss;

  static Preset? of(Settings s) {
    for (final p in values) {
      if (p.nav == s.navIt && p.ui == s.uiIt && p.dict == s.dictIt && p.gloss == s.glossIt) return p;
    }
    return null;
  }
}

final settings = ValueNotifier<Settings>(const Settings());

/// Exposes settings in the tree (ARQ-42): whoever calls `watchSettings`
/// rebuilds when a setting (Immersion included) changes.
class SettingsScope extends InheritedNotifier<ValueNotifier<Settings>> {
  SettingsScope({super.key, required super.child}) : super(notifier: settings);
}

Settings watchSettings(BuildContext context) {
  context.dependOnInheritedWidgetOfExactType<SettingsScope>();
  return settings.value;
}

/// Swaps the texts for Immersion and only then notifies (ARQ-46).
void applySettings(Settings s) {
  nav = s.navIt ? NavItalian() : NavPortuguese();
  ui = s.uiIt ? UiItalian() : UiPortuguese();
  dict = s.dictIt ? DictItalian() : DictPortuguese();
  settings.value = s;
}

Future<void> loadSettings() async => applySettings(Settings.fromStore(await dbSettingsLoad()));

void setReading({int? size, int? leading}) {
  final s = settings.value.copyWith(textSize: size, leading: leading);
  applySettings(s);
  dbSettingSet('reading', {'size': s.textSize, 'leading': s.leading});
}

void setTheme(ThemeMode m) {
  applySettings(settings.value.copyWith(theme: m));
  dbSettingSet('theme', m.index);
}

void setImmersion({bool? navIt, bool? uiIt, bool? dictIt, bool? glossIt}) {
  final s = settings.value.copyWith(navIt: navIt, uiIt: uiIt, dictIt: dictIt, glossIt: glossIt);
  applySettings(s);
  dbSettingSet('immersion', {'nav': s.navIt, 'ui': s.uiIt, 'dict': s.dictIt, 'gloss': s.glossIt});
}

void setSplit(int ratio) {
  applySettings(settings.value.copyWith(split: ratio));
  dbSettingSet('split', ratio);
}

void setGestures({bool? tapWord, int? longPressMs}) {
  final s = settings.value.copyWith(tapWord: tapWord, longPressMs: longPressMs);
  applySettings(s);
  dbSettingSet('gestures', {'tap': s.tapWord ? 'word' : 'sentence', 'longPressMs': s.longPressMs});
}

void setProgressView({bool? libraryBar, bool? libraryPct, bool? readerBar, bool? readerPct}) {
  final s = settings.value.copyWith(libraryBar: libraryBar, libraryPct: libraryPct, readerBar: readerBar, readerPct: readerPct);
  applySettings(s);
  dbSettingSet('progress', {'libraryBar': s.libraryBar, 'libraryPct': s.libraryPct, 'readerBar': s.readerBar, 'readerPct': s.readerPct});
}

void markHintSeen(String hint) {
  if (settings.value.hints.contains(hint)) return;
  final s = settings.value.copyWith(hints: {...settings.value.hints, hint});
  applySettings(s);
  dbSettingSet('hints', s.hints.toList());
}

void markNotificationAsked() {
  if (settings.value.notificationAsked) return;
  applySettings(settings.value.copyWith(notificationAsked: true));
  dbSettingSet('notifAsked', true);
}

// ---------------------------------------------------------------- reading controls

/// Size, line spacing and theme: the same in the Reader's Aa sheet and in Settings › Reading.
class ReadingControls extends StatelessWidget {
  const ReadingControls({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final s = watchSettings(context);
    Widget field(String label, Widget control) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: T.small.copyWith(color: t.inkMuted)),
        const SizedBox(height: 8),
        control,
      ],
    );
    Widget a(double size) => Text(
      'A',
      style: T.smallMedium.copyWith(fontSize: size, height: 1, color: t.ink),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field(
          ui.textSize,
          Row(
            children: [
              IconBtn(
                Glyphs.x,
                label: ui.decreaseText,
                filled: true,
                onTap: s.textSize > 0 ? () => _size(context, s.textSize - 1) : null,
                child: a(14),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 5; i++)
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(shape: BoxShape.circle, color: i == s.textSize ? t.ink : t.ruleStrong),
                      ),
                  ],
                ),
              ),
              IconBtn(
                Glyphs.x,
                label: ui.increaseText,
                filled: true,
                onTap: s.textSize < 4 ? () => _size(context, s.textSize + 1) : null,
                child: a(22),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        field(
          ui.lineSpacing,
          Segmented(
            label: ui.lineSpacing,
            options: [ui.compact, ui.standard, ui.loose],
            selected: s.leading,
            onSelect: (i) => setReading(leading: i),
          ),
        ),
        const SizedBox(height: 20),
        field(
          ui.theme,
          Segmented(
            label: ui.theme,
            options: [ui.light, ui.dark, ui.system],
            selected: switch (s.theme) {
              ThemeMode.light => 0,
              ThemeMode.dark => 1,
              ThemeMode.system => 2,
            },
            onSelect: (i) => setTheme([ThemeMode.light, ThemeMode.dark, ThemeMode.system][i]),
          ),
        ),
      ],
    );
  }

  void _size(BuildContext context, int size) {
    setReading(size: size);
    SemanticsService.sendAnnouncement(View.of(context), ui.sizeNofM(size + 1, 5), Directionality.of(context));
  }
}

// ---------------------------------------------------------------- screens

/// Root of the Settings tab: Idiomas first (AJU-08), Library (AJU-10), Reading, Immersion, then
/// About with the app's colophon (AJU-04).
class SettingsRoot extends StatefulWidget {
  const SettingsRoot({super.key});
  @override
  State<SettingsRoot> createState() => _SettingsRootState();
}

class _SettingsRootState extends State<SettingsRoot> {
  IndexState _state = IndexState.nil;
  Lists _lists = Lists.nil;
  AboutFacts _facts = const AboutFacts();

  @override
  void initState() {
    super.initState();
    indexChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    indexChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final state = await dbIndexState();
    final lists = await dbLists();
    final stories = await dbStories();
    final info = await dbContentInfo();
    if (!mounted) return;
    setState(() {
      _state = state;
      _lists = lists;
      _facts = AboutFacts(dictVersion: info.dictVersion, dumpDate: info.dumpDate, buildDate: info.buildDate, stories: stories.length, cursor: state.cursor);
    });
  }

  Future<void> _pick({required bool target}) async {
    final langs = _lists.languages;
    final chosen = await Navigator.of(context).push<LangId>(
      PushRoute(
        LanguagePicker(
          title: target ? ui.learning : ui.translationsIn,
          choices: target ? targetChoices(langs, _state.target) : nativeChoices(langs, _state.target),
          selected: target ? _state.target : _state.native,
        ),
      ),
    );
    if (chosen == null) return;
    final (t, n) = target ? pairAfterTarget(langs, chosen, _state.native) : (_state.target, chosen);
    if (t == _state.target && n == _state.native) return;
    await dbSetLanguages(t, n);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final preset = Preset.of(watchSettings(context));
    final langs = _lists.languages;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const SizedBox(height: 56),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Semantics(
            header: true,
            child: Text(nav.settings, style: T.title.copyWith(color: t.ink)),
          ),
        ),
        SectionHeader(nav.languages),
        ListRow(
          title: ui.learning,
          compact: true,
          value: languageName(langs, _state.target),
          onTap: () => _pick(target: true),
        ),
        ListRow(
          title: ui.translationsIn,
          compact: true,
          value: languageName(langs, _state.native),
          onTap: () => _pick(target: false),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Text(ui.languagesNote, style: T.meta.copyWith(color: t.inkMuted)),
        ),
        const SizedBox(height: 8),
        ListRow(
          title: nav.library,
          glyph: Glyphs.libraryBig,
          compact: true,
          onTap: () => Navigator.of(context).push(PushRoute(const _LibraryPage())),
        ),
        ListRow(
          title: nav.reading,
          glyph: Glyphs.aLargeSmall,
          compact: true,
          onTap: () => Navigator.of(context).push(PushRoute(const _ReadingPage())),
        ),
        ListRow(
          title: nav.immersion,
          glyph: Glyphs.languages,
          compact: true,
          value: switch (preset) {
            Preset.beginner => ui.beginner,
            Preset.intermediate => ui.intermediate,
            Preset.full => ui.fullImmersion,
            null => ui.custom,
          },
          onTap: () => Navigator.of(context).push(PushRoute(const _ImmersionPage())),
        ),
        SectionHeader(nav.about),
        AboutCard(facts: _facts),
      ],
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.tk.bg,
    child: Column(
      children: [
        CompactBar(backLabel: ui.backToSettings, title: title),
        Expanded(
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), child: child),
        ),
      ],
    ),
  );
}

Widget _field(Tokens t, String label, String hint, Widget control, {Widget? below}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Text(label, style: T.small.copyWith(color: t.inkMuted)),
    const SizedBox(height: 8),
    control,
    ?below,
    const SizedBox(height: 8),
    Text(hint, style: T.meta.copyWith(color: t.inkMuted)),
  ],
);

Widget _showHide(String label, bool shown, void Function(bool) set) =>
    Segmented(label: label, options: [ui.show, ui.hide], selected: shown ? 0 : 1, onSelect: (i) => set(i == 0));

class _LibraryPage extends StatelessWidget {
  const _LibraryPage();
  @override
  Widget build(BuildContext context) {
    final s = watchSettings(context);
    final t = context.tk;
    return _Page(
      title: nav.library,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field(t, ui.progressBar, ui.libraryBarHint, _showHide(ui.progressBar, s.libraryBar, (v) => setProgressView(libraryBar: v))),
          const SizedBox(height: 20),
          _field(t, ui.percentage, ui.libraryPctHint, _showHide(ui.percentage, s.libraryPct, (v) => setProgressView(libraryPct: v))),
        ],
      ),
    );
  }
}

class _ReadingPage extends StatelessWidget {
  const _ReadingPage();
  @override
  Widget build(BuildContext context) {
    final s = watchSettings(context);
    final t = context.tk;
    Widget field(String label, String hint, Widget control, {Widget? below}) => _field(t, label, hint, control, below: below);
    return _Page(
      title: nav.reading,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ReadingControls(),
          const SizedBox(height: 28),
          field(
            ui.tapOnText,
            s.tapWord ? ui.tapWordHint : ui.tapSentenceHint,
            Segmented(
              label: ui.tapOnText,
              options: [ui.tapSentence, ui.tapWord],
              selected: s.tapWord ? 1 : 0,
              onSelect: (i) => setGestures(tapWord: i == 1),
            ),
          ),
          const SizedBox(height: 20),
          field(
            ui.longPress,
            ui.longPressHint,
            Segmented(
              label: ui.longPress,
              options: [for (final ms in Settings.longPressSteps) ui.milliseconds(ms)],
              selected: Settings.longPressSteps.indexOf(s.longPressMs),
              onSelect: (i) => setGestures(longPressMs: Settings.longPressSteps[i]),
            ),
            below: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(ui.faster, style: T.meta.copyWith(color: t.inkMuted)),
                    Text(ui.slower, style: T.meta.copyWith(color: t.inkMuted)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          MicroLabel(ui.readerProgress, header: true),
          const SizedBox(height: 12),
          field(ui.progressBar, ui.readerBarHint, _showHide(ui.progressBar, s.readerBar, (v) => setProgressView(readerBar: v))),
          const SizedBox(height: 20),
          field(ui.percentage, ui.readerPctHint, _showHide(ui.percentage, s.readerPct, (v) => setProgressView(readerPct: v))),
        ],
      ),
    );
  }
}

class _ImmersionPage extends StatelessWidget {
  const _ImmersionPage();

  @override
  Widget build(BuildContext context) {
    final s = watchSettings(context);
    final t = context.tk;
    final preset = Preset.of(s);
    final summary = switch (preset) {
      Preset.beginner => ui.beginnerSummary,
      Preset.intermediate => ui.intermediateSummary,
      Preset.full => ui.fullImmersionSummary,
      null => ui.customSummary(s.italianAreas),
    };
    Widget area(String name, String hint, bool value, void Function(bool) set) => Container(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: name,
                  style: T.button.copyWith(color: t.ink),
                ),
                TextSpan(
                  text: hint,
                  style: T.small.copyWith(color: t.inkMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Segmented(label: name, options: [ui.portuguese, ui.italian], selected: value ? 1 : 0, onSelect: (i) => set(i == 1)),
        ],
      ),
    );
    return _Page(
      title: nav.immersion,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MicroLabel(ui.presets),
          const SizedBox(height: 12),
          Semantics(
            label: ui.presets,
            container: true,
            child: Wrap(
              spacing: 8,
              runSpacing: 0,
              children: [
                for (final (p, name) in [
                  (Preset.beginner, ui.beginner),
                  (Preset.intermediate, ui.intermediate),
                  (Preset.full, ui.fullImmersion),
                ])
                  FilterChipBtn(
                    name,
                    selected: preset == p,
                    onTap: () => setImmersion(navIt: p.nav, uiIt: p.ui, dictIt: p.dict, glossIt: p.gloss),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 16),
            child: Semantics(
              liveRegion: true,
              child: Text(summary, style: T.small.copyWith(color: t.inkMuted)),
            ),
          ),
          MicroLabel(ui.byArea),
          area(ui.areaNav, ui.areaNavHint, s.navIt, (v) => setImmersion(navIt: v)),
          area(ui.areaUi, '', s.uiIt, (v) => setImmersion(uiIt: v)),
          area(ui.areaDict, ui.areaDictHint, s.dictIt, (v) => setImmersion(dictIt: v)),
          area(ui.areaGloss, '', s.glossIt, (v) => setImmersion(glossIt: v)),
        ],
      ),
    );
  }
}

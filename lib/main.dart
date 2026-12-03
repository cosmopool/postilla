// Postilla: startup (bundled content, OFF-11), theme, Immersion and the shell with
// the three v1 tabs (Library · Dictionary · Settings). Hand-rolled navigation
// (ARQ-44): one Navigator per tab in an IndexedStack, and the root one for the Reader.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'db/content.dart';
import 'db/db.dart';
import 'dictionary/dictionary.dart';
import 'library/library.dart';
import 'settings/settings.dart';
import 'strings.dart';
import 'ui/icons.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PostillaApp());
}

class PostillaApp extends StatelessWidget {
  const PostillaApp({super.key, this.home});

  /// For tests: skips startup when the databases are already open.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Settings>(
      valueListenable: settings,
      builder: (context, s, _) => MaterialApp(
        title: 'Postilla',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Tokens.light),
        darkTheme: buildTheme(Tokens.darkTokens),
        themeMode: s.theme,
        builder: (context, child) => SettingsScope(child: child!),
        home: home ?? const _Boot(),
      ),
    );
  }
}

// ---------------------------------------------------------------- startup

class _Boot extends StatefulWidget {
  const _Boot();
  @override
  State<_Boot> createState() => _BootState();
}

class _BootState extends State<_Boot> {
  ContentState? _state; // null: preparing
  bool _openFailed = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() {
      _state = null;
      _openFailed = false;
    });
    final support = await getApplicationSupportDirectory();
    // `dev` ships staging's seed and talks to staging, `prod` production's (ARQ-06, ARQ-96).
    final dev = appFlavor == 'dev';
    final seed = await loadSeed(rootBundle, dev ? 'dev' : 'prod');
    // A build a sync downloaded stays unless the seed's is newer (ARQ-24, ARQ-25): then there
    // is nothing to unpack.
    final downloaded = downloadedDictVersion(support.path);
    if (downloaded.isNotEmpty && newerVersion(seed.dictVersion, downloaded)) dropDownloadedDict(support.path);
    var state = const ContentState(dictPath: '-');
    if (downloaded.isEmpty || newerVersion(seed.dictVersion, downloaded)) {
      state = await prepareContent(rootBundle, Directory('${support.path}/content'), seed);
      if (!state.ready) {
        setState(() => _state = state);
        return;
      }
    }
    final opened = await dbOpen(
      userPath: '${support.path}/user.db',
      dictPath: state.dictPath,
      dictSha: seed.dictGzSha,
      indexPath: '${support.path}/stories-index.db',
      filesPath: support.path,
      apiUrl: dev ? 'https://staging-api.postilla.kaiodelphino.com' : 'https://api.postilla.kaiodelphino.com',
      filesUrl: dev ? 'https://staging-content.postilla.kaiodelphino.com' : 'https://content.postilla.kaiodelphino.com',
    );
    if (!opened) {
      setState(() {
        _openFailed = true;
        _state = const ContentState(failed: true);
      });
      return;
    }
    // First launch, or an app update whose seed is newer: the seed goes in like a sync page
    // (OFF-11, ARQ-25); after a first launch, the first sync starts from its cursor.
    if ((await dbIndexState()).cursor < seed.cursor) await dbApplySeed(seed.json, await seedFiles(rootBundle, seed));
    await loadSettings();
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const Shell();
    final t = context.tk;
    final s = _state;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: s == null
              ? Semantics(
                  liveRegion: true,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: t.ink)),
                    const SizedBox(height: 16),
                    Text(ui.preparingDictionary, style: T.body.copyWith(color: t.ink)),
                  ]),
                )
              : _openFailed
                  ? EmptyState(
                      glyph: Glyphs.hardDrive,
                      title: ui.dataFailed,
                      text: ui.dataFailedText,
                      action: Btn(ui.tryAgain, kind: BtnKind.secondary, small: true, onTap: _start),
                    )
                  : EmptyState(
                      glyph: Glyphs.bookA,
                      title: s.missingBytes > 0 ? ui.noSpace((s.missingBytes / (1 << 20)).ceil()) : ui.contentFailed,
                      action: Btn(ui.tryAgain, kind: BtnKind.secondary, small: true, onTap: _start),
                    ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- shell

enum AppTab { library, dictionary, settings }

/// Tapping the active tab again: the tab listens and scrolls to top or pops to root (NAV-06).
final tabReselected = ValueNotifier<(AppTab, int)>((AppTab.library, 0));

/// The tab on screen. The Library syncs when it becomes this (OFF-20).
final currentTab = ValueNotifier<AppTab>(AppTab.library);

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  AppTab _tab = AppTab.library;
  final _navs = {for (final t in AppTab.values) t: GlobalKey<NavigatorState>()};

  void _select(AppTab tab) {
    if (tab == _tab) {
      tabReselected.value = (tab, tabReselected.value.$2 + 1);
      if (tab != AppTab.library) _navs[tab]!.currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() => _tab = tab);
    currentTab.value = tab;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    Widget tabNav(AppTab tab, Widget root) => NavigatorPopHandler(
          enabled: tab == _tab,
          onPopWithResult: tab == _tab ? (_) => _navs[tab]!.currentState?.maybePop() : null,
          child: Navigator(
            key: _navs[tab],
            onGenerateRoute: (_) => PageRouteBuilder(pageBuilder: (_, _, _) => root, transitionDuration: Duration.zero),
          ),
        );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: t.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _tab.index,
            children: [
              tabNav(AppTab.library, const LibraryPage()),
              tabNav(AppTab.dictionary, const DictionaryRoot()),
              tabNav(AppTab.settings, const SettingsRoot()),
            ],
          ),
        ),
        bottomNavigationBar: _TabBar(selected: _tab, onSelect: _select),
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.selected, required this.onSelect});
  final AppTab selected;
  final ValueChanged<AppTab> onSelect;

  @override
  Widget build(BuildContext context) {
    watchSettings(context);
    final t = context.tk;
    final items = [
      (AppTab.library, Glyphs.libraryBig, nav.library),
      (AppTab.dictionary, Glyphs.bookA, nav.dictionary),
      (AppTab.settings, Glyphs.settings2, nav.settings),
    ];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Principal',
      child: Container(
        decoration: BoxDecoration(color: t.bg, border: Border(top: BorderSide(color: t.rule))),
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        height: 64 + MediaQuery.paddingOf(context).bottom,
        child: Row(
          children: [
            for (final (tab, glyph, label) in items)
              Expanded(
                child: Semantics(
                  selected: tab == selected,
                  button: true,
                  label: label,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelect(tab),
                    child: Stack(
                      fit: StackFit.expand,
                      alignment: Alignment.center,
                      children: [
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Glyph(glyph, color: tab == selected ? t.ink : t.inkMuted),
                            const SizedBox(height: 2),
                            Text(label,
                                style: T.meta.copyWith(
                                  color: tab == selected ? t.ink : t.inkMuted,
                                  fontWeight: tab == selected ? FontWeight.w600 : FontWeight.w400,
                                  fontVariations: [FontVariation.weight(tab == selected ? 600 : 400)],
                                )),
                          ],
                        ),
                        Positioned(
                          bottom: 6,
                          left: 0,
                          right: 0,
                          child: Center(child: AnimatedContainer(
                            duration: Motion.of(context, Motion.fast),
                            width: 24,
                            height: 2,
                            decoration: BoxDecoration(
                              color: tab == selected ? t.accent : t.bg.withAlpha(0),
                              borderRadius: BorderRadius.circular(1),
                            ),
                          )),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

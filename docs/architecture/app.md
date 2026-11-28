# Flutter app

The app and pipeline code follows the Core Principles of [AGENTS.md](../../AGENTS.md). The naming conventions there do not apply here (ARQ-95). The decisions below say how some of them become concrete choices.

| Id | Decision | Reason |
|---|---|---|
| ARQ-40 | There are no layers between the screen and the SQL. The `db` module has one function per query (`dbSavedList`, `dbProgressSet`…), which sends the SQL to the isolate (ARQ-31) and returns structs. The screen calls those functions directly. There is no repository, use case or interface. | Less code and fewer concepts. You can follow a screen action down to the SQL in the debugger. |
| ARQ-41 | Each screen's state lives in the `State` of its own `StatefulWidget`. A separate state class only appears where sharing state between screens is needed, case by case. | Flutter already provides `State`, so no new concept per screen. |
| ARQ-42 | Settings that apply to the whole app (theme, reading, Immersion) live in an immutable `Settings` struct, in a `ValueNotifier<Settings>` at the root, exposed through `InheritedNotifier`. Changing a setting writes to `db` and swaps the value. | A single global state, with what Flutter already has. Theme and Immersion change right away (LEI-08, AJU-03). |
| ARQ-43 | After popping a screen, the screen left underneath rereads the saved words (`await` of the push). There is no global set of saved words. | One indexed query solves SAL-05, with no shared state to keep in sync with the database. |
| ARQ-44 | Navigation is done by hand: an `IndexedStack` with one `Navigator` per tab, and the root `Navigator` for the Reader, the Reader's entry and the full-screen Review or Practice session. Android back goes through `NavigatorPopHandler`. | No package and no route table. The push goes straight to the widget, with typed arguments. The app has no deep links. |
| ARQ-45 | One folder per screen (`library/`, `reader/`, `dictionary/`, `review/`, `settings/`), plus `db/` and `ui/` (design system components). Review and Practice share `review/`, because they use the same generator and the same grading. The sync, the `.tilla` and list parsers and the story index live in `db/`, next to the isolate that runs them (ARQ-20). | Whoever works on a screen finds everything for it in a single folder. |
| ARQ-46 | Interface texts follow the pattern abstract class + one class per language + swappable global, with one class per Immersion area that has text: `NavStrings nav`, `UiStrings ui` and `DictStrings dict`, each with a `Portuguese` and an `Italian` version. When Immersion changes, the app swaps the globals and then notifies the `ValueNotifier<Settings>`. The Glosses area has no text: it only decides whether the gloss appears. Rule names and texts are not a class: they come from `dict` in PT and IT (`rule.name_*`, `rule.text_*`), and the app picks the column by the Labels and buttons area (D14). | No code generation. The compiler prevents using a text from the wrong area. |
| ARQ-47 | Ids and units have distinct types, made with `extension type` (`StoryId`, `ParagraphIndex`, `CharOffset`, `WordKey`…). | The compiler prevents mixing a `StoryId` with any `String`, with no runtime allocation. |
| ARQ-48 | The SQLite row and the entry JSON (`entry.data`) become a struct in the database isolate, which sends the finished structs to the UI. | Parse at the boundary: the UI never sees a raw row or JSON, and parsing the entry does not weigh on the UI isolate. |
| ARQ-49 | A `db` function never returns `null` or throws an exception. If it finds nothing or fails, it returns the zero value: a const sentinel (`Story.nil`, `Entry.nil`) or an empty list. The failure goes to the log (ARQ-70). | The caller has a single path, with no `if (x == null)` or `try/catch` in the screen. |

```
Root Navigator
 ├─ Shell: IndexedStack + tab bar
 │   ├─ Library Navigator
 │   ├─ Dictionary Navigator   (tab entries, up to 20, DIC-06)
 │   ├─ Review Navigator       (root → topic → rule, D5)
 │   └─ Settings Navigator
 ├─ Reader                     (push on root, no bar)
 ├─ Reader entry               (push on root, no bar)
 └─ Session (Review or Practice) (push on root, no bar)
     ├─ Session entry          (goes into History with origin Review, D29)
     ├─ Session rule           (no "Treinar")
     └─ Story excerpt          (paragraph only, no Reader; does not save progress, D22)
```

```dart
NavStrings  nav  = NavPortuguese();
UiStrings   ui   = UiPortuguese();
DictStrings dict = DictPortuguese();

Text(nav.library)
Text(dict.synonyms)   // Sinonimi | Sinônimos
```

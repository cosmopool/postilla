# On-device databases

The databases of OFF-34: `user` (user data), `stories` (the local story index, ARQ-23), `dict` and `log` (ARQ-70). The schema of `dict` is defined in `postilla-content` (ARQ-07); `stories` is the app's own.

| Id | Decision | Reason |
|---|---|---|
| ARQ-30 | The app accesses SQLite through the `sqlite3` package (FFI), with hand-written SQL. | No code generation and no layer between the app and the SQL. |
| ARQ-31 | All queries, in all databases, run in a dedicated isolate. The UI receives the results by message. | `sqlite3` is synchronous. Outside the UI isolate, a slow query does not freeze the screen. |
| ARQ-32 | The `user` schema evolves through numbered SQL scripts (`001.sql`, `002.sql`…). `PRAGMA user_version` stores the last one applied, and each script runs in a transaction. Forward only. | Explicit migration, easy to review. |
| ARQ-33 | Every `user` record has a UUID v7 `id`, `created_at`, `updated_at` and `deleted_at`. Dates are integers in ms since the epoch, in UTC. `answer` has the same columns, but only receives inserts: there `updated_at` always equals `created_at`, and `deleted_at` is always 0 (ARQ-80). The local day (`answer.day`, `history.day`) is not a date in ms: it is the `localDay` of ARQ-84. | Ids unique across devices and comparable dates allow future sync without a model migration (OFF-31). |
| ARQ-34 | Removing a saved word or clearing the history fills `deleted_at`, and the lists filter those rows out. Neither touches `answer`: the removed word leaves Review through the ARQ-83 filter, and its answers stay in the log (REV-03). | Future sync knows what was removed. Removing does not erase what the learner already answered. |
| ARQ-35 | `user` never points to `entry.id`. A saved word is by lemma, as text (`"serranda"`), and also stores the part of speech of the entry where it was saved (`saved.pos`), which only decides which cards the saved word generates. The history points to the entry by lemma + part of speech (`"binario"`, `"sostantivo"`). Answers point to lemma + part of speech and to the `rule.id` (ARQ-86). | `entry.id` changes with every `dict` build, and the lemma survives across versions. Outside the Reader the app does not know the tapped form, so the saved word is by lemma. Saving "binario" marks both "binario" entries (noun and adjective) as saved, but only the saved part of speech becomes a card (P05). The history has one row per entry (SAL-01), so it stores the part of speech. An entry that left `dict` falls under OFF-32. |
| ARQ-36 | Each story has a UUID, given by its first draft on the backend and carried in every `.tilla` header, which never changes. Progress, saved words and history point to that UUID. | Renaming or fixing the story does not break the link. |
| ARQ-37 | Progress points to a paragraph and a sentence by position. If the story shrinks, it goes to the last paragraph that exists and the last sentence within it (OFF-32); a saved sentence position is clamped the same way. The row also keeps that sentence's place in reading order and the story's sentence count, as of the last write, so the Library shows the percentage without opening a `.tilla`. | Position is the simplest. A paragraph or sentence survives changes in text size and rotation. An edit in the middle of the story shifts the progress, and that was accepted. |
| ARQ-38 | Settings live in a key-value table in `user`. Topics taken out of Review are also a setting, not a card column (ARQ-83). | They go into Export/Import (AJU-05) and future sync. |
| ARQ-39 | `dict` is opened read-only (`mode=ro&immutable=1`), and replaced as a whole file (ARQ-24). `stories` is a normal read-write database in WAL mode, written only by the sync. | `dict` needs no WAL or lock and gets no accidental writes. The index changes with every applied story. |

Tables of `user` (in addition to the ARQ-33 columns):

| Table | Fields | Requirements |
|---|---|---|
| `progress` | `story_id` (unique), `paragraph` and `sentence` (positions), `ordinal` (the sentences before that one, in reading order) and `sentences` (the story's count), `marked` (1: the narration's sentence, which reopens marked), `read` (1: "Lida"), `opened_at` (ms; the last open, for "Continuar lendo"). With no row, the story is new. | BIB-02, BIB-03, LEI-07 |
| `history` | `day` (`localDay`, rollover at 4 a.m., ARQ-84), `lemma`, `pos`, `story_id` (`''` outside a story), `origin` (0 story or search · 1 Review; open, [open](../open.md)). Unique on `day` + `lemma` + `pos`. | SAL-01 |
| `saved` | `lemma` (text, unique key), `pos` (part of speech of the entry where it was saved: only it generates cards), summary (part of speech, source story), `story_id`, `paragraph` and `sentence` (positions of the source sentence; they also open the excerpt page), `form` (tapped form; `''` = no source sentence, as when saved from search). | SAL-02, OFF-32, LEI-10, REV-03 |
| `answer` | The insert-only log of Review and Practice answers (ARQ-80). Columns in the table below. | REV-17, TRE-05 |
| `setting` | `key`, `value` (JSON): reading, Immersion, translation ratio, Saved sort order, hints seen, target and native language ids (AJU-08), Settings › Review (new words per day, origin) and topics taken out of Review. The new-stories count lives in the `stories` index, not here (ARQ-26). | OFF-30, AJU-07, AJU-08 |

Columns of `answer`, in addition to those of ARQ-33. Every column is `NOT NULL`, and zero (`0` or `''`) means "none".

| Column | What it stores |
|---|---|
| `at` | Instant of the answer (ms, UTC), the one that counts for FSRS. A row with `replaces` inherits the `at` of the replaced row ([open](../open.md)) |
| `day` | `localDay` of the answer (ARQ-84): `20261016` |
| `replaces` | Id of the row this one replaces (ARQ-80) |
| `kind` | 0 word card · 1 pattern card |
| `rule` | `kind` 1: the card; `kind` 0: the member's pattern; `''` in Word |
| `lemma`, `pos` | `kind` 0: the card's word; `kind` 1: the current word |
| `skill`, `tense`, `person` | Fixed enums of ARQ-86. `tense`: 1 presente · 2 passato_prossimo · 3 imperfetto · 4 futuro · 5 imperativo |
| `cue` | Curated item: the question of the `drill` row (`le chiavi ___`) |
| `format` | 0 typed · 1 choice |
| `verdict` | 1 intro · 2 known · 3 void · 4 wrong · 5 dontKnow · 6 almost · 7 ok |
| `reason`, `hinted` | Reason for the notice, the Almost or the Wrong; whether the hint was used |
| `mode` | 1 Review · 2 Practice. Only for the quotas and for auditing: no FSRS rule looks at the door |
| `origin` | Only on a word `intro`: 1 saved · 2 NVdB |
| `typed`, `elapsed_ms` | What was typed (up to 64 characters) and the time until answering |

- **Card key:** `kind` 1 → `rule`; `kind` 0 → `lemma·pos·skill·tense`. In Dart, an `extension type CardKey` (ARQ-47). The `cue` is not part of the key.
- **Indexes:** `(kind, rule, lemma, pos, skill, tense, at)` for the per-card fold, `(day)` for the quotas and a partial `(replaces)`, only where it is not `''`.
- **Size:** with 100 answers a day, ~36 thousand rows and ~3.5 MB a year ([open](../open.md)).
- The Review book planned `review_card`, `review_log`, `known_word` and `word_image`. None of them is used: the state comes from the log (ARQ-81), "Já sei" is a `known` row and images were left for after v1.

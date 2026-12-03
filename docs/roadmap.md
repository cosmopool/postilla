# Postilla: roadmap

Which version each requirement ships in. The specs ([spec](spec/README.md), [architecture](architecture/README.md)) still describe the whole product. This document gives the version of each id and how a requirement looks in a version that still lacks part of what it cites.

How to read:
- An id listed in a version ships as the spec describes it, except for the note in the "How it looks" table.
- When the spec or the architecture says "v1" or "v1.1" about Review and Practice, the version is Review's, which is now v2. The "v1.1" in [spec/out-of-scope.md](spec/out-of-scope.md) (occurrence index, pre-teaching, link from the entry to Practice) goes to [Later](#later).

---

Why a decision was made, when it is hard to undo, is in [adr/](adr/).

---

## Versions

| Version | What goes in |
|---|---|
| v1 | Library, Reader, Reader with translation with narration, reading progress, Dictionary (search and entry) and Settings (Languages, Library, Reading, Immersion, About). Offline first, with an embedded seed, and synced from the backend. |
| v1.1 | History and Saved, dotted underline, Export and Import, pronunciation (TTS), Report error, Send diagnostics and the `log` database, Share from the entry, backup exclusion (ARQ-79). Platform channels come in. |
| v1.2 | CI. |
| v2 | Review and Practice, with pipeline stage 5b. |
| Later | What the spec already defers from Review and Practice ([spec/out-of-scope.md](spec/out-of-scope.md)). |

---

## v1

### Functional spec

| Area | Ids |
|---|---|
| Offline | OFF-01..05, OFF-10..13, OFF-20..27, OFF-30..34 |
| Navigation | NAV-01..06 |
| Library | BIB-01..14 |
| Reader | LEI-01..16 |
| Reader with translation | TRA-01..10 |
| Dictionary | DIC-01..11 |
| Settings | AJU-01..04, AJU-08..10 |
| Accessibility | ACE-01..06 |

The Italian interface copy written for the v1 screens is final.

### How it looks in v1

| Id | In v1 |
|---|---|
| OFF-04 | The only writes are the settings, the tips already seen and reading progress. |
| OFF-30 | Only reading progress (per story, completed stories, last opened story), the reading and Library settings, Immersion, translation ratio, the language pair and first-use tips already seen. |
| OFF-32 | Only progress, which points to story + paragraph + sentence. No saved words (v1.1) and no answers (v2). |
| OFF-34 | Three databases: `user`, `stories` (the index) and `dict`. `log` ships in v1.1 (ARQ-70), and there is no Export or Import. |
| NAV-01 | Three tabs: Library · Dictionary · Settings. |
| NAV-06 | Tapping the active tab again: in Library, scrolls to the top; in Dictionary, goes back to the root. |
| OFF-26 | The notice has no "Atualizar na loja" link: opening a URL needs a platform channel, which comes in v1.1 (ARQ-73). |
| LEI-04 | Nothing saves: no gesture in the story, and the entry has no bookmark (DIC-08). |
| LEI-06 | The highlight stays the same. No dotted underline. |
| LEI-09 | More options has "Recomeçar do início" and "Marcar como lida"; "Relatar erro no texto" needs the email channel of v1.1 (ARQ-75). |
| LEI-10 | No saved count and no link to Saved. |
| DIC-08 | Entry app bar: back, the search pill and More options (Copy · Source). No bookmark and no Listen to pronunciation. |
| DIC-10 | Tab root with the search only: no `Histórico \| Salvas` and no More options. |
| ACE-02 | Without the session exception: when pushing, focus always goes to the back button of the new page. |

### Architecture

| Area | Ids |
|---|---|
| Overview | ARQ-01..04, ARQ-06..08 |
| Content | ARQ-10..15 |
| Updates | ARQ-20..29 |
| Databases | ARQ-30..33, ARQ-36..39 |
| App | ARQ-40..42, ARQ-44..49 |
| Reader | ARQ-50..53, ARQ-55, ARQ-56 |
| Dictionary | ARQ-60..66 |
| Diagnostics | ARQ-70 |
| System | ARQ-73 (the `audio` channel only) |
| Tests | ARQ-90..93, ARQ-95 |

| Id | In v1 |
|---|---|
| ARQ-33, `user` tables | `user` has `setting` (reading, Library, Immersion, translation ratio, language pair and tips seen) and `progress`. `history` and `saved` ship in v1.1; `answer`, in v2. |
| ARQ-38 | No topics taken out of Review. |
| ARQ-44 | Three tab `Navigator`s. The root one only pushes the Reader and the Reader's entry. |
| ARQ-45 | No `review/` folder. |
| ARQ-49, ARQ-70 | Failures go to the console. No `log` database. |
| ARQ-51, ARQ-53 | No dotted underline. The batch's lemmas only serve taps. |
| ARQ-64 | Only the NVdB band, for search suggestions and "Você quis dizer". No rank within the band. |
| ARQ-93 | Tests use the seed pinned by the lock (ARQ-14), plus the invented catalogue in `test/fixtures/` for the cases the real one lacks. |
| ARQ-94 | No CI. `dart analyze` and `flutter test` run on the machine. |

### Pipeline

- Stages 1 to 7 of [dictionary-pipeline.md](../../postilla-content/docs/dictionary-pipeline.md), without 5b.
- Sources: kaikki.org for it.wiktionary, the it.wiktionary dump, WikDict it-pt and en-pt, kaikki.org for en.wiktionary (gloss pivot only) and NVdB.
- Hand-written files: only the corrections file.
- Output in `out/`, compressed with gzip -9, and published to the public bucket as `dict/<sha256>.db.gz` plus `dict/latest` (`postilla-content` CONTRACT.md).
- From [architecture/pipeline.md](architecture/pipeline.md), everything goes in, except what is in v2 below.
- Stories come from `postilla-backend`, not from the pipeline.

### Progress

What the app does today for each v1 id, judged against the spec as narrowed by "How it looks in v1". Status: `done` · `partial` (what's missing) · `in progress` (slice) · `not started`. Audit of 2026-11-27; every slice updates its rows in the commit that delivers them (AGENTS.md).

Summary after the sync slice (2026-11-27): functional spec 73 done, 9 partial, 3 not started; architecture 40 done, 11 partial, 6 not started; ARQ-02 and the pipeline live in `postilla-content`. At the audit: 66/10/9 and 30/16/11.

#### Offline

| Id | Status | Notes |
|---|---|---|
| OFF-01 | done | No network code, so nothing waits on it. The narration exception has nothing to apply to yet. |
| OFF-02 | done | |
| OFF-03 | done | |
| OFF-04 | done | Reading progress is written on each signal (slice 17). |
| OFF-05 | done | A request that fails, is refused or stalls (15 s with no byte) goes to the log, and the next sync tries again; nothing shows on screen (sync slice, slice 19). |
| OFF-10 | done | Each flavor ships its seed: dictionary, every published story in `it` and `pt-BR` with its narration, the lists and the cursor (seed slice). |
| OFF-11 | done | First launch unpacks the dictionary while "Preparando o dicionário" shows, then applies the seed; the first sync starts from its cursor (seed slice). |
| OFF-12 | done | |
| OFF-13 | done | |
| OFF-20 | done | The Library syncs on cold start, tab return, back from the Reader and foreground: the feed, then the dictionary pointer, then the lists (dictionary slice). |
| OFF-21 | done | Every `.tilla` against its sha256 and the reader rules (sync slice); the dictionary against its size and sha256 (dictionary slice); a narration, downloaded or seeded, against its size and sha256, moved into place from `tmp/` (narration slice, slice 19). |
| OFF-22 | done | `dbSync`: a story's files are checked in `tmp/`, moved together, then one transaction (sync slice). |
| OFF-23 | done | Cards appear or change as each story applies (`indexChanged`); a new `dict.db` swaps in between two queries, an open Reader looks its words up again (`dictChanged`) and keeps its text (dictionary slice). Off screen (under the Reader, on another tab) the Library builds nothing, and its next visit loads the index (slice 9). |
| OFF-24 | done | A sync adds new ids to `arrival` and the count; the status line shows it (sync slice). |
| OFF-25 | done | A `removed` record deletes the story's rows and files (sync slice); its `progress` row stays and no screen shows it (slice 17). |
| OFF-26 | done | An unknown feed version or `change`, `.tilla` version, list version or dictionary major sets the flag and stops the sync; while it is set each sync reads the lists again, and a sync that reads the feed, the lists and `dict/latest` (a 404 counts) and meets no unknown version clears it (sync slice, #68, slice 19). No store link in v1 (see deviations). |
| OFF-27 | done | A 429 holds every backend call until its `Retry-After`, in the isolate's memory (sync slice). |
| OFF-30 | done | The language pair lives in the index's `state`, not in `user`. Reading progress lives in `progress` (slice 17). |
| OFF-31 | done | |
| OFF-32 | done | A story republished shorter clamps progress to the last paragraph and sentence on open (slice 17). |
| OFF-33 | done | |
| OFF-34 | done | Three databases (`user`, the index, `dict`); story text in `.tilla` files beside the index (sync slice). |

#### Navigation

| Id | Status | Notes |
|---|---|---|
| NAV-01..06 | done | |

#### Library

| Id | Status | Notes |
|---|---|---|
| BIB-01 | done | The kicker is one line with an ellipsis; check that a long name isn't cut. The card's state (slice 17). |
| BIB-02, BIB-03 | done | Slice 17. |
| BIB-04..11 | done | "Continuar lendo" leads the BIB-04 order and stories open at their progress (slice 17). |
| BIB-12 | partial | The wait uses real file presence and opens by itself when a sync brings the files; no download progress, since a sync doesn't report per-story progress. |
| BIB-13 | done | |
| BIB-14 | done | |

#### Reader

| Id | Status | Notes |
|---|---|---|
| LEI-01 | done | The dock has the transport once the narration is ready, then the translation button, which shrinks to fit at large text sizes (narration slice). The progress line, "N% lido" and More options (slice 17). |
| LEI-02..04 | done | Long press opens the word, tap marks the sentence (ADR 0006, slice 11). LEI-11's hint still says "Toque numa palavra" ([open](open.md) #61). |
| LEI-05 | partial | During playback a tap outside a word jumps to that sentence (narration slice); no double-tap guard yet. Tap = sentence in every state, a tap that stops a fling only stops it (slice 11). |
| LEI-06 | done | |
| LEI-07 | done | Slice 17. |
| LEI-09 | done | A bottom sheet like the Dictionary's (slice 17). |
| LEI-08 | done | |
| LEI-10..13 | done | LEI-13's narration length shows once the audio is on the device (narration slice). LEI-10's next story skips completed ones (slice 17). |
| LEI-14 | done | `dbNarration` returns the file or downloads it in the background, checked by size and sha256; the transport and the colophon's narration length appear only then; seeded stories have theirs (narration slice). |
| LEI-15 | done | Background playback and lock-screen controls (slice 14). Narration time line; opening an entry by long press (slice 11). `Transport` in the dock, the sentence mark in both halves, following, tap-to-jump, opening a word pauses, leaving stops (narration slice). The narration ending, also in the background, completes the story (slice 17). Lock-screen controls still to verify on physical iOS/Android devices. |
| LEI-16 | done | |

#### Reader with translation

| Id | Status | Notes |
|---|---|---|
| TRA-01..03, TRA-05 | done | |
| TRA-04, TRA-06 | done | Tap marks the pair, long press opens the word (ADR 0006, slice 11). |
| TRA-07 | partial | Not resynced on a text size change or rotation. |
| TRA-08 | done | Pairs come from the target and native `.tilla`, dropped when they don't line up (sync slice). |
| TRA-09 | done | |
| TRA-10 | done | |

#### Dictionary

| Id | Status | Notes |
|---|---|---|
| DIC-01..05, DIC-07, DIC-09, DIC-10 | done | |
| DIC-06, DIC-08, DIC-11 | done | Every word of definitions, examples and etymology opens its entry; search pill with suggestions over the entry; "Voltar à história" with 2+ entries (slice 11). |

#### Settings

| Id | Status | Notes |
|---|---|---|
| AJU-01..04 | done | AJU-04: Sobre loads its facts when the Settings tab is chosen and follows each sync while it is (slice 9). |
| AJU-09 | done | Settings › Reading (slice 11). |
| AJU-10 | done | Settings › Biblioteca and the "Progresso no Leitor" section of Settings › Leitura (slice 17). |
| AJU-08 | done | The picker offers the cached `GET /languages` list (refreshed by sync); a switch stores the pair with cursor 0 and resync, and the next Library visit syncs from the start (sync slice), or the sync already running at the switch does (slice 19). |

#### Accessibility

| Id | Status | Notes |
|---|---|---|
| ACE-01 | done | |
| ACE-02 | done | A pushed page's focus starts on its back button (the shared header's, `autofocus`); a tapped control takes focus first, so going back returns it there; keyboard reading moves focus into the Reader (focus slice). Checked with Flutter's focus in tests; what VoiceOver and TalkBack do with it isn't checked on a device. |
| ACE-03 | partial | "Marcar frase" and "Abrir verbete" custom actions (slice 11); not checked with VoiceOver or TalkBack on a device. |
| ACE-04..06 | done | |

#### Architecture

| Id | Status | Notes |
|---|---|---|
| ARQ-01 | done | |
| ARQ-02 | other repo | `postilla-content`. |
| ARQ-03 | done | |
| ARQ-04 | done | `.tilla.gz` from `<bucket>/stories/…` (sync slice); `dict/latest` and `dict/<sha256>.db.gz` (dictionary slice). |
| ARQ-06 | done | Built in, passed to `dbOpen`; `dev` uses staging's hosts, `prod` production's (sync slice). |
| ARQ-07 | done | `dict.db`, `.tilla` (`lib/db/tilla.dart`), the feed and the four list bodies (`lib/db/sync.dart`), each read as its owner documents it (sync slice). |
| ARQ-08 | done | Moved to `postilla-content/docs/` (docs stage 2). |
| ARQ-10 | done | Stories and the dictionary update apart: `.tilla` files per story (sync slice), `.opus` per narrated translation (narration slice), `dict.db` from `dict/latest` (dictionary slice), read even when the feed fails (slice 19). |
| ARQ-11 | done | `dict.db.gz` checked by the `.gz`'s sha256, bundled or downloaded, then kept unpacked; a `.tilla.gz` by its `.tilla`'s sha256 (seed slice). |
| ARQ-12 | done | `meta.version`'s major decides whether a downloaded build is used (dictionary slice). |
| ARQ-13 | done | One `dict` major (1) and one version of each format; anything else keeps what the app has and sets the OFF-26 flag; a rejected build isn't downloaded again (dictionary slice). |
| ARQ-14 | done | `content.lock` per flavor, `make seed` and `make fetch`, list bodies in `seed/<flavor>/` (seed slice). |
| ARQ-15 | done | |
| ARQ-20 | done | `dbSync` on the database isolate with `HttpClient`; a second trigger is dropped (sync slice). |
| ARQ-21 | done | Same sha with its file present downloads nothing; the latest record of a story decides removal (sync slice). |
| ARQ-22 | done | Cursor rule; a language switch mid-sync stops it before any write for the old pair (sync slice), and the same sync starts again from 0 with the new pair (slice 19); a sync that applies every record clears resync (sync slice). |
| ARQ-23 | done | Apply and the cold-start sweep (`lib/db/sync.dart`); the dev fixture installs its real stories' files the same way (sync slice). `file` is filled by sync, but the Reader finds files by sha. |
| ARQ-24 | done | `dict/latest`, a resumable download (`<files>/dict/<sha256>.db.gz.part`, Range), size and sha256, unpack, major check, live swap, the bundled copy deleted (dictionary slice). |
| ARQ-25 | done | `dbApplySeed` through the sync's apply, no arrivals; a newer seed applies like a feed page; a downloaded `dict.db` stays unless the seed's `meta.version` is higher (seed slice). Only first launch takes the seed's cursor (slice 19). |
| ARQ-26 | done | Apply adds new ids to `arrival` and the count in the story's transaction; removal deletes the `arrival` row (sync slice). |
| ARQ-27 | done | After a feed that returned records, sync refetches all four lists and replaces the `list` rows in one transaction when all four parse (sync slice). |
| ARQ-28 | done | Background playback metadata, permission and position sync (slice 14). Download on open, size and sha256, `audio/<id>/<lang>/<opus_sha256>.opus`; a new `opus_sha256` deletes the old file, a removal the story's audio; positions → sentence by binary search (narration slice). |
| ARQ-29 | done | Feed, list and `.tilla` bodies are parsed at the boundary; an unknown version or `change` sets the flag and stops the sync, a sync that reads the feed, the lists and `dict/latest` and meets none clears it; 4xx reasons go to the log; a 429 is held in memory (sync slice). |
| ARQ-30..32 | done | |
| ARQ-33 | partial | The language pair is in the index's `state`, not in `user.setting`. `progress` has the ARQ-33 columns (slice 17). |
| ARQ-36 | done | |
| ARQ-37 | done | Slice 17. |
| ARQ-38 | done | |
| ARQ-39 | done | |
| ARQ-40..42 | done | |
| ARQ-44..46 | done | |
| ARQ-47 | partial | Paragraph index and offsets are plain `int`s. |
| ARQ-48 | done | |
| ARQ-49 | done | |
| ARQ-50 | done | `parseTilla` turns each sentence's UTF-8 spans into UTF-16 indices with one table per sentence; `dbParagraphs` joins a paragraph's sentences by a space (sync slice). |
| ARQ-51 | in progress (slice 9) | Slice 9: the page's other parts (bar, title page, end, transport, translation button, divider) are reused like the paragraphs; left: the phone part of slice 9. Each paragraph is its own repaint boundary, and the Portuguese active sentence's two-ink text is laid out once per mark, not on every paint (reader scroll cost slice). |
| ARQ-52 | in progress (slice 9) | Slice 9: one extent function per measurement; the Library warms the Reader's text styles while idle; left: the phone part of slice 9. Lazy since 2026-11-27: each half measures every paragraph's height on open and builds only those near the screen; each paragraph reuses the painter that measured it; tops are prefix sums and the paragraph on the reading line a binary search (`test/split_test.dart`; `test/reader_test.dart` checks every paragraph gets exactly its text's height at every text size and a narrower width) (reader scroll cost slice). |
| ARQ-53 | done | |
| ARQ-55 | done | Slice 17. |
| ARQ-56 | done | |
| ARQ-60 | done | |
| ARQ-61 | done | Sentence capitals looked up in lowercase first in the Reader (slice 15); not yet in the entry's prose. |
| ARQ-62 | partial | Falls back to lowercase, not to `form_norm` with the backend's generated table (handoff §5). |
| ARQ-63..66 | done | |
| ARQ-70 | done | |
| ARQ-73 (audio) | done | Background audio session, lock-screen controls, interruptions and Android `MediaSessionService` (slice 14; no `POST_NOTIFICATIONS`, slice 19). `postilla/audio`: Kotlin with Media3 ExoPlayer + MediaSession 1.11.1, Swift with AVAudioEngine (narration slice / slice 7). |
| ARQ-90 | partial | The reader also reads the backend's golden `.tilla` files (`test/fixtures/golden/`, copied by `tool/fetch_fixtures.dart`), so both repos test the same bytes. Sync runs against `test/fake_server.dart` (staging's bytes, bad sha256s, unknown versions, 429s, dropped connections) and, on demand, real staging (`test/live/`). The older test files share one database per file. |
| ARQ-91 | done | |
| ARQ-92 | done | Device tests in `integration_test/` (`make test-device`): narration's sound against the marked text, run on the iOS 26.5 Simulator 2026-11-27. |
| ARQ-93 | done | Tests apply the production seed; the invented catalogue is the written exception, test-only (seed slice). |
| ARQ-95 | done | |
| ARQ-96 | done | Both flavors stay, each with its own environment's seed; the invented fixture left the app (owner's call, 2026-11-27) (seed slice). |

### Next slices

In order. A slice moves its ids to `in progress` when it starts.

1. **Sync and the `.tilla` reader.** Done in the app 2026-11-27 (local commits `2e8c2e0`..`18ad89d`), on staging and production (2026-11-27). OFF-20..27 (stories and lists), OFF-34, BIB-12, AJU-08, TRA-08, ARQ-04, ARQ-06, ARQ-07, ARQ-10, ARQ-20..23, ARQ-26, ARQ-27, ARQ-29, ARQ-50, ARQ-90. Plan of 2026-11-27:
   - backend: the 15 catalogue tags in the server's startup rows; the bucket's public domains (`content.…`, `staging-content.…`); `dict/latest` in both buckets;
   - backend: the 8 real stories as `story.json` folders in `postilla-backend/stories/`, narrated, published to staging, then to production after an end-to-end check;
   - app: `.tilla` reader (done: `lib/db/tilla.dart`, tests against staging's 16 files and every reader rule broken alone); the Reader reads paragraphs from `.tilla` and `stories.db` is gone from the app (done: no stories package, the file found by its sha256 under `stories/<id>/<lang>/`; the index's `file` column is still unused); until step 7 the dev app has no story files, so every story opens on `ReaderError` — owner's call, 2026-11-27; nothing in the app reads postilla-content's stories any more (`make content` builds only `dict`); list bodies and base URLs (done: `dbRefreshLists`, `lib/db/sync.dart`, tests against `test/fake_server.dart`); feed apply (done: `dbSync`, with the cold-start sweep; the dictionary pointer waits for slice 2); sync on every Library visit (done: tab switches are tracked by `currentTab`, since `IndexedStack` keeps hidden tabs' tickers running; `indexChanged` reloads the Library and a waiting Reader);
   - dev flavor always on staging, prod on production (done); the fixture keeps its 8 real stories with their published sha256s and files and staging's cursor, and syncs new ones (done: `tool/make_index_fixture.dart` reads staging's `.tilla` files, not postilla-content's `.txt`);
   - sync tests against an in-process fake server serving committed published bytes (done);
   - end-to-end against staging (done 2026-11-27: `test/live/staging_test.dart`, on demand with `flutter test --run-skipped -t live test/live/`; a fresh install and a `dev` install both sync and read every story; no device run: no Android emulator, and iOS has no `dev` scheme);
   - publish the 8 stories to production (done 2026-11-27: backend `v0.2.4` on both servers, the same 16 records on production as on staging; the R2 token rotation stays deferred, backend roadmap).
2. **Dictionary updates.** ARQ-24, the dictionary part of OFF-23, ARQ-11, ARQ-12, ARQ-13. Done 2026-11-27 (`dbSync`'s dictionary step, `test/dict_update_test.dart`); ARQ-11's check of the bundled `.gz` comes with the seed.
3. **Seed.** ARQ-25, OFF-10, OFF-11, ARQ-14, ARQ-93, ARQ-96. Done 2026-11-27: both flavors ship their environment's seed; the invented catalogue is test-only. A `dev` install made before the seed keeps the old fixture's invented stories (a reinstall clears them).
4. **Narration playback.** LEI-14, LEI-15, LEI-01's transport, LEI-05's jump, ARQ-28, ARQ-73 (`audio`), LEI-13's narration line. Done 2026-11-27; played on the iOS Simulator, still to hear on an Android phone.
5. **Focus.** ACE-02. Done 2026-11-27.
6. **Retire postilla-content's stories.** Its `stories/*.txt`, `src/stories.zig`, the `stories` command and `pack` entry, the `stories-v*` release tags, its `CONTRACT.md` sections, and the obsolete `docs/TILLA.md` and `docs/tilla.ksy` (the backend's `docs/tilla.md` replaced them). Left for later by the owner on 2026-11-27; that repo has uncommitted work of theirs in `docs/TILLA.md`.
7. **Narration seek on iOS.** LEI-15, ARQ-28. AVAudioPlayer → AVAudioEngine in `ios/Runner/AudioChannel.swift`, same `audio` channel. Done 2026-11-27: `ios/Runner/NarrationPlayer.swift`, checked on macOS with the engine rendering offline (after a seek, while playing or paused, the samples played are the file's from the target, lag 0 ms past Opus's 100 ms warm-up; pause, resume, the end and starting over too) and by the device test on the iOS Simulator. Integration tests (`test/narration_test.dart`) check that both buttons seek to the marked sentence's `start_ms`; the device test reads the player's own position, so it could not see this bug.
8. **Leftovers.** TRA-07 resync on size change and rotation; LEI-05 double-tap guard; ARQ-62 `form_norm` fallback with the backend's normalization table; ARQ-47 typed paragraph index and offsets; ARQ-90 one database per test; ARQ-33 where the language pair lives (decide); ARQ-08 move the dictionary docs to `postilla-content`; BIB-01 long kicker check.
9. **Reader scroll cost.** ARQ-51, ARQ-52, ACE-03; OFF-23 and AJU-04 for what it left. In progress again, at its end. Scrolling repainted the whole story's text every frame (no repaint boundary inside `SingleChildScrollView`), and the Portuguese paragraph with the marked sentence laid its text out twice on every paint; both fixed 2026-11-27 in `lib/reader/paragraph.dart` and checked in a profile build on a device (paint 4.6 ms, raster 5.1 ms on a janky frame). A focus or narrated-sentence change now rebuilds only the paragraphs whose marks changed (each paragraph's widget is reused while what it was built from is equal), and `ParagraphColors ==` compares all nine colors; still to check in a profile build. A profile recording on Android with a password manager's accessibility service on (which turns on Flutter's semantics) then showed semantics at 10–18 ms on 104 of 105 scroll frames: every paragraph built new word labels on each pass, and since `LocaleStringAttribute` has no `==` every word node counted as changed and the whole story went to the platform again each frame; the paragraph's label and its word configurations are now built once per text. The next recording (with Enhance Tracing on, which inflates it) left two spikes worth fixing: opening the translation laid out every Portuguese paragraph mid-animation (13.7 ms), and each half's scroll repainted its title page and end card. The Portuguese half is now built and laid out with the story, offstage while closed, and each half's scroll content is one repaint layer; a later recording showed the translation's open and close animations rebuilding the whole page on every frame (`_open`'s listener called `setState`; the divider's drag and snap did too), so the split's heights now follow the animation and the ratio through an `AnimatedBuilder` and the page rebuilds only when the animation starts and ends; all of it then checked in a profile build (2026-11-27: UI p50 1.7 ms, p90 3.3 ms, 24 of 1,401 frames over 8.3 ms). What remained was semantics while scrolling (5–9 ms a frame): Flutter marks every node under a scroll view for rebuild on each scroll, so each paragraph assembled its words again; each paragraph now hands back the same word nodes until its next layout (`test/reader_test.dart` checks each word's node against its painted rect after a scroll, a text size change and a narrower screen), still to check in a profile build. Each paragraph node was still resent to the platform on every scroll frame, so the cost grew with the story's length; the owner chose a lazy paragraph list (2026-11-27), which reverses ARQ-52's laid-out column: each half now measures every paragraph's height on open and builds only those near the screen, so layout, paint and semantics depend on the screen. Traced 2026-11-27 on a Galaxy S20 FE (120 Hz, Bitwarden's accessibility service on), profile build, no DevTools tracing, "L'ultimo autobus", against the build before it: scrolling UI p50/p90 6.3/9.0 ms → 3.3/4.3 ms and 36 of 237 frames over 8.3 ms → 0; scrolling with the translation open 32 of 188 → 0; opening and closing the translation 109 of 130 → 0 of 238; semantics while scrolling 5.8 → 2.4 ms. Narration with the translation open then spiked to 19 ms when a jump built new paragraphs (7.5 ms of it their text layout), so each paragraph now takes the painter that measured it: worst narration frame 12.3 ms, layout about 2 ms. Left: narration's mark changes still cost 9–12 ms in about one frame per sentence with the translation open (page rebuild, both halves' reveal, semantics of newly built paragraphs); one-off raster spikes on first use (glyph atlas growth, 19 ms; GPU program link, 26 ms, on a phone where Impeller fell back from Vulkan to OpenGL ES) and the first layout of the reading font (17.5 ms); the page's other widgets (bar, title page, end card, dock) still rebuild on each change; the Library under the Reader was seen rebuilding (6 `StoryCard` builds) while a story was open.
   In progress again since 2026-12-03, for everything it left (owner's call). Measured in `flutter test` with a throwaway probe: with the translation open, each narrated sentence updated about 560 elements (bar 91, title page 41, end 110, dock about 125, page structure about 150) to change the 44 of the paragraphs whose marks moved; both halves' lists were handed a new extent closure on each build, which lays a list out again; and the sync a Library visit starts usually ends after a story opens, rebuilding the Library (295 elements) and Settings (326) under the Reader, with eight queries. Done 2026-12-03: the page's other parts are reused like the paragraphs (ARQ-51), each half keeps one extent function per measurement (ARQ-52), and the Library and Settings reload only on screen (OFF-23, AJU-04, ARQ-20), so a narrated sentence updates about 180–210 elements, the page structure and those paragraphs (`test/narration_test.dart` and `test/sync_ui_test.dart` check that nothing else is built again); the Library lays the Reader's text styles out while the app is idle (`warmReaderFonts`). Left, on a phone (none connected on 2026-12-03): the mark frames in a profile build, whether the warm-up takes the 17.5 ms off the first story, and the glyph atlas and GPU program link spikes. Found along the way, not in this slice: a settings change rebuilds every page that watches settings (ARQ-42), the Library's cards under the Reader included; marking the first story's hint as seen rebuilt about 1,150 elements.
10. **Narration across Readers.** LEI-10, LEI-15. Done 2026-11-27 (`c02780a` and the next commit). The story "Próxima história" opens did not play: `pushReplacement` disposes the Reader it replaces after the next one loaded its narration, and the platform has one player and one event listener. Its `stop` unloaded the next story's file, and cancelling its event stream removed the next Reader's listener too, so the transport never showed Pause and the mark stopped following. The `Narration` that loaded last owns the player and the one event subscription; only the owner stops them, and the next owner's `listen` cancels the old subscription before opening its own. `test/narration_test.dart`'s fake player keeps the native rules (one player, `stop` unloads it, a cancelled stream drops the sink); its tests open a story from "Próxima história" and one after going back to the Library, on the seed alone. Found along the way and fixed in the commit after: opening or closing the translation cleared the narration's mark until the next sentence, on any story (`_toggleTranslation` cleared `_actP`/`_actS` but kept `_cur`); it now clears only a tapped sentence.
11. **Gestures, entry and narration time line.** Done in the app 2026-11-28 (`e4acbfb`, `e604486`, tests `013d566`), seen on the iOS Simulator. Every behavior has a widget test (`test/narration_test.dart`, `test/settings_test.dart`); a tap mid-fling needs no code, Flutter's `Scrollable` ignores child taps while it flings. The device test (`integration_test/`) failed 2 of 5 runs on "Ouvir de novo" with the app also open by hand on the simulator, cause not found. Books redrawn (book-leitor, book-leitor-traducao, book-dicionario); the prototypes that chose the look were folded into them and deleted. Still to do: VoiceOver/TalkBack on a device, open #61. LEI-02, LEI-03, LEI-05, LEI-15, TRA-04, TRA-06, DIC-06, DIC-08, DIC-11, AJU-09, ACE-03; [ADR 0006](adr/0006-reader-tap-is-the-sentence.md). Tap = sentence and long press = word in the Reader; every word of the entry opens its entry; search pill in the entry app bar with suggestions over the entry; "↩ Voltar à história" at the bottom with 2+ entries; "Toque no texto" and long-press duration in Settings › Reading; narration time line on the dock.
12. **Settings book.** A design book for Settings, which has none: Idiomas first, with the two rows and the AJU-08 note; Reading; Immersion without onboarding (AJU-03); Review with the three AJU-07 items; Data with Export and Import (AJU-05); About with the en.wiktionary credits and the app's colophon (AJU-04, OFF-13).
13. **Review book.** Redesign `book-revisao.html` after the Review and Practice rethink; until then it carries an outdated notice.
14. **Background narration and lock-screen controls.** Done 2026-12-01. `LEI-15`, `DIC-08` (TTS pause rule documented for v1.1), `ARQ-28`, `ARQ-73`. Continue narration in background/lock screen while the Reader is open; iOS `UIBackgroundModes: audio` + `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` and Android Media3 `MediaSessionService` (`−10 s · Play/Pause · +10 s`, interactive scrubber, story title + author or `Postilla` + app icon); pause without auto-resume on headphone unplug / audio focus loss, duck on short prompts; Android 13+ in-app notification dialog (`Permitir` / `Não permitir`) on first Play before `POST_NOTIFICATIONS` with silent fallback; in-memory position sync on return to Reader (SQLite `progress` persistence stays in v1.1 `ARQ-55`). Verified with `flutter test` (169 passed, 1 live skipped), standalone `test/narration_test.dart` (26 passed), iOS release build (`Runner.app`), and Android prod release APK; lock-screen controls still to verify on physical iOS/Android devices.

15. **Sentence capitals.** Done 2026-12-01. ARQ-61. A long press on *La*, *A*, *E*, *Io* or *Nella* opening a sentence found the abbreviation, the letter or the name before the article, preposition or pronoun; the Reader now looks a sentence's capitalized first word up in lowercase first, the rule the backend's `band_words` follows. Left: the same in an entry's prose (DIC-06, ARQ-67), whose word comes from the text position and does not know its sentence.
16. **Dictionary build date.** Done 2026-12-01. AJU-04, OFF-23. Settings › Sobre loaded the dictionary's version once, so after a live update it kept showing the old one until a restart; it now reloads on `dictChanged`. The "Dicionário" row also shows the day the build was made (`meta.build_date`, postilla-content from dict 1.1.1) before the Wiktionary dump date, which only changes when the source dump does.
17. **Reading progress.** Done 2026-12-02. BIB-01, BIB-02, BIB-03, BIB-04, BIB-07, BIB-09, LEI-01, LEI-07, LEI-09, LEI-10, LEI-15, AJU-10, OFF-04, OFF-25, OFF-30, OFF-32, ARQ-33, ARQ-37, ARQ-55. Moves reading progress from v1.1 into v1: a `progress` table in `user`; the Reader saves the narration's sentence or, after a scroll with narration stopped, the paragraph on the reading line, reopens there, and marks the story "Lida" at its end; the dock's progress line and "N% lido"; card states and "Continuar lendo" in the Library; "Mais opções" with "Recomeçar do início" and "Marcar como lida"; the next story skips finished ones; Settings › Biblioteca and Settings › Leitura show or hide the bar and the percentage. Verified with `flutter test` (184 passed, 1 live skipped), `test/progress_test.dart` driving the app on the seed. Open after it: #62 (the dock line on a story finished by scrolling), #63, #64.
18. **Book follow-ups.** Not started. Found while redrawing the books for slice 17:
    - Slice 17 settled open #60: "Mais opções" is a bottom sheet of rows (`.ui-sheet` + `--compact` `.ui-row`), as the Reader and the entry do in the app. `book-dicionario` and `book-revisao` still mock those actions in a toast, and `book-revisao` › Em aberto still asks the brand lead for a `.ui-menu` (A6): draw the sheet and drop A6.
    - The settings field of Ajustes › Leitura and Ajustes › Biblioteca is a `--type-small` muted label, a full-width `.ui-segmented` and a `--type-meta` hint; `.ui-field` has a caps `.ui-label` and keeps the control at its own width. A shared variant (a request to the brand lead) would replace `book-biblioteca`'s local `lib-set__*` classes.
    - `book-biblioteca` says "Sem tradução" follows Imersão › Navegação, while the app takes it from Rótulos e botões; its Imersão screen draws `.ui-segmented` at its own width, the app at full width. Reconcile.
19. **Bug review.** Done 2026-12-03; the lines marked "device" are still to confirm on a phone. Four reviewers, one per area, did the review on 2026-12-02, and each finding was then checked again. How each was checked:
    - "test": reproduced in a widget test on the seed;
    - "data": checked against the seed's `dict.db`;
    - "simulator": seen on the iOS Simulator;
    - "code": traced in the code only;
    - "device": still to confirm on a phone.

    #65, #66, #67 and #68 were decided on 2026-12-02, #69 to #74 on 2026-12-03.
    - Progress:
      - Done 2026-12-02, #65 (a). Leaving the Reader or the app while the text still moved lost the progress since the last stop, which was saved only when a scroll ended (LEI-07; test: left mid-fling at paragraph 3 of 13, and nothing was saved). With a marked sentence, the dock line stayed on that sentence until the scroll stopped (test). Each paragraph is now saved as it reaches the reading line and the end as soon as its block is fully on screen, and the first movement gives the line back to the reading progress (`test/progress_test.dart`).
      - Done 2026-12-03. The Reader reopened short of the saved paragraph, and "Marcar como lida" stopped short of the end, when paragraph lengths varied (LEI-07, LEI-09; test: "Lettera da Trieste" was left at paragraph 11 and reopened at 6, and a scroll there saved 6; "Marcar como lida" from its title page left the end block unbuilt): `_restore` and `_markRead` clamp to `maxScrollExtent`, which the lazy list only estimated until its last paragraph was built. Each half's list now takes its whole extent from the measured heights (ARQ-52), so the story reopens at its paragraph and "Marcar como lida" reaches the end (`test/progress_test.dart`).
      - Done 2026-12-02, #66 (b). A completed story stayed "Lida" when reread, and a scroll after the end saved the paragraph it stopped on, so the story reopened mid-story (test; BIB-09). Reopened, a completed story is now in progress again from its first saved progress, and reaching the end makes it "Lida" again. After the end, the session that finished it saves nothing more, whether a scroll, a tap or the narration, until "Recomeçar do início" (`test/progress_test.dart`).
      - Done 2026-12-03. Android: "Próxima história" saved the previous story's progress as its first sentence. The next story's `load` makes ExoPlayer send position 0, and the old Reader's subscription was still listening (LEI-07, ARQ-55; code). Only the Reader that loaded the narration last hears its events now (ARQ-55), so the story left keeps the sentence its narration marked (`test/narration_test.dart`, whose fake player now sends position 0 on `load` and answers once the file is prepared, as ExoPlayer does).
      - Done 2026-12-03. When the narration loaded, the title page gained the narration length line, so the text moved down about 16 px, after the restore or mid-reading (LEI-13; test: paragraph 3, restored on the reading line, moved down 16 px). The narration length now joins the reading time on its row, "2 min · narração de 4:12", as the reader book draws it, so the title page keeps its height and the text stays (`test/progress_test.dart`).
      - Done 2026-12-03. Where the "Leitura" row had no room for "2 min · narração de 4:12" (large system text), the row still gained a line when the narration loaded, and the text moved down (LEI-13; test: in the test font, whose glyphs are 1 em wide, the row wraps at 402 px and the text moved 40 px). A narrated story's row now keeps the room of that line from the start, unseen and unannounced until the audio is on the device, so the title page keeps its height at any text size (`test/progress_test.dart`). Decided in #74: the room stays; the blank line it leaves under "2 min" with large text, until the audio arrives, says nothing about narration.
    - Dictionary:
      - Done 2026-12-02, #67 (a). In dict 1.0.0, 1,088 (word, pos) pairs had more than one row, and the app opened the first one: "è" opened essere's auxiliary entry, "risa" riso "rice", and "corsi" corso "Corsican" (DIC-01, LEI-02; data). From dict 1.2.0, postilla-content's build joins each pair into one entry (`src/dict.zig`): the senses in one list, the largest section first (`order` in `corrections.tsv` keeps Wiktionary's for braccio, calcio, comune, verde, staccare, accostare, frenare, governare and soffiare); where the sections differ, each sense starts with its section's label, and each `flex` form lists the senses it holds for, which the Flexão table shows ("bracci 2–5"; `test/db_test.dart` and `test/app_test.dart`, on the seed). dict 1.2.0 was published to staging and production on 2026-12-03, and the seed pins it.
      - Done 2026-12-03. In an entry's prose, shortened words such as "po'", "mo'" and "di'" lost their apostrophe and showed "Sem verbete": `_wordRe` allowed an apostrophe only between letters (DIC-06; data). The word pattern now keeps a final apostrophe, and a word that then finds nothing is looked up again without it, so a word before a closing quote (‘sterco’) still opens its entry. In the seed's prose, 420 word occurrences that showed "Sem verbete" now open an entry (`test/narration_test.dart`).
      - Done 2026-12-03. In an entry's prose, a word in quotes that is also an elided form opened the elided one: ‘da’ in davanti's etymology opened dare (da') instead of da, 5 times in the seed. The press highlight of a word before a closing quote also covered the quote (DIC-06; data). An apostrophe that closes a quote opened with ‘ is no longer part of the word, so ‘da’ opens da and the press covers only the word; in the seed's prose, 207 words end that way (`test/narration_test.dart`).
      - Done 2026-12-03. `test/narration_test.dart` "the entry search with no result says so…" waited a fixed `settle` (about 0.4 s of real time) for a search whose first "Você quis dizer" builds the trie in about as long (0.35–0.4 s here), so it failed when the machine was busy: 4 times on 2026-12-03, at load averages of 60 to 200 (test). `settle`, now one helper in `test/content.dart` instead of three copies, waits in each round for the database isolate to answer a request sent after the previous frame, so a busy machine makes a test slower instead of failing it: with 48 busy processes on 12 cores, the test failed 3 runs of 3 before and passed 3 of 3 after.
    - Narration:
      - Done 2026-12-03. On Android, a tap on a sentence after the narration ended started playback with no audio focus and no notification: ExoPlayer kept `playWhenReady` at the end, and the tap's `seek` left the end state (LEI-05). The player now pauses when it reaches the end, so the tap only moves the mark, and Play starts from it with focus and the media controls (code; device still to confirm).
      - Done 2026-12-03. On Android, the media notification showed Previous and Play/Pause instead of −10 s · Play/Pause · +10 s, and Previous went to 0:00, which marked and saved the first sentence (LEI-15, ARQ-73). The session now gives the notification and the lock screen −10 s · Play/Pause · +10 s, and no controller gets previous or next, so a headphone's previous does nothing, as on iOS (code; device still to confirm).
      - Done 2026-12-03. On Android, after the paused notification was swiped away, Play played nothing (LEI-15): the swipe stops the player, `play()` didn't prepare it again, and the foreground service that `play()` started never called `startForeground`, which Media3 does only for a player that is buffering or ready. Play now prepares an idle player first, so it resumes where it paused, and Media3 brings the service to the foreground and the notification back (code; device still to confirm).
      - Done 2026-12-03. On Android, swiping the app away from Recents while it played left a player that nothing controlled: no progress was saved, and the reopened app showed Play while the audio kept playing (LEI-15). LEI-15 keeps playing in the background only while the Reader is open, so closing the app now leaves the Reader: the service pauses the narration and stops, which ends the media controls (code; device still to confirm).
      - Done 2026-12-03. On Android, nothing released the `AudioChannel` of a Flutter engine that was destroyed: after a swipe from Recents its paused player stayed allocated until the process died, and when `MainActivity` was recreated by a configuration change it doesn't declare (bold text, for example), the old engine's narration kept playing with nothing controlling it (LEI-15). `MainActivity` now releases the channel with its engine: the narration stops, the media controls end and the player is freed, as when the learner leaves the Reader (code; device still to confirm).
      - Done 2026-12-03. Android 13+: denying the notification permission didn't hide the narration's media controls, because notifications of media sessions are exempt from `POST_NOTIFICATIONS`, so the in-app dialog before the first Play changed nothing the learner saw (LEI-15, ARQ-73). Decided in #69: the dialog goes, the app neither declares nor asks for the permission, and LEI-15 says the media controls show even with the app's notifications off. Checked on an Android 16 emulator with no notification permission: the first Play plays at once, the notification shade shows the media controls (title, "Postilla", −10 s · Pause · +10 s, scrubber), and the narration plays on with the screen off (a phone still to confirm).
      - Done 2026-12-02. iOS: a route change (headphones, AirPods) or an interruption moved the position back to the last Play or seek, and that sentence was saved; `pause()` read `node.lastRenderTime`, which is nil once the engine has stopped (LEI-15; device). The position is now the last one read while the engine ran, at most 100 ms old, so the pause keeps the sentence being read (code, and on macOS with the engine rendering offline; device still to confirm).
      - Done 2026-12-03. iOS: navigation prompts paused the narration for good instead of ducking it (LEI-15; device). Apps that use `.interruptSpokenAudioAndMixWithOthers` interrupt `.spokenAudio` sessions, and an interruption pauses without resuming. The session is now in the default mode, so the system ducks the narration under a prompt; a call, Siri or another media app still pauses it without resuming (code; device still to confirm).
      - Done 2026-12-03. iOS: the engine never stopped on pause or at the end, and loading the next story while one played ("Próxima história") deactivated the session before the engine stopped (LEI-15; device). So deactivating the session failed, other apps weren't told to resume, and the app kept running in the background. Pause, the end and a seek to the end now pause the engine, and `load` stops the player before it deactivates the session (code, and on macOS with the engine rendering offline; device still to confirm).
      - Done 2026-12-03. iOS: connecting headphones or AirPods while the narration played could pause it (LEI-15; code). When the new route's format differed, the engine stopped itself, and `NarrationPlayer` took every configuration change for a pause, while LEI-15 pauses only on a disconnection. The player now starts the engine again and plays on from the position, at most 100 ms back. A disconnection still pauses at the position, whichever of the two notifications comes first: the route change pauses, and so does a configuration change that moves the output to the built-in speaker or receiver from elsewhere, so the narration never restarts on the speaker (code, and on macOS with the engine rendering offline; device still to confirm).
      - Done 2026-12-03. iOS: when a disconnection moves the output to another external one with a new format (wired headphones unplugged while a Bluetooth speaker is connected) and the configuration change comes before the route change, the narration starts again there until the route change pauses it a moment later. The speaker rule catches only a fallback to the built-in speaker or receiver (LEI-15; code). Decided in #73: kept. The case needs two external outputs and a format change, the moment is as short as the one no fix can remove when the format stays the same, pausing whenever an external output in use is gone would also pause when one takes over from another still connected, and holding until the route change needs a timeout only a device can confirm.
      - Done 2026-12-03. The replaced Reader's `dispose` checked ownership before an await, so its stop could reach the player after the next Reader's `load` and unload the story that had just loaded (code; narrow window). It now sends the stop before it awaits anything (`test/narration_test.dart`).
      - Done 2026-12-03. The device test (ARQ-92) could fail before it played anything (simulator, 2026-12-03: 4 of 8 runs). The `dev` flavor syncs with staging while the Library is on screen, and staging now has two stories past the dev seed's cursor 16 ("La Lupa, parte prima (adattata)" among them), so "Il treno per Bologna" could end up under the tab bar or off screen when the test tapped it without scrolling to it. On an iPhone 17e simulator its card was never built, so the test timed out waiting for it. The test now waits for the Library's first card and scrolls to the story before tapping it (iPhone 17e simulator: the old test failed 4 runs of 4, the new one passed 4 of 4).
    - Data and sync:
      - Done 2026-12-03. An error while writing a downloaded narration (a full disk, for example) killed the db isolate, so every later query waited forever: progress stopped saving and the Dictionary stayed blank until a restart (OFF-04, OFF-05). A database that couldn't be opened at startup killed it too, and "Preparando o dicionário" spun forever (OFF-12). A narration that can't be written now goes to the log and downloads again on the next open (LEI-14); databases that can't be opened end startup with a failure, not a wait (`test/sync_test.dart`, `test/seed_test.dart`). Decided in #71: that failure has a screen of its own instead of "Não foi possível preparar o dicionário.", which named the dictionary even when `user.db` failed: "Não foi possível abrir os dados do app", "Se faltar espaço no aparelho, libere um pouco e toque em Tentar de novo." and "Tentar de novo", under the `hard-drive` icon (`test/seed_test.dart` starts the app with a `user.db` that can't be opened).
      - Done 2026-12-03. There was no read timeout: a stalled response kept `syncing` set, so no sync ran again until a restart (OFF-05, OFF-20). A request that gets no byte for 15 s, waiting for the answer or mid-body, now fails like a dropped connection and the next sync runs; a stalled dictionary download resumes from what arrived (`test/sync_test.dart`, `test/dict_update_test.dart`).
      - Done 2026-12-03. The seed moved the cursor past removals it doesn't carry whenever the stored cursor was below the seed's, so a device updated past a removal kept the removed story (OFF-25), and a language switch cold-started before its resync jumped to the seed's cursor and skipped the new pair's records (AJU-08). Only first launch, with no cursor stored yet, now takes the seed's cursor; on any other launch the seed applies its records and the next sync reads from the stored cursor (`test/seed_test.dart`).
      - Done 2026-12-03. A failed feed (backend down, 429) also skipped the dictionary check, although the dictionary comes from the bucket (OFF-27, ARQ-10). A sync whose feed fails (no answer, an error status, a 429's wait, a broken body) now still reads `dict/latest` and swaps in a new build (`test/dict_update_test.dart`).
      - Done 2026-12-02, #68. A sync whose feed was empty cleared the unknown-format notice, although the lists it couldn't read were not checked again (OFF-26 vs ARQ-29; code). While the notice is up, each sync now reads the lists again, and only a sync that reads the feed and the lists and meets no unknown format clears it; a list that doesn't come back keeps it (`test/sync_test.dart`).
      - Done 2026-12-03. A sync that couldn't read `dict/latest` counted the dictionary as known, so it cleared a notice that a rejected dictionary raised, and the next sync that read the pointer raised it again: `_updateDict` returned ok for any answer but 200 (OFF-26, ARQ-29). The notice now clears only when a sync reads the feed, the lists and `dict/latest`; a 404 counts as read (nothing published), while no answer, an error status or a build it couldn't download and check keeps it (`test/dict_update_test.dart`).
      - Done 2026-12-03. Seed narrations were written in place after the cursor had moved, so a failed or killed write left a truncated `.opus` that `dbNarration` kept using, and the seed never ran again to replace it (OFF-21). Each is now written to `tmp/` and moved into place before the first launch stores the cursor, so a launch that fails or is killed midway runs the seed again at the next one (`test/seed_test.dart`; the move into place: code).
      - Done 2026-12-03. A language switch made while a sync ran was dropped until the Library was entered again: the running sync stopped at the switch without syncing the new pair, and a Library visit during it was dropped, so the Reader's wait never ended (AJU-08, BIB-12). The sync running at the switch now starts again from 0 with the new pair, and the wait ends once the story's files apply (`test/sync_ui_test.dart`, `test/sync_test.dart`). Decided in #72: the AJU-08 note no longer promises the next visit to the Library, since a switch during a sync downloads at once: "Ao trocar, o app baixa as histórias no novo idioma. Você continua lendo enquanto isso."
    - Reader:
      - Done 2026-12-03. A highlighted word stayed highlighted after a tap on another sentence. A long press that the system cancelled left the word highlighted with its handles, which kept a scroll from clearing it (LEI-06; code). The next tap now clears the highlight, on whatever sentence, and a cancelled long press leaves no highlight (`test/narration_test.dart`).
      - Done 2026-12-03. Releasing the divider above 82% first reopened the translation to the saved ratio, then closed it (TRA-03; test: on release the Italian half dropped from 647 to 347 px). The translation now closes from where the divider was released, and opens again at the saved ratio (`test/split_test.dart`).
      - Done 2026-12-03. With the translation closed, marking a sentence announced its Portuguese translation, which gave away the translation the learner hid, and a story with no translation announced nothing (ACE-03, ACE-05; code). Decided in #70: with no other half on screen the announcement reads the Italian sentence, in the screen reader's voice since an announcement carries no language; beside the translation it still reads the other half's sentence. `test/reader_test.dart` covers the three cases.
      - Done 2026-12-03. Marking a sentence announced "Parágrafo 3, 2.", while the copy in book-leitor-traducao says "Parágrafo 3, frase 2." (ACE-03, ACE-05; code). The announcement now names the sentence, in Italian too ("Paragrafo 3, frase 2.").
      - Done 2026-12-03. "Próxima história" opened without the BIB-12 wait for files not yet on the device: it took the index state the Reader opened with and no file presence (code). It now reads the stories and the index state as it opens, as the Library does, so the story waits for its files (`test/narration_test.dart`, after a switch to English with no sync).
    - Library, Settings and navigation:
      - Done 2026-12-03. Android back followed the tab whose Navigator changed last, not the tab on screen. On a tab root it could do nothing, and it could leave the app while an entry was open (NAV-04; code). Each tab now has its own `NavigatorPopHandler`, enabled only while the tab is on screen: back closes the page open in that tab, and on its root it leaves the app (`test/app_test.dart`).
      - Done 2026-12-03. iOS Reduce Motion was ignored: `Motion.of` and `PushRoute` read only `disableAnimations`, which iOS never sets. With Android's "Remove animations", `PushRoute` dropped the edge swipe along with the transition (ACE-01; code). `Motion.of` now also reads `reduceMotion`, and `PushRoute` takes its duration from `Motion.of`, so with either setting a page comes in and leaves at once, and the edge swipe still takes it back (`test/app_test.dart`).
      - Done 2026-12-03. With iOS Reduce Motion, the bottom sheets still slid: Gênero and Tema, the Reader's two sheets and the entry's "Mais opções". Their routes kept Flutter's own durations, and Flutter reads `reduceMotion` nowhere; Android's "Remove animations" cut them to a frame (ACE-01; code). Each sheet now takes its animation from `Motion`, so with either setting it is in place at once (`test/narration_test.dart`).
      - Done 2026-12-03. The Gênero and Tema sheets reached under the status bar, because inside the sheet `padding.top` was 0 (simulator). The facet sheets now open inside the safe area and take its height less 20, so the tall ones stop 20 below the status bar, as `.ui-sheet--tall` draws them (`test/library_test.dart`).
      - Done 2026-12-03. Ajustes › Sobre kept the story count and the sync cursor from boot until a dictionary update or a restart (AJU-04, OFF-13; code). Settings now reloads them whenever a sync writes the index, a dictionary update included (`test/sync_ui_test.dart`).
      - Done 2026-12-03. An unknown genre's "Outros" came from two places: from Rótulos e botões in the index, facets and search, and from Navegação on the card. The next-story line also showed " · 12 min" for such a story (BIB-06, BIB-11; code). "Outros" now follows Navegação everywhere, like any genre name, and the next-story line reads "Outros · 12 min" (`test/app_test.dart`).
      - Done 2026-12-03. `dart analyze` reported two issues in `lib/library/library.dart`, both from 2026-11-18: `gName` was never used (`unused_element`), and `TickerMode.getNotifier` was deprecated in favor of `TickerMode.getValuesNotifier` (code). `gName` is gone and the Library reads `TickerMode.getValuesNotifier`, so `dart analyze` finds no issues; the Library still syncs when the Reader closes (`dart analyze`, `test/sync_ui_test.dart`).
20. **Sections with no senses.** Not started. DIC-01; data. Since dict 1.2.0 joins a lemma's Wiktionary sections (#67), a section with no senses adds nothing to the entry: in dict 1.2.0, 173 joined lemmas have one, 46 of them in the NVdB bands. For servire, scoppiare, miseria, penetrare, letto (aggettivo) and tipico, it is the main sense's section, so the entry shows only the others (servire only its transitive senses; miseria only the plant; tipico only a sense that reads "tipico"). Find why the kaikki extraction leaves those sections empty, in postilla-content.
---

## v1.1

| Id | What goes in |
|---|---|
| OFF-32 | Saved words survive content updates. |
| OFF-34 | The `log` database and Export and Import of `user`. |
| OFF-40, OFF-41 | Listen to pronunciation (TTS). |
| LEI-04, LEI-06 | Saving through the entry bookmark; dotted underline. |
| LEI-09 | Report error in the text. |
| LEI-10 | Saved count and link to Saved. |
| DIC-08 | Bookmark, Listen to pronunciation and Share. |
| DIC-10 | `Histórico \| Salvas` selector and More options. |
| SAL-01..05 | History and Saved, without the "Revisão" origin (v2). |
| AJU-05 | Export and Import. |
| AJU-06 | Send diagnostics. |
| ARQ-34, ARQ-35 | `saved` and `history`, without the `answer` part. |
| ARQ-43, ARQ-54 | Rereading saved items and dotted underline. |
| ARQ-70..72 | `log` database and diagnostics. |
| LEI-13 | The license name becomes a link (ARQ-73). |
| ARQ-73..78 | Platform channel: TTS, e-mail, share sheet, file picker, opening a URL; Export and Import. |
| ARQ-79 | `dict`, `stories` with its story and audio folders, and `log` out of the system backup. |
| ARQ-84 | Only `history.day`, with the rollover at 4 a.m.. |

`setting` gains the Saved sort order.

## v1.2

| Id | What goes in |
|---|---|
| ARQ-94 | CI on GitHub Actions. |

## v2

| Where | What goes in |
|---|---|
| Functional spec | [spec/review.md](spec/review.md) (REV-*) and [spec/practice.md](spec/practice.md) (TRE-*); NAV-01 with the 4th tab; NAV-06 on the Review tab; NAV-07; the "Revisão" origin of SAL-01; the SAL-02 cards (REV-03); the answers in OFF-30 and OFF-32; AJU-07; the session exception in ACE-02; ACE-07. |
| Architecture | ARQ-80..89; the `answer` part of ARQ-35; the ARQ-38 topics taken out of Review; the rest of ARQ-84; the `answer` table; the Review open items in [open](open.md). |
| Pipeline | Stage 5b: practice features, `rule`, `drill`, `rules.toml`, article exceptions, Morph-it! and the divergence report. In [architecture/pipeline.md](architecture/pipeline.md), the rows for `entry.data`, `rule`, `drill`, curated items, new sources, report and `rule.id`. The open decisions for 5b in [dictionary-pipeline.md](../../postilla-content/docs/dictionary-pipeline.md#decisões-em-aberto). |
| Open | Items #12 to #23 and #25 to #29 of [open](open.md). |

## Later

- What [spec/out-of-scope.md](spec/out-of-scope.md) defers from Review and Practice: images on the card; occurrence index; pre-teaching of the next story; link from the entry to Practice; content above A1; dedicated handling for a word that falls into Again repeatedly.
- **One narration player in C, called through FFI** (ARQ-28, ARQ-73): libopusfile decodes and seeks to the exact sample, miniaudio plays (AAudio on Android, Core Audio on iOS), and the position counts the frames the audio callback really played. Swift and Kotlin keep only the audio session, audio focus and interruptions. Why:
  - one player on both platforms instead of two system players, each with its own Ogg Opus quirks (AVAudioPlayer's broken seek was found only by ear, 2026-11-27);
  - the same C builds for macOS, so `flutter test` can decode the real narration and check that the samples played after "Frase anterior" or "Ouvir de novo" are the file's samples at the sentence's `start_ms`, faking only the speaker (ARQ-90: only I/O is faked); today only a device can show the sound against the text, and the device test can only read what the player reports;
  - the audio thread is C, so no garbage collector or busy UI can starve it (unlike a Dart decoder feeding a native PCM sink).
  Not now because it costs a native build for every target (Android ABIs, iOS device and simulator, macOS for tests, through Flutter's build hooks or prebuilt libraries), C shared between the audio callback and FFI calls that needs locks and sanitizer runs, and three C libraries to keep current; AVAudioEngine fixes the bug in one Swift file.
- The rest of [spec/out-of-scope.md](spec/out-of-scope.md) stays out of scope, with no version.

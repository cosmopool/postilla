# Postilla: roadmap

Which version each requirement ships in. The specs ([spec](spec/README.md), [architecture](architecture/README.md), [dictionary-data.md](architecture/dictionary-data.md), [dictionary-pipeline.md](architecture/dictionary-pipeline.md)) still describe the whole product. This document gives the version of each id and how a requirement looks in a version that still lacks part of what it cites.

How to read:
- An id listed in a version ships as the spec describes it, except for the note in the "How it looks" table.
- When the spec, the architecture or a decision **Dn** says "v1" or "v1.1" about Review and Practice, the version is Review's, which is now v2. The "v1.1" in [spec/out-of-scope.md](spec/out-of-scope.md) (occurrence index, pre-teaching, link from the entry to Practice) goes to [Later](#later).

---

## v1 decisions

| Decision | Date |
|---|---|
| v1 has Library, Reader, Reader with translation, Dictionary and Settings, all offline. | 2026-10-26 |
| Out of v1: Review and Practice ([spec/review.md](spec/review.md), [spec/practice.md](spec/practice.md)); History and Saved ([spec/history-saved.md](spec/history-saved.md)) and the dotted underline; reading progress (LEI-07, BIB-02, BIB-03, Continue reading, story states); Report error (LEI-09) and Send diagnostics (AJU-06); TTS pronunciation (OFF-40, OFF-41); Export and Import (AJU-05); Share from the entry (DIC-08). | 2026-10-26 |
| No custom platform channel in v1 (ARQ-73), except the `audio` channel for narration (2026-11-13). Exception: the `path_provider` package, only to find the app support folder where the databases live. | 2026-10-27 |
| Tab bar with 3 tabs: Library · Dictionary · Settings. | 2026-10-26 |
| The pipeline is written in Zig 0.17, with dependencies through the Zig package manager (ARQ-02). Closes D23. | 2026-10-26 |
| Pipeline stage 5b (practice features, `rule`, `drill`, `rules.toml`, Morph-it!) is out entirely until v2. | 2026-10-26 |
| Frequency from NVdB (ARQ-64), band only (1 fondamentale · 2 alto uso · 3 alta disponibilità): the list has no per-word rank. The list has no reuse license (the Internazionale PDF says "Tutti i diritti riservati"); the owner decided to use it anyway. The bands were extracted once from the PDF into `nvdb.tsv` in `postilla-content`. | 2026-10-27 |
| PT gloss: WikDict it-pt + pivot through en.wiktionary (pipeline stage 4). | 2026-10-26 |
| A single corrections file, lemma + class + field → value. | 2026-10-26 |
| `entry.data` in JSON. | 2026-10-26 |
| The Imperative is the 5th tense of the entry's Conjugation (DIC-05). | 2026-10-26 |
| Credits in Settings › About: Wikizionario, en.wiktionary, WikDict and NVdB (AJU-04). | 2026-10-26 |
| Fixed source line on every entry: "Fonte: Wikizionario, Wiktionary, WikDict · CC BY-SA" (DIC-09). | 2026-10-27 |
| The bundled package is compressed with gzip -9 (ARQ-11). zstd is now a `postilla-content` contract question ([open](open.md)). | 2026-10-26 |
| The app lock pins the seed from the public bucket (ARQ-14). Replaces "the lock points to `../postilla-content/out`, nothing is published" (2026-10-26). | 2026-11-13 |
| No CI in v1: `dart analyze` and `flutter test` run on the machine (ARQ-94). | 2026-10-26 |
| `appLog` only writes to the console (ARQ-70). The `log` database comes back with Send diagnostics. | 2026-10-26 |
| Stories are drafts on `postilla-backend`, published as one `.tilla` per translation (ARQ-03, ARQ-50). Replaces the `.txt` source with a `chave: valor` header and IT and PT blocks (2026-10-26). | 2026-11-13 |
| Share from the entry ships in v1.1, with Export: both use the share sheet (ARQ-73). | 2026-10-27 |
| Story duration (BIB-01) computed from the words, by level: A1 60, A2 80, B1 100, B2 120, C1 140, C2 160 words/min, rounded up. C1 and C2 added 2026-11-13. | 2026-10-27 |
| Icons: Lucide paths (ISC) drawn by hand with a 1.5 stroke, no icon package. | 2026-10-27 |
| What the books don't draw: Reader without More options; dock with only "Mostrar tradução", on the right; Dictionary root with the search and the two tips; "Sem verbete no dicionário" in the standard toast; lemma choice page as a compact list (lemma + class); entry More options in a sheet (Copy · Back to story · Source); Settings with Reading, Immersion and About. In a conflict between books, the screen's own book wins. | 2026-10-27 |
| Stories, the dictionary and narration come from the backend's feed and the public R2 bucket (handoff in `postilla-backend/docs/app-handoff.md`). v1 ships an embedded seed and syncs from its cursor (OFF-10, OFF-20..27, ARQ-20..29). Content updates over the network move from v1.2 into v1. | 2026-11-13 |
| Narration ships in v1: Play/Pause in the dock, sentence marking, tap a sentence to jump (LEI-14, LEI-15). The audio downloads when the story opens, and Play appears once it's ready; seeded stories embed theirs. Playback through an own `audio` platform channel. | 2026-11-13 |
| Target and native language picker in Settings › Languages (AJU-08), from `GET /languages`. A switch resyncs from `since=0` and keeps the old language's files. | 2026-11-13 |
| Genre and tag names follow Immersion › Navigation (native or target column), not always native (BIB-06). | 2026-11-13 |
| The card shows tags, author and narration length; tags join search; filters list only values present; an unknown genre shows as "Outros" (BIB-01, BIB-05, BIB-06, BIB-11). The third chip group became the Tema facet the same day (below). | 2026-11-13 |
| Vocabulary coverage: one combined share at the story's start, not on the card (LEI-13). | 2026-11-13 |
| Story credit (author · adaptado · license) at the story's start, the license as plain text in v1 (LEI-13). Coverage and credit now sit in the title page's colophon (below). | 2026-11-13 |
| Sync on every Library visit, one at a time; updates (stories and dictionary) apply live (OFF-20, OFF-23). | 2026-11-13 |
| Story index: a writable local `stories` database plus `.tilla` and `.opus` files named by sha (ARQ-23). | 2026-11-13 |
| Base URLs `api.postilla.kaiodelphino.com` and `content.postilla.kaiodelphino.com`, built in; no manifest (ARQ-06). | 2026-11-13 |
| Unknown format: a quiet "update the app" notice in the Library (OFF-26). It moved from a banner into the status line the same day (below). | 2026-11-13 |
| Story without a native translation: "Sem tradução" note on the card, "Mostrar tradução" disabled (TRA-10). | 2026-11-13 |
| The dictionary credits stay hard-coded; `meta.license` and `meta.attribution` are not shown (AJU-04). | 2026-11-13 |
| About shows the story count and the stored cursor instead of a stories version (OFF-13). | 2026-11-13 |
| Design direction from the mock round (free-2, reader-1, library-2; the mocks were deleted once the books matched them): the Library's status line is the one place where syncing speaks, with no toast and no banner; new stories carry "Chegou agora" until opened; the seed's stories never count as new (OFF-24, OFF-26, BIB-13, [open](open.md) #34). | 2026-11-13 |
| Library filter: facets Nível · Gênero · Tema under the search, each opening a sheet with a searchable checklist, story counts that apply the other facets, and zero values disabled, not hidden. Replaces the chip groups (BIB-05, BIB-08, BIB-14). | 2026-11-13 |
| Reader: the story opens on a title page with a colophon (credit, reading and narration, coverage, missing translation) (LEI-13). | 2026-11-13 |
| Narration transport in the dock: "Frase anterior" · Play/Pause · "Ouvir de novo"; the mark stays on pause; no "next sentence" (LEI-15). | 2026-11-13 |
| The Reader builds only the paragraphs near the screen: every paragraph's height is measured on open and each half is a lazy list sized by them (ARQ-52). Replaces "all paragraphs laid out in a non-lazy column": under an accessibility service, every built paragraph's semantics went to the platform on each scroll frame, a cost that grew with the story. | 2026-11-27 |
| On iOS, narration plays through AVAudioEngine (`AVAudioFile` decodes, an `AVAudioPlayerNode` plays from the exact sample), not AVAudioPlayer: AVAudioPlayer's seek in the Ogg Opus narration keeps playing from 0:00 while `currentTime` reports the target, so "Frase anterior" and "Ouvir de novo" restarted the story while the mark looked right. Android keeps ExoPlayer. One player in C over FFI goes to [Later](#later). | 2026-11-27 |
| Translation button: the `languages` icon and its label, no outline; disabled per TRA-10, which is unchanged (design system). | 2026-11-13 |
| After a language switch, a story still downloading opens the Reader with a wait in place of the text; the "Baixando…" dialog is dropped (BIB-12). | 2026-11-13 |
| Settings opens with Idiomas ("Aprendo", "Traduções em") and About ends with the app's colophon (AJU-04, AJU-08). | 2026-11-13 |
| Book gaps closed: the filter sheet note names facets, not values; no group label with nothing checked; a sheet search miss is one line; the card kicker is genre + 2 tags + "+N"; the sync-only empty state and "Ver 0 histórias" stay as drawn; the wait without the target file talks about the story; the choice page stays lemma + part of speech, no gloss; a story that fails to open offers only "Voltar à biblioteca" (BIB-01, BIB-05, BIB-08, BIB-12, BIB-14, LEI-02, LEI-16). | 2026-11-18 |
| Slice decisions: the Italian interface copy written for the v1 screens is final; About's credits add the fonts (OFL) and Lucide (ISC); the native list offers every translate language, with Portuguese as the fallback for areas without strings ([open](open.md) #32); a story's tags are stored and shown by id, so the kicker's two tags are the first by id (BIB-01, ARQ-23); the debug story fixture lives in an Android `dev` flavor until sync fills the index (ARQ-96). | 2026-11-18 |

## Versions

| Version | What goes in |
|---|---|
| v1 | Library, Reader, Reader with translation with narration, Dictionary (search and entry) and Settings (Reading, Immersion, Languages, About). Offline first, with an embedded seed, and synced from the backend. |
| v1.1 | History and Saved, dotted underline, reading progress, Export and Import, pronunciation (TTS), Report error, Send diagnostics and the `log` database, Share from the entry, backup exclusion (ARQ-79). Platform channels come in. |
| v1.2 | CI. |
| v2 | Review and Practice, with pipeline stage 5b. |
| Later | What the spec already defers from Review and Practice ([spec/out-of-scope.md](spec/out-of-scope.md)). |

---

## v1

### Functional spec

| Area | Ids |
|---|---|
| Offline | OFF-01..05, OFF-10..13, OFF-20..27, OFF-30, OFF-31, OFF-33, OFF-34 |
| Navigation | NAV-01..06 |
| Library | BIB-01, BIB-04..14 |
| Reader | LEI-01..06, LEI-08, LEI-10..16 |
| Reader with translation | TRA-01..10 |
| Dictionary | DIC-01..11 |
| Settings | AJU-01..04, AJU-08 |
| Accessibility | ACE-01..06 |

### How it looks in v1

| Id | In v1 |
|---|---|
| OFF-04 | The only writes are the settings and the tips already seen. |
| OFF-25 | No user data points to a story in v1, so removal only deletes its files. |
| OFF-30 | Only reading settings, Immersion, translation ratio, the language pair and first-use tips already seen. |
| OFF-34 | Three databases: `user`, `stories` (the index) and `dict`. `log` ships in v1.1 (ARQ-70), and there is no Export or Import. |
| NAV-01 | Three tabs: Library · Dictionary · Settings. |
| NAV-06 | Tapping the active tab again: in Library, scrolls to the top; in Dictionary, goes back to the root. |
| OFF-26 | The notice has no "Atualizar na loja" link: opening a URL needs a platform channel, which comes in v1.1 (ARQ-73). |
| BIB-01 | The card has no reading state: title, subtitle, level, genre, tags, author, reading time, narration length, "Chegou agora" and the "Sem tradução" note. |
| BIB-04 | Fixed order by level, from A1 to C2, and within the same level from shortest to longest. No Continue reading and no finished stories at the end. |
| BIB-07 | "Resultados" follows the BIB-04 order. |
| BIB-09 | Every story opens at the beginning. |
| LEI-01 | App bar with back, title and Aa, without More options. Dock with the transport (once the narration is ready, LEI-15) and the translation button, without a progress line or "N% lido". |
| LEI-04 | Nothing saves: no gesture in the story, and the entry has no bookmark (DIC-08). |
| LEI-06 | The highlight stays the same. No dotted underline. |
| LEI-10 | End of the story with the "Próxima história" card and "Voltar à biblioteca", without a saved count or a link to Saved. The next one is the first candidate in this order: 1) the continuation of the work; 2) the next one at the same level, in BIB-04 order; 3) the first one at the next level (never two above). With no candidate, the card disappears. |
| DIC-08 | Entry app bar: back and More options (Copy · Back to story · Source). No bookmark and no Listen to pronunciation. |
| DIC-10 | Tab root with the search only: no `Histórico \| Salvas` and no More options. |
| ACE-02 | Without the session exception: when pushing, focus always goes to the back button of the new page. |

### Architecture

| Area | Ids |
|---|---|
| Overview | ARQ-01..04, ARQ-06..08 |
| Content | ARQ-10..15 |
| Updates | ARQ-20..29 |
| Databases | ARQ-30..33, ARQ-36, ARQ-38, ARQ-39 |
| App | ARQ-40..42, ARQ-44..49 |
| Reader | ARQ-50..53, ARQ-56 |
| Dictionary | ARQ-60..66 |
| Diagnostics | ARQ-70 |
| System | ARQ-73 (the `audio` channel only) |
| Tests | ARQ-90..93, ARQ-95 |

| Id | In v1 |
|---|---|
| ARQ-33, `user` tables | `user` only has `setting`: reading, Immersion, translation ratio, language pair and tips seen. `progress`, `history` and `saved` ship in v1.1; `answer`, in v2. |
| ARQ-38 | No topics taken out of Review. |
| ARQ-44 | Three tab `Navigator`s. The root one only pushes the Reader and the Reader's entry. |
| ARQ-45 | No `review/` folder. |
| ARQ-49, ARQ-70 | Failures go to the console. No `log` database. |
| ARQ-51, ARQ-53 | No dotted underline. The batch's lemmas only serve taps. |
| ARQ-64 | Only the NVdB band, for search suggestions and "Você quis dizer". No rank within the band. |
| ARQ-93 | Tests use the seed pinned by the lock (ARQ-14), plus the invented catalogue in `test/fixtures/` for the cases the real one lacks. |
| ARQ-94 | No CI. `dart analyze` and `flutter test` run on the machine. |

### Pipeline

- Stages 1 to 7 of [dictionary-pipeline.md](architecture/dictionary-pipeline.md), without 5b.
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
| OFF-04 | done | |
| OFF-05 | done | Holds only because there is no network code yet. |
| OFF-10 | done | Each flavor ships its seed: dictionary, every published story in `it` and `pt-BR` with its narration, the lists and the cursor (seed slice). |
| OFF-11 | done | First launch unpacks the dictionary while "Preparando o dicionário" shows, then applies the seed; the first sync starts from its cursor (seed slice). |
| OFF-12 | done | |
| OFF-13 | done | |
| OFF-20 | done | The Library syncs on cold start, tab return, back from the Reader and foreground: the feed, then the dictionary pointer, then the lists (dictionary slice). |
| OFF-21 | partial | Every `.tilla` against its sha256 and the reader rules (sync slice); the dictionary against its size and sha256 (dictionary slice); the narration with slice 4. |
| OFF-22 | done | `dbSync`: a story's files are checked in `tmp/`, moved together, then one transaction (sync slice). |
| OFF-23 | done | Cards appear or change as each story applies (`indexChanged`); a new `dict.db` swaps in between two queries, an open Reader looks its words up again (`dictChanged`) and keeps its text (dictionary slice). |
| OFF-24 | done | A sync adds new ids to `arrival` and the count; the status line shows it (sync slice). |
| OFF-25 | done | A `removed` record deletes the story's rows and files (sync slice). |
| OFF-26 | done | An unknown feed version or `change`, `.tilla` version or list version sets the flag and stops the sync; a sync that meets none clears it (sync slice). No store link in v1 (see deviations). |
| OFF-27 | done | A 429 holds every backend call until its `Retry-After`, in the isolate's memory (sync slice). |
| OFF-30 | done | The language pair lives in the index's `state`, not in `user`. |
| OFF-31 | done | |
| OFF-33 | done | |
| OFF-34 | done | Three databases (`user`, the index, `dict`); story text in `.tilla` files beside the index (sync slice). |

#### Navigation

| Id | Status | Notes |
|---|---|---|
| NAV-01..06 | done | |

#### Library

| Id | Status | Notes |
|---|---|---|
| BIB-01 | done | The kicker is one line with an ellipsis; check that a long name isn't cut. |
| BIB-04..11 | done | |
| BIB-12 | partial | The wait uses real file presence and opens by itself when a sync brings the files; no download progress, since a sync doesn't report per-story progress. |
| BIB-13 | done | |
| BIB-14 | done | |

#### Reader

| Id | Status | Notes |
|---|---|---|
| LEI-01 | done | The dock has the transport once the narration is ready, then the translation button, which shrinks to fit at large text sizes (narration slice). |
| LEI-02..04 | done | |
| LEI-05 | partial | During playback a tap outside a word jumps to that sentence (narration slice); no double-tap guard yet. |
| LEI-06 | done | |
| LEI-08 | done | |
| LEI-10..13 | done | LEI-13's narration line shows once the audio is on the device (narration slice). |
| LEI-14 | done | `dbNarration` returns the file or downloads it in the background, checked by size and sha256; the transport and the colophon's narration line appear only then; seeded stories have theirs (narration slice). |
| LEI-15 | done | `Transport` in the dock, the sentence mark in both halves, following, tap-to-jump, a word tap pauses, leaving stops, the background pauses (narration slice). Seen on the iOS Simulator (iPhone 17, iOS 26.5): the transport appears, Play marks and follows the sentences; not yet heard on an Android phone. |
| LEI-16 | done | |

#### Reader with translation

| Id | Status | Notes |
|---|---|---|
| TRA-01..06 | done | |
| TRA-07 | partial | Not resynced on a text size change or rotation. |
| TRA-08 | done | Pairs come from the target and native `.tilla`, dropped when they don't line up (sync slice). |
| TRA-09 | done | |
| TRA-10 | done | |

#### Dictionary

| Id | Status | Notes |
|---|---|---|
| DIC-01..11 | done | |

#### Settings

| Id | Status | Notes |
|---|---|---|
| AJU-01..04 | done | |
| AJU-08 | done | The picker offers the cached `GET /languages` list (refreshed by sync); a switch stores the pair with cursor 0 and resync, and the next Library visit syncs from the start (sync slice). |

#### Accessibility

| Id | Status | Notes |
|---|---|---|
| ACE-01 | done | |
| ACE-02 | done | A pushed page's focus starts on its back button (the shared header's, `autofocus`); a tapped control takes focus first, so going back returns it there; keyboard reading moves focus into the Reader (focus slice). Checked with Flutter's focus in tests; what VoiceOver and TalkBack do with it isn't checked on a device. |
| ACE-03..06 | done | ACE-03 not checked on a device. |

#### Architecture

| Id | Status | Notes |
|---|---|---|
| ARQ-01 | done | |
| ARQ-02 | other repo | `postilla-content`. |
| ARQ-03 | done | |
| ARQ-04 | done | `.tilla.gz` from `<bucket>/stories/…` (sync slice); `dict/latest` and `dict/<sha256>.db.gz` (dictionary slice). |
| ARQ-06 | done | Built in, passed to `dbOpen`; `dev` uses staging's hosts, `prod` production's (sync slice). |
| ARQ-07 | done | `dict.db`, `.tilla` (`lib/db/tilla.dart`), the feed and the four list bodies (`lib/db/sync.dart`), each read as its owner documents it (sync slice). |
| ARQ-08 | not started | `dictionary.md` and `dictionary-pipeline.md` are still here. |
| ARQ-10 | partial | Stories and the dictionary update apart: `.tilla` files per story (sync slice), `dict.db` from `dict/latest` (dictionary slice); no `.opus` yet (slice 4). |
| ARQ-11 | done | `dict.db.gz` checked by the `.gz`'s sha256, bundled or downloaded, then kept unpacked; a `.tilla.gz` by its `.tilla`'s sha256 (seed slice). |
| ARQ-12 | done | `meta.version`'s major decides whether a downloaded build is used (dictionary slice). |
| ARQ-13 | done | One `dict` major (1) and one version of each format; anything else keeps what the app has and sets the OFF-26 flag; a rejected build isn't downloaded again (dictionary slice). |
| ARQ-14 | done | `content.lock` per flavor, `make seed` and `make fetch`, list bodies in `seed/<flavor>/` (seed slice). |
| ARQ-15 | done | |
| ARQ-20 | done | `dbSync` on the database isolate with `HttpClient`; a second trigger is dropped (sync slice). |
| ARQ-21 | done | Same sha with its file present downloads nothing; the latest record of a story decides removal (sync slice). |
| ARQ-22 | done | Cursor rule; a language switch mid-sync stops it before any write for the old pair; a sync that applies every record clears resync (sync slice). |
| ARQ-23 | done | Apply and the cold-start sweep (`lib/db/sync.dart`); the dev fixture installs its real stories' files the same way (sync slice). `file` is filled by sync, but the Reader finds files by sha. |
| ARQ-24 | done | `dict/latest`, a resumable download (`<files>/dict/<sha256>.db.gz.part`, Range), size and sha256, unpack, major check, live swap, the bundled copy deleted (dictionary slice). |
| ARQ-25 | done | `dbApplySeed` through the sync's apply, no arrivals; a newer seed applies like a feed page; a downloaded `dict.db` stays unless the seed's `meta.version` is higher (seed slice). |
| ARQ-26 | done | Apply adds new ids to `arrival` and the count in the story's transaction; removal deletes the `arrival` row (sync slice). |
| ARQ-27 | done | After a feed that returned records, sync refetches all four lists and replaces the `list` rows in one transaction when all four parse (sync slice). |
| ARQ-28 | done | Download on open, size and sha256, `audio/<id>/<lang>/<opus_sha256>.opus`; a new `opus_sha256` deletes the old file, a removal the story's audio; positions → sentence by binary search (narration slice). |
| ARQ-29 | done | Feed, list and `.tilla` bodies are parsed at the boundary; an unknown version or `change` sets the flag and stops the sync, a sync that meets none clears it; 4xx reasons go to the log; a 429 is held in memory (sync slice). |
| ARQ-30..32 | done | |
| ARQ-33 | partial | The language pair is in the index's `state`, not in `user.setting`. |
| ARQ-36 | done | |
| ARQ-38 | done | |
| ARQ-39 | done | |
| ARQ-40..42 | done | |
| ARQ-44..46 | done | |
| ARQ-47 | partial | Paragraph index and offsets are plain `int`s. |
| ARQ-48 | done | |
| ARQ-49 | done | |
| ARQ-50 | done | `parseTilla` turns each sentence's UTF-8 spans into UTF-16 indices with one table per sentence; `dbParagraphs` joins a paragraph's sentences by a space (sync slice). |
| ARQ-51 | done | Each paragraph is its own repaint boundary, and the Portuguese active sentence's two-ink text is laid out once per mark, not on every paint (reader scroll cost slice). |
| ARQ-52 | done | Lazy since 2026-11-27: each half measures every paragraph's height on open and builds only those near the screen; tops are prefix sums and the paragraph on the reading line a binary search (`test/split_test.dart`; `test/reader_test.dart` checks every paragraph gets exactly its text's height at every text size and a narrower width) (reader scroll cost slice). |
| ARQ-53 | done | |
| ARQ-56 | done | |
| ARQ-60 | done | |
| ARQ-61 | done | |
| ARQ-62 | partial | Falls back to lowercase, not to `form_norm` with the backend's generated table (handoff §5). |
| ARQ-63..66 | done | |
| ARQ-70 | done | |
| ARQ-73 (audio) | done | `postilla/audio`: Kotlin with Media3 ExoPlayer 1.11.1, Swift with AVAudioPlayer (Ogg Opus plays and seeks on macOS 26 and on the iOS 26.5 Simulator) (narration slice). |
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
9. **Reader scroll cost.** ARQ-51, ARQ-52, ACE-03. Scrolling repainted the whole story's text every frame (no repaint boundary inside `SingleChildScrollView`), and the Portuguese paragraph with the marked sentence laid its text out twice on every paint; both fixed 2026-11-27 in `lib/reader/paragraph.dart` and checked in a profile build on a device (paint 4.6 ms, raster 5.1 ms on a janky frame). A focus or narrated-sentence change now rebuilds only the paragraphs whose marks changed (each paragraph's widget is reused while what it was built from is equal), and `ParagraphColors ==` compares all nine colors; still to check in a profile build. A profile recording on Android with a password manager's accessibility service on (which turns on Flutter's semantics) then showed semantics at 10–18 ms on 104 of 105 scroll frames: every paragraph built new word labels on each pass, and since `LocaleStringAttribute` has no `==` every word node counted as changed and the whole story went to the platform again each frame; the paragraph's label and its word configurations are now built once per text. The next recording (with Enhance Tracing on, which inflates it) left two spikes worth fixing: opening the translation laid out every Portuguese paragraph mid-animation (13.7 ms), and each half's scroll repainted its title page and end card. The Portuguese half is now built and laid out with the story, offstage while closed, and each half's scroll content is one repaint layer; a later recording showed the translation's open and close animations rebuilding the whole page on every frame (`_open`'s listener called `setState`; the divider's drag and snap did too), so the split's heights now follow the animation and the ratio through an `AnimatedBuilder` and the page rebuilds only when the animation starts and ends; all of it then checked in a profile build (2026-11-27: UI p50 1.7 ms, p90 3.3 ms, 24 of 1,401 frames over 8.3 ms). What remained was semantics while scrolling (5–9 ms a frame): Flutter marks every node under a scroll view for rebuild on each scroll, so each paragraph assembled its words again; each paragraph now hands back the same word nodes until its next layout (`test/reader_test.dart` checks each word's node against its painted rect after a scroll, a text size change and a narrower screen), still to check in a profile build. Each paragraph node was still resent to the platform on every scroll frame, so the cost grew with the story's length; the owner chose a lazy paragraph list (2026-11-27), which reverses ARQ-52's laid-out column: each half now measures every paragraph's height on open and builds only those near the screen, so layout, paint and semantics depend on the screen; still to check in a profile build, scrolling the longest story with an accessibility service on. Left: one-off raster spikes on first use (glyph atlas growth, 19 ms; GPU program link, 26 ms, on a phone where Impeller fell back from Vulkan to OpenGL ES) and the first layout of the reading font (17.5 ms); the page's other widgets (bar, title page, end card, dock) still rebuild on each change; the Library under the Reader was seen rebuilding (6 `StoryCard` builds) while a story was open.
10. **Narration across Readers.** LEI-10, LEI-15. Done 2026-11-27 (`c02780a` and the next commit). The story "Próxima história" opens did not play: `pushReplacement` disposes the Reader it replaces after the next one loaded its narration, and the platform has one player and one event listener. Its `stop` unloaded the next story's file, and cancelling its event stream removed the next Reader's listener too, so the transport never showed Pause and the mark stopped following. The `Narration` that loaded last owns the player and the one event subscription; only the owner stops them, and the next owner's `listen` cancels the old subscription before opening its own. `test/narration_test.dart`'s fake player keeps the native rules (one player, `stop` unloads it, a cancelled stream drops the sink); its tests open a story from "Próxima história" and one after going back to the Library, on the seed alone. Found along the way and fixed in the commit after: opening or closing the translation cleared the narration's mark until the next sentence, on any story (`_toggleTranslation` cleared `_actP`/`_actS` but kept `_cur`); it now clears only a tapped sentence.

---

## v1.1

| Id | What goes in |
|---|---|
| OFF-32 | Saved and progress survive content updates. |
| OFF-34 | The `log` database and Export and Import of `user`. |
| OFF-40, OFF-41 | Listen to pronunciation (TTS). |
| BIB-02, BIB-03 | Story states and Continue reading. |
| BIB-04, BIB-07, BIB-09 | The order with Continue reading and finished stories at the end; "Resultados" by state; opening at the last paragraph read. |
| LEI-01 | Dock with progress and "N% lido"; More options. |
| LEI-04, LEI-06 | Saving through the entry bookmark; dotted underline. |
| LEI-07 | Reading progress. |
| LEI-09 | Restart from the beginning and Report error in the text. |
| LEI-10 | Saved count and link to Saved. The next story skips finished ones. |
| DIC-08 | Bookmark, Listen to pronunciation and Share. |
| DIC-10 | `Histórico \| Salvas` selector and More options. |
| SAL-01..05 | History and Saved, without the "Revisão" origin (D29, v2). |
| AJU-05 | Export and Import. |
| AJU-06 | Send diagnostics. |
| ARQ-34, ARQ-35 | `saved` and `history`, without the `answer` part. |
| ARQ-37, ARQ-55 | `progress`. |
| ARQ-43, ARQ-54 | Rereading saved items and dotted underline. |
| ARQ-70..72 | `log` database and diagnostics. |
| LEI-13 | The license name becomes a link (ARQ-73). |
| ARQ-73..78 | Platform channel: TTS, e-mail, share sheet, file picker, opening a URL; Export and Import. |
| ARQ-79 | `dict`, `stories` with its story and audio folders, and `log` out of the system backup. |
| ARQ-84 | Only `history.day`, with the rollover at 4 a.m. (D30). |

`setting` gains the Saved sort order.

## v1.2

| Id | What goes in |
|---|---|
| ARQ-94 | CI on GitHub Actions. |

## v2

| Where | What goes in |
|---|---|
| Functional spec | [spec/review.md](spec/review.md) (REV-*) and [spec/practice.md](spec/practice.md) (TRE-*); NAV-01 with the 4th tab; NAV-06 on the Review tab; NAV-07; the "Revisão" origin of SAL-01 (D29); the SAL-02 cards (REV-03); the answers in OFF-30 and OFF-32; AJU-07; the session exception in ACE-02; ACE-07. |
| Architecture | ARQ-80..89; the `answer` part of ARQ-35; the ARQ-38 topics taken out of Review; the rest of ARQ-84; the `answer` table; the Review open items in [open](open.md). |
| Pipeline | Stage 5b: practice features, `rule`, `drill`, `rules.toml`, article exceptions, Morph-it! and the divergence report. In [architecture/pipeline.md](architecture/pipeline.md), the rows for `entry.data`, `rule`, `drill`, curated items, new sources, report and `rule.id`. The open decisions for 5b in [dictionary-pipeline.md](architecture/dictionary-pipeline.md#decisões-em-aberto). |
| Decisions | D1–D10, D11, D11b–D11d, D12–D17, D19–D22, D25, D27, D29, D32–D36. From D11e, only Practice: the Imperative in the entry is already in v1. |
| Open | Items #12 to #23 and #25 to #29 of [open](open.md). |

## Later

- What [spec/out-of-scope.md](spec/out-of-scope.md) defers from Review and Practice: images on the card (D24); occurrence index (D18, D31); pre-teaching of the next story (D26); link from the entry to Practice; content above A1 (D11, D28, D32); dedicated handling for a word that falls into Again repeatedly (D25).
- **One narration player in C, called through FFI** (ARQ-28, ARQ-73): libopusfile decodes and seeks to the exact sample, miniaudio plays (AAudio on Android, Core Audio on iOS), and the position counts the frames the audio callback really played. Swift and Kotlin keep only the audio session, audio focus and interruptions. Why:
  - one player on both platforms instead of two system players, each with its own Ogg Opus quirks (AVAudioPlayer's broken seek was found only by ear, 2026-11-27);
  - the same C builds for macOS, so `flutter test` can decode the real narration and check that the samples played after "Frase anterior" or "Ouvir de novo" are the file's samples at the sentence's `start_ms`, faking only the speaker (ARQ-90: only I/O is faked); today only a device can show the sound against the text, and the device test can only read what the player reports;
  - the audio thread is C, so no garbage collector or busy UI can starve it (unlike a Dart decoder feeding a native PCM sink).
  Not now because it costs a native build for every target (Android ABIs, iOS device and simulator, macOS for tests, through Flutter's build hooks or prebuilt libraries), C shared between the audio callback and FFI calls that needs locks and sanitizer runs, and three C libraries to keep current; AVAudioEngine fixes the bug in one Swift file.
- The rest of [spec/out-of-scope.md](spec/out-of-scope.md) stays out of scope, with no version.

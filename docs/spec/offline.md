# Offline-first

The app's first requirement. Every feature works without a connection, always, including on first launch. The network only serves to receive new and updated stories, a new dictionary and story narration, and the app never depends on it.

## Principles

| Id | Requirement |
|---|---|
| OFF-01 | No screen, action or state depends on the network. The app has no "Sem conexão" state. The one thing that waits for the network is the narration of a story whose audio is not on the device yet: the story is read without it, and the player appears once the audio is downloaded (LEI-14). |
| OFF-02 | All content (stories, translations, dictionary) stays on the device. The app ships a seed of it (OFF-10), and syncing (OFF-20) only adds to it and updates it. |
| OFF-03 | All user data stays only on the device. There is no account, login or user server in v1. |
| OFF-04 | Writes are local and immediate: saving a word, moving forward in reading or changing a setting is written right away, with no queue and no "sincroniza depois". |
| OFF-05 | Lack of network never shows up as an error. An update that fails is retried later, silently. |

## Bundled content

| Id | Requirement |
|---|---|
| OFF-10 | The app package ships a seed, fixed at build time (ARQ-14): the dictionary, every published story in the default target and native languages, the narration of every narrated story in it, the genre, tag, author and language lists, and the feed cursor the seed corresponds to. Compressed, it is ~21 MB with gzip (almost all of it the dictionary), plus ~0.5 MB per 4 minutes of narration. |
| OFF-11 | On first launch, the app unpacks the seed into local storage (~90 MB). This happens without network and shows a "Preparando o dicionário" state while it lasts. The first sync (OFF-20) starts from the seed's cursor. |
| OFF-12 | If there is not enough space to unpack, the app says how much space is needed and tries again when the user asks. If its databases can't be opened (a full disk, a damaged file), startup ends on a screen of its own, "Não foi possível abrir os dados do app" with "Se faltar espaço no aparelho, libere um pouco e toque em Tentar de novo.", and tries again when the user asks. |
| OFF-13 | The dictionary has its own version (SemVer, ARQ-12). Stories have no package version: their state is the number of stories on the device and the stored feed cursor (OFF-20). Settings › About shows both and the date of the Wiktionary dump in its colophon (AJU-04). The emails of LEI-09 and AJU-06 carry the same facts as one line: "Dicionário 2.1.0 (Wikizionario de 01/10/2026) · Histórias: 8 · sync 42". |

## Content updates

Stories, their translations and narration come from the backend's feed and its public bucket; the dictionary comes from the same bucket (handoff §2, §8). The app has no story catalog: a story is whatever its files on the device say.

| Id | Requirement |
|---|---|
| OFF-20 | The app syncs every time the Library becomes visible: cold start, back from the Reader, switching to the Library tab and returning to the foreground on the Library. Only one sync runs at a time: a trigger while one is running is ignored. A sync asks the feed for what changed since the stored cursor in the chosen target and native languages, applies it, then checks the dictionary pointer, then refetches the genre, tag, author and language lists if the feed returned at least one record. It runs in the background, over any network (Wi‑Fi or cellular), and never blocks a screen. |
| OFF-21 | Every downloaded file is checked against its sha256 (and its size, for the dictionary and the narration) before it is used. A file that fails is discarded, and the next sync tries again. |
| OFF-22 | A story is applied atomically: every translation of it that a sync brings goes in together, or none does, and until then the learner keeps the previous version. A story never shows a new translation next to an old one. A story that keeps failing holds back the stored cursor but does not block other stories (ARQ-22). |
| OFF-23 | Updates take effect live, without a restart. A story's card appears or changes as soon as the story is applied. A story open in the Reader keeps the version it was opened with until it is closed. A new dictionary replaces the old one as soon as it is verified; an entry already open keeps what it shows. Reopening the story or entry shows the new version. |
| OFF-24 | The update does not ask for confirmation. When a sync applies stories that were not on the device, the Library's status line (BIB-13) says so: "3 histórias novas chegaram" ("1 história nova chegou"), right away if the Library is visible, otherwise the next time it becomes visible. The line keeps the count until the learner leaves the Library (opening a story or another tab), then goes back to the story count. Each new story's card says "Chegou agora" until the story is first opened. New stories have no section of their own and enter the BIB-04 order. Updated and removed stories do not count, and neither do the seed's stories (OFF-10, see [open](../open.md)). |
| OFF-25 | A story removed on the backend is removed from the device: its card goes away and its files are deleted. A story open in the Reader stays open until it is closed. User data that points to it stays (OFF-32). |
| OFF-26 | When a sync meets a format version the app does not read (the feed, a list, a `.tilla`), it stops, keeps everything it has and never guesses at the layout (handoff §9). While that holds, the Library's status line (BIB-13) says "Há histórias novas que esta versão do app não abre." with the link "Atualizar na loja", which opens the app's store page. It is not an error state (OFF-05): ink, no error color, nothing blocked. It wins over the new-stories count of OFF-24 and goes away once an app version that reads the format has synced. |
| OFF-27 | When the backend answers 429 with `Retry-After`, the app makes no request to it before that many seconds have passed, silently (OFF-05). A sync triggered sooner skips the backend calls. |

## User data

| Id | Requirement |
|---|---|
| OFF-30 | Data kept on the device: progress per story, completed stories, last opened story, entry history, saved words and expressions (with the entry's part of speech and the source sentence), reading settings, Immersion, translation ratio, first-use hints already seen, Review and Practice answers (REV-17, including the words I know), Settings › Review and the topics removed from Review. |
| OFF-31 | Each record has a stable id and creation and modification dates, to allow sync in a future version without a model migration. |
| OFF-32 | User data is never lost because of a content update: |
| | • a saved word keeps its own summary (lemma, part of speech, source story) and stays on the list even if the entry changes or leaves the dictionary. If the entry leaves, tapping the word opens search with the lemma and "Você quis dizer" (DIC-11); |
| | • progress and a saved word's source sentence point to story + paragraph + sentence. A republished story can change its paragraph and sentence counts (an edit can split a sentence): a position that no longer exists is clamped to the last paragraph or sentence that does. A removed story (OFF-25) keeps the saved words' summaries; its progress is simply never shown; |
| | • Review and Practice answers point to the lemma and to the pattern id, which never changes (ARQ-86). An entry or pattern that leaves the content takes its cards out of Review, and the answers stay (REV-18). |
| OFF-33 | Deleting the app deletes the data. The system backup (iCloud/Google) may restore it, but the app does not depend on it. |
| OFF-34 | There are four separate databases on the device: user data, the story index (with the story and narration files beside it, ARQ-23), dictionary and app log (ARQ-70). Only the user database is exported and imported (AJU-05). Updating content never touches the user database. |

## Pronunciation

| Id | Requirement |
|---|---|
| OFF-40 | "Ouvir pronúncia" uses the system's Italian voice (TTS, `it-IT`), which works offline. |
| OFF-41 | If the device has no Italian voice, the button is disabled, with an explanation of how to install the voice in the system settings. |

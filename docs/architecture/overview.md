# Overview

| Id | Decision | Reason |
|---|---|---|
| ARQ-01 | The app is built in Flutter, for iOS and Android. | One codebase for the two platforms the functional spec asks for. |
| ARQ-02 | The content pipeline is written in Zig 0.17. Dependencies come through Zig's package manager (`build.zig.zon`). | The pipeline reads the already-extracted kaikki.org JSONL and does not run wiktextract, so it does not need Python. The package manager pins each dependency by hash, with no other tool. |
| ARQ-03 | Three repositories: `postilla` (Flutter app and app docs), `postilla-content` (dictionary pipeline) and `postilla-backend` (story feed, drafts and the `.tilla` writer). | App, dictionary and stories have separate release cycles. The app gets new stories and a new dictionary without a new store version. |
| ARQ-04 | Every file the app downloads is in one public Cloudflare R2 bucket: `stories/…`, written by the backend, and `dict/…`, written by the `postilla-content` build. Every object is immutable except `dict/latest`, and none is ever deleted (handoff §2). | No token, no 404 for a file the feed or a `.tilla` named, and Cloudflare serves the bytes, not the backend's VPS. |
| ARQ-05 | Removed: content is no longer delivered through GitHub Releases (replaced by ARQ-04, 2026-11-13). The id is not reused. | — |
| ARQ-06 | The app has two base URLs built in: the API, `https://api.postilla.kaiodelphino.com` (Caddy in front of the backend), and the bucket, `https://content.postilla.kaiodelphino.com` (an R2 custom domain). Every download URL is the bucket base plus a key the app builds from a feed record or a `.tilla` (ARQ-20). There is no manifest. The `dev` flavor (ARQ-96) uses staging's two instead, `https://staging-api.postilla.kaiodelphino.com` and `https://staging-content.postilla.kaiodelphino.com`. | Moving either host only needs a DNS change, not a new app version. Closes the backend's open question on where the app gets the bucket URL. |
| ARQ-07 | Whoever produces a format documents it, and the app follows it: `postilla-backend` defines the feed, the list bodies and `.tilla` (`docs/specification.md`, `docs/metadata.md`, `docs/tilla.md`, `docs/formats/*.ksy`); `postilla-content` defines `dict.db` and `dict/latest` (`CONTRACT.md`). What the app does with them is in the backend's `docs/app-handoff.md`, and this spec records how. | One owner per format. |
| ARQ-08 | [dictionary-data.md](../../../postilla-content/docs/dictionary-data.md) and [dictionary-pipeline.md](../../../postilla-content/docs/dictionary-pipeline.md) live in `postilla-content`. | The doc stays next to the code it describes. |

```
postilla-content (public)        postilla-backend                 postilla
  pipeline (Zig)                   drafts → .tilla writer            app (Flutter)
  dict.db ──► dict/<sha>.db.gz     stories/<id>/<lang>/… ──┐          seed (build)
              dict/latest ─────┐   GET /stories (FEED)     │          sync (content-sync.md)
                               └──► R2 public bucket ◄─────┘ ───────► files
                                    API ─────────────────────────────► feed, lists
```

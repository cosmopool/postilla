# Content comes from the backend feed and a public bucket

The app has no story catalog of its own: it asks the backend's feed what changed since its stored cursor and downloads immutable, sha-named files (`.tilla` per translation, `.opus`, `dict.db.gz`) from one public R2 bucket whose base URL, like the API's, is built into the app, with no manifest. A seed pinned by `content.lock` ships the same files in the package, so the first launch works offline and syncs on from the seed's cursor. We chose this over a manifest, the backend serving files, or one content package per release, because it keeps the backend's VPS out of the download path, makes a re-apply after a crash a no-op, and lets a new story arrive without a new app or a new dictionary (ARQ-04, ARQ-06, ARQ-10, ARQ-14, ARQ-20..23, OFF-10, OFF-20).

## Consequences

- The formats belong to their producers (ARQ-07): the app follows `postilla-backend`'s feed and `.tilla` and `postilla-content`'s `dict.db`, and a format version it does not read stops the sync instead of guessing (OFF-26).
- Nothing in the bucket is ever deleted or overwritten except `dict/latest`.

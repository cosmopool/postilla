# The language pair is the reader's choice, not the story's

A story is a set of translations with aligned paragraphs and sentences; no language is built into it, and the app never assumes Italian or Portuguese. The learner picks a target language (one with a dictionary and a narration voice) and a native language (any language stories are translated into), and the app syncs, shows and pairs whatever translations exist in those two (AJU-08, ARQ-20, ARQ-23, TRA-08). Hard-wiring the only pair we have today (`it` → `pt-BR`) would have been cheaper, but undoing it later would mean touching the index, the sync, the Reader and every screen's copy.

## Consequences

- Switching either language stores the new pair, resets the cursor to 0 and resyncs, keeping the old language's files on disk, no longer updated (ARQ-22, BIB-12).
- A story can lack a translation in the native language and still opens target-only (TRA-10).

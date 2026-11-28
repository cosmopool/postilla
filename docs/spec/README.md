# Postilla: functional spec

What the app does and how it behaves. This spec covers functionality only; look, tokens and components live in the design system ([design/](../design/)). Each requirement has an id (`OFF-03`) so it can be cited in tasks and reviews.

Related documents:
- [postilla-content dictionary-data.md](../../../postilla-content/docs/dictionary-data.md): entry fields and transformations.
- [postilla-content dictionary-pipeline.md](../../../postilla-content/docs/dictionary-pipeline.md): how the dictionary is generated and published.
- [design/content.md](../design/content.md): sample texts (catalog, story, entries).
- [research/revisao-treino.md](../research/revisao-treino.md) and [research/revisao-treino-decisoes.md](../research/revisao-treino-decisoes.md): the research behind Review and Practice (pattern catalog, grading rules, load). Background only: the spec wins.
- [postilla-backend/docs/app-handoff.md](../../../postilla-backend/docs/app-handoff.md): what the backend expects the app to do with what it serves (feed, `.tilla`, narration, lists, `dict.db`). The requirements below that come from it cite it as "handoff §n".

**Target and native language.** The learner reads stories in a **target** language (the one they learn) with translations in a **native** language (AJU-08). The only pair today is target Italian, native Brazilian Portuguese (`it`, `pt-BR`). Where this spec says "Italian" about the story text, the Reader or the dictionary, it means the target language; where it says "Portuguese" about the translation or the interface, it means the native language. The dictionary, word lookup and narration exist only for a target language.

Files:
- [Accessibility](accessibility.md) (ACE-)
- [Dictionary](dictionary.md) (DIC-)
- [History and Saved](history-saved.md) (SAL-)
- [Library](library.md) (BIB-)
- [Navigation](navigation.md) (NAV-)
- [Offline-first](offline.md) (OFF-)
- [Out of scope](out-of-scope.md)
- [Practice](practice.md) (TRE-)
- [Reader with translation](reader-translation.md) (TRA-)
- [Reader](reader.md) (LEI-)
- [Review](review.md) (REV-)
- [Settings](settings.md) (AJU-)

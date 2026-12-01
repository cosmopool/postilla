# Dictionary

Fields, source and transformations: [postilla-content dictionary-data.md](../../../postilla-content/docs/dictionary-data.md).

| Id | Requirement |
|---|---|
| DIC-01 | Monolingual entry in Italian, always by lemma: "si siede" opens sedersi. Plurals, conjugated forms and forms with a clitic lead to the lemma. |
| DIC-02 | Sections in a fixed order. A section with no data does not appear. Section labels (Significati ↔ Significados) follow Settings › Immersion › Dictionary (AJU-02). The entry content always stays in Italian. |
| DIC-03 | The PT gloss is hidden and a tap reveals or hides it. It is always closed when an entry opens. With Immersion › Glosses = Italian, the entry shows no gloss. |
| DIC-04 | "Nella storia" shows the story sentence with the word highlighted. Tapping it returns to the excerpt. For verbs, it shows the form used. |
| DIC-05 | Conjugation: one tense at a time (Presente, Passato prossimo, Imperfetto, Futuro, Imperativo), with the form used in the story highlighted. The Imperativo is the 5th tense, so the learner finds in the entry what they practice (see [open](../open.md)). |
| DIC-06 | Every word of the entry that leads to a lemma in the dictionary opens it: in Significati and its examples, in Etimologia, and in Sinonimi, Contrari, Parole derivate, Termini correlati, Alterati and Da non confondere con. A tap or a long press (AJU-09) pushes its entry, with the LEI-02 choice page and "Sem verbete no dicionário" toast; a long press dragged selects an expression, as in the Reader. Words in prose look like Reader words (no underline); only the words of the last sections keep the link underline. A tap that stops an inertial scroll only stops it. The pressed word gets the press highlight and a haptic tick. All these sections are in v1. The stack holds up to 20 entries, and each one keeps its own scroll. With 2 or more entries in the stack, a floating "↩ Voltar à história" button sits above the bottom edge and pops the whole stack back to the Reader, at the same place. |
| DIC-07 | An expression opens as an entry. If it has no entry of its own, it pushes the same choice page as LEI-02, with one row for each word of the selection that has an entry. |
| DIC-08 | Entry app bar: back, a search pill ("Buscar") filling the space where the title would be (DIC-11), Hear pronunciation (OFF-40; pauses any active narration, LEI-15), bookmark and More options (copy, share, source). The headword does not move into the app bar on scroll. |
| DIC-09 | Attribution required on every entry, the same on all: "Fonte: Wikizionario, Wiktionary, WikDict · CC BY-SA". |
| DIC-10 | Tab root: search and `Histórico \| Salvas` selector. More options: sort, clear history. The root has no Review card: it lives in the Review tab (REV-01). |
| DIC-11 | Search in Italian, with suggestions on each letter. Finds lemmas and inflected forms. Accepts wildcards (`?` for one letter, `*` for several). With no result, shows "Você quis dizer". In an entry, tapping the search pill turns the app bar into the field with "Cancelar"; the suggestions drop over the entry under a scrim, and picking one pushes its entry on the same stack. Cancelar closes the layer and leaves the entry where it was. |

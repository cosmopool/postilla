# Dictionary

Fields, source and transformations: [postilla-content dictionary-data.md](../../../postilla-content/docs/dictionary-data.md).

| Id | Requirement |
|---|---|
| DIC-01 | Monolingual entry in Italian, always by lemma: "si siede" opens sedersi. Plurals, conjugated forms and forms with a clitic lead to the lemma. |
| DIC-02 | Sections in a fixed order. A section with no data does not appear. Section labels (Significati ↔ Significados) follow Settings › Immersion › Dictionary (AJU-02). The entry content always stays in Italian. |
| DIC-03 | The PT gloss is hidden and a tap reveals or hides it. It is always closed when an entry opens. With Immersion › Glosses = Italian, the entry shows no gloss. |
| DIC-04 | "Nella storia" shows the story sentence with the word highlighted. Tapping it returns to the excerpt. For verbs, it shows the form used. |
| DIC-05 | Conjugation: one tense at a time (Presente, Passato prossimo, Imperfetto, Futuro, Imperativo), with the form used in the story highlighted. The Imperativo is the 5th tense, so the learner finds in the entry what they practice (see [open](../open.md)). |
| DIC-06 | The words in Sinonimi, Contrari, Parole derivate, Termini correlati, Alterati and Da non confondere con can be tapped and push another entry. All these sections are in v1. The stack holds up to 20 entries, and each one keeps its own scroll. |
| DIC-07 | An expression opens as an entry. If it has no entry of its own, it pushes the same choice page as LEI-02, with one row for each word of the selection that has an entry. |
| DIC-08 | Entry app bar: back, Hear pronunciation (OFF-40), bookmark and More options (copy, share, back to story, source). |
| DIC-09 | Attribution required on every entry, the same on all: "Fonte: Wikizionario, Wiktionary, WikDict · CC BY-SA". |
| DIC-10 | Tab root: search and `Histórico \| Salvas` selector. More options: sort, clear history. The root has no Review card: it lives in the Review tab (REV-01). |
| DIC-11 | Search in Italian, with suggestions on each letter. Finds lemmas and inflected forms. Accepts wildcards (`?` for one letter, `*` for several). With no result, shows "Você quis dizer". |

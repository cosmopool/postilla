# Accessibility

| Id | Requirement |
|---|---|
| ACE-01 | With reduced motion, transitions become instant and state changes remain. |
| ACE-02 | Focus: on push, it goes to the new page's back, except in the Review and Practice session (REV-19). On pop, it returns to the source element. |
| ACE-03 | In the Reader, the screen reader reads by paragraph. Each word is a button, navigable with the words rotor: activating it opens the entry, whatever "Toque no texto" says (AJU-09), and a custom action "Marcar frase" does what a tap on the sentence does (LEI-05). Marking a sentence announces its position ("Parágrafo N, frase M.") and the sentence: beside the translation, the pair in the other half's language; with no other half on screen (the translation closed, or a story with none, TRA-10), the Italian sentence, in the screen reader's own voice, since an announcement carries no language. In an entry, words are not announced as links; each prose paragraph offers an "Abrir verbete" custom action per word. |
| ACE-04 | Each half of the split screen declares its language (the target and native ids, today `it` / `pt-BR`), so the screen reader voice switches language. |
| ACE-05 | Counts, states and changes are announced. No state depends on color alone. |
| ACE-06 | Touch targets of 44pt, with the documented exception of the words in the reading column (34pt lines). |
| ACE-07 | Large text: in Review and Practice, the answer field has a minimum height of 44pt and grows with the text. Verdicts and results wrap, without ellipses, and words are not broken. |

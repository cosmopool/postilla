# What changes in the books

Differences between the design books and this spec. The spec wins. The books will be fixed in the next design round.

## All books

- **Offline (OFF-01, OFF-41):** the "Sem conexão", "sincroniza depois" and "desativado offline" states and the messages that mention a connection are removed.
- **New states:** "Preparando o dicionário" (OFF-11), not enough space (OFF-12), missing Italian voice (OFF-41).
- **Tab bar (NAV-01):** four tabs, Library · Dictionary · Review · Settings, with a new icon for Review (not in the current list in `components-shared.md`). This applies to every book that draws the bar: book-dicionario, book-revisao and identity (book-biblioteca has it since v0.4).

## book-dicionario.html

- **Labels (DIC-02, AJU-02):** "padrão: italiano" and "Botões, avisos e o app bar ficam sempre em português" are removed. Everything follows Immersion.
- **Sections (DIC-06):** "Parole correlate" becomes "Termini correlati". Parole derivate, Alterati and Da non confondere con are added.
- **Gloss (DIC-03):** with Glosses = Italian, the pill does not appear.
- **Expression (DIC-07):** with no entry of its own, it opens the choice page, not the keyword's entry.
- **Tab root (SAL-01, SAL-04):** "Ordenar" (Most recent · A–Z) only in Saved. "Limpar histórico" with a confirmation dialog. History with one row per entry per day.
- The "Sem conexão" states of the entry and of the root are removed.
- **Conjugation (DIC-05):** the Imperativo is added as the 5th tense.
- **History (SAL-01):** an entry opened in a Review or Practice session has origin "Revisão". The day turns at 4 a.m.

## book-revisao.html

- **Placement (NAV-01, REV-01, DIC-10):** the "Revisão de hoje" card leaves the Dictionary root and goes to the Review tab root, above the Practice list, with four states (with cards, interrupted, nothing due, nothing saved).
- **Exercises (REV-04):** nine exercises. Added: Gender (2 options by sound), Article as a typed pattern card, Preposition, Adjective, Possessive, Piacere and Imperativo (with the negative); the 4-option Article is removed. Pattern card with the rule label. A regular verb has no card of its own. Conjugation only with Presente, Passato prossimo and Imperativo.
- **Settings › Review (AJU-07):** the Exercises and Conjugation tenses chips and the "Imagens" row are removed. The "Por dia" of 0 · 5 · 10 · 15 · 20 (default 10) becomes 0 · 3 · 5 · 10 (default 5). Three items remain. The screen's bar gets the 4th tab.
- **Images (REV-14):** the gallery or camera photo, the question variant with an image and the count in Settings are removed.
- **Scheduling (REV-06, REV-20):** FSRS-6 with every answer counting. Limits become 5 words + 2 forms + 1 pattern per day, a brake at 60 due and batches of 20. The quota stops counting "new cards of any type".
- **Correction (REV-07):** a missing accent in Word becomes Right with a notice; "Também é janela" gets no grade; article optional and checked; an error outside the target is Right with a notice.
- **Hint (REV-09):** it also exists on form cards, with the rule in one line.
- **Answer (REV-10, REV-11, REV-24):** new order; "Contar como certa" on the verdict line, also on Almost, with "Desfazer"; reason line; "A regra volta em…" on the pattern card.
- **Single button (REV-25):** Don't know · Check · Continue in the same place.
- **Counter and repeats (REV-21):** "N de M · +K", up to 2 repeats per card.
- **Reinforcement and new pattern (REV-22, REV-23):** the reinforcement transition line; the new-rule page and the `lista` pattern page.
- **In the story (REV-26):** "Ver o trecho ›" pushes the page with only the paragraph, instead of opening the story.
- **More options (REV-13):** changes between question and answer; "Abrir verbete" only on the answer.
- **"Já sei" (REV-05):** toast with Undo.
- **End (REV-16):** counts, new words, weakest pattern with "Treinar…", due cards left over.
- **Accessibility (REV-19, ACE-07):** the verdict's `role="status"` is removed. After checking, focus goes to the verdict, not to Continue. Field with an accessible name and a height that grows.
- **Practice (TRE-01..09):** new screens: topic list at the root, topic page, rule page (with and without "Treinar"), form choice, round with "N de 10 · +K" and end of round.
- **Data (REV-17):** the card and image tables are removed; answers become an insert-only log.
- **Requests to the design system (proposal, 7.4):** bar with 4 tabs and icon; toast with an action; field border with 3:1 contrast; "Mostrar dica" without an icon; "Na história" and the excerpt page reuse the entry's "Nella storia" component.

## identity.html

- **Chapters:** "Capítulo 2 de 6", "Página 1 de 6" and "Fim do capítulo 1. Continuar no capítulo 2?" are removed (out of scope).

## Settings book (to be created)

- Include Data: Export and Import (AJU-05). Immersion without onboarding (AJU-03).
- Include Review, with the three AJU-07 items, and the en.wiktionary credits in About (AJU-04).
- Include Idiomas as the first section, with the two rows and the note of AJU-08, and end About with the app's colophon (AJU-04, OFF-13).

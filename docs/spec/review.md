# Review

Spaced review of the learner's words and of A1 grammar, in the Review tab (NAV-01). Full design, pattern catalog and grading rules: [research/revisao-treino.md](../research/revisao-treino.md). Decisions (cited as **Dn**): [research/revisao-treino-decisoes.md](../research/revisao-treino-decisoes.md). Screens: [book-revisao.html](../design/book-revisao.html).

Terms used in this section and in 7B:
- **Card:** a memory scheduled by FSRS. The **word card** tests one word in one exercise (*binario* · Word; *uomo* · Plural). The **pattern card** tests a rule, and the word changes each time (Plural · -co, -go).
- **Pattern:** a regularity in the catalog, with id, level, rule in PT and IT, examples and members. A `regra` pattern is a pattern card. In a `lista` pattern, each member has its own word card.
- **Topic** and **rule:** for the learner, "Plural" is a topic and "-co, -go" is one of its rules.
- **Learner's words:** the Saved words and the NVdB words that Review has already introduced.

## Entry point and content

| Id | Requirement |
|---|---|
| REV-01 | Review starts from the "Revisão de hoje" card, at the top of the Review tab root, above the Practice list (TRE-01). Four states: |
| | • with cards: "Revisão de hoje · 20 cartões · 5 palavras novas". Tapping pushes the session (NAV-07); |
| | • interrupted: "Continuar revisão · 9 de 20 · +1". Tapping resumes; |
| | • nothing due, including after finishing: "Nada para revisar agora · Próxima revisão amanhã, 9 cartões." Not a link; |
| | • Source = Saved only and nothing saved: "Nada para revisar ainda · Salve palavras no Dicionário para elas entrarem aqui." Not a link. |
| REV-02 | New words come first from Saved, from oldest to newest, and then from NVdB, by frequency, band by band. Settings › Review › Source can limit this to "Só salvas" (AJU-07). A word with no PT gloss enters through the Word exercise with a blank (REV-15). An NVdB word with no gloss is left out, because in v1 it has no source sentence (D13, D18). |
| REV-03 | Saving makes the lemma a source of cards only in the part of speech of the entry where it was saved: saving "binario" noun does not generate cards for "binario" adjective. The save stays by lemma (SAL-02, D12). Removing from Saved takes the cards out of Review and keeps the answers; saving again resumes where it left off. A saved expression generates only the Word card. |
| REV-04 | Nine exercises: Word (see the gloss and write the word, PT→IT), Gender, Article, Conjugation, Plural, Preposition, Adjective (agreement), Possessive and Piacere. Conjugation tests three tenses: Presente, Passato prossimo and Imperativo (with the negative of *tu*). The v1 catalog has 30 A1 patterns in 9 topics (proposal, section 2.2). Catalog rules: |
| | • Gender is a 2-option choice by sound (*il · la*, *lo · la*; before a vowel, *un · un'*, because *l'* hides the gender), only for nouns whose ending does not tell the gender. The article form is a typed pattern card (D15); |
| | • all other form exercises are typed. Adjective, Possessive and Piacere use items written by hand in the catalog (*le chiavi ___ (nuovo)*), not generated sentences; |
| | • a regular verb never gets its own card: *parlare* appears only as a word of the pattern card for the -are Presente; |
| | • on a pattern card, the label states the rule (`PLURAL · -co, -go`). On a `lista` member, the label is only the topic (`PLURAL`), because "Irregulares" would already be a hint; |
| | • the word of the moment on a pattern card is the member the learner got wrong last time, if that was more than 1 day ago; otherwise, the one used longest ago. First the learner's words, then NVdB. Never the same one twice in a row. |
| | There is no setting per exercise or per tense: a topic leaves Review through the topic page (TRE-08). |
| REV-05 | A new word is introduced before it is first tested: lemma, article, gloss, definition and audio, with "Já sei" and "Aprender". The first question (Word) comes 3 cards later. "Já sei" (in the introduction or in More options) takes the word out of Review and puts it in Settings › Review › Words I know (AJU-07). A toast with an action confirms: "*chiave* não vai mais para a revisão. Desfazer", for 6 s; the timer pauses while the toast has focus. |

## Scheduling and session

| Id | Requirement |
|---|---|
| REV-06 | Scheduling by FSRS-6, as in Anki (D2, ARQ-82): |
| | • every answer in the card's own format, from any door (Review, repeats, reinforcement, Practice), updates stability and difficulty. Same-day answers go through the short-term formula. A lapse counts only on the first error of the day on a card in review; |
| | • grades: Wrong and Don't know → Again. Almost, or right with a hint → Hard. Right → Good. There is no Easy button: the grade comes from the correction, without asking the learner to rate; |
| | • unlock: a word's form cards (Gender, `lista` member) only enter after its Word card is answered right on a day after the introduction. A `lista` member only enters after Review has introduced its pattern (REV-23); |
| | • batch order: due cards from lowest to highest retention; new ones interleaved, 1 in every 4; different exercises alternate when there is a choice. Two cards of the same word are never in the same batch, except the introduction and the first test; |
| | • tapping a word in review in the Reader only opens the entry and does not affect scheduling (D27). |
| REV-12 | Each answer is recorded right away (OFF-04). Closing the session (chevron, edge gesture or system back) does not ask for confirmation. What was left stays due, and the day's card shows "Continuar revisão" (REV-01). |
| REV-16 | No gamification ([out of scope](out-of-scope.md)): no day streaks, points, goals or celebration. The end of Review shows only: "20 cartões revisados", "Certos 15 · Quase 2 · Errados 3", the day's new words ("5 palavras novas: chiave, giornale…"), the weakest pattern with the link to practice it (TRE-07), "Mais 34 vencidos." (only if some are left) and the "Continuar" and "Voltar à Revisão" buttons. |
| REV-20 | Limits (D7): batch of 20 cards, reinforcement included. Per day, up to 5 new words (0 · 3 · 5 · 10 in AJU-07), 2 new forms (Gender and `lista` members) and 1 new pattern. With more than 60 due at the start of the session, nothing new enters that day. Due cards have no limit. Quotas count only what Review created: Practice never spends quota. After 20, the end of the batch offers "Continuar" or stopping, and what is left stays due. The numbers depend on the new simulation ([open](../open.md)). |
| REV-21 | Counter "N de M · +K". M is the batch size and does not grow. N advances when a card appears for the first time (the introduction also advances it). K is the sum of pending repeats plus the new words waiting for their first test. The screen reader reads "Cartão 4 de 20, mais 1 para repetir". A wrong card comes back after at least 3 others, at most 2 times per session; after that, it is left for tomorrow (D21). Repeats count in FSRS (REV-06) and survive the app being closed. |
| REV-22 | Reinforcement (D8): one block per day with 3 items from the weakest pattern (TRE-07), in the first batch, after the 10th card, within the 20. With no weakest pattern, there is no block. The block starts with a transition line, with no new screen: "Reforço: plural em -co, -go · 3 cartões" and "Continuar". The short rule appears first only if the learner got any of the last 3 answers for that pattern wrong. They are 3 different words; in a `lista` pattern, only members the learner already has as cards. Reinforcement never creates a card, and the answers count in FSRS. |
| REV-23 | New pattern (D4): Review introduces up to 1 per day, the next in the catalog in *Dai! 1* order, with a level lower than or equal to the reading level and with at least one member among the learner's words. Reading level is the highest among stories in progress or read, A1 with none; in v1 the whole catalog is A1, and the filter cuts nothing (D32). `regra` pattern: the rule page (2 to 3 sentences and the examples table) with "Continuar"; the first question, typed, comes 3 cards later and creates the card. `lista` pattern: only the rule page; from then on, members that are learner's words can enter through the form quota. A topic removed from Review (TRE-08) introduces no patterns. |

## Question and correction

| Id | Requirement |
|---|---|
| REV-07 | Automatic correction (ARQ-85). The grade measures only the card's target: an error outside the target is shown, and the grade stands (D6). Rules (proposal, section 3.2): |
| | • an error outside the target is Right with a notice: *è arrivato* with subject *lei* → "Certo. Com *lei*: *è arrivata*."; |
| | • in Word, any form of the lemma counts: *serrande* → "Certo. A palavra no dicionário é *serranda*."; |
| | • the article is optional in every answer with a noun and, if present, is checked. A wrong article is Right with a notice ("O artigo é *i*: *binario* é masculino."). In Possessive, the article is the target; |
| | • accent: in Word, a missing accent is Right with a notice ("Falta o acento: *città*."); on a form card, it is Almost. The imperative apostrophe (*va'*) counts as an accent. An accent that changes the word (*e*/*è*, *da*/*dà*) is Wrong; |
| | • another lemma with the same gloss (*finestra*, when *finestrino* was asked) gets no grade: "Também é janela. Aqui, a palavra é outra." The card comes back at the end of the session with the first letter, and that answer is graded normally; |
| | • one letter off, with 6 letters or more, is Almost only in Word. On a form card, it is Wrong (*amichi*, *binarii*); |
| | • choice (Gender, Practice form choice): right is Good; wrong or Don't know, Again. There is no Almost; |
| | • Don't know is Again. Skipping records nothing. |
| | Per exercise: in Conjugation, the subject pronoun is optional and the pronominal verb's pronoun is required (*siede* for *si siede* is Wrong); alternative forms from the table count (*va'* and *vai*). In passato prossimo with *essere*, a swapped auxiliary is Wrong (*ho arrivato*) and any participle ending counts, with a notice if the subject calls for another ([open](../open.md)). In the negative imperative of *tu*, only *non* + infinitive. Adjective and Piacere accept only the blank or the whole sentence; Possessive accepts with or without the noun (*mia* or *mia madre*). The field turns off the keyboard's autocorrect, suggestions and auto-capitalization. |
| REV-08 | With the field active, an accent bar (à è é ì ò ù) sits above the keyboard. Each key has an accessible name ("e com acento grave"). |
| REV-09 | Hint ("Mostrar dica", no icon). In Word: the story sentence with a blank; with no sentence, or when the sentence is already the question, the first letter. On form cards: the rule in one line, without the answer ("-co, -go: ganha h."). In choices, there is no hint. Using the hint caps the grade at Almost (Hard, D20). |
| REV-15 | Immersion. For a word with no PT gloss, or with Immersion › Glosses = Italian, Word asks through the source sentence with a blank, with the aligned PT sentence as a clue; with no sentence, through the first definition in Significati with a blank (D13; see [open](../open.md)). The lemma and the words that start with the same 5 letters become blanks. Labels, buttons, instructions, verdicts, notices, topic and rule names and rule texts follow Immersion › Labels and buttons (D14). The names "Revisão" (*Ripasso*) and "Treino" (*Allenamento*) and the page titles follow Navigation. Tense names, person, part of speech, *Piacere* and the questions of the hand-written items always stay in Italian, as in the entry. |
| REV-25 | Single button: with the field empty, "Não sei"; with text, "Conferir"; on the answer, "Continuar", in the same place. Never two buttons side by side. In choices, the bar shows only "Não sei". The field has no placeholder and grows with the text. Keyboard: Enter checks; on the answer, Enter is ignored for 500 ms and then acts as Continue; Esc goes back; in choices, 1 and 2 pick the option. The keyboard goes down on checking and comes up on the next typed card. |

## Answer

| Id | Requirement |
|---|---|
| REV-10 | The answer shows, in this order: the verdict, with undo (REV-11); when the card comes back, the reason (REV-24); the word with article and the listen button; part of speech and IPA; the gloss (closed pill, which does not appear with Glosses = Italian); the form; the rule applied to the word ("*medico* é exceção: *medici*.") with "Ver a regra ›"; In the story (REV-26); "Continuar". The question shrinks to one line, and on a wrong answer the letter that differs is underlined. In a choice, the tapped option gets ✓ or ✕ and the right one is marked. On a pattern card, "Volta em 4 dias" becomes "A regra volta em 4 dias", because the word will be a different one. The grade is already recorded when the answer appears. Audio plays only from the button, never on its own (OFF-40, OFF-41, D33). |
| REV-11 | On Wrong and Almost, "Contar como certa" sits on the verdict line and changes the grade to Right, recalculating the interval. Once tapped, it becomes "Contada como certa." and "Desfazer". Don't know has no undo: the button only exists with the field empty. |
| REV-13 | More options changes between question and answer. On the question: Skip card (goes to the end of the batch, recording nothing) · I know this word (only in the Word exercise, only in Review) · Report a card error. On the answer: Open entry (pushes, SAL-01) · I know this word · Report a card error. There is no entry before answering. "Relatar erro no cartão" opens email like LEI-09. |
| REV-24 | Why this card (D17): one line on the answer, next to "Volta em…", and at the end of the session; never on the question, where it would be a hint. Texts: "Errou há pouco", "Palavra nova · das salvas", "Palavra nova · das mais comuns", "Regra nova". A normal due card has no line, and reinforcement is stated once, on the transition line (REV-22). |
| REV-26 | In the story (D22). When the word has a source sentence (the sentence recorded when saving in the Reader), the answer shows the sentence with the form highlighted and "Ver o trecho ›". The link pushes a page with only the sentence's paragraph, with the story's title and level and the saved form highlighted, without the Reader, without a bar and without a dock. Opening the page does not record progress, completion or last opened story. "Voltar ao cartão" returns to the answer, with focus on the link. In v1, NVdB words and words saved from search have no sentence (D18). |

## Data and accessibility

| Id | Requirement |
|---|---|
| REV-14 | Removed: images on the card were postponed until after v1 (D24, [out of scope](out-of-scope.md)). The id is not reused. |
| REV-17 | Review and Practice answers live in an insert-only log in the user database (OFF-30, ARQ-80). No answer is changed or deleted: "Contar como certa", "Desfazer" and "Já sei" are new rows. Card state, weakness, quotas and repeats are computed from the log (ARQ-81), and none of it is stored. The log goes along in Export (AJU-05). |
| REV-18 | Question and answer come from the dictionary at card time, so a content update takes effect on the next card. If the entry or the pattern leaves the content, its cards leave Review, the answers stay and the word stays in Saved (OFF-32). A card is only active if the source exists, the lemma is not in "Já sei" and the topic is in Review (ARQ-83). |
| REV-19 | Session accessibility: |
| | • when a typed card opens, focus goes to the field, with an accessible name that joins instruction, question and clue ("Escreva o plural. il medico, sostantivo maschile, singolare."). In a choice, it goes to the options group, named after the question; |
| | • after checking, focus goes to the verdict (focusable, without `role="status"`), read as a single sentence ("Não é essa. A resposta é i medici."); |
| | • on the introduction, focus goes to the lemma; on the reinforcement transition, to the line; at the end, to the title. When coming back from a pushed page, to the link that opened it (ACE-02); |
| | • the field has `lang="it"`. The blank is read as "lacuna", the IPA is hidden from the screen reader and state always has icon and text (ACE-05). Large text: ACE-07. Reduced motion: ACE-01. |

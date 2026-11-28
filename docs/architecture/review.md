# Review and Practice

Behavior in the `REV-` and `TRE-` requirements of the functional spec, based on the [Review and Practice proposal](../research/revisao-treino.md) and the [decisions](../research/revisao-treino-decisoes.md) (cited as **Dn**). One log, one fold, one generator, one grading and two doors: in Review the app picks the cards; in Practice, the learner picks the topic.

```
dict (read-only)                        user
  entry.data: article, plural, conj       saved ── lemma + pos + source sentence
  rule: pattern catalog                   answer ── insert-only log
  drill: members and curated items           │
     │                                       ▼
     └──► exercise generator ◄──── log fold in the isolate (FSRS, weakness, quotas, repeats)
                  │
        Review door · Practice door
                  │
            grade() ─► INSERT into answer
```

| Id | Decision | Reason |
|---|---|---|
| ARQ-80 | Answers live in the `answer` table of `user`, insert-only: no row changes or is deleted. "Contar como certa" writes `ok`, "Desfazer" writes `void` and "Já sei" writes `known` (undone by a `void`). The row that corrects or undoes another points to it in `replaces` and inherits its `at` and `day` ([open](../open.md)). A row is effective when no effective row replaces it: read from newest to oldest, a `void` cancels the row it replaces, and the previous one counts again. Skip and Ambiguous (G5) write nothing. | P08, P09. The log is the source of truth, and future sync only adds rows, with no edited-row conflict (OFF-31). Undo is a single case: one more row. |
| ARQ-81 | State is a fold of the log, done in the database isolate (ARQ-31) and kept in memory: FSRS state of each card (S, D, lapses, due date), weakness of each pattern (ARQ-89), the day's quotas, the repeats queue, introduced words and "Já sei". The fold reads the effective rows in `(at, id)` order when Review or Practice opens. A new answer is applied only to its card; one that replaces another rebuilds the card from its rows. Nothing from the fold is stored. | P08. No mutable column to keep in sync with the log. Changing the algorithm or the grade table recomputes everything, with no migration. The repeats queue comes from the log and survives the app being killed. Estimated cost in the tens of ms, ~0.3 s with 5 years of use, to be measured ([open](../open.md)). |
| ARQ-82 | Scheduling is FSRS-6 (21 parameters) as in Anki. Every effective answer in the card's own format, from any door (Review, repeats, reinforcement, Practice), updates S and D: the first of the day is a normal review, with the real days since the previous one (early, if the card was not due); the others on the same day use the FSRS-6 short-term formula. The first counted answer creates the card, with initial S and D. The lapse counter goes up only on the first Again of the day of a card in review. The card's format comes from `skill` (choice in `genere`, typed in the others); Practice's form choice does not count, nor do `intro`, `known` and `void`. The grade comes from `(verdict, reason, hinted, format)` through a table in the code. The interval is in whole days, at least 1, with Anki's fuzz on a fixed seed (ARQ-88). | A single rule, with no `if` per door. As in Anki, the behavior is known and can be checked against the reference implementation. The grade is not stored, so changing the table needs no migration. |
| ARQ-83 | An active card is a filter, never a column. A card is active when the source exists (saved word with `deleted_at = 0` and the card's `pos`, or NVdB word introduced by Review; pattern with some answer and `rule.retired = 0`), the card exists in `dict` (`entry` or `drill` row), the lemma is not in "Já sei", the topic was not taken out of Review (`setting`) and, only at the Review door, the card is unlocked. `user` attaches `dict` read-only (`ATTACH 'file:…?mode=ro&immutable=1'`) to join `saved` and `drill` in one query; the rest comes from the fold. | Suspending, removing and taking out a topic do not edit or delete any answer (OFF-34, REV-03). An entry or pattern that leaves `dict` disappears from Review on its own, as in OFF-32. An NVdB word answered only in Practice does not pass the source check and never becomes due in Review. |
| ARQ-84 | A single day, the `localDay`: the device's local date with the rollover at 4 a.m., as an integer `AAAAMMDD` (`20261016`). It applies to `answer.day`, `history.day`, the quotas, the FSRS "same day" and the due date (due = `due ≤ today`). It is written at the time of the row and never recomputed: changing time zone does not move old answers. | It is Anki's default rollover: someone reviewing at midnight does not get a new day in the middle of the session. One day concept, not two. |
| ARQ-85 | Grading is a single function, `grade()`, at both doors: it takes the exercise and what was typed or tapped and returns `verdict` and `reason`, by rules G1–G9 and the per-skill table of the proposal. It runs in the database isolate, because G2 and G5 look up what was typed in `dict` (form → lemma → gloss) and G4 compares by the normalized column (ARQ-63). G6's "one letter different" is measured by `osa()`, the OSA distance, which ARQ-66 now also uses. | One generator and one grading for Review and Practice. A single distance in the app: *finsetrino* is one error, not two. |
| ARQ-86 | The pattern catalog is the `rule` table of `dict`, generated from `rules.toml` in `postilla-content`. The `rule.id` (`pl.co_go`) is the pattern card key: append-only, never renamed or removed. A pattern that is dropped gets `retired = 1`; a pattern that is split gets new ids, and the history starts over on them. `position` is the *Dai! 1* order in which Review introduces the patterns and the order within the topic. The enums `skill`, `tense` (with the imperative as 5) and `person` have fixed values after v1, with Italian names, and only get additions. | Renaming an id would erase the learner's history. A rule's text is fixed in a content patch, with no new app version and no per-pattern `switch` in the code. |
| ARQ-87 | `drill` is the membership index: one row per noun × skill (`genere`, `articolo`, `plurale`, `preposizione`), per verb × tense (plus one for `imper.neg`) and per curated item, each with its own `rule`. In the curated items (`accordo`, `possessivo`, `piacere`), the row carries the question (`cue`) and the answer (`answer`); in the others, the answer comes from `entry.data` (`plural`, `article*`, `conj`). `user` never stores `drill.entry_id` (ARQ-35): the card is `lemma·pos·skill·tense` or the `rule.id`. | The generator has one case per skill and reads the curated items from their own row. The app does not decide who is a member of which pattern: the pipeline classifies once, at build time ([pipeline](pipeline.md)). |
| ARQ-88 | No choice in selection or in the generator uses `Random`. Batch tie-breaks, current word, person asked, order of the options in choices and Practice's weighted draw come from `fnv1a32` over the card key and the `localDay` (plus the item position, in Practice). The FSRS fuzz uses `fnv1a32(card + reps)`. | State and batch are a function of the log and the day: the same log on the same day always gives the same batch. Tests (ARQ-90, ARQ-93) stay reproducible with no injected seed. |
| ARQ-89 | Each pattern's weakness is computed in the same fold, by the formula below. A pattern's target is the answers of the pattern card (`regra`) or of the member cards (`lista`), from any door, including form choice, with weight 0.5. Vocabulary has no weakness in v1. | FSRS retention says whether the learner remembers now; weakness says how much they get right. A pattern reviewed yesterday has high retention even when half the answers are wrong. The thresholds are assumptions, to be tuned after the simulation ([open](../open.md)). |

```
for each effective graded answer whose target is pattern p:
  w   = 0.5 ^ (age_days / 30)                -- age in localDay; 30-day half-life
        × (0.5 if choice, 1 if typed)
  bad += w   if Again (Wrong, Don't know)
  ok  += w   if Good or Hard
  n   += 1

weakness(p) = (bad + 1) / (ok + bad + 4)      -- Beta(1, 3) prior: 25% error with no data
weak(p)     = n >= 5  and  weakness(p) >= 0.35
weakest     = the weak one with the highest weakness; tie-break by lowest FSRS retention, then by id
```

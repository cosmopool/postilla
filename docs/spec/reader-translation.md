# Reader with translation

| Id | Requirement |
|---|---|
| TRA-01 | Horizontally split screen: Italian on top, Portuguese below. Ratios 50/50 (default), 65/35 and closed. Italian never gets less than 50%. |
| TRA-02 | The last open ratio is saved on the device. |
| TRA-03 | The divider snaps to the nearest ratio on release. Releasing with Italian above 82% closes the translation. |
| TRA-04 | A tap on either half marks the sentence and its pair in the other half (LEI-05). A long press on an Italian word opens the dictionary (LEI-02); the Portuguese half never opens the dictionary. With "Toque no texto" = Palavra (AJU-09), a tap on an Italian word opens the dictionary and a long press marks the pair. |
| TRA-05 | One active sentence at a time. Tapping it again unmarks it. If the pair is out of view, the other half scrolls the minimum to show it. |
| TRA-06 | A long press dragged across words selects an expression limited to the sentence (LEI-03). |
| TRA-07 | Scrolling of the two halves is synced by paragraph, led by the last half that received a tap. Sync is recalculated when moving the divider, changing the text size or rotating the device. |
| TRA-08 | Sentences and paragraphs are aligned 1:1 between Italian and Portuguese (a requirement for the content): paragraph *p*, sentence *s* is the same sentence in every translation, and the app pairs the two files by index (handoff §3). |
| TRA-09 | The translation is always in the native language, whatever the Immersion, and available whenever the story has one (TRA-10). The Glosses area (AJU-02) applies only to the entry's gloss. |
| TRA-10 | A story published before the native language was added has no translation in it (handoff §3). It opens target-only, and word lookup and narration still work. Its card has the note "Sem tradução", in the language of Immersion › Navigation. In the Reader, "Mostrar tradução" stays visible but disabled, with the accessible hint "Esta história ainda não tem tradução em português". The note goes away when a later sync brings the translation. |

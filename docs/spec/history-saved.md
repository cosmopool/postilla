# History and Saved

| Id | Requirement |
|---|---|
| SAL-01 | Every opened entry goes into History, grouped by day, with lemma, part of speech and origin. The origin is the story, or "Revisão" for an entry opened in a Review or Practice session (D29). The day turns at 4 a.m., the same day as Review (ARQ-84). Each day has one row per entry: reopening moves the row to the top of the day and updates the origin. History has no limit. "Limpar histórico" asks for confirmation in a dialog and does not affect Saved. |
| SAL-02 | Save and remove only through the bookmark (on the entry and on list rows). A toast confirms: "Salva em Dicionário › Salvas" or "Removida das Salvas". The word is saved by lemma (ARQ-35): saving "binario" noun also saves "binario" adjective, and removing from one removes from both. The part of speech of the entry where the word was saved only decides which cards it generates in Review (REV-03). |
| SAL-03 | An expression with its own entry is saved as a single item. |
| SAL-04 | Saved has two sort orders: Most recent (default) and A–Z. The choice is saved on the device. History has no sorting: it is always by day, from most recent to oldest, and only the Saved tab shows "Ordenar". Empty state: "Nenhuma palavra salva ainda". |
| SAL-05 | A saved word appears with a dotted underline in the Reader and in the related-word lists. In the Reader, every form of the lemma is dotted ("serrande" with "serranda" saved). A form of more than one lemma is dotted if any of them is saved (ARQ-54). |

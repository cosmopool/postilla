# Postilla

An app for reading short stories in a language you are learning, with a monolingual dictionary one tap away, entirely offline. Each term is given as **Português** · *English*: Portuguese is how the owner talks about it, English is the name used in code and spec.

## Languages and stories

**Língua-alvo** · *Target language*:
The language the learner is learning, and the only one with a dictionary and **narração**.
_Avoid_: italiano (as a synonym), learning language

**Língua nativa** · *Native language*:
The language the **traduções** shown next to the text are in, and the default language of the interface.
_Avoid_: português (as a synonym), source language

**Par de línguas** · *Language pair*:
The **língua-alvo** and **língua nativa** the learner picked; it belongs to the learner, never to a **história**.
_Avoid_: locale

**História** · *Story*:
A text published as a set of **traduções** with the same **parágrafos** and **frases**, in no language of its own.
_Avoid_: livro, capítulo, texto

**Tradução** · *Translation*:
One language's version of a **história**; the one in the **língua-alvo** is read, the one in the **língua nativa** is shown alongside.
_Avoid_: versão

**Parágrafo** · *Paragraph*:
A run of **frases** of a **história**.

**Frase** · *Sentence*:
The smallest aligned unit of a **história**: sentence *s* of paragraph *p* is the same sentence in every **tradução**.

**Nível** · *Level*:
A **história**'s CEFR difficulty, A1 to C2, named by what a reader at that level reads without struggling:
- **A1**: short, isolated sentences with very common words and names, about the concrete and the immediate, reread as needed.
- **A2**: short, simple texts on everyday matters, in the most frequent vocabulary.
- **B1**: straightforward texts on familiar matters, with a linear narrative.
- **B2**: contemporary literary prose and long texts, read with a good deal of independence; uncommon expressions still trip the reader.
- **C1**: long, complex texts, literary ones included, with an ear for differences of style; the dictionary is still opened often.
- **C2**: virtually any written text, including literature in archaic, regional or ornate language.

## Reading

**Leitor** · *Reader*:
The screen where a **história** is read.

**Folha de rosto** · *Title page*:
The start of a **história** in the **Leitor**, before its first **parágrafo**, ending in the **colofão**.

**Colofão** · *Colophon*:
The facts about a **história** on its **folha de rosto**: credit, reading and narration time, vocabulary coverage, missing **tradução**.

**Leitura com tradução** · *Split view*:
The **Leitor** with the **tradução** in the **língua nativa** beside or below the text.
_Avoid_: modo bilíngue

**Dock** · *Dock*:
The bar at the bottom of the **Leitor**, holding the **transporte** and the translation button.

**Narração** · *Narration*:
A recorded reading of a **tradução** in the **língua-alvo**, timed **frase** by **frase**.
_Avoid_: áudio, TTS (that is **pronúncia**)

**Transporte** · *Transport*:
The three narration buttons in the **dock**: previous sentence, play/pause, listen again.
_Avoid_: player

**Frase marcada** · *Marked sentence*:
The one **frase** the learner tapped or the **narração** is reading, marked in both halves of the **leitura com tradução**; the **narração** plays from it.
_Avoid_: frase ativa, frase atual, par marcado

**Progresso** · *Progress*:
Where the learner stopped in a **história**: the **frase** the **narração** plays from or, once the learner scrolls with the **narração** stopped, the last **parágrafo** that reached the top of the screen. The **Leitor** reopens the **história** there, and reaching its end takes the **progresso** back to the start.
_Avoid_: posição de leitura, marcador (that is the bookmark of **Salvas**), porcentagem lida

**Lida** · *Completed*:
A **história** the learner reached the end of, by reading, by its **narração** ending or by marking it. Reopened, it stays **lida** until its first saved **progresso**, which puts it back in progress, as restarting it from the beginning does; reaching the end makes it **lida** again.
_Avoid_: concluída, terminada

## Dictionary

**Verbete** · *Entry*:
The dictionary page of one **lema**.

**Lema** · *Lemma*:
The dictionary form a **verbete** is filed under (*sedersi*).

**Forma** · *Form*:
A word as it appears in a text (*si siede*), which leads to one or more **lemas**.

**Expressão** · *Expression*:
Several words selected together in the **Leitor** and looked up as one.
_Avoid_: locução (as a synonym)

**Página de escolha** · *Choice page*:
The page listing the **lemas** a **forma** or **expressão** leads to, when there is more than one.

**Glosa** · *Gloss*:
The short **língua nativa** translation of a **lema**, hidden until tapped.
_Avoid_: tradução (that is a **história**'s)

**Pronúncia** · *Pronunciation*:
A **lema** read aloud by the system's voice.

**Pilha de verbetes** · *Entry stack*:
The **verbetes** opened one on top of another, each with its own scroll, unwound by going back.

**Histórico** · *History*:
Every **verbete** opened, by day.

**Salvas** · *Saved*:
The **lemas** and **expressões** the learner bookmarked.
_Avoid_: favoritos, glossário

## Settings

**Imersão** · *Immersion*:
How much of the app is in the **língua-alvo**, set per area: navigation, labels and buttons, dictionary, **glosas**.

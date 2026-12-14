# Dixit

Versione digitale di *Dixit* (Jean-Louis Roubira, Libellud), il gioco delle immagini e della fantasia, con tutti i
mazzi del modulo Tabletop Simulator *Dixit: Complete Collection*. Fatta con Godot 4.7 per la ludoteca.

- **Il tavolo** (TV, iPad o computer): a sinistra il tabellone con il percorso dei punti e i conigli, in alto il
  fumetto con il Narratore e il suo indizio, al centro le carte calate (coperte, poi scoperte e numerate, poi con i
  voti e il nome di chi le ha giocate), in basso il diario.
- **I telefoni**: si inquadra il QR code (o si apre `telefono.html` e si scrive il codice di 4 lettere). Sul telefono
  si vede la propria mano, si scrive l'indizio quando si è il Narratore, si sceglie l'esca e si vota. La scheda
  *Tavolo* mostra le carte scoperte, i punteggi e il diario: chi è lontano gioca da casa con lo stesso codice.
- **Su questo schermo**: chi non ha il telefono gioca sul tavolo; con più giocatori sullo schermo una tendina nasconde
  le carte finché il giocatore giusto non tocca «Sono io».
- **L'IA** gioca i posti vuoti (anche se Dixit non ha un solitario): otto personaggi con il loro ritratto
  (generati con Kling AI, originali in `Desktop/Ludoteca/Dixit/Ritratti IA`); per ognuno si scelgono nella sala
  d'attesa lo **stile** (Poetico, Equilibrato, Letterale) e la **bravura** (Distratto, Attento, Esperto), con un breve
  commento che descrive come gioca.
- **Selfie e costumi**: dal telefono ci si fa una foto che compare sul tavolo, da sola o dentro uno dei 12 costumi
  «volto bucato» (cavaliere, astronauta, mago, pirata, regina, aviatrice, sirena, domatrice, coniglio, gufo, volpe,
  gatto) generati con Kling AI; `tools/sagome.py` ritaglia l'ovale verticale del volto, ridipinge il bianco avanzato
  e salva la posizione del buco (`web/img/sagome/buchi.json`).
- **Fine del turno animata**: i conigli volano dai giocatori alle carte votate, poi si svela la carta del Narratore,
  i punti volano dalle carte ai giocatori e i conigli avanzano casella per casella sul percorso.

Si gioca qui: **https://tannoiser2.github.io/Dixit/**

## Le regole

Edizione 2021 (3-8 giocatori, 30 punti), con:
- la partita a **3 giocatori** (7 carte in mano, due carte a testa sul tavolo);
- il **doppio voto di Odyssey** con 7-8 giocatori (facoltativo, si sceglie nella sala d'attesa);
- traguardo a 20, 30 o 40 punti, oppure «mazzo» (la regola della prima edizione: finisce quando il mazzo non basta).

Il regolamento completo, a pagine, è nel gioco (pulsante *Regole*). C'è anche un **tutorial guidato**: una partita di
prova in cui si fa prima l'esca e poi il Narratore, con la spiegazione di ogni passo calcolata sulla partita vera.

## I mazzi

Dixit (base e promo, 148), Odyssey, Journey, Quest, Origins, Daydreams, Memories, Revelations, Harmonies, Mirrors,
10° Anniversario, Museo di Cracovia, Cérémonie, Disney (90), Stella, Dixit Kids: 1.414 carte, in `web/carte/<mazzo>/`.
Si scelgono nella sala d'attesa toccando le scatole.

## Come «vede» l'IA

Le carte e le parole italiane passano da un modello che lega immagini e testo (`tools/impronte.py`):
ne esce una «impronta» numerica per ogni carta e per ~17.000 parole e frasi (`assets/dati/`). Nel gioco quanto un
indizio sta bene con una carta è il prodotto scalare delle impronte: niente server, funziona anche offline.

Strategie (dai consigli dei giocatori esperti):
- **Narratore**: oltre alle parole comuni ha ~330 parole evocative (`tools/evocative.txt`: nostalgia, attesa, dualità…)
  e ~270 proverbi e titoli (`tools/frasi.txt`); per ogni carta sono già calcolati gli indizi migliori simulando migliaia di tavoli (le esche degli
  altri sono la migliore di 6 carte a caso); si sceglie l'indizio con la miglior speranza di punti, cioè trovato da
  alcuni ma non da tutti. I personaggi poetici puntano a indizi più difficili, quelli letterali a indizi più facili.
- **Esca**: la carta della mano più vicina all'indizio, per attirare voti.
- **Voto**: la carta più vicina all'indizio, ma l'IA ricorda lo stile di ogni Narratore: se di solito non lo trova
  nessuno, la carta più ovvia diventa sospetta.
- **Doppio voto**: il secondo voto solo se due carte sono quasi alla pari (votando una volta sola si prende un punto in più).

Per rifare le impronte: `python3 tools/impronte.py` (serve il modello SigLIP 2 multilingue da Hugging Face; in
mancanza c'è la riserva `SOLO_RISERVA=1 PESI_RISERVA=<file .pt>`: CLIP inglese da GitHub più il dizionario WordNet
italiano-inglese).

## Online

Firebase della ludoteca (progetto condiviso, radice `dixit`, regola comune): stanza in `dixit/rooms/<CODICE>`,
partita in corso salvata in `dixit/salvataggi/<uid>` (dal menu: *Riprendi la partita*). Se un telefono esce, al suo
posto gioca l'IA finché non rientra; un telefono che entra a partita iniziata prende il posto di un giocatore IA.
«Decide l'IA» sceglie per chi si è addormentato.

## Sviluppo

- `scripts/motore.gd` regole, `scripts/ia.gd` IA, `scripts/main.gd` tavolo, `scripts/testi.gd` regolamento e tutorial.
- `web/` pagina dei telefoni (`telefono.html`, `js/telefono.js`), ponte con Firebase (`js/ponte.js`, `js/rete.js`), carte.
- Prove: `godot --headless --path . -s tests/sim.gd` (partite automatiche tutte IA),
  `xvfb-run godot --path . -s tests/foto.gd -- prova=5 io` (schermate), `python3 tests/browser.py` (tavolo + due
  telefoni nel browser, rete di prova locale), `python3 tools/controlla_glifi.py` (nessun carattere senza glifo).
- Pubblicazione solo a richiesta: Actions → *Pubblica* → *Run workflow*, oppure un commit con `[pubblica]` nel
  messaggio. La ludoteca privata su Cloudflare prende il pacchetto da qui.

Materiale originale (modulo TTS, regolamento) in `Desktop/Ludoteca/Dixit` sul Mac; carte ritagliate con
`strumenti/ritaglia.py` in quella cartella.

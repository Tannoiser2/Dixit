#!/usr/bin/env python3
"""Calcola le «impronte» che permettono all'IA di Dixit di vedere le carte e capire gli indizi in italiano.

Uso: python3 tools/impronte.py [--parole 15000] [--candidati 7000]
Serve: torch, open_clip_torch, spacy + it_core_news_sm, numpy, pillow; il modello SigLIP 2 multilingue
(scaricato da Hugging Face) e la lista di frequenza delle parole italiane (FrequencyWords, OpenSubtitles 2018).

Produce in assets/dati/:
  info.json      dimensioni e scale
  carte.bin      un vettore (int8) per carta, nell'ordine di scripts/regole.gd, già centrato
  parole.json    il vocabolario (parole e frasi) con cui l'IA capisce gli indizi dei giocatori
  parole.bin     un vettore (int8) per parola, nello stesso spazio ridotto delle carte
  indizi.json    per ogni carta i migliori indizi da Narratore: [indizio, punti attesi, probabilità di trovarla]

Come: le immagini e le parole passano dal modello (SigLIP 2, che lega testo e immagini in molte lingue); i vettori
delle carte vengono ridotti con l'analisi delle componenti principali (PCA) e le parole proiettate sulla stessa
base. Per gli indizi da Narratore si simula il tavolo: per ogni parola si estraggono a caso le esche degli altri
giocatori (la migliore di 6 carte a caso, come farebbe un giocatore vero) e si stima la probabilità che un
giocatore trovi la carta del Narratore; i punti attesi del Narratore sono 3 x P(la trovano alcuni ma non tutti).
"""
import argparse, json, os, re, sys, time
import numpy as np

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
MAZZI = [('base', 148), ('odyssey', 84), ('journey', 84), ('quest', 84), ('origins', 84), ('daydreams', 84),
         ('memories', 84), ('revelations', 84), ('harmonies', 84), ('mirrors', 84), ('anniversary', 84), ('mnk', 84),
         ('ceremonie', 84), ('disney', 90), ('stella', 84), ('kids', 84)]
VUOTE = set("""il lo la i gli le un uno una di a da in con su per tra fra e o ma che del della dei delle dello degli al alla ai
alle allo agli nel nella nei nelle nello negli sul sulla sui sulle non si mi ti ci vi è sono come quando più anche ne
io tu lui lei noi voi loro mio mia tuo tua suo sua questo questa quello quella qui qua lì là ho hai ha abbiamo avete hanno
sei siamo siete era ero eri erano sto stai sta stanno fa fai faccio fare essere avere cosa cose chi dove perché però poi
già ancora sempre mai molto poco tutto tutti tutta tutte niente nulla qualcosa qualcuno ok sì no oh ah eh beh ciao grazie
prego allora quindi dunque cioè vabbè okay hey""".split())

def carica_modello():
    import torch, open_clip
    torch.set_num_threads(os.cpu_count() or 2)
    scelte = [('ViT-B-16-SigLIP2-256', 'webli'), ('xlm-roberta-base-ViT-B-32', 'laion5b_s13b_b90k'), ('ViT-B-16', os.environ.get('PESI_RISERVA', 'laion400m_e32'))]
    if os.environ.get('SOLO_RISERVA'):
        scelte = scelte[-1:]
    for nome, pre in scelte:
        try:
            m, _, prep = open_clip.create_model_and_transforms(nome, pretrained=pre)
            tok = open_clip.get_tokenizer(nome)
            m.eval()
            print('modello', nome, flush=True)
            return m, prep, tok, nome
        except Exception as e:
            print('non riesco a caricare', nome, e, flush=True)
    sys.exit(1)

# ---------------------------------------------------------------- riserva: modello inglese + WordNet italiano
_wn = None
def in_inglese(frase):
    """Traduce una parola o una frase italiana in inglese con WordNet (Open Multilingual Wordnet).
    Per ogni parola piena prende i nomi dei primi significati; restituisce le varianti da mediare."""
    global _wn
    if _wn is None:
        from nltk.corpus import wordnet
        _wn = wordnet
    varianti = []
    pezzi = []
    for w in re.split(r"[\s']+", frase.lower()):
        if not w or w in VUOTE:
            continue
        syn = _wn.synsets(w, lang='ita')
        if not syn and len(w) > 4:
            for fine in ['o', 'a', 'e', 'i', 'are', 'ere', 'ire']:
                syn = _wn.synsets(w[:-1] + fine, lang='ita') or syn
                if syn:
                    break
        nomi = []
        for s_ in syn[:3]:
            for l in s_.lemmas()[:2]:
                n = l.name().replace('_', ' ')
                if n not in nomi:
                    nomi.append(n)
        if nomi:
            pezzi.append(nomi)
    if not pezzi:
        return []
    if len(pezzi) == 1:
        return pezzi[0][:3]
    # frase: le parole tradotte (prima variante) messe insieme, più una seconda versione
    return [' '.join(p[0] for p in pezzi), ' '.join(p[min(1, len(p) - 1)] for p in pezzi)]

def norm(x):
    return x / np.linalg.norm(x, axis=-1, keepdims=True)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--parole', type=int, default=15000)
    ap.add_argument('--candidati', type=int, default=7000)
    ap.add_argument('--dim', type=int, default=128)
    ap.add_argument('--frequenze', default='/home/claude/it50k.txt')
    a = ap.parse_args()
    import torch
    from PIL import Image
    m, prep, tok, nome_mod = carica_modello()
    cache = os.path.join(R, 'build', f'impronte_cache_{nome_mod}.npz')
    os.makedirs(os.path.dirname(cache), exist_ok=True)
    # ---------------------------------------------------------------- carte
    if os.path.exists(cache):
        C = np.load(cache)['C']
    else:
        files = [os.path.join(R, 'web', 'carte', k, f'{i:03d}.webp') for k, n in MAZZI for i in range(n)]
        C = []
        t0 = time.time()
        with torch.no_grad():
            for b in range(0, len(files), 16):
                x = torch.stack([prep(Image.open(f).convert('RGB')) for f in files[b:b + 16]])
                C.append(m.encode_image(x).float().numpy())
                if b % 160 == 0:
                    print(f'carte {b}/{len(files)} {time.time() - t0:.0f}s', flush=True)
        C = norm(np.concatenate(C))
        np.savez(cache, C=C)
    print('carte', C.shape, flush=True)
    # ---------------------------------------------------------------- vocabolario
    freq = []
    for riga in open(a.frequenze, encoding='utf-8'):
        w = riga.split()[0].lower()
        if re.fullmatch(r"[a-zàèéìíòóù']{3,}", w) and w not in VUOTE and "'" not in w:
            freq.append(w)
    import spacy
    nlp = spacy.load('it_core_news_sm', disable=['parser', 'ner'])
    candidati = []
    visti = set()
    for doc in nlp.pipe(freq[:a.candidati * 2], batch_size=512):
        t = doc[0]
        lem = t.lemma_.lower()
        if t.pos_ in ('NOUN', 'ADJ') and lem not in VUOTE and lem not in visti and re.fullmatch(r'[a-zàèéìòù]{4,}', lem):
            visti.add(lem)
            candidati.append(lem)
        if len(candidati) >= a.candidati:
            break
    frasi = [l.strip() for l in open(os.path.join(R, 'tools', 'frasi.txt'), encoding='utf-8') if l.strip() and not l.startswith('#')]
    vocab = list(dict.fromkeys(freq[:a.parole] + candidati + frasi))
    print('vocabolario', len(vocab), 'candidati', len(candidati), 'frasi', len(frasi), flush=True)
    inglese = not nome_mod.startswith(('ViT-B-16-SigLIP2', 'xlm'))
    if inglese:
        tradotte = {w: in_inglese(w) for w in vocab}
        vocab = [w for w in vocab if tradotte[w]]
        candidati = [w for w in candidati if tradotte.get(w)]
        frasi = [w for w in frasi if tradotte.get(w)]
        print('con traduzione:', len(vocab), 'candidati', len(candidati), flush=True)
    def testo(lista):
        if inglese:
            out = []
            with torch.no_grad():
                for b in range(0, len(lista), 128):
                    parte = lista[b:b + 128]
                    righe, quale = [], []
                    for i, w in enumerate(parte):
                        for v in tradotte[w]:
                            righe += [v, f'an illustration of {v}']
                            quale += [i, i]
                    e = norm(m.encode_text(tok(righe)).float().numpy())
                    acc = np.zeros((len(parte), e.shape[1]), dtype=np.float32)
                    np.add.at(acc, quale, e)
                    out.append(norm(acc))
                    if b % 2560 == 0:
                        print('testi', b, '/', len(lista), flush=True)
            return np.concatenate(out)
        out = []
        with torch.no_grad():
            for b in range(0, len(lista), 256):
                parte = lista[b:b + 256]
                e1 = m.encode_text(tok(parte)).float().numpy()
                e2 = m.encode_text(tok([f"un'illustrazione che evoca {w}" for w in parte])).float().numpy()
                out.append(norm(norm(e1) + norm(e2)))
                if b % 2560 == 0:
                    print('testi', b, '/', len(lista), flush=True)
        return np.concatenate(out)
    T = testo(vocab)
    # ---------------------------------------------------------------- riduzione (PCA delle carte)
    mu = C.mean(0)
    Cc = C - mu
    U, S, Vt = np.linalg.svd(Cc, full_matrices=False)
    P = Vt[:a.dim].T                                   # 768 x dim
    spiegata = (S[:a.dim] ** 2).sum() / (S ** 2).sum()
    print(f'varianza spiegata con {a.dim} dimensioni: {spiegata:.3f}', flush=True)
    Cr = Cc @ P
    Tr = T @ P
    # controllo: quanto la classifica ridotta somiglia a quella piena
    prova = np.random.default_rng(0).choice(len(vocab), 300, replace=False)
    full = T[prova] @ Cc.T
    rid = Tr[prova] @ Cr.T
    corr = np.mean([np.corrcoef(full[i], rid[i])[0, 1] for i in range(len(prova))])
    print(f'correlazione punteggi pieni/ridotti: {corr:.3f}', flush=True)
    sc_c = 127.0 / np.abs(Cr).max()
    sc_t = 127.0 / np.abs(Tr).max()
    out = os.path.join(R, 'assets', 'dati')
    os.makedirs(out, exist_ok=True)
    np.round(Cr * sc_c).astype(np.int8).tofile(os.path.join(out, 'carte.bin'))
    np.round(Tr * sc_t).astype(np.int8).tofile(os.path.join(out, 'parole.bin'))
    json.dump(vocab, open(os.path.join(out, 'parole.json'), 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    json.dump({'dim': a.dim, 'scala_carte': float(sc_c), 'scala_parole': float(sc_t), 'modello': nome_mod,
               'n_carte': int(C.shape[0]), 'n_parole': len(vocab)}, open(os.path.join(out, 'info.json'), 'w'))
    # ---------------------------------------------------------------- indizi da Narratore (spazio pieno)
    cand = list(dict.fromkeys(candidati + frasi))
    idx = {w: i for i, w in enumerate(vocab)}
    TC = T[[idx[w] for w in cand]] @ Cc.T               # punteggi indizio x carta
    Z = (TC - TC.mean(1, keepdims=True)) / TC.std(1, keepdims=True)
    rng = np.random.default_rng(1)
    TEMP = 0.55       # «distrazione» dei giocatori, in deviazioni standard
    G = 4             # giocatori che cercano (partita a 5)
    M = 48            # tavoli simulati per indizio
    n_carte = Z.shape[1]
    P_trova = np.zeros_like(Z, dtype=np.float32)
    t0 = time.time()
    for i in range(len(cand)):
        z = Z[i]
        mani = rng.integers(0, n_carte, size=(M, G, 6))
        esche = z[mani].max(-1)                        # M x G: ogni giocatore cala la sua carta migliore
        e = np.exp(esche / TEMP)
        tot = e.sum(1, keepdims=True)                  # M x 1
        altre = tot - e                                # M x G: le esche degli altri (non si vota la propria)
        en = np.exp(z / TEMP)[None, None, :]           # 1 x 1 x carte
        p = en / (en + altre[:, :, None])              # M x G x carte
        P_trova[i] = p.mean((0, 1))
        if i % 1000 == 0:
            print('simulazione', i, '/', len(cand), f'{time.time() - t0:.0f}s', flush=True)
    # punti attesi del Narratore: 3 x P(alcuni ma non tutti), con K ~ Binomiale(G, p)
    EV = 3.0 * (1.0 - (1.0 - P_trova) ** G - P_trova ** G)
    indizi = []
    for c in range(n_carte):
        ordine = np.argsort(-EV[:, c])
        scelti = []
        radici = set()
        for k in ordine:
            w = cand[k]
            r = w[:5]
            if r in radici:
                continue
            radici.add(r)
            scelti.append([w, round(float(EV[k, c]), 3), round(float(P_trova[k, c]), 3)])
            if len(scelti) >= 14:
                break
        indizi.append(scelti)
    json.dump(indizi, open(os.path.join(out, 'indizi.json'), 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    # resoconto per controllare a occhio
    for c in [0, 1, 2, 150, 300, 700]:
        print(c, indizi[c][:6])
    print('fatto', flush=True)

if __name__ == '__main__':
    main()

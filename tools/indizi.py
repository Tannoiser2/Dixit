#!/usr/bin/env python3
"""Sceglie gli indizi da Narratore per ogni carta, a partire dalle impronte già calcolate (tools/impronte.py).

Uso: python3 tools/indizi.py
Legge assets/dati/{info.json, carte.bin, parole.bin, parole.json} e riscrive assets/dati/indizi.json:
per ogni carta [indizio, forza del legame (in deviazioni standard), probabilità che un giocatore la trovi].

Criteri:
- solo parole vere: nomi e aggettivi che esistono nel WordNet italiano, più le frasi di tools/frasi.txt;
- il legame con la carta deve essere forte ma non il più letterale: la carta deve stare fra le poche (circa 2-3%)
  che quella parola richiama di più, ed è meglio se l'indizio richiama anche qualche altra carta (ambiguità);
- la probabilità di essere trovati si stima simulando i tavoli: le esche degli altri giocatori sono la migliore di 6
  carte a caso, e chi vota sceglie con una certa «distrazione» (i giocatori umani non sono precisi come il modello).
"""
import json, os, re
import numpy as np

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
D = os.path.join(R, 'assets', 'dati')
# parole che l'IA non deve mai usare come indizio (offese, volgarità, temi pesanti per un gioco di famiglia)
BANDITE = set('''negro negra negri frocio froci finocchio ricchione culo merda cazzo cazzi figa fica stronzo stronza bastardo
bastarda coglione coglioni puttana puttane troia zoccola mignotta terrone mongoloide ritardato ritardata handicappato
nazista nazisti suicidio stupro droga drogato cocaina eroina pistola cadavere sesso sessuale nudo nuda porco porca
dio cristo madonna demonio satana schiavo schiava sangue morto morta omicidio'''.split())

def main():
    from nltk.corpus import wordnet as wn
    info = json.load(open(os.path.join(D, 'info.json')))
    d = info['dim']
    C = np.fromfile(os.path.join(D, 'carte.bin'), np.int8).reshape(-1, d) / info['scala_carte']
    T = np.fromfile(os.path.join(D, 'parole.bin'), np.int8).reshape(-1, d) / info['scala_parole']
    V = json.load(open(os.path.join(D, 'parole.json'), encoding='utf-8'))
    frasi = set(l.strip() for l in open(os.path.join(R, 'tools', 'frasi.txt'), encoding='utf-8') if l.strip() and not l.startswith('#'))
    evoc = set(l.strip().lower() for l in open(os.path.join(R, 'tools', 'evocative.txt'), encoding='utf-8') if l.strip() and not l.startswith('#'))
    ok, tipo = [], []
    for i, w in enumerate(V):
        if w in BANDITE:
            continue
        if w in frasi:
            ok.append(i); tipo.append(2)
        elif w in evoc:
            ok.append(i); tipo.append(1)
        elif i < 5000 and re.fullmatch(r'[a-zàèéìòù]{4,}', w):
            syn = wn.synsets(w, lang='ita')
            if any(s_.pos() in 'nas' for s_ in syn):
                ok.append(i); tipo.append(0)
    tipo = np.array(tipo)
    print('indizi possibili', len(ok), '(evocativi', int((tipo == 1).sum()), 'frasi', int((tipo == 2).sum()), ')')
    S = T[ok] @ C.T
    Z = (S - S.mean(1, keepdims=True)) / S.std(1, keepdims=True)
    # quanto è «astratta» una parola: le parole concrete (patata, cupola) hanno pochi legami fortissimi,
    # quelle evocative (nostalgia, attesa) legami medi con molte carte
    picco = np.sort(Z, axis=1)[:, -5:].mean(1)
    astr = np.clip((5.2 - picco) / 2.4, 0, 1)
    # probabilità che un giocatore attento trovi la carta (4 che cercano, esche = migliore di 6 carte a caso)
    rng = np.random.default_rng(1)
    TEMP, G, M = 0.6, 4, 48
    n = Z.shape[1]
    P = np.zeros_like(Z, dtype=np.float32)
    for k in range(len(ok)):
        z = Z[k]
        esche = z[rng.integers(0, n, size=(M, G, 6))].max(-1)
        e = np.exp(esche / TEMP)
        altre = e.sum(1, keepdims=True) - e
        en = np.exp(z / TEMP)[None, None, :]
        P[k] = (en / (en + altre[:, :, None])).mean((0, 1))
    EV = 3.0 * (1.0 - (1.0 - P) ** G - P ** G)
    indizi = []
    for c in range(n):
        z = Z[:, c]
        soglia = np.where(tipo == 0, 2.4, 1.9)   # il legame con la carta deve esserci davvero
        buoni = np.where(z >= soglia)[0]
        if len(buoni) < 8:
            buoni = np.argsort(-z)[:24]
        ordine = buoni[np.argsort(-EV[buoni, c])]
        scelti, radici = [], set()
        for k in ordine:
            w = V[ok[k]]
            r = w[:5]
            if r in radici:
                continue
            radici.add(r)
            scelti.append([w, round(float(EV[k, c]), 3), round(float(P[k, c]), 3), round(float(astr[k]), 2), int(tipo[k])])
            if len(scelti) >= 20:
                break
        indizi.append(scelti)
    json.dump(indizi, open(os.path.join(D, 'indizi.json'), 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    for c in [0, 1, 2, 150, 300, 700, 1000, 1300]:
        print(c, [(x[0], x[1], x[3]) for x in indizi[c][:8]])

if __name__ == '__main__':
    main()

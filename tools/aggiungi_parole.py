#!/usr/bin/env python3
"""Aggiunge parole o frasi al vocabolario dell'IA senza ricalcolare tutto.

Uso: python3 tools/aggiungi_parole.py tools/evocative.txt [altri file...]
Ricalcola la stessa base ridotta (PCA delle impronte delle carte, dalla cache di tools/impronte.py), controlla che
coincida con quella già salvata (proiettando di nuovo alcune parole esistenti), poi codifica le parole nuove con
SigLIP 2 e le aggiunge in coda a assets/dati/parole.json e parole.bin.
"""
import json, os, sys
import numpy as np

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
D = os.path.join(R, 'assets', 'dati')

def norm(x):
    return x / np.linalg.norm(x, axis=-1, keepdims=True)

def main():
    import torch, open_clip
    torch.set_num_threads(os.cpu_count() or 2)
    info = json.load(open(os.path.join(D, 'info.json')))
    nome = info['modello']
    m, _, _ = open_clip.create_model_and_transforms(nome, pretrained='webli')
    tok = open_clip.get_tokenizer(nome)
    m.eval()
    C = np.load(os.path.join(R, 'build', f'impronte_cache_{nome}.npz'))['C']
    mu = C.mean(0)
    _, _, Vt = np.linalg.svd(C - mu, full_matrices=False)
    P = Vt[:info['dim']].T
    V = json.load(open(os.path.join(D, 'parole.json'), encoding='utf-8'))
    Tq = np.fromfile(os.path.join(D, 'parole.bin'), np.int8).reshape(-1, info['dim']).astype(np.float32)
    def enc(lista):
        out = []
        with torch.no_grad():
            for b in range(0, len(lista), 128):
                out.append(norm(m.encode_text(tok(lista[b:b + 128])).float().numpy()))
        return np.concatenate(out)
    # controllo della base: le prime parole riproiettate devono coincidere (segno compreso) con quelle salvate
    prova = list(range(0, 2000, 40))
    Tp = enc([V[i] for i in prova]) @ P * info['scala_parole']
    segni = np.sign(np.sum(Tp * Tq[prova], axis=0))
    corr = np.mean([np.corrcoef(Tp[k] * segni, Tq[i])[0, 1] for k, i in enumerate(prova)])
    print('coincidenza con la base salvata:', round(float(corr), 3))
    if corr < 0.95:
        sys.exit('la base non coincide: rifare tutto con tools/impronte.py')
    P = P * segni
    nuove = []
    visti = set(V)
    for f in sys.argv[1:]:
        for riga in open(f, encoding='utf-8'):
            w = riga.strip().lower()
            if w and not w.startswith('#') and w not in visti:
                visti.add(w)
                nuove.append(w)
    print('parole nuove:', len(nuove))
    if not nuove:
        return
    Tn = enc(nuove) @ P
    q = np.clip(np.round(Tn * info['scala_parole']), -127, 127).astype(np.int8)
    with open(os.path.join(D, 'parole.bin'), 'ab') as fh:
        fh.write(q.tobytes())
    V += nuove
    json.dump(V, open(os.path.join(D, 'parole.json'), 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    info['n_parole'] = len(V)
    json.dump(info, open(os.path.join(D, 'info.json'), 'w'))
    print('vocabolario:', len(V))

if __name__ == '__main__':
    main()

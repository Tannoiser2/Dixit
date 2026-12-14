#!/usr/bin/env python3
"""Prepara le sagome «volto bucato»: trova il buco bianco dove va la faccia, lo rende trasparente e ne salva
la posizione. Uso: python3 tools/sagome.py <cartella con 0.png ... 11.png>
Scrive web/img/sagome/<n>.webp (512 px, con trasparenza) e web/img/sagome/buchi.json ([x, y, larghezza, altezza]
del buco, in frazioni dell'immagine)."""
import json, os, sys
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
src = sys.argv[1]
out = os.path.join(R, 'web', 'img', 'sagome')
os.makedirs(out, exist_ok=True)
buchi = []
for n in range(int(sys.argv[2]) if len(sys.argv) > 2 else 12):
    im = Image.open(os.path.join(src, f'{n}.png')).convert('RGB')
    w, h = im.size
    s = min(w, h)
    im = im.crop(((w - s) // 2, (h - s) // 2, (w + s) // 2, (h + s) // 2)).resize((512, 512), Image.LANCZOS)
    a = np.asarray(im).astype(int)
    bianco = (a.min(2) > 228) & ((a.max(2) - a.min(2)) < 22)
    bianco = ndimage.binary_opening(bianco, iterations=2)
    lab, k = ndimage.label(bianco)
    migliore, area = 0, 0
    for i in range(1, k + 1):
        ys, xs = np.where(lab == i)
        if ys.min() == 0 or xs.min() == 0 or ys.max() == 511 or xs.max() == 511:
            continue   # tocca il bordo: non è il buco
        if len(ys) > area:
            migliore, area = i, len(ys)
    if not migliore:
        print(n, 'NESSUN BUCO'); buchi.append(None); continue
    m = ndimage.binary_fill_holes(lab == migliore)
    # se il bianco continua nel collo o nella camicia, si tiene solo l'ovale del viso: si scende riga per riga
    # finché la larghezza, dopo il massimo, non cala sotto il 55% e poi torna a crescere
    righe = m.sum(1)
    ys_ = np.where(righe > 0)[0]
    mx, ymx = 0, ys_[0]
    taglio = ys_[-1] + 1
    for y in ys_:
        if righe[y] > mx:
            mx, ymx = righe[y], y
        elif righe[y] < 0.55 * mx and y > ymx:
            # punto più stretto (il collo): da qui in giù non è più viso
            taglio = y
            break
    m[taglio:] = False
    # il buco disegnato non sempre ha la forma di un volto (a volte è un ovale orizzontale): si ritaglia un ovale
    # verticale (larghezza = 0,76 dell'altezza), con la fronte all'altezza del buco disegnato, e il bianco che
    # resta fuori dall'ovale si ridipinge con i colori intorno (inpainting)
    import cv2
    ys, xs = np.where(m)
    bx, by, bw, bh = xs.min(), ys.min(), xs.max() - xs.min() + 1, ys.max() - ys.min() + 1
    H = min(max(bh, bw * 1.15), 0.44 * 512)
    W = min(H * 0.76, bw * 1.05)
    H = max(H, W / 0.8)
    cx = bx + bw / 2
    cy = by + H / 2 - min(bh, H) * 0.06
    yy, xx = np.mgrid[0:512, 0:512]
    ovale = ((xx - cx) / (W / 2)) ** 2 + ((yy - cy) / (H / 2)) ** 2 <= 1.0
    # il bianco del buco più l'alone chiaro intorno, allargati: tutto ciò che resta fuori dall'ovale si ridipinge
    chiaro = (a.min(2) > 195) & ((a.max(2) - a.min(2)) < 40)
    largo = ndimage.binary_dilation(m, iterations=10) & chiaro
    largo = ndimage.binary_dilation(largo | m, iterations=5)
    ovale_dentro = ndimage.binary_erosion(ovale, iterations=2)
    da_ridipingere = largo | ovale   # anche dentro l ovale, così il bianco non fa da sorgente (poi è trasparente)
    arr = np.asarray(im).copy()
    if da_ridipingere.any():
        arr = cv2.inpaint(arr, da_ridipingere.astype(np.uint8) * 255, 15, cv2.INPAINT_TELEA)
    im = Image.fromarray(arr)
    alfa = Image.fromarray(np.where(ovale, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.0))
    rgba = im.copy(); rgba.putalpha(alfa)
    rgba.save(os.path.join(out, f'{n}.webp'), quality=88)
    b = [round((cx - W / 2) / 512, 4), round((cy - H / 2) / 512, 4), round(W / 512, 4), round(H / 512, 4)]
    buchi.append(b)
    print(n, 'ovale', b)
json.dump(buchi, open(os.path.join(out, 'buchi.json'), 'w'))

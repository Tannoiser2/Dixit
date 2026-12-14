#!/usr/bin/env python3
"""Prova completa nel browser: tavolo (Godot web) + due telefoni nella stessa finestra del browser
(rete di prova "locale", senza Firebase). Uso: python3 tests/browser.py [secondi]
Serve build/web (tools/costruisci_web.sh). Salva le schermate in build/foto/."""
import os, sys, time, threading, http.server, functools
from playwright.sync_api import sync_playwright

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FOTO = os.path.join(R, 'build', 'foto')
os.makedirs(FOTO, exist_ok=True)
DURATA = int(sys.argv[1]) if len(sys.argv) > 1 else 120
PORTA = 8791

class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(('127.0.0.1', PORTA), functools.partial(H, directory=os.path.join(R, 'build', 'web')))
threading.Thread(target=srv.serve_forever, daemon=True).start()
B = f'http://127.0.0.1:{PORTA}/'
errori = []

with sync_playwright() as pw:
    br = pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--autoplay-policy=no-user-gesture-required'])
    ctx = br.new_context(viewport={'width': 1920, 'height': 1080})
    tv = ctx.new_page()
    tv.on('console', lambda m: errori.append('TV ' + m.text) if m.type == 'error' else None)
    tv.on('pageerror', lambda e: errori.append('TV ' + str(e)))
    tv.goto(B + 'index.html?rete=locale&auto')
    tv.wait_for_timeout(15000)
    codice = tv.evaluate('window.FR && window.FR.codice()')
    print('codice', codice, flush=True)
    tel = []
    for nome in ['Anna', 'Bruno']:
        tv.evaluate("localStorage.removeItem('dixit_nome')")
        p = ctx.new_page()
        p.set_viewport_size({'width': 390, 'height': 844})
        p.on('pageerror', lambda e, n=nome: errori.append(n + ' ' + str(e)))
        p.goto(B + f'telefono.html?rete=locale&s={codice}')
        p.set_input_files('#scatto', os.path.join(FOTO, 'menu.png'))
        p.wait_for_timeout(800)
        p.locator('[data-sag="%d"]' % (5 if nome == 'Anna' else 10)).click()
        p.wait_for_timeout(500)
        p.screenshot(path=os.path.join(FOTO, f'b_ingresso_{nome}.png'), full_page=True)
        p.fill('#nome', nome)
        p.click('#entra')
        p.wait_for_timeout(5000)
        tel.append(p)
    tv.wait_for_timeout(3000)
    tv.screenshot(path=os.path.join(FOTO, 'b_menu.png'))
    tv.mouse.click(1670, 812)   # Inizia
    fine = time.time() + DURATA
    n = 0
    while time.time() < fine:
        for k, p in enumerate(tel):
            try:
                if p.locator('#indizio').count():
                    p.locator('[data-a^="m"]').first.click()
                    p.fill('#indizio', 'Un sogno lontano' if k == 0 else 'paura del buio')
                    p.locator('#ok').click()
                    p.screenshot(path=os.path.join(FOTO, f'b_tel{k}_narratore.png'))
                elif p.locator('[data-a^="m"]').count() and p.locator('#ok').count():
                    p.locator('[data-a^="m"]').nth(1).click()
                    p.screenshot(path=os.path.join(FOTO, f'b_tel{k}_carte.png'))
                    p.locator('#ok').click()
                elif p.locator('[data-a^="v"]').count() and p.locator('#ok').count():
                    p.locator('[data-a^="v"]').first.click()
                    p.screenshot(path=os.path.join(FOTO, f'b_tel{k}_voto.png'))
                    p.locator('#ok').click()
                elif p.locator('#avanti').count() and k == 0:
                    p.screenshot(path=os.path.join(FOTO, f'b_tel{k}_esito.png'))
                    p.wait_for_timeout(3000)
                    if p.locator('#avanti').count():
                        p.locator('#avanti').click()
            except Exception as e:
                errori.append(f'tel{k}: {e}')
        tv.wait_for_timeout(1500)
        n += 1
        if n % 8 == 0:
            tv.screenshot(path=os.path.join(FOTO, f'b_tv_{n // 8}.png'))
    tv.screenshot(path=os.path.join(FOTO, 'b_tv_fine.png'))
    tel[1].locator('[data-s="tavolo"]').click()
    tel[1].screenshot(path=os.path.join(FOTO, 'b_tel1_tavolo.png'), full_page=True)
    br.close()
print('errori:', len(errori))
for e in errori[:20]:
    print(' ', e)

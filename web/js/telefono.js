// Il telefono del giocatore di Dixit: si entra con il QR code (o con il codice di 4 lettere),
// si vede la propria mano, si scrive l'indizio quando si è il Narratore, si sceglie la carta e si vota.
// Chi gioca da lontano ha anche la scheda «Tavolo» con le carte scoperte, i punteggi e il diario.
import { creaRete, RADICE } from './rete.js';
import { suona, sbloccaAudio } from './suoni.js';
import { fileCarta, COLORI } from './regole.js';

const q = new URLSearchParams(location.search);
const app = document.getElementById('app');
const zoomEl = document.getElementById('zoom');
const MAX = 8;

let rete = null;
let codice = (q.get('s') || '').toUpperCase();
let nome = carica('dixit_nome');
let foto = carica('dixit_foto');
let sag = Number(carica('dixit_sagoma') || -1);
let buchi = [];
const NOMI_SAGOME = ['Cavaliere', 'Astronauta', 'Mago', 'Pirata', 'Regina', 'Aviatrice', 'Sirena', 'Domatrice', 'Coniglio', 'Gufo', 'Volpe', 'Gatto'];
fetch('img/sagome/buchi.json').then((r) => r.json()).then((b) => { buchi = b || []; if (posto < 0) disegnaIngresso(); }).catch(() => {});

// la faccia del giocatore: il selfie da solo o dentro la sagoma scelta (foto nel buco, sagoma sopra)
function volto(px, s = sag) {
  if (s >= 0 && buchi[s]) {
    const [x, y, w, h] = buchi[s];
    const lato = Math.max(w, h) * 1.08;
    const cx = x + w / 2, cy = y + h / 2;
    const f = foto ? `<img src="${foto}" alt="" style="position:absolute;left:${(cx - lato / 2) * 100}%;top:${(cy - lato / 2) * 100}%;width:${lato * 100}%;height:${lato * 100}%;object-fit:cover">` : `<span style="position:absolute;left:${x * 100}%;top:${y * 100}%;width:${w * 100}%;height:${h * 100}%;background:#f8f0dc"></span>`;
    return `<span class="volto" style="width:${px}px;height:${px}px">${f}<img src="img/sagome/${s}.webp" alt="" style="position:absolute;inset:0;width:100%;height:100%"></span>`;
  }
  return foto ? `<span class="volto tondo" style="width:${px}px;height:${px}px"><img src="${foto}" alt="" style="width:100%;height:100%;object-fit:cover"></span>` : '';
}
let posto = -1;
let stato = null;
let scheda = 'io';
let errore = '';
let stacca = [];
let occupato = false;
let sel = [];
let indizio = '';
let selFase = '';
let ultimoErr = 0;
let ultimoSug = 0;
let inviato = '';

function carica(k) { try { return localStorage.getItem(k) || ''; } catch (e) { return ''; } }
function salva(k, v) { try { localStorage.setItem(k, v); } catch (e) { /* ok */ } }
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const col = (g) => COLORI[(g?.colore ?? 0) % 8];
const coniglio = (c) => `<span class="coniglio" style="background:${c}"></span>`;

// ---------------------------------------------------------------- ingresso
// scelta del costume: griglia di sagome
function grigliaSagome() {
  return `<div class="sagome">
      <button class="sag ${sag < 0 ? 'su' : ''}" data-sag="-1"><span>Nessuno</span></button>
      ${NOMI_SAGOME.map((n, k) => `<button class="sag ${sag === k ? 'su' : ''}" data-sag="${k}"><img src="img/sagome/${k}.webp" alt=""><span>${n}</span></button>`).join('')}
    </div>`;
}
function aggiornaAspetto() {
  if (posto < 0 || !rete) return;
  rete.set(`${RADICE}/${codice}/seats/${posto}/sag`, sag >= 0 ? sag : null).catch(() => {});
}

function disegnaIngresso() {
  app.innerHTML = `
  <div class="logo">Dixit</div>
  <div class="motto">Un'immagine vale più di mille parole</div>
  <div class="foglio">
    <label class="selfie ${sag >= 0 ? 'con-sagoma' : ''}" id="selfie">
      ${foto || sag >= 0 ? volto(150) : '<span>Fatti un<br>selfie</span>'}
      <input type="file" accept="image/*" capture="user" id="scatto" hidden>
    </label>
    <div class="piccolo" style="text-align:center">${foto ? 'Tocca la foto per rifarla' : 'La tua faccia comparirà sul tavolo (facoltativo)'}</div>
    <div class="piccolo" style="text-align:center;margin-top:8px">Vuoi un costume? La tua faccia andrà al posto del volto:</div>
    ${grigliaSagome()}
    <input id="nome" class="campo" maxlength="14" placeholder="Il tuo nome" value="${esc(nome)}" autocomplete="off">
    <input id="codice" class="campo codice" maxlength="4" placeholder="CODICE" value="${esc(codice)}" autocomplete="off" autocapitalize="characters">
    <button id="entra" class="bottone verde">Entra al tavolo</button>
    <div class="errore">${esc(errore)}</div>
    <div class="piccolo">Il codice di 4 lettere è sul tabellone (la TV), sotto il QR code.</div>
  </div>`;
  document.getElementById('scatto').addEventListener('change', (e) => scatta(e.target.files[0], disegnaIngresso));
  app.querySelectorAll('[data-sag]').forEach((b) => { b.onclick = () => { sag = Number(b.dataset.sag); salva('dixit_sagoma', String(sag)); disegnaIngresso(); }; });
  document.getElementById('nome').addEventListener('input', (e) => { nome = e.target.value; });
  document.getElementById('codice').addEventListener('input', (e) => { codice = e.target.value.toUpperCase(); });
  document.getElementById('entra').addEventListener('click', () => entra());
}

// il selfie: ritagliato quadrato e rimpicciolito (160 pixel, JPEG) per stare nella stanza
async function scatta(file, poi) {
  if (!file) return;
  try {
    const url = URL.createObjectURL(file);
    const im = new Image();
    await new Promise((ok, ko) => { im.onload = ok; im.onerror = ko; im.src = url; });
    const lato = Math.min(im.naturalWidth, im.naturalHeight);
    const c = document.createElement('canvas');
    c.width = c.height = 160;
    c.getContext('2d').drawImage(im, (im.naturalWidth - lato) / 2, (im.naturalHeight - lato) / 2, lato, lato, 0, 0, 160, 160);
    foto = c.toDataURL('image/jpeg', 0.75);
    URL.revokeObjectURL(url);
    salva('dixit_foto', foto);
    if (posto >= 0 && rete) rete.set(`${RADICE}/${codice}/seats/${posto}/foto`, foto).catch(() => {});
  } catch (e) { errore = 'Non riesco a leggere la foto.'; }
  poi();
}

async function entra() {
  if (occupato) return;
  sbloccaAudio();
  nome = (nome || '').trim().slice(0, 14);
  codice = (codice || '').trim().toUpperCase();
  if (!nome) { errore = 'Scrivi il tuo nome.'; return disegnaIngresso(); }
  if (codice.length !== 4) { errore = 'Scrivi il codice di 4 lettere che vedi sul tabellone.'; return disegnaIngresso(); }
  occupato = true;
  errore = '';
  salva('dixit_nome', nome);
  try {
    if (!rete) { rete = creaRete(); await rete.init(); }
    const host = await rete.get(`${RADICE}/${codice}/host`);
    if (!host) throw new Error('Stanza non trovata: controlla il codice.');
    const seats = (await rete.get(`${RADICE}/${codice}/seats`)) || {};
    let mio = -1;
    for (const [k, v] of Object.entries(seats)) if (v && v.uid === rete.uid) mio = Number(k);
    const dati = { uid: rete.uid, name: nome };
    if (foto) dati.foto = foto;
    if (sag >= 0) dati.sag = sag;
    if (mio >= 0) await rete.set(`${RADICE}/${codice}/seats/${mio}`, dati);
    else {
      for (let i = 0; i < MAX && mio < 0; i++) {
        if (seats[i]) continue;
        try { await rete.set(`${RADICE}/${codice}/seats/${i}`, dati); mio = i; } catch (e) { /* posto appena preso */ }
      }
      if (mio < 0) throw new Error('Il tavolo è pieno.');
    }
    posto = mio;
    salva('dixit_stanza', codice);
    try { const u = new URL(location.href); u.searchParams.set('s', codice); history.replaceState(null, '', u); } catch (e) { /* ok */ }
    ascolta();
    schermoAcceso();
  } catch (e) {
    errore = String(e?.message || e);
    occupato = false;
    disegnaIngresso();
    return;
  }
  occupato = false;
  disegna();
}

function ascolta() {
  for (const f of stacca) { try { f(); } catch (e) { /* ok */ } }
  stacca = [];
  let visto = false;
  stacca.push(rete.on(`${RADICE}/${codice}/seats`, (v) => {
    const posti = v || {};
    if (posti[posto]?.uid === rete.uid) visto = true;
    else if (visto) { esci(v ? 'Sei stato tolto dal tavolo.' : 'La stanza è stata chiusa.'); }
  }));
  stacca.push(rete.on(`${RADICE}/${codice}/game`, (v) => {
    let s = null;
    try { s = typeof v === 'string' ? JSON.parse(v) : v; } catch (e) { s = null; }
    const prima = stato;
    stato = s;
    avvisi(prima, s);
    disegna();
  }));
}

function esci(msg) {
  for (const f of stacca) { try { f(); } catch (e) { /* ok */ } }
  stacca = [];
  posto = -1;
  stato = null;
  errore = msg || '';
  disegnaIngresso();
}

async function lascia() {
  const c = codice, i = posto;
  salva('dixit_stanza', '');
  esci('');
  try { if (i >= 0) await rete.remove(`${RADICE}/${c}/seats/${i}`); } catch (e) { /* ok */ }
}

async function schermoAcceso() {
  try { if ('wakeLock' in navigator) await navigator.wakeLock.request('screen'); } catch (e) { /* ok */ }
}
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible' && posto >= 0) schermoAcceso(); });

// ---------------------------------------------------------------- partita
function io() { return stato?.gioc ? stato.gioc.findIndex((x) => x.s === posto) : -1; }

function devoAgire(s, me) {
  if (!s || me < 0) return false;
  if (s.fase === 'narratore') return s.narr === me;
  if (s.fase === 'carte') return s.narr !== me && !s.giocato.includes(String(me));
  if (s.fase === 'voto') return s.narr !== me && !s.votato.includes(String(me));
  return false;
}

function avvisi(prima, s) {
  if (!s) return;
  const me = io();
  const chiave = `${s.fase}:${s.turno}`;
  if (chiave !== selFase) { sel = []; selFase = chiave; inviato = ''; }
  if (devoAgire(s, me) && !devoAgire(prima, me)) { suona('tocca'); try { navigator.vibrate?.(200); } catch (e) { /* ok */ } }
  if (s.err && s.err.p === me && s.err.n !== ultimoErr) { ultimoErr = s.err.n; errore = s.err.msg; inviato = ''; }
  if (s.sug && s.sug.p === me && s.sug.n !== ultimoSug && s.fase === 'narratore') { ultimoSug = s.sug.n; sel = [s.sug.c]; indizio = s.sug.t; }
}

function invia(k, v) {
  if (!rete || posto < 0) return;
  inviato = `${stato?.fase}:${stato?.turno}`;
  errore = '';
  rete.push(`${RADICE}/${codice}/acts`, { s: posto, k, v: JSON.stringify(v || {}) }).catch((e) => { errore = 'Non riesco a mandare la scelta: ' + e.message; inviato = ''; disegna(); });
  suona('click');
  disegna();
}

function carta(id, { cls = '', num = 0, etichetta = '', azione = '', voti = [] } = {}) {
  return `<div class="carta ${cls}" ${azione ? `data-a="${azione}"` : ''}>
    <img src="${fileCarta(id)}" alt="" loading="lazy">
    ${num ? `<div class="num">${num}</div>` : ''}
    <div class="lente" data-z="${id}"></div>
    ${voti.length ? `<div class="voti">${voti.map((c) => `<span style="background:${c}"></span>`).join('')}</div>` : ''}
    ${etichetta ? `<div class="etichetta">${esc(etichetta)}</div>` : ''}
  </div>`;
}

function disegna() {
  if (posto < 0) return disegnaIngresso();
  const s = stato;
  const me = io();
  // non ridisegnare mentre si scrive l'indizio (si perderebbe la tastiera)
  const attivo = document.activeElement;
  if (attivo && attivo.id === 'indizio' && s?.fase === 'narratore' && s.narr === me) return;
  let h = '';
  if (!s || s.fase === 'attesa' || me < 0) {
    h += `<div class="logo" style="font-size:60px">Dixit</div>`;
    h += `<div class="foglio"><div class="attesa">Ciao <b>${esc(nome)}</b>, sei al tavolo <b>${esc(codice)}</b>.<br>Aspetta che la partita cominci sul tabellone.</div>`;
    if (s?.posti?.length) h += `<div class="piccolo">Al tavolo con i telefoni: ${s.posti.map(esc).join(', ')}</div>`;
    h += `<div class="piccolo" style="text-align:center;margin-top:12px">Intanto puoi cambiare il tuo aspetto: tocca la foto per rifarla, oppure scegli un costume.</div>
      <label class="selfie ${sag >= 0 ? 'con-sagoma' : ''}" id="selfie">${foto || sag >= 0 ? volto(150) : '<span>Fatti un<br>selfie</span>'}<input type="file" accept="image/*" capture="user" id="scatto" hidden></label>
      ${grigliaSagome()}`;
    h += `<button class="bottone grigio" id="lascia">Lascia il tavolo</button></div>`;
    app.innerHTML = h;
    document.getElementById('lascia').onclick = lascia;
    document.getElementById('scatto').addEventListener('change', (e) => scatta(e.target.files[0], disegna));
    app.querySelectorAll('[data-sag]').forEach((b) => { b.onclick = () => { sag = Number(b.dataset.sag); salva('dixit_sagoma', String(sag)); aggiornaAspetto(); disegna(); }; });
    return;
  }
  const g = s.gioc[me];
  h += `<div class="testa">${coniglio(col(g))}<label class="mini-selfie">${foto || sag >= 0 ? volto(42) : '<span>foto</span>'}<input type="file" accept="image/*" capture="user" id="scatto2" hidden></label><span class="nome">${esc(g.nome)}</span><span class="punti">${g.punti}</span></div>`;
  h += `<div class="schede"><button data-s="io" class="${scheda === 'io' ? 'su' : ''}">Carte</button><button data-s="tavolo" class="${scheda === 'tavolo' ? 'su' : ''}">Tavolo</button><button data-s="regole" class="${scheda === 'regole' ? 'su' : ''}">Aiuto</button></div>`;
  const narr = s.gioc[s.narr];
  if (s.fase !== 'fine') {
    h += `<div class="fumetto"><div class="chi">Turno ${s.turno} - Narratore: ${esc(narr.nome)}${s.narr === me ? ' (tu)' : ''}</div>`;
    h += s.indizio ? `<div class="indizio">«${esc(s.indizio)}»</div>` : `<div class="indizio" style="opacity:.6;font-size:22px">sta pensando all'indizio...</div>`;
    h += '</div>';
  }
  if (scheda === 'tavolo') h += vistaTavolo(s, me);
  else if (scheda === 'regole') h += vistaAiuto(s, me);
  else h += vistaIo(s, me);
  h += `<div class="errore">${esc(errore)}</div>`;
  app.innerHTML = h;
  collega(s, me);
}

function vistaIo(s, me) {
  const g = s.gioc[me];
  const mano = g.mano || [];
  const giaInviato = inviato === `${s.fase}:${s.turno}`;
  let h = '';
  if (s.fase === 'narratore' && s.narr === me) {
    h += `<div class="istruzione">Sei il Narratore! Tocca una carta e scrivi l'indizio.</div>`;
    h += `<div class="carte">${mano.map((c) => carta(c, { cls: sel.includes(c) ? 'scelta' : '', azione: `m${c}` })).join('')}</div>`;
    h += `<textarea id="indizio" class="campo" maxlength="80" placeholder="L'indizio: una parola, una frase, un titolo...">${esc(indizio)}</textarea>`;
    h += `<button class="bottone verde" id="ok" ${sel.length === 1 && indizio.trim() && !giaInviato ? '' : 'disabled'}>Racconta</button>`;
    h += `<button class="bottone blu" id="sug" style="font-size:18px">Suggerimento dell'IA</button>`;
    h += `<div class="consiglio">Né troppo facile né troppo difficile: se trovano la tua carta tutti o nessuno, resti a zero. Evoca un'emozione, un ricordo, un film, un proverbio.</div>`;
  } else if (s.fase === 'carte' && s.narr !== me && !s.giocato.includes(String(me)) && !giaInviato) {
    const n = s.cp;
    h += `<div class="istruzione">Scegli ${n === 1 ? 'la carta' : 'le due carte'} che sta${n === 1 ? '' : 'nno'} meglio con l'indizio.</div>`;
    h += `<div class="carte">${mano.map((c) => carta(c, { cls: sel.includes(c) ? 'scelta' : '', azione: `m${c}` })).join('')}</div>`;
    h += `<button class="bottone verde" id="ok" ${sel.length === n ? '' : 'disabled'}>${n === 1 ? 'Gioca la carta' : 'Gioca le carte'}</button>`;
    h += `<div class="consiglio">La tua carta è un'esca: ogni giocatore che la vota pensando che sia del Narratore ti dà 1 punto.</div>`;
  } else if (s.fase === 'voto' && s.narr !== me && !s.votato.includes(String(me)) && !giaInviato) {
    h += `<div class="istruzione">Quale carta è del Narratore? ${s.vm === 2 ? 'Puoi toccarne anche due.' : 'Tocca la carta e vota.'}</div>`;
    h += `<div class="carte">${s.tavolo.map((t, k) => {
      const mia = t.mia === me;
      return carta(t.c, { cls: (mia ? 'mia' : '') + (sel.includes(k) ? ' scelta' : ''), num: k + 1, etichetta: mia ? 'la tua carta' : '', azione: mia ? '' : `v${k}` });
    }).join('')}</div>`;
    h += `<button class="bottone verde" id="ok" ${sel.length >= 1 ? '' : 'disabled'}>Vota ${sel.map((k) => k + 1).join(' e ')}</button>`;
    if (s.vm === 2) h += `<div class="consiglio">Con un solo voto, se indovini, prendi un punto in più. Il secondo voto conviene solo se sei davvero indeciso.</div>`;
  } else if (s.fase === 'esito' || s.fase === 'fine') {
    h += vistaEsito(s, me);
  } else {
    // in attesa degli altri
    let cosa = '';
    if (s.fase === 'narratore') cosa = `${esc(s.gioc[s.narr].nome)} sta scegliendo la carta e l'indizio.`;
    else if (s.fase === 'carte') cosa = s.narr === me ? 'Gli altri scelgono le loro esche...' : 'Fatto! Aspetta gli altri giocatori.';
    else if (s.fase === 'voto') cosa = s.narr === me ? 'Gli altri votano: incrocia le dita!' : 'Voto mandato! Aspetta gli altri.';
    h += `<div class="attesa">${cosa}</div>`;
    const manca = s.gioc.filter((x, i) => (s.fase === 'carte' ? !s.giocato.includes(String(i)) : s.fase === 'voto' ? (!s.votato.includes(String(i)) && i !== s.narr) : i === s.narr)).map((x) => x.nome);
    if (manca.length) h += `<div class="piccolo" style="text-align:center">Mancano: ${manca.map(esc).join(', ')}</div>`;
    if (mano.length) h += `<div class="istruzione" style="font-size:16px;opacity:.8">Le tue carte</div><div class="carte tre">${mano.map((c) => carta(c)).join('')}</div>`;
  }
  if (devoAgire(s, me)) h += `<button class="bottone grigio" id="ia" style="font-size:18px">Fai decidere l'IA</button>`;
  return h;
}

function vistaEsito(s, me) {
  let h = '';
  const e = s.esito || {};
  if (s.fase === 'fine') {
    const ord = s.gioc.map((g, i) => i).sort((a, b) => s.gioc[b].punti - s.gioc[a].punti);
    const mx = s.gioc[ord[0]].punti;
    h += `<div class="esito"><div class="grande">${s.gioc[me].punti === mx ? 'Hai vinto!' : 'Fine'}</div>`;
    h += ord.map((i, k) => `<div>${k + 1}. <b>${esc(s.gioc[i].nome)}</b>: ${s.gioc[i].punti} punti</div>`).join('');
    h += '</div>';
    return h;
  }
  const pt = e.punti ? e.punti[me] : 0;
  let frase = '';
  if (s.narr === me) {
    frase = e.caso === 'tutti' ? "Ti hanno trovato tutti: indizio troppo facile." : e.caso === 'nessuno' ? 'Non ti ha trovato nessuno: indizio troppo difficile.' : `Ti hanno trovato in ${e.trovato.length}: perfetto!`;
  } else {
    const miei = s.voti[String(me)] || [];
    const trov = miei.includes(e.cn);
    frase = trov ? 'Hai trovato la carta del Narratore!' : 'Non hai trovato la carta del Narratore.';
    if (e.bonus && e.bonus[me]) frase += ` La tua esca ha ingannato ${e.bonus[me]} giocator${e.bonus[me] === 1 ? 'e' : 'i'}.`;
  }
  h += `<div class="esito"><div class="grande">+${pt}</div><div>${frase}</div></div>`;
  h += `<div class="carte">${s.tavolo.map((t, k) => {
    const voti = Object.entries(s.voti).filter(([, v]) => v.includes(k)).map(([i]) => col(s.gioc[Number(i)]));
    return carta(t.c, { cls: k === e.cn ? 'narr' : '', num: k + 1, etichetta: (k === e.cn ? 'Narratore: ' : '') + s.gioc[t.di].nome, voti });
  }).join('')}</div>`;
  h += `<button class="bottone rosso" id="avanti">Prossimo turno</button>`;
  return h;
}

function vistaTavolo(s, me) {
  let h = '';
  if (s.tavolo?.length) {
    const svelato = s.fase === 'esito' || s.fase === 'fine';
    h += `<div class="carte tre">${s.tavolo.map((t, k) => carta(t.c, { cls: svelato && k === s.esito.cn ? 'narr' : '', num: k + 1, etichetta: svelato ? s.gioc[t.di].nome : '' })).join('')}</div>`;
  } else if (s.fase === 'carte') {
    h += `<div class="attesa">Carte calate: ${s.giocato.length} di ${s.gioc.length}</div>`;
  }
  h += '<div class="lista" style="margin-top:12px">';
  s.gioc.forEach((g, i) => {
    let st = g.tipo === 'ia' ? 'IA' : '';
    if (s.fase === 'carte' && i !== s.narr) st = s.giocato.includes(String(i)) ? 'ha scelto' : 'sceglie...';
    if (s.fase === 'voto' && i !== s.narr) st = s.votato.includes(String(i)) ? 'ha votato' : 'vota...';
    if (i === s.narr) st = 'Narratore';
    if (s.fase === 'esito') st = `+${s.esito.punti[i]}`;
    const vis = g.tipo === 'ia' ? `<img class="ritr" src="img/ritratti/${(g.pers || 0) % 8}.webp" alt="">` : (i === me && (foto || sag >= 0) ? volto(36) : '');
    h += `<div class="riga ${i === s.narr ? 'narr' : ''}">${coniglio(col(g))}${vis}<span class="n">${esc(g.nome)}${i === me ? ' (tu)' : ''}</span><span class="s">${st}</span><span class="p">${g.punti}</span></div>`;
  });
  h += '</div>';
  h += '<div class="lista diario">';
  const righe = (s.diario || []).slice(-14);
  let t = -1; let pari = false;
  for (const d of righe) { if (d.t !== t) { t = d.t; pari = !pari; } h += `<div class="${pari ? 'pari' : ''}">${d.x.startsWith('Turno') ? '' : `<b>Turno ${d.t}</b> `}${esc(d.x)}</div>`; }
  h += '</div>';
  h += `<button class="bottone grigio" id="lascia">Lascia il tavolo</button>`;
  return h;
}

function vistaAiuto(s) {
  return `<div class="foglio">
  <p><b>Il Narratore</b> sceglie una sua carta e scrive un indizio: una parola, una frase, un titolo, un proverbio.</p>
  <p><b>Gli altri</b> scelgono dalla propria mano la carta che sta meglio con l'indizio${s.cp === 2 ? ' (due carte a testa, in tre giocatori)' : ''}. Le carte si mescolano e si scoprono numerate.</p>
  <p><b>Il voto</b>: trova la carta del Narratore (mai la tua).${s.vm === 2 ? ' Puoi dare un secondo voto facoltativo.' : ''}</p>
  <p><b>Punti</b>: se la trovano tutti o nessuno, il Narratore 0 e gli altri 2. Altrimenti 3 al Narratore e 3 a chi l'ha trovata. In più +1 per ogni voto ricevuto dalla tua carta${s.vm === 2 ? ' (massimo 3), e +1 a chi indovina con un voto solo' : ''}.</p>
  <p>Vince chi arriva per primo a ${s.trag || 30} punti.</p></div>`;
}

function collega(s, me) {
  document.getElementById('scatto2')?.addEventListener('change', (e) => scatta(e.target.files[0], disegna));
  app.querySelectorAll('[data-s]').forEach((b) => { b.onclick = () => { scheda = b.dataset.s; disegna(); }; });
  app.querySelectorAll('[data-z]').forEach((b) => {
    b.onclick = (ev) => { ev.stopPropagation(); zoomEl.innerHTML = `<img src="${fileCarta(Number(b.dataset.z))}" alt="">`; zoomEl.hidden = false; };
  });
  app.querySelectorAll('[data-a]').forEach((b) => {
    b.onclick = () => {
      const a = b.dataset.a;
      const v = Number(a.slice(1));
      if (a[0] === 'm') {
        const n = s.fase === 'narratore' ? 1 : s.cp;
        if (sel.includes(v)) sel = sel.filter((x) => x !== v);
        else { sel.push(v); if (sel.length > n) sel.shift(); }
      } else if (a[0] === 'v') {
        if (sel.includes(v)) sel = sel.filter((x) => x !== v);
        else { sel.push(v); if (sel.length > s.vm) sel.shift(); }
      }
      suona('click');
      disegna();
    };
  });
  const ind = document.getElementById('indizio');
  if (ind) {
    ind.oninput = () => { indizio = ind.value; const ok = document.getElementById('ok'); if (ok) ok.disabled = !(sel.length === 1 && indizio.trim()); };
    ind.onblur = () => setTimeout(disegna, 50);
  }
  const ok = document.getElementById('ok');
  if (ok) {
    ok.onclick = () => {
      if (s.fase === 'narratore') { invia('nar', { c: sel[0], t: indizio.trim() }); indizio = ''; }
      else if (s.fase === 'carte') invia('gio', { c: sel });
      else if (s.fase === 'voto') invia('vot', { v: sel });
    };
  }
  const sg = document.getElementById('sug');
  if (sg) sg.onclick = () => { if (!rete) return; rete.push(`${RADICE}/${codice}/acts`, { s: posto, k: 'sug', v: '{}' }); suona('click'); };
  const ia = document.getElementById('ia');
  if (ia) ia.onclick = () => invia('ia', {});
  const av = document.getElementById('avanti');
  if (av) av.onclick = () => invia('avanti', {});
  const l = document.getElementById('lascia');
  if (l) l.onclick = lascia;
}

zoomEl.addEventListener('click', () => { zoomEl.hidden = true; });

// rientro automatico dopo una ricarica della pagina
if (codice && nome && carica('dixit_stanza') === codice) entra(); else disegnaIngresso();

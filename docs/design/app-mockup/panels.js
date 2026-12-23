/* Bastide app mockup — panel renderers. All figures are invented (persona of docs/design, May 2026). */
const I = (n, c = '') => `<i data-lucide="${n}" class="${c}"></i>`;
let MARK = '';
const CATS = { Logement: ['c1', 'house'], Alimentation: ['c2', 'soup'], Transport: ['c3', 'car'], Abonnements: ['c4', 'refresh-cw'], Loisirs: ['c5', 'star'], Santé: ['c6', 'cross'], Autres: ['c0', 'coins'], Revenus: ['pos', 'arrow-up'] };
const cat = (n, sub) => n ? `<span class="cat"><span class="dot" style="--c:var(--${CATS[n][0]})"></span>${n}${sub ? ` <span class="t3">› ${sub}</span>` : ''}</span>` : `<span class="cat none">Non catégorisé</span>`;
/* a subcategory draws its own glyph (the catalog's, backend/app/core/seed.py) in its main category's hue */
const SUBG = { Loyer: 'key-round', 'Loyer / Prêt': 'key-round', Charges: 'zap', Assurance: 'umbrella', 'Assurance habitation': 'umbrella', Courses: 'shopping-cart', 'Transports en commun': 'bus', Salaire: 'briefcase', Électronique: 'monitor-smartphone', Restaurants: 'utensils-crossed' };
const catG = (n, sub, full = true) => n ? `<span class="cat" style="--c:var(--${CATS[n][0]})">${I(SUBG[sub] || CATS[n][1], 'cg')}${n}${sub && full ? ` <span class="t3">› ${sub}</span>` : ''}</span>` : cat(null);
const mg = (t, c = '') => `<span class="mg ${c}">${t}</span>`;
const amt = s => `<span class="${s.startsWith('+') ? 'pos' : s.startsWith('−') ? 'neg' : ''}">${s}</span>`;
const meter = (v, m, l = '', c = '') => `<div class="meter ${c}" style="--v:${v}%${m != null ? `;--m:${m}%` : ''}"><i></i>${m != null ? `<b data-l="${l}"></b>` : ''}</div>`;

const NAV = [
  ['Vue d’ensemble', [['dashboard', 'layout-dashboard', 'Tableau de bord'], ['accounts', 'wallet', 'Comptes'], ['transactions', 'arrow-left-right', 'Transactions', '12']]],
  ['Gestion', [['imports', 'download', 'Imports'], ['categories', 'tags', 'Catégories'], ['subscriptions', 'repeat', 'Abonnements'], ['goals', 'flag', 'Objectifs']]],
  ['Patrimoine', [['loans', 'house', 'Crédits'], ['investments', 'chart-line', 'Placements'], ['simulator', 'calculator', 'Simulateur'], ['networth', 'chart-pie', 'Synthèse']]],
];
function shell(active, title, actions, body, o = {}) {
  const nav = NAV.map(([g, items]) => `<h6>${g}</h6>` + items.map(([id, ic, l, n]) =>
    `<div class="nav ${id === active ? 'on' : ''}">${I(ic)}${l}${n ? `<span class="n">${n}</span>` : ''}</div>`).join('')).join('');
  return `<aside class="rail"><div class="brand">${MARK}Bastide</div>${nav}<div class="grow"></div>
    <div class="nav ${active === 'settings' ? 'on' : ''}">${I('settings')}Paramètres</div>
    <div class="foot"><div class="me"><span class="av">CD</span>Camille Dubois<span class="sp"></span>${I('chevrons-up-down', 's14 t3')}</div>
    <div class="local">${I('lock', 's14')}Données locales</div></div></aside>
  <div class="main"><header class="top win">${o.crumb ? `<span class="crumb">${o.crumb} /</span>` : ''}<h1>${title}</h1><span class="sp"></span>${actions || ''}${WC(o.wc || {})}</header>
  <div class="body ${o.flush ? 'flush' : ''}">${body}</div></div>`;
}
const MONTH = `<span class="sel">${I('chevron-left', 's14')}Mai 2026${I('chevron-right', 's14')}</span>`;
const SEARCH = `<span class="inp search">${I('search', 's14')}Rechercher<kbd>Ctrl K</kbd></span>`;

/* ── charts (inline SVG, colours from tokens) ── */
function plot(w, h, min, max, ticks) {
  const L = 52, B = 22, T = 6, y = v => T + (h - T - B) * (1 - (v - min) / (max - min));
  const grid = ticks.map(([v, l]) => `<line x1="${L}" x2="${w}" y1="${y(v)}" y2="${y(v)}" stroke="var(--line)" ${v === 0 && min < 0 ? 'stroke="var(--line2)"' : ''}/><text class="ax" x="${L - 8}" y="${y(v) + 4}" text-anchor="end">${l}</text>`).join('');
  return { L, B, y, grid, pw: w - L };
}
function bars(vals, labels, o) {
  const { w = 600, h = 190, min, max, ticks, open = true, bw = 18 } = o, p = plot(w, h, min, max, ticks), step = p.pw / vals.length;
  const m = vals.map((v, i) => {
    const x = p.L + step * i + (step - bw) / 2, y0 = p.y(0), y1 = p.y(v), last = open && i === vals.length - 1, c = v >= 0 ? 'var(--pos)' : 'var(--neg)';
    return `<rect x="${x}" y="${Math.min(y0, y1)}" width="${bw}" height="${Math.abs(y1 - y0)}" rx="3" ${last ? (TEX ? `fill="url(#hx${v >= 0 ? 'p' : 'n'})" stroke="${c}"` : `fill="none" stroke="${c}" stroke-dasharray="4 3"`) : `fill="${c}"`}><title>${labels[i]} : ${v} €</title></rect>
    <text class="ax" x="${x + bw / 2}" y="${h - 6}" text-anchor="middle">${labels[i]}</text>`;
  }).join('');
  return `<svg viewBox="0 0 ${w} ${h}" width="100%" role="img" aria-label="${o.label}"><defs>${[['p', 'var(--pos)'], ['n', 'var(--neg)']].map(([k, c]) => `<pattern id="hx${k}" width="5" height="5" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><rect width="1.5" height="5" fill="${c}"/></pattern>`).join('')}</defs>${p.grid}${m}</svg>`;
}
function line(vals, labels, o) {
  const { w = 600, h = 190, min, max, ticks, step = false } = o, p = plot(w, h, min, max, ticks), dx = (p.pw - 12) / (vals.length - 1);
  const pt = vals.map((v, i) => [p.L + 6 + dx * i, p.y(v)]);
  let d = `M${pt[0]}`; for (let i = 1; i < pt.length; i++) d += step ? `H${pt[i][0]}V${pt[i][1]}` : `L${pt[i]}`;
  const lx = pt[pt.length - 1];
  const xs = labels.map((l, i) => l ? `<text class="ax" x="${pt[i][0]}" y="${h - 6}" text-anchor="${i === labels.length - 1 ? 'end' : 'middle'}">${l}</text>` : '').join('');
  return `<svg viewBox="0 0 ${w} ${h}" width="100%" role="img" aria-label="${o.label}">${p.grid}
    <path d="${d}V${h - p.B}H${pt[0][0]}Z" fill="var(--ac)" opacity=".1"/><path d="${d}" fill="none" stroke="var(--ac)" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>
    <circle cx="${lx[0]}" cy="${lx[1]}" r="4" fill="var(--ac)" stroke="var(--bg)" stroke-width="2"/>${o.extra ? o.extra(p, pt) : ''}${xs}</svg>`;
}
function stacked(a, b, labels, o) {
  const { w = 700, h = 180, max, ticks } = o, p = plot(w, h, 0, max, ticks), step = p.pw / a.length, bw = Math.min(16, step - 4);
  const m = a.map((v, i) => {
    const x = p.L + step * i + (step - bw) / 2, y1 = p.y(v), y2 = p.y(v + b[i]);
    return `<rect x="${x}" y="${y1}" width="${bw}" height="${p.y(0) - y1}" fill="var(--ac)"/><rect x="${x}" y="${y2}" width="${bw}" height="${y1 - y2 - 2}" rx="2" fill="var(--tx3)"/>${labels[i] ? `<text class="ax" x="${x + bw / 2}" y="${h - 6}" text-anchor="middle">${labels[i]}</text>` : ''}`;
  }).join('');
  return `<svg viewBox="0 0 ${w} ${h}" width="100%" role="img" aria-label="${o.label}">${p.grid}${m}</svg>`;
}
let TEX = false;
const M12 = ['juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.', 'janv.', 'févr.', 'mars', 'avr.', 'mai'];
const SAV = [310, 420, -85, 265, 390, 180, 95, 455, -118, 540, 737, 636];
const savChart = (w, h) => bars(SAV, M12, { w, h, min: -200, max: 800, ticks: [[800, '800 €'], [400, '400 €'], [0, '0'],], label: 'Épargne mensuelle sur 12 mois' });

/* ── shared fragments ── */
const SPEND = [['Logement', '950,00 €', '42,9 %', 100], ['Alimentation', '486,20 €', '22,0 %', 51], ['Autres', '236,55 €', '10,7 %', 25], ['Transport', '214,90 €', '9,7 %', 23], ['Loisirs', '189,45 €', '8,6 %', 20], ['Abonnements', '74,95 €', '3,4 %', 8], ['Santé', '62,30 €', '2,8 %', 7]];
const spendBars = () => `<table>${SPEND.map(([n, a, p, w]) => `<tr><td style="width:130px;border:0;height:30px">${catG(n)}</td><td style="border:0"><div style="height:6px;border-radius:3px;width:${w}%;background:var(--${CATS[n][0]})"></div></td><td class="c" style="border:0;width:90px">${a}</td><td class="n t3" style="border:0;width:56px">${p}</td></tr>`).join('')}</table>`;
const TX = [
  ['14 mai 2026', [['CA', 'Carrefour', 'BNP Compte courant', 'Alimentation', 'Courses', '−86,42 €'], ['BL', 'Boulangerie Lucas', 'BNP Compte courant', 'Alimentation', 'Courses', '−7,80 €']]],
  ['12 mai 2026', [['?', 'CB NOVATECH SAS 12/05', 'BNP Compte courant', null, null, '−49,90 €']]],
  ['11 mai 2026', [['SC', 'SNCF Connect', 'Revolut', 'Transport', 'Transports en commun', '−47,00 €'], ['MA', 'MAIF Habitation', 'BNP Compte courant', 'Logement', 'Assurance', '−187,44 €']]],
  ['9 mai 2026', [['FM', 'Free Mobile', 'BNP Compte courant', 'Abonnements', null, '−15,99 €'], ['?', 'VIR RECU M. DUBOIS', 'BNP Compte courant', null, null, '+420,00 €']]],
  ['7 mai 2026', [['PP', 'Pharmacie du Parc', 'BNP Compte courant', 'Santé', null, '−23,60 €']]],
  ['5 mai 2026', [['RL', 'Loyer Régie Lyon', 'BNP Compte courant', 'Logement', 'Loyer', '−950,00 €']]],
  ['2 mai 2026', [['NV', 'Salaire Novatech SARL', 'BNP Compte courant', 'Revenus', 'Salaire', '+2 850,00 €']]],
];
const txRows = (days, o = {}) => days.map(([d, rows], di) => `<tr class="grp"><td colspan="4">${d}</td></tr>` + rows.map((r, ri) =>
  `<tr class="${o.sel && di === o.sel[0] && ri === o.sel[1] ? 'cur' : ''}"><td><span class="row">${mg(r[0])}<span class="el ${r[0] === '?' ? 'mono' : ''}">${r[1]}</span></span></td>${o.noAcc ? '' : `<td class="t2">${r[2]}</td>`}<td>${catG(r[3], r[4], !o.noSub)}</td><td class="n">${amt(r[5])}</td></tr>`).join('')).join('');
const GOALS = [['Fonds d’urgence', 'Sans échéance', '6 400,00 €', '10 000,00 €', 64], ['Apport immobilier', 'Juin 2028', '12 800,00 €', '30 000,00 €', 43], ['Voyage Japon', 'Atteint en juin 2026', '4 000,00 €', '4 000,00 €', 100], ['Nouvelle cuisine', 'Décembre 2026', '1 250,00 €', '8 000,00 €', 16]];
const reading = () => `<div class="row" style="gap:40px;align-items:flex-end">
  <div class="col" style="gap:8px;width:300px"><span class="t2 sm">Taux d’épargne</span><span class="fig xl">22,3 %</span>
    <div style="padding-top:18px">${meter(55.75, 50, 'objectif 20 %')}</div>
    <span class="st pos">${I('check')}<span>Objectif atteint</span><span class="t2">· +1,9 pt depuis avril</span></span></div>
  <span class="vr"></span>
  ${[['Revenus', '+2 850,00 €', 'trending-up', '2,1 %', 'pos', ''], ['Dépenses', '−2 214,35 €', 'trending-up', '4,8 %', 'neg', ''], ['Net', '+635,65 €', 'trending-down', '6,1 %', 'neg', 'pos']].map(([l, v, ic, p, c, vc]) =>
    `<div class="col" style="gap:6px"><span class="t2 sm">${l}</span><span class="fig ${vc}">${v}</span><span class="st ${c}">${I(ic)}${p}<span class="t3">vs avril</span></span></div>`).join('<span class="vr"></span>')}</div>`;

/* ════════ Panels ════════ */
const P = {};

P.login = () => `<div class="app auth" data-shell="0"><form>
  <div class="brand" style="padding:0 0 8px;font-size:16px">${MARK}Bastide</div>
  <label class="f">Adresse e-mail<span class="inp">camille.dubois@proton.me</span></label>
  <label class="f">Mot de passe<span class="inp focus">••••••••••••<span class="sp"></span>${I('eye', 's14 t3')}</span></label>
  <span class="btn pri lg">Se connecter</span>
  <span class="row sm t2" style="justify-content:space-between"><span class="ac">Créer un compte</span><span class="ac">Mot de passe oublié</span></span>
  <div class="hr" style="margin-top:8px"></div>
  <span class="note">${I('lock', 's14')}Vos données restent sur cet ordinateur.</span></form></div>`;

P.register = () => `<div class="app auth" data-shell="0"><form>
  <div class="brand" style="padding:0 0 8px;font-size:16px">${MARK}Bastide</div>
  <label class="f">Nom d’utilisateur<span class="inp">Camille Dubois</span></label>
  <label class="f">Adresse e-mail<span class="inp">camille.dubois@proton.me</span></label>
  <label class="f">Mot de passe<span class="inp focus">••••••••••••••<span class="sp"></span>${I('eye', 's14 t3')}</span><small class="row">${I('check', 's14 pos')}14 caractères. Le minimum est de 12.</small></label>
  <div class="g2" style="gap:12px"><label class="f">Langue<span class="seg" style="justify-self:start"><span class="on">Français</span><span>English</span></span></label>
  <label class="f">Devise<span class="sel" style="height:28px">EUR, euro<span class="sp"></span>${I('chevron-down', 's14')}</span></label></div>
  <small class="xs t3">La langue se change dans les paramètres. La devise est définitive et s’applique à tous vos comptes.</small>
  <span class="btn pri lg">Créer mon compte</span>
  <span class="sm t2">Déjà un compte ? <span class="ac">Se connecter</span></span>
  <div class="hr" style="margin-top:8px"></div>
  <span class="note">${I('lock', 's14')}Vos données restent sur cet ordinateur.</span></form></div>`;

/* ════════ v7: the dashboard without « Activité récente » (ticket #367) ════════
   Three proposals for the block beside « Objectifs ». Each reads the month selected in the title bar.
   The mockup's today is 14 May 2026. */
const dashTop = () => `${reading()}<div class="hr"></div>
    <div class="g2"><div class="col" style="gap:12px"><div class="row"><span class="h">Dépenses par catégorie</span><span class="sp"></span><span class="t2">2 214,35 €</span></div>${spendBars()}</div>
      <div class="col" style="gap:12px"><div class="row"><span class="h">Épargne mensuelle</span><span class="sp"></span><span class="t2"><span class="pos">+302,50 €</span> en moyenne sur 12 mois</span></div>${savChart(620, 216)}</div></div>
    <div class="hr"></div>`;
const dashGoals = () => `<div class="col" style="gap:8px;min-width:0"><div class="row"><span class="h">Objectifs</span><span class="sp"></span><span class="ac sm">Tous les objectifs</span></div>
      <table>${GOALS.slice(0, 4).map(g => `<tr><td style="width:150px">${g[0]}</td><td>${meter(g[4], null, '', g[4] >= 100 ? 'done' : '')}</td><td class="c t2" style="width:190px">${g[2]} <span class="t3">/ ${g[3]}</span></td><td class="n" style="width:44px">${g[4]} %</td></tr>`).join('')}</table></div>`;
const dash = (left, right = dashGoals()) => shell('dashboard', 'Tableau de bord', MONTH + SEARCH, `${dashTop()}<div class="g2">${left}${right}</div>`);
/* D — « Objectifs » on half its width, to share the right half with « À venir »: 48 px two-line rows, the amounts under the name beside the repère. */
const dashGoalsCompact = () => `<div class="col" style="gap:8px;min-width:0"><div class="row"><span class="h">Objectifs</span><span class="sp"></span><span class="ac sm">Tous les objectifs</span></div>
      <table>${GOALS.slice(0, 4).map(g => `<tr><td style="height:48px;padding:0"><div class="col" style="gap:2px"><span class="row"><span class="el">${g[0]}</span><span class="sp"></span><span>${g[4]} %</span></span><span class="row" style="gap:12px">${meter(g[4], null, '', g[4] >= 100 ? 'done' : '')}<span class="sm t2">${g[2]} <span class="t3">/ ${g[3]}</span></span></span></div></td></tr>`).join('')}</table></div>`;

/* A — each category against its own 12-month average: the repère, one mark label for the whole column.
   Scale 0 to twice the average, so the mark sits mid-track on every row. Fill `over` from +20 %. */
const GAPS = [['Alimentation', '486,20 €', 61.7, 'over', 'up', '92,40 €'], ['Loisirs', '189,45 €', 78.3, 'over', 'up', '68,45 €'], ['Transport', '214,90 €', 41, '', 'down', '47,20 €'], ['Santé', '62,30 €', 35.2, '', 'down', '26,20 €'], ['Abonnements', '74,95 €', 56, '', 'up', '7,99 €'], ['Autres', '236,55 €', 51.7, '', 'up', '7,55 €']];
const dashGaps = () => `<div class="col" style="gap:8px;min-width:0"><div class="row"><span class="h">Par rapport à vos habitudes</span><span class="sp"></span><span class="t2">102,99 € de plus que votre moyenne</span></div>
      <table><tr><th style="width:130px">Catégorie</th><th style="text-align:center;font-size:11px;color:var(--tx2)">moyenne sur 12 mois</th><th class="c" style="width:90px">Mai</th><th class="n" style="width:96px">Écart</th></tr>
      ${GAPS.map(([n, a, v, c, dir, d]) => `<tr><td>${catG(n)}</td><td>${meter(v, 50, '', c)}</td><td class="c">${a}</td><td class="n"><span class="st ${dir === 'up' ? 'neg' : 'pos'}">${I('trending-' + dir)}${d}</span></td></tr>`).join('')}</table></div>`;

/* B — two lists of facts: what weighed most, and what is still to come before the month ends. */
const BIG = [['RL', 'Loyer Régie Lyon', '5 mai · Logement', '−950,00 €'], ['MA', 'MAIF Habitation', '11 mai · Logement', '−187,44 €'], ['CA', 'Carrefour', '14 mai · Alimentation', '−86,42 €'], ['?', 'CB NOVATECH SAS 12/05', '12 mai · Non catégorisé', '−49,90 €']];
const DUE = [['NF', 'Netflix', `<span class="st warn">${I('trending-up')}15 mai · hausse de 2,00 €</span>`, '−15,49 €', ''], ['SP', 'Spotify Premium Famille', '<span class="sm t3">22 mai</span>', '−17,99 €', ''], ['BF', 'Basic-Fit', `<span class="st warn">${I('clock-alert')}Attendu le 5 mai</span>`, '−29,99 €', 't3']];
const two = (m, l, sub, a, mono, wide) => `<tr><td style="height:48px${wide ? ';max-width:0;width:100%' : ''}"><span class="row">${mg(m)}<span class="col" style="min-width:0"><span class="el ${mono ? 'mono' : ''}" style="max-width:${wide ? '100%' : '150px'}">${l}</span>${sub}</span></span></td><td class="n" style="white-space:nowrap">${a}</td></tr>`;
const dashDue = () => `<div class="col" style="gap:8px;min-width:0"><div class="row"><span class="h">À venir d’ici le 31 mai</span><span class="sp"></span><span class="t2">−33,48 €</span></div>
        <table>${DUE.map(([m, l, s, a, c]) => two(m, l, s, `<span class="${c}">${a}</span>`, 0, 1)).join('')}</table>
        <span class="ac sm" style="margin-top:4px">Tous les abonnements</span></div>`;
const dashLists = () => `<div class="g2" style="min-width:0">
      <div class="col" style="gap:8px;min-width:0"><div class="row"><span class="h">Plus grosses dépenses</span></div>
        <table>${BIG.map(([m, l, s, a]) => two(m, l, `<span class="sm t3">${s}</span>`, amt(a), m === '?')).join('')}</table></div>
      ${dashDue()}</div>`;

/* C — the month's spending as it builds up, day by day, over the previous month (§9: line and second series). */
const PACE_PREV = [[2, 38.2], [4, 71.45], [5, 950], [6, 22.1], [8, 64.3], [9, 19.99], [10, 512.8], [12, 83.26], [13, 41.5], [14, 182.5], [15, 15.49], [17, 24.3], [20, 18.44], [22, 17.99], [25, 21.6], [28, 16.01], [30, 13]];
const PACE_NOW = [[3, 64.75], [4, 112.4], [5, 950], [6, 86.3], [7, 23.6], [8, 141.26], [9, 15.99], [10, 238.5], [11, 234.44], [12, 49.9], [13, 202.99], [14, 94.22]];
function paceChart(w, h) {
  const p = plot(w, h, 0, 2400, [[2400, '2 400 €'], [1600, '1 600 €'], [800, '800 €'], [0, '0']]), x = d => p.L + 6 + (w - p.L - 12) * (d - 1) / 30;
  const cum = (inc, last) => { const m = new Map(inc); let s = 0; return Array.from({ length: last }, (_, i) => [x(i + 1), p.y(s += m.get(i + 1) || 0)]); };
  const prev = cum(PACE_PREV, 30), now = cum(PACE_NOW, 14), end = now[now.length - 1];
  const dPrev = prev.reduce((d, [px, py], i) => d + (i ? `H${px}V${py}` : `M${px},${py}`), ''), dNow = 'M' + now.map(q => q.join(',')).join('L');
  return `<svg viewBox="0 0 ${w} ${h}" width="100%" role="img" aria-label="Dépenses cumulées en mai, jour par jour, comparées à avril">${p.grid}
    <path d="${dPrev}" fill="none" stroke="var(--tx3)" stroke-width="1.5"/>
    <path d="${dNow}V${h - p.B}H${now[0][0]}Z" fill="var(--ac)" opacity=".1"/><path d="${dNow}" fill="none" stroke="var(--ac)" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>
    ${now.slice(0, -1).map(([px, py]) => `<circle cx="${px}" cy="${py}" r="1.5" fill="var(--ac)"/>`).join('')}<circle cx="${end[0]}" cy="${end[1]}" r="4" fill="var(--ac)" stroke="var(--bg)" stroke-width="2"/>
    ${[[1, '1er'], [8, '8'], [15, '15'], [22, '22'], [29, '29']].map(([d, l]) => `<text class="ax" x="${x(d)}" y="${h - 6}" text-anchor="middle">${l}</text>`).join('')}</svg>`;
}
const dashPace = () => `<div class="col" style="gap:12px;min-width:0"><div class="row"><span class="h">Rythme des dépenses</span><span class="cat" style="margin-left:8px"><span class="dot" style="--c:var(--ac)"></span>Mai</span><span class="cat"><span class="dot" style="--c:var(--tx3)"></span>Avril</span><span class="sp"></span><span class="t2">228,25 € de plus qu’au 14 avril</span></div>
      ${paceChart(556, 168)}
      <div class="row" style="gap:24px;align-items:flex-end;margin-top:4px">${[['Dépense moyenne par jour', '158,17 €', 'sur 14 jours'], ['Plus grosse dépense', '950,00 €', 'Loyer Régie Lyon · 5 mai'], ['Jours sans dépense', '2', 'sur 14']].map(([l, v, c]) =>
        `<div class="col" style="gap:4px"><span class="t2 sm">${l}</span><span class="fig md">${v}</span><span class="sm t3">${c}</span></div>`).join('<span class="vr"></span>')}</div></div>`;

const dashRecent = () => `<div class="col" style="gap:8px"><div class="row"><span class="h">Activité récente</span><span class="sp"></span><span class="ac sm">Toutes les transactions</span></div>
      <table>${TX.flatMap(d => d[1]).slice(0, 6).map(r => `<tr><td><span class="row">${mg(r[0])}<span class="el">${r[1]}</span></span></td><td class="t3">${r[2]}</td><td class="n">${amt(r[5])}</td></tr>`).join('')}</table></div>`;

P.dashboard = {
  A: ['A · Écarts', () => dash(dashGaps())],
  B: ['B · Listes', () => dash(dashLists())],
  C: ['C · Rythme', () => dash(dashPace())],
  D: ['D · Écarts, objectifs, à venir', () => dash(dashGaps(), `<div class="g2" style="min-width:0">${dashGoalsCompact()}${dashDue()}</div>`)],
  E: ['Actuel (v6)', () => dash(dashRecent())],
};

P.account = () => shell('accounts', 'BNP Compte courant', `<span class="btn">${I('pencil', 's14')}Modifier</span><span class="btn">${I('archive', 's14')}Archiver</span>`, `
  <div class="row" style="gap:40px;align-items:flex-end"><div class="col" style="gap:4px"><span class="t2 sm">Solde au 14 mai 2026</span><span class="fig xl pos">+3 486,12 €</span></div><span class="vr"></span>
    ${[['Entrées en mai', '+3 270,00 €'], ['Sorties en mai', '−2 657,95 €'], ['Net', '+612,05 €']].map(([l, v]) => `<div class="col" style="gap:6px"><span class="t2 sm">${l}</span><span class="fig md">${v}</span></div>`).join('')}
    <span class="sp"></span><div class="col sm t2" style="gap:4px;text-align:right"><span>BNP Paribas · compte courant</span><span>Historique depuis le 3 janv. 2025 · <span class="ac">dernier import le 14 mai</span></span></div></div>
  <div class="col" style="gap:12px"><div class="row"><span class="h">Solde en fin de mois</span><span class="sp"></span><span class="seg"><span>6 mois</span><span class="on">12 mois</span><span>Tout</span></span></div>
  ${line([1820, 2140, 1960, 2230, 2600, 2710, 2540, 2990, 2760, 2874, 2874, 3486], M12, { w: 1150, h: 190, min: 1000, max: 4000, ticks: [[4000, '4 000 €'], [2500, '2 500 €'], [1000, '1 000 €']], label: 'Solde du compte sur 12 mois' })}</div>
  <div class="col" style="gap:8px"><div class="row"><span class="h">Opérations</span><span class="sp"></span><span class="ac sm">Ouvrir dans Transactions</span></div>
  <table><tr><th>Opération</th><th>Catégorie</th><th class="c">Date</th><th class="n">Montant</th></tr>${TX.flatMap(d => d[1].filter(r => r[2].startsWith('BNP')).map(r => [d[0], r])).slice(0, 6).map(([d, r]) => `<tr><td><span class="row">${mg(r[0])}<span class="el ${r[0] === '?' ? 'mono' : ''}">${r[1]}</span></span></td><td>${catG(r[3], r[4])}</td><td class="c t2">${d}</td><td class="n">${amt(r[5])}</td></tr>`).join('')}</table></div>`, { crumb: 'Comptes' });

const TXFILTERS = `<div class="row" style="padding:12px 32px;gap:8px"><span class="sel">Tous les comptes${I('chevron-down', 's14')}</span><span class="sel">${I('calendar', 's14')}1 – 31 mai 2026</span><span class="sel">Toutes les catégories${I('chevron-down', 's14')}</span><span class="sp"></span><span class="t3 sm">38 opérations · net <span class="pos">+635,65 €</span></span></div>`;
const TXTABS = on => `<div class="tabs">${['Toutes', 'À vérifier <span class="n">12</span>'].map((t, i) => `<span class="${i === on ? 'on' : ''}">${t}</span>`).join('')}</div>`;
P.transactions = {
  A: ['Toutes', () => shell('transactions', 'Transactions', SEARCH, `${TXTABS(0)}
    <div style="display:grid;grid-template-columns:1fr 380px;flex:1;min-height:0"><div class="col">${TXFILTERS}
      <div class="edge"><table><tr><th>Opération</th><th>Catégorie</th><th class="n">Montant</th></tr>${txRows(TX, { noAcc: 1, noSub: 1, sel: [2, 1] })}</table></div></div>
      <div class="col" style="border-left:1px solid var(--line);padding:24px;gap:16px;background:var(--rail)">
        <div class="row" style="gap:12px">${mg('MA', 'lg')}<div class="col"><span class="h">MAIF Habitation</span><span class="mono t3">PRLV SEPA ASSUR MAIF</span></div></div>
        <span class="fig neg">−187,44 €</span>
        <dl class="kv"><dt>Date</dt><dd>11 mai 2026</dd><dt>Compte</dt><dd>BNP Compte courant</dd><dt>Catégorie</dt><dd style="position:relative"><span class="sel">${catG('Logement', 'Assurance')}${I('chevron-down', 's14')}</span><div class="pop pick" style="top:32px;left:0;width:230px"><span class="inp">${I('search', 's14 t3')}<span class="t3">Changer de catégorie</span></span>${[['Logement'], ['Logement', 'Loyer / Prêt'], ['Logement', 'Charges'], ['Logement', 'Assurance habitation', 1], ['Alimentation'], ['Alimentation', 'Courses'], ['Transport']].map(([n, s, on]) => `<div>${catG(n, s)}<span class="sp"></span>${on ? I('check', 's14') : ''}</div>`).join('')}</div></dd><dt>Classée par</dt><dd class="t2">règle « ASSUR MAIF »</dd><dt>Import</dt><dd class="t2">releve-mai.ofx</dd></dl>
        <div class="hr"></div>
        <div class="row">${I('repeat', 's14 t3')}<div class="col"><span>Paiement récurrent</span><span class="t3 sm">Annuel · prochain le 21 nov. 2026</span></div><span class="sp"></span><span class="ac sm">Voir la série</span></div>
        <div class="hr"></div><span class="h">Même marchand</span>
        <table><tr><td class="t2">21 nov. 2025</td><td class="n">${amt('−179,90 €')}</td></tr><tr><td class="t2">21 nov. 2024</td><td class="n">${amt('−172,10 €')}</td></tr></table>
        <span class="sp"></span><div class="row"><span class="btn">Modifier la règle</span><span class="btn">Exclure des totaux</span></div>
      </div></div>`, { flush: 1 })],
  B: ['À vérifier', () => shell('transactions', 'Transactions', SEARCH, `${TXTABS(1)}
    <div class="row" style="padding:16px 32px;gap:16px"><div class="col" style="gap:6px;width:260px"><span><span class="h">4 sur 16</span> <span class="t2">classées aujourd’hui</span></span>${meter(25)}</div><span class="sp"></span>
      <span class="note" style="max-width:420px">${I('cpu', 's14')}L’IA locale propose une catégorie pour 3 opérations. Rien n’est classé sans votre accord.</span></div>
    <div class="edge"><table><tr><th>Libellé du relevé</th><th class="c">Date</th><th>Proposition</th><th></th><th class="n">Montant</th></tr>
    ${[['CB NOVATECH SAS 12/05', '12 mai', 'Loisirs', 'Électronique', '71 %', '−49,90 €'], ['PRLV SEPA ASSUR MAIF', '11 mai', 'Logement', 'Assurance habitation', '78 %', '−187,44 €'], ['VIR RECU M. DUBOIS', '9 mai', null, null, '', '+420,00 €'], ['CB SNCF CONNECT', '7 mai', 'Transport', 'Transports en commun', '74 %', '−86,40 €'], ['PRLV SEPA CAISSE LOC EPARGNE', '5 mai', null, null, '', '−60,00 €'], ['CB LE PETIT BOUCHON LYON', '3 mai', 'Alimentation', 'Restaurants', '66 %', '−42,50 €']].map(r => `<tr><td class="mono">${r[0]}</td><td class="c t2">${r[1]}</td><td>${r[2] ? `${catG(r[2], r[3])} <span class="t3 sm" style="margin-left:8px">confiance ${r[4]}</span>` : '<span class="t3">Aucune proposition</span>'}</td><td><span class="row" style="justify-content:flex-end">${r[2] ? `<span class="btn pri">${I('check', 's14')}Confirmer</span><span class="btn">Corriger</span>` : '<span class="btn">Choisir une catégorie</span>'}<span class="btn ghost" title="Toujours catégoriser ainsi">${I('wand-sparkles', 's14')}Créer une règle</span></span></td><td class="n">${amt(r[5])}</td></tr>`).join('')}</table></div>`, { flush: 1 })],
};

P.imports = () => shell('imports', 'Imports', '', `
  <div class="col" style="gap:10px"><div class="drop">${I('file-up')}<div class="col"><span style="color:var(--tx)">Déposez un relevé OFX ou QFX</span><span class="sm">Le relevé indique son compte. Rien n’est importé avant votre confirmation.</span></div><span class="sp"></span><span class="btn">Parcourir</span></div>
  <div class="banner">${I('file-text', 's14 t3')}<span>releve-mai-2026.ofx</span><span class="t3">84 Ko</span><span class="vr" style="height:16px"></span><span class="st pos">${I('check')}<span>Compte reconnu</span></span><span class="row">${mg('BN')}BNP Compte courant</span><span class="sp"></span><span class="btn ghost">${I('x', 's14')}Retirer</span><span class="btn pri">Importer</span></div></div>
  <div class="col" style="gap:8px"><span class="h">Historique</span>
  <table><tr><th>Fichier</th><th>Compte</th><th>Importé le</th><th>Période couverte</th><th class="c">Nouvelles</th><th class="c">Doublons</th><th class="n">Résultat</th></tr>
  ${[['releve-avril-2026.ofx', 'BN', 'BNP Compte courant', '2 mai 2026', '1 – 30 avr. 2026', '42', '3', 'ok', 'Réussi', ''], ['revolut-avril.qfx', 'RE', 'Revolut', '2 mai 2026', '1 – 30 avr. 2026', '17', '0', 'ok', 'Réussi', ''], ['livret-a-t1.ofx', 'CA', 'Livret A', '4 avr. 2026', '1 janv. – 31 mars 2026', '6', '6', 'warn', 'Partiel', '6 opérations déjà présentes ont été ignorées.'], ['export.ofx', '?', '—', '4 avr. 2026', '—', '0', '0', 'neg', 'Échec', 'Fichier illisible. Rien n’a été modifié.'], ['releve-mars-2026.ofx', 'BN', 'BNP Compte courant', '3 avr. 2026', '1 – 31 mars 2026', '39', '0', 'ok', 'Réussi', '']].map(r => `<tr><td class="wrap"><span class="mono">${r[0]}</span>${r[9] ? `<div class="sm ${r[7]}" style="padding-bottom:6px">${r[9]}</div>` : ''}</td><td><span class="row">${mg(r[1])}${r[2]}</span></td><td class="t2">${r[3]}</td><td class="t2">${r[4]}</td><td class="c">${r[5]}</td><td class="c t2">${r[6]}</td><td class="n"><span class="st ${r[7] === 'ok' ? 't2' : r[7]}">${I(r[7] === 'ok' ? 'check' : r[7] === 'warn' ? 'triangle-alert' : 'circle-x')}${r[8]}</span></td></tr>`).join('')}</table></div>`);

P.categories = () => shell('categories', 'Catégories et règles', `<span class="btn">${I('play', 's14')}Exécuter les règles</span><span class="btn pri">${I('plus', 's14')}Nouvelle règle</span>`, `
  <div style="display:grid;grid-template-columns:340px 1fr;height:100%"><div class="col" style="border-right:1px solid var(--line);padding:16px 12px;gap:2px">
    <div class="row" style="padding:0 8px 8px"><span class="h">Catégories</span><span class="sp"></span><span class="btn ghost">${I('plus', 's14')}</span></div>
    ${[['Logement', 2, 1], ['Alimentation', 4], ['Transport', 3], ['Loisirs', 1], ['Abonnements', 3], ['Santé', 1], ['Revenus', 2]].map(([n, c, open]) => `<div class="nav ${open ? 'on' : ''}">${I(open ? 'chevron-down' : 'chevron-right', 's14 t3')}<span class="dot" style="--c:var(--${CATS[n][0]})"></span><span class="cat" style="--c:var(--${CATS[n][0]})">${I(CATS[n][1], 'cg')}</span>${n}<span class="n">${c} règle${c > 1 ? 's' : ''}</span></div>${open ? ['Loyer / Prêt', 'Charges', 'Assurance habitation'].map(s => `<div class="nav" style="padding-left:52px">${s}</div>`).join('') + `<div class="nav t3" style="padding-left:52px">${I('plus', 's14')}Sous-catégorie</div>` : ''}`).join('')}
    <div class="nav">${I('chevron-right', 's14 t3')}<span class="dot" style="--c:var(--c0)"></span><span class="cat" style="--c:var(--c0)">${I('piggy-bank', 'cg')}</span>Épargne projet<span class="n warn">aucune règle</span></div>
    <span class="sp"></span><span class="note" style="padding:8px">${I('lock', 's14')}Les catégories fournies avec Bastide ne peuvent pas être supprimées.</span></div>
  <div class="col" style="padding:16px 0 0;gap:8px"><div class="row" style="padding:0 32px"><span class="h">Règles</span><span class="sel">${cat('Logement')}${I('x', 's14')}</span><span class="sp"></span><span class="t3 sm">Appliquées dans cet ordre. Une catégorie choisie à la main n’est jamais remplacée.</span></div>
    <div class="edge"><table><tr><th style="width:60px">Ordre</th><th>Champ</th><th>Condition</th><th>Motif</th><th>Catégorie</th><th class="c">Correspondances</th><th class="n">Active</th></tr>
    ${[['1', 'Description', 'contient', 'REGIE LYON', 'Logement', 'Loyer / Prêt', '17', 1], ['2', 'Description', 'contient', 'ASSUR MAIF', 'Logement', 'Assurance habitation', '7', 1], ['3', 'Description', 'contient', 'CARREFOUR', 'Alimentation', 'Courses', '48', 1], ['4', 'Description', 'regex', '^CB (SNCF|RATP|TCL)', 'Transport', 'Transports en commun', '31', 1], ['5', 'Montant', 'plage', '2 800,00 – 2 900,00', 'Revenus', 'Salaire', '17', 1], ['6', 'Description', 'contient', 'AMAZON', 'Loisirs', null, '12', 0]].map(r => `<tr class="${r[7] ? '' : 'dim'}"><td><span class="row t3">${I('grip-vertical', 's14')}${r[0]}</span></td><td class="t2">${r[1]}</td><td class="t2">${r[2]}</td><td class="mono">${r[3]}</td><td>${cat(r[4], r[5])}</td><td class="c t2">${r[6]}</td><td class="n"><span class="tog ${r[7] ? 'on' : ''}" style="display:inline-block"></span></td></tr>`).join('')}</table></div></div></div>`, { flush: 1 });

const SUBS = [['NF', 'Netflix', 'Loisirs', 'Mensuel', '15,49 €', '15 mai', 'warn', 'trending-up', 'Hausse : 13,49 € → 15,49 €'], ['SP', 'Spotify Famille', 'Loisirs', 'Mensuel', '17,99 €', '22 mai', '', '', ''], ['FM', 'Free Mobile', 'Abonnements', 'Mensuel', '19,99 €', '4 juin', '', '', ''], ['ED', 'EDF', 'Logement', 'Mensuel', '89,00 €', '8 juin', '', '', ''], ['BF', 'Basic-Fit', 'Santé', 'Mensuel', '29,99 €', 'attendu le 5 mai', 'warn', 'clock-alert', 'Prélèvement manquant depuis 9 jours'], ['AD', 'Adobe Creative Cloud', 'Autres', 'Trimestriel', '71,99 €', '2 août', '', '', ''], ['MA', 'MAIF Habitation', 'Logement', 'Annuel', '187,44 €', '21 nov.', '', '', ''], ['C+', 'Canal+', 'Loisirs', 'Mensuel', '24,99 €', '—', 'dim', '', 'Résilié, dernier prélèvement le 18 mars']];
const subsHead = `<div class="row" style="gap:40px;align-items:flex-end"><div class="col" style="gap:4px"><span class="t2 sm">Charge mensuelle</span><span class="fig xl">212,08 €</span><span class="t3 sm">Trimestriels et annuels ramenés au mois</span></div><span class="vr"></span>
  <div class="col" style="gap:6px"><span class="t2 sm">Actifs</span><span class="fig md">7</span><span class="t3 sm">5 mensuels · 1 trimestriel · 1 annuel</span></div>
  <div class="col" style="gap:6px"><span class="t2 sm">Prochain prélèvement</span><span class="fig md">Netflix, demain</span><span class="t3 sm">15,49 € · 15 mai 2026</span></div>
  <div class="col" style="gap:6px"><span class="t2 sm">À regarder</span><span class="fig md warn">2</span><span class="t3 sm">1 hausse · 1 prélèvement manquant</span></div></div>`;
P.subscriptions = () => shell('subscriptions', 'Abonnements', `<span class="btn">${I('scan-search', 's14')}Détecter</span>`, `${subsHead}
    <div class="banner">${I('merge', 's14 t3')}<span>« STREAMCO » et « STREAMCO - STREAMCO TV » semblent être le même abonnement, renommé par la banque.</span><span class="sp"></span><span class="btn ghost">Ce sont deux abonnements</span><span class="btn">Fusionner</span></div>
    <table><tr><th>Abonnement</th><th>Catégorie</th><th>Cadence</th><th class="c">Montant</th><th class="c">Prochain</th><th>État</th><th></th></tr>
    ${SUBS.map(s => `<tr class="${s[6] === 'dim' ? 'dim' : ''}"><td><span class="row">${mg(s[0])}${s[1]}</span></td><td>${cat(s[2])}</td><td class="t2">${s[3]}</td><td class="c">${s[4]}</td><td class="c ${s[6] === 'warn' && s[7] === 'clock-alert' ? 'warn' : 't2'}">${s[5]}</td><td>${s[8] ? `<span class="st ${s[6] === 'warn' ? 'warn' : ''}">${s[7] ? I(s[7]) : ''}${s[8]}</span>` : ''}</td><td class="n t3">${I('ellipsis')}</td></tr>`).join('')}</table>`);

P.loans = () => shell('loans', 'Crédits', `<span class="btn pri">${I('plus', 's14')}Nouveau crédit</span>`, `
  <div class="row" style="gap:40px;align-items:flex-end"><div class="col" style="gap:4px"><span class="t2 sm">Charge mensuelle</span><span class="fig xl">1 506,25 €</span><span class="t3 sm">2 échéances le 1 juin 2026, assurance comprise</span></div><span class="vr"></span>
    <div class="col" style="gap:6px"><span class="t2 sm">Capital restant dû</span><span class="fig md">234 129,21 €</span><span class="t3 sm">sur 255 000,00 € · 8,2 % remboursés</span></div><span class="vr"></span>
    <div class="col" style="gap:6px;width:360px"><div class="row" style="align-items:baseline"><span class="t2 sm">Taux d’endettement</span><span class="sp"></span><span class="fig md">32,7 %</span></div>
      <div style="padding-top:18px">${meter(54.5, 58.3, 'repère HCSF 35 %')}</div><span class="t3 sm">1 506,25 € sur un revenu déclaré de 4&nbsp;600,00&nbsp;€. Lecture indicative, qui n’engage aucun prêteur.</span></div></div>
  <table><tr><th>Crédit</th><th>Prêteur</th><th class="c">Taux</th><th class="c">Assurance</th><th style="width:22%">Remboursé</th><th class="c">Capital restant dû</th><th class="c">Fin</th><th class="n">Échéance</th></tr>
  <tr><td style="height:48px"><span class="row">${mg('BN')}<span style="font-weight:500">Appartement Lyon 3e</span></span></td><td class="t2">BNP · 300 mois</td><td class="c">3,45 %</td><td class="c t2">28,80 €</td><td><span class="row">${meter(7.3)}</span><span class="xs t3">7,3 % · 267 échéances restantes</span></td><td class="c">222 542,70 €</td><td class="c t2">août 2048</td><td class="n" style="font-weight:500">1 223,87 €</td></tr>
  <tr><td style="height:48px"><span class="row">${mg('CA')}<span style="font-weight:500">Travaux cuisine</span></span></td><td class="t2">Crédit Agricole · 60 mois</td><td class="c">4,90 %</td><td class="c t3">—</td><td><span class="row">${meter(22.8)}</span><span class="xs t3">22,8 % · 45 échéances restantes</span></td><td class="c">11 586,51 €</td><td class="c t2">févr. 2030</td><td class="n" style="font-weight:500">282,38 €</td></tr></table>
  <div class="col" style="gap:12px"><span class="h">Capital restant dû jusqu’au dernier remboursement</span>
  ${line([240, 255, 234, 226, 217, 208, 198, 194, 185, 175, 165, 154, 143, 131, 119, 106, 93, 79, 65, 50, 35, 19, 12, 6, 0], Array.from({ length: 25 }, (_, i) => i % 4 === 0 ? 2024 + i : ''), { w: 1150, h: 240, min: 0, max: 300, ticks: [[300, '300 k€'], [200, '200 k€'], [100, '100 k€'], [0, '0']], label: 'Capital restant dû', extra: (p, pt) => `<line x1="${pt[2][0]}" x2="${pt[2][0]}" y1="6" y2="${240 - p.B}" stroke="var(--tx3)" stroke-dasharray="4 3"/><text class="ax" x="${pt[2][0] + 6}" y="16" style="fill:var(--tx)">mai 2026 · 234 129,21 €</text><line x1="${pt[6][0]}" x2="${pt[6][0]}" y1="40" y2="${240 - p.B}" stroke="var(--line2)" stroke-dasharray="4 3"/><text class="ax" x="${pt[6][0] + 6}" y="50">fin du prêt travaux</text>` })}</div>`);

P.simulator = () => shell('simulator', 'Simulateur', `<span class="btn">${I('bookmark', 's14')}Enregistrer le scénario</span>`, `
  <div style="display:grid;grid-template-columns:380px 1fr;height:100%"><div class="col" style="border-right:1px solid var(--line);padding:24px;gap:14px">
    <span class="h">Nouveau crédit</span>
    <div class="g2" style="gap:12px"><label class="f">Prix du bien<span class="inp r focus">320 000,00<span class="u">EUR</span></span></label><label class="f">Apport<span class="inp r">40 000,00<span class="u">EUR</span></span></label>
      <label class="f">Frais<span class="inp r">4 500,00<span class="u">EUR</span></span></label><label class="f">Montant emprunté<span class="inp r">284 500,00<span class="u">EUR</span></span><small>calculé : prix − apport + frais</small></label>
      <label class="f">Taux nominal<span class="inp r">3,25<span class="u">%</span></span></label><label class="f">Assurance par mois<span class="inp r">32,00<span class="u">EUR</span></span></label></div>
    <label class="f"><span class="row">Durée<span class="sp"></span><span style="color:var(--tx)">25 ans · 300 mois</span></span><div class="range"><i style="width:80%"></i><b style="left:80%"></b></div><span class="row xs t3">5 ans<span class="sp"></span>30 ans</span></label>
    <div class="row"><span class="tog on"></span><div class="col"><span>Inclure mes crédits actuels</span><span class="t3 sm">Ajoute 1 506,25 € par mois à la lecture</span></div></div>
    <div class="hr"></div><div class="row"><span class="h">Scénarios enregistrés</span><span class="sp"></span><span class="btn">Comparer (1/3)</span></div>
    ${[['Lyon 3e, 320 k€', 'en cours · 3,25 % · 25 ans', '1 418,41 €', 1], ['Villeurbanne, 265 k€', '3,25 % · 25 ans', '1 115,45 €', 0], ['Lyon 7e, 350 k€', '3,40 % · 20 ans', '1 845,70 €', 0], ['Lyon 8e, 290 k€', '3,30 % · 25 ans', '1 274,40 €', 0]].map(s => `<div class="row"><span class="chk ${s[3] ? 'on' : ''}">${s[3] ? I('check') : ''}</span><div class="col"><span>${s[0]}</span><span class="t3 sm">${s[1]}</span></div><span class="sp"></span><span class="t2">${s[2]}</span></div>`).join('')}</div>
  <div class="col" style="padding:24px 32px;gap:22px">
    <div class="row" style="gap:40px;align-items:flex-end"><div class="col" style="gap:4px"><span class="t2 sm">Échéance mensuelle</span><span class="fig xl">1 418,41 €</span><span class="t3 sm">1 386,41 € de mensualité + 32,00 € d’assurance · 300 échéances</span></div><span class="vr"></span>
      <div class="col" style="gap:6px"><span class="t2 sm">Coût total</span><span class="fig md">145 523,00 €</span><span class="t3 sm">intérêts 131 423,00 € · assurance 9 600,00 € · frais 4 500,00 €</span></div><span class="vr"></span>
      <div class="col" style="gap:6px"><span class="t2 sm">TAEG indicatif</span><span class="fig md">3,67 %</span><span class="t3 sm">taux, assurance et frais</span></div></div>
    <div class="hr"></div>
    <div class="col" style="gap:14px"><div class="row"><span class="h">Lecture HCSF</span><span class="st warn">${I('triangle-alert')}Au-dessus du repère</span><span class="sp"></span><span class="t3 sm">Lecture indicative, qui n’engage aucun prêteur.</span></div>
    <div style="display:grid;grid-template-columns:1fr 1fr 1fr;gap:40px">
      <div class="col" style="gap:6px"><div class="row" style="align-items:baseline"><span class="t2 sm">Taux d’endettement</span><span class="sp"></span><span class="fig md">63,6 %</span></div><div style="padding-top:18px">${meter(90.9, 50, 'repère 35 %', 'over')}</div><span class="t3 sm">2 924,66 € sur un revenu déclaré de 4&nbsp;600,00&nbsp;€</span></div>
      <div class="col" style="gap:6px"><div class="row" style="align-items:baseline"><span class="t2 sm">Durée</span><span class="sp"></span><span class="fig md">25 ans</span></div><div style="padding-top:18px">${meter(83.3, 83.3, 'repère 25 ans')}</div><span class="t3 sm">Au repère, pas au-delà</span></div>
      <div class="col" style="gap:6px"><span class="t2 sm">Capacité d’emprunt au repère</span><span class="fig md">20 811,40 €</span><span class="t3 sm" style="padding-top:8px">Vos crédits actuels laissent 103,75 € d’échéance sous 35 %. C’est ce qui limite la capacité, pas le bien visé.</span></div></div></div>
    <div class="hr"></div>
    <div class="col" style="gap:12px"><div class="row"><span class="h">Projection annuelle</span><span class="sp"></span><span class="cat"><span class="dot" style="--c:var(--ac)"></span>Capital</span><span class="cat" style="margin-left:12px"><span class="dot" style="--c:var(--tx3)"></span>Intérêts</span></div>
    ${stacked(Array.from({ length: 25 }, (_, i) => 7.6 * Math.pow(1.0325, i)), Array.from({ length: 25 }, (_, i) => 9.1 - i * 0.36), Array.from({ length: 25 }, (_, i) => i % 4 === 0 || i === 24 ? 2026 + i : ''), { w: 780, h: 220, max: 20, ticks: [[20, '20 k€'], [10, '10 k€'], [0, '0']], label: 'Capital et intérêts par an' })}</div></div></div>`, { flush: 1 });

/* ── v2: Comptes, three ways to separate accounts by type ── */
const ACC = [
  ['Comptes courants', 'landmark', '+3 486,12 €', 24.9, [['BN', 'BNP Compte courant', 'BNP Paribas', '14 mai 2026', '+612,05 €', '+3 486,12 €', '1 carte']]],
  ['Épargne', 'piggy-bank', '+10 840,00 €', 77.4, [['CA', 'Livret A', 'Crédit Agricole', '2 mai 2026', '+300,00 €', '+8 240,00 €'], ['?', 'Compte sur livret', 'Caisse Locale d’Épargne', '2 mai 2026', '0,00 €', '+2 600,00 €']]],
  ['Cartes à débit différé', 'credit-card', '−312,40 €', 2.2, [['RE', 'Revolut', 'Revolut', '11 mai 2026', '−47,00 €', '−312,40 €']]],
];
const accTotal = `<div class="col" style="gap:4px"><span class="t2 sm">Solde total</span><span class="fig xl">14 013,72 €</span></div>`;
const accRow = r => `<tr><td><span class="row">${mg(r[0])}${r[1]}${r[6] ? `<span class="st t3" style="margin-left:8px">${I('credit-card')}${r[6]}</span>` : ''}</span></td><td class="t2">${r[2]}</td><td class="t2">${r[3]}</td><td class="c">${amt(r[4])}</td><td class="n">${amt(r[5]).replace('class="pos"', '')}</td></tr>`;
const accHead = `<tr><th>Compte</th><th>Établissement</th><th>Dernier import</th><th class="c">Variation en mai</th><th class="n">Solde</th></tr>`;
const ADD = `<span class="btn pri">${I('plus', 's14')}Ajouter un compte</span>`;
P.accounts = () => shell('accounts', 'Comptes', `<span class="seg"><span class="on">Par type</span><span>Par établissement</span></span>` + ADD, `
    <div class="row" style="align-items:baseline">${accTotal}<span class="sp"></span><span class="t3 sm">4 comptes · soldes recalculés il y a 2 min</span></div>
    ${ACC.map((t, i) => `<div class="col" style="gap:0"><div class="row" style="padding:10px 12px;background:var(--rail);border:1px solid var(--line);border-radius:var(--r-box) var(--r-box) ${i === 2 ? 'var(--r-box) var(--r-box)' : '0 0'}">${I(i === 2 ? 'chevron-right' : 'chevron-down', 's14 t3')}${I(t[1], 's14')}<span class="h">${t[0]}</span><span class="t3">${t[4].length}</span><span class="sp"></span><span class="t3 sm" style="margin-right:16px">${String(t[3]).replace('.', ',')} % du total</span><span class="h" style="width:120px;text-align:right">${t[2].replace('+', '')}</span></div>
      ${i === 2 ? '' : `<table style="margin-top:10px">${accHead}${t[4].map(accRow).join('')}</table>`}</div>`).join('')}`);

/* ── v2: Objectifs, banner image in the inspector ── */
const FUJI = `<svg viewBox="0 0 440 150" preserveAspectRatio="xMidYMid slice" width="100%" height="100%" role="img" aria-label="Image choisie pour l’objectif : le mont Fuji"><rect width="440" height="150" fill="#f3c9b5"/><rect y="0" width="440" height="60" fill="#f7dccb"/><circle cx="330" cy="52" r="22" fill="#e2573f"/><path d="M90 150L205 38h30L350 150z" fill="#55618f"/><path d="M205 38h30l22 22-12-6-10 10-9-9-11 9-10-10-13 7z" fill="#fbf4ee"/><path d="M0 150V112l60-22 70 30 60-14 70 22 80-26 100 20v38z" fill="#2f3a5c"/><path d="M0 150v-18l90-10 110 14 120-12 120 10v16z" fill="#1f2740"/></svg>`;
const ALLOC = [['1 avr. 2026', 'Dernier versement', '+400,00 €'], ['1 mars 2026', 'Virement mensuel', '+400,00 €'], ['1 févr. 2026', 'Virement mensuel', '+400,00 €'], ['1 janv. 2026', 'Prime de fin d’année', '+800,00 €'], ['1 déc. 2025', 'Virement mensuel', '+400,00 €']];
const goalsPanel = mode => shell('goals', 'Objectifs', `<span class="btn pri">${I('plus', 's14')}Nouvel objectif</span>`, `
  <div style="display:grid;grid-template-columns:minmax(0,1fr) 440px;height:100%"><div class="col" style="padding:24px 32px;gap:16px">
    <div class="row" style="gap:40px;align-items:flex-end"><div class="col" style="gap:4px"><span class="t2 sm">Réservé sur 4 objectifs</span><span class="fig xl">24 450,00 €</span></div><span class="vr"></span><div class="col" style="gap:6px"><span class="t2 sm">Épargne disponible</span><span class="fig md">22 100,00 €</span></div></div>
    <table><tr><th>Objectif</th><th>Échéance</th><th style="width:30%">Avancement</th><th class="c">Réservé</th><th class="n"></th></tr>
    ${GOALS.map((g, i) => `<tr class="${i === 2 ? 'cur' : ''}"><td style="height:48px;font-weight:500"><span class="row">${i === 2 && mode !== 'none' ? `<span style="width:36px;height:24px;border-radius:4px;overflow:hidden;flex:none">${FUJI}</span>` : ''}${g[0]}</span></td><td class="t2">${g[4] >= 100 ? `<span class="st pos">${I('check')}Atteint en avril 2026</span>` : g[1]}</td><td>${meter(g[4], null, '', g[4] >= 100 ? 'done' : '')}</td><td class="c">${g[2]} <span class="t3">/ ${g[3]}</span></td><td class="n">${g[4]} %</td></tr>`).join('')}</table>
    <span class="row t2 sm">${I('archive', 's14')}2 objectifs archivés</span><span class="sp"></span>
    <span class="note">${I('lock', 's14')}Un objectif réserve une somme sur le papier. Vos comptes ne sont pas modifiés. Les images restent sur cet ordinateur.</span></div>
  <div class="col" style="border-left:1px solid var(--line);background:var(--rail)">
    ${mode === 'top' ? `<div style="height:150px;position:relative">${FUJI}<span class="btn" style="position:absolute;right:12px;bottom:12px">${I('image', 's14')}Changer l’image</span></div>` : ''}
    ${mode === 'over' ? `<div style="height:190px;position:relative">${FUJI}<div style="position:absolute;inset:auto 0 0 0;padding:44px 24px 14px;background:linear-gradient(transparent,rgba(12,14,24,.82));color:#fff" class="row"><div class="col"><span style="font:600 18px var(--f)">Voyage Japon</span><span style="font-size:12px;color:#d9dce6">Atteint en avril 2026</span></div><span class="sp"></span><span style="font:600 18px var(--f)">100 %</span></div><span class="btn" style="position:absolute;right:12px;top:12px">${I('image', 's14')}Changer</span></div>` : ''}
    <div class="col" style="padding:${mode === 'none' ? 24 : 18}px 24px 24px;gap:16px;flex:1">
    ${mode === 'over' ? '' : `<div class="row"><span class="h" style="font-size:16px">Voyage Japon</span><span class="sp"></span>${mode === 'none' ? `<span class="btn">${I('image-plus', 's14')}Ajouter une image</span>` : ''}<span class="btn">${I('archive', 's14')}Archiver</span></div>`}
    <div class="row" style="align-items:baseline"><span class="fig">4 000,00 €</span><span class="t2">sur 4 000,00 €</span><span class="sp"></span>${mode === 'over' ? `<span class="btn">${I('archive', 's14')}Archiver</span>` : '<span class="h">100 %</span>'}</div>${meter(100, null, '', 'done')}
    ${mode === 'over' ? '' : `<span class="st pos">${I('check')}Atteint en avril 2026</span>`}<div class="hr"></div>
    <div class="row"><span class="h">Allocations</span><span class="sp"></span><span class="btn">${I('plus', 's14')}Allouer</span></div>
    <table>${ALLOC.map(r => `<tr><td class="t2">${r[0]}</td><td>${r[1]}</td><td class="n">${amt(r[2])}</td></tr>`).join('')}</table></div></div></div>`, { flush: 1 });
P.goals = () => goalsPanel('over');

/* ── v2: Placements (PEA, assurance vie…) ──
   #783: the list on top, the details of the selected row below, both at full width. Amounts in euros; the totals are computed. */
const EUR = (v, sign) => (v < 0 ? '−' : sign ? '+' : '') + Math.abs(v).toLocaleString('fr-FR', { minimumFractionDigits: 2 }) + ' €';
const PCT = v => (v < 0 ? '−' : '+') + Math.abs(v).toLocaleString('fr-FR', { minimumFractionDigits: 1, maximumFractionDigits: 1 }) + ' %';
/* monogram, name, institution, envelope, opened, net payments, value (null: none declared), valued on, stale or closed */
const INV = [['BD', 'PEA', 'Boursorama', 'PEA', 'mars 2023', 27000, 31840, '30 avr. 2026'], ['LX', 'Assurance vie Horizon', 'Linxea', 'Assurance vie', 'sept. 2019', 14500, 16780, '31 mars 2026'], ['NV', 'PEE Novatech', 'Amundi ESR', 'PEE', 'janv. 2022', 5200, 5615, '31 déc. 2025', 'stale']];
const INV_NEW = ['CP', 'PER Cassiopée', 'Caisse Cassiopée', 'PER', 'févr. 2026', 1200, null, null];
const INV_LONG = [...INV, INV_NEW, ['FO', 'Compte-titres Fortuneo', 'Fortuneo', 'Compte-titres', 'juin 2021', 8000, 7460, '30 avr. 2026'], ['SU', 'Assurance vie Avenir', 'Suravenir', 'Assurance vie', 'nov. 2016', 22000, 27930, '31 mars 2026'], ['BF', 'PEA-PME', 'Bourse Direct', 'PEA-PME', 'mai 2024', 6000, 6310, '30 avr. 2026'],
  ['MU', 'PER Mutuelle des Ateliers', 'Mutuelle des Ateliers', 'PER', 'janv. 2023', 9600, 10240, '30 nov. 2025', 'stale'], ['SG', 'Assurance vie Enfants', 'Sogecap', 'Assurance vie', 'août 2020', 4800, 5150, '31 mars 2026'], ['TR', 'Compte-titres mondial', 'Trade Republic', 'Compte-titres', 'oct. 2024', 3500, 3890, '30 avr. 2026'], ['NA', 'PEE ancien employeur', 'Natixis Interépargne', 'PEE', 'févr. 2018', 7100, 9020, '31 oct. 2025', 'stale'], ['AX', 'Assurance vie Patrimoine', 'Axa', 'Assurance vie', 'avr. 2012', 12000, 13400, '30 juin 2025', 'closed']];
/* date, kind, amount, months since opening (the chart's x) */
const INV_PEA = [['30 avr. 2026', 'v', 31840, 37.5], ['5 avr. 2026', 'p', 500, 36.7], ['31 janv. 2026', 'v', 30600, 34.6], ['5 janv. 2026', 'p', 2500, 33.7], ['30 juin 2025', 'v', 26900, 27.5], ['5 janv. 2025', 'p', 3000, 21.7], ['31 déc. 2024', 'v', 23650, 21.5], ['30 juin 2024', 'v', 22400, 15.5], ['5 avr. 2024', 'p', 4000, 12.7], ['31 déc. 2023', 'v', 17900, 9.5], ['5 oct. 2023', 'p', 2000, 6.7], ['30 juin 2023', 'v', 15400, 3.5], ['14 mars 2023', 'p', 15000, 0]];
const INV_PER = [['5 mai 2026', 'p', 300, 2.8], ['5 avr. 2026', 'p', 300, 1.8], ['5 mars 2026', 'p', 300, .8], ['10 févr. 2026', 'p', 300, 0]];
/* declared values held flat (step, hatched area, a dot per declaration) over the net payments' step line, on a time axis */
function invChart(moves, w, h, o) {
  const p = plot(w, h, o.min, o.max, o.ticks), x = m => p.L + 6 + (p.pw - 12) * m / o.end, old = [...moves].reverse();
  let net = 0, d2 = '', d1 = ''; const val = old.filter(m => m[1] === 'v');
  for (const [, k, a, m] of old) if (k === 'p') { net += a; d2 += d2 ? `H${x(m)}V${p.y(net)}` : `M${x(m)} ${p.y(net)}`; }
  for (const [, , a, m] of val) d1 += d1 ? `H${x(m)}V${p.y(a)}` : `M${x(m)} ${p.y(a)}`;
  if (d1) d1 += `H${x(o.end)}`;
  return `<svg viewBox="0 0 ${w} ${h}" width="${w}" height="${h}" style="display:block;max-width:100%" role="img" aria-label="${o.label}"><defs><pattern id="hxi" width="5" height="5" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><rect width="1.5" height="5" fill="var(--ac)"/></pattern></defs>${p.grid}
    ${d1 ? `<path d="${d1}V${h - p.B}H${x(val[0][3])}Z" fill="url(#hxi)" opacity=".3"/>` : ''}<path d="${d2}H${x(o.end)}" fill="none" stroke="var(--tx3)" stroke-width="1.5"/>${d1 ? `<path d="${d1}" fill="none" stroke="var(--ac)" stroke-width="2" stroke-linejoin="round"/>` : ''}
    ${val.map((v, i) => `<circle cx="${x(v[3])}" cy="${p.y(v[2])}" r="${i === val.length - 1 ? 4 : 3}" fill="var(--ac)" stroke="var(--rail)" stroke-width="${i === val.length - 1 ? 2 : 0}"><title>${v[0]} : ${EUR(v[2])}</title></circle>`).join('')}
    ${o.axis.map(([m, l]) => `<text class="ax" x="${x(m)}" y="${h - 6}" text-anchor="middle">${l}</text>`).join('')}</svg>`;
}
const INV_BAR = `<span class="btn pri">${I('plus', 's14')}Nouveau placement</span>`;
/* 00 §2.3: the amount stays neutral, its trend is coloured */
const invTrend = v => `<span class="st ${v > 0 ? 'pos' : v < 0 ? 'neg' : 't2'}">${I(v > 0 ? 'trending-up' : v < 0 ? 'trending-down' : 'minus')}${PCT(v * 100).slice(1)}</span>`;
/* o: rows, sel (index), w and h of the chart, small window */
const invPanel = o => {
  const open = o.rows.filter(r => r[8] !== 'closed'), valued = open.filter(r => r[6] != null), sum = (l, i) => l.reduce((t, r) => t + r[i], 0), gain = sum(valued, 6) - sum(valued, 5);
  const stale = o.rows.filter(r => r[8] === 'stale'), s = o.rows[o.sel || 0], pea = s[1] === 'PEA', moves = pea ? INV_PEA : INV_PER;
  const row = r => `<tr class="${r === s ? 'cur' : ''} ${r[8] === 'closed' ? 'dim' : ''}"><td><span class="row">${mg(r[0])}<span class="el" style="font-weight:500">${r[1]}</span></span></td><td class="t2"><span class="el">${r[2]}</span></td><td class="t2">${r[3]}</td><td class="t2">${r[4]}</td><td class="c">${EUR(r[5])}</td><td class="c" style="font-weight:500">${r[6] == null ? '—' : EUR(r[6])}</td><td class="c">${r[6] == null ? '—' : `<span class="row" style="justify-content:flex-end">${EUR(r[6] - r[5], 1)}${invTrend(r[6] / r[5] - 1)}</span>`}</td><td class="n t2">${r[8] === 'stale' ? `<span class="st warn">${I('clock-alert')}${r[7]}</span>` : r[7] || '—'}</td></tr>`;
  return shell('investments', 'Placements', INV_BAR, `<div class="inv">
  <div class="row inv-sum"><div class="col" style="gap:4px"><span class="t2 sm">Valeur déclarée</span><span class="fig xl">${EUR(sum(valued, 6))}</span><span class="t3 sm">${open.length} placements · dernière valeur saisie le 30 avr. 2026</span></div><span class="vr"></span>
    <div class="col" style="gap:6px"><span class="t2 sm">Versements nets</span><span class="fig md">${EUR(sum(open, 5))}</span><span class="t3 sm">versé − retiré</span></div>
    <div class="col" style="gap:6px"><span class="t2 sm">Plus-value latente</span><span class="fig md">${EUR(gain, 1)}</span><span class="st pos">${I('trending-up')}${PCT(gain / sum(valued, 5) * 100).slice(1)}<span class="t3">des versements</span></span></div>
    <span class="note inv-note">${I('lock', 's14')}<span>Bastide ne se connecte à aucun courtier et ne télécharge aucun cours. La valeur est celle que vous recopiez depuis votre relevé. La plus-value est calculée, jamais enregistrée.</span></span></div>
  <div class="edge inv-list" style="min-height:${37 + 36 * Math.min(o.rows.length, 3.5)}px" tabindex="0" aria-label="Placements"><table><tr><th>Placement</th><th>Établissement</th><th>Enveloppe</th><th>Ouvert en</th><th class="c">Versements nets</th><th class="c">Valeur déclarée</th><th class="c">Plus-value</th><th class="n">Valeur au</th></tr>${o.rows.map(row).join('')}</table></div>
  ${stale.length ? `<div class="inv-ban"><div class="banner">${I('clock-alert', 's14 warn')}<span>${stale[0][1]} : la valeur date de plus de quatre mois.</span>${stale.length > 1 ? `<span class="t2">et ${stale.length - 1} autres</span>` : ''}<span class="sp"></span><span class="btn">Mettre à jour la valeur</span></div></div>` : ''}
  <section class="inv-det" aria-label="${s[1]}">
    <div class="row inv-head">${mg(s[0], 'lg')}<div class="col"><span class="h el" style="font-size:16px">${s[1]}</span><span class="t3 sm">${s[2]} · ouvert le ${pea ? '14 mars 2023' : '10 févr. 2026'}</span></div>
      <span class="fig" style="margin-left:24px">${s[6] == null ? '—' : EUR(s[6])}</span>${s[6] == null ? '' : `<div class="col"><span>${EUR(s[6] - s[5], 1)} ${invTrend(s[6] / s[5] - 1)}</span><span class="t2 sm">au ${s[7]}</span></div>`}<span class="sp"></span>
      <span class="btn pri">${I('pencil', 's14')}Saisir la valeur</span><span class="btn">${I('plus', 's14')}Versement ou retrait</span><span class="btn" title="Actions" aria-label="Actions">${I('ellipsis', 's14')}</span></div>
    <div class="inv-cols"><div class="col inv-left" tabindex="0" aria-label="Évolution">
      <div class="row sm" style="gap:14px;height:19px"><span class="cat"><span class="dot" style="--c:var(--ac)"></span>Valeur déclarée</span><span class="cat"><span class="dot" style="--c:var(--tx3)"></span>Versements nets</span></div>
      ${pea ? invChart(INV_PEA, o.w, o.h, { min: 10000, max: 35000, ticks: [[35000, '35 k€'], [22500, '22,5 k€'], [10000, '10 k€']], end: 38, axis: [[9.6, '2024'], [21.6, '2025'], [33.6, '2026']], label: 'Valeur déclarée et versements nets du PEA' })
      : invChart(INV_PER, o.w, o.h, { min: 0, max: 1500, ticks: [[1500, '1,5 k€'], [750, '750 €'], [0, '0 €']], end: 3.1, axis: [[.7, 'mars 2026'], [1.7, 'avr. 2026'], [2.7, 'mai 2026']], label: 'Versements nets du PER Cassiopée' })}
      ${s[6] == null ? `<span class="note">${I('info', 's14')}Saisissez une valeur pour voir la plus-value.</span>` : ''}
      ${pea ? `<div class="hr" style="margin:8px 0"></div><div class="inv-rep"><div class="col"><div class="row"><span class="t2 sm">Plafond de versement</span><span class="sp"></span><span>${EUR(27000)} <span class="t3">sur 150 000,00 €</span></span></div>${meter(18)}</div>
        <div class="col"><div class="row"><span class="t2 sm">Ancienneté</span><span class="sp"></span><span>3 ans 2 mois</span></div>${meter(39.6, 62.5, 'repère 5 ans · mars 2028')}</div>
        <span class="t3 sm" style="grid-column:1/3">Avant 5 ans, un retrait clôt en principe le plan. Lecture indicative, qui ne vaut pas conseil fiscal.</span></div>` : ''}</div>
      <div class="col inv-right"><div class="row" style="height:19px;margin-bottom:8px"><span class="h">Mouvements</span><span class="sp"></span>${pea ? '<span class="t3 sm">2 rapprochés avec vos transactions</span>' : ''}</div>
      <div class="inv-mov" tabindex="0" aria-label="Mouvements"><table>${moves.map(([d, k, a]) => `<tr><td class="t2" style="width:108px">${d}</td><td>${k === 'v' ? 'Valeur saisie' : 'Versement'}</td><td class="n ${k === 'v' ? 't2' : ''}">${EUR(a, k === 'p')}</td></tr>`).join('')}</table></div></div></div>
  </section></div>`, { flush: 1 });
};
const invLoading = () => { const b = (w, h, x = '') => `<div class="sk" style="width:${w};height:${h}px;${x}"></div>`; return shell('investments', 'Placements', INV_BAR, `<div class="inv pulse" role="status" aria-label="Chargement des placements">
  <div class="row inv-sum"><div class="col" style="gap:8px">${b('96px', 12)}${b('240px', 40)}${b('290px', 12)}</div><span class="vr"></span>${[1, 2].map(() => `<div class="col" style="gap:8px">${b('96px', 12)}${b('130px', 20)}${b('110px', 12)}</div>`).join('')}</div>
  <div class="col" style="padding:10px 32px 16px;gap:8px">${b('100%', 12, 'margin-bottom:4px')}${[1, 2, 3].map(() => b('100%', 28)).join('')}</div>
  <section class="inv-det"><div class="row inv-head">${b('32px', 32)}${b('150px', 32)}${b('170px', 28, 'margin-left:24px')}<span class="sp"></span>${b('300px', 28)}</div>
    <div class="inv-cols"><div class="col inv-left">${b('200px', 12, 'margin:4px 0 3px')}${b('100%', 240)}<div class="inv-rep" style="margin-top:24px">${b('100%', 36)}${b('100%', 36)}</div></div>
    <div class="col inv-right">${b('90px', 12, 'margin:4px 0 12px')}<div class="col" style="gap:8px;padding-right:32px">${[1, 2, 3, 4, 5, 6, 7, 8].map(() => b('100%', 28)).join('')}</div></div></div></section></div>`, { flush: 1 }); };
/* the smallest window of 00 §4, 1320 × 640 */
const invSmall = o => `<div class="app" style="width:1320px;height:640px">${invPanel({ w: 592, h: 160, ...o })}</div>`;
P.investments = {
  A: ['Renseigné', () => invPanel({ rows: INV, w: 720, h: 260 })],
  B: ['Liste longue', () => invPanel({ rows: INV_LONG, w: 720, h: 170 })],
  C: ['Sans valeur', () => invPanel({ rows: [...INV, INV_NEW], sel: 3, w: 720, h: 260 })],
  D: ['Chargement', invLoading],
  E: ['Petite fenêtre', () => invSmall({ rows: INV })],
  F: ['Petite fenêtre, liste longue', () => invSmall({ rows: INV_LONG, h: 142 })],
};

/* ── v2: Synthèse, placements counted in the assets ── */
P.networth = () => shell('networth', 'Synthèse', `<span class="btn">${I('plus', 's14')}Nouveau bien</span>`, `
  <div class="row" style="gap:28px;align-items:flex-end">
    <div class="col" style="gap:6px"><span class="t2 sm">Actif</span><span class="fig">571 035,00 €</span><span class="t3 sm">Comptes 24 300,00 € · Placements 54 235,00 € · Biens 492 500,00 €</span></div><span class="fig t3">−</span>
    <div class="col" style="gap:6px"><span class="t2 sm">Passif</span><span class="fig">234 129,21 €</span><span class="t3 sm">2 crédits, capital restant dû</span></div><span class="fig t3">=</span>
    <div class="col" style="gap:4px"><span class="t2 sm">Patrimoine net</span><span class="fig xl">336 905,79 €</span><span class="st pos">${I('trending-up')}0,6 %<span class="t3">vs avril</span></span></div></div>
  <div class="hr"></div>
  <div style="display:grid;grid-template-columns:440px 1fr;gap:48px"><div class="col" style="gap:12px"><span class="h">Composition de l’actif</span>
    <div class="row" style="gap:2px;height:8px">${[['c1', 73.6], ['c3', 12.7], ['c6', 9.5], ['c2', 2.2], ['c4', 2.1]].map(([c, w]) => `<div style="height:100%;flex:${w};background:var(--${c});border-radius:2px"></div>`).join('')}</div>
    <table>${[['c1', 'Résidence principale', '73,6 %', '420 000,00 €'], ['c3', 'Locatif, part détenue', '12,7 %', '72 500,00 €'], ['c6', 'Placements', '9,5 %', '54 235,00 €'], ['c2', 'Livret A', '2,2 %', '12 500,00 €'], ['c4', 'Comptes courants', '2,1 %', '11 800,00 €']].map(r => `<tr><td><span class="cat" style="color:var(--tx)"><span class="dot" style="--c:var(--${r[0]})"></span>${r[1]}</span></td><td class="c t3">${r[2]}</td><td class="n">${r[3]}</td></tr>`).join('')}</table></div>
  <div class="col" style="gap:12px"><div class="row"><span class="h">Patrimoine net</span><span class="t3 sm">juin 2025 – mai 2026</span><span class="sp"></span><span class="seg"><span>Tout</span><span>3 ans</span><span class="on">12 mois</span></span></div>
    ${line([314.2, 316.0, 317.1, 319.4, 321.0, 323.2, 325.9, 328.4, 329.9, 332.3, 334.9, 336.9], M12, { w: 720, h: 230, min: 305, max: 345, ticks: [[345, '345 k€'], [325, '325 k€'], [305, '305 k€']], label: 'Patrimoine net sur 12 mois' })}</div></div>
  <div class="hr"></div>
  <div class="g2"><div class="col" style="gap:8px"><div class="row"><span class="h">Biens</span><span class="t3">2</span></div><table><tr><th>Bien</th><th>Nature</th><th class="c">Quote-part</th><th class="n">Valeur détenue</th></tr>
    <tr><td>Appartement Lyon 3e</td><td class="t2">Résidence principale</td><td class="c t2">100 %</td><td class="n">420 000,00 €</td></tr><tr><td>Studio Villeurbanne</td><td class="t2">Locatif</td><td class="c t2">50 %</td><td class="n">72 500,00 €</td></tr></table></div>
  <div class="col" style="gap:8px"><span class="h">À savoir</span><span class="note">${I('chart-line', 's14')}Les placements comptent pour leur dernière valeur saisie. Entre deux saisies, la courbe reste plate.</span><span class="note">${I('flag', 's14')}Les objectifs réservent de l’argent déjà présent sur un compte. Ils ne sont pas comptés une seconde fois.</span><span class="note">${I('info', 's14')}Les biens restent à leur valeur déclarée.</span></div></div>`);

/* ── v2: Paramètres, the five sections ── */
/* Établissements: every name and logo below is invented. */
const LG = {
  rivage: '<rect width="32" height="32" fill="#0f5c63"/><path d="M5 19c4-5 7-5 11 0s7 5 11 0M5 13c4-5 7-5 11 0s7 5 11 0" fill="none" stroke="#e9f3ee" stroke-width="2.6" stroke-linecap="round"/>',
  cassiopee: '<rect width="32" height="32" fill="#f4e7c8"/><path d="M5 11l6 10 5-8 5 8 6-11" fill="none" stroke="#7a2e1d" stroke-width="2.6" stroke-linejoin="round" stroke-linecap="round"/>',
  montclar: '<rect width="32" height="32" fill="#3b2f63"/><path d="M4 25 13 9l5 8 3-4 7 12z" fill="#f0c9a8"/>',
};
const logo = (k, c = '') => `<span class="mg ${c}" style="overflow:hidden"><svg viewBox="0 0 32 32" width="100%" height="100%" role="img" aria-label="Logo">${LG[k]}</svg></span>`;
const INST = [
  ['Banque Montclar', 'BM', 'montclar', '1 compte · 1 placement'],
  ['Caisse Cassiopée', 'CC', 'cassiopee', '1 compte · 1 crédit'],
  ['Caisse Locale d’Épargne', 'CL', '', '1 compte'],
  ['Crédit Rivage', 'CR', 'rivage', '1 compte · 1 crédit'],
  ['Horizon Patrimoine', 'HP', '', '1 placement'],
  ['Novatech Épargne', 'NÉ', '', '1 placement'],
];
const instRow = ([n, m, k, use]) => `<div class="row" style="padding:14px 0;border-top:1px solid var(--line);gap:12px">
  ${k ? logo(k, 'lg') : mg(m, 'lg')}<div class="col" style="flex:1;gap:2px"><span style="font-weight:500">${n}</span><span class="t3 sm">${use}</span></div>${B('Modifier')}</div>`;
const SROW = (t, d, r) => `<div class="row" style="padding:14px 0;border-top:1px solid var(--line);gap:24px;align-items:flex-start"><div class="col" style="width:300px;gap:2px"><span style="font-weight:500">${t}</span><span class="t3 sm">${d}</span></div><div class="col" style="flex:1;gap:8px;align-items:flex-start">${r}</div></div>`;
const SH = (t, first) => `<span class="h" style="font-size:16px;padding:${first ? 0 : 28}px 0 12px">${t}</span>`;
const setPanel = (on, body) => shell('settings', 'Paramètres', '', `
  <div style="display:grid;grid-template-columns:200px 1fr;height:100%"><div class="col" style="border-right:1px solid var(--line);padding:16px 8px;gap:2px">${[['Profil', 'user'], ['Préférences', 'sliders-horizontal'], ['Établissements', 'landmark'], ['Données', 'database'], ['À propos', 'info']].map(([s, ic], i) => `<div class="nav ${i === on ? 'on' : ''}">${I(ic)}${s}</div>`).join('')}</div>
  <div class="col" style="padding:24px 40px;max-width:900px">${body}</div></div>`, { flush: 1 });
P.settings = {
  A: ['Profil', () => setPanel(0, `${SH('Profil', 1)}
    ${SROW('Avatar', 'Un monogramme, une pastille de couleur ou une photo. La photo reste sur cet ordinateur.', `<div class="row" style="gap:12px"><span class="av" style="width:48px;height:48px;font-size:16px;border-width:2px;border-color:var(--ac)">CD</span>${['c1', 'c3', 'c5', 'c4', 'c6'].map(c => `<span style="width:32px;height:32px;border-radius:50%;background:var(--${c})"></span>`).join('')}</div><div class="row"><span class="btn">${I('image', 's14')}Choisir une photo</span></div>`)}
    ${SROW('Nom d’utilisateur', 'Vous pouvez vous connecter avec ce nom ou avec votre e-mail.', `<div class="row"><span>Camille Dubois</span><span class="btn">Modifier</span></div>`)}
    ${SROW('Adresse e-mail', 'Sert uniquement à vous connecter. Bastide n’envoie aucun message.', `<span class="t2">camille.dubois@proton.me</span>`)}
    ${SH('Sécurité')}
    ${SROW('Mot de passe', 'Au moins 12 caractères. Il protège l’accès à vos données sur cet ordinateur.', `<span class="btn">Changer le mot de passe</span>`)}
    ${SROW('Code de récupération', 'Permet de réinitialiser votre mot de passe si vous l’oubliez. En générer un nouveau invalide l’ancien.', `<span class="btn">Générer un nouveau code</span>`)}
    ${SH('Session')}
    ${SROW('Se déconnecter', 'Vos données restent sur cet ordinateur, protégées par votre mot de passe.', `<span class="btn">${I('log-out', 's14')}Se déconnecter</span>`)}`)],
  B: ['Préférences', () => setPanel(1, `${SH('Affichage', 1)}
    ${SROW('Thème', 'Sombre, clair, ou celui de votre système.', `<span class="seg"><span class="on">Système</span><span>Sombre</span><span>Clair</span></span>`)}
    ${SROW('Langue', 'S’applique immédiatement à toute l’interface.', `<span class="seg"><span class="on">Français</span><span>English</span></span>`)}
    ${SROW('Formats', 'Dates et montants suivent la langue choisie.', `<dl class="kv" style="gap:6px 32px"><dt>Date</dt><dd style="text-align:left">14 mai 2026 · 14/05/2026</dd><dt>Montant</dt><dd style="text-align:left">−1 234,56 €</dd></dl>`)}
    ${SROW('Barre latérale', 'Réduite, elle ne garde que les icônes.', `<span class="seg"><span class="on">Étendue</span><span>Réduite</span></span>`)}
    ${SH('Argent')}
    ${SROW('Devise', 'Choisie à l’inscription et appliquée à tous vos comptes. Elle ne peut pas être modifiée dans cette version.', `<span class="row t2">${I('lock', 's14')}EUR, euro (€)</span>`)}
    ${SROW('Objectif de taux d’épargne', 'Le repère affiché sur le tableau de bord.', `<div class="row" style="width:320px"><div class="range" style="flex:1"><i style="width:50%"></i><b style="left:50%"></b></div><span style="width:40px;text-align:right">20 %</span></div>`)}
    ${SROW('Revenu déclaré', 'Sert au taux d’endettement des panneaux Crédits et Simulateur. Sans lui, Bastide prend le revenu médian constaté.', `<div class="row"><span class="inp r" style="width:140px">4 600,00<span class="u">EUR</span></span><span class="t3 sm">par mois</span></div>`)}`)],
  C: ['Données', () => setPanel(3, `${SH('IA locale', 1)}
    ${SROW('Catégorisation par IA', 'Les libellés de vos opérations sont envoyés à un modèle qui s’exécute sur cet ordinateur. Rien ne quitte votre machine.', `<span class="tog on"></span>`)}
    ${SROW('Moteur', 'Adresse locale uniquement : 127.0.0.1 ou localhost.', `<div class="row" style="width:100%"><span class="inp mono" style="flex:1.3">http://127.0.0.1:11434/v1</span><span class="sel mono" style="flex:1;height:32px">gemma3n:e4b<span class="sp"></span>${I('chevron-down', 's14')}</span><span class="btn" style="height:32px">Tester</span></div><span class="st pos">${I('check')}<span>Connecté</span><span class="t3">· 3 modèles disponibles</span></span>`)}
    ${SROW('Seuil de confiance', 'En dessous, l’opération vous est proposée pour vérification au lieu d’être classée.', `<div class="row" style="width:320px"><div class="range" style="flex:1"><i style="width:80%"></i><b style="left:80%"></b></div><span style="width:40px;text-align:right">80 %</span></div>`)}
    ${SH('Sauvegarde')}
    ${SROW('Exporter toutes les données', 'Un fichier .bastide, non chiffré, avec tout votre historique. Conservez-le en lieu sûr.', `<span class="btn pri">${I('download', 's14')}Exporter</span><span class="t3 sm">Dernière sauvegarde le 11 mai 2026 à 14:32</span>`)}
    ${SROW('Restaurer une sauvegarde', 'Remplace toutes les données actuelles, après confirmation.', `<span class="btn">${I('upload', 's14')}Importer un fichier</span>`)}
    ${SH('Réinitialisation')}
    ${SROW('Réinitialiser la base de données', 'Supprime opérations, comptes, règles, catégories personnalisées, objectifs, abonnements, crédits, biens, placements et simulations de ce profil. Les sauvegardes exportées ne sont pas touchées.', `<span class="btn danger">${I('trash-2', 's14')}Réinitialiser…</span>`)}`)],
  D: ['À propos', () => setPanel(4, `<div class="row tex" style="gap:14px;padding:20px;margin-bottom:8px;border:1px solid var(--line);border-radius:var(--r-box)"><span style="width:44px;height:44px;display:block">${MARK.replace('<svg ', '<svg width="44" height="44" ')}</span><div class="col"><span class="h" style="font-size:16px">Bastide</span><span class="t2">Version 0.1.3 · Windows</span></div></div>
    ${SROW('Mises à jour', 'Une fois par jour au plus, Bastide demande à GitHub le numéro de la dernière version publiée. Rien d’autre n’est envoyé, et rien n’est installé sans vous.', `<div class="row"><span class="tog on"></span>Me prévenir d’une nouvelle version</div><span class="st t2">${I('check')}Vous utilisez la dernière version.</span><span class="btn">Vérifier maintenant</span>`)}
    ${SROW('Confidentialité', 'Ce que Bastide fait de vos données.', `<span>Toutes vos données restent sur cet ordinateur. Bastide ne se connecte à aucune banque et n’envoie rien sur Internet, hormis la vérification des mises à jour si vous l’activez.</span>`)}
    ${SROW('Emplacement des données', 'Le fichier qui contient tout votre historique.', `<span class="mono t2">C:\\Users\\camille\\AppData\\Roaming\\Bastide\\bastide.db</span><span class="btn">${I('folder-open', 's14')}Ouvrir le dossier</span>`)}
    ${SROW('Licence', 'Bastide est un logiciel libre. Son nom et son logo ne sont pas couverts par la licence.', `<span>GNU Affero General Public License v3.0</span><div class="row"><span class="btn">${I('external-link', 's14')}Code source</span><span class="btn">Guide d’installation</span></div>`)}
    ${SROW('Crédits', 'Les composants tiers fournis avec l’application.', `<dl class="kv" style="gap:6px 32px"><dt>Icônes</dt><dd style="text-align:left">Lucide, licence ISC</dd><dt>Police</dt><dd style="text-align:left">Geist, licence SIL OFL</dd></dl><span class="btn ghost" style="padding:0">Toutes les licences</span>`)}`)],
  E: ['Établissements', () => setPanel(2, `${SH('Établissements', 1)}
    <div style="padding-bottom:16px">${note('lock', 'Bastide ne fournit aucun logo et n’en cherche aucun. Ceux que vous ajoutez restent sur cet ordinateur.')}</div>${INST.map(instRow).join('')}`)],
};

/* ── v3: logo candidates ── */
const GLYPHS = {
  plan: ['Plan', (fg, ac) => [4.5, 10, 15.5].flatMap((y, r) => [4.5, 10, 15.5].map((x, c) => `<rect x="${x}" y="${y}" width="4" height="4" rx=".8" fill="${r === 1 && c === 1 ? ac : fg}"/>`)).join('')],
  couverts: ['Couverts', (fg, ac) => `<path fill="${fg}" fill-rule="evenodd" d="M3 5.5h18v1.7H3zM4 8.4h16v10.1H4zM5.2 18.5v-5a1.8 1.8 0 0 1 3.6 0v5zM10.2 18.5v-5a1.8 1.8 0 0 1 3.6 0v5zM15.2 18.5v-5a1.8 1.8 0 0 1 3.6 0v5z"/><path fill="${ac}" d="M10.2 18.5v-5a1.8 1.8 0 0 1 3.6 0v5z"/>`],
  maison: ['Maison', (fg, ac) => `<path fill="${fg}" fill-rule="evenodd" d="M2.4 11.1 12 4.8l9.6 6.3-.95 1.45L19 11.5V19H5v-7.5l-1.65 1.05zM10 19v-3.6a2 2 0 0 1 4 0V19z"/><path fill="${ac}" d="M10 19v-3.6a2 2 0 0 1 4 0V19z"/>`],
  creneaux: ['Créneaux', (fg, ac) => `<path fill="${fg}" d="M3 21V14H5V16H7V14H9V9H11V11H13V9H14.4V21Z"/><path fill="${ac}" d="M15.6 21V4H17V6H19V4H21V21Z"/>`],
  porte: ['Porte', (fg, ac) => `<path fill="${fg}" fill-rule="evenodd" d="M4.5 19.5V6h3v2.2h3V6h3v2.2h3V6h3v13.5zM9.4 19.5v-5.2a2.6 2.6 0 0 1 5.2 0v5.2z"/><path fill="${ac}" d="M9.4 19.5v-5.2a2.6 2.6 0 0 1 5.2 0v5.2z"/>`],
  lettre: ['Lettre B', (fg, ac) => `<path fill="${fg}" fill-rule="evenodd" d="M6 4.5h7a4 4 0 0 1 2.9 6.75A4.4 4.4 0 0 1 13.6 19.5H6zM9.2 7.5h3.5a1.45 1.45 0 0 1 0 2.9H9.2zM9.2 13.1h4.1a1.75 1.75 0 0 1 0 3.5H9.2z"/><path fill="${ac}" d="M9.2 13.1h4.1a1.75 1.75 0 0 1 0 3.5H9.2z"/>`],
  volets: ['Volets', (fg, ac) => `<path fill="${fg}" d="M4 6.2a1 1 0 0 1 1-1h3.4v14.3H5a1 1 0 0 1-1-1zM15.6 5.2H19a1 1 0 0 1 1 1v12.3a1 1 0 0 1-1 1h-3.4z"/><path fill="${ac}" d="M9.8 19.5V8.2a2.2 2.2 0 0 1 4.4 0v11.3z"/>`],
  voute: ['Clé de voûte', (fg, ac) => `<path fill="${fg}" d="M4.2 19.5v-6.8a7.8 7.8 0 0 1 5.3-7.4l1 3.4a4.2 4.2 0 0 0-2.7 4v6.8zM19.8 19.5v-6.8a7.8 7.8 0 0 0-5.3-7.4l-1 3.4a4.2 4.2 0 0 1 2.7 4v6.8z"/><path fill="${ac}" d="M10.4 4.6h3.2l-1 3.9h-1.2z"/>`],
};
const markSvg = (id, bg = 'var(--btn)', fg = 'var(--btn-on)', ac = 'var(--ac)', size = '') => `<svg ${size ? `width="${size}" height="${size}" ` : ''}viewBox="0 0 24 24" aria-hidden="true"><rect width="24" height="24" rx="5.3" fill="${bg}"/>${GLYPHS[id][1](fg, ac)}</svg>`;
const LOGO_TXT = {
  plan: ['Le plan en damier d’une bastide, ville neuve du Sud-Ouest : des îlots réguliers autour d’une place centrale. La place, seule case en couleur, est ce qui reste chez vous. La grille évoque aussi un registre.', 'Le plus abstrait des huit : sans le nom à côté, on peut y lire une simple grille.'],
  couverts: ['Les couverts, la galerie d’arcades qui borde la place d’une bastide. Trois arches sous un linteau : un abri, et un rythme régulier comme des mois.', 'Proche du pictogramme « banque » à colonnes ; à 16 px les arches se resserrent.'],
  maison: ['La bastide provençale : une maison de campagne large, au toit à faible pente, avec sa porte cintrée. Dit « chez vous » sans détour.', 'Une maison est le signe le plus courant qui soit ; il se distingue surtout par ses proportions basses.'],
  porte: ['La porte fortifiée par laquelle on entre dans une bastide : un mur crénelé, une ouverture cintrée. La porte en couleur est l’accès à vos comptes, que vous seul ouvrez.', 'Les créneaux tirent vers le château fort ; à 16 px ils se lisent comme de simples dents.'],
  lettre: ['L’initiale, construite comme une façade : un fût droit et deux travées. La travée basse, en couleur, reprend l’arche des couverts.', 'Un monogramme dit le nom, pas l’idée. C’est le plus sûr en petite taille et le moins parlant.'],
  volets: ['La fenêtre d’une maison provençale, volets ouverts : la lumière au centre, en couleur. Ce qui est à l’intérieur vous appartient.', 'Trois formes verticales : sans le nom, on peut y voir des colonnes ou un graphique.'],
  voute: ['Une arche et sa clé de voûte, la pierre qui tient tout l’ouvrage. La clé en couleur est l’épargne : la pièce qui fait tenir le reste.', 'Une arche seule peut évoquer un pont ou un aimant ; la clé est petite à 16 px.'],
  creneaux: ['Le signe actuel, simplement mis à plat : des créneaux qui montent comme un graphique. Garde la continuité avec l’icône déjà installée.', 'Tient plus du château fort que de la bastide, et le graphique en barres est un lieu commun des applications de finance.'],
};
P.logos = (theme) => `<div class="app sys" data-theme="${theme}" data-accent="encre">
  <h2>Le signe : Plan</h2>
  <p>« Bastide » désigne deux choses : dans le Sud-Ouest, une ville neuve médiévale au plan en damier autour d’une place à arcades ; en Provence, une maison de campagne. Les deux disent ce que fait l’application : vos comptes restent à l’abri, chez vous. Le signe retenu est le plan en damier, avec la place centrale au bleu d’accent.</p>
  ${['plan'].map(id => `<div class="row" style="gap:32px;padding:24px 0;border-top:1px solid var(--line);align-items:flex-start">
    <div class="row" style="gap:12px">${markSvg(id, '#17181a', '#ffffff', '#7fa6ff', 96)}<span style="border:1px solid var(--line2);border-radius:22px;display:block;height:96px">${markSvg(id, '#ffffff', '#17181a', '#2b5cd0', 96)}</span></div>
    <div class="col" style="gap:14px;width:230px"><div class="row" style="gap:10px;align-items:flex-end">${[32, 20, 16].map(s => markSvg(id, undefined, undefined, undefined, s)).join('')}<span class="t3 xs">32 · 20 · 16 px</span></div>
      <div class="row" style="gap:10px;font:600 22px var(--f);letter-spacing:-.02em">${markSvg(id, undefined, undefined, undefined, 30)}Bastide</div></div>
    <div class="col" style="gap:8px;flex:1"><span class="h" style="font-size:16px">${GLYPHS[id][0]}${id === 'plan' ? '' : ''}</span><span style="max-width:62ch">${LOGO_TXT[id][0]}</span><span class="note" style="max-width:62ch">${I('triangle-alert', 's14')}${LOGO_TXT[id][1]}</span></div></div>`).join('')}
  <h2>Le nom</h2>
  <p>Geist 600, interlettrage resserré, capitale initiale. Le signe est une tuile à l’encre, sans dégradé. Seule la place centrale prend le bleu d’accent. En petit (barre des tâches, 16 px), la tuile seule.</p>
  </div>`;

/* ── v3: textures ── */
const emptySpec = `<div class="col tex-fade" style="height:260px;align-items:center;justify-content:center;gap:10px;position:relative"><span class="h" style="font-size:16px;position:relative">Aucune donnée pour ce mois</span><span class="t2" style="position:relative;max-width:44ch;text-align:center">Importez un relevé OFX ou QFX pour voir vos revenus, vos dépenses et votre taux d’épargne.</span><span class="btn pri" style="position:relative">Aller aux imports</span></div>`;
const texSpec = (theme, tex) => `<div class="app" data-theme="${theme}" data-accent="encre" data-tex="${tex}" style="padding:0!important;overflow:hidden">
  <div style="display:grid;grid-template-columns:190px 1fr"><div class="rail" style="padding:12px 8px;min-height:260px"><div class="brand">${MARK}Bastide</div><div class="nav on">${I('layout-dashboard')}Tableau de bord</div><div class="nav">${I('wallet')}Comptes</div><div class="grow"></div><div class="local">${I('lock', 's14')}Données locales</div></div>${emptySpec}</div></div>`;
const goalSpec = (t, tex) => `<div class="app" data-theme="${t}" data-accent="encre" data-tex="${tex}" style="padding:0!important;overflow:hidden;background:var(--rail)"><div class="tex" style="height:120px;position:relative;border-bottom:1px solid var(--line)"><span class="btn" style="position:absolute;right:12px;top:12px">${I('image-plus', 's14')}Ajouter une image</span><div style="position:absolute;left:24px;bottom:14px" class="col"><span style="font:600 18px var(--f)">Fonds d’urgence</span><span class="t2 sm">Sans échéance</span></div></div><div class="col" style="padding:18px 24px;gap:12px"><div class="row" style="align-items:baseline"><span class="fig">6 400,00 €</span><span class="t2">sur 10 000,00 €</span><span class="sp"></span><span class="h">64 %</span></div>${meter(64)}</div></div>`;
const TEXS = [['tomettes', 'Tomettes', 'Le carreau hexagonal en terre cuite des sols de Provence. Le plus reconnaissable des trois, et le plus présent : un nid d’abeilles se remarque.'],
  ['tuiles', 'Tuiles', 'Les rangs de tuiles canal d’un toit provençal, vus de face. Plus doux et plus horizontal ; il suggère l’abri, le toit au-dessus des comptes.'],
  ['damier', 'Damier', 'Les îlots du plan d’une bastide, la même grille que le logo « Plan ». Le plus discret et le plus cohérent si ce logo est retenu ; le moins singulier sinon.']];
P.textures = (theme) => `<div class="app sys" data-theme="${theme}" data-accent="encre" data-tex="${S.tex === 'off' ? 'tomettes' : S.tex}">
  <h2>La matière : tomettes</h2>
  <p>Un motif au trait fin, à faible opacité : net sur un écran, valable dans les deux thèmes, et tiré du monde d’une bastide.</p>
  <p>La règle ne change pas : la matière habite les vides, jamais les chiffres. Elle ne passe ni derrière une table, ni derrière un graphique, ni dans un volet d’inspection.</p>
  ${TEXS.slice(0, 1).map(([id, n, d]) => `<div class="row" style="align-items:baseline;gap:12px;margin:28px 0 10px"><span class="h" style="font-size:16px">${n}</span><span class="t2" style="max-width:90ch">${d}</span></div><div class="pair">${texSpec('dark', id)}${texSpec('light', id)}</div>`).join('')}
  <h2>Où elle a sa place</h2>
  <table style="max-width:1000px"><tr><th>Endroit</th><th>Pourquoi</th><th>Comment</th></tr>
    ${[['Connexion et inscription', 'Le plus grand vide de l’application, et le premier écran vu.', 'Plein cadre, effacée en halo derrière le formulaire.'],
      ['États vides', 'Un panneau sans donnée est une page blanche ; la matière dit que c’est voulu.', 'Derrière la phrase et le bouton, effacée vers les bords.'],
      ['Bas de la barre latérale', 'L’espace entre le menu et « Données locales » ne sert à rien d’autre.', 'Fondue en haut et en bas, jamais sous un libellé.'],
      ['Objectif sans image', 'Le bandeau garde sa hauteur même sans photo.', 'La matière à la place de l’image, avec « Ajouter une image ».'],
      ['À propos', 'Le seul écran où l’application parle d’elle-même.', 'Bandeau derrière le logo et la version.']].map(r => `<tr><td style="font-weight:500">${r[0]}</td><td class="t2 wrap">${r[1]}</td><td class="t2 wrap">${r[2]}</td></tr>`).join('')}</table>
  <h2>Objectif sans image</h2>
  <div class="pair">${['dark', 'light'].map(t => goalSpec(t, 'tomettes')).join('')}</div>
  <h2>Une matière utile : la hachure</h2>
  <p>Dans les graphiques, une hachure marque ce qui n’est pas encore un fait : le mois en cours, une valeur de placement entre deux saisies, une projection. Elle remplace le contour en pointillés, se lit sans la couleur.</p>
  <div style="max-width:640px">${savChart(620, 200)}</div>
  <h2>Ce que je laisse de côté</h2>
  <p>Le grain photographique et le bruit sur toute la fenêtre : c’est l’effet retiré dans SLOP.md, et il salit les aplats. Les textures de papier ou de pierre en image : elles pèsent, vieillissent mal et ne suivent pas les deux thèmes.</p>
  </div>`;

/* ── v5: installer splash, 560 × 320 like frontend/windows/installer/splash.png ── */
const HEX = (stroke, op) => `<pattern id="tm${op}" width="24.25" height="42" patternUnits="userSpaceOnUse"><path d="M0 7 12.125 0l12.125 7M0 7v14M24.25 7v14M0 21l12.125 7 12.125-7M12.125 28v14" fill="none" stroke="${stroke}" stroke-opacity="${op}"/></pattern>`;
const splashSvg = (dark, pct = 62, w = 560) => {
  const c = dark ? { bg: '#111214', tx: '#ecedef', t2: '#a3a7ae', tile: '#ecedef', on: '#111214', ac: '#7fa6ff', tr: '#25272b', st: '#fff' } : { bg: '#ffffff', tx: '#17181a', t2: '#5a5e65', tile: '#17181a', on: '#ffffff', ac: '#2b5cd0', tr: '#e6e7e9', st: '#000' };
  const k = dark ? 'd' : 'l';
  return `<svg width="${w}" viewBox="0 0 560 320" role="img" aria-label="Écran d’installation de Bastide" style="display:block;border-radius:${w > 560 ? 0 : 0}px">
    <defs>${HEX(c.st, dark ? '.09' : '.08').replace('id="tm', 'id="tm' + k)}<radialGradient id="fd${k}" cx="50%" cy="46%" r="62%"><stop offset=".28" stop-color="${c.bg}"/><stop offset="1" stop-color="${c.bg}" stop-opacity="0"/></radialGradient></defs>
    <rect width="560" height="320" fill="${c.bg}"/><rect width="560" height="320" fill="url(#tm${k}${dark ? '.09' : '.08'})"/><rect width="560" height="320" fill="url(#fd${k})"/>
    <g transform="translate(248 84) scale(2.667)"><rect width="24" height="24" rx="5.3" fill="${c.tile}"/>${GLYPHS.plan[1](c.on, c.ac)}</g>
    <text x="280" y="190" text-anchor="middle" style="font:600 26px Geist,system-ui,sans-serif;letter-spacing:-.02em" fill="${c.tx}">Bastide</text>
    <text x="280" y="216" text-anchor="middle" style="font:400 13px Geist,system-ui,sans-serif" fill="${c.t2}">Vos données restent sur cet ordinateur.</text>
    <rect y="308" width="560" height="12" fill="${c.tr}"/><rect y="308" width="${5.6 * pct}" height="12" fill="${c.ac}"/></svg>`;
};
P.splash = (theme) => `<div class="app sys" data-theme="${theme}" data-accent="encre">
  <h2>Écran d’installation</h2>
  <p>L’installeur Windows (Velopack) affiche une image fixe de <b>560 × 320 px</b>, à l’échelle de l’écran, pendant qu’il copie l’application. Il dessine lui-même la progression : une bande de 12 px sur le bord bas de l’image. L’image ne peut donc porter ni texte qui change ni animation.</p>
  <div class="row" style="gap:32px;align-items:flex-start;flex-wrap:wrap">
    <div class="col" style="gap:8px"><div style="box-shadow:var(--shadow);border:1px solid var(--line2)">${splashSvg(true)}</div><span class="h">Sombre · recommandé</span><span class="t2 sm" style="max-width:560px">Le thème de référence. La bande de progression est au bleu d’accent sombre, #7FA6FF.</span></div>
    <div class="col" style="gap:8px"><div style="box-shadow:var(--shadow);border:1px solid var(--line2)">${splashSvg(false)}</div><span class="h">Clair · variante</span><span class="t2 sm" style="max-width:560px">Même composition. Bande de progression #2B5CD0. Une seule des deux images est livrée.</span></div></div>
  <h2>Composition</h2>
  <table style="max-width:1000px"><tr><th>Élément</th><th>Valeur</th></tr>
  ${[['Format', 'PNG 560 × 320 px, source SVG à côté (frontend/windows/installer/splash.svg), sans transparence'],
    ['Fond', 'Fond du thème (#111214), tomettes à 9 % d’opacité, effacées par un halo centré derrière le signe'],
    ['Signe', 'Plan, tuile de 64 px, centrée, bord haut à 84 px'],
    ['Nom', '« Bastide », Geist 600, 26 px, interlettrage −0,02 em, ligne de base à 190 px'],
    ['Phrase', '« Vos données restent sur cet ordinateur. », Geist 400, 13 px, ton secondaire, ligne de base à 216 px ; la seule phrase, identique dans toutes les langues de l’installeur faute de traduction possible'],
    ['Zone réservée', 'Les 12 px du bas : piste #25272B dans l’image, remplissage dessiné par l’installeur (--splashProgressColor #7FA6FF)'],
    ['Interdits', 'Dégradé, halo coloré, numéro de version, slogan, texte « Installation… » (l’installeur ne le traduit pas)']].map(r => `<tr><td style="font-weight:500;width:160px">${r[0]}</td><td class="t2 wrap">${r[1]}</td></tr>`).join('')}</table>
  <h2>Progression</h2>
  <div class="row" style="gap:24px;flex-wrap:wrap">${[8, 40, 100].map(n => `<div class="col" style="gap:6px"><div style="border:1px solid var(--line2)">${splashSvg(true, n, 280)}</div><span class="t3 sm">${n} %</span></div>`).join('')}</div>
  <h2>Au lancement de l’application</h2>
  <p>L’écran de démarrage de l’application (attente du moteur local) reprend la même composition dans la fenêtre : signe, nom, phrase, sur tomettes. La bande est remplacée par une ligne d’état sous la phrase (« Démarrage du moteur local… »), car là le texte peut être traduit.</p>
  </div>`;

/* ── design system page ── */
function sample() {
  return `<div class="col" style="gap:18px">
    <div class="row" style="gap:32px;align-items:flex-end"><div class="col" style="gap:8px;width:240px"><span class="t2 sm">Taux d’épargne</span><span class="fig xl">22,3 %</span><div style="padding-top:18px">${meter(55.75, 50, 'objectif 20 %')}</div></div>
      <div class="col" style="gap:6px"><span class="t2 sm">Net</span><span class="fig pos">+635,65 €</span><span class="st neg">${I('trending-down')}6,1 %<span class="t3">vs avril</span></span></div></div>
    <div class="row"><span class="btn pri">${I('plus', 's14')}Nouvel objectif</span><span class="btn">Modifier</span><span class="btn ghost">Annuler</span><span class="btn danger">Réinitialiser…</span><span class="seg"><span class="on">12 mois</span><span>Tout</span></span><span class="tog on"></span><span class="chk on">${I('check')}</span></div>
    <div class="row"><span class="inp r focus" style="width:200px">320 000,00<span class="u">EUR</span></span><span class="sel">Toutes les catégories${I('chevron-down', 's14')}</span><span class="inp search">${I('search', 's14')}Rechercher<kbd>Ctrl K</kbd></span></div>
    <table><tr><th>Opération</th><th>Catégorie</th><th class="n">Montant</th></tr>
      <tr><td><span class="row">${mg('CA')}Carrefour</span></td><td>${catG('Alimentation', 'Courses')}</td><td class="n">${amt('−86,42 €')}</td></tr>
      <tr class="cur"><td><span class="row">${mg('NV')}Salaire Novatech SARL</span></td><td>${catG('Revenus', 'Salaire')}</td><td class="n">${amt('+2 850,00 €')}</td></tr>
      <tr><td><span class="row">${mg('?')}<span class="mono">CB NOVATECH SAS 12/05</span></span></td><td>${cat(null)}</td><td class="n">${amt('−49,90 €')}</td></tr></table>
    <div class="row"><span class="st pos">${I('check')}Objectif atteint</span><span class="st warn">${I('triangle-alert')}Au-dessus du repère</span><span class="st neg">${I('circle-x')}Échec</span><span class="st t2">${I('lock')}Données locales</span></div>
    <div style="max-width:420px">${savChart(420, 150)}</div></div>`;
}
P.system = (theme, accent) => {
  const sw = (list) => `<div class="sw">${list.map(([v, n]) => `<div><i style="background:var(--${v})"></i>${n}<br><span class="t3 mono">--${v}</span></div>`).join('')}</div>`;
  return `<div class="app sys" data-theme="${theme}" data-accent="${accent}">
  <h2>Principes</h2>
  <p>Trois références fixent le niveau : la densité et la discipline de Linear et Raycast, le calme de Things, les chiffres assurés de Mercury et Qonto. Le système ne fournit que quatre choses : une typographie, une palette, une densité et un geste propre à Bastide.</p>
  <p><b>Le geste : le repère.</b> Bastide compare sans cesse une valeur à une référence : le taux d’épargne à son objectif, le taux d’endettement au repère HCSF de 35 %, un objectif à sa cible, un crédit à son capital. Une seule forme le dit partout : une barre fine et un trait vertical étiqueté. Elle remplace les anneaux, les jauges teintées et les cartes « héros ».</p>
  <p><b>Ce qui disparaît :</b> dégradés, halos, grain, liseré lumineux, cartes teintées, pastilles, plaques d’icône, majuscules espacées, Space Grotesk. <b>Ce qui reste :</b> Geist, Lucide, les montants signés en chiffres tabulaires, les monogrammes.</p>
  <h2>Deux thèmes, même structure</h2>
  <p>Sombre : graphite neutre, pour le soir à la maison. Clair : blanc et gris froid, pour la journée près d’une fenêtre. Le thème suit le réglage du système et se change dans Paramètres. Chaque couleur est choisie pour son thème, pas inversée.</p>
  <div class="pair"><div class="app" data-theme="dark" data-accent="${accent}">${sample()}</div><div class="app" data-theme="light" data-accent="${accent}">${sample()}</div></div>
  <h2>Surfaces et encres (thème affiché)</h2>
  ${sw([['bg', 'Fond'], ['rail', 'Barre latérale, volets'], ['surface', 'Popover, carte'], ['hover', 'Survol, sélection neutre'], ['line', 'Filet'], ['line2', 'Bord de contrôle'], ['tx', 'Texte'], ['tx2', 'Texte secondaire']])}
  <h2>Accent et sens</h2>
  <p>Accent retenu : <b>encre + bleu</b>. Les boutons principaux sont à l’encre, le bleu sert la sélection, les liens, le focus et les barres. Vert et rouge sont réservés au signe de l’argent, l’ambre à ce qui mérite un regard.</p>
  ${sw([['btn', 'Bouton principal'], ['ac', 'Accent'], ['pos', 'Entrée, atteint'], ['neg', 'Sortie, échec'], ['warn', 'À regarder'], ['tx3', 'Texte discret']])}
  <h2>Catégories</h2>
  <p>Six teintes fixes dans cet ordre, plus un gris pour « Autres ». Une teinte suit sa catégorie partout, toujours à côté de son nom.</p>
  ${sw([['c1', 'Logement'], ['c2', 'Alimentation'], ['c3', 'Transport'], ['c4', 'Abonnements'], ['c5', 'Loisirs'], ['c6', 'Santé'], ['c0', 'Autres']])}
  <h2>Typographie</h2>
  <p>Geist seul, trois graisses (400, 500, 600). Geist Mono pour les libellés bruts de la banque, les motifs de règle et les adresses. Six tailles.</p>
  <div class="col" style="gap:10px"><span class="fig xl">40 · 22,3 % <span class="t3 sm" style="letter-spacing:0;font-weight:400">chiffre principal du panneau, 600</span></span><span class="fig">28 · +2 850,00 € <span class="t3 sm" style="letter-spacing:0;font-weight:400">chiffres secondaires, 600</span></span><span class="fig md">20 · 234 129,21 € <span class="t3 sm" style="font-weight:400">chiffres d’appoint, 600</span></span><span style="font:600 14px var(--f)">14 · Titre de panneau, 600</span><span>13 · Texte courant et lignes de table, 400. Titres de section en 600.</span><span class="sm t2">12 · Libellés, en-têtes de colonne, légendes, 400</span><span class="xs t3">11,5 · Notes et axes de graphique. Rien en dessous.</span></div>
  <h2>Forme et densité</h2>
  <p>Rayon 6 sur les contrôles, 8 sur les conteneurs. Barre latérale 224 px, barre de titre 48 px, lignes de table 36 px, contrôles 28 px, champs 32 px. Espacements sur une grille de 4 : 8 dans un groupe, 24 entre sections, 32 de marge de page. Une carte ne sert qu’à ce qui flotte (popover, modale, toast) ; les sections d’une page se séparent par l’espace et un filet. L’élévation n’existe que pour ce qui flotte.</p>
  <h2>Mouvement</h2>
  <p>Survols immédiats. 120 ms en sortie douce pour l’ouverture d’un popover ou d’un volet. Une barre de repère se remplit une fois, en 240 ms, quand sa valeur change. Tout s’arrête avec le réglage « réduire les animations ».</p>
  </div>`;
};

/* ════════ v6: modals ════════
   Every modal of the app, built on one frame (00 §7 « Modal »). Each one is drawn twice, dark
   beside light, on its scrim. Copy is the app's French copy; every figure and name is invented. */
const B = (l, c = '', ic = '') => `<span class="btn ${c}">${ic ? I(ic, 's14') : ''}${l}</span>`;
const IB = (ic, l, c = 'ghost') => `<span class="btn ${c}" style="padding:0 7px" title="${l}" aria-label="${l}">${I(ic, 's14')}</span>`;
const F = (label, inner, small = '', o = {}) => `<label class="f ${o.cls || ''}">${label}${inner}${small ? `<small class="${o.err ? 'err' : ''}">${small}</small>` : ''}</label>`;
const inp = (v, c = '') => `<span class="inp ${c}">${v}</span>`;
const selF = v => `<span class="sel f">${v}<span class="sp"></span>${I('chevron-down', 's14')}</span>`;
const dateF = (v, c = '') => `<span class="inp ${c}">${v}<span class="sp"></span>${I('calendar', 's14 t3')}</span>`;
const pwF = (v, c = '') => `<span class="inp ${c}">${v}<span class="sp"></span>${I('eye', 's14 t3')}</span>`;
const roF = v => `<span class="inp ro">${I('lock', 's14')}${v}</span>`;
const chk = (on, label) => `<span class="row"><span class="chk ${on ? 'on' : ''}">${on ? I('check') : ''}</span><span>${label}</span></span>`;
const note = (ic, t) => `<span class="note">${I(ic, 's14')}<span>${t}</span></span>`;
const bnr = (ic, cls, t, acts = '') => `<div class="banner">${I(ic, 's14 ' + cls)}<span style="flex:1">${t}</span>${acts}</div>`;
const CANCEL = B('Annuler');
const modal = (w, title, lead, body, foot, o = {}) => `<div class="modal ${o.cls || ''}" style="width:${w}px;${o.style || ''}" role="dialog" aria-modal="true" aria-label="${title}">
  <header><h2>${title}</h2>${lead ? `<p>${lead}</p>` : ''}</header><div class="mb">${body}</div><footer>${foot}</footer></div>`;

/* pictures for the crop and zoom variants: invented, drawn here */
const PHOTO = `<svg viewBox="0 0 320 320" width="100%" height="100%" role="img" aria-label="Photo d’exemple"><rect width="320" height="320" fill="#c9d3c2"/><rect width="320" height="120" fill="#dde4d6"/><path d="M40 320c12-84 62-122 120-122s108 38 120 122z" fill="#41607a"/><circle cx="160" cy="138" r="56" fill="#9a7a63"/><path d="M104 128c4-40 30-58 56-58s54 18 58 58c-14-18-34-26-58-26s-42 8-56 26z" fill="#3a2b24"/></svg>`;
const LOGO = `<svg viewBox="0 0 320 320" width="100%" height="100%" role="img" aria-label="Logo d’exemple"><rect width="320" height="320" fill="#f2efe8"/><rect x="70" y="70" width="180" height="180" rx="36" fill="#1f4e5f"/><path d="M122 206V114l76 92v-92" fill="none" stroke="#f2efe8" stroke-width="18" stroke-linejoin="round" stroke-linecap="round"/></svg>`;
const LOGO22 = `<span class="mg" style="overflow:hidden;padding:0">${LOGO.replace('width="100%" height="100%"', 'width="22" height="22"')}</span>`;

const MD = {};
/* ── shared frame ── */
MD.form = () => modal(480, 'Modifier la catégorie', '', `
  ${F('Nom', inp('Épargne projet'))}
  ${F('Type', `<span class="seg" style="justify-self:start"><span class="on">Dépense</span><span>Revenu</span><span>Transfert</span></span>`, 'Une dépense sort de vos comptes, un revenu y entre, un transfert circule entre eux.')}
  ${F('Catégorie parente', selF('Aucune (catégorie principale)'))}`,
  `<span class="lead-act">${B('Supprimer', 'ghost')}</span>${CANCEL}${B('Enregistrer', 'pri')}`);
MD.confirm = () => modal(420, 'Archiver ce compte ?', 'Vous pourrez toujours consulter son historique, mais il n’apparaîtra plus dans votre liste de comptes.', '', CANCEL + B('Archiver', 'pri'), { cls: 'nobody' });
MD.destructive = () => modal(480, 'Supprimer la règle « CARREFOUR » ?', 'Les opérations qu’elle a déjà classées gardent leur catégorie.', '', B('Annuler', 'focus') + B('Supprimer', 'dsolid'), { cls: 'nobody' });
MD.fieldError = () => modal(420, 'Changer de nom d’utilisateur', 'Le nouveau nom remplace l’ancien pour vous connecter.', `
  ${F('Nom d’utilisateur', inp('camille', 'err focus'), 'Ce nom d’utilisateur est déjà pris.', { err: 1 })}`, CANCEL + B('Enregistrer', 'pri'));
MD.failed = () => modal(480, 'Règle de prélèvement de la carte', '', `
  ${bnr('circle-x', 'neg', 'La règle n’a pas été enregistrée. Rien n’a été modifié et votre saisie est conservée : réessayez.')}
  ${F('Le libellé du prélèvement contient', inp('PRLV CARTE X4821', 'mono'))}`, B('Plus tard') + B('Enregistrer la règle', 'pri'));
MD.busy = () => modal(420, 'Changer le mot de passe', 'Votre code de récupération reste valable.', `
  ${F('Mot de passe actuel', pwF('••••••••••••'), '', { cls: 'off' })}
  ${F('Nouveau mot de passe', pwF('••••••••••••••'), '', { cls: 'off' })}
  ${F('Confirmer le mot de passe', pwF('••••••••••••••'), '', { cls: 'off' })}`, `<span class="btn" style="opacity:.45">Annuler</span><span class="btn pri"><span class="spin"></span>Changer le mot de passe</span>`);
MD.loading = () => modal(520, 'Marquer comme récurrent', '', `
  <div class="col" style="gap:10px;padding:4px 0 8px"><div class="sk" style="width:80%"></div><div class="sk" style="width:55%"></div>
  <div class="g2m" style="margin-top:6px"><div class="sk" style="height:32px"></div><div class="sk" style="height:32px"></div></div>
  ${[1, 2, 3, 4].map(() => `<div class="sk" style="height:20px"></div>`).join('')}</div>`, CANCEL + `<span class="btn pri" style="opacity:.45">Enregistrer la série</span>`);
MD.loadError = () => modal(520, 'Marquer comme récurrent', '', `
  ${bnr('triangle-alert', 'warn', 'Impossible de préparer l’aperçu. Rien n’a été modifié.', B('Réessayer'))}`, CANCEL + `<span class="btn pri" style="opacity:.45">Enregistrer la série</span>`);
MD.long = () => modal(480, 'Modifier le compte', '', `
  ${F('Nom', inp('Revolut'))}${F('Type', selF('Carte à débit différé'))}
  ${F('Établissement', inp(`${mg('RE')}Revolut`))}
  ${F('Débit de la carte', `<span class="seg" style="justify-self:start"><span class="on">Débit différé</span><span>Crédit</span></span>`)}
  ${F('Prélevée sur', selF(`${mg('BN')}BNP Compte courant`))}`, CANCEL + B('Enregistrer', 'pri'), { cls: 'scrolled', style: 'max-height:400px' });
/* hardening: leaving a form that holds unsaved input */
MD.discard = () => modal(420, 'Abandonner les modifications ?', 'Ce que vous avez saisi dans « Modifier le crédit » sera perdu.', '', B('Continuer la saisie') + B('Abandonner', 'pri'), { cls: 'nobody' });
/* hardening: a long title wraps, it never truncates */
MD.longTitle = () => modal(560, 'Ajouter à « Adobe Creative Cloud, offre Photographie avec 20 Go de stockage en ligne »', 'Les opérations qui ne font partie d’aucune série, les plus proches en premier.', `
  ${chargeRows(CHARGES.slice(0, 2))}`, CANCEL + B('Ajouter 2 opérations', 'pri'));

/* ── accounts ── */
MD.accountNew = () => modal(480, 'Nouveau compte', '', `
  ${F('Nom', inp('Compte joint', 'focus'))}
  ${F('Type', selF('Courant'))}
  ${F('Établissement', inp(`${mg('BN')}BNP Paribas`))}
  ${F('Solde initial', inp('1 250,00<span class="u">EUR</span>', 'r'))}
  ${F('Devise', roF('EUR, euro'), 'La devise est celle de votre profil.')}`, CANCEL + B('Enregistrer', 'pri'));
MD.accountFromStatement = () => modal(480, 'Nouveau compte', '', `
  ${note('file-text', 'Champs pré-remplis depuis votre relevé.')}
  ${F('Nom', inp('Livret A'))}
  ${F('Type', selF('Épargne'))}
  ${F('Établissement', inp(`${mg('CA')}Crédit Agricole`), 'Repris de l’établissement déclaré par votre relevé.')}
  ${F('Solde au 30 avr. 2026', inp('8 240,00<span class="u">EUR</span>', 'r'), 'Repris du solde déclaré par votre relevé.')}
  ${F('Devise', roF('EUR, euro'), 'La devise est celle de votre profil.')}`, CANCEL + B('Enregistrer', 'pri'));
MD.accountEditCard = () => modal(480, 'Modifier le compte', '', `
  ${F('Nom', inp('Revolut'))}
  ${F('Type', selF('Carte à débit différé'))}
  ${F('Débit de la carte', `<span class="seg" style="justify-self:start"><span class="on">Débit différé</span><span>Crédit</span></span>`, 'Une carte à débit différé est prélevée en une fois sur votre compte courant chaque mois.')}
  ${F('Prélevée sur', selF(`${mg('BN')}BNP Compte courant`), 'Le compte débité chaque mois du total de la carte : ce prélèvement est un virement entre les deux, pas une dépense.')}
  ${F('Solde actuel', inp('−312,40<span class="u">EUR</span>', 'r'), 'Corriger cette valeur décale le solde du compte et son historique enregistré du même montant. Aucune transaction n’est modifiée.')}`, CANCEL + B('Enregistrer', 'pri'));
MD.accountArchive = MD.confirm;
MD.linkCard = () => modal(480, 'Lier une carte', 'Choisissez la carte à débit différé dont le relevé mensuel est prélevé sur BNP Compte courant.', `
  <label class="f" style="position:relative">Carte${selF(`${mg('RE')}Revolut`)}
  </label>`, CANCEL + B('Lier', 'pri'));
MD.settlement = () => modal(480, 'Règle de prélèvement de la carte', 'Chaque mois, la banque prélève le total de Revolut sur le compte qui la règle. Ce prélèvement est un virement, pas une dépense : les achats de la carte sont déjà comptés un par un.', `
  ${F('Le libellé du prélèvement contient', inp('PRLV CARTE X4821', 'mono focus'), 'Proposé à partir des libellés qui reviennent chaque mois sur le compte qui paie la carte.')}
  ${F('S’applique à partir du', dateF('01/03/2025'), 'Les prélèvements plus anciens restent des dépenses : les achats qu’ils ont payés ne sont pas dans l’application. Proposé à partir de l’historique importé de la carte.')}`, B('Plus tard') + B('Enregistrer la règle', 'pri'));

/* ── profile ── */
MD.displayName = () => modal(420, 'Changer de nom d’utilisateur', 'Le nouveau nom remplace l’ancien pour vous connecter.', `
  ${F('Nom d’utilisateur', inp('Camille Durand', 'focus'), 'Sert aussi à vous connecter. 3 à 32 caractères&nbsp;: lettres, chiffres, espaces, «&nbsp;.&nbsp;», «&nbsp;_&nbsp;» ou «&nbsp;-&nbsp;».')}`, CANCEL + B('Enregistrer', 'pri'));
MD.password = () => modal(420, 'Changer le mot de passe', 'Votre code de récupération reste valable.', `
  ${F('Mot de passe actuel', pwF('••••••••••'))}
  ${F('Nouveau mot de passe', pwF('••••••••••••••', 'focus'), `<span class="row">${I('check', 's14 pos')}14 caractères. Le minimum est de 12.</span>`)}
  ${F('Confirmer le mot de passe', pwF('••••••••••••••'))}`, CANCEL + B('Changer le mot de passe', 'pri'));
MD.passwordWrong = () => modal(420, 'Changer le mot de passe', 'Votre code de récupération reste valable.', `
  ${F('Mot de passe actuel', pwF('••••••••••', 'err'), 'Mot de passe incorrect.', { err: 1 })}
  ${F('Nouveau mot de passe', pwF('••••••••••••••'), `<span class="row">${I('check', 's14 pos')}14 caractères. Le minimum est de 12.</span>`)}
  ${F('Confirmer le mot de passe', pwF('••••••••••••••'))}`, CANCEL + B('Changer le mot de passe', 'pri'));
MD.recoveryAsk = () => modal(480, 'Nouveau code de récupération', 'Confirmez votre mot de passe pour générer un nouveau code. L’ancien cessera de fonctionner.', `
  ${F('Mot de passe', pwF('••••••••••••', 'focus'))}`, CANCEL + B('Générer', 'pri'));
MD.recoveryShown = () => modal(480, 'Nouveau code de récupération', 'Notez ce code et gardez-le en lieu sûr : il ne sera plus affiché.', `
  <div class="code"><span class="mono" style="font-size:16px;letter-spacing:0">K7QM-2XRA-9DWT-F4HN</span></div>
  <div class="row">${B('Copier', 'focus', 'copy')}${B('Enregistrer dans un fichier', '', 'download')}</div>`, B('Terminé', 'pri'));
const cropBody = (w, h, pic, guide = false) => `<div class="crop" style="width:${w}px;height:${h}px" tabindex="0" aria-label="Cadrage">${pic}${guide ? '<span class="guide"></span>' : ''}</div>
  <div class="row" style="gap:10px;width:${w}px;margin:0 auto" role="group" aria-label="Zoom">${I('zoom-out', 's14 t3')}<div class="range" style="flex:1" role="slider" aria-label="Zoom" aria-valuemin="1" aria-valuemax="5" aria-valuenow="2.2"><i style="width:30%"></i><b style="left:30%"></b></div>${I('zoom-in', 's14 t3')}<span class="sm t2" style="width:40px;text-align:right">2,2 ×</span></div>`;
MD.avatarCrop = () => modal(420, 'Recadrer la photo', 'Faites glisser l’image pour cadrer votre avatar.', cropBody(320, 320, PHOTO, true), CANCEL + B('Utiliser cette photo', 'pri'));

/* ── settings institutions ── */
const logoRow = (k, m) => `<span class="row">${k ? logo(k, 'lg') + B('Remplacer…') + B('Depuis une adresse…') + B('Retirer', 'ghost') : mg(m, 'lg') + B('Choisir une image') + B('Depuis une adresse…')}</span>`;
const institutionEdit = o => modal(480, 'Modifier l’établissement', '', `${F('Nom', inp(o.name, 'focus'), o.help)}${o.merge || F('Logo', logoRow(o.k, o.m), o.err || 'Sans logo, Bastide affiche les initiales.', { err: !!o.err })}`, CANCEL + B(o.ok || 'Enregistrer', 'pri'));
MD.institution = () => institutionEdit({ name: 'Crédit Rivage', k: 'rivage', help: 'S’applique à 1 compte et 1 crédit.' });
MD.institutionNoLogo = err => institutionEdit({ name: 'Horizon Patrimoine', m: 'HP', help: 'S’applique à 1 placement.', err });
MD.institutionMerge = () => institutionEdit({ name: 'Banque Montclar', help: 'S’applique à 1 placement.', ok: 'Réunir', merge: `<div class="banner" style="align-items:flex-start">${logo('montclar', 'lg')}<span style="flex:1">Banque Montclar existe déjà. Montclar sera réuni avec cet établissement et prendra son logo.</span></div>` });

/* ── settings data ── */
const COUNTS = [['Comptes', '4'], ['Transactions', '1 284'], ['Catégories', '31'], ['Règles', '22'], ['Abonnements', '8'], ['Objectifs', '6'], ['Crédits', '2'], ['Biens', '2'], ['Simulations', '4']];
const kvList = rows => `<dl class="kv" style="gap:6px 24px">${rows.map(([k, v]) => `<dt>${k}</dt><dd>${v}</dd>`).join('')}</dl>`;
/* restore: the backup beside what it replaces; one value column per source (00 §7 « Key/value list ») */
const kvCompare = (heads, rows) => `<div role="table" aria-label="${heads.join(', ')}" style="display:grid;grid-template-columns:1fr minmax(88px,auto) minmax(88px,auto);gap:8px 24px;align-items:baseline">
  <div role="row" style="display:contents"><span role="columnheader"></span>${heads.map(h => `<span role="columnheader" class="sm t3" style="text-align:right">${h}</span>`).join('')}</div>
  ${rows.map(([k, ...v]) => `<div role="row" style="display:contents"><span role="rowheader" class="t2">${k}</span>${v.map(x => `<span role="cell" style="text-align:right">${x}</span>`).join('')}</div>`).join('')}</div>`;
const NOW = ['4', '1 342', '32', '23', '8', '6', '2', '2', '5'];
MD.restore = ({ older = true, saved = false } = {}) => modal(500, 'Restaurer cette sauvegarde ?', `Les données exportées le ${older ? '11' : '20'} mai 2026 remplacent toutes vos données actuelles.`, `
  <span class="mono">bastide-2026-05-${older ? '11' : '20'}.bastide</span>
  ${kvCompare(['Sauvegarde', 'Actuel'], [['Version de l’application', '0.2.0', '0.2.0'], ['Dernier import', older ? '4 mai 2026' : '18 mai 2026', '18 mai 2026'], ...COUNTS.map(([k, v], i) => [k, v, older ? NOW[i] : v])])}
  ${older ? `<span class="st warn" role="status">${I('triangle-alert')}Cette sauvegarde est antérieure à votre dernier import du 18 mai 2026.</span>` : ''}`,
  `<span class="lead-act">${saved ? `<span class="st pos" role="status">${I('check')}Sauvegarde enregistrée</span>` : B('Exporter d’abord', 'ghost', 'download')}</span>` + B('Annuler', saved ? 'focus' : '') + B('Remplacer mes données', 'dsolid'));
MD.reset = (typed = 'suppr') => modal(500, 'Réinitialiser la base de données ?', 'Tout le contenu du profil Camille Dubois sera supprimé définitivement :', `
  <dl class="kv">${[COUNTS[0], COUNTS[1], ['Catégories personnalisées', '3'], ...COUNTS.slice(3)].map(([k, v]) => `<dt>${k}</dt><dd>${v}</dd>`).join('')}</dl>
  ${note('info', 'Les catégories fournies, vos préférences et le réglage IA sont conservés.')}
  ${F('Saisissez « supprimer » pour confirmer', inp(typed, 'mono focus'), 'Majuscules ou minuscules, peu importe.')}`, `<span class="lead-act">${B('Exporter d’abord', 'ghost', 'download')}</span>` + CANCEL + `<span class="btn dsolid" ${typed.toLowerCase() === 'supprimer' ? '' : 'style="opacity:.45"'}>Tout supprimer</span>`);

/* ── categories ── */
const ICON_FR = {"house": "Maison", "key-round": "Clé", "zap": "Énergie", "wrench": "Travaux", "sofa": "Ameublement", "soup": "Repas", "shopping-cart": "Courses", "utensils": "Restaurant", "coffee": "Café", "car": "Voiture", "bus": "Bus", "fuel": "Carburant", "plane": "Avion", "star": "Étoile", "ticket": "Billet", "gamepad-2": "Jeux", "book-open": "Livres", "dumbbell": "Sport", "refresh-cw": "Renouvellement", "smartphone": "Téléphone", "wifi": "Internet", "cross": "Soins", "pill": "Pharmacie", "coins": "Pièces", "piggy-bank": "Tirelire", "credit-card": "Carte bancaire", "landmark": "Banque", "trending-up": "Placements", "receipt": "Reçu", "arrow-up": "Hausse", "briefcase": "Travail", "gift": "Cadeau", "shirt": "Vêtements", "shopping-bag": "Achats", "graduation-cap": "Études", "baby": "Enfants", "paw-print": "Animaux", "hand-heart": "Dons"};
const ICONS = ['house', 'key-round', 'zap', 'wrench', 'sofa', 'soup', 'shopping-cart', 'utensils', 'coffee', 'car', 'bus', 'fuel', 'plane', 'star', 'ticket', 'gamepad-2', 'book-open', 'dumbbell', 'refresh-cw', 'smartphone', 'wifi', 'cross', 'pill', 'coins', 'piggy-bank', 'credit-card', 'landmark', 'trending-up', 'receipt', 'arrow-up', 'briefcase', 'gift', 'shirt', 'shopping-bag', 'graduation-cap', 'baby', 'paw-print', 'hand-heart'];
MD.categoryNew = () => modal(480, 'Nouvelle catégorie', '', `
  ${F('Nom', inp('Épargne projet', 'focus'))}
  ${F('Type', `<span class="seg" style="justify-self:start"><span class="on">Dépense</span><span>Revenu</span><span>Transfert</span></span>`, 'Une dépense sort de vos comptes, un revenu y entre, un transfert circule entre eux.')}
  ${F('Catégorie parente', selF('Aucune (catégorie principale)'))}
  ${F('Icône', `<div class="icg">${ICONS.map(n => `<span class="${n === 'piggy-bank' ? 'on' : ''}" role="radio" aria-checked="${n === 'piggy-bank'}" title="${ICON_FR[n]}" aria-label="${ICON_FR[n]}">${I(n)}</span>`).join('')}</div>`)}
  ${F('Couleur', `<div class="sw20">${[['c1', 'Bleu'], ['c2', 'Orange'], ['c3', 'Vert'], ['c4', 'Ambre'], ['c5', 'Rose'], ['c6', 'Violet'], ['c0', 'Gris']].map(([c, n]) => `<span class="${c === 'c0' ? 'on' : ''}" style="--c:var(--${c})" role="radio" aria-checked="${c === 'c0'}" title="${n}" aria-label="${n}">${c === 'c0' ? I('check') : ''}</span>`).join('')}</div>`, 'La couleur suit la catégorie partout : graphiques, légendes et étiquettes.')}`, CANCEL + B('Enregistrer', 'pri'));
MD.categorySub = () => modal(480, 'Nouvelle catégorie', cat('Logement'), `
  ${F('Nom', inp('Travaux', 'focus'))}
  ${F('Catégorie parente', selF(cat('Logement')))}`, CANCEL + B('Enregistrer', 'pri'));
MD.categoryEdit = MD.form;
MD.categoryDelete = () => modal(480, 'Supprimer la catégorie « Épargne projet » ?', 'Ses sous-catégories seront supprimées aussi. Les transactions concernées redeviendront non catégorisées.', '', CANCEL + B('Supprimer', 'dsolid'), { cls: 'nobody' });

/* ── rules ── */
MD.ruleEdit = (o = {}) => modal(520, o.isNew ? 'Nouvelle règle' : 'Modifier la règle', '', `
  <div class="g3m">${F('Champ', selF('Description'))}${F('Condition', selF('contient'))}${F('Priorité', inp('3', 'r'))}</div>
  ${F('Motif', inp('CARREFOUR', 'mono focus'))}
  ${F('Catégorie cible', selF(cat('Alimentation', 'Courses')))}
  ${note('list-checks', 'Correspond à 48 opérations existantes, dont « CB CARREFOUR LYON 3 » du 14 mai 2026.')}
  ${o.isNew ? F('Logo', '', 'Enregistrez la règle pour lui ajouter un logo.')
    : F('Logo', `<span class="row">${LOGO22}${B('Remplacer…')}${B('Depuis une adresse…')}${B('Retirer', 'ghost')}</span>`, 'Affiché à la place du monogramme sur les transactions et les abonnements que cette règle reconnaît.')}
  <span class="row"><span class="tog on"></span>Active</span>`,
  `${o.isNew ? '' : `<span class="lead-act">${B('Supprimer', 'ghost')}</span>`}${CANCEL}${B('Enregistrer', 'pri')}`);
MD.ruleDelete = MD.destructive;
MD.ruleLogoCrop = () => modal(420, 'Recadrer le logo', 'Faites glisser l’image pour cadrer le logo.', cropBody(320, 320, LOGO), CANCEL + B('Utiliser ce logo', 'pri'));
MD.ruleLogoUrl = (err = false) => modal(420, 'Logo depuis une adresse', 'Collez l’adresse d’une image. Bastide la télécharge depuis cet ordinateur, puis vous la recadrez.', `
  ${F('Adresse de l’image', inp(err ? 'https://exemple.org/logo' : 'https://…', `mono ${err ? 'err' : 'ph focus'}`), err ? 'Cette adresse ne mène pas à une image.' : '', { err })}`, CANCEL + B('Télécharger', 'pri'));
MD.packExport = () => modal(560, 'Exporter mes règles', '', `
  ${bnr('triangle-alert', 'warn', 'Relisez avant d’enregistrer. Un motif peut contenir des informations personnelles, comme le nom de votre propriétaire : « VIR LOYER DUPONT ».')}
  ${chk(true, 'Inclure les logos')}
  ${note('image', '3 logos inclus.')}
  <span class="sm t2">Contenu du fichier : 12 règles</span>
  <div class="json">{
  "name": "Mes règles",
  "format_version": 1,
  "rules": [
    { "field": "description", "operator": "contains",
      "pattern": "CARREFOUR", "category": "alimentation.courses",
      "logo": "‹ image de 14 Ko ›" },
    { "field": "description", "operator": "contains",
      "pattern": "ASSUR MAIF", "category": "logement.assurance" },</div>
  <span class="sm t2">2 règles non exportables</span>
  <div class="col" style="gap:6px">${note('circle-minus', '« ^CB (SNCF|RATP|TCL) » : les règles regex ne peuvent pas figurer dans un pack.')}${note('circle-minus', '« CAISSE LOC EPARGNE » : vise une catégorie personnalisée, qui n’a pas d’identifiant partageable.')}</div>`, CANCEL + B('Enregistrer', 'pri'));
const PACK = [['CA', 'CARREFOUR', 'Alimentation', 'Courses'], ['MO', 'MONOPRIX', 'Alimentation', 'Courses'], ['SN', 'SNCF', 'Transport', 'Train'], ['TO', 'TOTALENERGIES', 'Transport', 'Carburant'], ['FR', 'FREE MOBILE', 'Abonnements', null], ['PH', 'PHARMACIE', 'Santé', null]];
MD.packImport = () => modal(560, 'Commerces courants', '', `
  ${note('list-checks', 'Ce pack catégoriserait 37 de vos transactions non catégorisées.')}
  <span class="sm t2">Règles du pack</span>
  <table class="mtable">${PACK.map(r => `<tr><td style="width:34px">${mg(r[0])}</td><td class="mono">${r[1]}</td><td class="n">${cat(r[2], r[3])}</td></tr>`).join('')}</table>
  <div class="col" style="gap:4px">${chk(false, 'Télécharger les logos (6)')}<span class="xs t3" style="padding-left:22px">Ces logos viennent de Wikimedia Commons et ne sont téléchargés que si vous cochez la case.</span></div>
  ${chk(true, 'Appliquer les règles à mes transactions existantes après l’import')}`, CANCEL + B('Importer', 'pri'));
MD.packProgress = () => modal(560, 'Commerces courants', '', `
  <div class="col" style="gap:8px"><div class="row"><span>Téléchargement des logos… 4 / 6</span></div>${meter(66.7)}</div>
  ${note('info', 'Les règles sont importées : il ne reste que leurs logos. Si vous arrêtez, les logos restants ne sont pas ajoutés.')}`, B('Arrêter les téléchargements'));
MD.packRefused = () => modal(480, 'Ce fichier n’a pas été accepté', '', `
  ${bnr('circle-x', 'neg', 'Rien n’a été importé. Ce pack contient une règle « regex », que Bastide n’accepte pas d’un fichier partagé : écrite par quelqu’un d’autre, elle pourrait ralentir fortement l’application. Les conditions « contient », « égal à » et « plage » sont acceptées.')}`, B('Fermer', 'pri'));
MD.packLogoFailures = () => modal(480, '2 logos n’ont pas pu être ajoutés', '', `
  ${bnr('triangle-alert', 'warn', 'Les règles ont bien été importées : seuls ces logos n’ont pas été ajoutés.')}
  <div class="col" style="gap:6px">${note('circle-x', '« MONOPRIX » : le téléchargement a échoué.')}${note('circle-x', '« PHARMACIE » : le fichier n’est pas une image PNG, JPEG ou WebP.')}</div>`, B('Fermer', 'pri'));
MD.logoZoom = () => `<div class="zoom" role="dialog" aria-label="Logo agrandi">${LOGO}</div>`;

/* ── transactions ── */
MD.always = () => modal(520, 'Toujours catégoriser ainsi', 'Une règle classe ces opérations à chaque import, sans IA.', `
  <div class="g2m">${F('Champ', selF('Description'))}${F('Condition', selF('contient'))}</div>
  ${F('Motif', inp('NOVATECH SAS', 'mono focus'))}
  ${F('Catégorie cible', selF(cat('Loisirs', 'Électronique')))}
  ${chk(true, 'Appliquer aux opérations existantes')}
  ${note('list-checks', 'Correspond à 7 opérations existantes.')}`, CANCEL + B('Créer la règle', 'pri'));
MD.period = (err = false) => modal(420, 'Période', '', `
  <div class="g2m">${F('Du', dateF('01/05/2026', err ? '' : 'focus'))}${F('Au', dateF(err ? '30/04/2026' : '31/05/2026', err ? 'err' : ''), err ? 'La date de fin précède la date de début.' : '', { err })}</div>`, CANCEL + B('Appliquer', 'pri'));

/* ── subscriptions ── */
MD.seriesEdit = () => modal(480, 'Modifier le paiement récurrent', '', `
  ${F('Nom', inp('Netflix', 'focus'))}
  ${F('Compte', roF('BNP Compte courant'))}
  <div class="g2m">${F('Montant', inp('15,49<span class="u">EUR</span>', 'r'))}${F('Cadence', selF('Mensuel'))}</div>
  ${F('Catégorie', selF(cat('Loisirs')))}`, CANCEL + B('Enregistrer', 'pri'));
// The detail's « Non catégorisé », focused, with the category picker of the transactions panel open under it.
MD.seriesCategory = () => `<div class="col" style="position:relative;align-items:flex-end;gap:4px;width:420px;height:300px;padding:8px"><span class="cat none" role="button" tabindex="0" aria-label="Non catégorisé, choisir une catégorie" style="cursor:pointer;outline:2px solid var(--ac);outline-offset:1px;border-radius:4px">Non catégorisé</span><span class="sm t2">BNP Compte courant · détecté depuis décembre 2025</span>
  <div class="pop pick" style="top:32px;right:8px;width:230px"><span class="inp">${I('search', 's14 t3')}<span class="t3">Changer de catégorie</span></span>${[['Loisirs'], ['Loisirs', 'Streaming'], ['Abonnements'], ['Logement'], ['Alimentation'], ['Transport']].map(([n, s]) => `<div>${catG(n, s)}</div>`).join('')}</div></div>`;
const CHARGES = [[1, '12 mai 2026', 'PRLV SEPA STREAMCO', 'BNP Compte courant', '−15,49 €'], [1, '28 avr. 2026', 'CB STREAMCO PARIS', 'Revolut', '−15,49 €'], [0, '25 avr. 2026', 'CB LE PETIT BOUCHON LYON', 'Revolut', '−42,50 €'], [0, '19 avr. 2026', 'CB SNCF CONNECT', 'Revolut', '−86,40 €'], [0, '14 avr. 2026', 'CB CARREFOUR LYON 3', 'BNP Compte courant', '−63,18 €']];
const chargeRows = rows => `<table class="mtable pick">${rows.map(r => `<tr class="${r[3] ? 'two' : ''}"><td style="width:34px"><span class="chk ${r[0] ? 'on' : ''}">${r[0] ? I('check') : ''}</span></td><td class="t2" style="width:96px">${r[1]}</td><td><div class="col"><span class="mono">${r[2]}</span>${r[3] ? `<span class="xs t3">${r[3]}</span>` : ''}</div></td><td class="n">${amt(r[4])}</td></tr>`).join('')}</table>`;
MD.addCharges = () => modal(560, 'Ajouter à « Netflix »', 'Les opérations qui ne font partie d’aucune série, les plus proches en premier.', `
  <span class="inp ph">${I('search', 's14')}Rechercher un libellé</span>
  ${chargeRows(CHARGES)}
  <span class="ac sm">Afficher plus</span>`, CANCEL + B('Ajouter 2 opérations', 'pri'));
const PREVIEW = [[1, '12 mai 2026', 'PRLV SEPA BASIC FIT', '', '−29,99 €'], [1, '12 avr. 2026', 'PRLV SEPA BASIC FIT', '', '−29,99 €'], [1, '12 mars 2026', 'PRLV SEPA BASIC FIT', '', '−29,99 €'], [0, '3 mars 2026', 'CB BASIC FIT LYON', '', '−9,90 €']];
const MARK_LEAD = 'Voici les opérations que Bastide regrouperait. Décochez celles qui n’en font pas partie.';
const markBody = (low = false) => `<div class="col" style="gap:4px"><div class="row"><span style="font-weight:600">Basic-Fit</span><span class="sp"></span><span class="st ${low ? 'warn' : 't2'}">${I(low ? 'triangle-alert' : 'check')}${low ? 'Confiance faible' : 'Confiance élevée'}</span></div>
  <span class="sm t2">${low ? '2 opérations trouvées · Moins de trois prélèvements · Aucun rythme régulier' : '3 opérations trouvées · Rythme mensuel reconnu · Montant stable'}</span></div>
  <div class="g2m"><div class="col" style="gap:4px"><span class="sm t2">Rythme proposé</span><span>${low ? 'Irrégulier' : 'Mensuel'}</span></div><div class="col" style="gap:4px"><span class="sm t2">Montant attendu</span><span>29,99 €</span></div></div>
  <div class="col" style="gap:4px">${chargeRows(low ? PREVIEW.slice(0, 2) : PREVIEW)}<span class="xs t3">${low ? '2 opérations cochées · du 12 avr. 2026 au 12 mai 2026' : '3 opérations cochées · du 12 mars 2026 au 12 mai 2026'}</span></div>
  <span class="row ac sm">${I('list-plus', 's14')}Ajouter à une série existante…</span>`;
MD.markRecurring = () => modal(520, 'Marquer comme récurrent', MARK_LEAD, markBody(), CANCEL + B('Enregistrer la série', 'pri'));
MD.markRecurringLow = () => modal(520, 'Marquer comme récurrent', MARK_LEAD, markBody(true), CANCEL + B('Enregistrer la série', 'pri'));
MD.markRecurringExisting = () => modal(520, 'Marquer comme récurrent', 'Cette dépense correspond à « Basic-Fit », déjà suivi dans vos abonnements. Cochez les opérations à y ajouter.', `
  ${chargeRows([[1, '3 mars 2026', 'CB BASIC FIT LYON', '', '−9,90 €']])}
  <span class="row ac sm">${I('arrow-up-right', 's14')}Voir la série « Basic-Fit »</span>`, CANCEL + B('Ajouter à cette série', 'pri'));
MD.seriesPicker = () => modal(520, 'Marquer comme récurrent', 'Choisissez la série dont fait partie cette opération. Bastide retiendra son libellé pour les prochaines.', `
  <span class="inp ph">${I('search', 's14')}Rechercher une série</span>
  <div class="col" style="gap:2px">${[['NF', 'Netflix', 'BNP Compte courant · Mensuel · 15,49 €', 0], ['BF', 'Basic-Fit', 'BNP Compte courant · Mensuel · 29,99 €', 1], ['ED', 'EDF', 'BNP Compte courant · Mensuel · 89,00 €', 0], ['AD', 'Adobe Creative Cloud', 'Revolut · Trimestriel · 71,99 €', 0]].map(r => `<div class="row" style="height:48px;padding:0 8px;border-radius:4px;${r[3] ? 'background:var(--ac-soft)' : ''}">${mg(r[0])}<div class="col"><span>${r[1]}</span><span class="xs ${r[3] ? 't2' : 't3'}">${r[2]}</span></div><span class="sp"></span>${r[3] ? I('check', 's14 ac') : ''}</div>`).join('')}</div>`, `<span class="lead-act">${B('Retour à l’aperçu', 'ghost', 'arrow-left')}</span>` + CANCEL + B('Confirmer', 'pri'));

/* ── goals ── */
MD.goalForm = () => modal(440, 'Nouvel objectif', '', `
  ${F('Nom', inp('Voyage Japon', 'focus'))}
  <div class="g2m">${F('Montant cible', inp('4 000,00<span class="u">EUR</span>', 'r'))}${F('Échéance (facultative)', dateF('06/2026'))}</div>
  ${F('Image (facultative)', `<span class="row"><span style="width:36px;height:24px;border-radius:4px;overflow:hidden;flex:none">${FUJI}</span>${B('Choisir une image', '', 'image')}${B('Retirer', 'ghost')}</span>`)}`, CANCEL + B('Enregistrer', 'pri'));
MD.allocation = () => modal(440, 'Nouvelle allocation', 'Voyage Japon', `
  ${F('Montant', inp('400,00<span class="u">EUR</span>', 'r focus'), 'Un montant négatif retire de l’objectif.')}
  ${F('Date', dateF('01/05/2026'))}
  ${F('Note (facultative)', inp('Ex. Virement mensuel', 'ph'))}`, CANCEL + B('Ajouter', 'pri'));
MD.allocationDelete = () => modal(440, 'Supprimer l’allocation du 1er mai 2026 ?', 'Le montant mis de côté pour « Voyage Japon » baisse de 400,00 €. Vos comptes ne sont pas modifiés.', '', CANCEL + B('Supprimer', 'dsolid'), { cls: 'nobody' });
MD.goalCrop = () => modal(440, 'Recadrer l’image', 'Faites glisser l’image pour cadrer la bannière.', cropBody(392, 169, FUJI), CANCEL + B('Utiliser cette image', 'pri'));

/* ── loans ── */
MD.loanForm = (edit = true) => modal(600, edit ? 'Modifier le crédit' : 'Nouveau crédit', '', `
  <div class="g2m">
  ${F('Libellé', inp('Travaux cuisine'), '', { cls: 'span2' })}
  ${F('Prêteur', inp('Crédit Agricole'))}${F('Type', selF('Prêt travaux'))}
  ${F('Remboursement', selF('Échéance constante'))}${F('Capital emprunté', inp('15 000,00<span class="u">EUR</span>', 'r'))}
  ${F('Taux nominal', inp('4,90<span class="u">%</span>', 'r'))}${F('Durée', inp('60<span class="u">mois</span>', 'r'))}
  ${F('1re échéance', dateF('05/02/2025'))}${F('Assurance par mois', inp('0,00<span class="u">EUR</span>', 'r'))}
  ${F('Frais de dossier', inp('150,00<span class="u">EUR</span>', 'r'))}${F('Bien financé (facultatif)', selF('Appartement Lyon 3e'))}</div>
  <div class="row" style="align-items:baseline;gap:10px;padding-top:4px"><span class="h">Mensualité calculée</span><span class="t2">échéance totale 282,38 € · intérêts totaux 1 942,80 €</span></div>`,
  `${edit ? `<span class="lead-act">${B('Supprimer', 'ghost')}</span>` : ''}${CANCEL}${B('Enregistrer', 'pri')}`);
MD.loanDelete = () => modal(440, 'Supprimer le crédit « Travaux cuisine » ?', 'Il ne sera plus déduit de votre patrimoine dans la Synthèse, et son tableau d’amortissement disparaît. Vos comptes ne sont pas modifiés.', '', CANCEL + B('Supprimer', 'dsolid'), { cls: 'nobody' });

/* ── net worth ── */
MD.property = () => modal(620, 'Nouveau bien', '', `
  <div class="g2m">
  ${F('Libellé', inp('Studio Villeurbanne', 'focus'), '', { cls: 'span2' })}
  ${F('Adresse (facultative)', inp('12 rue des Tilleuls, 69100 Villeurbanne'), '', { cls: 'span2' })}
  ${F('Nature', selF('Locatif'))}${F('<span class="row">Quote-part détenue<span class="sp"></span><span class="t3">part : 72 500,00 €</span></span>', inp('50<span class="u">%</span>', 'r'))}
  ${F('Valeur déclarée', inp('145 000,00<span class="u">EUR</span>', 'r'))}${F('Date d’estimation', dateF('15/03/2026'))}
  ${F('Prix d’acquisition', inp('128 000,00<span class="u">EUR</span>', 'r'))}${F('Date d’acquisition', dateF('01/09/2019'))}</div>`, CANCEL + B('Enregistrer', 'pri'));
MD.revalue = () => modal(420, 'Nouvelle estimation', 'Studio Villeurbanne : 145 000,00 € estimés le 15 mars 2026. La nouvelle estimation remplace celle-ci.', `
  <div class="g2m">${F('Valeur déclarée', inp('150 000,00<span class="u">EUR</span>', 'r focus'))}${F('Date d’estimation', dateF('14/05/2026'))}</div>`, CANCEL + B('Enregistrer', 'pri'));
MD.declared = () => modal(560, 'Historique déclaré', 'Le total de tous vos comptes à la fin d’un mois, pour la période avant vos imports. Un mois couvert par vos imports garde le chiffre importé.', `
  <div class="row" style="gap:16px;align-items:flex-end">${F('Mois', inp('MM/AAAA', 'ph'), '', { cls: 'm130' })}<label class="f" style="flex:1">Total des comptes${inp('0,00<span class="u">EUR</span>', 'r ph')}</label>${B('Enregistrer', 'pri')}</div>
  <table class="mtable">${[['déc. 2024', '', '11 240,00 €'], ['nov. 2024', '', '10 980,00 €'], ['oct. 2024', 'Couvert par vos imports', '10 615,00 €'], ['sept. 2024', '', '10 402,00 €']].map(r => `<tr class="${r[1] ? 't3' : ''}"><td style="width:100px">${r[0]}</td><td class="sm ${r[1] ? '' : 't2'}">${r[1]}</td><td class="c">${r[2]}</td><td class="n" style="width:72px"><span class="row" style="gap:2px;justify-content:flex-end">${r[1] ? '' : IB('pencil', 'Modifier')}${IB('trash-2', 'Supprimer')}</span></td></tr>`).join('')}</table>`, B('Fermer'));

/* ── investments ── */
MD.investmentForm = (edit = false) => modal(440, edit ? 'Modifier le placement' : 'Nouveau placement', '', `
  ${F('Nom', inp('PEA', edit ? '' : 'focus'))}
  ${F('Enveloppe', selF('Plan d’épargne en actions (PEA)'))}
  <div class="g2m">${F('Établissement', inp(`${mg('BD')}Boursorama`))}${F('Date d’ouverture', dateF('14/03/2023'))}</div>
  ${edit ? '' : `<div class="g2m ia">${F('Valeur actuelle (facultative)', inp('0,00<span class="u">EUR</span>', 'r ph'))}${F('Versements déjà effectués (facultatif)', inp('0,00<span class="u">EUR</span>', 'r ph'), 'Comptés comme un versement à l’ouverture.')}</div>`}`,
  `${edit ? `<span class="lead-act">${B('Supprimer', 'ghost')}</span>` : ''}${CANCEL}${B('Enregistrer', 'pri')}`);
MD.investmentValue = () => modal(440, 'Saisir la valeur', 'PEA', `
  ${F('Valeur', inp('31 840,00<span class="u">EUR</span>', 'r focus'), 'Recopiez la valeur totale indiquée sur votre relevé.')}
  ${F('Date', dateF('30/04/2026'))}
  ${F('Note (facultative)', inp('Ex. Relevé trimestriel', 'ph'))}`, CANCEL + B('Enregistrer', 'pri'));
MD.investmentMove = () => modal(440, 'Versement ou retrait', 'PEA', `
  ${F('Montant', inp('500,00<span class="u">EUR</span>', 'r focus'), 'Un montant négatif est un retrait.')}
  ${F('Date', dateF('05/04/2026'))}
  ${F('Note (facultative)', inp('Ex. Versement mensuel', 'ph'))}
  ${F('Transaction liée (facultative)', selF('<span class="mono">VIR PEA BOURSORAMA</span><span class="t3" style="margin-left:6px">5 avr. 2026 · −500,00 €</span>'), 'Les virements récents du même montant.')}`, CANCEL + B('Enregistrer', 'pri'));
MD.investmentClose = () => modal(440, 'Clôturer ce placement ?', 'Il quitte la synthèse à la date de clôture et reste dans la liste, grisé. Son historique est conservé.', `
  <div class="g2m">${F('Date de clôture', dateF('31/05/2026', 'focus'))}${F('Montant final reçu', inp('32 010,00<span class="u">EUR</span>', 'r'))}</div>`, CANCEL + B('Clôturer', 'pri'));
MD.investmentDelete = () => modal(440, 'Supprimer le placement « PEA » ?', 'Ses valeurs saisies et ses versements seront supprimés. Vos comptes ne sont pas modifiés.', '', CANCEL + B('Supprimer', 'dsolid'), { cls: 'nobody' });

/* ── simulator ── */
MD.saveScenario = () => modal(420, 'Enregistrer le scénario', '', `${F('Nom', inp('Lyon 3e, 320 k€', 'focus'))}`, CANCEL + B('Enregistrer', 'pri'));
MD.renameScenario = () => modal(420, 'Renommer le scénario', '', `${F('Nom', inp('Villeurbanne, 265 k€', 'focus'))}`, CANCEL + B('Enregistrer', 'pri'));

/* ── gallery pages ── */
const pairM = html => `<div class="mg-row">${['dark', 'light'].map(t => `<div class="app stage" data-theme="${t}" data-accent="encre" data-tex="off">${html}</div>`).join('')}</div>`;
const itemM = (name, meta, html, desc = '') => `<div class="mg-item"><div class="cap"><b>${name}</b><span class="t3 sm">${meta}</span></div>${desc ? `<p class="t2 sm" style="margin:-4px 0 10px;max-width:96ch">${desc}</p>` : ''}${pairM(html)}</div>`;
const galleryM = (title, intro, items) => theme => `<div class="app mg-page" data-theme="${theme}" data-accent="encre" data-tex="off"><h2>${title}</h2><p>${intro}</p>${items().join('')}</div>`;
const SRC = 'frontend/lib/features/';

P['m-frame'] = galleryM('Cadre commun des modales', 'Toutes les modales de l’application partagent un seul cadre : surface, rayon 12, ombre, sur le voile. Les règles écrites sont dans 00-design-system.md §7 « Modal ». Chaque modale est montrée en sombre puis en clair.', () => [
  `<h2>Anatomie</h2><dl class="spec">
    <dt>Cadre</dt><dd>surface, rayon 12, ombre, sans bordure ; sur le voile (scrim), centré ; hauteur au plus celle de la fenêtre moins 24 px en haut et en bas.</dd>
    <dt>En-tête</dt><dd>padding 24 24 14 ; titre 16/600 ; chapeau facultatif 13 textSecondary, 4 px sous le titre. Pas d’icône devant le titre, pas de croix de fermeture.</dd>
    <dt>Corps</dt><dd>padding 0 24 ; champs à 14 px les uns des autres ; deux champs côte à côte s’alignent sur leur saisie, une aide sous l’un ne décale pas l’autre, un libellé sur deux lignes descend les deux saisies ensemble. Seul le corps défile ; quand il défile, un filet line le sépare de l’en-tête et du pied, à 14 px de son contenu.</dd>
    <dt>Pied</dt><dd>padding 24 ; actions à droite, secondaire puis principale, 8 px d’écart, passant à la ligne plutôt que de déborder ; une action tertiaire fantôme (« Supprimer », « Retour à l’aperçu ») se place seule à gauche. Une navigation n’est pas une action du pied : elle devient un lien dans le corps.</dd>
    <dt>Fermeture</dt><dd>Échap et un clic sur le voile valent « Annuler » sur une confirmation et sur un formulaire inchangé. Dès qu’un formulaire contient une saisie non enregistrée, le voile ne fait rien, et Échap ou « Annuler » demandent « Abandonner les modifications ? » (420 px, chapeau nommant le formulaire ; « Continuer la saisie » · « Abandonner » en encre ; son propre Échap ramène au formulaire). Rien ne se ferme pendant un enregistrement, ni une modale sans issue (code de récupération affiché).</dd>
    <dt>Clavier</dt><dd>Le focus reste dans la modale (Tab boucle). Il arrive sur le premier champ d’un formulaire, sur « Annuler » dans une confirmation destructive, sur l’action principale dans une confirmation réversible, sur « Copier » dans une modale sans issue. Entrée valide un formulaire depuis un champ d’une ligne. À la fermeture, le focus revient sur ce qui a ouvert la modale. La modale est nommée par son titre et décrite par son chapeau.</dd>
    <dt>Apparition</dt><dd>opacité, 120 ms ease-out ; aucune avec « réduire les animations ».</dd></dl>`,
  `<h2>Largeurs</h2><p class="t2" style="margin-bottom:12px">Huit largeurs, fixées par le contenu. La modale ne s’élargit jamais pour un libellé.</p>
  <div class="col" style="gap:4px">${[[420, 'nom d’utilisateur, mot de passe, période, logo (recadrage, adresse), photo, scénario, nouvelle estimation, archivage d’un compte'], [440, 'objectif, allocation, suppression d’allocation, bannière, suppression d’un crédit, placements (toutes leurs modales)'], [480, 'compte, carte, règle de prélèvement, code de récupération, catégorie et sa suppression, suppression d’une règle, paiement récurrent, refus et logos d’un pack'], [500, 'restauration, réinitialisation'], [520, 'règle, « Toujours catégoriser ainsi », marquer comme récurrent'], [560, 'packs de règles, ajout d’opérations à une série, historique déclaré'], [600, 'crédit'], [620, 'bien']].map(([w, u]) => `<div class="wbar"><span class="mono" style="width:44px">${w}</span><i style="width:${w / 2}px"></i><span class="sm t2">${u}</span></div>`).join('')}</div>`,
  `<h2>Variantes</h2>`,
  itemM('Formulaire', '480 · action tertiaire à gauche', MD.form(), 'Un formulaire d’édition porte « Supprimer » en bouton fantôme à gauche du pied ; sa confirmation est une modale destructive.'),
  itemM('Confirmation', '420 · sans corps', MD.confirm(), 'Le titre pose la question, le chapeau dit ce qui change. L’action principale reprend le verbe du titre ou nomme son effet (« Remplacer mes données »). Sans champ, le corps est vide et le pied suit le chapeau à 24 px.'),
  itemM('Confirmation destructive', '480 · bouton plein negative', MD.destructive(), 'Seule place du bouton plein negative (libellé bg). Ni icône ni pastille devant le titre : le verbe et la couleur du bouton suffisent. Le focus arrive sur « Annuler » : Entrée ne supprime rien par mégarde.'),
  itemM('Sans issue', '480 · une seule action', MD.recoveryShown(), 'Ce qui ne sera plus jamais affiché : une seule action de fermeture, Échap et le voile ne ferment pas. Le focus arrive sur « Copier », pas sur « Terminé » : Entrée ne peut pas faire disparaître le code. « Enregistrer dans un fichier » l’écrit sur cet ordinateur.'),
  itemM('Abandonner les modifications ?', '420 · sur un formulaire modifié', MD.discard(), 'Un formulaire qui contient une saisie ne se ferme pas d’un clic sur le voile. Échap et « Annuler » posent cette question ; Échap ici revient au formulaire.'),
  itemM('Recadrage carré', '420 · fenêtre 320 × 320', MD.ruleLogoCrop(), 'Glisser pour déplacer, molette, pincement ou curseur « Zoom » pour zoomer (1 à 5 ×, valeur affichée). Au clavier, la fenêtre prend le focus : flèches pour déplacer, + et − pour zoomer. Fenêtre rayon 8, filet line, centrée sous le chapeau ; le curseur a la largeur de la fenêtre.'),
  itemM('Recadrage bannière', '440 · fenêtre 392 × 169 (44:19)', MD.goalCrop(), 'Même geste ; la fenêtre prend toute la largeur du corps.'),
  itemM('Agrandissement', '240 × 240 · sans cadre', MD.logoZoom(), 'L’image seule, rayon 12, ombre, sur le voile. Un clic n’importe où ou Échap la ferme.'),
  `<h2>États</h2>`,
  itemM('Champ refusé', 'bordure et aide en negative', MD.fieldError()),
  itemM('Échec de l’enregistrement', 'bannière en tête du corps', MD.failed(), 'La modale reste ouverte ; la bannière (icône negative) dit ce qui a échoué. Les champs gardent la saisie.'),
  itemM('Enregistrement en cours', 'roue dans le bouton principal', MD.busy(), 'La roue remplace l’icône, le libellé reste, la largeur ne bouge pas. Les autres actions et les champs sont désactivés ; un second clic ne fait rien. Une confirmation suit la même règle.'),
  itemM('Chargement', 'silhouette du corps', MD.loading(), 'Pas de roue au centre : la silhouette du corps en blocs hover, qui pulse comme celle des panneaux.'),
  itemM('Chargement impossible', 'bannière et « Réessayer »', MD.loadError()),
  itemM('Corps qui défile', 'filets sous l’en-tête et sur le pied', MD.long(), 'La modale atteint la hauteur de la fenêtre moins 24 px en haut et en bas ; seul le corps défile, en-tête et pied restent.'),
  itemM('Titre long', 'le titre passe à la ligne', MD.longTitle(), 'Un titre long passe à la ligne, il n’est jamais tronqué ; la largeur ne change pas.'),
]);

P['m-accounts'] = galleryM('Comptes', 'Ticket #267 · spécifications 05-accounts.md et 16-account-detail.md.', () => [
  itemM('Nouveau compte', `480 · ${SRC}accounts/presentation/account_form.dart`, MD.accountNew()),
  itemM('Nouveau compte, depuis un relevé', '480 · champs repris du relevé', MD.accountFromStatement()),
  itemM('Modifier le compte, carte à débit différé', '480', MD.accountEditCard(), 'Le type « Carte à débit différé » ajoute « Débit de la carte » et « Prélevée sur ». En modification, le solde porte la note qui dit ce qu’une correction décale.'),
  itemM('Archiver ce compte ?', `420 · ${SRC}accounts/presentation/account_archive.dart`, MD.accountArchive(), 'Confirmation simple : l’archivage se défait, le bouton reste à l’encre.'),
  itemM('Lier une carte', `480 · ${SRC}accounts/presentation/link_card_dialog.dart`, MD.linkCard()),
  itemM('Règle de prélèvement de la carte', `480 · ${SRC}accounts/presentation/settlement_rule_dialog.dart`, MD.settlement()),
]);
P['m-profile'] = galleryM('Profil', 'Ticket #268 · spécification 09-settings.md, Profil.', () => [
  itemM('Changer de nom d’utilisateur', `420 · ${SRC}auth/presentation/display_name_modal.dart`, MD.displayName()),
  itemM('Changer le mot de passe', `420 · ${SRC}auth/presentation/password_change_modal.dart`, MD.password()),
  itemM('Changer le mot de passe, mot de passe actuel refusé', '420', MD.passwordWrong()),
  itemM('Nouveau code de récupération, mot de passe', `480 · ${SRC}auth/presentation/recovery_code_modal.dart`, MD.recoveryAsk()),
  itemM('Nouveau code de récupération, code affiché', '480 · sans issue', MD.recoveryShown()),
  itemM('Recadrer la photo', `420 · ${SRC}auth/presentation/avatar_crop_modal.dart`, MD.avatarCrop(), 'Recadrage carré. Le cercle montre ce que l’avatar rond gardera ; le reste prend le voile scrim. Le cercle est dessiné sur la photo, pas sur le thème : filet blanc à 80 % doublé d’un filet noir à 30 %, lisible sur une photo claire comme sombre.'),
]);
P['m-institutions'] = galleryM('Établissements', 'Ticket #785 · spécification 09-settings.md, Établissements.', () => [
  itemM('Modifier l’établissement', `480 · ${SRC}settings/presentation/institution_edit_modal.dart`, MD.institution(), 'Le nom et le logo sont enregistrés ensemble. Rien ne change avant « Enregistrer ».'),
  itemM('Modifier l’établissement, sans logo', '480', MD.institutionNoLogo()),
  itemM('Modifier l’établissement, image refusée', '480', MD.institutionNoLogo('Ce fichier n’est pas une image PNG, JPEG ou WebP.')),
  itemM('Modifier l’établissement, nom déjà utilisé', '480', MD.institutionMerge(), 'S’affiche après « Enregistrer ». Le nom modifié, le champ Logo revient.'),
]);
P['m-data'] = galleryM('Paramètres, données', 'Ticket #269 · spécification 09-settings.md, Données.', () => [
  itemM('Restaurer cette sauvegarde ?', `500 · ${SRC}settings/presentation/restore_confirm_modal.dart`, MD.restore(), 'La sauvegarde à côté des données qu’elle remplace. Le texte d’état warning apparaît quand la sauvegarde est antérieure au dernier import. « Exporter d’abord », fantôme à gauche, enregistre une sauvegarde des données actuelles sans fermer la modale. Même action dans la réinitialisation.'),
  itemM('Restaurer cette sauvegarde ?, sauvegarde récente', '500', MD.restore({ older: false }), 'Rien ne s’affiche quand la sauvegarde est aussi récente que le dernier import.'),
  itemM('Restaurer cette sauvegarde ?, sauvegarde enregistrée', '500', MD.restore({ saved: true }), 'Après « Exporter d’abord », le texte d’état positive remplace le bouton jusqu’à la fermeture et tient lieu de toast. Le focus passe sur « Annuler ».'),
  itemM('Réinitialiser la base de données ?', `500 · ${SRC}settings/presentation/reset_confirm_modal.dart`, MD.reset(), '« Tout supprimer » reste désactivé tant que le champ ne contient pas « supprimer », en majuscules ou en minuscules.'),
  itemM('Réinitialiser la base de données ?, mot saisi', '500', MD.reset('supprimer')),
]);
P['m-categories'] = galleryM('Catégories', 'Ticket #270 · spécification 08-categories-rules.md.', () => [
  itemM('Nouvelle catégorie', `480 · ${SRC}categories/presentation/category_form_modal.dart`, MD.categoryNew(), 'Icône : le jeu Lucide retenu, cases de 32 px, la case choisie en hover avec un contour accent. Couleur : les sept emplacements en carrés de 20 px.'),
  itemM('Nouvelle sous-catégorie', '480 · parent choisi', MD.categorySub(), 'Avec un parent, Type, Icône et Couleur disparaissent et le chapeau reprend l’étiquette du parent.'),
  itemM('Modifier la catégorie', '480', MD.categoryEdit()),
  itemM('Supprimer une catégorie', `480 · ${SRC}categories/presentation/category_delete.dart`, MD.categoryDelete()),
]);
P['m-rules'] = galleryM('Règles', 'Ticket #271 · spécification 08-categories-rules.md.', () => [
  itemM('Modifier la règle', `520 · ${SRC}rules/presentation/rule_editor_modal.dart`, MD.ruleEdit()),
  itemM('Nouvelle règle', '520', MD.ruleEdit({ isNew: 1 })),
  itemM('Supprimer une règle', '480', MD.ruleDelete()),
  itemM('Recadrer le logo', `420 · ${SRC}rules/presentation/rule_logo_field.dart`, MD.ruleLogoCrop()),
  itemM('Logo depuis une adresse', '420', MD.ruleLogoUrl()),
  itemM('Logo depuis une adresse, refusé', '420', MD.ruleLogoUrl(true)),
  itemM('Agrandir le logo', `240 · frontend/lib/core/widgets/logo_zoom.dart`, MD.logoZoom()),
  itemM('Exporter mes règles', `560 · ${SRC}rules/presentation/rule_pack_export_sheet.dart`, MD.packExport(), 'Le fichier lui-même, en Geist Mono dans un puits field de 168 px qui défile : ce qui quitte la machine se lit avant d’être enregistré.'),
  itemM('Importer un pack, aperçu', `560 · ${SRC}rules/presentation/rule_pack_import_sheet.dart`, MD.packImport(), 'Titre : le nom du pack. Les règles en table standard sans en-tête : logo ou monogramme, motif, catégorie.'),
  itemM('Importer un pack, logos en cours', '560', MD.packProgress(), 'Les règles sont déjà importées : « Arrêter les téléchargements » ferme la modale, et les logos non téléchargés rejoignent le bilan « logos non ajoutés ».'),
  itemM('Ce fichier n’a pas été accepté', '480', MD.packRefused()),
  itemM('Logos non ajoutés', '480', MD.packLogoFailures()),
]);
P['m-transactions'] = galleryM('Transactions', 'Ticket #272 · spécification 07-transactions.md.', () => [
  itemM('Toujours catégoriser ainsi', `520 · ${SRC}transactions/presentation/always_categorize_modal.dart`, MD.always()),
  itemM('Période', `420 · ${SRC}transactions/presentation/date_range_modal.dart`, MD.period()),
  itemM('Période, dates inversées', '420', MD.period(true)),
]);
P['m-subscriptions'] = galleryM('Abonnements', 'Ticket #273 · spécifications 10-subscriptions.md et 07-transactions.md.', () => [
  itemM('Modifier le paiement récurrent', `480 · ${SRC}recurring/presentation/series_form_modal.dart`, MD.seriesEdit()),
  itemM('Choisir la catégorie depuis « Non catégorisé »', `230 · ${SRC}recurring/presentation/series_detail.dart, ${SRC}categories/presentation/category_picker.dart`, MD.seriesCategory(), 'Dans le détail d’une série sans catégorie, « Non catégorisé » ouvre le sélecteur des transactions. Le choix est enregistré sur la série seule : ses opérations, les règles et « À vérifier » ne changent pas. Une catégorie déjà choisie se modifie par « Modifier ».'),
  itemM('Ajouter à une série', `560 · ${SRC}recurring/presentation/add_charges_dialog.dart`, MD.addCharges()),
  itemM('Marquer comme récurrent, aperçu', `520 · ${SRC}recurring/presentation/mark_recurring_dialog.dart`, MD.markRecurring(), 'La confiance est un texte d’état, sans pastille ; les raisons suivent sur une ligne 12 textSecondary.'),
  itemM('Marquer comme récurrent, confiance faible', '520', MD.markRecurringLow()),
  itemM('Marquer comme récurrent, série existante', '520', MD.markRecurringExisting()),
  itemM('Marquer comme récurrent, choisir une série', `520 · ${SRC}recurring/presentation/series_picker.dart`, MD.seriesPicker(), '« Retour à l’aperçu » en action fantôme à gauche, puis « Annuler » et « Confirmer ». Lignes de 48 px, rayon 4 ; la série choisie prend accentSoft et une coche, sa ligne de détail passe en textSecondary.'),
]);
P['m-goals'] = galleryM('Objectifs', 'Ticket #274 · spécification 11-goals.md.', () => [
  itemM('Nouvel objectif', `440 · ${SRC}goals/presentation/goal_form_modal.dart`, MD.goalForm()),
  itemM('Nouvelle allocation', `440 · ${SRC}goals/presentation/allocation_modal.dart`, MD.allocation()),
  itemM('Supprimer une allocation', `440 · ${SRC}goals/presentation/delete_allocation_modal.dart`, MD.allocationDelete()),
  itemM('Recadrer l’image', `440 · ${SRC}goals/presentation/goal_image_crop_modal.dart`, MD.goalCrop()),
]);
P['m-loans'] = galleryM('Crédits', 'Ticket #275 · spécification 12-credits.md.', () => [
  itemM('Modifier le crédit', `600 · ${SRC}mortgages/presentation/mortgage_form_modal.dart`, MD.loanForm(), 'Grille à deux colonnes, 16 px de gouttière. « Mensualité calculée » se met à jour à la saisie ; sans capital, taux ou durée : « Renseignez le capital, le taux et la durée. »'),
  itemM('Nouveau crédit', '600', MD.loanForm(false)),
  itemM('Supprimer un crédit', '440', MD.loanDelete()),
]);
P['m-networth'] = galleryM('Synthèse', 'Ticket #276 · spécification 15-synthese.md.', () => [
  itemM('Nouveau bien', `620 · ${SRC}properties/presentation/property_form_modal.dart`, MD.property(), 'Libellé et adresse sur toute la largeur, puis nature et quote-part, estimation, acquisition : aucune case vide. La quote-part porte « part : {montant} » à droite de son libellé, mis à jour à la saisie.'),
  itemM('Nouvelle estimation', '420', MD.revalue()),
  itemM('Historique déclaré', `560 · ${SRC}networth/presentation/declared_balances_modal.dart`, MD.declared(), 'Une modale qui édite une liste : la ligne de saisie porte l’action principale, la liste suit en lignes de 36 px, le pied n’a que « Fermer ». Les boutons icône (modifier, supprimer) sont fantômes. Un mois couvert par vos imports est grisé et ne garde que « Supprimer » : son chiffre déclaré n’est plus utilisé.'),
]);
P['m-investments'] = galleryM('Placements', 'Spécification 17-placements.md : toutes les modales à 440 px.', () => [
  itemM('Nouveau placement', '440', MD.investmentForm(), 'Les deux montants facultatifs n’existent qu’à la création ; « Versements déjà effectués » crée un seul versement à la date d’ouverture.'),
  itemM('Modifier le placement', '440 · action tertiaire à gauche', MD.investmentForm(true)),
  itemM('Saisir la valeur', '440', MD.investmentValue(), 'Le chapeau nomme le placement. La date vaut aujourd’hui par défaut et ne peut pas être dans le futur.'),
  itemM('Versement ou retrait', '440', MD.investmentMove(), 'Transaction liée : les virements récents du même montant, libellé en Geist Mono.'),
  itemM('Clôturer ce placement ?', '440 · principal encre', MD.investmentClose(), 'Sans perte : l’historique reste et le placement reste listé, donc le principal reste encre.'),
  itemM('Supprimer le placement « PEA » ?', '440 · bouton plein negative', MD.investmentDelete()),
]);
P['m-simulator'] = galleryM('Simulateur', 'Ticket #277 · spécification 14-simulateur.md. « Déclarer un revenu » ouvre Paramètres › Préférences, pas une modale (09-settings.md).', () => [
  itemM('Enregistrer le scénario', `420 · ${SRC}simulator/presentation/scenario_list.dart`, MD.saveScenario()),
  itemM('Renommer le scénario', '420', MD.renameScenario()),
]);

/* the frame in context: the rule editor over Catégories et règles */
P['m-context'] = () => P.categories() + `<div style="position:absolute;inset:0;background:var(--scrim);display:grid;place-items:center;z-index:10">${MD.ruleEdit()}</div>`;

/* ════════ v6: the title bar and its window controls ════════ */
const WC = (st = {}) => `<div class="wc" role="group" aria-label="Fenêtre">${[['min', 'minus', 'Réduire'], ['max', st.max ? 'copy' : 'square', st.max ? 'Restaurer' : 'Agrandir'], ['x', 'x', 'Fermer']].map(([k, ic, l]) => `<span class="${k === 'x' ? 'x' : ''} ${st.hover === k ? 'h-on' : ''} ${st.press === k ? 'p-on' : ''}" title="${l}" aria-label="${l}">${I(ic)}</span>`).join('')}</div>`;
const barStrip = (t, st = {}, o = {}) => `<div class="app strip" data-theme="${t}" data-accent="encre" data-tex="off"><header class="top win ${st.idle ? 'idle' : ''}">${o.crumb ? `<span class="crumb">${o.crumb} /</span>` : ''}<h1>${o.title || 'Tableau de bord'}</h1><span class="sp ${o.drag ? 'drag' : ''}" style="align-self:stretch"></span>${o.actions ?? MONTH}${WC(st)}</header></div>`;
const STATES = [['Repos', {}], ['Survol de « Réduire »', { hover: 'min' }], ['Survol de « Agrandir »', { hover: 'max' }], ['Appui sur « Agrandir »', { press: 'max' }], ['Survol de « Fermer »', { hover: 'x' }], ['Appui sur « Fermer »', { press: 'x' }], ['Fenêtre agrandie : « Restaurer »', { max: 1 }], ['Fenêtre inactive', { idle: 1 }], ['Fenêtre inactive, survol de « Réduire »', { idle: 1, hover: 'min' }], ['Fenêtre inactive, appui sur « Fermer »', { idle: 1, press: 'x' }]];
const MACL = `<span class="mac" aria-hidden="true"><i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i></span>`;
const macCollapsedStrip = t => `<div class="app strip" data-theme="${t}" data-accent="encre" data-tex="off" style="display:grid!important;grid-template-columns:56px 1fr;position:relative"><div style="background:var(--rail);border-right:1px solid var(--line);height:48px"></div><header class="top" style="padding-left:24px"><h1>Tableau de bord</h1><span class="sp drag" style="align-self:stretch"></span>${MONTH}</header><span style="position:absolute;left:16px;top:0;height:48px;display:flex;align-items:center">${MACL}</span></div>`;
const macAuthStrip = t => `<div class="app strip" data-theme="${t}" data-accent="encre" data-tex="off" style="position:relative;height:120px!important"><span style="position:absolute;left:16px;top:0;height:48px;display:flex;align-items:center">${MACL}</span><div class="drag" style="position:absolute;inset:0 0 auto 84px;height:48px"></div><div class="col t3 sm" style="position:absolute;inset:60px 0 0;align-items:center">Écran de connexion sur macOS</div></div>`;
const macStrip = t => `<div class="app strip" data-theme="${t}" data-accent="encre" data-tex="off" style="display:grid!important;grid-template-columns:224px 1fr"><div style="background:var(--rail);border-right:1px solid var(--line);height:48px;display:flex;align-items:center;gap:14px;padding-left:16px">${MACL}<span class="brand drag" style="padding:0;flex:1;align-self:stretch">${MARK}Bastide</span></div><header class="top"><h1>Tableau de bord</h1><span class="sp drag" style="align-self:stretch"></span>${MONTH}</header></div>`;
const winStrip = t => `<div class="app strip" data-theme="${t}" data-accent="encre" data-tex="off" style="display:grid!important;grid-template-columns:224px 1fr"><div class="drag" style="background:var(--rail);border-right:1px solid var(--line);height:48px;display:flex;align-items:center;padding:0 16px"><span class="brand" style="padding:0">${MARK}Bastide</span></div><header class="top win"><h1>Tableau de bord</h1><span class="sp drag" style="align-self:stretch"></span>${MONTH}${SEARCH}${WC()}</header></div>`;
const authStrip = t => `<div class="app strip" data-theme="${t}" data-accent="encre" data-tex="off" style="position:relative;height:120px!important"><div class="drag" style="position:absolute;inset:0 138px auto 0;height:48px"></div><div style="position:absolute;top:0;right:0;height:48px;display:flex">${WC()}</div><div class="col t3 sm" style="position:absolute;inset:60px 0 0;align-items:center">Écran de connexion, sans barre de titre</div></div>`;
P.window = theme => `<div class="app mg-page" data-theme="${theme}" data-accent="encre" data-tex="off">
  <h2>Barre de titre et contrôles de la fenêtre</h2>
  <p>La barre de titre native disparaît : la barre de 48 px de l’application porte réduire, agrandir ou restaurer, et fermer, collés à son bord droit après les contrôles du panneau. Tous les panneaux de cette proposition les montrent. Règles écrites : 00-design-system.md §5 « Window controls ».</p>
  <dl class="spec" style="margin-top:16px">
    <dt>Bouton</dt><dd>46 × 48, sans bordure ni rayon, icône Lucide 16 px textSecondary : minus, square (agrandir), copy (restaurer), x.</dd>
    <dt>Place</dt><dd>À 8 px du dernier contrôle du panneau ; la barre perd son padding droit, le bouton « Fermer » touche le coin de la fenêtre.</dd>
    <dt>Survol, appui</dt><dd>Survol : fond hover, icône text. Appui : fond lineStrong. « Fermer » : fond negative, icône bg ; à l’appui, negative à 85 % sur text, donc plus clair en sombre et plus foncé en clair, comme le survol du bouton principal. Changement immédiat.</dd>
    <dt>Fenêtre inactive</dt><dd>Le titre et les icônes passent en textTertiary ; le survol et l’appui gardent leurs couleurs.</dd>
    <dt>Zone de déplacement</dt><dd>Toute la partie vide de la barre de titre et la ligne de marque de la barre latérale (hachurées ci-dessous). Un double-clic agrandit ou restaure. Les contrôles, le fil d’Ariane et le titre ne déplacent pas la fenêtre.</dd>
    <dt>Infobulles</dt><dd>« Réduire », « Agrandir » / « Restaurer », « Fermer » ; mêmes libellés pour l’accessibilité.</dd>
    <dt>macOS</dt><dd>Les trois pastilles du système, dessinées par macOS, à 16 px du bord gauche dans la ligne de marque ; la marque les suit à 14 px ; pas de contrôles à droite. Les pastilles ne déplacent pas la fenêtre ; le reste de la ligne de marque, si. Barre latérale repliée : les pastilles gardent leur place et débordent de 12 px sur la barre de titre, dont le padding de 24 px laisse 12 px avant le titre ; la marque disparaît du rail. Écrans d’accès : les pastilles en haut à gauche, la bande des 48 px déplace la fenêtre.</dd>
    <dt>Écrans d’accès</dt><dd>Sans barre de titre : les trois contrôles flottent dans le coin haut droit, et la bande des 48 px du haut déplace la fenêtre.</dd></dl>
  <h2>États</h2>
  ${STATES.map(([l, st]) => `<div class="mg-item"><div class="cap"><b>${l}</b></div><div class="mg-row">${['dark', 'light'].map(t => barStrip(t, st)).join('')}</div></div>`).join('')}
  <h2>Zone de déplacement</h2>
  <p>Hachures : ce qui déplace la fenêtre. Windows et Linux.</p>
  ${['dark', 'light'].map(t => `<div class="mg-item">${winStrip(t)}</div>`).join('')}
  <h2>macOS</h2>
  ${['dark', 'light'].map(t => `<div class="mg-item">${macStrip(t)}</div>`).join('')}
  <h2>macOS, barre latérale repliée</h2>
  ${['dark', 'light'].map(t => `<div class="mg-item">${macCollapsedStrip(t)}</div>`).join('')}
  <h2>macOS, écrans d’accès</h2>
  <div class="mg-row" style="margin-top:16px">${['dark', 'light'].map(macAuthStrip).join('')}</div>
  <h2>Écrans d’accès</h2>
  <div class="mg-row" style="margin-top:16px">${['dark', 'light'].map(authStrip).join('')}</div>
</div>`;

/* ════════ Viewer ════════ */
const LIST = [['Système', [['system', 'Système de design'], ['motion', 'Mouvement'], ['logos', 'Logo'], ['textures', 'Texture'], ['splash', 'Écran d’installation']]], ['Accès', [['login', 'Connexion'], ['register', 'Inscription']]],
  ['Vue d’ensemble', [['dashboard', 'Tableau de bord'], ['accounts', 'Comptes'], ['account', 'Détail d’un compte'], ['transactions', 'Transactions']]],
  ['Gestion', [['imports', 'Imports'], ['categories', 'Catégories et règles'], ['subscriptions', 'Abonnements'], ['goals', 'Objectifs']]],
  ['Patrimoine', [['loans', 'Crédits'], ['investments', 'Placements'], ['simulator', 'Simulateur'], ['networth', 'Synthèse']]], ['Réglages', [['settings', 'Paramètres']]],
  ['Fenêtre', [['window', 'Barre de titre']]],
  ['Modales', [['m-frame', 'Cadre commun'], ['m-context', 'En situation'], ['m-accounts', 'Comptes'], ['m-profile', 'Profil'], ['m-institutions', 'Établissements'], ['m-data', 'Paramètres, données'], ['m-categories', 'Catégories'], ['m-rules', 'Règles'], ['m-transactions', 'Transactions'], ['m-subscriptions', 'Abonnements'], ['m-goals', 'Objectifs'], ['m-loans', 'Crédits'], ['m-investments', 'Placements'], ['m-networth', 'Synthèse'], ['m-simulator', 'Simulateur']]]];
const S = Object.assign({ panel: 'dashboard', variant: 'A', theme: 'dark', accent: 'encre', icons: 'grid', bare: '' }, Object.fromEntries(new URLSearchParams(location.hash.slice(1))));
S.accent = 'encre';
P.motion = MOTION.page;
const DOCS = ['system', 'motion', 'logos', 'textures', 'splash', 'window', 'm-frame', 'm-accounts', 'm-profile', 'm-institutions', 'm-data', 'm-categories', 'm-rules', 'm-transactions', 'm-subscriptions', 'm-goals', 'm-loans', 'm-investments', 'm-networth', 'm-simulator'];
S.logo = 'plan'; S.tex = 'tomettes';
const $ = s => document.querySelector(s);
/* 00 §3 « No-break spaces »: thousands take U+202F, a unit U+00A0, a day and its month U+00A0, as the app's formatters write them */
const MONTHS = String.raw`janv\.|févr\.|mars|avr\.|mai|juin|juil\.|août|sept\.|oct\.|nov\.|déc\.|janvier|février|avril|juillet|septembre|octobre|novembre|décembre`;
const NOBREAK = [[/(\d) (?=\d{3}(?!\d))/g, '$1\u202f'], [/(\d) (?=(?:k?€|%|×)(?!\p{L}))/gu, '$1\u00a0'], [new RegExp(String.raw`(?<![\d,])(\d{1,2}|1er) (?=(?:${MONTHS})(?!\p{L}))`, 'gu'), '$1\u00a0']];
function noBreak(root) {
  const w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  for (let n; (n = w.nextNode());) { const t = NOBREAK.reduce((v, [re, to]) => v.replace(re, to), n.nodeValue); if (t !== n.nodeValue) n.nodeValue = t; }
}
function render() {
  MARK = markSvg(S.logo); TEX = S.tex !== 'off' || S.panel === 'textures';
  const p = P[S.panel], fit = $('#fit'), multi = typeof p === 'object';
  if (multi && !p[S.variant]) S.variant = 'A';
  let html = DOCS.includes(S.panel) ? p(S.theme, S.accent) : multi ? p[S.variant][1]() : p();
  if (!DOCS.includes(S.panel)) html = html.startsWith('<div class="app') ? html.replace('<div class="app', `<div data-theme="${S.theme}" data-accent="${S.accent}" data-tex="${S.tex}" class="app`) : `<div class="app" data-theme="${S.theme}" data-accent="${S.accent}" data-tex="${S.tex}">${html}</div>`;
  fit.innerHTML = html; fit.classList.toggle('doc', DOCS.includes(S.panel)); noBreak(fit);
  $('#g-var').style.display = multi ? '' : 'none';
  $('#g-motion').style.display = S.panel === 'motion' ? '' : 'none';
  $('#s-var').innerHTML = multi ? Object.entries(p).map(([k, v]) => `<button data-v="${k}">${v[0]}</button>`).join('') : '';
  for (const [id, key] of [['#s-var', 'variant'], ['#s-theme', 'theme'], ['#s-icons', 'icons']]) document.querySelectorAll(id + ' button').forEach(b => { b.setAttribute('aria-pressed', b.dataset.v === S[key]); b.onclick = () => { S[key] = b.dataset.v; render(); }; });
  document.querySelectorAll('#v-nav button').forEach(b => b.setAttribute('aria-current', b.dataset.v === S.panel));
  history.replaceState(null, '', '#' + new URLSearchParams(S));
  if (window.lucide) lucide.createIcons();
  if (S.icons === 'grid') gridIcons(fit);
  scale();
  if (S.panel === 'motion') MOTION.init(fit);
}
function scale() {
  if (S.bare) return; const st = $('.v-stage'), fit = $('#fit'), k = Math.min(1, (st.clientWidth - 40) / 1440);
  fit.style.transform = `scale(${k})`; fit.style.marginBottom = `${-(fit.offsetHeight * (1 - k))}px`; fit.style.marginRight = `${-(1440 * (1 - k))}px`;
}
if (S.bare) document.body.classList.add('bare');
$('#v-nav').innerHTML = LIST.map(([g, items]) => `<p>${g}</p>` + items.map(([id, l]) => `<button data-v="${id}">${l}</button>`).join('')).join('');
document.querySelectorAll('#v-nav button').forEach(b => b.onclick = () => { S.panel = b.dataset.v; render(); });
MOTION.controls($('#g-motion'), render);
addEventListener('resize', scale); render();

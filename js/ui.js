// HAFRIYAT — HUD, objective tracker, tool belt, minimap & navigation, dispatch tablet, city map, truck storage, depot, results
(function () {
  const G = window.G, U = G.U, esc = U.esc, tr = G.t;
  const UI = (G.UI = { panel: null, sel: null, tab: 'reports', waypoint: null, _p: null });
  const $ = (id) => document.getElementById(id);
  let E = {};
  const icon = (id) => G.Items.svg(id);
  const toolName = (id) => tr(G.Items.TOOLS[id].name);
  const matName = (k) => tr(G.Items.MATS[k].name);
  const mmss = (s) => { s = Math.max(0, Math.round(s)); return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0'); };
  UI.fmtDist = (m) => (m < 25 ? tr('Here') : m >= 1000 ? tr('{n} km', { n: (m / 1000).toFixed(1) }) : tr('{n} m', { n: Math.round(m / 10) * 10 }));

  UI.init = () => {
    for (const id of ['hud', 'tracker', 'sMoney', 'sClock', 'sLevel', 'sRep', 'sXp', 'mini', 'miniCap', 'nav', 'navDist', 'navName', 'toasts', 'radio', 'radioFrom', 'radioText', 'vHp', 'vSt', 'carry', 'belt', 'speedo', 'spd', 'spdFlags', 'prompt', 'meter', 'keys', 'hurt', 'panel', 'sheet', 'fade', 'cross']) E[id] = $(id);
    E.mctx = E.mini.getContext('2d');
    setupMini();
    addEventListener('resize', setupMini);
    buildMapImage();
    E.sheet.addEventListener('click', onSheetClick);
    E.sheet.addEventListener('input', (e) => { if (e.target.id === 'vol') { G.Audio.setMaster(+e.target.value); try { localStorage.setItem('hafriyat_vol', e.target.value); } catch (er) {} } });
    E.panel.addEventListener('mousedown', (e) => { if (e.target === E.panel) UI.close(); });
  };
  // language switch: everything drawn from data is re-rendered in the new language
  UI.relang = () => { if (!E.hud) return; beltKey = ''; buildMapImage(); UI.refresh(); if (UI.panel) UI.render(); };

  // ---------------- toasts, radio, prompt ----------------
  UI.toast = (text, kind, secs) => {
    const d = document.createElement('div'); d.className = 'toast ' + (kind || ''); d.textContent = tr(text);
    E.toasts.appendChild(d);
    while (E.toasts.children.length > 4) E.toasts.removeChild(E.toasts.firstChild);
    setTimeout(() => d.remove(), (secs || 3) * 1000);
  };
  const radioQ = []; let radioT = 0, radioCur = null, radioChars = 0;
  UI.radio = (from, text) => { radioQ.push({ from, text: tr(text) }); };
  UI.prompt = (title, sub, kind, prog) => { UI._p = title ? { title, sub, kind, prog } : UI._p && UI._p.ctx ? UI._p : null; };
  UI.ctxPrompt = (title, sub) => { if (!UI._p) UI._p = { title, sub, kind: 'ok', ctx: true }; };
  let hurtV = 0;
  UI.flashHurt = (k) => { hurtV = Math.min(1, hurtV + 0.4 + k); };

  // ---------------- objective tracker ----------------
  const meNow = () => (G.Player.inVehicle ? { x: G.Truck.x, z: G.Truck.z } : { x: G.Player.x, z: G.Player.z });
  function stepCount(s) {
    const tg = Array.isArray(s.targets) ? s.targets : [];
    return tg.length > 1 || (tg[0] && tg[0].n > 1) ? ` (${tg.reduce((a, b) => a + b.done, 0)}/${tg.reduce((a, b) => a + b.n, 0)})` : '';
  }
  // what the current step needs: tools (highlighted when equipped) and materials (with carried count)
  function needsHtml(m) {
    const st = m.steps[m.i]; if (!st || !Array.isArray(st.targets)) return '';
    const tools = new Set(), mats = new Set(); let hand = false;
    for (const t of st.targets) {
      if (t.done >= t.n) continue;
      if (t.tool === 'hand') hand = true; else (Array.isArray(t.tool) ? t.tool : [t.tool]).forEach((x) => tools.add(x));
      if (t.mat) mats.add(t.mat);
    }
    const P = G.Player, S = G.S;
    let h = [...tools].map((id) => `<span class="need-t ${P.tool === id ? 'ok' : S.owned[id] ? '' : 'miss'}">${icon(id)}${esc(toolName(id))}</span>`).join(`<span class="or">${esc(tr('or'))}</span>`);
    if (hand) h += `<span class="need-t ${tools.size ? '' : 'ok'}"><kbd>E</kbd>${esc(tr('By hand'))}</span>`;
    for (const k of mats) h += `<span class="need-t ${S.carry[k] > 0 ? 'ok' : 'miss'}"><i class="sw" style="background:${G.Items.MATS[k].color}"></i>${esc(matName(k))} ×${S.carry[k]}</span>`;
    return h ? `<div class="tk-need">${h}</div>` : '';
  }
  function renderTracker() {
    const m = G.Missions.active;
    if (!m) {
      const n = G.Missions.pending.length;
      E.tracker.className = 'idle';
      E.tracker.innerHTML = `<div class="tk-kicker">${esc(tr('Current mission'))}</div><h3>${esc(tr('No active work order'))}</h3>
        <ul class="tk-steps"><li class="cur"><span class="mk"></span><span>${n ? esc(tr(n > 1 ? '{n} reports waiting.' : '{n} report waiting.', { n })) + ' ' + tr('Press {k} to open dispatch.', { k: '<kbd>Tab</kbd>' }) : esc(tr('Waiting for citizen reports… Drive around, restock at the depot.'))}</span></li></ul>`;
      return;
    }
    E.tracker.className = '';
    const M = G.Missions, P = M.PRI[m.r.pri];
    const items = [{ text: tr('Reach the report location'), st: m.arrived ? 'done' : 'cur' }];
    m.steps.forEach((s, i) => items.push({ text: tr(s.text, s.tp), st: m.complete || i < m.i ? 'done' : i === m.i && m.arrived ? 'cur' : 'todo', s }));
    items.push({ text: tr('Submit the work order (Tab)'), st: m.complete ? 'cur' : 'todo' });
    let ci = items.findIndex((x) => x.st === 'cur'); if (ci < 0) ci = 0;
    const WIN = 6;
    let from = Math.max(0, ci - 2); const to = Math.min(items.length, from + WIN); from = Math.max(0, to - WIN);
    const doneN = items.filter((x) => x.st === 'done').length;
    const li = (x) => {
      const cur = x.st === 'cur';
      let h = `<li class="${x.st}"><span class="mk">${x.st === 'done' ? '✓' : ''}</span><span>${esc(x.text)}${cur && x.s ? stepCount(x.s) : ''}`;
      if (cur && x.s) { if (x.s.hint) h += `<small class="tk-hint">${esc(tr(x.s.hint))}</small>`; h += needsHtml(m); }
      return h + '</span></li>';
    };
    // live values
    const t = { x: m.site.x, z: m.site.z }, me = meNow(), d = Math.hypot(t.x - me.x, t.z - me.z), dRoute = navRoute && !m.complete ? Math.max(d, navLen) : d;
    const el = G.realTime - m.t0, par = m.r.par;
    const sec = [
      [m.ev.safety === 0, tr('No injuries on site')],
      [m.ev.dmg === 0, tr('No vehicle damage')],
      [el <= par, tr('Finish within {t}', { t: mmss(par) }) + ` <b class="tnum">${mmss(el)}</b>`],
    ];
    E.tracker.innerHTML = `<div class="tk-kicker">${esc(tr('Current mission'))}<span class="pri" style="background:${P[2]}">${esc(tr(P[0]))}</span></div>
      <h3>${esc(tr(m.r.title))}</h3>
      <div class="tk-meta"><bdi>${esc(m.r.no)}</bdi> · ${esc(G.place(m.site.street))}</div>
      <div class="tk-dist ${m.complete ? 'ok' : d < 30 ? 'here' : ''}">${pinSvg}<span>${m.complete ? esc(tr('Repair complete')) : d < 30 ? esc(tr('On site')) : esc(tr('Distance to site')) + ' <b class="tnum">' + esc(UI.fmtDist(dRoute)) + '</b>'}</span></div>
      <div class="tk-goal"><b>${esc(tr('Main objective'))}:</b> ${esc(tr(m.T.goal))}</div>
      <div class="tk-prog"><i style="width:${Math.round((doneN / items.length) * 100)}%"></i></div><div class="tk-count">${esc(tr('{a} of {b} tasks complete', { a: doneN, b: items.length }))}</div>
      <ul class="tk-steps">${from ? `<li class="more">${esc(tr('+{n} completed', { n: from }))}</li>` : ''}${items.slice(from, to).map(li).join('')}${to < items.length ? `<li class="more">${esc(tr('+{n} more', { n: items.length - to }))}</li>` : ''}</ul>
      ${m.complete ? `<div class="done-banner">${esc(tr('Repair complete — press Tab to submit the work order'))}</div>` : ''}
      <div class="tk-sec"><div class="tk-sh">${esc(tr('Secondary objectives'))}</div>${sec.map(([ok, h]) => `<div class="${ok ? 'ok' : 'bad'}"><span class="mk">${ok ? '✓' : '✗'}</span><span>${h}</span></div>`).join('')}</div>`;
  }
  const pinSvg = '<svg viewBox="0 0 24 24" class="pin"><path d="M12 2a7 7 0 0 0-7 7c0 5 7 13 7 13s7-8 7-13a7 7 0 0 0-7-7z" fill="currentColor"/><circle cx="12" cy="9" r="2.6" fill="#0e1614"/></svg>';

  // ---------------- tool belt ----------------
  let beltKey = '';
  function renderBelt() {
    const S = G.S, P = G.Player, cap = G.Items.beltCap();
    const key = [S.belt.join(','), cap, P.tool, S.carry.flare, S.carry.medkit, G.lang, P.inVehicle].join('|');
    if (key === beltKey) return;
    const prevTool = beltKey ? beltKey.split('|')[2] : '';
    beltKey = key;
    let slots = '';
    for (let i = 0; i < cap; i++) {
      const id = S.belt[i];
      if (!id) { slots += `<div class="slot empty" title="${esc(tr('Empty slot'))}"><b class="k">${i + 1}</b></div>`; continue; }
      const on = P.tool === id;
      slots += `<div class="slot${on ? ' on' : ''}${on && prevTool !== id ? ' pop' : ''}" title="${esc(toolName(id))}"><b class="k">${i + 1}</b>${icon(id)}</div>`;
    }
    const cons = (k, keyL) => `<div class="slot cons${S.carry[k] ? '' : ' zero'}" title="${esc(matName(k))}"><b class="k">${keyL}</b>${icon(k)}<span class="qty">×${S.carry[k]}</span></div>`;
    const name = P.tool ? `<div class="bname"><b>${esc(toolName(P.tool))}</b><span>${esc(tr(G.Items.TOOLS[P.tool].desc))}</span></div>`
      : `<div class="bname dim"><span>${esc(tr('Hands free — press 1–{n} to equip a tool', { n: Math.min(cap, Math.max(1, S.belt.length)) }))}</span></div>`;
    E.belt.innerHTML = name + `<div class="slots">${slots}<span class="sep"></span>${cons('flare', 'G')}${cons('medkit', 'H')}</div>`;
  }

  UI.refresh = () => {
    const S = G.S;
    renderTracker();
    renderBelt();
    const mats = Object.entries(S.carry).filter(([, n]) => n > 0);
    E.carry.innerHTML = mats.length ? mats.map(([k, n]) => `<span class="chip"><i style="background:${G.Items.MATS[k].color}"></i>${esc(matName(k))} ×${n}</span>`).join('') + `<span class="chip tnum">${G.Items.count(S.carry)}/${G.Items.packCap()}</span>` : `<span class="chip">${esc(tr('Hands free — materials are in the truck'))}</span>`;
    if (UI.panel && UI.panel !== 'result' && UI.panel !== 'ko') UI.render();
  };

  // ---------------- per-frame HUD ----------------
  let fadeV = 0, trackT = 0, lastArrived = null;
  UI.update = (dt) => {
    const S = G.S, P = G.Player, T = G.Truck, m = G.Missions.active;
    E.sMoney.textContent = U.money(S.money);
    E.sClock.textContent = U.clock(S.clock);
    E.sLevel.textContent = tr('Engineer Lv {n}', { n: S.level });
    E.sRep.textContent = tr('Rep {n}', { n: S.rep });
    const a = G.xpFor(S.level), b = G.xpFor(S.level + 1);
    E.sXp.style.width = U.clamp(((S.xp - a) / (b - a)) * 100, 0, 100) + '%';
    E.vHp.style.width = P.hp + '%'; E.vHp.style.background = P.hp < 30 ? 'var(--red)' : '';
    E.vSt.style.width = P.st + '%';
    hurtV = Math.max(0, hurtV - dt * 1.4);
    const low = P.hp < 30 ? 0.25 + Math.sin(G.time * 5) * 0.1 : 0;
    E.hurt.style.opacity = Math.max(hurtV, low, (G.Creatures.danger || 0) * 0.25);
    // live tracker values (distance, timer, secondary objectives) + belt state
    trackT -= dt;
    const arr = m ? m.arrived : null;
    if (trackT < 0 || arr !== lastArrived) { trackT = 0.25; lastArrived = arr; renderTracker(); }
    renderBelt();
    // speedo
    E.speedo.hidden = !P.inVehicle;
    E.keys.hidden = P.inVehicle;
    if (P.inVehicle) {
      E.spd.textContent = Math.round(T.speedKmh());
      E.spdFlags.innerHTML = `<i class="${T.lights || G.World.light.night > 0.4 ? 'on' : ''}"><kbd>L</kbd>${esc(tr('lights'))}</i><i class="${T.beacon ? 'on' : ''}"><kbd>B</kbd>${esc(tr('beacon'))}</i><i><kbd>H</kbd>${esc(tr('horn'))}</i><i><kbd>E</kbd>${esc(tr('exit'))}</i>`;
    }
    E.cross.hidden = P.inVehicle || !G.mouse.locked;
    // prompt
    const p = UI._p;
    if (p && !G.uiOpen) {
      E.prompt.hidden = false; E.prompt.className = p.kind || '';
      E.prompt.children[0].textContent = tr(p.title); E.prompt.children[1].textContent = tr(p.sub || '');
      E.prompt.children[2].hidden = p.prog == null; if (p.prog != null) E.prompt.children[2].firstChild.style.width = U.clamp(p.prog * 100, 0, 100) + '%';
    } else E.prompt.hidden = true;
    UI._p = null;
    E.meter.hidden = !G.Missions.metering;
    if (G.Missions.metering) E.meter.querySelector('i').style.left = U.clamp((G.Missions.meter / 1.12) * 100, 0, 100) + '%';
    E.keys.innerHTML = keyHints();
    // radio
    if (!radioCur && radioQ.length) { radioCur = radioQ.shift(); radioT = 0; radioChars = 0; G.Audio.play('radio', null, 0.5); E.radio.hidden = false; E.radioFrom.textContent = tr(radioCur.from) + (radioCur.from === 'Dispatch' ? ' · ' + tr('CH 7') : ''); }
    if (radioCur) {
      radioT += dt; radioChars = Math.min(radioCur.text.length, radioChars + dt * 55);
      E.radioText.textContent = radioCur.text.slice(0, Math.floor(radioChars));
      if (radioT > 2.5 + radioCur.text.length / 22) { radioCur = null; E.radio.hidden = true; }
    }
    drawMini();
    updateNav();
  };
  function keyHints() {
    const P = G.Player, k = (x) => `<kbd>${x}</kbd>`;
    if (P.inVehicle) return '';
    let s = `${k('Tab')} ${tr('dispatch')} ${k('M')} ${tr('map')} ${k('Esc')} ${tr('help')}`;
    if (P.tool === 'flashlight') s += ` · ${k('F')} ${tr('light')}`;
    if (G.S.carry.flare > 0) s += ` · ${k('G')} ${tr('flare')} ×${G.S.carry.flare}`;
    if (G.S.carry.medkit > 0 && P.hp < 100) s += ` · ${k('H')} ${tr('first aid')}`;
    return s;
  }
  UI.setFade = (v) => { fadeV = v; E.fade.style.opacity = v; };

  // ---------------- map image & route ----------------
  const MW = 960, EXT = 240, SC = MW / (EXT * 2);
  let mapImg;
  const toM = (x, z) => [(x + EXT) * SC, (z + EXT) * SC];
  const FONT = '"IBM Plex Sans Arabic", system-ui, sans-serif';
  function buildMapImage() {
    mapImg = mapImg || document.createElement('canvas'); mapImg.width = mapImg.height = MW;
    const g = mapImg.getContext('2d'), W = G.World, R = W.R, RW = W.RW;
    g.fillStyle = '#d4bd92'; g.fillRect(0, 0, MW, MW);
    const COL = { residential: '#efe3cc', commercial: '#cfd9de', shops: '#efd6a8', mosque: '#dcebdd', park: '#93bf6c', depot: '#b5dcc4', construction: '#c7a77a', lotA: '#b7946a', lotB: '#b7946a' };
    for (const b of W.blocks) { const [x, y] = toM(b.cx - 28, b.cz - 28); g.fillStyle = COL[b.type] || '#ddd'; g.fillRect(x, y, 56 * SC, 56 * SC); }
    g.fillStyle = 'rgba(80,60,40,.2)';
    for (const bx of W.boxes) { if (bx.off || bx.x1 - bx.x0 > 60 || bx.z1 - bx.z0 > 60 || bx.h < 2.5) continue; const [x, y] = toM(bx.x0, bx.z0); g.fillRect(x, y, (bx.x1 - bx.x0) * SC, (bx.z1 - bx.z0) * SC); }
    // roads: curb outline, asphalt, then centre dashes; intersections get a lighter box so they read as junctions
    const road = (pad, col) => {
      g.fillStyle = col;
      for (const r of R) { let [x, y] = toM(-W.HALF - RW / 2 - pad, r - RW / 2 - pad); g.fillRect(x, y, (W.HALF * 2 + RW + pad * 2) * SC, (RW + pad * 2) * SC); [x, y] = toM(r - RW / 2 - pad, -W.HALF - RW / 2 - pad); g.fillRect(x, y, (RW + pad * 2) * SC, (W.HALF * 2 + RW + pad * 2) * SC); }
      const [x, y] = toM(R[2] - RW / 2 - pad, -EXT); g.fillRect(x, y, (RW + pad * 2) * SC, (EXT - W.HALF) * SC);
    };
    road(1.2, '#f4efe4'); road(0, '#3d4046');
    g.fillStyle = '#4b4f56';
    for (const a of R) for (const b of R) { const [x, y] = toM(a - RW / 2, b - RW / 2); g.fillRect(x, y, RW * SC, RW * SC); }
    g.strokeStyle = 'rgba(255,214,90,.7)'; g.setLineDash([6, 8]); g.lineWidth = 1.4;
    for (const r of R) { g.beginPath(); let [x, y] = toM(-W.HALF, r); g.moveTo(x, y); [x, y] = toM(W.HALF, r); g.lineTo(x, y); [x, y] = toM(r, -W.HALF); g.moveTo(x, y); [x, y] = toM(r, W.HALF); g.lineTo(x, y); g.stroke(); }
    g.setLineDash([]);
    // mosque dome
    { const [x, y] = toM(0, 0); g.fillStyle = '#2f8f6a'; g.beginPath(); g.arc(x, y, 6.2 * SC, 0, 7); g.fill(); g.fillStyle = '#e9d8b4'; g.beginPath(); g.arc(x, y, 2.4 * SC, 0, 7); g.fill(); }
  }
  UI.route = (from, to) => {
    const W = G.World, R = W.R, N = W.N;
    const node = (p) => ({ i: U.clamp(Math.round((p.x + W.HALF) / W.P), 0, N), k: U.clamp(Math.round((p.z + W.HALF) / W.P), 0, N) });
    const a = node(from), b = node(to);
    // both ends on the same street: drive straight along it instead of detouring through a junction
    if (a.k === b.k && Math.abs(from.z - R[a.k]) < W.RW && Math.abs(to.z - R[a.k]) < W.RW) return [{ x: from.x, z: from.z }, { x: to.x, z: to.z }];
    if (a.i === b.i && Math.abs(from.x - R[a.i]) < W.RW && Math.abs(to.x - R[a.i]) < W.RW) return [{ x: from.x, z: from.z }, { x: to.x, z: to.z }];
    const pts = [{ x: from.x, z: from.z }, { x: R[a.i], z: R[a.k] }, { x: R[b.i], z: R[a.k] }, { x: R[b.i], z: R[b.k] }, { x: to.x, z: to.z }];
    return pts.filter((p, i) => i === 0 || Math.hypot(p.x - pts[i - 1].x, p.z - pts[i - 1].z) > 1);
  };
  UI.navTarget = () => {
    const m = G.Missions.active;
    if (m && !m.complete) return { x: m.site.x, z: m.site.z, name: m.site.street, kind: 'site' };
    if (UI.waypoint) return UI.waypoint;
    return null;
  };
  let navRoute = null, navRT = 0, navLen = 0;
  function updateNav() {
    const t = UI.navTarget(), me = meNow();
    if (!t) { E.nav.hidden = true; E.miniCap.hidden = true; navRoute = null; G.Game.beacon(null); return; }
    navRT -= 1 / 60;
    if (!navRoute || navRT < 0) { navRoute = UI.route(me, t); navRT = 0.5; }
    const d = Math.hypot(t.x - me.x, t.z - me.z);
    if (UI.waypoint && t === UI.waypoint && d < 12) { UI.waypoint = null; UI.toast('Waypoint reached.', 'ok'); }
    let next = navRoute[navRoute.length - 1];
    for (let i = 1; i < navRoute.length; i++) if (Math.hypot(navRoute[i].x - me.x, navRoute[i].z - me.z) > 14) { next = navRoute[i]; break; }
    if (d < 40) next = t;
    let len = 0; for (let i = 1; i < navRoute.length; i++) len += Math.hypot(navRoute[i].x - navRoute[i - 1].x, navRoute[i].z - navRoute[i - 1].z);
    navLen = len;
    const bearing = Math.atan2(next.x - me.x, next.z - me.z), hc = G.Cam.yaw + Math.PI;
    E.nav.hidden = false;
    E.nav.querySelector('svg').style.transform = `rotate(${-(U.angDiff(hc, bearing))}rad)`;
    const dist = d < 25 ? tr('Here') : UI.fmtDist(len);
    E.navDist.textContent = dist;
    const nm = G.place(t.name || '');
    E.navName.textContent = nm;
    E.miniCap.hidden = false;
    E.miniCap.innerHTML = `<span class="mc-k">${esc(tr(t.kind === 'site' ? 'Report site' : 'Waypoint'))}</span><b class="tnum">${esc(dist)}</b><span class="mc-n">${esc(nm)}</span>`;
    G.Game.beacon(t);
  }

  // ---------------- minimap (heading-up, with compass ring and off-screen indicators) ----------------
  const MINI = 232; let dpr = 1;
  function setupMini() { dpr = Math.min(2, window.devicePixelRatio || 1); const px = Math.round(MINI * dpr); if (E.mini.width !== px) E.mini.width = E.mini.height = px; }
  const CARD = { N: ['N', 'ش'], E: ['E', 'ق'], S: ['S', 'ج'], W: ['W', 'غ'] };
  function drawMini() {
    const g = E.mctx, S = MINI, C = S / 2, P = G.Player, T = G.Truck, W = G.World, m = G.Missions.active;
    const me = meNow();
    const zoom = P.inVehicle ? 1.0 : 1.6; // px per metre
    const RING = 15, VIEW = C - RING; // inner radius of the map disc
    g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, S, S);
    const cy = G.Cam.yaw, fx = -Math.sin(cy), fz = -Math.cos(cy);
    const rot = -Math.PI / 2 - Math.atan2(fz, fx), cr = Math.cos(rot), sr = Math.sin(rot);
    const scr = (x, z) => { const dx = (x - me.x) * zoom, dz = (z - me.z) * zoom; return [C + dx * cr - dz * sr, C + dx * sr + dz * cr]; };
    const inView = (p, pad) => Math.hypot(p[0] - C, p[1] - C) < VIEW - (pad || 0);
    g.save(); g.beginPath(); g.arc(C, C, VIEW, 0, 7); g.clip();
    g.fillStyle = '#cdb68c'; g.fillRect(0, 0, S, S);
    // map in world space
    g.save(); g.translate(C, C); g.rotate(rot); g.scale(zoom / SC, zoom / SC);
    const [mx, my] = toM(me.x, me.z); g.translate(-mx, -my);
    g.drawImage(mapImg, 0, 0);
    if (navRoute) {
      const k = SC / zoom; g.lineJoin = g.lineCap = 'round';
      g.beginPath(); navRoute.forEach((p, i) => { const [x, y] = toM(p.x, p.z); if (i) g.lineTo(x, y); else g.moveTo(x, y); });
      g.strokeStyle = 'rgba(255,255,255,.95)'; g.lineWidth = 7.5 * k; g.stroke();
      g.strokeStyle = '#1e7bff'; g.lineWidth = 4.5 * k; g.stroke();
    }
    g.restore();
    // nearby street names (upright)
    g.font = `600 10.5px ${FONT}`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.lineJoin = 'round';
    const vis = VIEW / zoom, labels = [], R = W.R;
    for (let k = 0; k <= W.N; k++) {
      const dz = Math.abs(me.z - R[k]); if (dz < vis * 0.8) labels.push({ d: dz, x: U.clamp(dz < 8 ? me.x + Math.sign(fx || 1) * vis * 0.5 : me.x, -W.HALF, W.HALF), z: R[k], h: true, n: G.streetName(k, true) });
      const dx = Math.abs(me.x - R[k]); if (dx < vis * 0.8) labels.push({ d: dx, x: R[k], z: U.clamp(dx < 8 ? me.z + Math.sign(fz || 1) * vis * 0.5 : me.z, -W.HALF, W.HALF), h: false, n: G.streetName(k, false) });
    }
    const placed = [{ x0: C - 16, x1: C + 16, y0: C - 16, y1: C + 16 }]; // keep clear of the player arrow
    const hits = (b) => placed.some((q) => b.x0 < q.x1 && b.x1 > q.x0 && b.y0 < q.y1 && b.y1 > q.y0);
    labels.sort((a, b) => a.d - b.d).slice(0, 4).forEach((l) => {
      const w = g.measureText(l.n).width / 2 + 4;
      for (const off of [0, 30, -30, 55, -55]) {
        const p = l.h ? scr(l.x + off, l.z) : scr(l.x, l.z + off);
        const b = { x0: p[0] - w, x1: p[0] + w, y0: p[1] - 8, y1: p[1] + 8 };
        if (!inView(p, w * 0.6 + 6) || hits(b)) continue;
        placed.push(b);
        g.strokeStyle = 'rgba(20,26,24,.85)'; g.lineWidth = 3.5; g.strokeText(l.n, p[0], p[1]); g.fillStyle = '#fff'; g.fillText(l.n, p[0], p[1]);
        break;
      }
    });
    // points of interest
    { const p = scr(0, 0); if (inView(p, 8)) poi(g, p, '#2f8f6a', 'mosque'); }
    { const p = scr(W.depot.x, W.depot.z); if (inView(p, 8)) poi(g, p, '#0f7a4a', 'depot'); }
    for (const rep of G.Missions.pending) { const p = scr(rep.site.x, rep.site.z); if (inView(p, 6)) { g.fillStyle = G.Missions.PRI[rep.pri][2]; g.strokeStyle = '#fff'; g.lineWidth = 2; g.beginPath(); g.arc(p[0], p[1], UI.sel === rep ? 7 : 5.5, 0, 7); g.fill(); g.stroke(); g.fillStyle = '#fff'; g.font = `700 9px ${FONT}`; g.fillText('!', p[0], p[1] + 0.5); } }
    // truck (on foot)
    if (!P.inVehicle) {
      const p = scr(T.x, T.z);
      if (inView(p, 8)) { g.save(); g.translate(p[0], p[1]); g.rotate(rot - T.yaw); g.fillStyle = '#fff'; g.strokeStyle = '#0f7a4a'; g.lineWidth = 2; rr(g, -4.5, -8, 9, 16, 2); g.fill(); g.stroke(); g.fillStyle = '#0f7a4a'; g.fillRect(-3.5, 2.5, 7, 4); g.restore(); }
    }
    // destination pin, pulsing
    const t = UI.navTarget();
    let destOff = null;
    if (t) {
      const p = scr(t.x, t.z);
      if (inView(p, 14)) { const k = (G.time * 1.2) % 1; g.strokeStyle = `rgba(47,191,122,${1 - k})`; g.lineWidth = 3; g.beginPath(); g.arc(p[0], p[1], 8 + k * 16, 0, 7); g.stroke(); pin(g, p[0], p[1], t.kind === 'site' ? '#2fbf7a' : '#1e7bff'); }
      else destOff = p;
    }
    // player: view cone + arrow
    g.save(); g.translate(C, C);
    const grd = g.createRadialGradient(0, 0, 4, 0, 0, 46); grd.addColorStop(0, 'rgba(255,255,255,.35)'); grd.addColorStop(1, 'rgba(255,255,255,0)');
    g.fillStyle = grd; g.beginPath(); g.moveTo(0, 0); g.arc(0, 0, 46, -Math.PI / 2 - 0.5, -Math.PI / 2 + 0.5); g.closePath(); g.fill();
    const hy = P.inVehicle ? T.yaw : P.yaw;
    g.rotate(rot + Math.atan2(Math.cos(hy), Math.sin(hy)));
    g.shadowColor = 'rgba(0,0,0,.5)'; g.shadowBlur = 4;
    g.fillStyle = '#ff7a1a'; g.strokeStyle = '#fff'; g.lineWidth = 2.2; g.lineJoin = 'round';
    g.beginPath(); g.moveTo(11, 0); g.lineTo(-7, 7.5); g.lineTo(-3, 0); g.lineTo(-7, -7.5); g.closePath(); g.fill(); g.stroke();
    g.restore();
    g.restore(); // clip
    // compass ring
    g.lineWidth = RING; g.strokeStyle = 'rgba(12,20,17,.88)'; g.beginPath(); g.arc(C, C, C - RING / 2, 0, 7); g.stroke();
    g.lineWidth = 1.5; g.strokeStyle = 'rgba(255,255,255,.35)'; g.beginPath(); g.arc(C, C, VIEW, 0, 7); g.stroke();
    const ar = G.lang === 'ar' ? 1 : 0, rC = C - RING / 2;
    for (const [key, vx, vz] of [['N', 0, -1], ['E', 1, 0], ['S', 0, 1], ['W', -1, 0]]) {
      const x = C + (vx * cr - vz * sr) * rC, y = C + (vx * sr + vz * cr) * rC;
      g.font = `700 ${key === 'N' ? 12 : 10}px ${FONT}`; g.fillStyle = key === 'N' ? '#ff5a46' : '#e9d8b4'; g.fillText(CARD[key][ar], x, y + 0.5);
    }
    // off-screen indicators sit on the ring
    const edge = (p, col, label) => {
      const a = Math.atan2(p[1] - C, p[0] - C), x = C + Math.cos(a) * rC, y = C + Math.sin(a) * rC;
      g.save(); g.translate(x, y); g.rotate(a); g.fillStyle = col; g.strokeStyle = '#fff'; g.lineWidth = 1.8;
      g.beginPath(); g.moveTo(8, 0); g.lineTo(-6, 7); g.lineTo(-3, 0); g.lineTo(-6, -7); g.closePath(); g.fill(); g.stroke(); g.restore();
      if (label) { g.font = `700 9px ${FONT}`; g.fillStyle = '#fff'; const lx = C + Math.cos(a) * (rC - 17), ly = C + Math.sin(a) * (rC - 17); g.strokeStyle = 'rgba(10,16,14,.9)'; g.lineWidth = 3; g.strokeText(label, lx, ly); g.fillText(label, lx, ly); }
    };
    if (!P.inVehicle) { const p = scr(T.x, T.z); if (!inView(p, 8)) edge(p, '#ffffff', null); }
    if (destOff) edge(destOff, t.kind === 'site' ? '#2fbf7a' : '#1e7bff', UI.fmtDist(navLen || Math.hypot(t.x - me.x, t.z - me.z)));
  }
  function rr(g, x, y, w, h, r) { g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); }
  function pin(g, x, y, col) {
    g.save(); g.translate(x, y); g.shadowColor = 'rgba(0,0,0,.5)'; g.shadowBlur = 4;
    g.fillStyle = col; g.strokeStyle = '#fff'; g.lineWidth = 2;
    g.beginPath(); g.moveTo(0, 0); g.bezierCurveTo(-3, -6, -9, -10, -9, -16); g.arc(0, -16, 9, Math.PI, 0); g.bezierCurveTo(9, -10, 3, -6, 0, 0); g.closePath(); g.fill(); g.stroke();
    g.shadowBlur = 0; g.fillStyle = '#fff'; g.beginPath(); g.arc(0, -16, 3.4, 0, 7); g.fill(); g.restore();
  }
  function poi(g, p, col, kind) {
    g.save(); g.translate(p[0], p[1]); g.fillStyle = col; g.strokeStyle = '#fff'; g.lineWidth = 1.8;
    if (kind === 'depot') { rr(g, -8, -8, 16, 16, 3.5); g.fill(); g.stroke(); g.fillStyle = '#fff'; g.font = `700 10.5px ${FONT}`; g.fillText(tr('D'), 0, 1); }
    else { g.beginPath(); g.arc(0, 0, 7, 0, 7); g.fill(); g.stroke(); g.fillStyle = '#fff'; g.beginPath(); g.arc(0, 1.5, 3.4, Math.PI, 0); g.fill(); g.fillRect(-3.4, 1.5, 6.8, 2); }
    g.restore();
  }
  function drawSites(g, r) {
    const W = G.World, m = G.Missions.active;
    { const [x, y] = toM(W.depot.x, W.depot.z); g.fillStyle = '#0f7a4a'; g.strokeStyle = '#fff'; g.lineWidth = r * 0.25; g.beginPath(); g.rect(x - r, y - r, r * 2, r * 2); g.fill(); g.stroke(); g.fillStyle = '#fff'; g.font = `bold ${r * 1.3}px ${FONT}`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(tr('D'), x, y + r * 0.08); }
    for (const rep of G.Missions.pending) { const [x, y] = toM(rep.site.x, rep.site.z); g.fillStyle = G.Missions.PRI[rep.pri][2]; g.strokeStyle = '#fff'; g.lineWidth = r * 0.25; g.beginPath(); g.arc(x, y, r * (UI.sel === rep ? 1.3 : 1), 0, 7); g.fill(); g.stroke(); }
    if (m) { const [x, y] = toM(m.site.x, m.site.z), k = 1 + Math.sin(G.time * 5) * 0.2; g.fillStyle = '#2fbf7a'; g.strokeStyle = '#fff'; g.lineWidth = r * 0.3; g.beginPath(); g.arc(x, y, r * 1.25 * k, 0, 7); g.fill(); g.stroke(); }
    if (UI.waypoint) { const [x, y] = toM(UI.waypoint.x, UI.waypoint.z); g.strokeStyle = '#1e90ff'; g.lineWidth = r * 0.4; g.beginPath(); g.arc(x, y, r, 0, 7); g.stroke(); }
  }

  // ---------------- panels ----------------
  UI.open = (name, data) => {
    UI.panel = name; UI.data = data; G.uiOpen = true; G.unlock();
    G.mouse.down = false; G.keys = {};
    E.panel.hidden = false;
    if (name === 'dispatch') { if (!UI.sel || !G.Missions.pending.includes(UI.sel)) UI.sel = G.Missions.pending[0] || null; G.Missions.pending.forEach((r) => (r.isNew = false)); }
    UI.render();
    G.Audio.play('click', null, 0.4);
  };
  UI.close = () => {
    if (UI.panel === 'ko') G.Game.afterKO();
    UI.panel = null; G.uiOpen = false; E.panel.hidden = true; E.sheet.innerHTML = '';
    UI.refresh();
  };
  // header: main title in the current language, the other language as a quiet subtitle
  const head = (en, ar) => { const isAr = G.lang === 'ar'; return `<div class="sh"><h2>${isAr ? ar : en}</h2><span class="sub" lang="${isAr ? 'en' : 'ar'}">${isAr ? en : ar}</span><button class="x" data-act="close" aria-label="${esc(tr('Close'))}">✕</button></div>`; };
  UI.render = () => {
    const p = UI.panel; if (!p) return;
    const scroll = E.sheet.scrollTop;
    E.sheet.innerHTML = ({ dispatch: rDispatch, map: rMap, truck: rTruck, depot: rDepot, result: rResult, pause: rPause, ko: rKO })[p]();
    E.sheet.scrollTop = scroll;
    if (p === 'map') drawBigMap();
  };

  // ---- dispatch tablet ----
  function rDispatch() {
    const M = G.Missions, m = M.active, tab = UI.tab;
    const tabs = `<div class="tabs">${[['reports', tr('Reports ({n})', { n: M.pending.length })], ['order', tr('Work order') + (m && m.complete ? ' ✓' : '')], ['career', tr('Career')]].map(([k, l]) => `<button data-act="tab" data-v="${k}" class="${tab === k ? 'on' : ''}">${esc(l)}</button>`).join('')}</div>`;
    let body = '';
    if (tab === 'reports') {
      const list = M.pending.length ? M.pending.map((r, i) => `<button class="rep ${UI.sel === r ? 'on' : ''}" data-act="sel" data-v="${i}"><span class="dot" style="background:${M.PRI[r.pri][2]}"></span><span class="t">${esc(tr(r.title))}</span><span class="tnum" style="font-size:12px;color:#6b736e">${U.clock(r.time)}</span><span class="m"><bdi>${esc(r.no)}</bdi> · ${esc(G.place(r.site.street))}</span></button>`).join('') : `<div class="empty">${esc(tr('No reports right now. New citizen reports arrive every minute or so.'))}</div>`;
      body = `<div class="cols"><div>${list}</div><div>${UI.sel ? reportCard(UI.sel) : `<div class="empty">${esc(tr('Select a report to read it.'))}</div>`}</div></div>`;
    } else if (tab === 'order') {
      if (!m) body = `<div class="empty">${esc(tr('No active work order. Accept a report from the Reports tab.'))}</div>`;
      else {
        body = `<div class="card"><h3 style="margin:0">${esc(tr(m.r.title))} <span class="pill" style="background:${M.PRI[m.r.pri][2]}">${esc(tr(M.PRI[m.r.pri][0]))}</span></h3>
          <div style="color:#6b736e;font-size:13px"><bdi>${esc(m.r.no)}</bdi> · ${esc(G.place(m.site.name))}</div>
          <p style="margin:8px 0 0"><b>${esc(tr('Main objective'))}:</b> ${esc(tr(m.T.goal))}</p>
          <ol class="steps"><li class="${m.arrived ? 'done' : 'cur'}">${esc(tr('Reach the report location'))}</li>${m.steps.map((s, i) => `<li class="${i < m.i || m.complete ? 'done' : i === m.i ? 'cur' : ''}">${esc(tr(s.text, s.tp))}</li>`).join('')}</ol>
          ${m.complete ? `<p><b>${esc(tr('All repair steps complete.'))}</b> ${esc(tr('Submit to close the work order and receive payment.'))}</p>` : `<p style="font-size:13px;color:#5b6560">${esc(tr('Current step hint:'))} ${esc(tr((m.steps[m.i] && m.steps[m.i].hint) || ''))}</p>`}
          <div class="btnrow"><button data-act="submit" ${m.complete ? '' : 'disabled'}>${esc(tr('Submit work order'))}</button><button class="sand" data-act="mapgo">${esc(tr('Show on map'))}</button><button class="ghost" data-act="abandon" style="color:#a3291a">${esc(tr(UI.confirmAb ? 'Click again to abandon (−5 rep)' : 'Abandon'))}</button></div></div>`;
      }
    } else {
      const S = G.S, b = G.xpFor(S.level + 1);
      body = `<div class="cols"><div class="card"><dl class="kv"><dt>${esc(tr('Rank'))}</dt><dd>${esc(tr('Municipal Engineer, level {n}', { n: S.level }))}</dd><dt>${esc(tr('Experience'))}</dt><dd class="tnum">${esc(tr('{xp} XP · {need} to level {n}', { xp: S.xp, need: b - S.xp, n: S.level + 1 }))}</dd><dt>${esc(tr('Balance'))}</dt><dd class="tnum">${U.money(S.money)}</dd><dt>${esc(tr('Reputation'))}</dt><dd>${S.rep}</dd><dt>${esc(tr('Work orders closed'))}</dt><dd>${S.done}</dd></dl>
        <p style="font-size:13px;color:#5b6560">${esc(tr('Unlocks: L1 road collapse & strange noises · L2 water pipes & electrical · L3 unstable excavations · L4 the night-watchman case.'))}</p></div>
        <div class="card"><h3 style="margin-top:0">${esc(tr('History'))}</h3>${S.history.length ? `<table class="inv"><tr><th>${esc(tr('Order'))}</th><th>${esc(tr('Type'))}</th><th>${esc(tr('Grade'))}</th><th class="n">${esc(tr('Paid'))}</th></tr>${S.history.slice(-10).reverse().map((h) => `<tr><td><bdi>${esc(h.no)}</bdi></td><td>${esc(tr(M.TYPES[h.type].title))}</td><td><b>${esc(h.grade)}</b></td><td class="n">${U.money(h.pay)}</td></tr>`).join('')}</table>` : `<div class="empty">${esc(tr('No closed work orders yet.'))}</div>`}</div></div>`;
    }
    return head('Balady Field · Dispatch', 'بلدي ميداني · البلاغات') + tabs + `<div class="sb">${body}</div>`;
  }
  function reportCard(r) {
    const M = G.Missions, S = G.S, T = M.TYPES[r.type];
    const tools = r.tools.map((t) => `<span class="${S.owned[t] ? '' : 'miss'}">${icon(t)}${esc(toolName(t))}${S.owned[t] ? '' : ' — ' + esc(tr('not owned'))}</span>`).join('');
    const mats = Object.entries(r.mats).map(([k, n]) => { const have = S.stock[k] + S.carry[k]; return `<span class="${have >= n ? '' : 'miss'}">${n}× ${esc(matName(k))} (${esc(tr('have {n}', { n: have }))})</span>`; }).join('');
    return `<div class="card"><h3 style="margin:0 0 4px">${esc(tr(r.title))}</h3><span class="pill" style="background:${M.PRI[r.pri][2]}">${esc(tr('{p} priority', { p: tr(M.PRI[r.pri][0]) }))}</span>
      <p style="margin:10px 0">«${esc(tr(r.desc))}»</p>
      <dl class="kv"><dt>${esc(tr('Report no.'))}</dt><dd><bdi>${esc(r.no)}</bdi></dd><dt>${esc(tr('Location'))}</dt><dd>${esc(G.place(r.site.name))}</dd><dt>${esc(tr('Reported'))}</dt><dd class="tnum">${U.clock(r.time)}</dd><dt>${esc(tr('Payment'))}</dt><dd>${esc(tr('up to {v}', { v: U.money(r.pay * 1.3) }))}</dd><dt>${esc(tr('Experience'))}</dt><dd>${esc(tr('{n} XP base', { n: r.xp }))}</dd><dt>${esc(tr('Objective'))}</dt><dd>${esc(tr(T.goal))}</dd>${T.monster ? `<dt>${esc(tr('Note'))}</dt><dd style="color:#a3291a">${esc(tr('Previous crew report missing'))}</dd>` : ''}</dl>
      <b style="font-size:13px">${esc(tr('Available information'))}</b><ul style="margin:4px 0 8px;padding-inline-start:18px;font-size:13.5px">${r.info.map((i) => `<li>${esc(tr(i))}</li>`).join('')}</ul>
      <b style="font-size:13px">${esc(tr('Tools'))}</b><div class="need">${tools}</div><b style="font-size:13px">${esc(tr('Materials'))}</b><div class="need">${mats}</div>
      <div class="btnrow"><button data-act="accept" ${M.active ? 'disabled' : ''}>${esc(tr(M.active ? 'Finish current order first' : 'Accept work order'))}</button><button class="sand" data-act="mapsel">${esc(tr('Show on map'))}</button></div></div>`;
  }

  // ---- big map ----
  function rMap() {
    const sel = UI.sel;
    const lg = (style, l) => `<span><i class="dot" style="${style}"></i>${esc(tr(l))}</span>`;
    return head('City map · Al-Rimal', 'خريطة مدينة الرمال') + `<div class="sb"><div class="cols" style="grid-template-columns:minmax(0,1.6fr) minmax(0,1fr)"><div><canvas id="mapC" width="760" height="760"></canvas>
      <div class="legend">${lg('background:#2fbf7a', 'Active job')}${lg('background:#e2672b', 'Reports (by priority)')}${lg('background:#0f7a4a;border-radius:2px', 'Depot (restock, upgrades)')}${lg('background:#ff7a1a', 'You')}${lg('background:#fff;border:1px solid #0f7a4a;border-radius:2px', 'Truck')}${lg('background:transparent;border:2px solid #1e90ff', 'Waypoint')}</div></div>
      <div>${sel ? reportCard(sel) : `<div class="card"><p style="margin-top:0">${tr('<b>Click a report marker</b> to read it, or <b>click any road</b> to set a GPS waypoint.')}</p><div class="btnrow"><button class="sand" data-act="wpdepot">${esc(tr('Route to depot'))}</button><button class="ghost" data-act="wpclear">${esc(tr('Clear waypoint'))}</button></div></div>`}</div></div></div>`;
  }
  function drawBigMap() {
    const c = $('mapC'); if (!c) return;
    const g = c.getContext('2d'), S = c.width / MW;
    g.save(); g.scale(S, S); g.drawImage(mapImg, 0, 0);
    const route = UI.navTarget() ? UI.route(G.Player.inVehicle ? G.Truck : G.Player, UI.navTarget()) : null;
    if (route) { g.lineJoin = 'round'; g.beginPath(); route.forEach((p, i) => { const [x, y] = toM(p.x, p.z); if (i) g.lineTo(x, y); else g.moveTo(x, y); }); g.strokeStyle = '#fff'; g.lineWidth = 8; g.stroke(); g.strokeStyle = '#1e7bff'; g.lineWidth = 5; g.stroke(); }
    drawSites(g, 9);
    g.font = `600 14px ${FONT}`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.lineJoin = 'round';
    const W = G.World;
    g.font = `700 15px ${FONT}`;
    const label = (txt, x, y, rotA) => { g.save(); g.translate(x, y); if (rotA) g.rotate(rotA); g.strokeStyle = 'rgba(20,24,28,.95)'; g.lineWidth = 4; g.strokeText(txt, 0, 0); g.fillStyle = '#fff'; g.fillText(txt, 0, 0); g.restore(); };
    W.H.forEach((n, i) => { const [x, y] = toM(W.R[1 + (i % 3)] + W.P / 2, W.R[i]); label(G.streetName(i, true), x, y + 1); });
    W.V.forEach((n, i) => { const [x, y] = toM(W.R[i], W.R[1 + ((i + 1) % 3)] + W.P / 2); label(G.streetName(i, false), x, y, -Math.PI / 2); });
    const T = G.Truck, P = G.Player;
    { const [x, y] = toM(T.x, T.z); g.save(); g.translate(x, y); g.rotate(-T.yaw); g.fillStyle = '#fff'; g.strokeStyle = '#0f7a4a'; g.lineWidth = 2; g.fillRect(-5, -9, 10, 18); g.strokeRect(-5, -9, 10, 18); g.restore(); }
    if (!P.inVehicle) { const [x, y] = toM(P.x, P.z); g.fillStyle = '#ff7a1a'; g.strokeStyle = '#fff'; g.lineWidth = 3; g.beginPath(); g.arc(x, y, 8, 0, 7); g.fill(); g.stroke(); }
    // north arrow
    g.fillStyle = 'rgba(12,20,17,.8)'; g.beginPath(); g.arc(MW - 34, 34, 20, 0, 7); g.fill();
    g.fillStyle = '#ff5a46'; g.beginPath(); g.moveTo(MW - 34, 18); g.lineTo(MW - 26, 34); g.lineTo(MW - 42, 34); g.closePath(); g.fill();
    g.fillStyle = '#fff'; g.font = `700 13px ${FONT}`; g.fillText(CARD.N[G.lang === 'ar' ? 1 : 0], MW - 34, 42);
    g.restore();
    c.onclick = (e) => {
      const rc = c.getBoundingClientRect(), mx = ((e.clientX - rc.left) / rc.width) * MW, my = ((e.clientY - rc.top) / rc.height) * MW;
      const wx = mx / SC - EXT, wz = my / SC - EXT;
      const hit = G.Missions.pending.find((r) => Math.hypot(r.site.x - wx, r.site.z - wz) < 14);
      if (hit) { UI.sel = hit; UI.render(); return; }
      UI.sel = null; UI.waypoint = { x: wx, z: wz, name: G.World.describe(wx, wz) }; UI.toast(tr('Waypoint set: {n}', { n: G.place(UI.waypoint.name) }), 'info'); UI.render();
    };
  }

  // ---- truck storage ----
  function rTruck() {
    const S = G.S, I = G.Items, cap = I.beltCap();
    const beltL = S.belt.map((t) => `<button class="tool on" data-act="unbelt" data-v="${t}">${icon(t)}<b>${esc(toolName(t))}</b><small>${esc(tr('On belt — click to stow'))}</small></button>`).join('');
    const truckL = Object.keys(I.TOOLS).filter((t) => S.owned[t] && !S.belt.includes(t)).map((t) => `<button class="tool" data-act="belt" data-v="${t}" ${S.belt.length >= cap ? 'disabled' : ''}>${icon(t)}<b>${esc(toolName(t))}</b><small>${esc(tr(I.TOOLS[t].desc))}</small></button>`).join('');
    const rows = Object.keys(I.MATS).map((k) => `<tr><td><span class="sw" style="background:${I.MATS[k].color}"></span>${esc(matName(k))}</td><td class="n">${S.stock[k]}</td><td class="n">${S.carry[k]}</td><td class="n"><button data-act="take" data-v="${k}" ${S.stock[k] > 0 && I.count(S.carry) < I.packCap() ? '' : 'disabled'}>${esc(tr('Take 1'))}</button> <button class="ghost" data-act="ret" data-v="${k}" ${S.carry[k] > 0 ? '' : 'disabled'}>${esc(tr('Return'))}</button></td></tr>`).join('');
    return head('Unit 07 · Truck storage', 'مخزن المركبة · الوحدة 07') + `<div class="sb"><div class="btnrow" style="margin:0 0 12px"><button data-act="kit" ${G.Missions.active ? '' : 'disabled'}>${esc(tr('Load kit for current job'))}</button><button class="ghost" data-act="retall">${esc(tr('Return all materials'))}</button></div>
      <div class="cols"><div><h3 style="margin:0">${esc(tr('Tools'))}</h3><p class="cap">${tr('Tool belt <b>{a}/{b}</b>. Keys 1–{b} switch tools.', { a: S.belt.length, b: cap })}</p><div class="tools">${beltL}</div><p class="cap" style="margin-top:12px">${esc(tr('In the truck'))}</p><div class="tools">${truckL || `<div class="empty">${esc(tr('Every owned tool is on your belt.'))}</div>`}</div></div>
      <div><h3 style="margin:0">${esc(tr('Materials'))}</h3><p class="cap">${tr('Carrying <b>{a}/{b}</b> · truck holds <b>{c}/{d}</b>', { a: I.count(S.carry), b: I.packCap(), c: I.count(S.stock), d: I.truckCap() })}</p><table class="inv"><tr><th>${esc(tr('Material'))}</th><th class="n">${esc(tr('Truck'))}</th><th class="n">${esc(tr('Carried'))}</th><th></th></tr>${rows}</table></div></div></div>`;
  }
  function loadKit() {
    const S = G.S, I = G.Items, m = G.Missions.active; if (!m) return;
    const tools = new Set(['flashlight']), mats = {};
    for (let i = m.i; i < m.steps.length; i++) {
      const st = m.steps[i]; const ts = Array.isArray(st.targets) ? st.targets : [];
      for (const t of ts) { if (t.done >= t.n) continue; if (t.tool !== 'hand') { const opts = Array.isArray(t.tool) ? t.tool : [t.tool]; const o = opts.find((x) => S.owned[x]); if (o) tools.add(o); } if (t.mat) mats[t.mat] = (mats[t.mat] || 0) + (t.n - t.done); }
    }
    if (m.T.mats) for (const k in m.T.mats) if (!(k in mats) && (k === 'flare' || k === 'medkit' || m.i < 2)) mats[k] = Math.max(mats[k] || 0, k === 'flare' || k === 'medkit' ? m.T.mats[k] : 0);
    const cap = I.beltCap();
    const want = [...tools].filter((t) => S.owned[t]).slice(0, cap);
    S.belt = want.concat(S.belt.filter((t) => !want.includes(t))).slice(0, cap);
    for (const k in mats) { while (S.carry[k] < mats[k] && S.stock[k] > 0 && I.count(S.carry) < I.packCap()) { S.stock[k]--; S.carry[k]++; } }
    G.Truck.refreshCargo(); G.Audio.play('shovel', null, 0.4);
    const missing = Object.entries(mats).filter(([k, n]) => S.carry[k] < n);
    UI.toast(missing.length ? tr('Kit loaded, but short on: {list}', { list: missing.map(([k, n]) => `${n - S.carry[k]}× ${matName(k)}`).join(tr(', ')) }) + ' ' + tr(I.count(S.carry) >= I.packCap() ? '(hands full — make another trip)' : '(restock at the depot)') : 'Kit loaded for the next steps.', missing.length ? 'warn' : 'ok', 5);
  }

  // ---- depot ----
  function rDepot() {
    const S = G.S, I = G.Items, tab = UI.dtab || 'mats';
    const tabs = `<div class="tabs">${[['mats', 'Materials'], ['tools', 'Tools'], ['upg', 'Truck & gear upgrades'], ['rest', 'Crew room']].map(([k, l]) => `<button data-act="dtab" data-v="${k}" class="${tab === k ? 'on' : ''}">${esc(tr(l))}</button>`).join('')}</div>`;
    let body = '';
    const used = I.count(S.stock), cap = I.truckCap();
    if (tab === 'mats') body = `<p class="cap">${tr('Truck storage <b>{a}/{b}</b> · Balance <b>{m}</b>', { a: used, b: cap, m: U.money(S.money) })}</p><table class="inv"><tr><th>${esc(tr('Material'))}</th><th class="n">${esc(tr('Price'))}</th><th class="n">${esc(tr('In truck'))}</th><th></th></tr>${Object.keys(I.MATS).map((k) => `<tr><td><span class="sw" style="background:${I.MATS[k].color}"></span>${esc(matName(k))}<div style="font-size:12px;color:#6b736e">${esc(tr(I.MATS[k].desc))}</div></td><td class="n">${U.money(I.MATS[k].price)}</td><td class="n">${S.stock[k]}</td><td class="n"><button data-act="buy" data-v="${k}" data-n="1" ${S.money >= I.MATS[k].price && used < cap ? '' : 'disabled'}>+1</button> <button data-act="buy" data-v="${k}" data-n="5" ${S.money >= I.MATS[k].price * 5 && used + 5 <= cap ? '' : 'disabled'}>+5</button></td></tr>`).join('')}</table>`;
    else if (tab === 'tools') body = `<div class="tools">${Object.entries(I.TOOLS).map(([k, t]) => { const own = S.owned[k], lock = t.level > S.level; return `<button class="tool ${own ? 'on' : ''}" data-act="buytool" data-v="${k}" ${own || lock || S.money < t.price ? 'disabled' : ''}>${icon(k)}<b>${esc(toolName(k))}</b><small>${own ? esc(tr('Owned')) : lock ? esc(tr('Unlocks at level {n}', { n: t.level })) : U.money(t.price)}</small><small>${esc(tr(t.desc))}</small></button>`; }).join('')}</div>`;
    else if (tab === 'upg') body = `<table class="inv"><tr><th>${esc(tr('Upgrade'))}</th><th class="n">${esc(tr('Level'))}</th><th class="n">${esc(tr('Cost'))}</th><th></th></tr>${Object.entries(I.UPGRADES).map(([k, u]) => { const lv = S.upg[k], max = lv >= u.max, c = max ? 0 : u.cost[lv]; return `<tr><td><b>${esc(tr(u.name))}</b><div style="font-size:12px;color:#6b736e">${esc(tr(u.desc))}</div></td><td class="n">${lv}/${u.max}</td><td class="n">${max ? '—' : U.money(c)}</td><td class="n"><button data-act="upg" data-v="${k}" ${max || S.money < c ? 'disabled' : ''}>${esc(tr(max ? 'Maxed' : 'Buy'))}</button></td></tr>`; }).join('')}</table>`;
    else body = `<div class="card"><p style="margin-top:0">${esc(tr('Tea, dates and a working air conditioner. Rest to restore full health and stamina. The crew also re-parks your truck in the bay.'))}</p><div class="btnrow"><button data-act="rest">${esc(tr('Rest (free)'))}</button></div><p style="font-size:13px;color:#5b6560">${esc(tr('Your progress is saved automatically after every work order and purchase.'))}</p></div>`;
    return head('Maintenance depot', 'مستودع الصيانة') + tabs + `<div class="sb">${body}</div>`;
  }

  // ---- results ----
  function rResult() {
    const r = UI.data;
    const cell = (l, v) => `<div><small>${esc(tr(l))}</small><b>${Math.round(v)}</b><div class="mbar"><i style="width:${v}%"></i></div></div>`;
    return head('Work order closed · ' + esc(r.r.no), 'تم إغلاق البلاغ · <bdi>' + esc(r.r.no) + '</bdi>') + `<div class="sb"><div class="cols"><div class="card" style="text-align:center"><div class="bigGrade">${r.grade}</div><div>${esc(tr(r.r.title))}</div><div style="color:#6b736e;font-size:13px">${esc(G.place(r.r.site.name))}</div>
      <div class="payout tnum" style="margin-top:10px">+${U.money(r.pay)}</div><div>${esc(tr('+{xp} XP · +{rep} reputation', { xp: r.xp, rep: r.rep }))}</div>${r.lvlUp ? `<p style="background:#0f7a4a;color:#fff;border-radius:10px;padding:8px">${esc(tr('Promoted to level {n}! New report types and tools unlocked.', { n: G.S.level }))}</p>` : ''}</div>
      <div><div class="grades">${cell('Quality', r.quality)}${cell('Time', r.time)}${cell('Materials', r.materials)}${cell('Safety', r.safety)}${cell('No damage', r.damage)}</div>
      <dl class="kv"><dt>${esc(tr('Time on job'))}</dt><dd class="tnum">${esc(tr('{m}m {s}s (par {p}m)', { m: Math.floor(r.secs / 60), s: Math.round(r.secs % 60), p: Math.round(r.r.par / 60) }))}</dd><dt>${esc(tr('Materials used'))}</dt><dd>${esc(tr('{a} units (ideal {b})', { a: r.used, b: r.ideal }))}</dd><dt>${esc(tr('Overall'))}</dt><dd class="tnum">${Math.round(r.overall)}/100</dd></dl>
      ${r.notes.length ? `<b>${esc(tr('Inspector notes'))}</b><ul style="margin:4px 0;padding-inline-start:18px">${r.notes.map((n) => `<li>${esc(tr(n))}</li>`).join('')}</ul>` : `<p>${esc(tr('Inspector notes: clean job. No incidents.'))}</p>`}
      <div class="btnrow"><button data-act="close">${esc(tr('Back to work'))}</button></div></div></div></div>`;
  }
  function rPause() {
    let vol = 0.85; try { vol = +(localStorage.getItem('hafriyat_vol') || 0.85); } catch (e) {}
    return head('Paused', 'استراحة') + `<div class="sb"><div class="cols"><div class="card"><h3 style="margin-top:0">${esc(tr('Controls'))}</h3><div class="cgrid">${G.controlsHtml()}</div></div>
      <div class="card"><h3 style="margin-top:0">${esc(tr('Settings'))}</h3>
      <div><b>${esc(tr('Language'))}</b></div><div class="seg" role="group" aria-label="${esc(tr('Language'))}"><button data-act="lang" data-v="ar" class="${G.lang === 'ar' ? 'on' : ''}" lang="ar">العربية</button><button data-act="lang" data-v="en" class="${G.lang === 'en' ? 'on' : ''}" lang="en">English</button></div>
      <label for="vol" style="display:block"><b>${esc(tr('Volume'))}</b></label><input id="vol" type="range" min="0" max="1" step="0.05" value="${vol}" style="width:100%;min-height:40px">
      <p style="font-size:13px;color:#5b6560">${esc(tr('Tip: missing a tool? Walk to the back of the truck and press E. Missing a material? The depot (green D on the map) sells everything.'))}</p>
      <div class="btnrow"><button data-act="close">${esc(tr('Resume'))}</button><button class="ghost" data-act="reset" style="color:#a3291a">${esc(tr(UI.confirmReset ? 'Click again: erase career' : 'Start a new career'))}</button></div></div></div></div>`;
  }
  function rKO() { return head('You were knocked out', 'إصابة') + `<div class="sb"><div class="card"><p style="margin-top:0">${esc(tr(UI.data || ''))}</p><div class="btnrow"><button data-act="close">${esc(tr('Continue'))}</button></div></div></div>`; }

  // ---------------- panel actions ----------------
  function onSheetClick(e) {
    const b = e.target.closest('[data-act]'); if (!b) return;
    const act = b.dataset.act, v = b.dataset.v, S = G.S, I = G.Items, M = G.Missions;
    if (act !== 'abandon') UI.confirmAb = false;
    if (act !== 'reset') UI.confirmReset = false;
    switch (act) {
      case 'close': UI.close(); return;
      case 'tab': UI.tab = v; break;
      case 'sel': UI.sel = M.pending[+v]; break;
      case 'accept': if (UI.sel) { M.accept(UI.sel); UI.sel = null; UI.tab = 'order'; UI.close(); return; } break;
      case 'mapsel': UI.open('map'); return;
      case 'mapgo': UI.sel = null; UI.open('map'); return;
      case 'submit': { const r = M.submit(); if (r) { G.Audio.play(r.lvlUp ? 'level' : 'ok'); UI.open('result', r); } return; }
      case 'abandon': if (UI.confirmAb) { UI.confirmAb = false; M.abandon(); } else UI.confirmAb = true; break;
      case 'wpdepot': UI.waypoint = { x: G.World.depot.x, z: G.World.depot.z, name: 'Maintenance depot' }; UI.toast('Route set to the depot.', 'info'); break;
      case 'wpclear': UI.waypoint = null; break;
      case 'lang': G.setLang(v); return;
      case 'belt': if (S.belt.length < I.beltCap() && !S.belt.includes(v)) S.belt.push(v); G.Audio.play('click'); break;
      case 'unbelt': S.belt = S.belt.filter((t) => t !== v); if (G.Player.tool === v) G.Player.setTool(null); G.Audio.play('click'); break;
      case 'take': if (S.stock[v] > 0 && I.count(S.carry) < I.packCap()) { S.stock[v]--; S.carry[v]++; G.Truck.refreshCargo(); G.Audio.play('shovel', null, 0.3); } break;
      case 'ret': if (S.carry[v] > 0) { S.carry[v]--; S.stock[v]++; G.Truck.refreshCargo(); } break;
      case 'retall': for (const k in S.carry) { S.stock[k] += S.carry[k]; S.carry[k] = 0; } G.Truck.refreshCargo(); break;
      case 'kit': loadKit(); break;
      case 'dtab': UI.dtab = v; break;
      case 'buy': { const n = +b.dataset.n, c = I.MATS[v].price * n; if (S.money >= c && I.count(S.stock) + n <= I.truckCap()) { S.money -= c; S.stock[v] += n; G.Truck.refreshCargo(); G.Audio.play('cone'); G.save(); } break; }
      case 'buytool': { const t = I.TOOLS[v]; if (!S.owned[v] && S.money >= t.price && t.level <= S.level) { S.money -= t.price; S.owned[v] = 1; if (S.belt.length < I.beltCap()) S.belt.push(v); G.Audio.play('ok'); UI.toast(tr('{t} purchased and stored in the truck.', { t: toolName(v) }), 'ok'); G.Truck.refreshCargo(); G.save(); } break; }
      case 'upg': { const u = I.UPGRADES[v], lv = S.upg[v]; if (lv < u.max && S.money >= u.cost[lv]) { S.money -= u.cost[lv]; S.upg[v]++; G.Audio.play('ok'); UI.toast(tr('{u} installed.', { u: tr(u.name) }), 'ok'); G.save(); } break; }
      case 'rest': G.Player.hp = 100; G.Player.st = 100; G.Game.parkAtDepot(); UI.toast('Rested. Health restored.', 'ok'); G.save(); break;
      case 'reset': if (UI.confirmReset) { try { localStorage.removeItem('hafriyat_v1'); } catch (er) {} location.reload(); return; } UI.confirmReset = true; break;
    }
    UI.refresh(); UI.render();
  }
})();

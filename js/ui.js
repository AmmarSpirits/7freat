// HAFRIYAT — HUD, minimap & navigation, dispatch tablet, city map, truck storage, depot, results
(function () {
  const G = window.G, U = G.U, esc = U.esc;
  const UI = (G.UI = { panel: null, sel: null, tab: 'reports', waypoint: null, _p: null });
  const $ = (id) => document.getElementById(id);
  let E = {};
  const icon = (id) => `<svg viewBox="0 0 24 24"><path d="${G.Items.TOOLS[id] ? G.Items.TOOLS[id].icon : ''}"/></svg>`;

  UI.init = () => {
    for (const id of ['hud', 'tracker', 'sMoney', 'sClock', 'sLevel', 'sRep', 'sXp', 'mini', 'nav', 'navDist', 'navName', 'toasts', 'radio', 'radioFrom', 'radioText', 'vHp', 'vSt', 'carry', 'belt', 'speedo', 'spd', 'spdFlags', 'prompt', 'meter', 'keys', 'hurt', 'panel', 'sheet', 'fade', 'cross']) E[id] = $(id);
    E.mctx = E.mini.getContext('2d');
    buildMapImage();
    E.sheet.addEventListener('click', onSheetClick);
    E.sheet.addEventListener('input', (e) => { if (e.target.id === 'vol') { G.Audio.setMaster(+e.target.value); try { localStorage.setItem('hafriyat_vol', e.target.value); } catch (er) {} } });
    E.panel.addEventListener('mousedown', (e) => { if (e.target === E.panel) UI.close(); });
  };

  // ---------------- toasts, radio, prompt ----------------
  UI.toast = (text, kind, secs) => {
    const d = document.createElement('div'); d.className = 'toast ' + (kind || ''); d.textContent = text;
    E.toasts.appendChild(d);
    while (E.toasts.children.length > 4) E.toasts.removeChild(E.toasts.firstChild);
    setTimeout(() => d.remove(), (secs || 3) * 1000);
  };
  const radioQ = []; let radioT = 0, radioCur = null, radioChars = 0;
  UI.radio = (from, text) => { radioQ.push({ from, text }); };
  UI.prompt = (title, sub, kind, prog) => { UI._p = title ? { title, sub, kind, prog } : UI._p && UI._p.ctx ? UI._p : null; };
  UI.ctxPrompt = (title, sub) => { if (!UI._p) UI._p = { title, sub, kind: 'ok', ctx: true }; };
  let hurtV = 0;
  UI.flashHurt = (k) => { hurtV = Math.min(1, hurtV + 0.4 + k); };

  // ---------------- tracker / belt / carry ----------------
  UI.refresh = () => {
    const m = G.Missions.active, S = G.S;
    if (!m) {
      const n = G.Missions.pending.length;
      E.tracker.innerHTML = `<h3>No active work order</h3><div class="idle">${n ? `${n} report${n > 1 ? 's' : ''} waiting. Press <b>Tab</b> to open dispatch.` : 'Waiting for citizen reports… Drive around, restock at the depot.'}</div>`;
    } else {
      const P = G.Missions.PRI[m.r.pri];
      const st = m.steps[m.i];
      const from = Math.max(0, m.i - 2), to = Math.min(m.steps.length, from + 6);
      E.tracker.innerHTML = `<h3><span class="pri" style="background:${P[2]}">${P[0]}</span>${esc(m.r.title)}</h3><div class="no">${esc(m.r.no)} · ${esc(m.site.street)}</div>
        <ol>${m.steps.slice(from, to).map((s, j) => { const i = from + j; const t = Array.isArray(s.targets) ? s.targets : []; const cnt = t.length > 1 || (t[0] && t[0].n > 1) ? ` (${t.reduce((a, b) => a + b.done, 0)}/${t.reduce((a, b) => a + b.n, 0)})` : ''; return `<li class="${i < m.i ? 'done' : i === m.i ? 'cur' : ''}">${esc(s.text)}${i === m.i ? cnt : ''}</li>`; }).join('')}</ol>
        ${m.complete ? '<div class="done-banner">Repair complete — press Tab to submit the work order</div>' : st && st.hint ? `<div class="hint">${esc(st.hint)}</div>` : ''}`;
    }
    const cap = G.Items.beltCap();
    E.belt.innerHTML = S.belt.slice(0, cap).map((id, i) => `<div class="slot ${G.Player.tool === id ? 'on' : ''}"><b>${i + 1}</b>${icon(id)}<span>${esc(G.Items.TOOLS[id].name)}</span></div>`).join('') +
      Array.from({ length: Math.max(0, cap - S.belt.length) }, (_, i) => `<div class="slot" style="opacity:.45"><b>${S.belt.length + i + 1}</b><span>empty</span></div>`).join('');
    const mats = Object.entries(S.carry).filter(([, n]) => n > 0);
    E.carry.innerHTML = mats.length ? mats.map(([k, n]) => `<span class="chip"><i style="background:${G.Items.MATS[k].color}"></i>${esc(G.Items.MATS[k].name)} ×${n}</span>`).join('') + `<span class="chip">${G.Items.count(S.carry)}/${G.Items.packCap()}</span>` : '<span class="chip">Hands free — materials are in the truck</span>';
    if (UI.panel && UI.panel !== 'result' && UI.panel !== 'ko') UI.render();
  };

  // ---------------- per-frame HUD ----------------
  let fadeV = 0;
  UI.update = (dt) => {
    const S = G.S, P = G.Player, T = G.Truck;
    E.sMoney.textContent = U.money(S.money);
    E.sClock.textContent = U.clock(S.clock);
    E.sLevel.textContent = 'Engineer Lv ' + S.level;
    E.sRep.textContent = 'Rep ' + S.rep;
    const a = G.xpFor(S.level), b = G.xpFor(S.level + 1);
    E.sXp.style.width = U.clamp(((S.xp - a) / (b - a)) * 100, 0, 100) + '%';
    E.vHp.style.width = P.hp + '%'; E.vHp.style.background = P.hp < 30 ? 'var(--red)' : '';
    E.vSt.style.width = P.st + '%';
    hurtV = Math.max(0, hurtV - dt * 1.4);
    const low = P.hp < 30 ? 0.25 + Math.sin(G.time * 5) * 0.1 : 0;
    E.hurt.style.opacity = Math.max(hurtV, low, (G.Creatures.danger || 0) * 0.25);
    // speedo
    E.speedo.hidden = !P.inVehicle;
    E.keys.hidden = P.inVehicle;
    if (P.inVehicle) {
      E.spd.textContent = Math.round(T.speedKmh());
      E.spdFlags.innerHTML = `<i class="${T.lights || G.World.light.night > 0.4 ? 'on' : ''}">L lights</i><i class="${T.beacon ? 'on' : ''}">B beacon</i>`;
    }
    E.cross.hidden = P.inVehicle || !G.mouse.locked;
    // prompt
    const p = UI._p;
    if (p && !G.uiOpen) {
      E.prompt.hidden = false; E.prompt.className = p.kind || '';
      E.prompt.children[0].textContent = p.title; E.prompt.children[1].textContent = p.sub || '';
      E.prompt.children[2].hidden = p.prog == null; if (p.prog != null) E.prompt.children[2].firstChild.style.width = U.clamp(p.prog * 100, 0, 100) + '%';
    } else E.prompt.hidden = true;
    UI._p = null;
    E.meter.hidden = !G.Missions.metering;
    if (G.Missions.metering) E.meter.querySelector('i').style.left = U.clamp((G.Missions.meter / 1.12) * 100, 0, 100) + '%';
    E.keys.innerHTML = keyHints();
    // radio
    if (!radioCur && radioQ.length) { radioCur = radioQ.shift(); radioT = 0; radioChars = 0; G.Audio.play('radio', null, 0.5); E.radio.hidden = false; E.radioFrom.textContent = radioCur.from.toUpperCase() + (radioCur.from === 'Dispatch' ? ' · CH 7' : ''); }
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
    let s = `${k('Tab')} dispatch ${k('M')} map ${k('Esc')} help`;
    if (P.tool === 'flashlight') s += ` · ${k('F')} light`;
    if (G.S.carry.flare > 0) s += ` · ${k('G')} flare ×${G.S.carry.flare}`;
    if (G.S.carry.medkit > 0 && P.hp < 100) s += ` · ${k('H')} first aid`;
    return s;
  }
  UI.setFade = (v) => { fadeV = v; E.fade.style.opacity = v; };

  // ---------------- map image & route ----------------
  const MW = 960, EXT = 240, SC = MW / (EXT * 2);
  let mapImg;
  const toM = (x, z) => [(x + EXT) * SC, (z + EXT) * SC];
  function buildMapImage() {
    mapImg = document.createElement('canvas'); mapImg.width = mapImg.height = MW;
    const g = mapImg.getContext('2d'), W = G.World, R = W.R, RW = W.RW;
    g.fillStyle = '#d9c39b'; g.fillRect(0, 0, MW, MW);
    const COL = { residential: '#efe3cc', commercial: '#cdd7dc', shops: '#ecd5ab', mosque: '#e3ede4', park: '#9fc27a', depot: '#bfe0cc', construction: '#c7a77a', lotA: '#b7946a', lotB: '#b7946a' };
    for (const b of W.blocks) { const [x, y] = toM(b.cx - 28, b.cz - 28); g.fillStyle = COL[b.type] || '#ddd'; g.fillRect(x, y, 56 * SC, 56 * SC); }
    g.fillStyle = 'rgba(80,60,40,.18)';
    for (const bx of W.boxes) { if (bx.off || bx.x1 - bx.x0 > 60 || bx.z1 - bx.z0 > 60 || bx.h < 2.5) continue; const [x, y] = toM(bx.x0, bx.z0); g.fillRect(x, y, (bx.x1 - bx.x0) * SC, (bx.z1 - bx.z0) * SC); }
    g.fillStyle = '#55575c';
    for (const r of R) { let [x, y] = toM(-W.HALF - RW / 2, r - RW / 2); g.fillRect(x, y, (W.HALF * 2 + RW) * SC, RW * SC); [x, y] = toM(r - RW / 2, -W.HALF - RW / 2); g.fillRect(x, y, RW * SC, (W.HALF * 2 + RW) * SC); }
    { const [x, y] = toM(R[2] - RW / 2, -EXT); g.fillRect(x, y, RW * SC, (EXT - W.HALF) * SC); }
    g.strokeStyle = 'rgba(255,255,255,.5)'; g.setLineDash([6, 8]); g.lineWidth = 1.2;
    for (const r of R) { g.beginPath(); let [x, y] = toM(-W.HALF, r); g.moveTo(x, y); [x, y] = toM(W.HALF, r); g.lineTo(x, y); [x, y] = toM(r, -W.HALF); g.moveTo(x, y); [x, y] = toM(r, W.HALF); g.lineTo(x, y); g.stroke(); }
    g.setLineDash([]);
    // mosque dome & depot
    { const [x, y] = toM(0, 0); g.fillStyle = '#2f8f6a'; g.beginPath(); g.arc(x, y, 6.2 * SC, 0, 7); g.fill(); }
  }
  UI.route = (from, to) => {
    const W = G.World, R = W.R, N = W.N;
    const node = (p) => ({ i: U.clamp(Math.round((p.x + W.HALF) / W.P), 0, N), k: U.clamp(Math.round((p.z + W.HALF) / W.P), 0, N) });
    const a = node(from), b = node(to);
    const pts = [{ x: from.x, z: from.z }, { x: R[a.i], z: R[a.k] }, { x: R[b.i], z: R[a.k] }, { x: R[b.i], z: R[b.k] }, { x: to.x, z: to.z }];
    return pts.filter((p, i) => i === 0 || Math.hypot(p.x - pts[i - 1].x, p.z - pts[i - 1].z) > 1);
  };
  UI.navTarget = () => {
    const m = G.Missions.active;
    if (m && !m.complete) return { x: m.site.x, z: m.site.z, name: m.site.street };
    if (UI.waypoint) return UI.waypoint;
    return null;
  };
  let navRoute = null, navRT = 0;
  function updateNav() {
    const P = G.Player, T = G.Truck, t = UI.navTarget();
    const me = P.inVehicle ? { x: T.x, z: T.z } : { x: P.x, z: P.z };
    if (!t) { E.nav.hidden = true; navRoute = null; G.Game.beacon(null); return; }
    navRT -= 1 / 60;
    if (!navRoute || navRT < 0) { navRoute = UI.route(me, t); navRT = 0.5; }
    const d = Math.hypot(t.x - me.x, t.z - me.z);
    if (UI.waypoint && t === UI.waypoint && d < 12) { UI.waypoint = null; UI.toast('Waypoint reached.', 'ok'); }
    let next = navRoute[navRoute.length - 1];
    for (let i = 1; i < navRoute.length; i++) if (Math.hypot(navRoute[i].x - me.x, navRoute[i].z - me.z) > 14) { next = navRoute[i]; break; }
    if (d < 40) next = t;
    let len = 0; for (let i = 1; i < navRoute.length; i++) len += Math.hypot(navRoute[i].x - navRoute[i - 1].x, navRoute[i].z - navRoute[i - 1].z);
    const bearing = Math.atan2(next.x - me.x, next.z - me.z), hc = G.Cam.yaw + Math.PI;
    E.nav.hidden = false;
    E.nav.querySelector('svg').style.transform = `rotate(${-(U.angDiff(hc, bearing))}rad)`;
    E.navDist.textContent = d < 25 ? 'Here' : len > 1000 ? (len / 1000).toFixed(1) + ' km' : Math.round(len / 10) * 10 + ' m';
    E.navName.textContent = t.name || '';
    G.Game.beacon(t);
  }
  function drawMini() {
    const g = E.mctx, S = 200, P = G.Player, T = G.Truck;
    const me = P.inVehicle ? { x: T.x, z: T.z } : { x: P.x, z: P.z };
    const zoom = P.inVehicle ? 1.0 : 1.6; // px per metre
    g.save(); g.clearRect(0, 0, S, S);
    g.beginPath(); g.arc(S / 2, S / 2, S / 2, 0, 7); g.clip();
    g.fillStyle = '#d9c39b'; g.fillRect(0, 0, S, S);
    const cy = G.Cam.yaw, fx = -Math.sin(cy), fz = -Math.cos(cy);
    const rot = -Math.PI / 2 - Math.atan2(fz, fx);
    g.translate(S / 2, S / 2); g.rotate(rot); g.scale(zoom / SC, zoom / SC);
    const [mx, my] = toM(me.x, me.z); g.translate(-mx, -my);
    g.drawImage(mapImg, 0, 0);
    // route
    if (navRoute) { g.strokeStyle = '#1e90ff'; g.lineWidth = 4 * SC / zoom * 1.2; g.lineJoin = 'round'; g.beginPath(); navRoute.forEach((p, i) => { const [x, y] = toM(p.x, p.z); if (i) g.lineTo(x, y); else g.moveTo(x, y); }); g.stroke(); }
    drawSites(g, 9 / zoom * SC);
    // truck
    if (!P.inVehicle) { const [tx, ty] = toM(T.x, T.z); g.save(); g.translate(tx, ty); g.rotate(-T.yaw); g.fillStyle = '#fff'; g.strokeStyle = '#0f7a4a'; g.lineWidth = 1; g.fillRect(-1.1 * SC, -2.7 * SC, 2.2 * SC, 5.4 * SC); g.strokeRect(-1.1 * SC, -2.7 * SC, 2.2 * SC, 5.4 * SC); g.restore(); }
    g.restore();
    // player arrow (always points in facing direction relative to rotated map)
    g.save(); g.translate(S / 2, S / 2);
    const hy = P.inVehicle ? T.yaw : P.yaw; const dx = Math.sin(hy), dz = Math.cos(hy);
    g.rotate(rot + Math.atan2(dz, dx));
    g.fillStyle = '#ff7a1a'; g.strokeStyle = '#fff'; g.lineWidth = 2; g.beginPath(); g.moveTo(9, 0); g.lineTo(-6, 6); g.lineTo(-3, 0); g.lineTo(-6, -6); g.closePath(); g.fill(); g.stroke();
    g.restore();
    // north marker
    g.save(); g.translate(S / 2, S / 2); g.rotate(rot - Math.PI / 2 + Math.PI / 2);
    const nx = Math.cos(rot - Math.PI / 2) * 86, ny = Math.sin(rot - Math.PI / 2) * 86; g.restore();
    g.fillStyle = '#fff'; g.font = 'bold 12px sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle';
    g.beginPath(); g.arc(S / 2 + nx, S / 2 + ny, 9, 0, 7); g.fillStyle = 'rgba(0,0,0,.55)'; g.fill(); g.fillStyle = '#fff'; g.fillText('N', S / 2 + nx, S / 2 + ny + 1);
  }
  function drawSites(g, r) {
    const W = G.World, m = G.Missions.active;
    { const [x, y] = toM(W.depot.x, W.depot.z); g.fillStyle = '#0f7a4a'; g.strokeStyle = '#fff'; g.lineWidth = r * 0.25; g.beginPath(); g.rect(x - r, y - r, r * 2, r * 2); g.fill(); g.stroke(); g.fillStyle = '#fff'; g.font = `bold ${r * 1.3}px sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('D', x, y + r * 0.08); }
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
  const head = (en, ar) => `<div class="sh"><h2>${en}</h2><span class="ar">${ar}</span><button class="x" data-act="close" aria-label="Close">✕</button></div>`;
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
    const tabs = `<div class="tabs">${[['reports', `Reports (${M.pending.length})`], ['order', 'Work order' + (m && m.complete ? ' ✓' : '')], ['career', 'Career']].map(([k, l]) => `<button data-act="tab" data-v="${k}" class="${tab === k ? 'on' : ''}">${l}</button>`).join('')}</div>`;
    let body = '';
    if (tab === 'reports') {
      const list = M.pending.length ? M.pending.map((r, i) => `<button class="rep ${UI.sel === r ? 'on' : ''}" data-act="sel" data-v="${i}"><span class="dot" style="background:${M.PRI[r.pri][2]}"></span><span class="t">${esc(r.title)}</span><span style="font-size:12px;color:#6b736e">${U.clock(r.time)}</span><span class="m">${esc(r.no)} · ${esc(r.site.street)}</span></button>`).join('') : '<div class="empty">No reports right now. New citizen reports arrive every minute or so.</div>';
      body = `<div class="cols"><div>${list}</div><div>${UI.sel ? reportCard(UI.sel) : '<div class="empty">Select a report to read it.</div>'}</div></div>`;
    } else if (tab === 'order') {
      if (!m) body = '<div class="empty">No active work order. Accept a report from the Reports tab.</div>';
      else {
        body = `<div class="card"><h3 style="margin:0">${esc(m.r.title)} <span class="pill" style="background:${M.PRI[m.r.pri][2]}">${M.PRI[m.r.pri][0]}</span></h3>
          <div style="color:#6b736e;font-size:13px">${esc(m.r.no)} · ${esc(m.site.name)}</div>
          <ol class="steps">${m.steps.map((s, i) => `<li class="${i < m.i ? 'done' : i === m.i ? 'cur' : ''}">${esc(s.text)}</li>`).join('')}</ol>
          ${m.complete ? '<p><b>All repair steps complete.</b> Submit to close the work order and receive payment.</p>' : `<p style="font-size:13px;color:#5b6560">Current step hint: ${esc((m.steps[m.i] && m.steps[m.i].hint) || '')}</p>`}
          <div class="btnrow"><button data-act="submit" ${m.complete ? '' : 'disabled'}>Submit work order</button><button class="sand" data-act="mapgo">Show on map</button><button class="ghost" data-act="abandon" style="color:#a3291a">${UI.confirmAb ? 'Click again to abandon (−5 rep)' : 'Abandon'}</button></div></div>`;
      }
    } else {
      const S = G.S, a = G.xpFor(S.level), b = G.xpFor(S.level + 1);
      body = `<div class="cols"><div class="card"><dl class="kv"><dt>Rank</dt><dd>Municipal Engineer, level ${S.level}</dd><dt>Experience</dt><dd>${S.xp} XP · ${b - S.xp} to level ${S.level + 1}</dd><dt>Balance</dt><dd>${U.money(S.money)}</dd><dt>Reputation</dt><dd>${S.rep}</dd><dt>Work orders closed</dt><dd>${S.done}</dd></dl>
        <p style="font-size:13px;color:#5b6560">Unlocks: L1 road collapse & strange noises · L2 water pipes & electrical · L3 unstable excavations · L4 the night-watchman case.</p></div>
        <div class="card"><h3 style="margin-top:0">History</h3>${S.history.length ? `<table class="inv"><tr><th>Order</th><th>Type</th><th>Grade</th><th class="n">Paid</th></tr>${S.history.slice(-10).reverse().map((h) => `<tr><td>${esc(h.no)}</td><td>${esc(M.TYPES[h.type].title)}</td><td><b>${esc(h.grade)}</b></td><td class="n">${U.money(h.pay)}</td></tr>`).join('')}</table>` : '<div class="empty">No closed work orders yet.</div>'}</div></div>`;
    }
    return head('Balady Field · Dispatch', 'بلدي ميداني') + tabs + `<div class="sb">${body}</div>`;
  }
  function reportCard(r) {
    const M = G.Missions, S = G.S, T = M.TYPES[r.type];
    const tools = r.tools.map((t) => `<span class="${S.owned[t] ? '' : 'miss'}">${esc(G.Items.TOOLS[t].name)}${S.owned[t] ? '' : ' — not owned'}</span>`).join('');
    const mats = Object.entries(r.mats).map(([k, n]) => { const have = S.stock[k] + S.carry[k]; return `<span class="${have >= n ? '' : 'miss'}">${n}× ${esc(G.Items.MATS[k].name)} (have ${have})</span>`; }).join('');
    return `<div class="card"><h3 style="margin:0 0 4px">${esc(r.title)}</h3><span class="pill" style="background:${M.PRI[r.pri][2]}">${M.PRI[r.pri][0]} priority</span>
      <p style="margin:10px 0">“${esc(r.desc)}”</p>
      <dl class="kv"><dt>Report no.</dt><dd>${esc(r.no)}</dd><dt>Location</dt><dd>${esc(r.site.name)}</dd><dt>Reported</dt><dd>${U.clock(r.time)}</dd><dt>Payment</dt><dd>up to ${U.money(r.pay * 1.3)}</dd><dt>Experience</dt><dd>${r.xp} XP base</dd>${T.monster ? '<dt>Note</dt><dd style="color:#a3291a">Previous crew report missing</dd>' : ''}</dl>
      <b style="font-size:13px">Available information</b><ul style="margin:4px 0 8px;padding-left:18px;font-size:13.5px">${r.info.map((i) => `<li>${esc(i)}</li>`).join('')}</ul>
      <b style="font-size:13px">Tools</b><div class="need">${tools}</div><b style="font-size:13px">Materials</b><div class="need">${mats}</div>
      <div class="btnrow"><button data-act="accept" ${M.active ? 'disabled' : ''}>${M.active ? 'Finish current order first' : 'Accept work order'}</button><button class="sand" data-act="mapsel">Show on map</button></div></div>`;
  }

  // ---- big map ----
  function rMap() {
    const sel = UI.sel;
    return head('City map · Al-Rimal', 'خريطة المدينة') + `<div class="sb"><div class="cols" style="grid-template-columns:minmax(0,1.6fr) minmax(0,1fr)"><div><canvas id="mapC" width="760" height="760"></canvas>
      <div class="legend"><span><i class="dot" style="background:#2fbf7a"></i>Active job</span><span><i class="dot" style="background:#e2672b"></i>Reports (by priority)</span><span><i class="dot" style="background:#0f7a4a;border-radius:2px"></i>Depot (restock, upgrades)</span><span><i class="dot" style="background:#ff7a1a"></i>You</span><span><i class="dot" style="background:#fff;border:1px solid #0f7a4a;border-radius:2px"></i>Truck</span></div></div>
      <div>${sel ? reportCard(sel) : '<div class="card"><p style="margin-top:0"><b>Click a report marker</b> to read it, or <b>click any road</b> to set a GPS waypoint.</p><div class="btnrow"><button class="sand" data-act="wpdepot">Route to depot</button><button class="ghost" data-act="wpclear">Clear waypoint</button></div></div>'}</div></div></div>`;
  }
  function drawBigMap() {
    const c = $('mapC'); if (!c) return;
    const g = c.getContext('2d'), S = c.width / MW;
    g.save(); g.scale(S, S); g.drawImage(mapImg, 0, 0);
    const route = UI.navTarget() ? UI.route(G.Player.inVehicle ? G.Truck : G.Player, UI.navTarget()) : null;
    if (route) { g.strokeStyle = '#1e90ff'; g.lineWidth = 5; g.lineJoin = 'round'; g.beginPath(); route.forEach((p, i) => { const [x, y] = toM(p.x, p.z); if (i) g.lineTo(x, y); else g.moveTo(x, y); }); g.stroke(); }
    drawSites(g, 9);
    g.fillStyle = '#13201b'; g.font = '600 13px sans-serif'; g.textAlign = 'center';
    const W = G.World;
    W.H.forEach((n, i) => { const [x, y] = toM(-W.HALF - 30, W.R[i]); g.save(); g.translate(x + 30, y - 9); g.fillText(n, 60, 0); g.restore(); });
    W.V.forEach((n, i) => { const [x, y] = toM(W.R[i], -W.HALF - 20); g.save(); g.translate(x - 9, y + 70); g.rotate(-Math.PI / 2); g.fillText(n, 0, 0); g.restore(); });
    const T = G.Truck, P = G.Player;
    { const [x, y] = toM(T.x, T.z); g.save(); g.translate(x, y); g.rotate(-T.yaw); g.fillStyle = '#fff'; g.strokeStyle = '#0f7a4a'; g.lineWidth = 2; g.fillRect(-5, -9, 10, 18); g.strokeRect(-5, -9, 10, 18); g.restore(); }
    if (!P.inVehicle) { const [x, y] = toM(P.x, P.z); g.fillStyle = '#ff7a1a'; g.strokeStyle = '#fff'; g.lineWidth = 3; g.beginPath(); g.arc(x, y, 8, 0, 7); g.fill(); g.stroke(); }
    g.restore();
    c.onclick = (e) => {
      const rc = c.getBoundingClientRect(), mx = ((e.clientX - rc.left) / rc.width) * MW, my = ((e.clientY - rc.top) / rc.height) * MW;
      const wx = mx / SC - EXT, wz = my / SC - EXT;
      const hit = G.Missions.pending.find((r) => Math.hypot(r.site.x - wx, r.site.z - wz) < 14);
      if (hit) { UI.sel = hit; UI.render(); return; }
      UI.sel = null; UI.waypoint = { x: wx, z: wz, name: G.World.describe(wx, wz) }; UI.toast('Waypoint set: ' + UI.waypoint.name, 'info'); UI.render();
    };
  }

  // ---- truck storage ----
  function rTruck() {
    const S = G.S, I = G.Items, cap = I.beltCap();
    const beltL = S.belt.map((t) => `<button class="tool on" data-act="unbelt" data-v="${t}">${icon(t)}<b>${esc(I.TOOLS[t].name)}</b><small>On belt — click to stow</small></button>`).join('');
    const truckL = Object.keys(I.TOOLS).filter((t) => S.owned[t] && !S.belt.includes(t)).map((t) => `<button class="tool" data-act="belt" data-v="${t}" ${S.belt.length >= cap ? 'disabled' : ''}>${icon(t)}<b>${esc(I.TOOLS[t].name)}</b><small>${esc(I.TOOLS[t].desc)}</small></button>`).join('');
    const rows = Object.keys(I.MATS).map((k) => `<tr><td><span class="sw" style="background:${I.MATS[k].color}"></span>${esc(I.MATS[k].name)}</td><td class="n">${S.stock[k]}</td><td class="n">${S.carry[k]}</td><td class="n"><button data-act="take" data-v="${k}" ${S.stock[k] > 0 && I.count(S.carry) < I.packCap() ? '' : 'disabled'}>Take 1</button> <button class="ghost" data-act="ret" data-v="${k}" ${S.carry[k] > 0 ? '' : 'disabled'}>Return</button></td></tr>`).join('');
    return head('Unit 07 · Truck storage', 'مخزن المركبة') + `<div class="sb"><div class="btnrow" style="margin:0 0 12px"><button data-act="kit" ${G.Missions.active ? '' : 'disabled'}>Load kit for current job</button><button class="ghost" data-act="retall">Return all materials</button></div>
      <div class="cols"><div><h3 style="margin:0">Tools</h3><p class="cap">Tool belt <b>${S.belt.length}/${cap}</b>. Keys 1–${cap} switch tools.</p><div class="tools">${beltL}</div><p class="cap" style="margin-top:12px">In the truck</p><div class="tools">${truckL || '<div class="empty">Every owned tool is on your belt.</div>'}</div></div>
      <div><h3 style="margin:0">Materials</h3><p class="cap">Carrying <b>${I.count(S.carry)}/${I.packCap()}</b> · truck holds <b>${I.count(S.stock)}/${I.truckCap()}</b></p><table class="inv"><tr><th>Material</th><th class="n">Truck</th><th class="n">Carried</th><th></th></tr>${rows}</table></div></div></div>`;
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
    UI.toast(missing.length ? 'Kit loaded, but short on: ' + missing.map(([k, n]) => `${n - S.carry[k]}× ${I.MATS[k].name}`).join(', ') + (I.count(S.carry) >= I.packCap() ? ' (hands full — make another trip)' : ' (restock at the depot)') : 'Kit loaded for the next steps.', missing.length ? 'warn' : 'ok', 5);
  }

  // ---- depot ----
  function rDepot() {
    const S = G.S, I = G.Items, tab = UI.dtab || 'mats';
    const tabs = `<div class="tabs">${[['mats', 'Materials'], ['tools', 'Tools'], ['upg', 'Truck & gear upgrades'], ['rest', 'Crew room']].map(([k, l]) => `<button data-act="dtab" data-v="${k}" class="${tab === k ? 'on' : ''}">${l}</button>`).join('')}</div>`;
    let body = '';
    const used = I.count(S.stock), cap = I.truckCap();
    if (tab === 'mats') body = `<p class="cap">Truck storage <b>${used}/${cap}</b> · Balance <b>${U.money(S.money)}</b></p><table class="inv"><tr><th>Material</th><th class="n">Price</th><th class="n">In truck</th><th></th></tr>${Object.keys(I.MATS).map((k) => `<tr><td><span class="sw" style="background:${I.MATS[k].color}"></span>${esc(I.MATS[k].name)}<div style="font-size:12px;color:#6b736e">${esc(I.MATS[k].desc)}</div></td><td class="n">${U.money(I.MATS[k].price)}</td><td class="n">${S.stock[k]}</td><td class="n"><button data-act="buy" data-v="${k}" data-n="1" ${S.money >= I.MATS[k].price && used < cap ? '' : 'disabled'}>+1</button> <button data-act="buy" data-v="${k}" data-n="5" ${S.money >= I.MATS[k].price * 5 && used + 5 <= cap ? '' : 'disabled'}>+5</button></td></tr>`).join('')}</table>`;
    else if (tab === 'tools') body = `<div class="tools">${Object.entries(I.TOOLS).map(([k, t]) => { const own = S.owned[k], lock = t.level > S.level; return `<button class="tool ${own ? 'on' : ''}" data-act="buytool" data-v="${k}" ${own || lock || S.money < t.price ? 'disabled' : ''}>${icon(k)}<b>${esc(t.name)}</b><small>${own ? 'Owned' : lock ? 'Unlocks at level ' + t.level : U.money(t.price)}</small><small>${esc(t.desc)}</small></button>`; }).join('')}</div>`;
    else if (tab === 'upg') body = `<table class="inv"><tr><th>Upgrade</th><th class="n">Level</th><th class="n">Cost</th><th></th></tr>${Object.entries(I.UPGRADES).map(([k, u]) => { const lv = S.upg[k], max = lv >= u.max, c = max ? 0 : u.cost[lv]; return `<tr><td><b>${esc(u.name)}</b><div style="font-size:12px;color:#6b736e">${esc(u.desc)}</div></td><td class="n">${lv}/${u.max}</td><td class="n">${max ? '—' : U.money(c)}</td><td class="n"><button data-act="upg" data-v="${k}" ${max || S.money < c ? 'disabled' : ''}>${max ? 'Maxed' : 'Buy'}</button></td></tr>`; }).join('')}</table>`;
    else body = `<div class="card"><p style="margin-top:0">Tea, dates and a working air conditioner. Rest to restore full health and stamina. The crew also re-parks your truck in the bay.</p><div class="btnrow"><button data-act="rest">Rest (free)</button></div><p style="font-size:13px;color:#5b6560">Your progress is saved automatically after every work order and purchase.</p></div>`;
    return head('Maintenance depot', 'مستودع الصيانة') + tabs + `<div class="sb">${body}</div>`;
  }

  // ---- results ----
  function rResult() {
    const r = UI.data;
    const cell = (l, v) => `<div><small>${l}</small><b>${Math.round(v)}</b><div class="mbar"><i style="width:${v}%"></i></div></div>`;
    return head('Work order closed · ' + esc(r.r.no), 'تم إغلاق البلاغ') + `<div class="sb"><div class="cols"><div class="card" style="text-align:center"><div class="bigGrade">${r.grade}</div><div>${esc(r.r.title)}</div><div style="color:#6b736e;font-size:13px">${esc(r.r.site.name)}</div>
      <div class="payout" style="margin-top:10px">+${U.money(r.pay)}</div><div>+${r.xp} XP · +${r.rep} reputation</div>${r.lvlUp ? `<p style="background:#0f7a4a;color:#fff;border-radius:10px;padding:8px">Promoted to level ${G.S.level}! New report types and tools unlocked.</p>` : ''}</div>
      <div><div class="grades">${cell('Quality', r.quality)}${cell('Time', r.time)}${cell('Materials', r.materials)}${cell('Safety', r.safety)}${cell('No damage', r.damage)}</div>
      <dl class="kv"><dt>Time on job</dt><dd>${Math.floor(r.secs / 60)}m ${Math.round(r.secs % 60)}s (par ${Math.round(r.r.par / 60)}m)</dd><dt>Materials used</dt><dd>${r.used} units (ideal ${r.ideal})</dd><dt>Overall</dt><dd>${Math.round(r.overall)}/100</dd></dl>
      ${r.notes.length ? `<b>Inspector notes</b><ul style="margin:4px 0;padding-left:18px">${r.notes.map((n) => `<li>${esc(n)}</li>`).join('')}</ul>` : '<p>Inspector notes: clean job. No incidents.</p>'}
      <div class="btnrow"><button data-act="close">Back to work</button></div></div></div></div>`;
  }
  function rPause() {
    let vol = 0.85; try { vol = +(localStorage.getItem('hafriyat_vol') || 0.85); } catch (e) {}
    return head('Paused', 'استراحة') + `<div class="sb"><div class="cols"><div class="card"><div class="cgrid" style="color:var(--ink)">${document.querySelector('.cgrid').innerHTML}</div></div>
      <div class="card"><label for="vol"><b>Volume</b></label><input id="vol" type="range" min="0" max="1" step="0.05" value="${vol}" style="width:100%;min-height:40px">
      <p style="font-size:13px;color:#5b6560">Tip: missing a tool? Walk to the back of the truck and press E. Missing a material? The depot (green D on the map) sells everything.</p>
      <div class="btnrow"><button data-act="close">Resume</button><button class="ghost" data-act="reset" style="color:#a3291a">${UI.confirmReset ? 'Click again: erase career' : 'Start a new career'}</button></div></div></div></div>`;
  }
  function rKO() { return head('You were knocked out', 'إصابة') + `<div class="sb"><div class="card"><p style="margin-top:0">${esc(UI.data || '')}</p><div class="btnrow"><button data-act="close">Continue</button></div></div></div>`; }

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
      case 'belt': if (S.belt.length < I.beltCap() && !S.belt.includes(v)) S.belt.push(v); G.Audio.play('click'); break;
      case 'unbelt': S.belt = S.belt.filter((t) => t !== v); if (G.Player.tool === v) G.Player.setTool(null); G.Audio.play('click'); break;
      case 'take': if (S.stock[v] > 0 && I.count(S.carry) < I.packCap()) { S.stock[v]--; S.carry[v]++; G.Truck.refreshCargo(); G.Audio.play('shovel', null, 0.3); } break;
      case 'ret': if (S.carry[v] > 0) { S.carry[v]--; S.stock[v]++; G.Truck.refreshCargo(); } break;
      case 'retall': for (const k in S.carry) { S.stock[k] += S.carry[k]; S.carry[k] = 0; } G.Truck.refreshCargo(); break;
      case 'kit': loadKit(); break;
      case 'dtab': UI.dtab = v; break;
      case 'buy': { const n = +b.dataset.n, c = I.MATS[v].price * n; if (S.money >= c && I.count(S.stock) + n <= I.truckCap()) { S.money -= c; S.stock[v] += n; G.Truck.refreshCargo(); G.Audio.play('cone'); G.save(); } break; }
      case 'buytool': { const t = I.TOOLS[v]; if (!S.owned[v] && S.money >= t.price && t.level <= S.level) { S.money -= t.price; S.owned[v] = 1; if (S.belt.length < I.beltCap()) S.belt.push(v); G.Audio.play('ok'); UI.toast(t.name + ' purchased and stored in the truck.', 'ok'); G.Truck.refreshCargo(); G.save(); } break; }
      case 'upg': { const u = I.UPGRADES[v], lv = S.upg[v]; if (lv < u.max && S.money >= u.cost[lv]) { S.money -= u.cost[lv]; S.upg[v]++; G.Audio.play('ok'); UI.toast(u.name + ' installed.', 'ok'); G.save(); } break; }
      case 'rest': G.Player.hp = 100; G.Player.st = 100; G.Game.parkAtDepot(); UI.toast('Rested. Health restored.', 'ok'); G.save(); break;
      case 'reset': if (UI.confirmReset) { try { localStorage.removeItem('hafriyat_v1'); } catch (er) {} location.reload(); return; } UI.confirmReset = true; break;
    }
    UI.refresh(); UI.render();
  }
})();

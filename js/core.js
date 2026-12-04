// HAFRIYAT — core: namespace, utilities, input, persistent state
(function () {
  const G = (window.G = {});
  const U = (G.U = {
    clamp: (v, a, b) => (v < a ? a : v > b ? b : v),
    lerp: (a, b, t) => a + (b - a) * t,
    rand: (a, b) => a + Math.random() * (b - a),
    randi: (a, b) => Math.floor(a + Math.random() * (b - a + 1)),
    pick: (a) => a[Math.floor(Math.random() * a.length)],
    damp: (a, b, l, dt) => a + (b - a) * (1 - Math.exp(-l * dt)),
    angDiff(a, b) {
      let d = (b - a) % (Math.PI * 2);
      if (d > Math.PI) d -= Math.PI * 2;
      if (d < -Math.PI) d += Math.PI * 2;
      return d;
    },
    dist: (ax, az, bx, bz) => Math.hypot(ax - bx, az - bz),
    money: (v) => { const n = Math.round(v).toLocaleString('en-US'); return G.lang === 'ar' ? n + ' ر.س' : 'SAR ' + n; },
    seeded(s) {
      s = s % 2147483647 || 1;
      return () => ((s = (s * 16807) % 2147483647) - 1) / 2147483646;
    },
    clock(min) {
      const m = ((Math.floor(min) % 1440) + 1440) % 1440;
      return String(Math.floor(m / 60)).padStart(2, '0') + ':' + String(m % 60).padStart(2, '0');
    },
    esc: (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])),
  });

  // ---------- input ----------
  G.keys = {};
  G.pressed = {};
  G.mouse = { dx: 0, dy: 0, down: false, pressed: false, released: false, rdown: false, locked: false };
  G.uiOpen = false;
  addEventListener('keydown', (e) => {
    if (e.code === 'Tab' || e.code === 'Space' || e.code.startsWith('Arrow')) e.preventDefault();
    if (e.repeat) return;
    G.keys[e.code] = true;
    G.pressed[e.code] = true;
  });
  addEventListener('keyup', (e) => { G.keys[e.code] = false; });
  addEventListener('blur', () => { G.keys = {}; G.mouse.down = false; G.mouse.rdown = false; });
  addEventListener('mousemove', (e) => {
    if (G.mouse.locked || G.mouse.rdown) { G.mouse.dx += e.movementX || 0; G.mouse.dy += e.movementY || 0; }
  });
  addEventListener('mousedown', (e) => {
    if (G.uiOpen) return;
    if (e.button === 0) { G.mouse.down = true; G.mouse.pressed = true; }
    if (e.button === 2) G.mouse.rdown = true;
  });
  addEventListener('mouseup', (e) => {
    if (e.button === 0) { if (G.mouse.down) G.mouse.released = true; G.mouse.down = false; }
    if (e.button === 2) G.mouse.rdown = false;
  });
  addEventListener('contextmenu', (e) => e.preventDefault());
  document.addEventListener('pointerlockchange', () => { G.mouse.locked = !!document.pointerLockElement; });
  G.lock = () => {
    const c = document.getElementById('game');
    try { const p = c.requestPointerLock && c.requestPointerLock(); if (p && p.catch) p.catch(() => {}); } catch (e) {}
  };
  G.unlock = () => { try { if (document.pointerLockElement) document.exitPointerLock(); } catch (e) {} };
  G.endFrame = () => {
    G.pressed = {};
    G.mouse.dx = G.mouse.dy = 0;
    G.mouse.pressed = G.mouse.released = false;
  };

  // ---------- persistent career state ----------
  G.defaultState = () => ({
    v: 1,
    money: 2000,
    xp: 0,
    level: 1,
    rep: 0,
    owned: { shovel: 1, pickaxe: 1, flashlight: 1, tape: 1, cones: 1, compactor: 1, rake: 1 },
    belt: ['shovel', 'tape', 'cones', 'flashlight'],
    upg: { engine: 0, storage: 0, belt: 0, pack: 0, lights: 0, bumper: 0 },
    stock: { gravel: 8, asphalt: 3, concrete: 3, pipe: 0, cable: 0, timber: 0, flare: 2, medkit: 2 },
    carry: { gravel: 0, asphalt: 0, concrete: 0, pipe: 0, cable: 0, timber: 0, flare: 0, medkit: 0 },
    seq: 0,
    done: 0,
    clock: 17 * 60 + 5,
    history: [],
  });
  G.S = G.defaultState();
  G.save = () => { try { localStorage.setItem('hafriyat_v1', JSON.stringify(G.S)); } catch (e) {} };
  G.loadSave = () => {
    try {
      const s = JSON.parse(localStorage.getItem('hafriyat_v1'));
      if (s && s.v === 1) {
        const d = G.defaultState();
        for (const k in d) if (s[k] === undefined) s[k] = d[k];
        for (const k of ['upg', 'stock', 'carry']) for (const j in d[k]) if (s[k][j] === undefined) s[k][j] = d[k][j];
        return s;
      }
    } catch (e) {}
    return null;
  };
  G.xpFor = (lvl) => 300 * (lvl - 1) * lvl / 2; // xp needed to reach level
  G.addXP = (n) => {
    G.S.xp += n;
    let up = false;
    while (G.S.xp >= G.xpFor(G.S.level + 1)) { G.S.level++; up = true; }
    return up;
  };
})();

// HAFRIYAT — excavation sites: pits, ladders, water, props; particle FX; interaction markers
(function () {
  const G = window.G, U = G.U;
  const Sx = (G.Sites = {});
  const lam = (c, o) => new THREE.MeshLambertMaterial(Object.assign({ color: c }, o || {}));
  const FLOOR = { dirt: [0xb89a7a, 'dirt'], mud: [0x6e5a48, 'dirt'], gravel: [0xffffff, 'gravel'], compact: [0xa8a49c, 'gravel'], sand: [0xffffff, 'sand'], asphalt: [0xffffff, 'patch'] };
  function mesh(geo, mt, x, y, z, p) { const o = new THREE.Mesh(geo, mt); o.position.set(x, y, z); o.castShadow = true; o.receiveShadow = true; if (p) p.add(o); return o; }
  Sx.mesh = mesh; Sx.lam = lam;

  Sx.open = (s, o) => {
    o = o || {};
    if (!s.surf) Sx.prepare(s);
    if (s.group) G.World.scene.remove(s.group);
    const W = G.World, g = (s.group = new THREE.Group()); W.scene.add(g);
    s.depth = o.depth || s.depth; s.open = true; s.floorY = s.surface - s.depth; s.lid.visible = false;
    const d = s.depth + 0.2, top = s.surface + 0.005;
    // walls (face inward)
    if (!Sx.wallMat) { Sx.wallMat = new THREE.MeshLambertMaterial({ map: W.T.dirt }); }
    const wall = (w, x, z, ry) => {
      const geo = new THREE.PlaneGeometry(w, d); const uv = geo.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setX(i, (uv.getX(i) * w) / 4);
      const m = mesh(geo, Sx.wallMat, x, top - d / 2, z, g); m.rotation.y = ry; m.castShadow = false; return m;
    };
    wall(s.hx * 2, s.x, s.z - s.hz, 0); wall(s.hx * 2, s.x, s.z + s.hz, Math.PI);
    wall(s.hz * 2, s.x - s.hx, s.z, Math.PI / 2); wall(s.hz * 2, s.x + s.hx, s.z, -Math.PI / 2);
    // floor
    s.floor = mesh(new THREE.PlaneGeometry(s.hx * 2, s.hz * 2).rotateX(-Math.PI / 2), lam(0xffffff), s.x, s.floorY, s.z, g);
    s.floor.castShadow = false; Sx.setFloorKind(s, o.floor || 'dirt');
    // broken rim
    if (s.kind === 'road') {
      const rimM = lam(0x3c3d41);
      for (let i = 0; i < 26; i++) {
        const side = i % 4, t = Math.random() * 2 - 1;
        const x = side < 2 ? s.x + t * s.hx : s.x + (side === 2 ? -1 : 1) * (s.hx + 0.15);
        const z = side < 2 ? s.z + (side === 0 ? -1 : 1) * (s.hz + 0.15) : s.z + t * s.hz;
        const c = mesh(new THREE.BoxGeometry(U.rand(0.3, 0.8), 0.08, U.rand(0.25, 0.5)), rimM, x, 0.05, z, g); c.rotation.set(U.rand(-0.15, 0.15), U.rand(0, 3), U.rand(-0.15, 0.15));
      }
    } else {
      const spoil = lam(0x9a7650);
      for (let i = 0; i < 3; i++) mesh(new THREE.ConeGeometry(U.rand(1.4, 2.2), U.rand(0.9, 1.5), 9), spoil, s.x + s.hx + 2.5, 0.5, s.z - s.hz + i * 3, g);
    }
    // ladder
    const lx = s.axis === 'x' ? s.x - s.hx + 0.28 : s.x, lz = s.axis === 'x' ? s.z : s.z - s.hz + 0.28;
    s.ladder = {
      bottom: s.axis === 'x' ? { x: s.x - s.hx + 0.9, z: s.z } : { x: s.x, z: s.z - s.hz + 0.9 },
      top: s.axis === 'x' ? { x: s.x - s.hx - 0.75, z: s.z } : { x: s.x, z: s.z - s.hz - 0.75 },
      pos: { x: lx, z: lz }, faceDown: s.axis === 'x' ? Math.PI / 2 : 0,
    };
    s.ladderG = new THREE.Group(); s.ladderG.position.set(lx, 0, lz); if (s.axis === 'z') s.ladderG.rotation.y = Math.PI / 2; g.add(s.ladderG);
    Sx.buildLadder(s);
    // water (hidden unless used)
    s.water = mesh(new THREE.PlaneGeometry(s.hx * 2, s.hz * 2).rotateX(-Math.PI / 2), new THREE.MeshPhongMaterial({ color: 0x4f5f58, transparent: true, opacity: 0.85, shininess: 120, specular: 0x777777 }), s.x, s.floorY, s.z, g);
    s.water.visible = false; s.water.castShadow = false; s.waterY = null;
    // work lamp on a tripod at the pit edge (makes the scene readable at night)
    const lampP = s.axis === 'x' ? { x: s.x + s.hx + 1.0, z: s.z - s.hz - 1.0 } : { x: s.x + s.hx + 1.0, z: s.z + s.hz + 1.0 };
    const tri = new THREE.Group(); tri.position.set(lampP.x, s.surface, lampP.z); g.add(tri);
    for (let i = 0; i < 3; i++) { const leg = mesh(new THREE.CylinderGeometry(0.025, 0.025, 2.2, 5), lam(0x333333), Math.cos(i * 2.1) * 0.35, 1.05, Math.sin(i * 2.1) * 0.35, tri); leg.rotation.set(Math.sin(i * 2.1) * 0.3, 0, -Math.cos(i * 2.1) * 0.3); }
    s.lampHead = mesh(new THREE.BoxGeometry(0.4, 0.3, 0.15), new THREE.MeshBasicMaterial({ color: 0x555555 }), 0, 2.2, 0, tri);
    s.lampHead.lookAt(new THREE.Vector3(s.x, s.floorY, s.z));
    s.lampPos = new THREE.Vector3(lampP.x, s.surface + 2.2, lampP.z);
    W.addBox(lampP.x - 0.35, lampP.z - 0.35, lampP.x + 0.35, lampP.z + 0.35, 2.5, 'tripod');
    s.tripodBox = W.boxes[W.boxes.length - 1];
    return s;
  };

  Sx.buildLadder = (s) => {
    const L = s.ladderG; while (L.children.length) L.remove(L.children[0]);
    const h = s.surface + 0.9 - s.floorY; if (h < 0.4) return;
    const mt = lam(0xc9c9c9);
    for (const z of [-0.25, 0.25]) mesh(new THREE.BoxGeometry(0.05, h, 0.05), mt, 0, s.floorY + h / 2, z, L);
    for (let y = s.floorY + 0.3; y < s.surface + 0.8; y += 0.32) mesh(new THREE.BoxGeometry(0.04, 0.04, 0.5), mt, 0, y, 0, L);
  };

  Sx.setFloor = (s, y, kind) => {
    s.floorY = Math.min(s.surface, y);
    s.floor.position.y = s.floorY + 0.002;
    if (kind) Sx.setFloorKind(s, kind);
    Sx.buildLadder(s);
    if (s.water.visible && s.waterY != null && s.waterY < s.floorY) s.water.visible = false;
    if (s.lampHead) s.lampHead.lookAt(new THREE.Vector3(s.x, s.floorY, s.z));
  };
  Sx.setFloorKind = (s, kind) => {
    const f = FLOOR[kind]; if (!f) return;
    s.floor.material.color.setHex(f[0]); s.floor.material.map = G.World.T[f[1]]; s.floor.material.needsUpdate = true; s.floorKind = kind;
  };
  Sx.setWater = (s, y) => {
    if (y == null || y <= s.floorY + 0.02) { s.water.visible = false; s.waterY = null; return; }
    s.water.visible = true; s.waterY = y; s.water.position.y = y;
  };

  Sx.prepare = (s) => {
    if (s.surf) return;
    s.surf = new THREE.Group(); G.World.scene.add(s.surf); s.props = {};
  };
  Sx.close = (s, patched) => {
    for (const k of ['group', 'surf']) if (s[k]) { G.World.scene.remove(s[k]); s[k].traverse((o) => { if (o.geometry) o.geometry.dispose(); }); }
    for (const k of ['tripodBox', 'valveCol', 'cabCol']) if (s[k]) { s[k].off = true; s[k] = null; }
    s.workLightOn = false;
    s.group = null; s.surf = null; s.readables = []; s.open = false; s.floorY = s.surface; s.props = {}; s.waterY = null;
    s.lid.visible = true;
    if (patched) s.lid.material = s.kind === 'road' ? G.World.M.patch : G.World.M.sand;
  };

  // ----- props -----
  const P = (Sx.props = {});
  P.debris = (s, x, z, size) => {
    const g = new THREE.Group(); g.position.set(x, s.floorY, z); s.group.add(g);
    const m1 = lam(0x5e4733), m2 = lam(0x3c3d41), m3 = lam(0x8a8478);
    for (let i = 0; i < 9; i++) { const r = U.rand(0.18, 0.42) * size; mesh(new THREE.DodecahedronGeometry(r), [m1, m2, m3][i % 3], U.rand(-0.5, 0.5) * size, r * 0.6, U.rand(-0.5, 0.5) * size, g).rotation.set(U.rand(0, 3), U.rand(0, 3), 0); }
    mesh(new THREE.ConeGeometry(0.75 * size, 0.6 * size, 8), m1, 0, 0.3 * size, 0, g);
    return g;
  };
  P.slab = (s, x, z) => { const g = new THREE.Group(); g.position.set(x, s.floorY, z); s.group.add(g); const m = mesh(new THREE.BoxGeometry(1.2, 0.35, 0.9), lam(0xa9a6a0, { map: G.World.T.concrete }), 0, 0.2, 0, g); m.rotation.set(0.15, 0.4, 0.1); return g; };
  P.pipe = (s, broken) => {
    const g = new THREE.Group(); s.group.add(g);
    const len = (s.axis === 'x' ? s.hz : s.hx) * 2 + 0.2, y = s.floorY + 0.45;
    const geo = new THREE.CylinderGeometry(0.17, 0.17, len, 14);
    const pm = mesh(geo, lam(0x3a6d9a), s.x, y, s.z, g);
    if (s.axis === 'x') pm.rotation.x = Math.PI / 2; else pm.rotation.z = Math.PI / 2;
    g.userData.main = pm;
    if (broken) { const cr = mesh(new THREE.CylinderGeometry(0.19, 0.19, 0.9, 14), lam(0x7a2a1a), s.x, y, s.z, g); cr.rotation.copy(pm.rotation); g.userData.cracked = cr; }
    // couplings
    const along = s.axis === 'x' ? [0, 1] : [1, 0];
    g.userData.cpl = [-0.55, 0.55].map((o) => { const c = mesh(new THREE.CylinderGeometry(0.22, 0.22, 0.14, 14), lam(0x777b80), s.x + along[0] * o, y, s.z + along[1] * o, g); c.rotation.copy(pm.rotation); return c; });
    return g;
  };
  P.cable = (s) => {
    const g = new THREE.Group(); s.group.add(g);
    const len = (s.axis === 'x' ? s.hx : s.hz) * 2 + 0.2, y = s.floorY + 0.35;
    const c = mesh(new THREE.CylinderGeometry(0.07, 0.07, len, 8), lam(0x111111), s.x, y, s.z - (s.axis === 'x' ? 0.8 : 0), g);
    if (s.axis === 'x') c.rotation.z = Math.PI / 2; else { c.rotation.x = Math.PI / 2; c.position.x = s.x - 0.8; c.position.z = s.z; }
    const exposed = mesh(new THREE.CylinderGeometry(0.075, 0.075, 0.5, 8), lam(0xc47a2a, { emissive: 0x331100 }), c.position.x, y, c.position.z, g); exposed.rotation.copy(c.rotation);
    g.userData.core = exposed; g.userData.pos = { x: c.position.x, y, z: c.position.z };
    return g;
  };
  P.tunnel = (s, wallSide, off, clean) => {
    // dark hole in a pit wall; wallSide: 'n','s','e','w'
    const g = new THREE.Group(); s.group.add(g);
    const y = s.floorY + 0.85, o = off || 0;
    let x = s.x + o, z = s.z, ry = 0;
    if (wallSide === 'n') { z = s.z - s.hz + 0.02; ry = 0; } else if (wallSide === 's') { z = s.z + s.hz - 0.02; ry = Math.PI; }
    else if (wallSide === 'w') { x = s.x - s.hx + 0.02; z = s.z + o; ry = Math.PI / 2; } else { x = s.x + s.hx - 0.02; z = s.z + o; ry = -Math.PI / 2; }
    const hole = mesh(new THREE.CircleGeometry(0.85, 20), new THREE.MeshBasicMaterial({ color: 0x050302 }), x, y, z, g); hole.rotation.y = ry; hole.scale.y = 1.15; hole.castShadow = false;
    const rim = mesh(new THREE.RingGeometry(0.82, 1.05, 20), lam(0x3b2a1c), x, y, z, g); rim.rotation.y = ry; rim.scale.y = 1.15; rim.position.add(new THREE.Vector3(Math.sin(ry) * 0.005, 0, Math.cos(ry) * 0.005));
    // claw marks
    if (!clean) for (let i = 0; i < 4; i++) { const cm = mesh(new THREE.PlaneGeometry(0.05, 0.7), new THREE.MeshBasicMaterial({ color: 0x1a120b }), x + Math.cos(ry) * (1.2 + i * 0.12), y + 0.1, z - Math.sin(ry) * (1.2 + i * 0.12), g); cm.rotation.set(0, ry, 0.3); cm.position.add(new THREE.Vector3(Math.sin(ry) * 0.01, 0, Math.cos(ry) * 0.01)); }
    const inward = { x: Math.sin(ry), z: Math.cos(ry) };
    g.userData = { x, y, z, ry, hole, inward, mouth: { x: x + inward.x * 0.8, z: z + inward.z * 0.8 } };
    return g;
  };
  P.seal = (tun, k) => {
    // concrete plug that grows as it's poured
    if (!tun.userData.plug) { const u = tun.userData; const p = mesh(new THREE.CircleGeometry(1.0, 20), lam(0xb9b6ae, { map: G.World.T.concrete }), u.x, u.y, u.z, tun); p.rotation.y = u.ry; p.position.add(new THREE.Vector3(u.inward.x * 0.02, 0, u.inward.z * 0.02)); u.plug = p; }
    tun.userData.plug.scale.set(k, k * 1.15, 1);
  };
  P.crack = (s, x, y, z, ry, parent) => {
    const tex = G.World.ctex(64, 64, (g) => { g.strokeStyle = '#120c08'; g.lineWidth = 3; g.beginPath(); let px = 32, py = 0; g.moveTo(px, py); while (py < 64) { px += U.rand(-10, 10); py += U.rand(6, 12); g.lineTo(px, py); } g.stroke(); g.lineWidth = 1.5; g.beginPath(); g.moveTo(32, 20); g.lineTo(50, 34); g.lineTo(58, 50); g.stroke(); });
    const m = mesh(new THREE.PlaneGeometry(1.4, 1.4), new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2 }), x, y, z, parent || s.group);
    m.rotation.y = ry; m.castShadow = false; return m;
  };
  P.roadCrack = (s, x, z, size) => {
    const tex = G.World.ctex(128, 128, (g) => {
      g.strokeStyle = 'rgba(10,8,6,.95)'; g.lineCap = 'round';
      for (let b = 0; b < 5; b++) { g.lineWidth = U.rand(2, 5); g.beginPath(); let px = 64, py = 64; g.moveTo(px, py); const a = (b / 5) * Math.PI * 2 + U.rand(-0.3, 0.3); for (let i = 0; i < 6; i++) { px += Math.cos(a) * 10 + U.rand(-6, 6); py += Math.sin(a) * 10 + U.rand(-6, 6); g.lineTo(px, py); } g.stroke(); }
      g.fillStyle = 'rgba(0,0,0,.6)'; g.beginPath(); g.arc(64, 64, 9, 0, 7); g.fill();
    });
    const m = mesh(new THREE.PlaneGeometry(size, size).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -4 }), x, 0.035, z, s.surf);
    m.castShadow = false; return m;
  };
  P.puddle = (s, r) => {
    const m = mesh(new THREE.CircleGeometry(1, 28).rotateX(-Math.PI / 2), new THREE.MeshPhongMaterial({ color: 0x5a6a66, transparent: true, opacity: 0.75, shininess: 140, specular: 0x999999, polygonOffset: true, polygonOffsetFactor: -3 }), s.x, 0.04, s.z, s.surf);
    m.scale.set(r, 1, r * 0.8); m.castShadow = false; return m;
  };
  P.valve = (s) => {
    const g = new THREE.Group(); g.position.set(s.valve.x, G.World.groundHeight(s.valve.x, s.valve.z), s.valve.z); s.surf.add(g);
    mesh(new THREE.BoxGeometry(0.7, 0.12, 0.7), lam(0x3a3c40), 0, 0.06, 0, g);
    mesh(new THREE.CylinderGeometry(0.05, 0.05, 0.5, 6), lam(0x777), 0, 0.3, 0, g);
    const w = mesh(new THREE.TorusGeometry(0.22, 0.035, 6, 14), lam(0x2a6fb5), 0, 0.55, 0, g); w.rotation.x = Math.PI / 2;
    g.userData.wheel = w;
    G.World.addCircle(s.valve.x, s.valve.z, 0.3, 'valve'); s.valveCol = G.World.circles[G.World.circles.length - 1];
    return g;
  };
  P.cabinet = (s) => {
    const g = new THREE.Group(); g.position.set(s.cabinet.x, G.World.groundHeight(s.cabinet.x, s.cabinet.z), s.cabinet.z); s.surf.add(g);
    mesh(new THREE.BoxGeometry(1.0, 1.5, 0.5), lam(0x7d8a7a), 0, 0.75, 0, g);
    const tex = G.World.ctex(64, 64, (c) => { c.fillStyle = '#f2c200'; c.beginPath(); c.moveTo(32, 4); c.lineTo(62, 58); c.lineTo(2, 58); c.fill(); c.fillStyle = '#111'; c.font = 'bold 34px sans-serif'; c.textAlign = 'center'; c.fillText('⚡', 32, 52); });
    for (const z of [0.26, -0.26]) { const m = mesh(new THREE.PlaneGeometry(0.35, 0.35), new THREE.MeshBasicMaterial({ map: tex, transparent: true }), 0, 1.05, z, g); if (z < 0) m.rotation.y = Math.PI; }
    const led = mesh(new THREE.SphereGeometry(0.04, 6, 4), new THREE.MeshBasicMaterial({ color: 0x22ff44 }), 0.35, 1.35, 0.26, g);
    g.userData.led = led;
    G.World.addCircle(s.cabinet.x, s.cabinet.z, 0.6, 'cabinet'); s.cabCol = G.World.circles[G.World.circles.length - 1];
    return g;
  };
  P.timber = (s, x, z, ry) => {
    const g = new THREE.Group(); g.position.set(x, s.floorY, z); g.rotation.y = ry; s.group.add(g);
    const wm = lam(0xa87a4a);
    mesh(new THREE.BoxGeometry(0.12, 2.6, 0.2), wm, 0, 1.3, 0, g); mesh(new THREE.BoxGeometry(1.4, 0.15, 0.2), wm, 0, 2.3, 0, g);
    const st = mesh(new THREE.BoxGeometry(0.1, 0.1, 1.8), wm, 0, 1.2, 0.75, g); st.rotation.x = 0.7;
    return g;
  };
  P.steel = (s, x, z, ry, len) => { const g = new THREE.Group(); g.position.set(x, s.floorY + 1.5, z); g.rotation.y = ry; s.group.add(g); mesh(new THREE.BoxGeometry(len, 0.22, 0.12), lam(0x5a6066), 0, 0, 0, g); return g; };
  P.footing = (s, k) => { if (!s.props.footing) { s.props.footing = mesh(new THREE.BoxGeometry(s.hx * 2 - 0.4, 1, s.hz * 2 - 0.4), lam(0xb9b6ae, { map: G.World.T.concrete }), s.x, s.floorY, s.z, s.group); } const f = s.props.footing; f.scale.y = Math.max(0.01, k * 0.5); f.position.y = s.floorY + f.scale.y * 0.5; };
  P.helmet = (s, x, z) => { const g = new THREE.Group(); g.position.set(x, s.floorY + 0.12, z); g.rotation.set(0.4, 1, 1.4); s.group.add(g); mesh(new THREE.SphereGeometry(0.16, 10, 6, 0, 6.3, 0, Math.PI / 2), lam(0xf2b01e), 0, 0, 0, g); mesh(new THREE.CylinderGeometry(0.2, 0.2, 0.02, 12), lam(0xf2b01e), 0, 0, 0.03, g); return g; };
  P.note = (s, x, y, z, ry) => {
    const tex = G.World.ctex(128, 96, (c) => { c.fillStyle = '#efe7cf'; c.fillRect(0, 0, 128, 96); c.fillStyle = '#1a1a1a'; if (G.lang === 'ar') { c.textAlign = 'center'; c.direction = 'rtl'; c.font = 'bold 15px sans-serif'; c.fillText('لا تحفروا', 64, 26); c.fillText('بعد المغرب.', 64, 47); c.font = '13px sans-serif'; c.fillText('إنه يطرق ردّاً', 64, 76); } else { c.font = 'bold 13px sans-serif'; c.fillText('DO NOT DIG', 22, 26); c.fillText('AFTER MAGHRIB.', 14, 46); c.font = 'italic 11px serif'; c.fillText('it knocks back', 26, 74); } });
    const m = mesh(new THREE.PlaneGeometry(0.5, 0.38), new THREE.MeshLambertMaterial({ map: tex }), x, y, z, s.group); m.rotation.y = ry;
    (s.readables = s.readables || []).push({ x: x + Math.sin(ry) * 0.6, z: z + Math.cos(ry) * 0.6, y: s.floorY, text: 'A municipal memo from 1987, nailed to the wall: "DO NOT DIG AFTER MAGHRIB." Someone added in pen: "it knocks back". The rest of the page is clawed away.' });
    return m;
  };
  // citizen NPC (thobe + shemagh) who made the report
  P.citizen = (s, x, z, faceX, faceZ) => {
    const g = new THREE.Group(); g.position.set(x, G.World.groundHeight(x, z), z); s.surf.add(g);
    const thobe = lam(0xf4f4f0), skin = lam(0x9b6b47), red = G.World.ctex(32, 32, (c) => { c.fillStyle = '#fff'; c.fillRect(0, 0, 32, 32); c.fillStyle = '#c0242a'; for (let i = 0; i < 32; i += 8) for (let j = 0; j < 32; j += 8) if ((i + j) % 16 === 0) c.fillRect(i, j, 4, 4); });
    mesh(new THREE.CylinderGeometry(0.22, 0.3, 1.45, 10), thobe, 0, 0.72, 0, g);
    mesh(new THREE.BoxGeometry(0.22, 0.26, 0.22), skin, 0, 1.6, 0, g);
    mesh(new THREE.BoxGeometry(0.2, 0.08, 0.06), lam(0x222222), 0, 1.5, 0.1, g);
    const sh = mesh(new THREE.ConeGeometry(0.24, 0.42, 4), new THREE.MeshLambertMaterial({ map: red }), 0, 1.7, -0.03, g); sh.rotation.y = Math.PI / 4;
    mesh(new THREE.TorusGeometry(0.12, 0.025, 5, 12), lam(0x111111), 0, 1.79, 0, g).rotation.x = Math.PI / 2;
    const arm = mesh(new THREE.BoxGeometry(0.1, 0.55, 0.1), thobe, 0.27, 1.1, 0, g);
    g.rotation.y = Math.atan2(faceX - x, faceZ - z);
    g.userData.arm = arm;
    return g;
  };

  // ----- particles -----
  const FX = (G.FX = {});
  const MAXP = 600;
  let pts, pos, col, vel, life, nP = 0, addPts, aPos, aCol, aVel, aLife, nA = 0;
  FX.build = (scene) => {
    const mk = (additive) => {
      const geo = new THREE.BufferGeometry();
      const p = new Float32Array(MAXP * 3), c = new Float32Array(MAXP * 3);
      for (let k = 0; k < MAXP; k++) p[k * 3 + 1] = -999;
      geo.setAttribute('position', new THREE.BufferAttribute(p, 3)); geo.setAttribute('color', new THREE.BufferAttribute(c, 3));
      const m = new THREE.PointsMaterial({ size: additive ? 0.12 : 0.16, vertexColors: true, transparent: true, depthWrite: false, blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending, opacity: additive ? 1 : 0.9 });
      const o = new THREE.Points(geo, m); o.frustumCulled = false; scene.add(o);
      return { o, p, c, v: new Float32Array(MAXP * 3), l: new Float32Array(MAXP), n: 0 };
    };
    pts = mk(false); addPts = mk(true);
  };
  const TYPES = {
    dust: { c: [0.45, 0.34, 0.22], sp: 1.6, up: 2.2, life: 0.9, g: -6 },
    gravel: { c: [0.55, 0.54, 0.5], sp: 1.4, up: 2.5, life: 0.8, g: -9 },
    asphalt: { c: [0.12, 0.12, 0.13], sp: 1.2, up: 1.6, life: 0.8, g: -8 },
    concrete: { c: [0.78, 0.77, 0.74], sp: 1.0, up: 1.2, life: 0.9, g: -7 },
    water: { c: [0.55, 0.7, 0.8], sp: 1.4, up: 3.5, life: 1.0, g: -9 },
    spark: { c: [1.0, 0.7, 0.25], sp: 3.5, up: 3, life: 0.45, g: -12, add: true },
    weld: { c: [0.7, 0.85, 1.0], sp: 2.5, up: 2, life: 0.3, g: -10, add: true },
    flare: { c: [1.0, 0.25, 0.15], sp: 0.6, up: 1.8, life: 0.7, g: 1, add: true },
    hit: { c: [0.25, 0.3, 0.12], sp: 3, up: 2.5, life: 0.6, g: -10 },
  };
  FX.burst = (type, x, y, z, n) => {
    const T = TYPES[type]; if (!T || !pts) return;
    const S = T.add ? addPts : pts;
    for (let i = 0; i < n; i++) {
      const k = S.n % MAXP; S.n++;
      S.p[k * 3] = x + U.rand(-0.15, 0.15); S.p[k * 3 + 1] = y; S.p[k * 3 + 2] = z + U.rand(-0.15, 0.15);
      S.v[k * 3] = U.rand(-1, 1) * T.sp; S.v[k * 3 + 1] = U.rand(0.3, 1) * T.up; S.v[k * 3 + 2] = U.rand(-1, 1) * T.sp;
      const j = U.rand(0.85, 1.15); S.c[k * 3] = T.c[0] * j; S.c[k * 3 + 1] = T.c[1] * j; S.c[k * 3 + 2] = T.c[2] * j;
      S.l[k] = T.life * U.rand(0.6, 1.2); S.gr = S.gr || new Float32Array(MAXP); S.gr[k] = T.g;
    }
  };
  FX.update = (dt) => {
    for (const S of [pts, addPts]) {
      if (!S) continue;
      for (let k = 0; k < MAXP; k++) {
        if (S.l[k] <= 0) continue;
        S.l[k] -= dt;
        if (S.l[k] <= 0) { S.p[k * 3 + 1] = -999; continue; }
        S.v[k * 3 + 1] += (S.gr ? S.gr[k] : -9) * dt;
        S.p[k * 3] += S.v[k * 3] * dt; S.p[k * 3 + 1] += S.v[k * 3 + 1] * dt; S.p[k * 3 + 2] += S.v[k * 3 + 2] * dt;
      }
      S.o.geometry.attributes.position.needsUpdate = true; S.o.geometry.attributes.color.needsUpdate = true;
    }
  };

  // ----- interaction markers -----
  const MK = (G.Markers = { pool: [] });
  MK.build = (scene) => {
    const geo = new THREE.OctahedronGeometry(0.16, 0), ring = new THREE.RingGeometry(0.42, 0.52, 24).rotateX(-Math.PI / 2);
    for (let i = 0; i < 12; i++) {
      const g = new THREE.Group();
      const d = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ color: 0x35e08a, transparent: true, opacity: 0.95, depthTest: false }));
      const r = new THREE.Mesh(ring, new THREE.MeshBasicMaterial({ color: 0x35e08a, transparent: true, opacity: 0.6, depthWrite: false }));
      d.renderOrder = 10; g.add(d, r); g.visible = false; scene.add(g); g.userData = { d, r };
      MK.pool.push(g);
    }
  };
  MK.show = (list) => {
    MK.pool.forEach((g, i) => {
      const t = list[i];
      if (!t) { g.visible = false; return; }
      g.visible = true; g.position.set(t.x, t.y, t.z);
      g.userData.d.position.y = 1.25 + Math.sin(G.time * 3 + i) * 0.1; g.userData.d.rotation.y = G.time * 2;
      const c = t.ok ? 0x35e08a : t.warn ? 0xff5a3c : 0xf2b01e;
      g.userData.d.material.color.setHex(c); g.userData.r.material.color.setHex(c);
      g.userData.r.scale.setScalar(t.r ? t.r / 0.5 * 0.6 : 1);
    });
  };
})();

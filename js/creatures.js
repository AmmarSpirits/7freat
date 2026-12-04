// HAFRIYAT — underground creatures with state-machine AI, and road flares
// States: dormant → emerge → idle ⇄ patrol → detect → chase → attack → (recover) ... → retreat → hide → emerge
(function () {
  const G = window.G, U = G.U;
  const C = (G.Creatures = { list: [], flares: [] });
  const lam = (c, e) => new THREE.MeshLambertMaterial({ color: c, emissive: e || 0 });
  function mk(geo, m, x, y, z, p) { const o = new THREE.Mesh(geo, m); o.position.set(x, y, z); o.castShadow = true; p.add(o); return o; }
  function piv(x, y, z, p) { const g = new THREE.Group(); g.position.set(x, y, z); p.add(g); return g; }
  let glowTex = null;
  function glow(color, size, parent, x, y, z) {
    if (!glowTex) glowTex = G.World.ctex(32, 32, (g) => { const gr = g.createRadialGradient(16, 16, 0, 16, 16, 16); gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.3, 'rgba(255,255,255,.5)'); gr.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = gr; g.fillRect(0, 0, 32, 32); });
    const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: glowTex, color, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true }));
    s.scale.set(size, size, 1); s.position.set(x, y, z); parent.add(s); return s;
  }

  // ---------- models ----------
  function hafarModel(boss) {
    const sc = boss ? 1.55 : 1;
    const root = new THREE.Group(), body = piv(0, 0, 0, root); body.scale.setScalar(sc);
    const skin = lam(boss ? 0x2a1c1a : 0x2e2822), pale = lam(0x6a5a4a), eyeC = boss ? 0xff2a10 : 0xfff0a0;
    const hips = piv(0, 0.95, 0, body);
    const torso = piv(0, 0, 0, hips); torso.rotation.x = 0.65;
    const t = mk(new THREE.SphereGeometry(0.5, 14, 10), skin, 0, 0.45, 0.05, torso); t.scale.set(0.95, 1.25, 0.8);
    mk(new THREE.SphereGeometry(0.42, 12, 8), pale, 0, 0.35, 0.22, torso).scale.set(0.8, 1.0, 0.5);
    for (let i = 0; i < 6; i++) mk(new THREE.ConeGeometry(0.05, 0.22, 5), lam(0x1a1512), 0, 0.15 + i * 0.16, -0.38 + Math.sin(i * 0.5) * 0.03, torso).rotation.x = -1.2;
    const neck = piv(0, 0.95, 0.12, torso);
    const head = piv(0, 0.08, 0.1, neck);
    const hd = mk(new THREE.SphereGeometry(0.26, 12, 8), skin, 0, 0, 0.1, head); hd.scale.set(0.9, 0.75, 1.3);
    const jaw = piv(0, -0.08, 0.02, head);
    mk(new THREE.BoxGeometry(0.3, 0.07, 0.42), lam(0x1b1411), 0, -0.04, 0.2, jaw);
    for (let i = 0; i < 7; i++) { const tt = mk(new THREE.ConeGeometry(0.018, 0.08, 4), lam(0xe8dcc0), -0.12 + i * 0.04, 0.02, 0.38 - Math.abs(i - 3) * 0.02, jaw); tt.rotation.x = Math.PI; }
    for (let i = 0; i < 7; i++) mk(new THREE.ConeGeometry(0.016, 0.07, 4), lam(0xe8dcc0), -0.12 + i * 0.04, -0.07, 0.36 - Math.abs(i - 3) * 0.02, head);
    const eyes = [];
    for (const x of [-0.09, 0.09]) { eyes.push(mk(new THREE.SphereGeometry(0.035, 8, 6), new THREE.MeshBasicMaterial({ color: eyeC }), x, 0.06, 0.38, head)); glow(eyeC, 0.35, head, x, 0.06, 0.41); }
    const arm = (s) => {
      const sh = piv(s * 0.42, 0.75, 0.15, torso);
      mk(new THREE.BoxGeometry(0.13, 0.75, 0.13), skin, 0, -0.36, 0, sh);
      const el = piv(0, -0.72, 0, sh);
      mk(new THREE.BoxGeometry(0.1, 0.8, 0.1), skin, 0, -0.38, 0, el);
      const hand = piv(0, -0.8, 0, el);
      for (let i = 0; i < 3; i++) { const cl = mk(new THREE.ConeGeometry(0.025, 0.28, 4), lam(0xcfc3a8), (i - 1) * 0.05, -0.12, 0.04, hand); cl.rotation.x = Math.PI + 0.4; }
      return { sh, el };
    };
    const leg = (s) => {
      const th = piv(s * 0.22, 0, 0, hips);
      mk(new THREE.BoxGeometry(0.17, 0.55, 0.17), skin, 0, -0.25, 0, th);
      const kn = piv(0, -0.5, 0, th);
      mk(new THREE.BoxGeometry(0.13, 0.5, 0.13), skin, 0, -0.22, 0, kn);
      mk(new THREE.BoxGeometry(0.16, 0.06, 0.3), lam(0x1a1512), 0, -0.47, 0.08, kn);
      return { th, kn };
    };
    return { root, parts: { body, hips, torso, neck, head, jaw, aL: arm(-1), aR: arm(1), lL: leg(-1), lR: leg(1), eyes }, sc };
  }
  function crawlerModel() {
    const root = new THREE.Group(), body = piv(0, 0.18, 0, root);
    const m = lam(0xb9a48e), d = lam(0x6a5444);
    mk(new THREE.SphereGeometry(0.16, 10, 6), m, 0, 0, 0.1, body).scale.set(1, 0.7, 1.4);
    mk(new THREE.SphereGeometry(0.13, 10, 6), d, 0, 0.01, -0.18, body).scale.set(1, 0.7, 1.5);
    mk(new THREE.ConeGeometry(0.04, 0.35, 5), d, 0, 0.02, -0.45, body).rotation.x = -Math.PI / 2;
    const eyes = [];
    for (const x of [-0.05, 0.05]) { eyes.push(mk(new THREE.SphereGeometry(0.02, 6, 4), new THREE.MeshBasicMaterial({ color: 0xff2020 }), x, 0.06, 0.3, body)); }
    glow(0xff2020, 0.22, body, 0, 0.06, 0.32);
    const legs = [];
    for (let i = 0; i < 6; i++) {
      const s = i % 2 ? 1 : -1, z = 0.15 - Math.floor(i / 2) * 0.15;
      const p = piv(s * 0.12, 0, z, body);
      const l = mk(new THREE.BoxGeometry(0.22, 0.02, 0.02), d, s * 0.11, -0.04, 0, p); l.rotation.z = s * -0.6;
      legs.push(p);
    }
    return { root, parts: { body, legs, eyes }, sc: 1 };
  }

  // ---------- spawn ----------
  C.spawn = (type, o) => {
    const boss = type === 'boss';
    const M = type === 'crawler' ? crawlerModel() : hafarModel(boss);
    G.World.scene.add(M.root);
    const c = {
      type: type === 'crawler' ? 'crawler' : 'hafar', boss, mesh: M.root, parts: M.parts, sc: M.sc,
      home: o.home, hide: o.hide || o.home, site: o.site, x: o.hide ? o.hide.x : o.home.x, z: o.hide ? o.hide.z : o.home.z, y: o.home.y || 0,
      yaw: 0, state: o.state || 'dormant', t: 0, hp: type === 'crawler' ? 2 : boss ? 40 : 18, fear: 0, aware: 0, atk: 0, retreats: 0,
      speed: type === 'crawler' ? 4.6 : boss ? 4.7 : 4.1, walk: type === 'crawler' ? 2.2 : 1.5, sndT: U.rand(1, 4), ph: Math.random() * 10,
      leash: type === 'crawler' ? 9 : 26, tunnel: o.tunnel || null, sealed: false, dead: false, gone: false, wake: false, hideT: 0, stun: 0,
    };
    c.mesh.visible = c.state !== 'dormant' && c.state !== 'hide';
    C.list.push(c);
    return c;
  };
  C.clear = () => { for (const c of C.list) G.World.scene.remove(c.mesh); C.list = []; };
  C.wakeAll = (filter) => { for (const c of C.list) if (!filter || filter(c)) c.wake = true; };

  function set(c, s) { c.state = s; c.t = 0; }
  function lightExposure(c) {
    const P = G.Player;
    let e = 0;
    if (!P.inVehicle && P.tool === 'flashlight' && P.lightOn && P.spot.intensity > 0.5) {
      const dx = c.x - P.x, dy = c.y + 1 - (P.y + 1.5), dz = c.z - P.z, d = Math.hypot(dx, dy, dz);
      if (d < 17) {
        const dir = G.Cam.dir, dot = (dx * dir.x + dy * dir.y + dz * dir.z) / (d || 1);
        if (dot > Math.cos(0.45)) e = U.clamp(1.2 - d / 17, 0.35, 1);
      }
    }
    for (const f of C.flares) { const d = Math.hypot(c.x - f.x, c.z - f.z); if (d < 9 && f.t > 0) e = Math.max(e, 2.2); }
    for (const s of G.World.sites) if (s.workLightOn && s.open && Math.hypot(c.x - s.x, c.z - s.z) < 4 && G.World.light.night > 0.4) e = Math.max(e, 0.15);
    return e;
  }
  function moveTo(c, tx, tz, spd, dt) {
    const dx = tx - c.x, dz = tz - c.z, d = Math.hypot(dx, dz);
    if (d < 0.05) return d;
    const st = Math.min(d, spd * dt);
    let nx = c.x + (dx / d) * st, nz = c.z + (dz / d) * st;
    const r = G.World.collide(nx, nz, c.type === 'crawler' ? 0.2 : 0.45 * c.sc, 0.5);
    c.x = r.x; c.z = r.z;
    c.yaw += U.angDiff(c.yaw, Math.atan2(dx, dz)) * Math.min(1, dt * 8);
    return d;
  }
  const pos = (c) => ({ x: c.x, y: c.y + 1, z: c.z });

  C.hit = (x, z, fx, fz, dmg) => {
    // melee from the player: hits the closest creature in a short cone in front
    let best = null, bd = 2.4;
    for (const c of C.list) {
      if (c.dead || !c.mesh.visible) continue;
      const dx = c.x - x, dz = c.z - z, d = Math.hypot(dx, dz);
      if (d < bd && (dx * fx + dz * fz) / (d || 1) > 0.3) { best = c; bd = d; }
    }
    if (!best) return false;
    const c = best;
    c.hp -= dmg; c.fear += c.type === 'crawler' ? 1 : c.boss ? 0.12 : 0.22; c.stun = 0.35;
    c.x += fx * (c.type === 'crawler' ? 1.2 : 0.4); c.z += fz * (c.type === 'crawler' ? 1.2 : 0.4);
    G.FX.burst('hit', c.x, c.y + 0.6 * c.sc, c.z, 14);
    G.Audio.play(c.type === 'crawler' ? 'skitter' : 'screech', pos(c), 0.8, { k: c.type === 'crawler' ? 2 : 0.8 });
    if (c.type === 'crawler' && c.hp <= 0) { c.dead = true; set(c, 'die'); if (G.Missions) G.Missions.event('kill', { c }); }
    if (c.state === 'patrol' || c.state === 'idle') set(c, 'chase');
    return true;
  };

  // ---------- update ----------
  C.update = (dt) => {
    const P = G.Player, T = G.Truck;
    const px = P.inVehicle ? T.x : P.x, pz = P.inVehicle ? T.z : P.z, py = P.inVehicle ? T.y : P.y;
    let danger = 0, flick = 0;
    const noise = (P.noise || 0) + (C.toolNoise || 0);
    for (const c of C.list) {
      if (c.gone) continue;
      c.t += dt; c.ph += dt; c.stun -= dt;
      const dx = px - c.x, dz = pz - c.z, dist = Math.hypot(dx, dz);
      const exp = c.mesh.visible ? lightExposure(c) : 0;
      if (exp > 0) c.fear += exp * dt * (c.type === 'crawler' ? 2.2 : c.boss ? 0.32 : 0.55); else c.fear = Math.max(0, c.fear - dt * 0.07);
      const canSee = !P.inVehicle && !P.dead;
      const detectR = (c.type === 'crawler' ? 6 : 8.5) + noise * 9 + (exp > 0 ? 4 : 0);
      const homeD = Math.hypot(c.x - c.home.x, c.z - c.home.z);
      let moving = 0;
      switch (c.state) {
        case 'dormant':
          c.mesh.visible = false;
          c.aware += noise * dt * (0.35 / (1 + dist / 7));
          if (c.wake || c.aware > 1) { set(c, 'emerge'); c.x = c.hide.x; c.z = c.hide.z; G.Audio.play(c.type === 'crawler' ? 'skitter' : 'screech', pos(c), 1, { k: c.boss ? 0.6 : 1 }); if (G.Missions) G.Missions.event('emerge', { c }); }
          break;
        case 'emerge': {
          c.mesh.visible = true;
          const k = Math.min(1, c.t / (c.type === 'crawler' ? 0.6 : 1.8));
          c.x = U.lerp(c.hide.x, c.home.x, k); c.z = U.lerp(c.hide.z, c.home.z, k);
          c.yaw = Math.atan2(c.home.x - c.hide.x, c.home.z - c.hide.z); moving = 0.5;
          if (k >= 1) set(c, dist < 12 && canSee ? 'detect' : 'idle');
          break;
        }
        case 'idle':
          if (canSee && dist < detectR) { set(c, 'detect'); break; }
          if (c.t > U.rand(1.5, 3.5)) { set(c, 'patrol'); const a = Math.random() * Math.PI * 2, r = U.rand(1.5, c.type === 'crawler' ? 4 : 7); c.tx = c.site.x + Math.cos(a) * r; c.tz = c.site.z + Math.sin(a) * r; }
          break;
        case 'patrol':
          if (canSee && dist < detectR) { set(c, 'detect'); break; }
          moving = 1;
          if (moveTo(c, c.tx, c.tz, c.walk, dt) < 0.4 || c.t > 8) set(c, 'idle');
          break;
        case 'detect':
          c.yaw += U.angDiff(c.yaw, Math.atan2(dx, dz)) * Math.min(1, dt * 6);
          if (c.t < dt * 1.5) G.Audio.play(c.type === 'crawler' ? 'skitter' : 'growl', pos(c), 1, { f: c.boss ? 42 : 62, dur: 1.3 });
          if (c.t > (c.type === 'crawler' ? 0.3 : 0.85)) set(c, 'chase');
          break;
        case 'chase':
          if (!canSee || dist > 24 || homeD > c.leash) { set(c, c.type === 'crawler' && homeD > c.leash ? 'retreat' : 'patrol'); c.tx = c.home.x; c.tz = c.home.z; break; }
          if (c.stun > 0) break;
          moving = 2;
          moveTo(c, px, pz, c.speed * (exp > 0 ? 0.55 : 1), dt);
          if (dist < (c.type === 'crawler' ? 0.9 : 1.6 * c.sc)) set(c, 'attack');
          break;
        case 'attack': {
          c.yaw += U.angDiff(c.yaw, Math.atan2(dx, dz)) * Math.min(1, dt * 10);
          const wind = c.type === 'crawler' ? 0.25 : 0.5;
          if (c.t >= wind && !c.atkDone) {
            c.atkDone = true;
            if (dist < (c.type === 'crawler' ? 1.3 : 2.3 * c.sc) && canSee && Math.abs(py - c.y) < 2.2) {
              P.hurt(c.type === 'crawler' ? 5 : c.boss ? 26 : 17, { x: c.x, z: c.z }, 'monster');
              if (c.type !== 'crawler') G.Audio.play('growl', pos(c), 0.9, { f: 80, dur: 0.6 });
            }
          }
          if (c.t > wind + (c.type === 'crawler' ? 0.5 : 0.8)) { c.atkDone = false; set(c, 'chase'); }
          break;
        }
        case 'retreat':
          moving = 2;
          if (moveTo(c, c.home.x, c.home.z, c.speed * 1.25, dt) < 0.6) {
            set(c, 'hide'); c.mesh.visible = false; c.retreats++; c.fear = 0;
            c.hideT = c.type === 'crawler' ? U.rand(10, 16) : c.boss ? U.rand(13, 17) : U.rand(18, 24);
            if (G.Missions) G.Missions.event('retreat', { c });
          }
          break;
        case 'hide':
          c.mesh.visible = false;
          if (c.sealed) { c.gone = true; break; }
          if (c.t > c.hideT) { set(c, 'emerge'); G.Audio.play(c.type === 'crawler' ? 'skitter' : 'screech', pos(c), 1, { k: c.boss ? 0.6 : 1.1 }); }
          break;
        case 'die':
          c.mesh.rotation.z = Math.min(Math.PI, c.t * 6);
          if (c.t > 1.2) { c.gone = true; c.mesh.visible = false; }
          break;
      }
      // fear → retreat (only while out and active)
      if (c.fear >= 1 && ['idle', 'patrol', 'detect', 'chase', 'attack'].includes(c.state)) {
        set(c, 'retreat'); G.Audio.play('screech', pos(c), 1, { k: c.boss ? 0.55 : c.type === 'crawler' ? 2.2 : 1.2 });
      }
      // ambient sounds
      c.sndT -= dt;
      if (c.sndT < 0 && c.mesh.visible) {
        c.sndT = U.rand(3, 7);
        if (c.type === 'crawler') G.Audio.play('skitter', pos(c), 0.6);
        else G.Audio.play(c.state === 'chase' ? 'growl' : 'breath', pos(c), 0.9, { f: c.boss ? 40 : 58, dur: 1.1 });
      }
      if (c.mesh.visible && c.type === 'hafar') { flick = Math.max(flick, U.clamp(1 - dist / 13, 0, 1)); }
      if (c.mesh.visible && ['chase', 'attack', 'detect'].includes(c.state)) danger = Math.max(danger, U.clamp(1 - dist / 20, 0, 1) * (c.type === 'crawler' ? 0.5 : 1));
      // ground follow (climbs pit walls)
      const gy = G.World.groundHeight(c.x, c.z);
      c.y = U.damp(c.y, gy, c.state === 'emerge' ? 20 : 7, dt);
      animate(c, dt, moving);
      c.mesh.position.set(c.x, c.y, c.z); c.mesh.rotation.y = c.yaw;
    }
    C.danger = danger; P.flicker = flick;
    C.list = C.list.filter((c) => { if (c.gone && c.state !== 'hide') { G.World.scene.remove(c.mesh); return false; } return true; });
    updateFlares(dt);
  };

  function animate(c, dt, moving) {
    const p = c.parts, k = Math.min(1, dt * 10);
    if (c.type === 'crawler') {
      p.legs.forEach((l, i) => { l.rotation.y = Math.sin(c.ph * (moving ? 22 : 3) + i * 1.7) * (moving ? 0.6 : 0.1); });
      p.body.position.y = 0.18 + Math.abs(Math.sin(c.ph * 22)) * 0.02 * moving;
      return;
    }
    const sp = moving === 2 ? 9 : 5, s = Math.sin(c.ph * sp), a = moving ? (moving === 2 ? 0.8 : 0.45) : 0;
    const L = (o, v) => { o.rotation.x += (v - o.rotation.x) * k; };
    L(p.lL.th, -0.5 + s * a); L(p.lR.th, -0.5 - s * a); L(p.lL.kn, 0.9 + Math.max(0, s) * a); L(p.lR.kn, 0.9 + Math.max(0, -s) * a);
    let armA = -0.3 - s * a * 0.6, armB = -0.3 + s * a * 0.6, el = -0.5, jaw = 0.08 + Math.sin(c.ph * 1.3) * 0.04, tor = 0.65;
    if (c.state === 'chase') { armA = -1.1 + s * 0.5; armB = -1.1 - s * 0.5; tor = 0.9; jaw = 0.25; }
    if (c.state === 'attack') { const w = c.t < 0.5 ? -2.6 * (c.t / 0.5) : -2.6 + (c.t - 0.5) * 9; armA = armB = Math.min(-0.2, w); jaw = 0.55; tor = c.t < 0.5 ? 0.4 : 1.1; }
    if (c.state === 'detect' || c.state === 'emerge') { jaw = 0.5; tor = 0.3; armA = armB = -0.9; }
    if (c.state === 'retreat') { tor = 1.1; armA = armB = 0.4; }
    L(p.aL.sh, armA); L(p.aR.sh, armB); L(p.aL.el, el); L(p.aR.el, el); L(p.jaw, jaw); L(p.torso, tor);
    // unsettling head twitches
    if (Math.random() < dt * 1.5) c.twitch = U.rand(-0.6, 0.6);
    c.twitch = (c.twitch || 0) * Math.exp(-dt * 3);
    p.head.rotation.z = c.twitch; p.head.rotation.y = Math.sin(c.ph * 0.7) * 0.3;
    p.hips.position.y = 0.95 + Math.sin(c.ph * sp * 2) * 0.03 * (moving ? 1 : 0.3);
    p.torso.scale.setScalar(1 + Math.sin(c.ph * 2.2) * 0.02);
  }

  // ---------- flares ----------
  C.buildFlares = (scene) => {
    C.flareLights = [0, 1].map(() => { const l = new THREE.PointLight(0xff3020, 0, 16, 1.6); scene.add(l); return l; });
  };
  C.throwFlare = () => {
    const P = G.Player, d = G.Cam.dir;
    const m = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, 0.3, 6), new THREE.MeshBasicMaterial({ color: 0xff4020 }));
    G.World.scene.add(m);
    const f = { m, x: P.x + d.x * 0.6, y: P.y + 1.5, z: P.z + d.z * 0.6, vx: d.x * 9, vy: 3 + d.y * 6, vz: d.z * 9, t: 25 };
    C.flares.push(f);
    if (C.flares.length > 2) { const o = C.flares.shift(); G.World.scene.remove(o.m); }
    G.Audio.play('flare', { x: f.x, y: f.y, z: f.z }, 0.8);
  };
  function updateFlares(dt) {
    C.flares.forEach((f, i) => {
      f.t -= dt;
      const gy = G.World.groundHeight(f.x, f.z) + 0.03;
      if (f.y > gy) { f.vy -= 14 * dt; f.x += f.vx * dt; f.y += f.vy * dt; f.z += f.vz * dt; const r = G.World.collide(f.x, f.z, 0.1, f.y); if (r.hit) { f.vx *= -0.3; f.vz *= -0.3; f.x = r.x; f.z = r.z; } }
      if (f.y <= gy) { f.y = gy; f.vx = f.vz = f.vy = 0; }
      f.m.position.set(f.x, f.y + 0.05, f.z); f.m.rotation.z = f.vy ? f.t * 8 : Math.PI / 2;
      if (f.t > 0 && Math.random() < 0.6) G.FX.burst('flare', f.x, f.y + 0.1, f.z, 1);
      const L = C.flareLights[i];
      if (L) { L.position.set(f.x, f.y + 0.4, f.z); L.intensity = f.t > 0 ? 2.2 + Math.random() * 0.8 : 0; }
    });
    for (let i = C.flares.length; i < 2; i++) if (C.flareLights) C.flareLights[i].intensity = 0;
    C.flares = C.flares.filter((f) => { if (f.t < -2) { G.World.scene.remove(f.m); return false; } return true; });
  }
})();

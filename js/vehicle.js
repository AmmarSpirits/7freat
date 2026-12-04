// HAFRIYAT — municipal maintenance pickup (Unit 07): model, driving physics, cargo
(function () {
  const G = window.G, U = G.U;
  const T = (G.Truck = { x: -126, z: -133, y: 0.15, yaw: Math.PI, v: 0, vl: 0, steer: 0, occupied: false, beacon: true, lights: false, rpm: 0, pitch: 0, roll: 0, crashCd: 0 });
  const lam = (c, e) => new THREE.MeshLambertMaterial({ color: c, emissive: e || 0 });
  function bx(w, h, d, mt, x, y, z, p) { const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mt); o.position.set(x, y, z); o.castShadow = true; o.receiveShadow = true; (p || T.body).add(o); return o; }

  T.build = (scene) => {
    const root = (T.root = new THREE.Group()); scene.add(root);
    const body = (T.body = new THREE.Group()); root.add(body);
    const white = new THREE.MeshPhongMaterial({ color: 0xf6f6f2, shininess: 60, specular: 0x333333 });
    const glass = new THREE.MeshPhongMaterial({ color: 0x18222b, shininess: 90, specular: 0x888888 });
    const dark = lam(0x2a2c2f), green = lam(0x0f7a4a);
    const livery = G.World.ctex(512, 128, (g, w, h) => {
      g.fillStyle = '#f6f6f2'; g.fillRect(0, 0, w, h);
      g.fillStyle = '#0f7a4a'; g.fillRect(0, 78, w, 22); g.fillStyle = '#f2b01e'; g.fillRect(0, 100, w, 6);
      g.fillStyle = '#0f7a4a'; g.font = 'bold 34px sans-serif'; g.textAlign = 'center'; g.fillText('أمانة مدينة الرمال', w / 2, 38);
      g.font = 'bold 18px sans-serif'; g.fillStyle = '#2a2c2f'; g.fillText('AL-RIMAL MUNICIPALITY · ROAD MAINTENANCE · UNIT 07', w / 2, 66);
      g.fillStyle = '#fff'; g.font = 'bold 15px sans-serif'; g.fillText('BALADY 940', w / 2, 95);
    });
    const liv = new THREE.MeshLambertMaterial({ map: livery });
    const livR = new THREE.MeshLambertMaterial({ map: livery.clone() }); livR.map.needsUpdate = true; livR.map.wrapS = THREE.RepeatWrapping; livR.map.repeat.x = -1;
    // chassis & cab
    bx(2.0, 0.35, 5.3, dark, 0, 0.55, 0);
    bx(2.1, 0.95, 2.1, white, 0, 1.2, 0.95);
    bx(2.08, 0.5, 1.35, white, 0, 0.98, 2.35);
    bx(2.12, 0.22, 0.35, dark, 0, 0.75, 3.0); // bumper
    const ws = bx(1.9, 0.62, 0.08, glass, 0, 1.55, 1.98); ws.rotation.x = -0.35;
    bx(2.12, 0.5, 1.4, glass, 0, 1.45, 0.85);
    bx(2.14, 0.08, 2.1, white, 0, 1.72, 0.95);
    // livery panels on doors
    const pl = new THREE.Mesh(new THREE.PlaneGeometry(2.0, 0.5), liv); pl.position.set(1.065, 0.98, 0.9); pl.rotation.y = Math.PI / 2; body.add(pl);
    const pr = new THREE.Mesh(new THREE.PlaneGeometry(2.0, 0.5), liv); pr.position.set(-1.065, 0.98, 0.9); pr.rotation.y = -Math.PI / 2; body.add(pr);
    // bed
    bx(2.1, 0.1, 2.8, dark, 0, 0.8, -1.5);
    const bl = new THREE.Mesh(new THREE.PlaneGeometry(2.8, 0.5), liv); bl.position.set(1.07, 1.05, -1.5); bl.rotation.y = Math.PI / 2; body.add(bl);
    const br = new THREE.Mesh(new THREE.PlaneGeometry(2.8, 0.5), liv); br.position.set(-1.07, 1.05, -1.5); br.rotation.y = -Math.PI / 2; body.add(br);
    bx(0.08, 0.55, 2.8, white, 1.03, 1.05, -1.5); bx(0.08, 0.55, 2.8, white, -1.03, 1.05, -1.5);
    T.tailgate = bx(2.1, 0.55, 0.08, white, 0, 1.05, -2.9);
    bx(2.1, 0.08, 0.1, green, 0, 1.34, -2.9);
    // headache rack + light bar
    bx(2.0, 0.08, 0.08, dark, 0, 1.95, -0.1); bx(0.08, 0.9, 0.08, dark, 0.95, 1.5, -0.1); bx(0.08, 0.9, 0.08, dark, -0.95, 1.5, -0.1);
    T.beaconMats = [];
    for (let i = 0; i < 4; i++) { const m = new THREE.MeshBasicMaterial({ color: 0x663300 }); T.beaconMats.push(m); bx(0.38, 0.14, 0.24, m, -0.66 + i * 0.44, 1.83, 0.6); }
    bx(1.9, 0.05, 0.3, dark, 0, 1.76, 0.6);
    // lights
    T.headMat = new THREE.MeshBasicMaterial({ color: 0xbcbcb0 }); T.tailMat = new THREE.MeshBasicMaterial({ color: 0x661010 });
    bx(0.4, 0.18, 0.05, T.headMat, 0.72, 1.08, 3.03); bx(0.4, 0.18, 0.05, T.headMat, -0.72, 1.08, 3.03);
    bx(0.18, 0.3, 0.05, T.tailMat, 0.92, 1.0, -2.95); bx(0.18, 0.3, 0.05, T.tailMat, -0.92, 1.0, -2.95);
    T.heads = [0.7, -0.7].map((x) => {
      const s = new THREE.SpotLight(0xfff4dc, 0, 60, 0.5, 0.5, 1.2); s.position.set(x, 1.1, 3.1); body.add(s);
      const tg = new THREE.Object3D(); tg.position.set(x * 1.6, 0, 18); body.add(tg); s.target = tg; return s;
    });
    // plate
    const plate = G.World.ctex(128, 32, (g, w, h) => { g.fillStyle = '#fff'; g.fillRect(0, 0, w, h); g.strokeStyle = '#000'; g.strokeRect(1, 1, w - 2, h - 2); g.fillStyle = '#000'; g.font = 'bold 18px sans-serif'; g.textAlign = 'center'; g.fillText('ح ف ر  ٧٠٠٧', w / 2, 22); });
    const pm = new THREE.Mesh(new THREE.PlaneGeometry(0.5, 0.13), new THREE.MeshBasicMaterial({ map: plate })); pm.position.set(0, 0.75, -2.96); pm.rotation.y = Math.PI; body.add(pm);
    // wheels
    T.wheels = [];
    const tire = new THREE.CylinderGeometry(0.42, 0.42, 0.32, 14).rotateZ(Math.PI / 2), hub = new THREE.CylinderGeometry(0.22, 0.22, 0.34, 8).rotateZ(Math.PI / 2);
    for (const [x, z, f] of [[0.98, 1.95, 1], [-0.98, 1.95, 1], [0.98, -1.75, 0], [-0.98, -1.75, 0]]) {
      const steerG = new THREE.Group(); steerG.position.set(x, 0.42, z); root.add(steerG);
      const spin = new THREE.Group(); steerG.add(spin);
      const t = new THREE.Mesh(tire, lam(0x161616)); t.castShadow = true; spin.add(t);
      spin.add(new THREE.Mesh(hub, lam(0xb8bcc0)));
      T.wheels.push({ steerG, spin, front: f });
    }
    // cargo container (rebuilt from stock)
    T.cargo = new THREE.Group(); body.add(T.cargo);
    T.refreshCargo();
    T.place();
  };

  T.refreshCargo = () => {
    const c = T.cargo; while (c.children.length) c.remove(c.children[0]);
    const st = G.S.stock;
    const add = (o, x, y, z, ry) => { o.position.set(x, y, z); if (ry) o.rotation.y = ry; c.add(o); };
    // tool rack (always): shovel & pickaxe against the cab
    const sh = G.Items.model('shovel'); sh.rotation.set(0.25, 0, 0); add(sh, 0.6, 2.0, -0.35);
    const pk = G.Items.model('pickaxe'); pk.rotation.set(0.25, 0, 0); add(pk, -0.55, 1.9, -0.35);
    if (G.S.owned.jackhammer) { const j = G.Items.model('jackhammer'); add(j, 0, 1.6, -0.4); }
    // cone stack
    for (let i = 0; i < 3; i++) add(G.Items.cone(), 0.65, 0.85 + i * 0.12, -2.55);
    const stack = (n, color, x0, z0, maxN) => {
      n = Math.min(n, maxN);
      for (let i = 0; i < n; i++) { const col = i % 2, row = Math.floor(i / 2) % 2, lay = Math.floor(i / 4); add(G.Items.bag(color), x0 + col * 0.0 + (lay % 2) * 0.03, 0.86 + lay * 0.23, z0 - row * 0.42 - col * 0.0, col * 0.08); }
    };
    stack(st.gravel, 0x9a968e, -0.55, -0.7, 8);
    stack(st.concrete, 0xdedbd2, -0.55, -1.75, 6);
    stack(st.asphalt, 0x2b2c30, 0.1, -0.7, 6);
    for (let i = 0; i < Math.min(st.pipe, 4); i++) { const p = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.12, 2.4, 10).rotateX(Math.PI / 2), lam(0x2a6fb5)); add(p, 0.75 - (i % 2) * 0.26, 0.98 + Math.floor(i / 2) * 0.24, -1.6); }
    for (let i = 0; i < Math.min(st.timber, 4); i++) { const p = new THREE.Mesh(new THREE.BoxGeometry(0.16, 0.1, 2.5), lam(0xa87a4a)); add(p, 0.2 + i * 0.18, 1.35, -1.55); }
    for (let i = 0; i < Math.min(st.cable, 3); i++) { const p = new THREE.Mesh(new THREE.BoxGeometry(0.3, 0.2, 0.3), lam(0xe05a1a)); add(p, 0.1 + i * 0.32, 0.92, -2.5); }
    c.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  };

  T.world = (lx, lz) => { const c = Math.cos(T.yaw), s = Math.sin(T.yaw); return { x: T.x + lx * c + lz * s, z: T.z - lx * s + lz * c }; };
  T.local = (x, z) => { const c = Math.cos(T.yaw), s = Math.sin(T.yaw), dx = x - T.x, dz = z - T.z; return { x: dx * c - dz * s, z: dx * s + dz * c }; };
  T.doorPos = () => T.world(1.55, 0.9);
  T.rearPos = () => T.world(0, -3.4);
  T.speedKmh = () => Math.abs(T.v) * 3.6;

  T.place = () => {
    T.root.position.set(T.x, T.y, T.z);
    T.root.rotation.set(0, T.yaw, 0);
    T.body.rotation.set(T.pitch, 0, T.roll);
  };

  T.exitSpot = () => {
    const cand = [[1.9, 0.9], [-1.9, 0.9], [0, -3.8], [0, 4.2]];
    for (const [lx, lz] of cand) {
      const p = T.world(lx, lz), r = G.World.collide(p.x, p.z, 0.4, 0.5);
      if (!r.hit && !G.World.siteAt(p.x, p.z, 0.3)) return p;
    }
    return T.world(1.9, 0.9);
  };

  T.update = (dt, controls) => {
    T.crashCd -= dt;
    const S = G.S, eng = 1 + 0.12 * S.upg.engine;
    let thr = 0, brk = 0, st = 0, hb = false;
    if (T.occupied && controls) {
      thr = G.keys.KeyW || G.keys.ArrowUp ? 1 : 0; brk = G.keys.KeyS || G.keys.ArrowDown ? 1 : 0;
      st = (G.keys.KeyA || G.keys.ArrowLeft ? 1 : 0) - (G.keys.KeyD || G.keys.ArrowRight ? 1 : 0);
      hb = !!G.keys.Space;
      if (G.pressed.KeyL) { T.lights = !T.lights; G.Audio.play('click', null, 0.4); }
      if (G.pressed.KeyB) { T.beacon = !T.beacon; G.Audio.play('click', null, 0.4); }
      if (G.pressed.KeyH) G.Audio.play('horn', { x: T.x, y: 1, z: T.z }, 0.9);
    }
    const maxF = 21 * eng, maxR = 6, acc = 7.5 * eng;
    if (thr) { if (T.v < -0.3) T.v += 16 * dt; else T.v += acc * (1 - Math.max(0, T.v) / maxF) * dt; }
    if (brk) { if (T.v > 0.3) T.v -= 16 * dt; else T.v -= 5 * (1 + T.v / maxR) * dt; }
    if (!thr && !brk) T.v *= Math.exp(-0.35 * dt);
    if (hb) T.v *= Math.exp(-1.8 * dt);
    if (!T.occupied) T.v *= Math.exp(-3 * dt);
    if (Math.abs(T.v) < 0.05 && !thr && !brk) T.v = 0;
    const maxSteer = 0.6 / (1 + Math.abs(T.v) * 0.07);
    T.steer = U.damp(T.steer, st * maxSteer, 6, dt);
    let yawRate = (T.v / 3.7) * Math.tan(T.steer);
    if (hb) { yawRate *= 1.5; T.vl += T.v * yawRate * 0.25 * dt; }
    T.vl *= Math.exp(-(hb ? 1.5 : 9) * dt);
    T.yaw += yawRate * dt;
    const s = Math.sin(T.yaw), c = Math.cos(T.yaw);
    let nx = T.x + (s * T.v + c * T.vl) * dt, nz = T.z + (c * T.v - s * T.vl) * dt;
    // collisions: three circles along the truck's length
    let hit = false, tag = null;
    for (const lz of [1.75, 0, -1.75]) {
      const px = nx + s * lz, pz = nz + c * lz;
      const r = G.World.collide(px, pz, 1.12, 0.6);
      if (r.hit) { nx += r.x - px; nz += r.z - pz; hit = true; tag = r.tag; }
    }
    T.x = nx; T.z = nz;
    if (hit) {
      const imp = Math.abs(T.v);
      if (imp > 3.5 && T.crashCd < 0) {
        T.crashCd = 0.8; G.Audio.play('crash', { x: T.x, y: 1, z: T.z }, Math.min(1, imp / 12)); G.Game.shake(Math.min(0.8, imp / 15));
        const limit = S.upg.bumper ? 11 : 5.5;
        if (imp > limit && G.Missions) G.Missions.event('crash', { speed: imp, tag });
      }
      T.v *= imp > 3.5 ? -0.25 : 0.6;
    }
    // ground & tilt
    const gy = G.World.groundHeight(T.x, T.z);
    const f = T.world(0, 1.9), b = T.world(0, -1.9), l = T.world(0.9, 0), r = T.world(-0.9, 0);
    const gf = G.World.groundHeight(f.x, f.z), gb = G.World.groundHeight(b.x, b.z);
    const gl = G.World.groundHeight(l.x, l.z), gr = G.World.groundHeight(r.x, r.z);
    T.y = U.damp(T.y, Math.max(gy, (gf + gb) / 2), 10, dt);
    T.pitch = U.damp(T.pitch, -Math.atan2(gf - gb, 3.8) - (thr ? 0.012 : 0) + (brk && T.v > 1 ? 0.02 : 0), 8, dt);
    T.roll = U.damp(T.roll, Math.atan2(gl - gr, 1.8) + yawRate * T.v * 0.004, 8, dt);
    // fell into an open excavation?
    const site = G.World.siteAt(T.x, T.z, -0.6);
    if (site && site.surface - site.floorY > 1 && !T.towing) { T.towing = true; G.Game.truckInPit(site); }
    T.place();
    // wheels
    for (const w of T.wheels) { w.spin.rotation.x += (T.v * dt) / 0.42; if (w.front) w.steerG.rotation.y = T.steer; }
    // lights & beacon
    const night = G.World.light.night;
    const on = T.lights || night > 0.4;
    const I = on ? (S.upg.lights ? 3.2 : 2.1) : 0;
    T.heads.forEach((h) => { h.intensity = I; h.distance = S.upg.lights ? 90 : 60; });
    T.headMat.color.setHex(on ? 0xfffbe8 : 0xbcbcb0);
    T.tailMat.color.setHex(brk && T.v > 0.2 ? 0xff2020 : on ? 0xaa1515 : 0x661010);
    const bk = T.beacon && (T.occupied || T.parkedAtSite);
    T.beaconMats.forEach((m, i) => { const ph = (G.time * 6 + (i % 2) * 0.5) % 1; m.color.setHex(bk ? (ph < 0.5 ? 0xffa21a : 0x553300) : 0x553300); });
    // engine
    const spd = Math.abs(T.v), gear = Math.min(4, Math.floor(spd / 6));
    const tr = T.occupied ? 0.15 + ((spd - gear * 6) / 6) * 0.75 + (thr ? 0.1 : 0) : 0;
    T.rpm = U.damp(T.rpm, tr, 6, dt);
    G.Audio.engine(T.occupied, T.rpm, thr, spd);
  };
})();

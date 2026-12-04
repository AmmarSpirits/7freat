// HAFRIYAT — bootstrap, main loop, camera, input mapping, contextual interactions, game events
(function () {
  const G = window.G, U = G.U;
  const Game = (G.Game = { started: false, shakeV: 0 });
  const Cam = (G.Cam = { yaw: Math.PI * 0.75, pitch: 0.32, dist: 4.4, dir: new THREE.Vector3(0, 0, -1), lastMouse: 0 });
  let renderer, scene, camera, beam, dreadS = 0;
  G.time = 0; G.realTime = 0;

  function init() {
    const canvas = document.getElementById('game');
    try {
      renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
    } catch (e) { document.getElementById('loadMsg').textContent = G.t('WebGL is not available in this browser — HAFRIYAT needs a GPU-accelerated browser.'); return; }
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.75));
    renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    renderer.outputEncoding = THREE.sRGBEncoding;
    renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;
    scene = new THREE.Scene();
    camera = new THREE.PerspectiveCamera(62, 1, 0.1, 2000); Cam.cam = camera;
    resize(); addEventListener('resize', resize);
    const saved = G.loadSave(); if (saved) G.S = saved;
    G.World.build(scene);
    G.Player.build(scene);
    G.Truck.build(scene);
    G.FX.build(scene);
    G.Markers.build(scene);
    G.Creatures.buildFlares(scene);
    Game.workLight = new THREE.SpotLight(0xfff2d8, 0, 26, 0.75, 0.5, 1.2); scene.add(Game.workLight, Game.workLight.target);
    beam = new THREE.Mesh(new THREE.CylinderGeometry(1.2, 1.2, 120, 16, 1, true), new THREE.MeshBasicMaterial({ color: 0x2fbf7a, transparent: true, opacity: 0.18, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
    beam.visible = false; scene.add(beam);
    G.UI.init();
    Game.parkAtDepot();
    if (G.S.belt.length) G.Player.setTool(null);
    titleScreen(!!saved);
    canvas.addEventListener('click', () => { if (Game.started && !G.uiOpen && !G.mouse.locked) G.lock(); });
    document.addEventListener('pointerlockchange', () => { if (!document.pointerLockElement && Game.started && !G.uiOpen && Game.wantLock) { Game.wantLock = false; G.UI.open('pause'); } if (document.pointerLockElement) Game.wantLock = true; });
    try { const v = localStorage.getItem('hafriyat_vol'); if (v != null) Game.vol = +v; } catch (e) {}
    last = performance.now();
    requestAnimationFrame(loop);
  }
  function resize() {
    const w = innerWidth, h = innerHeight;
    renderer.setSize(w, h, false); camera.aspect = w / h; camera.updateProjectionMatrix();
  }

  let titleSave = false;
  Game.titleText = () => {
    if (Game.started || !document.getElementById('titleBtns')) return;
    titleScreen(titleSave);
  };
  function titleScreen(hasSave) {
    titleSave = hasSave;
    const b = document.getElementById('titleBtns'), t = G.t;
    document.getElementById('loadMsg').textContent = t('Best with headphones. Progress saves in this browser.');
    b.innerHTML = (hasSave ? `<button id="bCont">${U.esc(t('Continue career · Level {n} · {m}', { n: G.S.level, m: U.money(G.S.money) }))}</button><button class="ghost" id="bNew">${U.esc(t('Start a new career'))}</button>` : `<button id="bNew">${U.esc(t('Start your first shift'))}</button>`);
    const start = (fresh) => {
      if (fresh && hasSave) { try { localStorage.removeItem('hafriyat_v1'); } catch (e) {} G.S = G.defaultState(); }
      document.getElementById('title').hidden = true;
      document.getElementById('hud').hidden = false;
      G.Audio.init(); if (Game.vol != null) G.Audio.setMaster(Game.vol);
      Game.started = true; G.lock();
      G.Truck.refreshCargo(); G.UI.refresh();
      G.UI.radio('Dispatch', 'Evening, Unit 07. Welcome to Al-Rimal Municipality, Engineer. Your truck is in the depot bay — citizens never sleep, so check your tablet (Tab).');
      G.UI.radio('Dispatch', 'Tools ride on your belt (1–6). Materials stay in the truck: walk to the tailgate and press E to load up.');
      setTimeout(() => G.Missions.makeReport(G.S.done === 0 ? 'collapse' : null), 3500);
      setTimeout(() => { if (G.Missions.pending.length < 2) G.Missions.makeReport(); }, 30000);
    };
    const c = document.getElementById('bCont'), n = document.getElementById('bNew');
    if (c) c.onclick = () => start(false);
    n.onclick = () => start(true);
  }

  // ---------------- game events ----------------
  Game.shake = (v) => { Game.shakeV = Math.min(1.2, Game.shakeV + v); };
  Game.parkAtDepot = () => {
    const T = G.Truck, P = G.Player, d = G.World.depot;
    T.x = d.x; T.z = d.z; T.yaw = Math.PI / 2; T.v = 0; T.vl = 0; T.y = 0.15; T.towing = false;
    if (T.root) T.place();
    if (!P.inVehicle) { P.x = d.x - 1; P.z = d.z + 3.2; P.y = 0.15; P.yaw = Math.PI; }
  };
  Game.beacon = (t) => {
    if (!t) { beam.visible = false; return; }
    const P = G.Player, me = P.inVehicle ? G.Truck : P;
    const d = Math.hypot(t.x - me.x, t.z - me.z);
    beam.visible = d > 18; beam.position.set(t.x, 60, t.z);
    beam.material.opacity = U.clamp((d - 18) / 60, 0, 1) * 0.22;
  };
  Game.truckInPit = (site) => {
    G.Audio.play('crash', { x: site.x, y: 0, z: site.z }, 1); Game.shake(1);
    G.UI.setFade(1);
    G.Missions.event('truckpit', {});
    setTimeout(() => {
      const T = G.Truck;
      const off = site.kind === 'road' ? (site.horiz ? { x: site.x + 9, z: site.z - 7 } : { x: site.x + 7, z: site.z + 9 }) : { x: site.x, z: site.z + site.hz + 6 };
      T.x = off.x; T.z = off.z; T.v = 0; T.vl = 0; T.y = G.World.groundHeight(T.x, T.z); T.towing = false; T.place();
      G.S.money = Math.max(0, G.S.money - 250);
      G.UI.setFade(0);
      G.UI.radio('Dispatch', U.pick(['Unit 07... did you just park IN the excavation? Tow truck fee is coming out of your pay. SAR 250.', 'The tow driver says this is a first. It is not a compliment. SAR 250 deducted.']));
      G.UI.refresh();
    }, 900);
  };
  Game.knockout = (kind) => {
    G.Audio.play('hurt'); G.UI.setFade(1);
    const msg = kind === 'monster' ? 'Something dragged you across the excavation floor. The crew found you on the sidewalk at dawn prayers, clutching your flashlight. The work order was returned to the queue. Medical leave: SAR 300.'
      : kind === 'shock' ? 'The cable won. You woke up in the ambulance with very interesting hair. The work order was returned to the queue. Medical cost: SAR 300.'
      : 'You blacked out on the job. A colleague drove you back to the depot. The work order was returned to the queue. Medical cost: SAR 300.';
    setTimeout(() => {
      if (G.Missions.active) G.Missions.abandon();
      G.S.money = Math.max(0, G.S.money - 300);
      const P = G.Player; P.inVehicle = false; G.Truck.occupied = false; P.climbing = null;
      Game.parkAtDepot(); P.hp = 60; P.st = 100; P.dead = false;
      G.UI.setFade(0); G.UI.open('ko', msg); G.save();
    }, 1200);
  };
  Game.afterKO = () => {};

  // ---------------- input mapping ----------------
  function handleKeys() {
    const P = G.Player, S = G.S, pr = G.pressed;
    if (pr.Tab) { if (G.UI.panel === 'dispatch') closePanel(); else G.UI.open('dispatch'); return; }
    if (pr.KeyM) { if (G.UI.panel === 'map') closePanel(); else G.UI.open('map'); return; }
    if (pr.Escape || pr.KeyP) { if (G.uiOpen) closePanel(); else G.UI.open('pause'); return; }
    if (G.uiOpen) return;
    if (!P.inVehicle && !P.climbing) {
      for (let i = 0; i < 6; i++) if (pr['Digit' + (i + 1)] && S.belt[i] && i < G.Items.beltCap()) { P.setTool(P.tool === S.belt[i] ? null : S.belt[i]); G.UI.refresh(); }
      if (pr.KeyQ) { P.setTool(null); G.UI.refresh(); }
      if (pr.KeyF) {
        if (P.tool === 'flashlight') { P.lightOn = !P.lightOn; G.Audio.play('click', null, 0.5); }
        else if (S.belt.includes('flashlight')) { P.setTool('flashlight'); G.UI.refresh(); }
        else G.UI.toast('Your flashlight is in the truck.', 'warn');
      }
      if (pr.KeyG) { if (S.carry.flare > 0) { S.carry.flare--; G.Creatures.throwFlare(); G.UI.refresh(); } else G.UI.toast('No flares carried — take some from the truck.', 'warn'); }
      if (pr.KeyH) { if (S.carry.medkit > 0 && P.hp < 100) { S.carry.medkit--; P.hp = Math.min(100, P.hp + 50); G.Audio.play('ok', null, 0.4); G.UI.toast('First aid applied (+50).', 'ok'); G.UI.refresh(); } else if (P.hp < 100) G.UI.toast('No first-aid kit carried.', 'warn'); }
    }
  }
  function closePanel() { G.UI.close(); G.lock(); }

  // contextual "E" interactions
  function contextInteract() {
    const P = G.Player, T = G.Truck, E = G.pressed.KeyE;
    if (P.climbing || P.dead) return;
    if (P.inVehicle) {
      if (E) {
        if (Math.abs(T.v) > 2.5) { G.UI.toast('Stop the truck before getting out.', 'warn'); return; }
        const p = T.exitSpot(); P.x = p.x; P.z = p.z; P.y = G.World.groundHeight(p.x, p.z); P.yaw = T.yaw + Math.PI / 2;
        P.inVehicle = false; T.occupied = false; G.Audio.play('door', { x: T.x, y: 1, z: T.z }, 0.8);
        G.Audio.engine(false, 0, 0, 0); Cam.yaw = T.yaw + Math.PI;
      }
      return;
    }
    const opts = [];
    const door = T.doorPos(), rear = T.rearPos();
    const dd = Math.hypot(P.x - door.x, P.z - door.z), dr = Math.hypot(P.x - rear.x, P.z - rear.z);
    if (dd < 1.9) opts.push({ d: dd, label: 'Get in the truck', act: () => { P.inVehicle = true; T.occupied = true; P.using = false; G.Audio.play('door', { x: T.x, y: 1, z: T.z }, 0.8); Cam.yaw = T.yaw + Math.PI; } });
    if (dr < 2.0) opts.push({ d: dr, label: 'Truck storage — tools & materials', act: () => G.UI.open('truck') });
    const dp = G.World.depot, ddp = Math.hypot(P.x - dp.x, P.z - dp.z);
    if (ddp < 9) opts.push({ d: ddp + 1.5, label: 'Depot services — buy, upgrade, rest', act: () => { G.UI.dtab = 'mats'; G.UI.open('depot'); } });
    for (const s of G.World.sites) {
      if (!s.open || !s.ladder || s.surface - s.floorY < 0.9) continue;
      const L = s.ladder;
      if (P.inPit()) {
        const d = Math.hypot(P.x - L.bottom.x, P.z - L.bottom.z);
        if (d < 1.4 && P.pitSite() === s) opts.push({ d, label: 'Climb out (ladder)', act: () => climb(s, false) });
      } else {
        const d = Math.hypot(P.x - L.top.x, P.z - L.top.z);
        if (d < 1.6) opts.push({ d, label: 'Climb down into the excavation', act: () => climb(s, true) });
      }
      if (s.readables) for (const r of s.readables) { const d = Math.hypot(P.x - r.x, P.z - r.z); if (d < 1.6 && Math.abs(P.y - r.y) < 2.2) opts.push({ d, label: 'Read the note', act: () => G.UI.toast(r.text, 'warn', 8) }); }
    }
    if (!opts.length) return;
    opts.sort((a, b) => a.d - b.d);
    const o = opts[0];
    const mp = G.UI._p;
    const handTask = G.Missions.curHand && G.Missions.curHand();
    if (mp && !mp.ctx) { if (!handTask) mp.sub = (mp.sub ? G.t(mp.sub) + ' · ' : '') + 'E: ' + G.t(o.label); }
    else G.UI.ctxPrompt(o.label, 'Press E');
    if (E && !handTask) o.act();
  }
  function climb(s, down) {
    const P = G.Player, L = s.ladder;
    const from = down ? { x: L.top.x, z: L.top.z, y: s.surface } : { x: L.bottom.x, z: L.bottom.z, y: s.floorY };
    const to = down ? { x: L.bottom.x, z: L.bottom.z, y: s.floorY } : { x: L.top.x, z: L.top.z, y: s.surface };
    P.x = from.x; P.z = from.z;
    const face = Math.atan2(L.pos.x - L.top.x, L.pos.z - L.top.z);
    P.climbing = { from, to, t: 0, dur: 0.6 + (s.surface - s.floorY) * 0.35, face };
    P.using = false;
  }

  // ---------------- camera ----------------
  const tgt = new THREE.Vector3(), want = new THREE.Vector3();
  function updateCamera(dt) {
    const P = G.Player, T = G.Truck;
    const mdx = G.mouse.dx, mdy = G.mouse.dy;
    if (!G.uiOpen) {
      Cam.yaw -= mdx * 0.0026; Cam.pitch = U.clamp(Cam.pitch + mdy * 0.0022, -0.45, 1.25);
      if (G.keys.ArrowLeft && !P.inVehicle) Cam.yaw += dt * 2; if (G.keys.ArrowRight && !P.inVehicle) Cam.yaw -= dt * 2;
      if (mdx || mdy) Cam.lastMouse = 0; else Cam.lastMouse += dt;
    }
    let dist;
    if (P.inVehicle) {
      tgt.set(T.x, T.y + 1.9, T.z);
      if (Cam.lastMouse > 1.4) { Cam.yaw += U.angDiff(Cam.yaw, T.yaw + Math.PI) * Math.min(1, dt * 2.5); Cam.pitch = U.damp(Cam.pitch, 0.24, 2, dt); }
      dist = 8.8 + Math.abs(T.v) * 0.08;
    } else {
      const rx = Math.cos(Cam.yaw), rz = -Math.sin(Cam.yaw);
      const crouch = P.climbing ? 0 : P.crouch * 0.4;
      tgt.set(P.x + rx * 0.5, P.y + 1.62 - crouch, P.z + rz * 0.5);
      dist = P.inPit() ? 3.2 : 4.4;
    }
    const cp = Math.cos(Cam.pitch);
    want.set(tgt.x + Math.sin(Cam.yaw) * cp * dist, tgt.y + Math.sin(Cam.pitch) * dist, tgt.z + Math.cos(Cam.yaw) * cp * dist);
    // pull in when a wall is in the way
    let k = 1;
    for (let i = 1; i <= 10; i++) { const f = i / 10; const x = U.lerp(tgt.x, want.x, f), y = U.lerp(tgt.y, want.y, f), z = U.lerp(tgt.z, want.z, f); if (G.World.solidAt(x, y, z)) { k = Math.max(0.15, f - 0.12); break; } }
    want.lerpVectors(tgt, want, k);
    // inside a deep pit, keep the camera within the pit walls unless it's above street level
    if (!P.inVehicle) {
      const s = P.pitSite();
      if (s && P.y < s.surface - 0.5 && want.y < s.surface + 0.4) {
        want.x = U.clamp(want.x, s.x - s.hx + 0.25, s.x + s.hx - 0.25);
        want.z = U.clamp(want.z, s.z - s.hz + 0.25, s.z + s.hz - 0.25);
      }
    }
    const gy = G.World.groundHeight(want.x, want.z); if (want.y < gy + 0.35) want.y = gy + 0.35;
    camera.position.copy(want);
    if (Game.shakeV > 0) { const s = Game.shakeV * 0.18; camera.position.x += U.rand(-s, s); camera.position.y += U.rand(-s, s); camera.position.z += U.rand(-s, s); Game.shakeV = Math.max(0, Game.shakeV - dt * 2); }
    camera.lookAt(tgt);
    Cam.dir.subVectors(tgt, camera.position).normalize();
  }

  // ---------------- main loop ----------------
  let last = 0, titleA = 0;
  function loop(now) {
    requestAnimationFrame(loop);
    let dt = (now - last) / 1000; last = now;
    if (!(dt > 0)) dt = 0.016; dt = Math.min(dt, 0.05);
    G.time += dt;
    const P = G.Player, T = G.Truck;
    if (!Game.started) {
      // title: slow orbit over the city
      titleA += dt * 0.05;
      camera.position.set(Math.cos(titleA) * 150, 70, Math.sin(titleA) * 150); camera.lookAt(0, 8, 0);
      G.World.updateSky(G.S.clock, { x: 0, z: 0 }, 0);
      G.World.updateTraffic(dt, [], G.S.clock);
      renderer.render(scene, camera); G.endFrame(); return;
    }
    handleKeys();
    const playing = !G.uiOpen;
    if (playing) {
      G.realTime += dt;
      G.S.clock = (G.S.clock + dt) % 1440;
      P.update(dt, Cam, true);
      T.update(dt, P.inVehicle);
      G.Missions.update0(dt);
      G.Missions.update(dt);
      contextInteract();
      G.FX.update(dt);
      const obs = [];
      for (const s of G.World.sites) if (s.open || (s.surf && s.surf.children.length)) obs.push({ x: s.x, z: s.z, ahead: 14, w: 3.2 });
      obs.push({ x: T.x, z: T.z, ahead: 10, w: 2.6 });
      if (!P.inVehicle) obs.push({ x: P.x, z: P.z, ahead: 9, w: 2.2 });
      G.World.updateTraffic(dt, obs, G.S.clock);
      // player hit by traffic while walking on the road
      if (!P.inVehicle) for (const c of G.World.cars) { if (Math.hypot(c.mesh.position.x - P.x, c.mesh.position.z - P.z) < 1.6 && c.wait === 0 && !P.dead) { P.hurt(8, { x: c.mesh.position.x, z: c.mesh.position.z }, 'car'); G.Audio.play('horn', { x: P.x, y: 1, z: P.z }, 1); } }
    } else { T.update(0, false); }
    const me = P.inVehicle ? T : P;
    const dread = G.Missions.dreadAt(me.x, me.z);
    dreadS = U.damp(dreadS, dread, 1.2, dt);
    const night = G.World.updateSky(G.S.clock, me, dreadS);
    updateCamera(dt);
    G.Audio.listener(camera);
    G.Audio.update(dt, { night, dread: dreadS, underground: P.inPit && P.inPit(), danger: G.Creatures.danger || 0, pos: me });
    G.UI.update(dt);
    renderer.render(scene, camera);
    G.endFrame();
  }

  addEventListener('load', init);
})();

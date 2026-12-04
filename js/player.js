// HAFRIYAT — the municipal engineer: model, third-person controller, animation, health
(function () {
  const G = window.G, U = G.U;
  const P = (G.Player = {
    x: -128, y: 0.15, z: -128, vy: 0, yaw: 0, hp: 100, st: 100, r: 0.38,
    inVehicle: false, climbing: null, tool: null, slot: 0, using: false, useAnim: null, useT: 0,
    lightOn: false, walkPh: 0, speedNow: 0, grounded: true, lastHurt: 99, dead: false, fallFrom: 0, flicker: 0, noise: 0, crouch: 0,
  });
  const lam = (c, e) => new THREE.MeshLambertMaterial({ color: c, emissive: e || 0 });
  function bx(w, h, d, mt, x, y, z) { const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mt); o.position.set(x, y, z); o.castShadow = true; return o; }
  function pivot(x, y, z) { const g = new THREE.Group(); g.position.set(x, y, z); return g; }

  P.build = (scene) => {
    const skin = lam(0xa8754f), shirt = lam(0x9aa3a8), pants = lam(0x2f3a4a), boots = lam(0x5a3b22), helmetM = lam(0xf7f7f2);
    const vestTex = G.World.ctex(64, 64, (g, w, h) => { g.fillStyle = '#c9f23a'; g.fillRect(0, 0, w, h); g.fillStyle = '#d8dee2'; g.fillRect(0, 22, w, 6); g.fillRect(0, 44, w, 6); g.fillRect(14, 0, 5, 22); g.fillRect(45, 0, 5, 22); g.fillStyle = '#0f7a4a'; g.fillRect(26, 6, 12, 10); });
    const vest = new THREE.MeshLambertMaterial({ map: vestTex, emissive: 0x2a3300 });
    P.vestMat = vest;
    const root = (P.root = new THREE.Group());
    const body = (P.body = pivot(0, 0, 0)); root.add(body);
    const hips = (P.hips = pivot(0, 0.95, 0)); body.add(hips);
    // legs
    const leg = (side) => {
      const L = pivot(side * 0.13, 0, 0); hips.add(L);
      L.add(bx(0.17, 0.48, 0.19, pants, 0, -0.24, 0));
      const shin = pivot(0, -0.48, 0); L.add(shin);
      shin.add(bx(0.16, 0.4, 0.18, pants, 0, -0.2, 0));
      shin.add(bx(0.19, 0.12, 0.3, boots, 0, -0.42, 0.05));
      return [L, shin];
    };
    [P.legL, P.shinL] = leg(-1); [P.legR, P.shinR] = leg(1);
    // torso
    const torso = (P.torso = pivot(0, 0, 0)); hips.add(torso);
    torso.add(bx(0.44, 0.58, 0.24, shirt, 0, 0.3, 0));
    torso.add(bx(0.47, 0.46, 0.27, vest, 0, 0.33, 0));
    torso.add(bx(0.46, 0.08, 0.26, pants, 0, 0.02, 0)); // belt
    const head = (P.head = pivot(0, 0.72, 0)); torso.add(head);
    head.add(bx(0.11, 0.08, 0.11, skin, 0, -0.04, 0)); // neck
    head.add(bx(0.24, 0.27, 0.25, skin, 0, 0.12, 0));
    head.add(bx(0.245, 0.09, 0.08, lam(0x1c1712), 0, 0.02, 0.1)); // beard
    head.add(bx(0.05, 0.03, 0.02, lam(0x111111), -0.06, 0.15, 0.126), bx(0.05, 0.03, 0.02, lam(0x111111), 0.06, 0.15, 0.126));
    head.add(bx(0.14, 0.03, 0.02, lam(0x1c1712), 0, 0.2, 0.126)); // brows
    const hel = new THREE.Mesh(new THREE.SphereGeometry(0.165, 14, 8, 0, Math.PI * 2, 0, Math.PI / 2), helmetM); hel.position.y = 0.23; hel.castShadow = true; head.add(hel);
    const brim = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.2, 0.025, 16), helmetM); brim.position.set(0, 0.235, 0.03); head.add(brim);
    head.add(bx(0.05, 0.05, 0.02, lam(0x0f7a4a), 0, 0.31, 0.15));
    const lamp = new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.04, 0.03), new THREE.MeshBasicMaterial({ color: 0xffffee })); lamp.position.set(0, 0.29, 0.165); head.add(lamp); P.helmetLamp = lamp;
    // arms
    const arm = (side) => {
      const A = pivot(side * 0.29, 0.56, 0); torso.add(A);
      A.add(bx(0.14, 0.32, 0.15, shirt, 0, -0.15, 0));
      A.add(bx(0.155, 0.14, 0.165, vest, 0, -0.03, 0));
      const F = pivot(0, -0.3, 0); A.add(F);
      F.add(bx(0.12, 0.28, 0.13, shirt, 0, -0.14, 0));
      const hand = bx(0.11, 0.11, 0.11, skin, 0, -0.32, 0); F.add(hand);
      const mount = pivot(0, -0.33, 0.02); F.add(mount);
      return [A, F, hand, mount];
    };
    [P.armL, P.foreL, P.handL] = arm(-1);
    [P.armR, P.foreR, P.handR, P.mount] = arm(1);
    P.skin = skin;
    scene.add(root);
    // flashlight (spot) — always present, intensity toggled (no shader recompiles)
    P.spot = new THREE.SpotLight(0xfff3d6, 0, 34, 0.42, 0.45, 1.3);
    P.spot.castShadow = false;
    scene.add(P.spot, P.spot.target);
    P.toolMeshes = {};
  };

  P.setTool = (id) => {
    if (P.toolObj) { P.mount.remove(P.toolObj); P.toolObj = null; }
    P.tool = id || null;
    P.handL.material = P.handR.material = id === 'gloves' ? lam(0xff7a1a) : P.skin;
    if (!id) return;
    if (!P.toolMeshes[id]) {
      const m = G.Items.model(id);
      if (id === 'flashlight' || id === 'welder' || id === 'tape') m.rotation.x = Math.PI / 2;
      P.toolMeshes[id] = m;
    }
    P.toolObj = P.toolMeshes[id]; P.mount.add(P.toolObj);
    if (id !== 'flashlight') P.lightOn = false; else P.lightOn = true;
    G.Audio.play('click', null, 0.3);
  };

  // circle vs truck oriented box
  function pushFromTruck(x, z, r) {
    const T = G.Truck; if (!T || !T.root || P.inVehicle) return { x, z };
    const c = Math.cos(T.yaw), s = Math.sin(T.yaw);
    const dx = x - T.x, dz = z - T.z;
    const lx = dx * c - dz * s, lz = dx * s + dz * c; // local (x right, z forward)
    const hx = 1.15, hz = 2.75;
    const cx = U.clamp(lx, -hx, hx), cz = U.clamp(lz, -hz, hz);
    let ex = lx - cx, ez = lz - cz, d = Math.hypot(ex, ez);
    if (d >= r) return { x, z };
    let nlx, nlz;
    if (d > 1e-5) { nlx = cx + (ex / d) * r; nlz = cz + (ez / d) * r; }
    else { const px = hx - Math.abs(lx), pz = hz - Math.abs(lz); if (px < pz) { nlx = Math.sign(lx || 1) * (hx + r); nlz = lz; } else { nlx = lx; nlz = Math.sign(lz || 1) * (hz + r); } }
    return { x: T.x + nlx * c + nlz * s, z: T.z - nlx * s + nlz * c };
  }

  P.pitSite = () => {
    for (const s of G.World.sites) if (s.open && Math.abs(P.x - s.x) < s.hx && Math.abs(P.z - s.z) < s.hz) return s;
    return null;
  };
  P.inPit = () => { const s = P.pitSite(); return !!(s && P.y < s.surface - 0.6); };

  P.hurt = (dmg, from, kind) => {
    if (P.dead || P.inVehicle) return;
    P.hp -= dmg; P.lastHurt = 0;
    G.Audio.play('hurt', null, 0.8);
    G.UI.flashHurt(Math.min(1, dmg / 25));
    G.Game.shake(Math.min(0.6, dmg / 30));
    if (from) { const dx = P.x - from.x, dz = P.z - from.z, d = Math.hypot(dx, dz) || 1; P.kx = (dx / d) * 5; P.kz = (dz / d) * 5; }
    if (G.Missions) G.Missions.event('hurt', { dmg, kind });
    if (P.hp <= 0) { P.hp = 0; P.dead = true; G.Game.knockout(kind); }
  };

  P.update = (dt, cam, controls) => {
    P.lastHurt += dt;
    if (P.hp < 100 && P.lastHurt > 6 && !P.dead) P.hp = Math.min(100, P.hp + dt * 1.2);
    if (P.inVehicle) { P.root.visible = false; P.spot.intensity = 0; return; }
    P.root.visible = true;
    // ---- ladder climbing tween ----
    if (P.climbing) {
      const c = P.climbing; c.t += dt / c.dur;
      const t = Math.min(1, c.t), up = c.to.y > c.from.y;
      const k = up ? Math.min(1, t * 1.25) : Math.max(0, t * 1.25 - 0.25);
      P.x = U.lerp(c.from.x, c.to.x, up ? Math.max(0, (t - 0.75) * 4) : Math.min(1, t * 4));
      P.z = U.lerp(c.from.z, c.to.z, up ? Math.max(0, (t - 0.75) * 4) : Math.min(1, t * 4));
      P.y = U.lerp(c.from.y, c.to.y, k);
      P.yaw = c.face;
      P.anim(dt, 0, 'climb');
      if (c.t >= 1) { P.climbing = null; P.vy = 0; }
      P.place(); return;
    }
    let mx = 0, mz = 0, run = false;
    if (controls && !P.dead) {
      const f = (G.keys.KeyW ? 1 : 0) - (G.keys.KeyS ? 1 : 0), s = (G.keys.KeyD ? 1 : 0) - (G.keys.KeyA ? 1 : 0);
      const cy = cam.yaw, fx = -Math.sin(cy), fz = -Math.cos(cy), rx = Math.cos(cy), rz = -Math.sin(cy);
      mx = fx * f + rx * s; mz = fz * f + rz * s;
      const l = Math.hypot(mx, mz); if (l > 0) { mx /= l; mz /= l; }
      run = (G.keys.ShiftLeft || G.keys.ShiftRight) && l > 0 && P.st > 2 && !P.using;
    }
    const moving = mx || mz;
    const speed = P.using ? (P.tool === 'compactor' ? 1.1 : 0) : run ? 6.4 : 3.3;
    if (run) P.st = Math.max(0, P.st - dt * 18); else P.st = Math.min(100, P.st + dt * (moving ? 9 : 16));
    P.speedNow = U.damp(P.speedNow, moving ? speed : 0, 12, dt);
    let nx = P.x + mx * P.speedNow * dt + (P.kx || 0) * dt, nz = P.z + mz * P.speedNow * dt + (P.kz || 0) * dt;
    P.kx = U.damp(P.kx || 0, 0, 6, dt); P.kz = U.damp(P.kz || 0, 0, 6, dt);
    // pit walls: inside a deep pit you can only leave by the ladder
    const site = P.pitSite();
    const deep = site && P.y < site.surface - 0.6 && site.surface - site.floorY > 1.0;
    if (deep) {
      nx = U.clamp(nx, site.x - site.hx + P.r, site.x + site.hx - P.r);
      nz = U.clamp(nz, site.z - site.hz + P.r, site.z + site.hz - P.r);
    }
    const col = G.World.collide(nx, nz, P.r, P.y + 0.5); nx = col.x; nz = col.z;
    const t = pushFromTruck(nx, nz, P.r); nx = t.x; nz = t.z;
    if (deep) { nx = U.clamp(nx, site.x - site.hx + P.r, site.x + site.hx - P.r); nz = U.clamp(nz, site.z - site.hz + P.r, site.z + site.hz - P.r); }
    P.x = nx; P.z = nz;
    // facing
    if (P.using || P.tool === 'flashlight' && P.lightOn && !moving) P.yaw += U.angDiff(P.yaw, cam.yaw + Math.PI) * Math.min(1, dt * 12);
    else if (moving) P.yaw += U.angDiff(P.yaw, Math.atan2(mx, mz)) * Math.min(1, dt * 12);
    // vertical
    const gy = G.World.groundHeight(P.x, P.z);
    if (G.pressed.Space && P.grounded && !P.using && controls && !P.dead) { P.vy = 4.6; P.grounded = false; }
    P.vy -= 18 * dt; P.y += P.vy * dt;
    if (P.y <= gy) {
      if (!P.grounded) {
        const drop = P.fallFrom - gy;
        if (drop > 1.3) { P.hurt(Math.round(6 + drop * 3), null, 'fall'); G.UI.toast('You fell into the excavation. Use the ladder!', 'warn'); }
        else if (drop > 0.4) G.Audio.play('step', null, 0.8);
      }
      if (gy - P.y < 0.35 || P.vy < 0) { P.y = gy; P.vy = 0; P.grounded = true; }
    } else if (P.y - gy > 0.25) { if (P.grounded) P.fallFrom = P.y; P.grounded = false; }
    if (P.grounded) P.fallFrom = P.y;
    // noise heard underground
    P.noise = moving ? (run ? 0.18 : 0.06) : 0.01;
    P.anim(dt, P.speedNow, P.using ? P.useAnim : null, run);
    P.place();
    // flashlight beam follows the camera aim
    const on = P.tool === 'flashlight' && P.lightOn;
    let I = on ? 3.2 : 0;
    if (on && P.flicker > 0) I *= Math.random() < P.flicker * 0.5 ? 0.05 : 1;
    P.spot.intensity = I;
    P.helmetLamp.material.color.setHex(on ? 0xffffee : 0x777777);
    const dir = cam.dir;
    P.spot.position.set(P.x + dir.x * 0.4, P.y + 1.55, P.z + dir.z * 0.4);
    P.spot.target.position.set(P.x + dir.x * 12, P.y + 1.4 + dir.y * 12, P.z + dir.z * 12);
    P.spot.target.updateMatrixWorld();
  };

  P.place = () => { P.root.position.set(P.x, P.y, P.z); P.root.rotation.y = P.yaw; };

  let stepAcc = 0;
  P.anim = (dt, spd, use, run) => {
    const k = Math.min(1, dt * 14);
    const set = (o, x, z) => { o.rotation.x += (x - o.rotation.x) * k; if (z != null) o.rotation.z += (z - o.rotation.z) * k; };
    let aL = 0, aR = 0, fL = -0.1, fR = -0.1, lL = 0, lR = 0, sL = 0, sR = 0, lean = 0, bob = 0, crouch = 0, headX = 0, aLz = 0.06, aRz = -0.06;
    if (spd > 0.2) {
      P.walkPh += dt * spd * (run ? 1.55 : 1.9);
      const s = Math.sin(P.walkPh), amp = run ? 1.0 : 0.6;
      lL = s * amp; lR = -s * amp; sL = Math.max(0, -s) * amp * 1.2; sR = Math.max(0, s) * amp * 1.2;
      aL = -s * amp * 0.8; aR = s * amp * 0.8; fL = fR = run ? -1.1 : -0.35;
      bob = Math.abs(Math.cos(P.walkPh)) * (run ? 0.08 : 0.04); lean = run ? 0.2 : 0.05;
      stepAcc += dt * spd; if (stepAcc > (run ? 1.9 : 1.6)) { stepAcc = 0; G.Audio.play('step', null, run ? 0.45 : 0.25); }
    } else { P.walkPh = 0; bob = Math.sin(G.time * 2) * 0.006; }
    const t = P.useT;
    switch (use) {
      case 'dig': { const s = Math.sin(t * 7); aR = -0.9 + s * 0.45; aL = -0.75 + s * 0.45; fR = fL = -0.5; lean = 0.35 + s * 0.12; crouch = 0.12; break; }
      case 'swing': { const p = (t % 1.0) / 1.0; const a = p < 0.62 ? U.lerp(-0.5, -2.9, p / 0.62) : U.lerp(-2.9, -0.35, Math.min(1, (p - 0.62) / 0.25)); aR = aL = a; fR = fL = -0.25; lean = p < 0.62 ? -0.1 : 0.4; crouch = 0.06; break; }
      case 'jack': { const j = Math.sin(t * 70) * 0.05; aR = aL = -0.55 + j; fR = fL = -0.3; lean = 0.22 + j; crouch = 0.05 + Math.abs(j); break; }
      case 'measure': { aR = -1.25; aL = -1.05; fR = fL = -0.2; aLz = 0.35; aRz = -0.35; crouch = 0.2; lean = 0.3; break; }
      case 'place': { const s = Math.sin(t * 5); aR = aL = -0.9 + s * 0.3; fR = fL = -0.3; crouch = 0.35; lean = 0.45; break; }
      case 'push': { const j = Math.sin(t * 40) * 0.04; aR = aL = -0.75 + j; fR = fL = -0.4; lean = 0.2; crouch = 0.04 + Math.abs(j); break; }
      case 'rake': { const s = Math.sin(t * 6); aR = -0.85 + s * 0.4; aL = -0.65 + s * 0.4; fR = fL = -0.35; lean = 0.3 + s * 0.08; break; }
      case 'twist': { const s = Math.sin(t * 9); aR = -1.15; fR = -0.4; aL = -0.9; fL = -0.5; aRz = -0.2 + s * 0.35; crouch = 0.18; lean = 0.25; break; }
      case 'hands': { const s = Math.sin(t * 6); aR = -1.0 + s * 0.2; aL = -1.0 - s * 0.2; fR = fL = -0.7; crouch = 0.35; lean = 0.4; break; }
      case 'weld': { const j = Math.sin(t * 30) * 0.03; aR = -1.1 + j; fR = -0.6; aL = -0.5; crouch = 0.3; lean = 0.35; break; }
      case 'climb': { const s = Math.sin(G.time * 9); aR = -2.6 + s * 0.4; aL = -2.6 - s * 0.4; lL = -0.6 + s * 0.5; lR = -0.6 - s * 0.5; sL = sR = 0.8; break; }
      case 'aim': { aR = -1.4 + G.Cam.pitch * 0.9; fR = -0.05; break; }
    }
    if (!use && P.tool === 'flashlight' && P.lightOn) { aR = -1.4 + G.Cam.pitch * 0.9; fR = -0.05; }
    if (!use && spd < 0.2 && P.tool && P.tool !== 'flashlight' && P.tool !== 'gloves') { aR = -0.25; fR = -0.35; }
    set(P.armL, aL, aLz); set(P.armR, aR, aRz); set(P.foreL, fL); set(P.foreR, fR);
    set(P.legL, lL); set(P.legR, lR); set(P.shinL, sL); set(P.shinR, sR);
    set(P.torso, lean); set(P.head, headX - lean * 0.5);
    P.crouch += (crouch - P.crouch) * k;
    P.hips.position.y = 0.95 - P.crouch * 0.5 + bob;
    P.legL.rotation.x -= P.crouch * 0.6 * k * 0; // legs stay planted visually via shin bend
    P.shinL.rotation.x = Math.max(P.shinL.rotation.x, P.crouch * 1.6); P.shinR.rotation.x = Math.max(P.shinR.rotation.x, P.crouch * 1.6);
    P.legL.rotation.x = Math.min(P.legL.rotation.x, -P.crouch * 0.8 + lL); P.legR.rotation.x = Math.min(P.legR.rotation.x, -P.crouch * 0.8 + lR);
  };
})();

// HAFRIYAT — procedural audio (WebAudio). Every sound is synthesized; nothing to download.
(function () {
  const G = window.G, U = G.U;
  const A = (G.Audio = { ready: false });
  let ctx, master, noiseBuf, sfxBus, ambBus;
  const loops = {};
  let engine = null, amb = null, dread = null;

  A.init = () => {
    if (ctx) { if (ctx.state !== 'running') ctx.resume(); return; }
    try { ctx = new (window.AudioContext || window.webkitAudioContext)(); } catch (e) { return; }
    A.ctx = ctx;
    master = ctx.createGain(); master.gain.value = 0.85;
    const comp = ctx.createDynamicsCompressor(); comp.threshold.value = -14; comp.ratio.value = 4;
    master.connect(comp); comp.connect(ctx.destination);
    sfxBus = ctx.createGain(); sfxBus.connect(master);
    ambBus = ctx.createGain(); ambBus.gain.value = 0.9; ambBus.connect(master);
    noiseBuf = ctx.createBuffer(1, ctx.sampleRate * 2, ctx.sampleRate);
    const d = noiseBuf.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    A.ready = true;
    buildEngine(); buildAmbience();
  };
  A.setMaster = (v) => { if (master) master.gain.value = v; };

  const now = () => ctx.currentTime;
  function noise() { const s = ctx.createBufferSource(); s.buffer = noiseBuf; s.loop = true; s.loopStart = Math.random(); return s; }
  function osc(type, f) { const o = ctx.createOscillator(); o.type = type; o.frequency.value = f; return o; }
  function gain(v) { const g = ctx.createGain(); g.gain.value = v; return g; }
  function filt(type, f, q) { const b = ctx.createBiquadFilter(); b.type = type; b.frequency.value = f; if (q) b.Q.value = q; return b; }
  function env(g, t, a, hold, rel, peak) {
    g.gain.cancelScheduledValues(t);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(peak, t + a);
    g.gain.setValueAtTime(peak, t + a + hold);
    g.gain.exponentialRampToValueAtTime(0.0001, t + a + hold + rel);
  }
  function out(pos, vol) {
    // returns the node sounds should connect into (handles 3D position)
    const g = gain(vol == null ? 1 : vol);
    if (pos) {
      const p = ctx.createPanner();
      p.panningModel = 'HRTF'; p.distanceModel = 'inverse'; p.refDistance = 3; p.rolloffFactor = 1.3; p.maxDistance = 200;
      setPos(p, pos);
      g.connect(p); p.connect(sfxBus);
    } else g.connect(sfxBus);
    return g;
  }
  function setPos(p, pos) {
    if (p.positionX) { p.positionX.value = pos.x; p.positionY.value = pos.y || 0; p.positionZ.value = pos.z; }
    else p.setPosition(pos.x, pos.y || 0, pos.z);
  }
  function stopLater(nodes, t) { for (const n of nodes) { try { n.start(); } catch (e) {} try { n.stop(t); } catch (e) {} } }

  A.listener = (cam) => {
    if (!ctx) return;
    const L = ctx.listener, p = cam.position;
    const f = new THREE.Vector3(0, 0, -1).applyQuaternion(cam.quaternion);
    if (L.positionX) {
      L.positionX.value = p.x; L.positionY.value = p.y; L.positionZ.value = p.z;
      L.forwardX.value = f.x; L.forwardY.value = f.y; L.forwardZ.value = f.z;
      L.upX.value = 0; L.upY.value = 1; L.upZ.value = 0;
    } else { L.setPosition(p.x, p.y, p.z); L.setOrientation(f.x, f.y, f.z, 0, 1, 0); }
  };

  // ---------- one-shot sounds ----------
  const S = {
    shovel(o, t) {
      const n = noise(), b = filt('bandpass', 1400, 1.2), g = gain(0);
      b.frequency.setValueAtTime(1800, t); b.frequency.exponentialRampToValueAtTime(500, t + 0.25);
      n.connect(b); b.connect(g); g.connect(o); env(g, t, 0.01, 0.06, 0.22, 0.7);
      const th = osc('sine', 110), tg = gain(0); th.frequency.exponentialRampToValueAtTime(50, t + 0.15);
      th.connect(tg); tg.connect(o); env(tg, t + 0.18, 0.005, 0.02, 0.12, 0.6);
      stopLater([n, th], t + 0.6);
    },
    pick(o, t) {
      for (const f of [1750, 2630, 3900]) { const s = osc('sine', f), g = gain(0); s.connect(g); g.connect(o); env(g, t, 0.002, 0.0, 0.35, 0.18); stopLater([s], t + 0.5); }
      const n = noise(), h = filt('highpass', 2500), g = gain(0); n.connect(h); h.connect(g); g.connect(o); env(g, t, 0.001, 0.01, 0.08, 0.6); stopLater([n], t + 0.2);
      S.shovel(o, t + 0.02);
    },
    tape(o, t) {
      const s = osc('square', 2200), g = gain(0); s.frequency.linearRampToValueAtTime(3400, t + 0.18);
      const b = filt('bandpass', 3000, 3); s.connect(b); b.connect(g); g.connect(o); env(g, t, 0.01, 0.12, 0.05, 0.12); stopLater([s], t + 0.3);
      S.click(o, t + 0.2);
    },
    click(o, t) { const n = noise(), h = filt('highpass', 3000), g = gain(0); n.connect(h); h.connect(g); g.connect(o); env(g, t, 0.001, 0.005, 0.03, 0.5); stopLater([n], t + 0.06); },
    ratchet(o, t) { for (let i = 0; i < 4; i++) S.click(o, t + i * 0.055); },
    cone(o, t) { const s = osc('triangle', 260), g = gain(0); s.frequency.exponentialRampToValueAtTime(120, t + 0.12); s.connect(g); g.connect(o); env(g, t, 0.003, 0.02, 0.12, 0.6); stopLater([s], t + 0.25); },
    rake(o, t) { const n = noise(), b = filt('bandpass', 700, 0.8), g = gain(0); n.connect(b); b.connect(g); g.connect(o); env(g, t, 0.05, 0.15, 0.2, 0.45); stopLater([n], t + 0.5); },
    pour(o, t) {
      const n = noise(), l = filt('lowpass', 300, 2), g = gain(0); l.frequency.linearRampToValueAtTime(900, t + 0.4); l.frequency.linearRampToValueAtTime(200, t + 0.9);
      n.connect(l); l.connect(g); g.connect(o); env(g, t, 0.08, 0.5, 0.4, 0.9); stopLater([n], t + 1.1);
    },
    step(o, t) { const n = noise(), l = filt('lowpass', 260), g = gain(0); n.connect(l); l.connect(g); g.connect(o); env(g, t, 0.002, 0.01, 0.06, 0.35); stopLater([n], t + 0.1); },
    door(o, t) { const s = osc('sine', 90), g = gain(0); s.frequency.exponentialRampToValueAtTime(40, t + 0.15); s.connect(g); g.connect(o); env(g, t, 0.002, 0.03, 0.18, 0.9); stopLater([s], t + 0.3); S.click(o, t); },
    notify(o, t) { [880, 1320, 1760].forEach((f, i) => { const s = osc('sine', f), g = gain(0); s.connect(g); g.connect(o); env(g, t + i * 0.09, 0.005, 0.05, 0.35, 0.22); stopLater([s], t + 0.8); }); },
    ok(o, t) { [523, 659, 784, 1047].forEach((f, i) => { const s = osc('triangle', f), g = gain(0); s.connect(g); g.connect(o); env(g, t + i * 0.08, 0.005, 0.05, 0.3, 0.25); stopLater([s], t + 0.9); }); },
    fail(o, t) { const s = osc('sawtooth', 140), l = filt('lowpass', 900), g = gain(0); s.connect(l); l.connect(g); g.connect(o); env(g, t, 0.005, 0.25, 0.1, 0.3); stopLater([s], t + 0.5); },
    radio(o, t) {
      const n = noise(), b = filt('bandpass', 1900, 1.5), g = gain(0); n.connect(b); b.connect(g); g.connect(o); env(g, t, 0.005, 0.12, 0.08, 0.35); stopLater([n], t + 0.3);
      const s = osc('sine', 1200), sg = gain(0); s.connect(sg); sg.connect(o); env(sg, t + 0.22, 0.005, 0.07, 0.03, 0.15); stopLater([s], t + 0.4);
    },
    hurt(o, t) { const s = osc('sine', 120), g = gain(0); s.frequency.exponentialRampToValueAtTime(45, t + 0.25); s.connect(g); g.connect(o); env(g, t, 0.003, 0.05, 0.25, 1); stopLater([s], t + 0.4); const n = noise(), l = filt('lowpass', 1200), ng = gain(0); n.connect(l); l.connect(ng); ng.connect(o); env(ng, t, 0.002, 0.03, 0.15, 0.6); stopLater([n], t + 0.3); },
    crash(o, t) {
      const n = noise(), l = filt('lowpass', 2500), g = gain(0); l.frequency.exponentialRampToValueAtTime(200, t + 0.6); n.connect(l); l.connect(g); g.connect(o); env(g, t, 0.002, 0.05, 0.7, 1); stopLater([n], t + 1);
      const s = osc('sine', 70), sg = gain(0); s.connect(sg); sg.connect(o); env(sg, t, 0.002, 0.05, 0.4, 1); stopLater([s], t + 0.6);
      S.pick(o, t + 0.03);
    },
    shock(o, t) {
      const s = osc('sawtooth', 120), g = gain(0), w = ctx.createWaveShaper(); const c = new Float32Array(256); for (let i = 0; i < 256; i++) c[i] = Math.tanh((i / 128 - 1) * 6); w.curve = c;
      s.connect(w); w.connect(g); g.connect(o); env(g, t, 0.003, 0.4, 0.2, 0.35); stopLater([s], t + 0.7);
      for (let i = 0; i < 6; i++) S.click(o, t + Math.random() * 0.5);
    },
    splash(o, t) { const n = noise(), b = filt('bandpass', 900, 0.6), g = gain(0); n.connect(b); b.connect(g); g.connect(o); env(g, t, 0.01, 0.05, 0.5, 0.7); stopLater([n], t + 0.7); },
    growl(o, t, p) {
      const dur = (p && p.dur) || 1.6, base = (p && p.f) || 62;
      const s = osc('sawtooth', base), s2 = osc('sawtooth', base * 1.51), lfo = osc('sine', 11), lg = gain(base * 0.22);
      lfo.connect(lg); lg.connect(s.frequency); lg.connect(s2.frequency);
      const w = ctx.createWaveShaper(); const c = new Float32Array(256); for (let i = 0; i < 256; i++) c[i] = Math.tanh((i / 128 - 1) * 3); w.curve = c;
      const l = filt('lowpass', 650, 3), g = gain(0);
      s.connect(w); s2.connect(w); w.connect(l); l.connect(g); g.connect(o);
      s.frequency.linearRampToValueAtTime(base * 0.8, t + dur);
      env(g, t, 0.25, dur * 0.5, dur * 0.4, 0.7);
      const n = noise(), b = filt('bandpass', 450, 1.5), ng = gain(0); n.connect(b); b.connect(ng); ng.connect(o); env(ng, t, 0.3, dur * 0.4, dur * 0.4, 0.5);
      stopLater([s, s2, lfo, n], t + dur + 0.3);
    },
    screech(o, t, p) {
      const k = (p && p.k) || 1;
      const s = osc('sawtooth', 500 * k), b = filt('bandpass', 1800 * k, 4), g = gain(0);
      s.frequency.exponentialRampToValueAtTime(1500 * k, t + 0.25); s.frequency.exponentialRampToValueAtTime(380 * k, t + 1.0);
      const lfo = osc('sine', 33), lg = gain(90); lfo.connect(lg); lg.connect(s.frequency);
      s.connect(b); b.connect(g); g.connect(o); env(g, t, 0.04, 0.5, 0.45, 0.6); stopLater([s, lfo], t + 1.2);
    },
    breath(o, t) {
      for (let i = 0; i < 2; i++) {
        const n = noise(), b = filt('bandpass', i ? 520 : 380, 2.5), g = gain(0); n.connect(b); b.connect(g); g.connect(o);
        env(g, t + i * 1.0, 0.45, 0.1, 0.4, 0.55); stopLater([n], t + i + 1.2);
      }
    },
    skitter(o, t) { for (let i = 0; i < 10; i++) { const s = osc('square', 2500 + Math.random() * 2000), g = gain(0), h = filt('highpass', 2000); s.connect(h); h.connect(g); g.connect(o); env(g, t + i * 0.035 + Math.random() * 0.02, 0.001, 0.003, 0.02, 0.15); stopLater([s], t + 0.6); } },
    heartbeat(o, t) { [0, 0.28].forEach((d) => { const s = osc('sine', 58), g = gain(0); s.connect(g); g.connect(o); env(g, t + d, 0.01, 0.03, 0.18, 0.9); stopLater([s], t + 0.7); }); },
    horn(o, t) { [392, 466].forEach((f) => { const s = osc('square', f), l = filt('lowpass', 1500), g = gain(0); s.connect(l); l.connect(g); g.connect(o); env(g, t, 0.01, 0.35, 0.08, 0.12); stopLater([s], t + 0.6); }); },
    knock(o, t) { for (let i = 0; i < 3; i++) { const s = osc('sine', 75), g = gain(0); s.frequency.exponentialRampToValueAtTime(40, t + i * 0.32 + 0.1); s.connect(g); g.connect(o); env(g, t + i * 0.32, 0.003, 0.02, 0.15, 1); stopLater([s], t + 1.2); } },
    flare(o, t) { const n = noise(), h = filt('bandpass', 2500, 0.7), g = gain(0); n.connect(h); h.connect(g); g.connect(o); env(g, t, 0.02, 0.6, 0.6, 0.5); stopLater([n], t + 1.3); },
    rumble(o, t) { const n = noise(), l = filt('lowpass', 120), g = gain(0); n.connect(l); l.connect(g); g.connect(o); env(g, t, 0.4, 1.0, 1.2, 1.5); stopLater([n], t + 2.8); },
    level(o, t) { [523, 659, 784, 1047, 1319].forEach((f, i) => { const s = osc('square', f), l = filt('lowpass', 2500), g = gain(0); s.connect(l); l.connect(g); g.connect(o); env(g, t + i * 0.11, 0.005, 0.08, 0.3, 0.12); stopLater([s], t + 1.2); }); },
  };
  A.play = (name, pos, vol, p) => {
    if (!A.ready || !S[name]) return;
    try { S[name](out(pos, vol), now() + 0.005, p); } catch (e) {}
  };

  // ---------- loops (tools, hazards) ----------
  const LOOPS = {
    jack(o) {
      const n = noise(), b = filt('bandpass', 1100, 0.9), g = gain(0.6), lfo = osc('square', 23), lg = gain(0.45);
      lfo.connect(lg); lg.connect(g.gain); n.connect(b); b.connect(g); g.connect(o);
      const s = osc('sawtooth', 46), sl = filt('lowpass', 300), sg = gain(0.35); s.connect(sl); sl.connect(sg); sg.connect(o);
      return [n, lfo, s];
    },
    compactor(o) {
      const s = osc('sawtooth', 32), l = filt('lowpass', 260), g = gain(0.6), lfo = osc('square', 12), lg = gain(0.35);
      lfo.connect(lg); lg.connect(g.gain); s.connect(l); l.connect(g); g.connect(o);
      const n = noise(), b = filt('lowpass', 500), ng = gain(0.25); n.connect(b); b.connect(ng); ng.connect(o);
      return [s, lfo, n];
    },
    pump(o) { const s = osc('sawtooth', 58), l = filt('lowpass', 380), g = gain(0.4); s.connect(l); l.connect(g); g.connect(o); const n = noise(), b = filt('bandpass', 600, 1), ng = gain(0.3); n.connect(b); b.connect(ng); ng.connect(o); return [s, n]; },
    weld(o) {
      const n = noise(), h = filt('highpass', 2600), g = gain(0.3), lfo = osc('square', 17.3), lg = gain(0.25), lfo2 = osc('square', 6.1), lg2 = gain(0.2);
      lfo.connect(lg); lg.connect(g.gain); lfo2.connect(lg2); lg2.connect(g.gain); n.connect(h); h.connect(g); g.connect(o);
      const s = osc('sawtooth', 100), sg = gain(0.05); s.connect(sg); sg.connect(o); return [n, lfo, lfo2, s];
    },
    water(o) { const n = noise(), b = filt('bandpass', 800, 0.7), g = gain(0.35), lfo = osc('sine', 3.3), lg = gain(0.15); lfo.connect(lg); lg.connect(g.gain); n.connect(b); b.connect(g); g.connect(o); return [n, lfo]; },
    buzz(o) { const s = osc('sawtooth', 120), b = filt('bandpass', 240, 2), g = gain(0.25); s.connect(b); b.connect(g); g.connect(o); const n = noise(), h = filt('highpass', 4000), ng = gain(0.0), lfo = osc('square', 7.7), lg = gain(0.12); lfo.connect(lg); lg.connect(ng.gain); n.connect(h); h.connect(ng); ng.connect(o); return [s, n, lfo]; },
    shovel(o) { return []; },
  };
  A.loop = (key, type, on, pos, vol) => {
    if (!A.ready) return;
    let L = loops[key];
    if (on && !L) {
      const g = gain(0), srcs = [];
      let p = null;
      if (pos) {
        p = ctx.createPanner(); p.panningModel = 'HRTF'; p.distanceModel = 'inverse'; p.refDistance = 3; p.rolloffFactor = 1.2;
        g.connect(p); p.connect(sfxBus);
      } else g.connect(sfxBus);
      srcs.push(...LOOPS[type](g));
      srcs.forEach((s) => s.start());
      L = loops[key] = { g, srcs, p, vol: vol == null ? 0.6 : vol };
      g.gain.linearRampToValueAtTime(L.vol, now() + 0.08);
    }
    if (!L) return;
    if (pos && L.p) setPos(L.p, pos);
    if (vol != null && on) { L.vol = vol; L.g.gain.setTargetAtTime(vol, now(), 0.05); }
    if (!on) {
      L.g.gain.cancelScheduledValues(now()); L.g.gain.setTargetAtTime(0, now(), 0.05);
      L.srcs.forEach((s) => { try { s.stop(now() + 0.4); } catch (e) {} });
      delete loops[key];
    }
  };
  A.stopAll = () => { for (const k in loops) A.loop(k, null, false); };

  // ---------- engine ----------
  function buildEngine() {
    const g = gain(0), l = filt('lowpass', 500, 2);
    const a = osc('sawtooth', 40), b = osc('square', 20), c = osc('sawtooth', 80.5);
    const bg = gain(0.5), cg = gain(0.25);
    a.connect(l); b.connect(bg); bg.connect(l); c.connect(cg); cg.connect(l); l.connect(g); g.connect(sfxBus);
    const n = noise(), nb = filt('bandpass', 300, 0.7), ng = gain(0.0); n.connect(nb); nb.connect(ng); ng.connect(sfxBus);
    [a, b, c, n].forEach((s) => s.start());
    engine = { g, l, a, b, c, ng };
  }
  A.engine = (on, rpm, load, speed) => {
    if (!engine) return;
    const t = now();
    const f = 32 + rpm * 85;
    engine.a.frequency.setTargetAtTime(f, t, 0.05);
    engine.b.frequency.setTargetAtTime(f / 2, t, 0.05);
    engine.c.frequency.setTargetAtTime(f * 2.01, t, 0.05);
    engine.l.frequency.setTargetAtTime(300 + rpm * 900 + load * 500, t, 0.08);
    engine.g.gain.setTargetAtTime(on ? 0.09 + load * 0.1 + rpm * 0.04 : 0, t, 0.1);
    engine.ng.gain.setTargetAtTime(on ? Math.min(0.25, speed * 0.012) : 0, t, 0.2);
  };

  // ---------- ambience: city hum, underground drone, random events ----------
  function buildAmbience() {
    const n = noise(), l = filt('lowpass', 380), g = gain(0.05); n.connect(l); l.connect(g); g.connect(ambBus); n.start();
    const wind = noise(), wb = filt('bandpass', 500, 0.5), wg = gain(0.02), wl = osc('sine', 0.13), wlg = gain(250);
    wl.connect(wlg); wlg.connect(wb.frequency); wind.connect(wb); wb.connect(wg); wg.connect(ambBus); wind.start(); wl.start();
    amb = { city: g, wind: wg };
    const dg = gain(0), d1 = osc('sine', 43), d2 = osc('sine', 45.7), d3 = osc('triangle', 87), dl = filt('lowpass', 200);
    const dn = noise(), dnb = filt('bandpass', 220, 3), dng = gain(0.4), dlfo = osc('sine', 0.21), dlg = gain(120);
    dlfo.connect(dlg); dlg.connect(dnb.frequency);
    [d1, d2, d3].forEach((o) => { o.connect(dl); }); dl.connect(dg); dn.connect(dnb); dnb.connect(dng); dng.connect(dg); dg.connect(ambBus);
    [d1, d2, d3, dn, dlfo].forEach((o) => o.start());
    dread = dg;
  }
  let nextAmb = 4, nextDrip = 2, nextHeart = 0;
  A.update = (dt, st) => {
    if (!A.ready) return;
    const t = now();
    // st: {night, dread (0..1), underground (bool), danger (0..1), pos}
    amb.city.gain.setTargetAtTime(0.05 * (1 - st.dread) * (st.underground ? 0.4 : 1), t, 0.5);
    dread.gain.setTargetAtTime(0.02 + st.dread * 0.28 + (st.underground ? 0.06 : 0), t, 0.8);
    nextAmb -= dt;
    if (nextAmb < 0) {
      nextAmb = U.rand(6, 16);
      const p = st.pos ? { x: st.pos.x + U.rand(-60, 60), y: 2, z: st.pos.z + U.rand(-60, 60) } : null;
      if (st.dread > 0.4) { A.play(U.pick(['knock', 'breath', 'skitter']), p, 0.25 + st.dread * 0.3); }
      else if (!st.underground) A.play(U.pick(['horn', 'horn', 'radio']), p, 0.15);
    }
    if (st.underground) {
      nextDrip -= dt;
      if (nextDrip < 0) {
        nextDrip = U.rand(0.8, 3);
        const s = osc('sine', U.rand(1400, 2600)), g = gain(0); s.frequency.exponentialRampToValueAtTime(600, t + 0.08);
        s.connect(g); g.connect(ambBus); env(g, t, 0.002, 0.01, 0.12, 0.08); s.start(); s.stop(t + 0.2);
      }
    }
    if (st.danger > 0.2) {
      nextHeart -= dt;
      if (nextHeart < 0) { nextHeart = 1.15 - st.danger * 0.55; A.play('heartbeat', null, 0.25 + st.danger * 0.5); }
    }
  };
})();

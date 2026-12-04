// HAFRIYAT — dispatch reports, mission types, step/target interaction engine, hazards, evaluation
(function () {
  const G = window.G, U = G.U;
  const M = (G.Missions = { active: null, pending: [], nextReport: 35, toolNoise: 0, meter: 0, metering: false });
  const Sx = () => G.Sites, PR = () => G.Sites.props;

  // ---------------- helpers ----------------
  const surf = (x, z) => ({ x, z, y: G.World.baseHeight(x, z) });
  function corners(s, pad) {
    pad = pad || 1.1;
    return [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([a, b]) => ({ x: s.x + a * (s.hx + pad), z: s.z + b * (s.hz + pad) }));
  }
  function pit(s, fx, fz) { return { x: s.x + fx * s.hx, z: s.z + fz * s.hz, pit: true }; }
  function tgt(o) { return Object.assign({ r: 1.5, n: 1, done: 0, prog: 0, time: 2 }, o); }
  function perimeterStep(s, barrier, text) {
    return {
      text: text || 'Set up a safety perimeter around the work zone',
      hint: 'Equip Cones & Barriers and hold Left Mouse at each marker.',
      targets: corners(s, 1.3).map((p) => tgt(Object.assign(surf(p.x, p.z), { tool: 'cones', time: 0.8, label: barrier ? 'Place barrier' : 'Place cone',
        onDone: (m, t) => { const o = barrier ? G.Items.barrier() : G.Items.cone(); o.position.set(t.x, t.y, t.z); o.rotation.y = Math.atan2(t.x - s.x, t.z - s.z) + (barrier ? Math.PI / 2 : 0); (s.surf).add(o); m.objs.push(o); G.World.addCircle(t.x, t.z, barrier ? 0.5 : 0.25, 'cone'); m.cols.push(G.World.circles[G.World.circles.length - 1]); } }))),
      exit: (m) => { m.flags.perimeter = true; },
    };
  }
  function fillStep(s, n, toY, kind, text) {
    const from = () => s.floorY;
    let start = null;
    return {
      text: text || 'Backfill with gravel base course ({n} bags)', tp: { n }, hint: 'Shovel equipped, carry gravel bags from the truck. Hold Left Mouse in the pit.',
      enter: () => { start = from(); },
      targets: [tgt(Object.assign(pit(s, 0, 0), { r: Math.max(s.hx, s.hz) + 0.6, tool: 'shovel', mat: 'gravel', n, time: 2.2, label: 'Spread gravel', fx: 'gravel', anyY: true,
        onDone: (m, t) => { Sx().setFloor(s, U.lerp(start, toY, t.done / t.n), kind || 'gravel'); } }))],
    };
  }
  function compactStep(s, k) {
    const pts = (k || 2) === 1 ? [[0, 0]] : [[-0.45, 0], [0.45, 0]];
    return {
      text: 'Compact the backfill with the plate compactor', hint: 'Plate Compactor equipped. Hold Left Mouse; you can walk while compacting.',
      targets: pts.map(([a, b]) => tgt(Object.assign(pit(s, a, b), { tool: 'compactor', time: 3, label: 'Compact layer', fx: 'dust', anyY: true, r: 1.8,
        onDone: (m) => { if (m.steps[m.i].targets.every((t) => t.done >= t.n)) Sx().setFloorKind(s, 'compact'); } }))),
    };
  }
  function asphaltStep(s) {
    return {
      text: 'Lay hot asphalt and rake it level', hint: 'Asphalt Rake equipped, carry 1 bag of asphalt mix.',
      targets: [tgt(Object.assign(pit(s, 0, 0), { r: Math.max(s.hx, s.hz) + 0.6, tool: 'rake', mat: 'asphalt', time: 3.5, label: 'Rake asphalt', fx: 'asphalt', anyY: true,
        onDone: (m) => { Sx().setFloor(s, s.surface, 'asphalt'); G.Audio.play('pour', null, 0.6); m.flags.surfaced = true; } }))],
      exit: (m) => { if (m.site.group) { G.World.scene.remove(m.site.group); m.site.group = null; } m.site.open = false; m.site.floorY = m.site.surface; m.site.lid.visible = true; m.site.lid.material = G.World.M.patch; },
    };
  }
  function hideObj(o) { if (o) o.visible = false; }
  function spawnCreatureAt(m, tun, type, hideDepth) {
    const u = tun.userData;
    const c = G.Creatures.spawn(type, { site: m.site, home: { x: u.mouth.x, z: u.mouth.z, y: m.site.floorY }, hide: { x: u.x - u.inward.x * (hideDepth || 1.2), z: u.z - u.inward.z * (hideDepth || 1.2) } });
    c.tunnelObj = tun; m.creatures.push(c); return c;
  }

  // ---------------- mission types ----------------
  const TYPES = (M.TYPES = {});
  TYPES.collapse = {
    goal: 'Repair the collapsed road and restore a level surface',
    title: 'Road Collapse', icon: 'collapse', level: 1, kind: 'road', pay: 950, xp: 190, par: 480, tools: ['cones', 'tape', 'flashlight', 'shovel', 'pickaxe', 'compactor', 'rake'], mats: { gravel: 3, asphalt: 1 },
    desc: ['A large hole has appeared in the middle of a residential street.', 'The road surface has caved in overnight. A delivery scooter is reportedly "partially underground".', 'Sinkhole reported in the right lane. Caller says it was "the size of a samosa yesterday, now the size of a majlis".'],
    info: () => ['Estimated depth: 2–3 m', 'Probable cause: washout from an old storm drain', 'Traffic: lane closure required', 'Soil: sandy fill over caliche'],
    setup(m) {
      const s = m.site; Sx().prepare(s);
      Sx().open(s, { depth: U.rand(2.3, 2.8), floor: 'dirt' });
      m.p = {};
      m.p.debris = [pit(s, -0.45, -0.3), pit(s, 0.35, 0.4), pit(s, 0.55, -0.45)].map((p) => PR().debris(s, p.x, p.z, 1.1));
      m.p.slab = PR().slab(s, s.x - s.hx * 0.1, s.z + s.hz * 0.15);
      m.p.void = PR().tunnel(s, s.axis === 'x' ? 'e' : 's', 0, true); m.p.void.scale.setScalar(0.75);
      m.citizen = PR().citizen(s, s.cabinet.x + 1.5, s.cabinet.z, s.x, s.z);
      m.citLine = U.pick(['Finally! My cousin almost parked his Land Cruiser in there.', 'It just went "whoomp" at Fajr. The whole street woke up.', 'Is this the municipality? You look like the municipality.']);
    },
    steps(m) {
      const s = m.site, depth = s.depth; let fillN = 3;
      const c = corners(s, 0.3);
      return [
        perimeterStep(s),
        { text: 'Measure the collapse (length, width, depth)', hint: 'Equip the Measuring Tape and measure at both marked corners.',
          targets: [c[0], c[2]].map((p) => tgt(Object.assign(surf(p.x, p.z), { tool: 'tape', time: 1.3, label: 'Measure' }))),
          exit: (mm) => { const vol = s.hx * 2 * s.hz * 2 * depth; fillN = U.clamp(Math.round(vol / 12), 2, 4); mm.ideal.gravel = fillN; G.UI.toast(G.t('Measured {a} m × {b} m × {c} m deep ≈ {v} m³ → {n} gravel bags needed.', { a: (s.hx * 2).toFixed(1), b: (s.hz * 2).toFixed(1), c: depth.toFixed(1), v: vol.toFixed(1), n: fillN }), 'info', 6); mm.steps[6] = fillStep(s, fillN, s.surface - 0.12); } },
        { text: 'Climb down and inspect the cavity with the flashlight', hint: 'Use the ladder (E). Equip the Flashlight and hold Left Mouse at the cavity.',
          targets: [tgt(Object.assign(pit(s, s.axis === 'x' ? 0.75 : 0, s.axis === 'x' ? 0 : 0.75), { tool: 'flashlight', time: 2, label: 'Inspect cavity' }))],
          exit: () => G.UI.toast('Finding: soil washed out by a leaking storm drain joint. The base must be rebuilt.', 'info', 5) },
        { text: 'Clear the debris out of the excavation', hint: 'Shovel equipped. Hold Left Mouse at each pile.',
          targets: m.p.debris.map((d, i) => tgt({ x: d.position.x, z: d.position.z, pit: true, tool: 'shovel', time: 2.4, label: 'Dig out debris', fx: 'dust', onProgress: (mm, t, k) => d.scale.setScalar(Math.max(0.05, 1 - k)), onDone: () => hideObj(d) })) },
        { text: 'Break up the loose concrete slab', hint: 'Pickaxe works. A jackhammer is much faster (and louder).',
          targets: [tgt({ x: m.p.slab.position.x, z: m.p.slab.position.z, pit: true, tool: ['jackhammer', 'pickaxe'], time: { jackhammer: 1.8, pickaxe: 4.2 }, label: 'Break slab', fx: 'concrete', onProgress: (mm, t, k) => m.p.slab.scale.set(1, Math.max(0.1, 1 - k * 0.9), 1), onDone: () => hideObj(m.p.slab) })] },
        { text: 'Seal the cavity behind the wall', hint: 'Carry a gravel bag, Shovel equipped: pack the void.',
          targets: [tgt(Object.assign(pit(s, s.axis === 'x' ? 0.75 : 0, s.axis === 'x' ? 0 : 0.75), { tool: 'shovel', mat: 'gravel', time: 2, label: 'Pack the void', fx: 'gravel', onDone: () => hideObj(m.p.void) }))],
          enter: (mm) => { mm.ideal.gravel = (mm.ideal.gravel || 3) + 1; } },
        fillStep(s, fillN, s.surface - 0.12),
        compactStep(s),
        asphaltStep(s),
        { text: 'Verify the repaired surface is level', hint: 'Measuring Tape at the patch.', targets: [tgt(Object.assign(surf(s.x, s.z), { tool: 'tape', time: 1.2, label: 'Check level' }))] },
      ];
    },
  };

  TYPES.pipe = {
    goal: 'Stop the leak, replace the broken pipe section and reinstate the road',
    title: 'Broken Water Pipe', icon: 'pipe', level: 2, kind: 'road', pay: 1350, xp: 250, par: 600, tools: ['cones', 'wrench', 'jackhammer', 'pump', 'shovel', 'compactor', 'rake'], mats: { pipe: 1, gravel: 2, asphalt: 1 },
    desc: ['A water pipe has ruptured beneath the road, causing flooding.', 'Water is bubbling up through the asphalt. A resident is washing his car in it, which is not the point.', 'Street flooding from an underground leak. Pressure dropped in three buildings.'],
    info: () => ['Main: DN150 PVC, 1998', 'Isolation valve: on the nearest sidewalk', 'Expected: flooded excavation, pump needed', 'Tools: wrench, pump, jackhammer or pickaxe'],
    setup(m) {
      const s = m.site; Sx().prepare(s); m.p = {};
      m.p.crack = PR().roadCrack(s, s.x, s.z, 2.6); m.p.puddle = PR().puddle(s, 2); m.p.valve = PR().valve(s);
      m.citizen = PR().citizen(s, s.valve.x - 1.5, s.valve.z, s.x, s.z);
      m.citLine = U.pick(['The water bill is going to be someone\'s problem. Not mine, right?', 'It sounds like a waterfall under my majlis.', 'I put a bucket. The bucket gave up.']);
      m.flags.flow = true; m.flags.cq = [];
    },
    steps(m) {
      const s = m.site, along = s.axis === 'x' ? [1, 0] : [0, 1];
      const cpl = (o) => ({ x: s.x + (s.axis === 'x' ? 0 : o), z: s.z + (s.axis === 'x' ? o : 0), pit: true });
      const tighten = (label, store) => [-0.55, 0.55].map((o, i) => tgt(Object.assign(cpl(o), { tool: 'wrench', timing: true, time: 1, label, onDone: (mm, t) => { if (store) mm.flags.cq[i] = t.q; } })));
      const valveT = (label, time, onDone) => tgt(Object.assign(surf(s.valve.x, s.valve.z), { tool: 'wrench', time, label, r: 1.4, onProgress: (mm, t, k) => (m.p.valve.userData.wheel.rotation.z = k * 6), onDone }));
      const test = {
        text: 'Re-open the valve and pressure-test the repair', hint: 'Back to the valve box with the Pipe Wrench.',
        targets: [valveT('Open valve', 2, (mm) => {
          mm.flags.flow = true;
          const bad = mm.flags.cq.findIndex((q) => q < 80);
          if (bad >= 0) {
            G.UI.toast(G.t('Pressure test FAILED — coupling {n} is weeping. Shut the valve and re-tighten it.', { n: bad + 1 }), 'warn', 6); G.Audio.play('fail');
            mm.flags.leakAt = bad; mm.ev.q.push(55);
            mm.steps.splice(mm.i + 1, 0,
              { text: 'Shut the valve again', targets: [valveT('Close valve', 1.5, (m3) => (m3.flags.flow = false))] },
              { text: 'Re-tighten the leaking coupling', hint: 'Release the torque meter inside the green band.', targets: [tgt(Object.assign(cpl(bad ? 0.55 : -0.55), { tool: 'wrench', timing: true, label: 'Re-tighten', onDone: (m3, t) => { m3.flags.cq[bad] = Math.max(80, t.q); m3.flags.leakAt = null; } }))] },
              Object.assign({}, test, { targets: [valveT('Open valve', 2, (m3) => { m3.flags.flow = true; G.UI.toast('Pressure holding at 4.2 bar. No leaks.', 'ok'); })] }));
          } else G.UI.toast('Pressure holding at 4.2 bar. No leaks. Nice work.', 'ok');
        })],
      };
      return [
        perimeterStep(s),
        { text: 'Locate the source of the leak', hint: 'Walk to the bubbling crack and hold E to inspect.', targets: [tgt(Object.assign(surf(s.x, s.z), { tool: 'hand', time: 1.5, label: 'Inspect leak', r: 2.2 }))],
          exit: () => G.UI.toast('Water is coming up under pressure: a burst main, not a drain. Isolate it first.', 'info', 5) },
        { text: 'Shut off the water main at the valve box', hint: 'Equip the Pipe Wrench and hold Left Mouse at the valve.', targets: [valveT('Close valve', 2.5, (mm) => { mm.flags.flow = false; G.UI.toast('Supply isolated. Flow stopped.', 'ok'); })] },
        { text: 'Break open the asphalt over the leak', hint: 'Jackhammer (fast) or Pickaxe (slow).',
          targets: [-1.3, 1.3].map((o) => tgt(Object.assign(surf(s.x + along[0] * o, s.z + along[1] * o), { tool: ['jackhammer', 'pickaxe'], time: { jackhammer: 2, pickaxe: 5 }, label: 'Break asphalt', fx: 'asphalt' }))),
          exit: (mm) => {
            Sx().open(s, { depth: 2.3, floor: 'mud' }); Sx().setWater(s, s.floorY + 1.4);
            hideObj(m.p.crack); m.p.puddle.scale.multiplyScalar(0.6);
            m.p.pipe = PR().pipe(s, true);
            m.p.mud = [pit(s, -0.5, 0.35), pit(s, 0.5, -0.35)].map((p) => PR().debris(s, p.x, p.z, 0.9));
            G.Audio.play('splash', { x: s.x, y: 0, z: s.z }, 1);
            if (G.S.level >= 2 && Math.random() < 0.55) {
              const tun = PR().tunnel(s, s.axis === 'x' ? 'n' : 'w', 0, false); tun.scale.setScalar(0.45); tun.userData.y = s.floorY + 0.4;
              for (let i = 0; i < 3; i++) { const c = spawnCreatureAt(mm, tun, 'crawler', 0.6); c.aware = -i * 0.3; }
              mm.flags.crawlers = true;
            }
          } },
        { text: 'Pump the water out of the excavation', hint: 'Equip the Water Pump and hold Left Mouse at the edge.',
          targets: [tgt(Object.assign(surf(s.x + (s.axis === 'x' ? 0 : s.hx + 0.9), s.z + (s.axis === 'x' ? s.hz + 0.9 : 0)), { tool: 'pump', time: 6, label: 'Pump water', fx: 'water', onProgress: (mm, t, k) => Sx().setWater(s, U.lerp(s.floorY + 1.4, s.floorY, k)), onDone: () => Sx().setWater(s, null) }))] },
        { text: 'Climb down and dig the mud away from the pipe', hint: 'Shovel. Watch your back down there.',
          targets: () => m.p.mud.map((d) => tgt({ x: d.position.x, z: d.position.z, pit: true, tool: 'shovel', time: 2.2, label: 'Dig mud', fx: 'dust', onProgress: (mm, t, k) => d.scale.setScalar(Math.max(0.05, 1 - k)), onDone: () => hideObj(d) })),
          exit: () => Sx().setFloorKind(s, 'dirt') },
        { text: 'Unbolt the damaged pipe section', hint: 'Pipe Wrench. Release the torque meter inside the green band.', targets: () => tighten('Unbolt coupling', false),
          exit: () => { hideObj(m.p.pipe.userData.cracked); G.FX.burst('water', s.x, s.floorY + 0.5, s.z, 20); } },
        { text: 'Install the new pipe section', hint: 'Carry a Pipe Section from the truck and hold E at the gap.',
          targets: () => [tgt(Object.assign(pit(s, 0, 0), { tool: 'hand', mat: 'pipe', time: 3, label: 'Fit new section', onDone: () => { const n = Sx().mesh(new THREE.CylinderGeometry(0.175, 0.175, 0.95, 14), Sx().lam(0x2a6fb5), s.x, s.floorY + 0.45, s.z, s.group); n.rotation.copy(m.p.pipe.userData.main.rotation); } }))] },
        { text: 'Tighten the new couplings — watch the torque!', hint: 'Hold to build torque, release in the green band. Too much cracks the fitting.', targets: () => tighten('Tighten coupling', true) },
        test,
        fillStep(s, 2, s.surface - 0.12),
        compactStep(s, 1),
        asphaltStep(s),
      ];
    },
  };

  TYPES.cable = {
    goal: 'Make the live cable safe, splice it and restore power',
    title: 'Exposed Electrical Cable', icon: 'cable', level: 2, kind: 'road', pay: 1300, xp: 240, par: 540, tools: ['cones', 'flashlight', 'gloves', 'shovel', 'compactor', 'rake'], mats: { cable: 1, gravel: 3, asphalt: 1 },
    desc: ['A dangerous electrical cable has been exposed inside an excavation.', 'A contractor left a trench open. There\'s a cable in it. It\'s sparking. Children keep "checking on it".', 'Live 11kV feeder exposed after unauthorized digging. Sparks visible at night.'],
    info: () => ['Hazard: LIVE cable — keep your distance', 'Isolation: distribution cabinet on the sidewalk', 'PPE: Class 0 insulated gloves required', 'Backfill: sand bed + warning tape'],
    setup(m) {
      const s = m.site; Sx().prepare(s); Sx().open(s, { depth: 1.9, floor: 'sand' }); m.p = {};
      m.p.cable = PR().cable(s); m.p.cab = PR().cabinet(s);
      m.citizen = PR().citizen(s, s.cabinet.x + 1.2, s.cabinet.z + 1.2, s.x, s.z);
      m.citLine = U.pick(['My phone charges faster when I stand here. Is that bad?', 'The cat walked past and now the cat is very awake.', 'Please be careful, habibi. It goes "tzzt".']);
      m.flags.live = true;
    },
    steps(m) {
      const s = m.site, cp = m.p.cable.userData.pos;
      const edge = s.axis === 'x' ? surf(cp.x, s.z - s.hz - 0.9) : surf(s.x - s.hx - 0.9, cp.z);
      return [
        perimeterStep(s, true, 'Establish a safety perimeter with barriers'),
        { text: 'Identify the hazard from a safe distance', hint: 'Flashlight on the cable from the edge. Do NOT climb down yet.', targets: [tgt(Object.assign(edge, { tool: 'flashlight', time: 1.5, label: 'Assess hazard' }))],
          exit: () => G.UI.toast('Live LV feeder, outer sheath torn, conductor exposed. Isolate before touching.', 'warn', 5) },
        { text: 'Isolate the supply at the distribution cabinet', hint: 'Equip Insulated Gloves and hold Left Mouse at the cabinet.', targets: [tgt(Object.assign(surf(s.cabinet.x, s.cabinet.z), { tool: 'gloves', time: 2.5, label: 'Isolate supply', r: 1.6 }))],
          exit: (mm) => { mm.flags.live = false; m.p.cab.userData.led.material.color.setHex(0xff2a1a); G.Audio.play('click'); G.UI.toast('Supply isolated and locked out. Cable is dead.', 'ok'); } },
        { text: 'Climb down and splice the damaged cable', hint: 'Insulated Gloves + a Cable Repair Kit.', targets: [tgt({ x: cp.x, z: cp.z, pit: true, tool: 'gloves', mat: 'cable', time: 4, label: 'Splice & sleeve', onDone: () => { m.p.cable.userData.core.material = Sx().lam(0xe05a1a); m.p.cable.userData.core.scale.set(1.4, 1.4, 1.4); } })] },
        fillStep(s, 1, s.floorY + 0.45, 'sand', 'Lay a protective sand bed and warning tape (1 bag)'),
        { text: 'Restore power at the cabinet', hint: 'Gloves on. Make sure nobody is in the trench.', targets: [tgt(Object.assign(surf(s.cabinet.x, s.cabinet.z), { tool: 'gloves', time: 1.5, label: 'Re-energize', r: 1.6 }))],
          exit: (mm) => { m.p.cab.userData.led.material.color.setHex(0x22ff44); G.UI.toast('Feeder re-energized. Splice holding.', 'ok'); } },
        fillStep(s, 2, s.surface - 0.12),
        compactStep(s, 1),
        asphaltStep(s),
      ];
    },
  };

  TYPES.structural = {
    goal: 'Stabilise the excavation walls and pour a new footing',
    title: 'Unstable Excavation', icon: 'structure', level: 3, kind: 'lot', pay: 1750, xp: 320, par: 600, tools: ['cones', 'flashlight', 'tape', 'shovel', 'welder'], mats: { timber: 4, concrete: 3 },
    desc: ['A construction site has been abandoned, leaving an unstable excavation.', 'Developer went bankrupt mid-dig. The hole is now slowly eating the sidewalk.', 'Neighbours report the excavation walls "breathing". Probably soil movement. Probably.'],
    info: () => ['Depth: ~3.5 m, unsupported walls', 'Hazard: wall collapse while unsupported', 'Materials: timber shoring, concrete', 'Tools: welding kit for steel walers'],
    setup(m) {
      const s = m.site; Sx().prepare(s); Sx().open(s, { depth: 3.6, floor: 'sand' }); m.p = {};
      m.p.cracks = [[s.x - s.hx * 0.4, s.z - s.hz + 0.02, 0], [s.x + s.hx - 0.02, s.z + s.hz * 0.2, -Math.PI / 2], [s.x + s.hx * 0.3, s.z + s.hz - 0.02, Math.PI]].map(([x, z, ry]) => ({ x, z, ry, m: PR().crack(s, x, s.floorY + 1.8, z, ry) }));
      m.p.debris = [pit(s, -0.4, 0.3), pit(s, 0.45, -0.25)].map((p) => PR().debris(s, p.x, p.z, 1.4));
      m.flags.supported = false; m.hazT = 9;
    },
    steps(m) {
      const s = m.site;
      const inward = (c) => ({ x: c.x + Math.sin(c.ry) * 0.9, z: c.z + Math.cos(c.ry) * 0.9, pit: true });
      const shores = [[-0.6, -1, 0], [0.6, -1, 0], [-0.6, 1, Math.PI], [0.6, 1, Math.PI]].map(([a, b, ry]) => ({ x: s.x + a * s.hx, z: s.z + b * (s.hz - 0.35), ry }));
      return [
        perimeterStep(s, true, 'Fence off the excavation with barriers'),
        { text: 'Climb down and inspect the damaged walls', hint: 'Flashlight at each crack. Be quick — the walls are not supported.', targets: m.p.cracks.map((c) => tgt(Object.assign(inward(c), { tool: 'flashlight', time: 1.5, label: 'Inspect crack' }))) },
        { text: 'Probe the soil to identify the unstable layer', hint: 'Measuring Tape (soil probe) at both markers.', targets: [pit(s, -0.5, 0), pit(s, 0.5, 0)].map((p) => tgt(Object.assign(p, { tool: 'tape', time: 1.5, label: 'Probe soil' }))),
          exit: () => G.UI.toast('Loose sandy fill (1.5 m) over soft clay. Shoring required before anything else.', 'info', 5) },
        { text: 'Clear the collapsed soil', hint: 'Shovel.', targets: m.p.debris.map((d) => tgt({ x: d.position.x, z: d.position.z, pit: true, tool: 'shovel', time: 2.6, label: 'Clear soil', fx: 'dust', onProgress: (mm, t, k) => d.scale.setScalar(Math.max(0.05, 1 - k)), onDone: () => hideObj(d) })) },
        { text: 'Install temporary timber shoring (4 supports)', hint: 'Carry Timber Supports; hold E at each wall marker.',
          targets: shores.map((p) => tgt({ x: p.x, z: p.z, pit: true, tool: 'hand', mat: 'timber', time: 2.4, label: 'Install shoring', onDone: () => PR().timber(s, p.x, p.z, p.ry) })),
          exit: (mm) => { mm.flags.supported = true; G.UI.toast('Walls shored. Collapse risk controlled.', 'ok'); } },
        { text: 'Weld steel walers across the shoring', hint: 'Welding Kit. Hold Left Mouse at each joint.',
          targets: [-1, 1].map((b) => tgt(Object.assign(pit(s, 0, b * 0.75), { tool: 'welder', time: 3.4, label: 'Weld waler', fx: 'weld', onDone: () => PR().steel(s, s.x, s.z + b * (s.hz - 0.5), 0, s.hx * 2 - 0.3) }))) },
        { text: 'Pour the concrete footing (3 bags)', hint: 'Carry concrete. Hold E to pour, release in the green band.',
          targets: [tgt(Object.assign(pit(s, 0, 0), { tool: 'hand', mat: 'concrete', n: 3, timing: true, label: 'Pour concrete', fx: 'concrete', anyY: true, r: 2.4, onDone: (mm, t) => PR().footing(s, t.done / t.n) }))] },
        { text: 'Final stability check', hint: 'Measuring Tape at the edge.', targets: [tgt(Object.assign(surf(s.x + s.hx + 0.9, s.z), { tool: 'tape', time: 1.5, label: 'Check movement' }))] },
      ];
    },
    finish(m) { /* the lot stays excavated but secured */ },
  };

  TYPES.noise = {
    goal: 'Find the source of the noises and seal whatever is down there',
    title: 'Strange Noises Beneath the Road', icon: 'noise', level: 1, kind: 'road', monster: true, pay: 1500, xp: 280, par: 600, tools: ['cones', 'pickaxe', 'flashlight', 'shovel', 'compactor', 'rake'], mats: { concrete: 2, gravel: 2, asphalt: 1, flare: 1 },
    desc: ['Residents report strange noises coming from beneath a road.', 'Knocking from under the asphalt, every night after Maghrib. Caller insists the road "knocked back".', 'Multiple reports of scratching under the street. A cat refuses to cross it.'],
    info: () => ['Possible cause: void / old service tunnel', 'Caller note: "It knocks back."', 'Previous crew report: [missing]', 'Recommended: flashlight, flares'],
    setup(m) {
      const s = m.site; Sx().prepare(s); m.p = {};
      m.p.crack = PR().roadCrack(s, s.x, s.z, 2.2);
      m.citizen = PR().citizen(s, s.valve.x - 1, s.valve.z + 0.5, s.x, s.z);
      m.citLine = U.pick(['Every night it knocks three times. I knock back. Now it knocks FOUR times.', 'My grandmother says don\'t dig after Maghrib. I am just saying what she says.', 'Yesterday a man from the water company came. Then his truck left. Without him.']);
      m.dread = 0.8;
    },
    steps(m) {
      const s = m.site, along = s.axis === 'x' ? [1, 0] : [0, 1];
      const wall = s.axis === 'x' ? 'e' : 's';
      const hide = () => m.hafar && m.hafar.state === 'hide';
      return [
        perimeterStep(s),
        { text: 'Listen at the crack', hint: 'Hold E at the crack.', targets: [tgt(Object.assign(surf(s.x, s.z), { tool: 'hand', time: 2, label: 'Listen', r: 2 }))],
          exit: () => { G.Audio.play('knock', { x: s.x, y: -1, z: s.z }, 1); setTimeout(() => { G.Audio.play('rumble', null, 0.8); G.Game.shake(0.4); }, 1300); G.UI.toast('...something knocked back.', 'warn', 4); } },
        { text: 'Break open the road surface', hint: 'Jackhammer or Pickaxe. Loud tools travel far underground.',
          targets: [-1.2, 1.2].map((o) => tgt(Object.assign(surf(s.x + along[0] * o, s.z + along[1] * o), { tool: ['jackhammer', 'pickaxe'], time: { jackhammer: 2, pickaxe: 4.5 }, label: 'Break asphalt', fx: 'asphalt' }))),
          exit: (mm) => {
            Sx().open(s, { depth: 2.6, floor: 'dirt' }); hideObj(m.p.crack);
            m.p.tunnel = PR().tunnel(s, wall, 0);
            PR().helmet(s, s.x - s.hx * 0.4, s.z + s.hz * 0.3); PR().note(s, s.x - s.hx + 0.03, s.floorY + 1.5, s.z - s.hz * 0.4, Math.PI / 2);
            m.hafar = spawnCreatureAt(mm, m.p.tunnel, 'hafar', 1.6);
            for (let i = 0; i < 2; i++) { const c = spawnCreatureAt(mm, m.p.tunnel, 'crawler', 0.8); c.aware = -0.5 - i * 0.4; }
            G.Audio.play('rumble', null, 0.6);
          } },
        { text: 'Climb down and inspect the tunnel', hint: 'Flashlight. The note on the wall is worth reading (E).',
          targets: () => [tgt(Object.assign({ x: m.p.tunnel.userData.mouth.x, z: m.p.tunnel.userData.mouth.z, pit: true }, { tool: 'flashlight', time: 2.5, label: 'Inspect tunnel' }))],
          exit: (mm) => { if (m.hafar && m.hafar.state === 'dormant') m.hafar.wake = true; G.Creatures.wakeAll(); G.UI.radio('Dispatch', 'Unit 07, your signal is... breaking... what is that sound?'); } },
        { text: 'Drive the creature back into its tunnel', hint: 'It hates light: keep the Flashlight on it. Throw a flare with G. Get out of the pit if you must.',
          check: () => m.hafar && m.hafar.retreats >= 1 && hide(), targets: [] },
        { text: 'Seal the tunnel with concrete (2 bags) — before it comes back', hint: 'Carry concrete. Hold E at the tunnel; release in the green band.',
          targets: () => [tgt(Object.assign({ x: m.p.tunnel.userData.mouth.x, z: m.p.tunnel.userData.mouth.z, pit: true }, { tool: 'hand', mat: 'concrete', n: 2, timing: true, label: 'Pour concrete', fx: 'concrete', onDone: (mm, t) => { PR().seal(m.p.tunnel, t.done / t.n); } }))],
          exit: (mm) => { for (const c of mm.creatures) { c.sealed = true; if (c.state !== 'hide' && c.type === 'hafar') { c.state = 'retreat'; } } mm.dread = 0; G.Audio.play('rumble', null, 1); G.Game.shake(0.6); G.UI.radio('Dispatch', 'Unit 07, you\'re back. We lost you for a minute. Everything... fine down there?'); } },
        fillStep(s, 2, s.surface - 0.12),
        compactStep(s, 1),
        asphaltStep(s),
      ];
    },
  };

  TYPES.nest = {
    goal: 'Find the missing watchman and seal both tunnels',
    title: 'Missing Night Watchman', icon: 'nest', level: 4, kind: 'lot', monster: true, boss: true, pay: 3200, xp: 520, par: 720, tools: ['cones', 'flashlight', 'shovel'], mats: { concrete: 4, flare: 3, medkit: 1 },
    desc: ['A night watchman at an abandoned excavation stopped answering his radio. Police asked for an engineer "who knows holes".', 'Deep noises from an abandoned construction pit. The watchman\'s cabin door is open. His tea is still warm.'],
    info: () => ['PRIORITY: life safety', 'Two old service tunnels intersect this pit', 'Previous crew: refused to go back', 'Bring: concrete (4), flares, first-aid'],
    setup(m) {
      const s = m.site; Sx().prepare(s); Sx().open(s, { depth: 3.6, floor: 'dirt' }); m.p = {};
      m.p.tA = PR().tunnel(s, 'n', -s.hx * 0.4); m.p.tB = PR().tunnel(s, 'e', 0);
      m.p.helmet = PR().helmet(s, s.x + s.hx * 0.3, s.z + s.hz * 0.35);
      PR().note(s, s.x - s.hx + 0.03, s.floorY + 1.6, s.z + s.hz * 0.3, Math.PI / 2);
      m.dread = 1;
    },
    steps(m) {
      const s = m.site, mouth = (t) => ({ x: t.userData.mouth.x, z: t.userData.mouth.z, pit: true });
      const boss = () => m.boss;
      return [
        perimeterStep(s, true, 'Fence off the excavation with barriers'),
        { text: 'Find the watchman\'s last position', hint: 'Climb down. Hold E at the helmet.', targets: [tgt(Object.assign({ x: m.p.helmet.position.x, z: m.p.helmet.position.z, pit: true }, { tool: 'hand', time: 1.5, label: 'Examine helmet' }))],
          exit: (mm) => {
            G.UI.toast('Watchman Saeed\'s helmet. Scratches on it. His radio is still on — only static.', 'warn', 6);
            mm.boss = spawnCreatureAt(mm, m.p.tA, 'boss', 1.8);
            for (let i = 0; i < 3; i++) { const c = spawnCreatureAt(mm, m.p.tB, 'crawler', 0.8); c.aware = -0.3 * i; }
          } },
        { text: 'Inspect both tunnels', hint: 'Flashlight at each tunnel mouth.', targets: [m.p.tA, m.p.tB].map((t) => tgt(Object.assign(mouth(t), { tool: 'flashlight', time: 2, label: 'Inspect tunnel' }))),
          exit: () => { G.Creatures.wakeAll(); G.Audio.play('rumble', null, 1.2); G.Game.shake(0.8); G.UI.radio('Dispatch', 'Unit 07... the seismograph at the depot just moved. Get out of there.'); } },
        { text: 'Drive the Matriarch back into her tunnel', hint: 'Flashlight + flares (G). She is much tougher. Heal with H.', check: () => boss() && boss().retreats >= 1 && boss().state === 'hide', targets: [] },
        { text: 'Seal the first tunnel (2 bags) — quickly', hint: 'Hold E at the tunnel, release in the green band.',
          targets: () => [tgt(Object.assign(mouth(m.p.tA), { tool: 'hand', mat: 'concrete', n: 2, timing: true, label: 'Pour concrete', fx: 'concrete', onDone: (mm, t) => PR().seal(m.p.tA, t.done / t.n) }))],
          exit: (mm) => {
            const b = boss(), u = m.p.tB.userData;
            b.home = { x: u.mouth.x, z: u.mouth.z, y: s.floorY }; b.hide = { x: u.x - u.inward.x * 1.8, z: u.z - u.inward.z * 1.8 };
            if (b.state === 'hide') { b.t = 0; b.hideT = 5; }
            G.Audio.play('screech', { x: u.x, y: s.floorY, z: u.z }, 1, { k: 0.5 }); G.UI.toast('She\'s moving through the other tunnel!', 'warn', 4);
          } },
        { text: 'Drive her back again', hint: 'Light. Flares. Keep moving.', check: () => boss() && boss().retreats >= 2 && boss().state === 'hide', targets: [] },
        { text: 'Seal the second tunnel (2 bags)', hint: 'Hold E at the tunnel.',
          targets: () => [tgt(Object.assign(mouth(m.p.tB), { tool: 'hand', mat: 'concrete', n: 2, timing: true, label: 'Pour concrete', fx: 'concrete', onDone: (mm, t) => PR().seal(m.p.tB, t.done / t.n) }))],
          exit: (mm) => { for (const c of mm.creatures) { c.sealed = true; if (c.state !== 'hide') c.state = 'retreat'; } mm.dread = 0; G.Audio.play('rumble', null, 1.5); G.Game.shake(1); G.UI.radio('Dispatch', 'Seismograph is flat. Police found Saeed asleep in his cousin\'s car. He says he "heard singing". Come home, Unit 07.'); } },
      ];
    },
  };

  // ---------------- dispatch ----------------
  const PRI = [['Low', 1.0, '#5aa469'], ['Medium', 1.12, '#e0a526'], ['High', 1.28, '#e2672b'], ['Critical', 1.5, '#d23a2a']];
  M.PRI = PRI;
  M.available = () => Object.keys(TYPES).filter((k) => TYPES[k].level <= G.S.level);
  M.makeReport = (forceType) => {
    const busy = new Set([...M.pending.map((r) => r.site.id), M.active && M.active.site.id].filter(Boolean));
    let types = M.available();
    if (G.S.level >= 4 && M.pending.concat(M.active ? [M.active.r] : []).some((r) => r.type === 'nest')) types = types.filter((t) => t !== 'nest');
    const type = forceType || U.pick(types.flatMap((t) => (G.S.history.filter((h) => h.type === t).length ? [t] : [t, t, t])));
    const T = TYPES[type];
    const sites = G.World.sites.filter((s) => s.kind === T.kind && !busy.has(s.id) && !s.open);
    if (!sites.length) return null;
    const site = forceType === 'collapse' && !busy.has('S1') ? G.World.sites.find((s) => s.id === 'S1') : U.pick(sites);
    const pri = T.boss ? 3 : type === 'cable' ? U.pick([2, 3]) : U.pick([0, 1, 1, 2]);
    G.S.seq++;
    const r = {
      no: 'HF-' + String(G.S.seq).padStart(4, '0'), type, site, pri, time: G.S.clock, title: T.title, desc: U.pick(T.desc), info: T.info(),
      pay: Math.round((T.pay * PRI[pri][1]) / 10) * 10, xp: T.xp, par: T.par, tools: T.tools, mats: T.mats, isNew: true,
    };
    M.pending.push(r);
    G.Audio.play('notify', null, 0.6);
    G.UI.toast(G.t('New report {no}: {title} — {pri} priority', { no: r.no, title: G.t(r.title), pri: G.t(PRI[pri][0]) }), 'report', 5);
    G.UI.refresh();
    return r;
  };

  M.accept = (r) => {
    if (M.active) { G.UI.toast('Finish or abandon your current work order first.', 'warn'); return; }
    M.pending = M.pending.filter((x) => x !== r);
    const T = TYPES[r.type];
    const m = (M.active = { r, T, site: r.site, steps: [], i: 0, flags: {}, objs: [], cols: [], creatures: [], ev: { q: [], safety: 0, dmg: 0, used: 0, notes: [] }, ideal: Object.assign({}, T.mats), t0: G.realTime, dread: 0, complete: false, arrived: false });
    delete m.ideal.flare; delete m.ideal.medkit;
    T.setup(m);
    m.steps = T.steps(m);
    M.enterStep(m);
    G.UI.radio('Dispatch', G.t('Unit 07, work order {no} is yours: {title} on {street}. Route is on your map.', { no: r.no, title: G.lang === 'ar' ? G.t(r.title) : r.title.toLowerCase(), street: G.place(r.site.street) }));
    G.UI.refresh();
  };
  M.enterStep = (m) => {
    const st = m.steps[m.i]; if (!st) return;
    if (typeof st.targets === 'function') st.targets = st.targets();
    if (st.enter) st.enter(m);
  };
  M.abandon = () => {
    const m = M.active; if (!m) return;
    cleanup(m, false);
    M.active = null; G.S.rep = Math.max(0, G.S.rep - 5);
    m.r.isNew = false; M.pending.unshift(m.r);
    G.UI.toast('Work order returned to the queue. Reputation −5.', 'warn'); G.UI.refresh();
  };
  function cleanup(m, patched) {
    for (const c of m.creatures) { G.World.scene.remove(c.mesh); c.gone = true; }
    G.Creatures.list = G.Creatures.list.filter((c) => !m.creatures.includes(c));
    for (const c of m.cols) c.off = true;
    const s = m.site;
    if (m.T.kind === 'lot' && patched) { Sx().close(s, false); }
    else Sx().close(s, patched);
    G.Audio.loop('site', null, false);
    G.Audio.loop('tool', null, false);
  }

  M.event = (type, d) => {
    const m = M.active; if (!m) return;
    const near = Math.hypot(G.Player.x - m.site.x, G.Player.z - m.site.z) < 40;
    if (type === 'hurt' && near) {
      const pen = { fall: 12, monster: 5, shock: 25, collapse: 10 }[d.kind] || 4;
      m.ev.safety += pen;
      if (d.kind === 'fall') m.ev.notes.push('Fell into the excavation');
      if (d.kind === 'shock') m.ev.notes.push('Electric shock — worked near a live cable');
    }
    if (type === 'crash') { m.ev.dmg += 1; m.ev.notes.push(G.t('Vehicle collision at {v} km/h', { v: Math.round(d.speed * 3.6) })); }
    if (type === 'truckpit') { m.ev.dmg += 3; m.ev.notes.push('Drove the truck into the excavation'); }
    if (type === 'emerge' && d.c.type === 'hafar' && !m.flags.seenMonster) { m.flags.seenMonster = true; G.UI.toast(d.c.boss ? 'THE MATRIARCH' : 'Something is coming out of the tunnel.', 'danger', 4); }
    if (type === 'retreat' && d.c.type === 'hafar') G.UI.toast(d.c.boss ? 'She retreats into the dark... for now.' : 'It crawled back into the tunnel. Seal it — now!', 'ok', 4);
  };

  // ---------------- interaction engine ----------------
  const reqTools = (t) => (t.tool === 'hand' ? [] : Array.isArray(t.tool) ? t.tool : [t.tool]);
  const toolName = (id) => G.t(G.Items.TOOLS[id] ? G.Items.TOOLS[id].name : id);
  const orList = (a) => a.map(toolName).join(' ' + G.t('or') + ' ');
  function targetY(m, t) { return t.pit ? m.site.floorY : t.y; }
  M.targetsFor = (m) => { const st = m.steps[m.i]; return st && Array.isArray(st.targets) ? st.targets.filter((t) => t.done < t.n) : []; };

  let cur = null, useCycle = 0, attackT = 0, hitDone = false, wrongCd = 0, shockCd = 0, citSaid = false;
  M.update = (dt) => {
    const m = M.active, P = G.Player;
    M.toolNoise = U.damp(M.toolNoise, 0, 3, dt);
    G.Markers.show([]);
    P.using = false;
    wrongCd -= dt; shockCd -= dt;
    // melee swing (shovel/pickaxe/wrench) — works with or without a mission
    if (attackT > 0) {
      attackT -= dt; P.using = true; P.useAnim = P.tool === 'shovel' ? 'dig' : 'swing'; P.useT += dt;
      if (!hitDone && attackT < 0.22) { hitDone = true; const d = G.Cam.dir, l = Math.hypot(d.x, d.z) || 1; const hit = G.Creatures.hit(P.x, P.z, d.x / l, d.z / l, G.Items.TOOLS[P.tool].melee || 1); G.Audio.play(hit ? 'hurt' : P.tool === 'pickaxe' ? 'pick' : 'shovel', null, 0.5); }
    }
    if (G.Creatures) G.Creatures.update(dt);
    if (!m) { cur = null; G.UI.prompt(null); stopToolLoop(); if (!P.inVehicle) handleMeleePress(); return; }
    // world-side mission behaviour
    siteBehaviour(m, dt);
    if (P.inVehicle || P.dead || P.climbing) { cur = null; G.UI.prompt(null); stopToolLoop(); M.metering = false; return; }
    const st = m.steps[m.i];
    if (!st) return;
    // advance check-only steps
    if (st.check && st.check(m) && M.targetsFor(m).length === 0) return nextStep(m);
    const list = M.targetsFor(m);
    // markers
    G.Markers.show(list.slice(0, 12).map((t) => ({ x: t.x, y: targetY(m, t), z: t.z, ok: toolOk(t), warn: !toolOk(t), r: t.r })));
    // choose target
    let best = null, bd = 1e9;
    for (const t of list) {
      const d = Math.hypot(P.x - t.x, P.z - t.z), dy = Math.abs(P.y - targetY(m, t));
      if (d < t.r && (t.anyY ? dy < 3 : dy < 1.3) && d < bd) { best = t; bd = d; }
    }
    if (best !== cur) { if (cur) cur.prog = cur.timing ? 0 : cur.prog; cur = best; M.metering = false; M.meter = 0; }
    if (!cur) { G.UI.prompt(st.check ? null : null); stopToolLoop(); handleMeleePress(); return; }
    const t = cur, hand = t.tool === 'hand', ok = toolOk(t), matOk = !t.mat || G.S.carry[t.mat] > 0;
    const key = hand ? 'E' : G.t('LMB');
    const label = `${G.t(t.label)}${t.n > 1 ? ` (${t.done + 1}/${t.n})` : ''}`;
    if (!ok) {
      const need = reqTools(t);
      const owned = need.filter((x) => G.S.owned[x]);
      const inBelt = need.filter((x) => G.S.belt.includes(x));
      G.UI.prompt(label, inBelt.length ? G.t('Equip {t} ({k})', { t: orList(need), k: inBelt.map((x) => G.S.belt.indexOf(x) + 1).join('/') }) : owned.length ? G.t('Get the {t} from the truck', { t: orList(owned) }) : G.t('Requires {t} — buy it at the depot', { t: orList(need) }), 'warn');
      if (G.mouse.pressed && wrongCd < 0) { wrongCd = 1; G.Audio.play('fail', null, 0.3); }
      stopToolLoop(); handleMeleePress(); return;
    }
    if (!matOk) { G.UI.prompt(label, G.t('Need 1× {m} — take it from the truck (rear, E)', { m: G.t(G.Items.MATS[t.mat].name) }), 'warn'); stopToolLoop(); return; }
    const holding = hand ? !!G.keys.KeyE : G.mouse.down;
    const tool = G.Items.TOOLS[P.tool];
    if (t.timing) {
      G.UI.prompt(label, G.t(t.mat === 'concrete' ? 'Hold {k} to build flow, release in the green band' : 'Hold {k} to build torque, release in the green band', { k: key }), 'ok');
      if (holding) {
        M.metering = true; M.meter += dt / 1.5; P.using = true; P.useAnim = hand ? 'hands' : tool.anim; P.useT += dt;
        if (Math.random() < dt * 8) G.Audio.play(t.mat === 'concrete' ? 'pour' : 'ratchet', null, 0.3);
        if (t.fx && Math.random() < dt * 20) G.FX.burst(t.fx, t.x, targetY(m, t) + 0.3, t.z, 2);
        if (M.meter > 1.12) release(m, t);
      } else if (M.metering) release(m, t);
      return;
    }
    const time = typeof t.time === 'object' ? t.time[P.tool] || 3 : t.time;
    G.UI.prompt(label, G.t('Hold {k}', { k: key }) + (hand || !tool ? '' : ' — ' + G.t(tool.name)), 'ok', t.prog);
    if (holding) {
      P.using = true; P.useAnim = hand ? 'hands' : tool.anim; P.useT += dt;
      t.prog += dt / time;
      M.toolNoise = Math.max(M.toolNoise, hand ? 0.05 : tool.noise);
      if (!hand && tool.loop) G.Audio.loop('tool', tool.loop, true, { x: t.x, y: targetY(m, t), z: t.z }, 0.55);
      useCycle -= dt;
      if (useCycle <= 0) {
        useCycle = { dig: 0.9, swing: 1.0, rake: 1.0, measure: 1.4, place: 0.8, twist: 0.7, hands: 0.9, aim: 2 }[hand ? 'hands' : tool.anim] || 0.6;
        const snd = hand ? (t.mat ? 'pour' : 'shovel') : tool.sound;
        if (snd) setTimeout(() => G.Audio.play(snd, { x: t.x, y: targetY(m, t) + 0.5, z: t.z }, 0.7), (tool && tool.anim === 'swing') ? 620 : 0);
        if (t.fx) G.FX.burst(t.fx, t.x, targetY(m, t) + 0.25, t.z, t.fx === 'weld' ? 4 : 10);
      }
      if (t.fx === 'weld' && Math.random() < 0.6) G.FX.burst('weld', t.x, targetY(m, t) + 1.4, t.z, 2);
      if (P.tool === 'jackhammer' && Math.random() < 0.5) { G.FX.burst(t.fx || 'dust', t.x, targetY(m, t) + 0.1, t.z, 2); G.Game.shake(0.05); }
      if (t.onProgress) t.onProgress(m, t, (t.done + t.prog) / t.n);
      if (t.prog >= 1) unitDone(m, t, 100);
    } else { stopToolLoop(); useCycle = 0; }
  };
  M.curHand = () => !!(cur && cur.tool === 'hand');
  function toolOk(t) { if (t.tool === 'hand') return true; return reqTools(t).includes(G.Player.tool); }
  function handleMeleePress() {
    const P = G.Player, tl = G.Items.TOOLS[P.tool];
    if (G.mouse.pressed && tl && tl.melee && attackT <= 0) { attackT = 0.55; hitDone = false; P.useT = 0; }
  }
  function stopToolLoop() { G.Audio.loop('tool', null, false); }
  function release(m, t) {
    const v = M.meter; M.metering = false; M.meter = 0;
    let q = 0;
    if (v >= 0.62 && v <= 0.84) q = 100; else if ((v >= 0.5 && v < 0.62) || (v > 0.84 && v <= 0.93)) q = 78;
    if (q) { G.UI.toast(q === 100 ? 'Perfect!' : 'Acceptable.', q === 100 ? 'ok' : 'info', 1.5); unitDone(m, t, q); return; }
    if (v < 0.5) { G.UI.toast(t.mat === 'concrete' ? 'Too little — keep pouring.' : 'Too loose — try again.', 'info', 1.5); return; }
    // overdone
    G.Audio.play('fail');
    if (t.mat) { G.S.carry[t.mat]--; m.ev.used++; G.UI.toast('Spilled! A whole bag wasted.', 'warn', 2.5); G.FX.burst('concrete', t.x, targetY(m, t) + 0.3, t.z, 30); }
    else { m.ev.dmg += 1; m.ev.notes.push('Over-torqued a fitting'); G.UI.toast('Over-torqued! The fitting cracked — redo it.', 'warn', 2.5); G.Audio.play('pick'); }
    m.ev.q.push(40);
  }
  function unitDone(m, t, q) {
    t.prog = 0; t.done++; t.q = q;
    if (t.mat) { G.S.carry[t.mat]--; m.ev.used++; }
    m.ev.q.push(q);
    if (t.onDone) t.onDone(m, t);
    G.Audio.play('click', null, 0.6);
    stopToolLoop();
    if (t.onProgress) t.onProgress(m, t, t.done / t.n);
    const st = m.steps[m.i];
    if (M.targetsFor(m).length === 0 && (!st.check || st.check(m))) nextStep(m);
    G.UI.refresh();
  }
  function nextStep(m) {
    const st = m.steps[m.i];
    if (st && st.exit) st.exit(m);
    m.i++;
    cur = null;
    if (m.i >= m.steps.length) {
      m.complete = true; G.Audio.play('ok');
      G.UI.radio('Dispatch', 'Good work, Unit 07. Submit the work order from your tablet when ready (Tab).');
      G.UI.toast('All repair steps complete — submit the work order (Tab).', 'ok', 6);
    } else { G.Audio.play('ok', null, 0.4); M.enterStep(m); G.UI.toast(G.t('Next: {s}', { s: G.t(m.steps[m.i].text, m.steps[m.i].tp) }), 'step', 4); }
    G.UI.refresh();
  }

  // ---------------- per-mission world behaviour (hazards, ambience) ----------------
  function siteBehaviour(m, dt) {
    const s = m.site, P = G.Player, px = P.inVehicle ? G.Truck.x : P.x, pz = P.inVehicle ? G.Truck.z : P.z;
    const d = Math.hypot(px - s.x, pz - s.z);
    if (!m.arrived && d < 30) { m.arrived = true; G.UI.radio('Dispatch', U.pick(['On site, Unit 07. Park safe, beacon on, and unload what you need.', 'You\'re at the location. Remember: cones before anything else.', 'Arrived. Take what you need from the back of the truck.'])); }
    G.Truck.parkedAtSite = Math.hypot(G.Truck.x - s.x, G.Truck.z - s.z) < 30;
    // citizen
    if (m.citizen) {
      m.citizen.userData.arm.rotation.x = Math.sin(G.time * 3) * 0.6 - 0.6;
      const cd = Math.hypot(P.x - m.citizen.position.x, P.z - m.citizen.position.z);
      if (cd < 4 && !P.inVehicle && !m.citSaid) { m.citSaid = true; G.UI.radio('Resident', m.citLine); }
    }
    // work light at night
    s.workLightOn = !!s.group;
    const W = G.Game.workLight;
    if (s.group && s.lampPos) { W.position.copy(s.lampPos); W.target.position.set(s.x, s.floorY, s.z); W.target.updateMatrixWorld(); W.intensity = G.World.light.night > 0.3 ? 2.2 * (1 - m.dread * 0.6 * (Math.random() < 0.08 ? 1 : 0.4)) : 0; if (s.lampHead) s.lampHead.material.color.setHex(W.intensity > 0 ? 0xfff6dd : 0x555555); }
    else W.intensity = 0;
    // pipe: water bubbling up until isolated
    if (m.r.type === 'pipe') {
      if (m.flags.flow) {
        if (!s.open) { if (m.p.puddle.scale.x < 6) m.p.puddle.scale.multiplyScalar(1 + dt * 0.01); if (Math.random() < dt * 12) G.FX.burst('water', s.x, 0.1, s.z, 2); }
        else if (m.flags.leakAt != null && Math.random() < dt * 20) G.FX.burst('water', s.x + (s.axis === 'z' ? (m.flags.leakAt ? 0.55 : -0.55) : 0), s.floorY + 0.5, s.z + (s.axis === 'x' ? (m.flags.leakAt ? 0.55 : -0.55) : 0), 3);
        G.Audio.loop('site', 'water', d < 40 && !s.open, { x: s.x, y: 0, z: s.z }, 0.5);
      } else G.Audio.loop('site', null, false);
    }
    // cable: sparks + buzz + shock hazard while live
    if (m.r.type === 'cable') {
      const cp = m.p.cable.userData.pos;
      if (m.flags.live) {
        if (Math.random() < dt * 3) { G.FX.burst('spark', cp.x, cp.y + 0.1, cp.z, 8); if (d < 25) G.Audio.play('click', { x: cp.x, y: cp.y, z: cp.z }, 0.5); }
        G.Audio.loop('site', 'buzz', d < 30, { x: cp.x, y: cp.y, z: cp.z }, 0.4);
        if (!P.inVehicle && Math.hypot(P.x - cp.x, P.z - cp.z) < 1.1 && Math.abs(P.y - cp.y) < 1.4 && shockCd < 0) {
          shockCd = 2.5; G.Audio.play('shock', null, 1); G.FX.burst('spark', P.x, P.y + 1, P.z, 30); P.hurt(22, cp, 'shock');
          G.UI.toast('ELECTRIC SHOCK! Isolate the supply before touching the cable.', 'danger', 4);
        }
      } else G.Audio.loop('site', null, false);
    }
    // structural: unsupported walls shed soil while you're inside
    if (m.r.type === 'structural' && !m.flags.supported && s.open && P.inPit && P.inPit()) {
      m.hazT -= dt;
      if (m.hazT < 2 && !m.hazWarn) { m.hazWarn = true; G.Audio.play('rumble', null, 0.7); G.Game.shake(0.25); G.UI.toast('The wall is shifting! Move away from the edges!', 'danger', 2); }
      if (m.hazT < 0) {
        m.hazT = U.rand(8, 13); m.hazWarn = false;
        const wx = s.x + U.rand(-s.hx, s.hx) * 0.8, wz = s.z + (Math.random() < 0.5 ? -1 : 1) * (s.hz - 0.5);
        for (let i = 0; i < 4; i++) G.FX.burst('dust', wx + U.rand(-1, 1), s.surface, wz, 12);
        G.Audio.play('crash', { x: wx, y: s.floorY, z: wz }, 0.5);
        if (Math.hypot(P.x - wx, P.z - wz) < 2.2) P.hurt(10, { x: wx, z: wz }, 'collapse');
      }
    }
  }
  M.dreadAt = (x, z) => { const m = M.active; if (!m || !m.dread) return 0; const d = Math.hypot(x - m.site.x, z - m.site.z); return m.dread * U.clamp(1 - (d - 12) / 55, 0, 1); };

  // ---------------- evaluation ----------------
  M.submit = () => {
    const m = M.active; if (!m || !m.complete) return null;
    const secs = G.realTime - m.t0;
    const quality = m.ev.q.length ? m.ev.q.reduce((a, b) => a + b, 0) / m.ev.q.length : 100;
    const time = U.clamp(100 - (Math.max(0, secs - m.r.par) / m.r.par) * 100, 25, 100);
    const ideal = Object.values(m.ideal).reduce((a, b) => a + b, 0);
    const materials = U.clamp((ideal / Math.max(ideal, m.ev.used)) * 100, 0, 100);
    const safety = U.clamp(100 - m.ev.safety, 0, 100);
    const damage = U.clamp(100 - m.ev.dmg * 14, 0, 100);
    const overall = quality * 0.3 + time * 0.15 + materials * 0.15 + safety * 0.25 + damage * 0.15;
    const grade = overall >= 92 ? 'S' : overall >= 80 ? 'A' : overall >= 65 ? 'B' : overall >= 50 ? 'C' : 'D';
    const pay = Math.round((m.r.pay * (0.55 + overall / 100 * 0.75)) / 10) * 10;
    const xp = Math.round(m.r.xp * (0.5 + overall / 100));
    const rep = Math.round(overall / 10);
    cleanup(m, true);
    if (m.T.finish) m.T.finish(m);
    G.S.money += pay; G.S.rep += rep; G.S.done++;
    const lvlUp = G.addXP(xp);
    G.S.history.push({ no: m.r.no, type: m.r.type, grade, pay });
    M.active = null;
    G.save();
    G.UI.refresh();
    return { r: m.r, secs, quality, time, materials, safety, damage, overall, grade, pay, xp, rep, lvlUp, notes: m.ev.notes, used: m.ev.used, ideal };
  };

  M.update0 = (dt) => {
    // dispatch: new reports over time (max 4 waiting)
    M.nextReport -= dt;
    if (M.nextReport < 0) { M.nextReport = U.rand(55, 95); if (M.pending.length < 4) M.makeReport(); }
  };
})();

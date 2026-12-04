// HAFRIYAT — tools, materials, shop & upgrades catalog (data-driven: add entries to extend)
(function () {
  const G = window.G;
  const I = (G.Items = {});
  // anim: how the engineer moves when using it. noise: how loud it is to things underground.
  I.TOOLS = {
    shovel:     { name: 'Shovel', desc: 'Remove dirt, mud and debris. Spread gravel. Also a decent whack.', price: 0, level: 1, anim: 'dig', noise: 0.35, sound: 'shovel', melee: 1, icon: 'M6 20l5-5M11 15l6-6 3 3-6 6zM4 22l3-3' },
    pickaxe:    { name: 'Pickaxe', desc: 'Break hard ground, old concrete and cracked asphalt (slowly).', price: 0, level: 1, anim: 'swing', noise: 0.5, sound: 'pick', melee: 1.6, icon: 'M3 8c5-5 13-5 18 0M12 5v17' },
    flashlight: { name: 'Flashlight', desc: 'Light up dark excavations. Things that live down there hate it.', price: 0, level: 1, anim: 'aim', noise: 0, sound: 'click', icon: 'M4 10h9l5-4v12l-5-4H4zM20 9l2-1M20 15l2 1' },
    tape:       { name: 'Measuring Tape', desc: 'Measure excavation dimensions, probe soil, verify levels.', price: 0, level: 1, anim: 'measure', noise: 0.02, sound: 'tape', icon: 'M4 6h12v12H4zM16 14h6v2h-6M10 12m-3 0a3 3 0 1 0 6 0a3 3 0 1 0 -6 0' },
    cones:      { name: 'Cones & Barriers', desc: 'Place a safety perimeter before work begins.', price: 0, level: 1, anim: 'place', noise: 0.02, sound: 'cone', icon: 'M12 3l6 17H6zM8 14h8M5 21h14' },
    compactor:  { name: 'Plate Compactor', desc: 'Compact backfill layers so the road does not sink again.', price: 0, level: 1, anim: 'push', noise: 0.8, sound: null, loop: 'compactor', icon: 'M4 18h16v3H4zM8 18V10h8v8M12 10L16 3' },
    rake:       { name: 'Asphalt Rake', desc: 'Spread and level hot asphalt for the final surface.', price: 0, level: 1, anim: 'rake', noise: 0.2, sound: 'rake', icon: 'M5 19L19 5M3 17l4 4M2 18l2 2M4 16l4 4' },
    jackhammer: { name: 'Jackhammer', desc: 'Breaks asphalt and concrete fast. Very loud. Things will hear it.', price: 900, level: 1, anim: 'jack', noise: 1, sound: null, loop: 'jack', icon: 'M9 2h6v4H9zM10 6h4v10h-4zM12 16v6M6 4h12' },
    wrench:     { name: 'Pipe Wrench', desc: 'Operate valves and tighten pipe couplings. Watch the torque.', price: 350, level: 2, anim: 'twist', noise: 0.15, sound: 'ratchet', melee: 1.2, icon: 'M14 4a4 4 0 0 0 5 5l-9 9-3-3 9-9zM5 19l2 2' },
    pump:       { name: 'Water Pump', desc: 'Drain flooded excavations.', price: 700, level: 2, anim: 'place', noise: 0.6, sound: null, loop: 'pump', icon: 'M4 10h10v10H4zM14 14h6v-6M9 10V6h4' },
    gloves:     { name: 'Insulated Gloves', desc: 'Class 0 dielectric gloves. Required for any work near live cables.', price: 450, level: 2, anim: 'hands', noise: 0.02, sound: 'click', icon: 'M7 21V11l-2-4 2-1 2 4V4h2v6V3h2v7V4h2v8l2-3 2 1-4 7v4z' },
    welder:     { name: 'Welding Kit', desc: 'Weld steel bracing and shoring frames.', price: 1300, level: 3, anim: 'weld', noise: 0.4, sound: null, loop: 'weld', icon: 'M3 21l7-7M10 14l4-4 4 4-4 4zM17 3l1 3 3 1-3 1-1 3-1-3-3-1 3-1z' },
  };
  I.MATS = {
    gravel:   { name: 'Gravel Bag', unit: 'bag', price: 35, color: '#9a968e', desc: 'Base course backfill.' },
    asphalt:  { name: 'Asphalt Mix', unit: 'bag', price: 60, color: '#2b2c30', desc: 'Hot-mix for road surfacing.' },
    concrete: { name: 'Concrete Bag', unit: 'bag', price: 45, color: '#c9c6bf', desc: 'Pour to seal, reinforce and set footings.' },
    pipe:     { name: 'Pipe Section', unit: 'pc', price: 120, color: '#2a6fb5', desc: 'DN150 PVC replacement section with couplings.' },
    cable:    { name: 'Cable Repair Kit', unit: 'kit', price: 140, color: '#e05a1a', desc: 'Resin splice kit + protective sleeve.' },
    timber:   { name: 'Timber Supports', unit: 'set', price: 70, color: '#a87a4a', desc: 'Temporary shoring struts.' },
    flare:    { name: 'Road Flare', unit: 'pc', price: 50, color: '#ff3b2f', desc: 'Throw with G. Burns bright red for 25s. Very unpopular underground.' },
    medkit:   { name: 'First-Aid Kit', unit: 'kit', price: 80, color: '#e8e8e8', desc: 'Press H to restore 50 health.' },
  };
  I.UPGRADES = {
    engine:  { name: 'Engine Tune', max: 3, cost: [600, 1200, 2000], desc: '+12% acceleration and top speed per level.' },
    storage: { name: 'Truck Storage Racks', max: 2, cost: [700, 1500], desc: 'Truck material capacity 30 → 45 → 60.' },
    belt:    { name: 'Tool Belt', max: 2, cost: [500, 1100], desc: 'Carry 4 → 5 → 6 tools at once.' },
    pack:    { name: 'Load Carrier Vest', max: 2, cost: [400, 900], desc: 'Carry 6 → 9 → 12 material units on foot.' },
    lights:  { name: 'LED Light Bar', max: 1, cost: [550], desc: 'Brighter headlights and a roof work-floodlight.' },
    bumper:  { name: 'Reinforced Bumper', max: 1, cost: [800], desc: 'Collisions no longer count as vehicle damage under 40 km/h.' },
  };
  I.truckCap = () => 30 + 15 * G.S.upg.storage;
  I.beltCap = () => 4 + G.S.upg.belt;
  I.packCap = () => 6 + 3 * G.S.upg.pack;
  I.count = (o) => Object.values(o).reduce((a, b) => a + b, 0);

  // --- 3D tool models (held in the right hand; origin at the grip) ---
  const mat = (c, e) => new THREE.MeshLambertMaterial({ color: c, emissive: e || 0 });
  const wood = mat(0x9a6b3c), steel = mat(0x8d9399), dark = mat(0x26282b), yellow = mat(0xf2b01e), orange = mat(0xff6a13), red = mat(0xc8261d), blue = mat(0x1f63b5);
  function m(geo, mt, x, y, z, rx, ry, rz) { const o = new THREE.Mesh(geo, mt); o.position.set(x || 0, y || 0, z || 0); o.rotation.set(rx || 0, ry || 0, rz || 0); o.castShadow = true; return o; }
  const B = (w, h, d) => new THREE.BoxGeometry(w, h, d), Cy = (r1, r2, h, s) => new THREE.CylinderGeometry(r1, r2, h, s || 8);
  I.model = (id) => {
    const g = new THREE.Group();
    switch (id) {
      case 'shovel': g.add(m(Cy(0.025, 0.025, 1.2), wood, 0, -0.35, 0), m(B(0.26, 0.32, 0.03), steel, 0, -1.05, 0.02, 0.2), m(B(0.16, 0.04, 0.04), dark, 0, 0.25, 0)); break;
      case 'pickaxe': g.add(m(Cy(0.03, 0.03, 0.9), wood, 0, -0.25, 0), m(B(0.7, 0.07, 0.07), steel, 0, -0.68, 0, 0, 0, 0), m(new THREE.ConeGeometry(0.04, 0.2, 6), steel, 0.42, -0.68, 0, 0, 0, -Math.PI / 2), m(new THREE.ConeGeometry(0.04, 0.2, 6), steel, -0.42, -0.68, 0, 0, 0, Math.PI / 2)); break;
      case 'flashlight': { g.add(m(Cy(0.04, 0.04, 0.26), dark, 0, 0, 0.08, Math.PI / 2), m(Cy(0.06, 0.045, 0.08), yellow, 0, 0, 0.23, Math.PI / 2)); const lens = m(Cy(0.055, 0.055, 0.01), new THREE.MeshBasicMaterial({ color: 0xfff6d8 }), 0, 0, 0.275, Math.PI / 2); g.add(lens); g.userData.lens = lens; break; }
      case 'tape': g.add(m(B(0.14, 0.14, 0.06), yellow, 0, 0, 0.05), m(B(0.25, 0.012, 0.03), mat(0xf7e34a), 0, -0.05, 0.18)); break;
      case 'cones': g.add(m(new THREE.ConeGeometry(0.16, 0.5, 10), orange, 0, -0.2, 0.15), m(Cy(0.165, 0.13, 0.08, 10), mat(0xffffff), 0, -0.2, 0.15)); break;
      case 'compactor': g.add(m(B(0.5, 0.12, 0.6), yellow, 0, -0.9, 0.55), m(B(0.35, 0.25, 0.3), dark, 0, -0.72, 0.55), m(Cy(0.02, 0.02, 0.9), dark, 0, -0.4, 0.3, 0.9)); break;
      case 'rake': g.add(m(Cy(0.022, 0.022, 1.5), wood, 0, -0.5, 0), m(B(0.55, 0.06, 0.08), steel, 0, -1.25, 0)); break;
      case 'jackhammer': g.add(m(B(0.5, 0.05, 0.05), dark, 0, 0, 0.1), m(Cy(0.09, 0.09, 0.55), red, 0, -0.3, 0.1), m(Cy(0.02, 0.02, 0.4), steel, 0, -0.75, 0.1)); break;
      case 'wrench': g.add(m(B(0.05, 0.45, 0.04), red, 0, -0.2, 0), m(B(0.14, 0.06, 0.05), steel, 0.03, -0.45, 0), m(B(0.04, 0.12, 0.05), steel, 0.08, -0.5, 0)); break;
      case 'pump': g.add(m(B(0.4, 0.3, 0.3), blue, 0, -0.3, 0.15), m(Cy(0.03, 0.03, 0.4), dark, 0.25, -0.3, 0.15, 0, 0, Math.PI / 2)); break;
      case 'gloves': break;
      case 'welder': { g.add(m(Cy(0.03, 0.03, 0.25), dark, 0, 0, 0.1, Math.PI / 2), m(Cy(0.01, 0.01, 0.12), steel, 0, -0.03, 0.27, Math.PI / 2.5)); const tip = m(new THREE.SphereGeometry(0.02, 6, 4), new THREE.MeshBasicMaterial({ color: 0x99ddff }), 0, -0.07, 0.33); g.add(tip); g.userData.tip = tip; break; }
    }
    return g;
  };
  // world props
  I.cone = () => {
    const g = new THREE.Group();
    g.add(m(B(0.42, 0.04, 0.42), dark, 0, 0.02, 0), m(new THREE.ConeGeometry(0.17, 0.62, 12), orange, 0, 0.34, 0), m(Cy(0.11, 0.135, 0.09, 12), mat(0xffffff, 0x444444), 0, 0.33, 0));
    return g;
  };
  I.barrier = () => {
    const g = new THREE.Group();
    const tex = G.World.ctex(64, 16, (c, w, h) => { for (let i = 0; i < 8; i++) { c.fillStyle = i % 2 ? '#fff' : '#d62020'; c.beginPath(); c.moveTo(i * 10 - 10, h); c.lineTo(i * 10, 0); c.lineTo(i * 10 + 10, 0); c.lineTo(i * 10, h); c.fill(); } });
    g.add(m(B(1.6, 0.28, 0.06), new THREE.MeshLambertMaterial({ map: tex, emissive: 0x331111 }), 0, 0.85, 0));
    for (const x of [-0.7, 0.7]) g.add(m(B(0.06, 1, 0.06), mat(0xdddddd), x, 0.5, 0), m(B(0.06, 0.04, 0.5), mat(0xdddddd), x, 0.02, 0));
    const blink = m(new THREE.SphereGeometry(0.06, 6, 4), new THREE.MeshBasicMaterial({ color: 0xffa500 }), 0.7, 1.05, 0); g.add(blink); g.userData.blink = blink;
    return g;
  };
  I.bag = (color) => { const g = new THREE.Group(); g.add(m(B(0.55, 0.22, 0.38), mat(new THREE.Color(color)), 0, 0.11, 0)); return g; };
})();

// HAFRIYAT — tools, materials, shop & upgrades catalog (data-driven: add entries to extend)
(function () {
  const G = window.G;
  const I = (G.Items = {});
  // anim: how the engineer moves when using it. noise: how loud it is to things underground.
  I.TOOLS = {
    shovel:     { name: 'Shovel', desc: 'Remove dirt, mud and debris. Spread gravel. Also a decent whack.', price: 0, level: 1, anim: 'dig', noise: 0.35, sound: 'shovel', melee: 1 },
    pickaxe:    { name: 'Pickaxe', desc: 'Break hard ground, old concrete and cracked asphalt (slowly).', price: 0, level: 1, anim: 'swing', noise: 0.5, sound: 'pick', melee: 1.6 },
    flashlight: { name: 'Flashlight', desc: 'Light up dark excavations. Things that live down there hate it.', price: 0, level: 1, anim: 'aim', noise: 0, sound: 'click' },
    tape:       { name: 'Measuring Tape', desc: 'Measure excavation dimensions, probe soil, verify levels.', price: 0, level: 1, anim: 'measure', noise: 0.02, sound: 'tape' },
    cones:      { name: 'Cones & Barriers', desc: 'Place a safety perimeter before work begins.', price: 0, level: 1, anim: 'place', noise: 0.02, sound: 'cone' },
    compactor:  { name: 'Plate Compactor', desc: 'Compact backfill layers so the road does not sink again.', price: 0, level: 1, anim: 'push', noise: 0.8, sound: null, loop: 'compactor' },
    rake:       { name: 'Asphalt Rake', desc: 'Spread and level hot asphalt for the final surface.', price: 0, level: 1, anim: 'rake', noise: 0.2, sound: 'rake' },
    jackhammer: { name: 'Jackhammer', desc: 'Breaks asphalt and concrete fast. Very loud. Things will hear it.', price: 900, level: 1, anim: 'jack', noise: 1, sound: null, loop: 'jack' },
    wrench:     { name: 'Pipe Wrench', desc: 'Operate valves and tighten pipe couplings. Watch the torque.', price: 350, level: 2, anim: 'twist', noise: 0.15, sound: 'ratchet', melee: 1.2 },
    pump:       { name: 'Water Pump', desc: 'Drain flooded excavations.', price: 700, level: 2, anim: 'place', noise: 0.6, sound: null, loop: 'pump' },
    gloves:     { name: 'Insulated Gloves', desc: 'Class 0 dielectric gloves. Required for any work near live cables.', price: 450, level: 2, anim: 'hands', noise: 0.02, sound: 'click' },
    welder:     { name: 'Welding Kit', desc: 'Weld steel bracing and shoring frames.', price: 1300, level: 3, anim: 'weld', noise: 0.4, sound: null, loop: 'weld' },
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
  // --- illustrated HUD / shop icons (48×48, full colour, dark outlines read on both the dark HUD and light panels) ---
  const OL = 'stroke-width="1.6" stroke-linejoin="round"';
  I.ICONS = {
    shovel: `<g transform="rotate(-38 24 24)"><path d="M19.5 2.5h9v3.5h-2v4h-5v-4h-2z" fill="#2b2f33"/><rect x="22" y="8" width="4" height="22" rx="1.5" fill="#c08a52" stroke="#4a2f17" ${OL}/><rect x="21" y="28" width="6" height="4" fill="#6b7378"/><path d="M15.5 31.5h17v7c0 5-4 8.5-8.5 9.5-4.5-1-8.5-4.5-8.5-9.5z" fill="#cfd6db" stroke="#3d4448" ${OL}/><path d="M18.5 34v4.5c0 2.5 2 4.6 4 5.6" fill="none" stroke="#fff" stroke-width="1.4" opacity=".7"/></g>`,
    pickaxe: `<rect x="21.8" y="13" width="4.6" height="32" rx="2" fill="#c08a52" stroke="#4a2f17" ${OL}/><path d="M3 18.5C11 8 37 8 45 18.5l-2.6 1.6C34 13 14 13 5.6 20.1z" fill="#c3cbd0" stroke="#3d4448" ${OL}/><rect x="19.5" y="9.5" width="9" height="8" rx="1.5" fill="#5f676c" stroke="#2b2f33" ${OL}/>`,
    flashlight: `<path d="M30 18 46 8v32L30 30z" fill="#ffe98a" opacity=".55"/><rect x="3" y="19" width="19" height="10" rx="3" fill="#2b2f33" stroke="#111" ${OL}/><rect x="9" y="21.5" width="5" height="5" rx="1.2" fill="#e0402c"/><path d="M21 16.5h9v15h-9z" fill="#f2b01e" stroke="#7a5608" ${OL}/><rect x="29" y="17.5" width="2.6" height="13" rx="1" fill="#fffbe0"/>`,
    tape: `<rect x="3" y="11" width="26" height="26" rx="7" fill="#f2b01e" stroke="#7a5608" ${OL}/><circle cx="16" cy="24" r="7" fill="#2b2f33"/><circle cx="16" cy="24" r="2.4" fill="#f2b01e"/><rect x="28" y="30.5" width="15" height="6" fill="#fff07a" stroke="#7a5608" ${OL}/><path d="M31 30.5v2.6M34 30.5v3.6M37 30.5v2.6M40 30.5v3.6" stroke="#4a2f17" stroke-width="1.2"/><rect x="42.5" y="28" width="2.6" height="11" rx="1" fill="#3d4448"/>`,
    cones: `<rect x="7" y="38.5" width="34" height="6" rx="2" fill="#2b2f33"/><path d="M24 3 35.5 39h-23z" fill="#ff6a13" stroke="#8a3200" ${OL}/><path d="M19.4 17.5h9.2l2 6.3H17.4z" fill="#fff"/><path d="M15.6 29.5h16.8l1.4 4.4H14.2z" fill="#fff"/>`,
    compactor: `<path d="M27 25 39.5 8.5" stroke="#2b2f33" stroke-width="3.4" stroke-linecap="round"/><path d="M35.5 6.5l8 4.6" stroke="#2b2f33" stroke-width="4" stroke-linecap="round"/><rect x="7" y="21" width="22" height="15" rx="2.5" fill="#f2b01e" stroke="#7a5608" ${OL}/><rect x="10.5" y="24.5" width="9" height="7" rx="1.2" fill="#2b2f33"/><circle cx="24.5" cy="28" r="2" fill="#7a5608"/><rect x="4" y="36" width="28" height="5" rx="1.2" fill="#4a5358" stroke="#2b2f33" ${OL}/><path d="M5 45h5M14 45h5M23 45h5" stroke="#c9a473" stroke-width="2" stroke-linecap="round"/>`,
    rake: `<path d="M39 4 23 30" stroke="#c08a52" stroke-width="3.6" stroke-linecap="round"/><path d="M39 4 23 30" stroke="#4a2f17" stroke-width=".8" opacity=".35"/><rect x="7" y="29" width="32" height="5" rx="1.5" fill="#9aa2a8" stroke="#3d4448" ${OL}/><path d="M10 34.5v7M15.5 34.5v7M21 34.5v7M26.5 34.5v7M32 34.5v7M37 34.5v7" stroke="#3d4448" stroke-width="2.4" stroke-linecap="round"/><path d="M5 45h38" stroke="#2b2c30" stroke-width="2.5" opacity=".5" stroke-linecap="round"/>`,
    jackhammer: `<rect x="6" y="3.5" width="36" height="6" rx="3" fill="#2b2f33"/><rect x="16.5" y="9" width="15" height="21" rx="3.5" fill="#d02b20" stroke="#5a0f0a" ${OL}/><path d="M19 14h10M19 18h10" stroke="#5a0f0a" stroke-width="1.6" opacity=".6"/><rect x="21" y="30" width="6" height="4" fill="#4a5358"/><path d="M22.3 34h3.4v8.5L24 46l-1.7-3.5z" fill="#d5dbe0" stroke="#3d4448" ${OL}/><path d="M13 44l-3 2M35 44l3 2M15 40l-4-.5M33 40l4-.5" stroke="#c9a473" stroke-width="2" stroke-linecap="round"/>`,
    wrench: `<g transform="rotate(32 24 24)"><rect x="21" y="17" width="6.5" height="29" rx="2.4" fill="#d02b20" stroke="#5a0f0a" ${OL}/><path d="M16 2.5h13v7h-8.2v5H16z" fill="#c3cbd0" stroke="#3d4448" ${OL}/><rect x="16" y="14" width="13" height="4.4" rx="1" fill="#9aa2a8" stroke="#3d4448" ${OL}/><rect x="18.5" y="19.5" width="11" height="3.6" rx="1.6" fill="#5f676c"/><path d="M19 7h6" stroke="#3d4448" stroke-width="1.2"/></g>`,
    pump: `<path d="M14 18v-5.5h9V18" fill="none" stroke="#2b2f33" stroke-width="2.8" stroke-linecap="round"/><rect x="5" y="17.5" width="25" height="19" rx="3.5" fill="#1f63b5" stroke="#0c2f5a" ${OL}/><circle cx="17.5" cy="27" r="6" fill="#cfe3f7" stroke="#0c2f5a" ${OL}/><path d="M17.5 23v8M13.5 27h8" stroke="#1f63b5" stroke-width="1.6"/><rect x="3" y="36.5" width="29" height="4.5" rx="1.5" fill="#2b2f33"/><path d="M30 24h6.5c3 0 4.5 1.6 4.5 4.5V35" fill="none" stroke="#2b2f33" stroke-width="3.2" stroke-linecap="round"/><path d="M41 38.5c-2.2 3-2.2 5 0 6.2 2.2-1.2 2.2-3.2 0-6.2z" fill="#4aa8ff" stroke="#0c2f5a" stroke-width="1"/>`,
    gloves: `<rect x="4.5" y="22" width="5.5" height="15" rx="2.75" fill="#ff7a1a" stroke="#7a3a08" ${OL} transform="rotate(-32 7.25 29.5)"/><rect x="13" y="10" width="5.5" height="20" rx="2.75" fill="#ff7a1a" stroke="#7a3a08" ${OL}/><rect x="18.8" y="6" width="5.5" height="23" rx="2.75" fill="#ff7a1a" stroke="#7a3a08" ${OL}/><rect x="24.6" y="7" width="5.5" height="22" rx="2.75" fill="#ff7a1a" stroke="#7a3a08" ${OL}/><rect x="30.4" y="11" width="5.5" height="19" rx="2.75" fill="#ff7a1a" stroke="#7a3a08" ${OL}/><path d="M12 25h24v9c0 5.5-3.6 9-8 9h-7c-5 0-9-3.5-9-9z" fill="#ff7a1a" stroke="#7a3a08" ${OL}/><rect x="13" y="39" width="22" height="7" rx="2" fill="#ffd400" stroke="#7a3a08" ${OL}/><path d="M26 27.5l-4.2 5.6h4.4l-3.4 5" fill="none" stroke="#ffd400" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>`,
    welder: `<path d="M5 44 20 29" stroke="#2b2f33" stroke-width="6.5" stroke-linecap="round"/><path d="M8.5 40.5l3-3M12.5 36.5l3-3" stroke="#5f676c" stroke-width="1.4"/><path d="M20 29l9-9" stroke="#9aa2a8" stroke-width="3.8" stroke-linecap="round"/><path d="M29 20l3.4-3.4" stroke="#d5dbe0" stroke-width="2"/><path d="M37 4.5l1.8 4.9 4.9 1.8-4.9 1.8-1.8 4.9-1.8-4.9-4.9-1.8 4.9-1.8z" fill="#bff0ff" stroke="#3fb8ff" stroke-width="1.2"/><circle cx="43.5" cy="19" r="1.5" fill="#ffd400"/><circle cx="29" cy="6" r="1.3" fill="#ffd400"/><circle cx="45" cy="5" r="1.1" fill="#ffae00"/><circle cx="40" cy="22.5" r="1" fill="#ffae00"/>`,
    flare: `<path d="M30.5 4c4.5 4.5 6 8.5 2.8 12.6-1.5-2.4-3.6-2.6-4.8-1.3-1.4-3.4.2-7.5 2-11.3z" fill="#ffb020" stroke="#d14800" stroke-width="1.2" stroke-linejoin="round"/><path d="M31.2 10.5c1.6 1.8 1.8 3.4.8 5-1-.8-2-.8-2.6-.2-.3-1.6.4-3.3 1.8-4.8z" fill="#fff4b0"/><g transform="rotate(38 24 28)"><rect x="20.5" y="16" width="7" height="28" rx="2.4" fill="#e0261c" stroke="#6a0c06" ${OL}/><rect x="20.5" y="16" width="7" height="4.5" rx="1.5" fill="#2b2f33"/><path d="M20.5 30h7" stroke="#fff" stroke-width="2"/></g>`,
    medkit: `<path d="M17.5 13v-3.2c0-1.4 1-2.3 2.4-2.3h8.2c1.4 0 2.4.9 2.4 2.3V13" fill="none" stroke="#e8ece9" stroke-width="2.8"/><rect x="4" y="13" width="40" height="28" rx="4.5" fill="#1f9a5c" stroke="#0a4f31" ${OL}/><path d="M20.5 18.5h7v6.5H34v7h-6.5v6.5h-7V32H14v-7h6.5z" fill="#fff"/>`,
  };
  I.svg = (id) => `<svg class="ic" viewBox="0 0 48 48" aria-hidden="true">${I.ICONS[id] || ''}</svg>`;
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

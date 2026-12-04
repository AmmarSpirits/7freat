// HAFRIYAT — the city of Al-Rimal: roads, blocks, buildings, lights, traffic, sky, collisions
(function () {
  const G = window.G, U = G.U;
  const W = (G.World = {});
  const N = 5, P = 70, RW = 14, HALF = (N * P) / 2; // 5x5 blocks, road pitch 70m, road width 14m
  const R = []; for (let i = 0; i <= N; i++) R.push((i - N / 2) * P); // road centerlines
  W.R = R; W.RW = RW; W.N = N; W.P = P; W.HALF = HALF;
  W.H = ['North Ring Hwy', 'Al-Nakheel St', 'Al-Rimal Ave', 'Al-Yasmin St', 'Al-Murjan St', 'South Ring Hwy'];
  W.V = ['West Ring Hwy', 'Al-Qamar St', 'Al-Manar Rd', 'Al-Sahel St', 'Al-Ward St', 'East Ring Hwy'];
  const HA = ['الطريق الدائري الشمالي', 'شارع النخيل', 'شارع الرمال', 'شارع الياسمين', 'شارع المرجان', 'الطريق الدائري الجنوبي'];
  const VA = ['الطريق الدائري الغربي', 'شارع القمر', 'طريق المنار', 'شارع الساحل', 'شارع الورد', 'الطريق الدائري الشرقي'];
  W.HA = HA; W.VA = VA;
  W.boxes = []; W.circles = []; W.blocks = []; W.sites = [];
  W.dynamic = []; // moving colliders {x,z,r}

  // ---------------- textures ----------------
  function ctex(w, h, draw, rep) {
    const c = document.createElement('canvas'); c.width = w; c.height = h;
    const g = c.getContext('2d'); draw(g, w, h);
    const t = new THREE.CanvasTexture(c);
    t.wrapS = t.wrapT = THREE.RepeatWrapping; t.encoding = THREE.sRGBEncoding; t.anisotropy = 4;
    if (rep) t.repeat.set(rep[0], rep[1]);
    return t;
  }
  W.ctex = ctex;
  function speckle(g, w, h, n, cols, smin, smax) {
    for (let i = 0; i < n; i++) { g.fillStyle = cols[i % cols.length]; const s = smin + Math.random() * (smax - smin); g.fillRect(Math.random() * w, Math.random() * h, s, s); }
  }
  const T = (W.T = {});
  T.asphalt = ctex(256, 256, (g, w, h) => { g.fillStyle = '#4a4b4f'; g.fillRect(0, 0, w, h); speckle(g, w, h, 5000, ['#3d3e42', '#57585c', '#46474b', '#606166'], 1, 2.5); });
  T.patch = ctex(256, 256, (g, w, h) => { g.fillStyle = '#2b2c30'; g.fillRect(0, 0, w, h); speckle(g, w, h, 4000, ['#222327', '#36373b', '#1d1e21'], 1, 2.5); });
  T.sidewalk = ctex(128, 128, (g, w, h) => {
    g.fillStyle = '#c9bca5'; g.fillRect(0, 0, w, h);
    for (let y = 0; y < 4; y++) for (let x = 0; x < 4; x++) { g.fillStyle = (x + y) % 2 ? '#bfae93' : '#d2c6b1'; g.fillRect(x * 32 + 1, y * 32 + 1, 30, 30); }
    speckle(g, w, h, 600, ['rgba(0,0,0,.06)', 'rgba(255,255,255,.08)'], 1, 2);
  });
  T.sand = ctex(256, 256, (g, w, h) => { g.fillStyle = '#d9b98a'; g.fillRect(0, 0, w, h); speckle(g, w, h, 6000, ['#cfae7e', '#e2c597', '#c9a473', '#e8cfa5'], 1, 3); });
  T.dirt = ctex(256, 256, (g, w, h) => {
    const gr = g.createLinearGradient(0, 0, 0, h); gr.addColorStop(0, '#8a6a48'); gr.addColorStop(0.3, '#6f5236'); gr.addColorStop(0.7, '#5a412a'); gr.addColorStop(1, '#3e2c1c');
    g.fillStyle = gr; g.fillRect(0, 0, w, h);
    for (let i = 0; i < 6; i++) { g.fillStyle = 'rgba(0,0,0,.12)'; g.fillRect(0, i * 42 + Math.random() * 10, w, 3 + Math.random() * 4); }
    speckle(g, w, h, 2500, ['#4b3a2a', '#9a7a58', '#7d6448', '#a08f7a'], 1, 4);
  });
  T.gravel = ctex(128, 128, (g, w, h) => { g.fillStyle = '#8d8a84'; g.fillRect(0, 0, w, h); speckle(g, w, h, 2500, ['#6f6c66', '#a7a49d', '#5d5a55', '#b9b5ad'], 2, 4); });
  T.grass = ctex(128, 128, (g, w, h) => { g.fillStyle = '#6f8f3e'; g.fillRect(0, 0, w, h); speckle(g, w, h, 3000, ['#5f7f33', '#7f9f4a', '#86a457', '#566f2c'], 1, 2); });
  T.concrete = ctex(128, 128, (g, w, h) => { g.fillStyle = '#a9a6a0'; g.fillRect(0, 0, w, h); speckle(g, w, h, 1800, ['#9b9892', '#b6b3ad', '#8f8c86'], 1, 2); });
  // facade: one window bay (4m x 3.5m) with mashrabiya-style lattice
  T.facade = ctex(128, 112, (g, w, h) => {
    g.fillStyle = '#efe6d6'; g.fillRect(0, 0, w, h);
    speckle(g, w, h, 300, ['rgba(120,90,50,.06)'], 2, 5);
    g.fillStyle = '#d8c9ae'; g.fillRect(0, h - 6, w, 6);
    g.fillStyle = '#3a4650'; g.fillRect(40, 26, 48, 58);
    g.strokeStyle = '#8a6a45'; g.lineWidth = 3; g.strokeRect(38, 24, 52, 62);
    g.strokeStyle = 'rgba(160,120,70,.9)'; g.lineWidth = 2;
    for (let i = -60; i < 60; i += 9) { g.beginPath(); g.moveTo(40 + i, 26); g.lineTo(40 + i + 58, 84); g.moveTo(88 - i, 26); g.lineTo(88 - i - 58, 84); g.stroke(); }
    g.fillStyle = '#efe6d6'; g.fillRect(0, 0, 40, h); g.fillRect(88, 0, 40, h); g.fillRect(0, 0, w, 24); g.fillRect(0, 86, w, 26);
    g.fillStyle = '#d8c9ae'; g.fillRect(36, 84, 56, 5);
  });
  T.facadeEm = ctex(128, 112, (g, w, h) => {
    g.fillStyle = '#000'; g.fillRect(0, 0, w, h);
    g.fillStyle = '#ffcf7a'; g.fillRect(42, 28, 44, 54);
    g.strokeStyle = '#000'; g.lineWidth = 2;
    for (let i = -60; i < 60; i += 9) { g.beginPath(); g.moveTo(40 + i, 26); g.lineTo(40 + i + 58, 84); g.moveTo(88 - i, 26); g.lineTo(88 - i - 58, 84); g.stroke(); }
  });
  T.glass = ctex(128, 128, (g, w, h) => {
    g.fillStyle = '#2f4d63'; g.fillRect(0, 0, w, h);
    const gr = g.createLinearGradient(0, 0, w, h); gr.addColorStop(0, 'rgba(160,210,240,.45)'); gr.addColorStop(1, 'rgba(20,40,60,.1)');
    g.fillStyle = gr; g.fillRect(0, 0, w, h);
    g.fillStyle = '#c8d2d8'; g.fillRect(0, 0, w, 6); g.fillRect(0, 0, 4, h); g.fillRect(64, 0, 3, h);
  });
  T.glassEm = ctex(128, 128, (g, w, h) => { g.fillStyle = '#000'; g.fillRect(0, 0, w, h); if (Math.random() < 0.9) { g.fillStyle = '#ffe2a8'; g.fillRect(6, 8, 56, 118); } g.fillStyle = '#ffd890'; g.fillRect(70, 8, 56, 118); });
  T.hoarding = ctex(256, 64, (g, w, h) => {
    g.fillStyle = '#f4f4f0'; g.fillRect(0, 0, w, h); g.fillStyle = '#0f7a4a'; g.fillRect(0, h - 14, w, 14); g.fillRect(0, 0, w, 6);
    g.fillStyle = '#0f7a4a'; g.font = 'bold 22px sans-serif'; g.fillText('مشروع قيد الإنشاء', 18, 34); g.font = '12px sans-serif'; g.fillStyle = '#555'; g.fillText('PROJECT UNDER CONSTRUCTION', 150, 32);
  });
  T.dune = ctex(64, 64, (g, w, h) => { g.fillStyle = '#d6b07a'; g.fillRect(0, 0, w, h); speckle(g, w, h, 400, ['#cba46d', '#e0bd8a'], 1, 3); });

  function signTex(lines, bg, fg, w, h) {
    return ctex(w || 256, h || 96, (g, cw, ch) => {
      g.fillStyle = bg; g.fillRect(0, 0, cw, ch);
      g.strokeStyle = fg; g.lineWidth = 4; g.strokeRect(5, 5, cw - 10, ch - 10);
      g.fillStyle = fg; g.textAlign = 'center'; g.textBaseline = 'middle';
      lines.forEach((l, i) => { g.font = l[1]; g.fillText(l[0], cw / 2, (ch / (lines.length + 1)) * (i + 1)); });
    });
  }
  W.signTex = signTex;

  // ---------------- materials ----------------
  const M = (W.M = {});
  M.plain = new THREE.MeshLambertMaterial({ vertexColors: true });
  M.facade = new THREE.MeshLambertMaterial({ vertexColors: true, map: T.facade, emissiveMap: T.facadeEm, emissive: new THREE.Color(0xffb766), emissiveIntensity: 0 });
  M.glass = new THREE.MeshLambertMaterial({ vertexColors: true, map: T.glass, emissiveMap: T.glassEm, emissive: new THREE.Color(0xffd9a0), emissiveIntensity: 0 });
  M.sidewalk = new THREE.MeshLambertMaterial({ vertexColors: true, map: T.sidewalk });
  M.asphalt = new THREE.MeshLambertMaterial({ map: T.asphalt });
  M.patch = new THREE.MeshLambertMaterial({ map: T.patch });
  M.sand = new THREE.MeshLambertMaterial({ map: T.sand });
  M.grass = new THREE.MeshLambertMaterial({ vertexColors: true, map: T.grass });
  M.concrete = new THREE.MeshLambertMaterial({ vertexColors: true, map: T.concrete });
  M.mark = new THREE.MeshLambertMaterial({ vertexColors: true, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 });
  M.lamp = new THREE.MeshBasicMaterial({ color: 0xfff1c9 });
  M.hoard = new THREE.MeshLambertMaterial({ map: T.hoarding });
  M.dune = new THREE.MeshLambertMaterial({ map: T.dune });

  // ---------------- geometry batching ----------------
  const _m = new THREE.Matrix4(), _q = new THREE.Quaternion(), _e = new THREE.Euler(), _s = new THREE.Vector3(), _p = new THREE.Vector3();
  function boxGeo(w, h, d, tile) {
    const g = new THREE.BoxGeometry(w, h, d);
    if (tile) {
      const uv = g.attributes.uv;
      const dims = [[d, h], [d, h], [w, d], [w, d], [w, h], [w, h]];
      for (let f = 0; f < 6; f++) for (let k = 0; k < 4; k++) { const i = f * 4 + k; uv.setXY(i, (uv.getX(i) * dims[f][0]) / tile[0], (uv.getY(i) * dims[f][1]) / tile[1]); }
    }
    return g;
  }
  W.boxGeo = boxGeo;
  class Batch {
    constructor() { this.lists = new Map(); }
    add(geo, mat, x, y, z, ry, color, rx, rz, sc) {
      const g = geo.index ? geo.clone() : geo.clone();
      _e.set(rx || 0, ry || 0, rz || 0, 'YXZ'); _q.setFromEuler(_e); _p.set(x, y, z); _s.set(sc || 1, sc || 1, sc || 1);
      _m.compose(_p, _q, _s); g.applyMatrix4(_m);
      const n = g.attributes.position.count, c = new Float32Array(n * 3), col = new THREE.Color(color == null ? 0xffffff : color);
      for (let i = 0; i < n; i++) { c[i * 3] = col.r; c[i * 3 + 1] = col.g; c[i * 3 + 2] = col.b; }
      g.setAttribute('color', new THREE.BufferAttribute(c, 3));
      if (!this.lists.has(mat)) this.lists.set(mat, []);
      this.lists.get(mat).push(g);
      return this;
    }
    box(mat, x, y, z, w, h, d, color, ry, tile) { return this.add(boxGeo(w, h, d, tile), mat, x, y, z, ry, color); }
    build(parent, shadow) {
      for (const [mat, list] of this.lists) {
        const mesh = new THREE.Mesh(mergeGeos(list), mat);
        mesh.castShadow = shadow !== false; mesh.receiveShadow = true;
        parent.add(mesh);
      }
      this.lists.clear();
    }
  }
  W.Batch = Batch;
  function mergeGeos(list) {
    let nv = 0, ni = 0;
    for (const g of list) { nv += g.attributes.position.count; ni += g.index ? g.index.count : g.attributes.position.count; }
    const pos = new Float32Array(nv * 3), nor = new Float32Array(nv * 3), uv = new Float32Array(nv * 2), col = new Float32Array(nv * 3), idx = new Uint32Array(ni);
    let vo = 0, io = 0;
    for (const g of list) {
      const c = g.attributes.position.count;
      pos.set(g.attributes.position.array, vo * 3); nor.set(g.attributes.normal.array, vo * 3);
      if (g.attributes.uv) uv.set(g.attributes.uv.array, vo * 2);
      col.set(g.attributes.color.array, vo * 3);
      if (g.index) { const I = g.index.array; for (let k = 0; k < I.length; k++) idx[io++] = I[k] + vo; }
      else for (let k = 0; k < c; k++) idx[io++] = vo + k;
      vo += c; g.dispose();
    }
    const out = new THREE.BufferGeometry();
    out.setAttribute('position', new THREE.BufferAttribute(pos, 3)); out.setAttribute('normal', new THREE.BufferAttribute(nor, 3));
    out.setAttribute('uv', new THREE.BufferAttribute(uv, 2)); out.setAttribute('color', new THREE.BufferAttribute(col, 3));
    out.setIndex(new THREE.BufferAttribute(idx, 1)); out.computeBoundingSphere();
    return out;
  }

  // ---------------- colliders ----------------
  const CELL = 25, grid = new Map();
  let stamp = 0;
  function cellKey(i, j) { return i * 1000 + j; }
  function addBox(x0, z0, x1, z1, h, tag) {
    const b = { x0: Math.min(x0, x1), z0: Math.min(z0, z1), x1: Math.max(x0, x1), z1: Math.max(z0, z1), h: h == null ? 50 : h, s: 0, tag };
    W.boxes.push(b);
    for (let i = Math.floor(b.x0 / CELL); i <= Math.floor(b.x1 / CELL); i++)
      for (let j = Math.floor(b.z0 / CELL); j <= Math.floor(b.z1 / CELL); j++) { const k = cellKey(i, j); if (!grid.has(k)) grid.set(k, []); grid.get(k).push(b); }
    return b;
  }
  function addCircle(x, z, r, tag) {
    const c = { x, z, r, circle: true, s: 0, tag, h: 50 };
    W.circles.push(c);
    const k = cellKey(Math.floor(x / CELL), Math.floor(z / CELL)); if (!grid.has(k)) grid.set(k, []); grid.get(k).push(c);
    return c;
  }
  W.addBox = addBox; W.addCircle = addCircle;
  function boxRot(x, z, w, d, ry, h) { // axis-aligned approximation of a rotated box
    const c = Math.abs(Math.cos(ry)), s = Math.abs(Math.sin(ry));
    const hw = (w * c + d * s) / 2, hd = (w * s + d * c) / 2;
    return addBox(x - hw, z - hd, x + hw, z + hd, h);
  }
  W.collide = (x, z, r, y) => {
    stamp++;
    let hit = false, hitTag = null;
    const i0 = Math.floor((x - r - 1) / CELL), i1 = Math.floor((x + r + 1) / CELL), j0 = Math.floor((z - r - 1) / CELL), j1 = Math.floor((z + r + 1) / CELL);
    for (let i = i0; i <= i1; i++) for (let j = j0; j <= j1; j++) {
      const L = grid.get(cellKey(i, j)); if (!L) continue;
      for (const b of L) {
        if (b.s === stamp || b.off) continue; b.s = stamp;
        if (y != null && y > b.h) continue;
        if (b.circle) {
          const dx = x - b.x, dz = z - b.z, d = Math.hypot(dx, dz), m = r + b.r;
          if (d < m && d > 1e-6) { x = b.x + (dx / d) * m; z = b.z + (dz / d) * m; hit = true; hitTag = b.tag; }
          continue;
        }
        const cx = U.clamp(x, b.x0, b.x1), cz = U.clamp(z, b.z0, b.z1), dx = x - cx, dz = z - cz, d2 = dx * dx + dz * dz;
        if (d2 < r * r) {
          hit = true; hitTag = b.tag;
          if (d2 > 1e-8) { const d = Math.sqrt(d2); x = cx + (dx / d) * r; z = cz + (dz / d) * r; }
          else {
            const pl = x - b.x0, pr = b.x1 - x, pt = z - b.z0, pb = b.z1 - z, mn = Math.min(pl, pr, pt, pb);
            if (mn === pl) x = b.x0 - r; else if (mn === pr) x = b.x1 + r; else if (mn === pt) z = b.z0 - r; else z = b.z1 + r;
          }
        }
      }
    }
    for (const c of W.dynamic) {
      if (c.off) continue;
      const dx = x - c.x, dz = z - c.z, d = Math.hypot(dx, dz), m = r + c.r;
      if (d < m && d > 1e-6) { x = c.x + (dx / d) * m; z = c.z + (dz / d) * m; hit = true; hitTag = c.tag || 'car'; }
    }
    return { x, z, hit, tag: hitTag };
  };
  // Is a world point inside a solid (for camera)?
  W.solidAt = (x, y, z) => {
    const L = grid.get(cellKey(Math.floor(x / CELL), Math.floor(z / CELL))); if (!L) return false;
    for (const b of L) if (!b.circle && !b.off && y < b.h && x > b.x0 && x < b.x1 && z > b.z0 && z < b.z1) return true;
    return false;
  };

  // ---------------- ground height ----------------
  W.groundHeight = (x, z) => {
    for (const s of W.sites) if (s.open && Math.abs(x - s.x) < s.hx && Math.abs(z - s.z) < s.hz) return s.floorY;
    const bi = Math.floor((x + HALF) / P), bj = Math.floor((z + HALF) / P);
    if (bi >= 0 && bi < N && bj >= 0 && bj < N) {
      const b = W.blocks[bj * N + bi];
      if (b.raised && Math.abs(x - b.cx) <= 28 && Math.abs(z - b.cz) <= 28) return 0.15;
    }
    return 0;
  };
  W.baseHeight = (x, z) => {
    for (const s of W.sites) if (Math.abs(x - s.x) < s.hx && Math.abs(z - s.z) < s.hz) return s.surface;
    const b = W.blockAt(x, z);
    return b && b.raised && Math.abs(x - b.cx) <= 28 && Math.abs(z - b.cz) <= 28 ? 0.15 : 0;
  };
  W.siteAt = (x, z, pad) => {
    pad = pad || 0;
    for (const s of W.sites) if (s.open && Math.abs(x - s.x) < s.hx + pad && Math.abs(z - s.z) < s.hz + pad) return s;
    return null;
  };
  W.blockAt = (x, z) => {
    const bi = Math.floor((x + HALF) / P), bj = Math.floor((z + HALF) / P);
    return bi >= 0 && bi < N && bj >= 0 && bj < N ? W.blocks[bj * N + bi] : null;
  };
  W.describe = (x, z) => {
    // nearest street description for reports
    let best = null;
    for (let k = 0; k <= N; k++) {
      const dh = Math.abs(z - R[k]); if (!best || dh < best.d) best = { d: dh, name: W.H[k], horiz: true, k };
      const dv = Math.abs(x - R[k]); if (dv < best.d) best = { d: dv, name: W.V[k], horiz: false, k };
    }
    if (best.d > RW) { const b = W.blockAt(x, z); return b ? b.name : 'Outskirts'; }
    const coord = best.horiz ? x : z, names = best.horiz ? W.V : W.H;
    let i = Math.floor((coord + HALF) / P); i = U.clamp(i, 0, N - 1);
    return best.name + ', between ' + names[i] + ' & ' + names[i + 1];
  };

  // ---------------- shape planes with holes ----------------
  function holedPlane(x0, z0, x1, z1, holes, mat, y, tile) {
    const sh = new THREE.Shape();
    sh.moveTo(x0, -z0); sh.lineTo(x1, -z0); sh.lineTo(x1, -z1); sh.lineTo(x0, -z1); sh.lineTo(x0, -z0);
    for (const h of holes) {
      if (h.x - h.hx <= x0 || h.x + h.hx >= x1 || h.z - h.hz <= z0 || h.z + h.hz >= z1) continue;
      const p = new THREE.Path();
      p.moveTo(h.x - h.hx, -(h.z - h.hz)); p.lineTo(h.x + h.hx, -(h.z - h.hz)); p.lineTo(h.x + h.hx, -(h.z + h.hz)); p.lineTo(h.x - h.hx, -(h.z + h.hz)); p.lineTo(h.x - h.hx, -(h.z - h.hz));
      sh.holes.push(p);
    }
    const g = new THREE.ShapeGeometry(sh);
    g.rotateX(-Math.PI / 2);
    const uv = g.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) / tile, uv.getY(i) / tile);
    const m = new THREE.Mesh(g, mat); m.position.y = y; m.receiveShadow = true;
    return m;
  }

  // ---------------- build ----------------
  W.build = (scene) => {
    W.scene = scene;
    const rnd = U.seeded(7);
    const rr = (a, b) => a + rnd() * (b - a);
    // --- excavation site slots ---
    const mkRoadSite = (id, horiz, k, seg) => {
      const mid = (R[seg] + R[seg + 1]) / 2;
      const s = horiz ? { x: mid, z: R[k] + 3.5, hx: 3.1, hz: 2.1, axis: 'x' } : { x: R[k] - 3.5, z: mid, hx: 2.1, hz: 3.1, axis: 'z' };
      Object.assign(s, { id, kind: 'road', open: false, floorY: 0, surface: 0.02, depth: 2.6, horiz });
      // utility valve box and electrical cabinet on the nearest sidewalk
      const side = horiz ? R[k] + RW / 2 + 1.6 : R[k] - RW / 2 - 1.6;
      s.valve = horiz ? { x: mid + 6, z: side } : { x: side, z: mid + 6 };
      s.cabinet = horiz ? { x: mid - 7, z: side } : { x: side, z: mid - 7 };
      s.street = horiz ? W.H[k] : W.V[k];
      s.cross = horiz ? [W.V[seg], W.V[seg + 1]] : [W.H[seg], W.H[seg + 1]];
      s.name = s.street + ', between ' + s.cross[0] + ' & ' + s.cross[1];
      W.sites.push(s);
    };
    mkRoadSite('S1', true, 1, 1); mkRoadSite('S2', true, 2, 3); mkRoadSite('S3', false, 3, 1); mkRoadSite('S4', false, 2, 3);
    mkRoadSite('S5', true, 4, 2); mkRoadSite('S6', false, 4, 2); mkRoadSite('S7', true, 3, 0); mkRoadSite('S8', false, 1, 4);
    const mkLot = (id, bi, bj, name) => {
      const cx = (R[bi] + R[bi + 1]) / 2, cz = (R[bj] + R[bj + 1]) / 2;
      const s = { id, kind: 'lot', x: cx + 4, z: cz + 2, hx: 6, hz: 4.5, axis: 'x', open: false, floorY: 0, surface: 0, depth: 3.6, name, street: name };
      s.valve = { x: cx - 10, z: cz + 14 }; s.cabinet = { x: cx + 16, z: cz - 12 };
      W.sites.push(s);
    };
    mkLot('L1', 4, 4, 'Al-Ward Tower Site (abandoned)');
    mkLot('L2', 0, 4, 'Old Al-Waha Works (abandoned)');

    // --- block types ---
    const TYPES = {};
    const setT = (i, j, t) => (TYPES[j * N + i] = t);
    setT(0, 0, 'depot'); setT(4, 0, 'park'); setT(2, 2, 'mosque'); setT(3, 3, 'construction'); setT(4, 4, 'lotA'); setT(0, 4, 'lotB');
    setT(2, 1, 'commercial'); setT(1, 2, 'commercial'); setT(3, 2, 'commercial'); setT(2, 3, 'commercial'); setT(3, 1, 'shops'); setT(1, 3, 'shops');
    const DIST = ['Al-Nakheel', 'Al-Yasmin', 'Al-Rawdah', 'Al-Murjan', 'Al-Manar', 'Al-Sahel', 'Al-Waha', 'Al-Qamar'];
    for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
      const t = TYPES[j * N + i] || 'residential';
      W.blocks.push({ i, j, cx: (R[i] + R[i + 1]) / 2, cz: (R[j] + R[j + 1]) / 2, type: t, raised: !(t === 'lotA' || t === 'lotB' || t === 'construction'), name: DIST[(i * 3 + j * 5) % DIST.length] + ' District' });
    }

    // --- ground (desert) with all site holes ---
    const sandMat = M.sand; T.sand.repeat.set(1, 1);
    scene.add(holedPlane(-450, -450, 450, 450, W.sites, sandMat, 0, 6));
    // --- roads: full horizontal strips, vertical strips between them ---
    const roadMeshes = new THREE.Group(); scene.add(roadMeshes);
    for (let k = 0; k <= N; k++) roadMeshes.add(holedPlane(-HALF - RW / 2, R[k] - RW / 2, HALF + RW / 2, R[k] + RW / 2, W.sites, M.asphalt, 0.02, 8));
    for (let k = 0; k <= N; k++) for (let j = 0; j < N; j++) roadMeshes.add(holedPlane(R[k] - RW / 2, R[j] + RW / 2, R[k] + RW / 2, R[j + 1] - RW / 2, W.sites, M.asphalt, 0.02, 8));
    // approach roads into the desert
    const approach = new THREE.Mesh(new THREE.PlaneGeometry(RW, 260), M.asphalt); approach.rotation.x = -Math.PI / 2; approach.position.set(R[2], 0.018, -HALF - 137); scene.add(approach);
    // --- lane markings ---
    const mk = new Batch();
    const siteBlocks = (x, z) => W.sites.some((s) => Math.abs(x - s.x) < s.hx + 1.2 && Math.abs(z - s.z) < s.hz + 1.2);
    for (let k = 0; k <= N; k++) for (let seg = 0; seg < N; seg++) {
      for (let a = R[seg] + RW / 2 + 4; a < R[seg + 1] - RW / 2 - 3; a += 7) {
        if (!siteBlocks(a + 1.5, R[k])) mk.box(M.mark, a + 1.5, 0.03, R[k], 3, 0.01, 0.18, 0xf2f2f2);
        if (!siteBlocks(R[k], a + 1.5)) mk.box(M.mark, R[k], 0.03, a + 1.5, 0.18, 0.01, 3, 0xf2f2f2);
      }
    }
    // crosswalks & stop lines
    for (let i = 0; i <= N; i++) for (let k = 0; k <= N; k++) {
      const x = R[i], z = R[k];
      for (let s = -5; s <= 5; s += 1.4) {
        mk.box(M.mark, x + s, 0.03, z - RW / 2 - 1.6, 0.7, 0.01, 2.6, 0xf2f2f2);
        mk.box(M.mark, x + s, 0.03, z + RW / 2 + 1.6, 0.7, 0.01, 2.6, 0xf2f2f2);
        mk.box(M.mark, x - RW / 2 - 1.6, 0.03, z + s, 2.6, 0.01, 0.7, 0xf2f2f2);
        mk.box(M.mark, x + RW / 2 + 1.6, 0.03, z + s, 2.6, 0.01, 0.7, 0xf2f2f2);
      }
    }
    // ring-highway edge lines (yellow)
    for (const k of [0, N]) {
      mk.box(M.mark, 0, 0.03, R[k] - RW / 2 + 0.4, HALF * 2, 0.01, 0.18, 0xf0c419); mk.box(M.mark, 0, 0.03, R[k] + RW / 2 - 0.4, HALF * 2, 0.01, 0.18, 0xf0c419);
      mk.box(M.mark, R[k] - RW / 2 + 0.4, 0.03, 0, 0.18, 0.01, HALF * 2, 0xf0c419); mk.box(M.mark, R[k] + RW / 2 - 0.4, 0.03, 0, 0.18, 0.01, HALF * 2, 0xf0c419);
    }
    mk.build(scene, false);

    // --- lids over every excavation slot (removed while a site is open) ---
    for (const s of W.sites) {
      const lid = new THREE.Mesh(new THREE.PlaneGeometry(s.hx * 2 + 0.02, s.hz * 2 + 0.02), s.kind === 'road' ? M.asphalt : M.sand);
      lid.rotation.x = -Math.PI / 2; lid.position.set(s.x, s.kind === 'road' ? 0.021 : 0.001, s.z); lid.receiveShadow = true;
      scene.add(lid); s.lid = lid;
    }

    // --- blocks ---
    W.signMeshes = [];
    for (const b of W.blocks) buildBlock(scene, b, rr, rnd);
    buildStreetFurniture(scene, rr);
    buildOutskirts(scene, rr);
    buildSky(scene);
    buildTraffic(scene);
    // invisible boundary
    const E = HALF + 40;
    addBox(-E - 5, -E - 5, E + 5, -E); addBox(-E - 5, E, E + 5, E + 5); addBox(-E - 5, -E, -E, E); addBox(E, -E, E + 5, E);
  };

  // ---------------- blocks ----------------
  const PAL = [0xf3e9d8, 0xead9bd, 0xf6f1e7, 0xe9d3b4, 0xefdccc, 0xe2cfae, 0xf1e4cf];
  function villa(B, x, z, w, d, h, col, rr, faceAngle) {
    const tile = [4, 3.5];
    B.add(boxGeo(w, h, d, tile), M.facade, x, h / 2 + 0.15, z, 0, col);
    // parapet & crenellations
    B.box(M.plain, x, h + 0.15 + 0.35, z, w + 0.3, 0.7, d + 0.3, 0xe0cfb2);
    for (let a = -w / 2 + 0.6; a < w / 2 - 0.3; a += 1.3) { B.box(M.plain, x + a, h + 0.15 + 0.95, z - d / 2 - 0.05, 0.6, 0.5, 0.3, 0xe0cfb2); B.box(M.plain, x + a, h + 0.15 + 0.95, z + d / 2 + 0.05, 0.6, 0.5, 0.3, 0xe0cfb2); }
    // roof penthouse + water tank
    const pw = w * rr(0.35, 0.5), pd = d * rr(0.35, 0.5), px = x + rr(-w / 4, w / 4), pz = z + rr(-d / 4, d / 4);
    B.add(boxGeo(pw, 3.2, pd, tile), M.facade, px, h + 0.15 + 1.6, pz, 0, col);
    B.add(new THREE.CylinderGeometry(0.7, 0.7, 1.4, 10), M.plain, px + pw / 2 + 1.2, h + 0.15 + 0.7, pz, 0, 0xdedede);
    // AC units
    for (let i = 0; i < 3; i++) B.box(M.plain, x + rr(-w / 2.5, w / 2.5), rr(2, h - 1), z + (d / 2 + 0.3) * (i % 2 ? 1 : -1), 0.9, 0.6, 0.5, 0xd5d5d0);
    // entrance canopy
    B.box(M.plain, x + Math.sin(faceAngle) * (d / 2 + 0.8), 3.2, z + Math.cos(faceAngle) * (d / 2 + 0.8), 3, 0.25, 1.6, 0x8a6a45, faceAngle);
    addBox(x - w / 2, z - d / 2, x + w / 2, z + d / 2, h + 3);
  }
  function lotWall(B, x0, z0, x1, z1, col, gateSide, gap) {
    const h = 2.2, t = 0.35, y = 0.15 + h / 2;
    const seg = (ax, az, bx, bz) => { const w = Math.abs(bx - ax) || t, d = Math.abs(bz - az) || t; B.box(M.plain, (ax + bx) / 2, y, (az + bz) / 2, w, h, d, col); addBox(Math.min(ax, bx) - t / 2, Math.min(az, bz) - t / 2, Math.max(ax, bx) + t / 2, Math.max(az, bz) + t / 2, h); };
    const gx = (x0 + x1) / 2, gz = (z0 + z1) / 2, g = gap || 2.2;
    if (gateSide === 'n') { seg(x0, z0, gx - g, z0); seg(gx + g, z0, x1, z0); } else seg(x0, z0, x1, z0);
    if (gateSide === 's') { seg(x0, z1, gx - g, z1); seg(gx + g, z1, x1, z1); } else seg(x0, z1, x1, z1);
    if (gateSide === 'w') { seg(x0, z0, x0, gz - g); seg(x0, gz + g, x0, z1); } else seg(x0, z0, x0, z1);
    if (gateSide === 'e') { seg(x1, z0, x1, gz - g); seg(x1, gz + g, x1, z1); } else seg(x1, z0, x1, z1);
  }
  function palm(B, x, z, rr, base) {
    const h = rr(5, 8), y0 = base || 0.15;
    for (let i = 0; i < 5; i++) B.add(new THREE.CylinderGeometry(0.22 - i * 0.02, 0.26 - i * 0.02, h / 5, 6), M.plain, x + i * 0.05, y0 + (h / 5) * (i + 0.5), z, 0, i % 2 ? 0x7b5a3a : 0x6d4f33);
    for (let i = 0; i < 9; i++) {
      const a = (i / 9) * Math.PI * 2 + rr(0, 0.4);
      const g = new THREE.BoxGeometry(0.5, 0.06, 3.2); g.translate(0, 0, 1.6);
      B.add(g, M.plain, x + 0.25, y0 + h, z, a, i % 2 ? 0x4f7a2e : 0x5f8a36, rr(0.25, 0.55));
    }
    addCircle(x, z, 0.35, 'palm');
  }
  W.palm = palm;
  function shopSign(scene, x, y, z, ry, txt) {
    const tex = signTex([[txt[0], 'bold 40px sans-serif'], [txt[1], 'bold 20px sans-serif']], txt[2], '#fff', 256, 96);
    const m = new THREE.Mesh(new THREE.PlaneGeometry(6, 2.2), new THREE.MeshLambertMaterial({ map: tex, emissive: 0xffffff, emissiveMap: tex, emissiveIntensity: 0 }));
    m.position.set(x, y, z); m.rotation.y = ry; scene.add(m); W.signMeshes.push(m);
  }
  const SHOPS = [['بقالة', 'GROCERY', '#127a4c'], ['مطعم شاورما', 'SHAWARMA HOUSE', '#b3261e'], ['صيدلية', 'PHARMACY', '#1a6fb0'], ['حلاق', 'BARBER', '#5a3e8a'], ['مخبز', 'BAKERY', '#b0700f'], ['قهوة', 'COFFEE', '#4a3426'], ['ورشة', 'TIRE SHOP', '#333'], ['عطور', 'PERFUMES', '#8c2a5c']];
  let shopI = 0;
  function buildBlock(scene, b, rr, rnd) {
    const B = new Batch(), cx = b.cx, cz = b.cz, S = 56;
    if (b.raised) {
      B.add(boxGeo(S, 0.15, S, [2, 2]), M.sidewalk, cx, 0.075, cz, 0, 0xffffff);
      // curb
      B.box(M.plain, cx, 0.08, cz - S / 2, S, 0.17, 0.3, 0xbdbdb5); B.box(M.plain, cx, 0.08, cz + S / 2, S, 0.17, 0.3, 0xbdbdb5);
      B.box(M.plain, cx - S / 2, 0.08, cz, 0.3, 0.17, S, 0xbdbdb5); B.box(M.plain, cx + S / 2, 0.08, cz, 0.3, 0.17, S, 0xbdbdb5);
    }
    const lot = (col, mat) => B.add(new THREE.PlaneGeometry(S - 7, S - 7).rotateX(-Math.PI / 2), mat || M.plain, cx, 0.156, cz, 0, col);
    if (b.type === 'residential') {
      lot(0xd8c3a0);
      for (const [qx, qz] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) {
        const lx = cx + qx * 12.5, lz = cz + qz * 12.5, col = PAL[Math.floor(rnd() * PAL.length)];
        lotWall(B, lx - 11, lz - 11, lx + 11, lz + 11, 0xe7d8bf, qz < 0 ? 'n' : 's');
        villa(B, lx + rr(-1, 1), lz + rr(-1, 1), rr(11, 14), rr(10, 13), rr(6.5, 8.2), col, rr, qz < 0 ? Math.PI : 0);
        if (rnd() < 0.8) palm(B, lx + qx * 8, lz - qz * 8, rr);
      }
    } else if (b.type === 'commercial') {
      lot(0xcfc7b8);
      const n = rnd() < 0.5 ? 1 : 2;
      for (let t = 0; t < n; t++) {
        const w = rr(16, 22), d = rr(16, 22), h = rr(26, 58), x = cx + (n === 2 ? (t ? 12 : -12) : 0), z = cz + (n === 2 ? (t ? -8 : 8) : 0);
        B.add(boxGeo(w, h, d, [6, 4]), M.glass, x, h / 2 + 0.15, z, 0, [0xffffff, 0xcfe3ef, 0xe8efe0][t % 3]);
        B.box(M.plain, x, h + 0.75, z, w + 0.4, 1.2, d + 0.4, 0xdedad2);
        B.box(M.plain, x, h / 2 + 0.15, z - d / 2 - 0.15, 1.2, h, 0.4, 0xdedad2);
        addBox(x - w / 2, z - d / 2, x + w / 2, z + d / 2, h);
        // rooftop sign
        if (t === 0) {
          const tex = signTex([['برج الرمال', 'bold 44px sans-serif'], ['AL-RIMAL TOWER ' + (b.i + b.j), 'bold 22px sans-serif']], '#0d2b3e', '#e9f2f7');
          const m = new THREE.Mesh(new THREE.PlaneGeometry(10, 3.75), new THREE.MeshLambertMaterial({ map: tex, emissive: 0xffffff, emissiveMap: tex, emissiveIntensity: 0, side: THREE.DoubleSide }));
          m.position.set(x, h + 3.4, z); scene.add(m); W.signMeshes.push(m);
        }
      }
      for (let i = 0; i < 6; i++) palm(B, cx - 24 + i * 9.6, cz + 25, rr);
    } else if (b.type === 'shops') {
      lot(0xd3c6ae);
      for (const side of [-1, 1]) {
        const z = cz + side * 19;
        B.add(boxGeo(46, 5.5, 10, [4, 3.5]), M.facade, cx, 2.9, z, 0, 0xf0e6d4);
        addBox(cx - 23, z - 5, cx + 23, z + 5, 6);
        B.box(M.plain, cx, 3.6, z + side * 5.6, 46, 0.25, 1.4, 0x6b5a44);
        for (let i = 0; i < 6; i++) shopSign(scene, cx - 19.5 + i * 7.8, 4.5, z + side * 5.06, side < 0 ? Math.PI : 0, SHOPS[shopI++ % SHOPS.length]);
      }
      villa(B, cx, cz, 14, 10, 9, 0xeee2cc, rr, 0);
    } else if (b.type === 'mosque') {
      lot(0xe9e2d3);
      const col = 0xf4efe4;
      B.add(boxGeo(22, 11, 22, [4, 3.5]), M.facade, cx, 5.65, cz, 0, col);
      B.box(M.plain, cx, 11.5, cz, 23, 0.8, 23, 0xe6dccb);
      for (let a = -10; a <= 10; a += 2) for (const s of [-1, 1]) { B.box(M.plain, cx + a, 12.3, cz + s * 11.3, 0.8, 0.9, 0.4, 0xe6dccb); B.box(M.plain, cx + s * 11.3, 12.3, cz + a, 0.4, 0.9, 0.8, 0xe6dccb); }
      B.add(new THREE.CylinderGeometry(6.2, 6.2, 2, 24), M.plain, cx, 12.9, cz, 0, col);
      B.add(new THREE.SphereGeometry(6.2, 28, 14, 0, Math.PI * 2, 0, Math.PI / 2), M.plain, cx, 13.9, cz, 0, 0x2f8f6a);
      B.add(new THREE.CylinderGeometry(0.08, 0.15, 2, 6), M.plain, cx, 21, cz, 0, 0xd4af37);
      const mx = cx + 15, mz = cz - 15;
      B.add(new THREE.CylinderGeometry(1.4, 1.6, 30, 12), M.plain, mx, 15.15, mz, 0, col);
      B.add(new THREE.CylinderGeometry(2.1, 2.1, 0.8, 12), M.plain, mx, 24, mz, 0, 0xe6dccb);
      B.add(new THREE.CylinderGeometry(1.1, 1.1, 3, 12), M.plain, mx, 31.5, mz, 0, col);
      B.add(new THREE.ConeGeometry(1.3, 3, 12), M.plain, mx, 34.5, mz, 0, 0x2f8f6a);
      B.add(new THREE.TorusGeometry(0.45, 0.08, 6, 16, Math.PI * 1.4), M.plain, mx, 36.5, mz, 0, 0xd4af37);
      addBox(cx - 11, cz - 11, cx + 11, cz + 11, 20); addCircle(mx, mz, 1.7);
      for (let i = 0; i < 8; i++) palm(B, cx - 22 + (i % 4) * 14.6, cz + (i < 4 ? -22 : 22), rr);
      const tex = signTex([['جامع الرمال', 'bold 46px serif'], ['AL-RIMAL MOSQUE', 'bold 20px sans-serif']], '#f4efe4', '#1f6b4f');
      const m = new THREE.Mesh(new THREE.PlaneGeometry(7, 2.6), new THREE.MeshLambertMaterial({ map: tex })); m.position.set(cx, 8.5, cz + 11.05); scene.add(m);
    } else if (b.type === 'park') {
      B.add(new THREE.PlaneGeometry(S - 7, S - 7).rotateX(-Math.PI / 2), M.grass, cx, 0.157, cz, 0, 0xffffff);
      for (let i = 0; i < 16; i++) palm(B, cx + rr(-22, 22), cz + rr(-22, 22), rr);
      for (let i = 0; i < 6; i++) { const a = (i / 6) * Math.PI * 2; B.box(M.plain, cx + Math.cos(a) * 9, 0.6, cz + Math.sin(a) * 9, 2.2, 0.15, 0.7, 0x7b5a3a, -a); }
      B.add(new THREE.CylinderGeometry(3, 3.4, 0.8, 20), M.plain, cx, 0.55, cz, 0, 0xd9d2c5); addCircle(cx, cz, 3.4);
      B.add(new THREE.CylinderGeometry(2.6, 2.6, 0.1, 20), M.plain, cx, 0.92, cz, 0, 0x3f9fc0);
    } else if (b.type === 'depot') {
      lot(0x55565a);
      // municipality depot building
      const bx = cx - 12, bz = cz - 14;
      B.add(boxGeo(26, 8, 14, [4, 3.5]), M.facade, bx, 4.15, bz, 0, 0xf5f2ea);
      B.box(M.plain, bx, 8.4, bz, 26.6, 0.6, 14.6, 0x0f7a4a);
      B.box(M.plain, bx + 8, 2.5, bz + 7.05, 6, 4.6, 0.2, 0x3b3f44);
      addBox(bx - 13, bz - 7, bx + 13, bz + 7, 9);
      // supply bay with canopy
      W.depot = { x: cx + 12, z: cz + 8, r: 6 };
      for (const [ox, oz] of [[-5, -4], [5, -4], [-5, 4], [5, 4]]) { B.box(M.plain, W.depot.x + ox, 3, W.depot.z + oz, 0.4, 6, 0.4, 0x0f7a4a); addCircle(W.depot.x + ox, W.depot.z + oz, 0.3, 'pole'); }
      B.box(M.plain, W.depot.x, 6.1, W.depot.z, 11, 0.3, 9, 0xe8e8e2);
      for (let i = 0; i < 4; i++) { B.box(M.mark, W.depot.x - 5 + i * 3.33 + 0.01, 0.17, W.depot.z, 0.18, 0.01, 8, 0xf0c419); }
      // material piles
      B.add(new THREE.ConeGeometry(3, 2.4, 10), M.plain, cx - 18, 1.35, cz + 14, 0, 0x8d8a84); addCircle(cx - 18, cz + 14, 2.6);
      B.add(new THREE.ConeGeometry(2.6, 2, 10), M.plain, cx - 11, 1.15, cz + 18, 0, 0xb59b72); addCircle(cx - 11, cz + 18, 2.3);
      for (let i = 0; i < 5; i++) B.add(new THREE.CylinderGeometry(0.35, 0.35, 6, 10), M.plain, cx + 2, 0.5 + (i % 2) * 0.6, cz + 20 + (i - 2) * 0.72, 0, 0x2a6fb5, 0, Math.PI / 2);
      addBox(cx - 1, cz + 18, cx + 5, cz + 22, 1.5);
      lotWall(B, cx - 27, cz - 27, cx + 27, cz + 27, 0x0f7a4a, 'e', 9);
      const tex = signTex([['أمانة مدينة الرمال', 'bold 40px sans-serif'], ['AL-RIMAL MUNICIPALITY · MAINTENANCE DEPOT', 'bold 15px sans-serif']], '#0f7a4a', '#ffffff', 384, 96);
      const m = new THREE.Mesh(new THREE.PlaneGeometry(14, 3.5), new THREE.MeshLambertMaterial({ map: tex, emissive: 0xffffff, emissiveMap: tex, emissiveIntensity: 0 })); m.position.set(bx, 6.2, bz + 7.06); scene.add(m); W.signMeshes.push(m);
      W.depotBuilding = { x: bx, z: bz };
    } else if (b.type === 'construction') {
      B.add(new THREE.PlaneGeometry(S - 2, S - 2).rotateX(-Math.PI / 2), M.plain, cx, 0.01, cz, 0, 0xa98a62);
      // concrete skeleton
      for (let f = 0; f < 4; f++) {
        B.box(M.concrete, cx, 3.6 * (f + 1), cz, 24, 0.4, 18, 0xffffff);
        if (f < 3) for (let a = 0; a < 4; a++) for (let c = 0; c < 3; c++) B.box(M.concrete, cx - 11 + a * 7.33, 3.6 * f + 1.8, cz - 8 + c * 8, 0.5, 3.6, 0.5, 0xffffff);
      }
      for (let a = 0; a < 4; a++) for (let c = 0; c < 3; c++) B.box(M.concrete, cx - 11 + a * 7.33, 12.6 + 0.9, cz - 8 + c * 8, 0.5, 1.8, 0.5, 0xffffff);
      addBox(cx - 12, cz - 9, cx + 12, cz + 9, 15);
      // tower crane
      const kx = cx + 18, kz = cz - 18;
      B.box(M.plain, kx, 16, kz, 1.4, 32, 1.4, 0xf2b01e); B.box(M.plain, kx + 10, 32.5, kz, 30, 1, 1, 0xf2b01e); B.box(M.plain, kx - 7, 32, kz, 4, 2, 2, 0x777);
      B.box(M.plain, kx + 1, 34, kz, 0.4, 3, 0.4, 0xf2b01e); B.box(M.plain, kx + 18, 27, kz, 0.06, 10, 0.06, 0x222); B.box(M.plain, kx + 18, 21.8, kz, 1.5, 0.4, 1.5, 0x333);
      addBox(kx - 1, kz - 1, kx + 1, kz + 1, 40);
      hoardingFence(scene, B, cx, cz, 27, 'w');
      B.add(new THREE.ConeGeometry(3, 2.2, 10), M.plain, cx + 16, 1.1, cz + 18, 0, 0xb59b72); addCircle(cx + 16, cz + 18, 2.6);
    } else if (b.type === 'lotA' || b.type === 'lotB') {
      // abandoned excavation lot: rusty fences, broken hoarding, rubble
      hoardingFence(scene, B, cx, cz, 27, b.type === 'lotA' ? 'n' : 'e', true);
      for (let i = 0; i < 8; i++) { const x = cx + rr(-22, 22), z = cz + rr(-22, 22); if (Math.abs(x - cx - 4) < 9 && Math.abs(z - cz - 2) < 7) continue; B.add(new THREE.DodecahedronGeometry(rr(0.4, 1.1)), M.concrete, x, 0.3, z, rr(0, 3), 0xcccccc); }
      B.box(M.concrete, cx - 15, 1.5, cz - 15, 6, 3, 6, 0xbbbbbb); addBox(cx - 18, cz - 18, cx - 12, cz - 12, 3);
      B.box(M.plain, cx + 18, 1.3, cz + 16, 2.4, 2.6, 6, 0x9a9a8a); addBox(cx + 16.8, cz + 13, cx + 19.2, cz + 19, 3); // abandoned site cabin
      b.raised = false;
    }
    B.build(scene, true);
  }
  function hoardingFence(scene, B, cx, cz, h, gate, broken) {
    const len = 54, H = 2.6;
    for (const side of ['n', 's', 'w', 'e']) {
      const horiz = side === 'n' || side === 's', off = side === 'n' || side === 'w' ? -h : h;
      for (let i = 0; i < 9; i++) {
        const a = -len / 2 + 3 + i * 6;
        if (side === gate && (i === 4)) continue;
        if (broken && (i * 7 + side.charCodeAt(0)) % 5 === 0) continue;
        const x = horiz ? cx + a : cx + off, z = horiz ? cz + off : cz + a;
        const m = new THREE.Mesh(new THREE.PlaneGeometry(6, H), M.hoard); m.position.set(x, H / 2, z); m.rotation.y = horiz ? 0 : Math.PI / 2;
        m.material = M.hoard; m.castShadow = true; scene.add(m);
        const back = m.clone(); back.rotation.y += Math.PI; scene.add(back);
        if (broken) { m.rotation.z = (i % 3 - 1) * 0.06; back.rotation.z = -m.rotation.z; }
        addBox(horiz ? x - 3 : x - 0.15, horiz ? z - 0.15 : z - 3, horiz ? x + 3 : x + 0.15, horiz ? z + 0.15 : z + 3, H);
      }
    }
  }

  // ---------------- street furniture: lamps (instanced), signs, traffic lights ----------------
  function buildStreetFurniture(scene, rr) {
    const pts = [];
    for (let k = 0; k <= N; k++) for (let seg = 0; seg < N; seg++) {
      for (let a = R[seg] + RW / 2 + 6; a < R[seg + 1] - RW / 2 - 4; a += 28) {
        pts.push([a, R[k] - RW / 2 - 0.9, 0]); pts.push([a + 14, R[k] + RW / 2 + 0.9, Math.PI]);
        pts.push([R[k] - RW / 2 - 0.9, a + 14, Math.PI / 2]); pts.push([R[k] + RW / 2 + 0.9, a, -Math.PI / 2]);
      }
    }
    const n = pts.length;
    const pole = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.09, 0.14, 8, 6), new THREE.MeshLambertMaterial({ color: 0x8a8f94 }), n);
    const arm = new THREE.InstancedMesh(new THREE.BoxGeometry(0.1, 0.1, 2.2), new THREE.MeshLambertMaterial({ color: 0x8a8f94 }), n);
    const bulb = new THREE.InstancedMesh(new THREE.BoxGeometry(0.5, 0.18, 0.9), M.lamp, n);
    const poolMat = new THREE.MeshBasicMaterial({ color: 0xffd9a0, transparent: true, opacity: 0, depthWrite: false, blending: THREE.AdditiveBlending, map: ctex(64, 64, (g) => { const gr = g.createRadialGradient(32, 32, 0, 32, 32, 32); gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = gr; g.fillRect(0, 0, 64, 64); }) });
    poolMat.map.encoding = THREE.LinearEncoding;
    const pool = new THREE.InstancedMesh(new THREE.PlaneGeometry(11, 11).rotateX(-Math.PI / 2), poolMat, n);
    const m = new THREE.Matrix4(), q = new THREE.Quaternion(), e = new THREE.Euler(), one = new THREE.Vector3(1, 1, 1);
    W.lampPts = [];
    pts.forEach(([x, z, ry], i) => {
      // ry: direction the arm reaches toward the road
      const dx = Math.sin(ry), dz = Math.cos(ry);
      // arm points toward road center: compute from which side we are
      m.makeTranslation(x, 4, z); pole.setMatrixAt(i, m);
      e.set(0, ry, 0); q.setFromEuler(e);
      m.compose(new THREE.Vector3(x + dx * 1.1, 7.9, z + dz * 1.1), q, one); arm.setMatrixAt(i, m);
      m.compose(new THREE.Vector3(x + dx * 2.1, 7.8, z + dz * 2.1), q, one); bulb.setMatrixAt(i, m);
      m.makeTranslation(x + dx * 2.6, 0.05, z + dz * 2.6); pool.setMatrixAt(i, m);
      addCircle(x, z, 0.2, 'pole');
      W.lampPts.push({ x: x + dx * 2.1, z: z + dz * 2.1 });
    });
    pole.castShadow = true; scene.add(pole, arm, bulb, pool);
    W.lampPool = poolMat; W.lampBulb = bulb;
    // street name signs at intersections
    const nameMats = {};
    const nameMat = (en, ar) => nameMats[en] || (nameMats[en] = new THREE.MeshLambertMaterial({ map: signTex([[ar, 'bold 34px sans-serif'], [en, 'bold 22px sans-serif']], '#0f6b45', '#ffffff', 256, 96), side: THREE.DoubleSide }));
    const poleG = new THREE.CylinderGeometry(0.06, 0.06, 3.4, 6), plate = new THREE.PlaneGeometry(2.2, 0.82), pMat = new THREE.MeshLambertMaterial({ color: 0x777c80 });
    for (let i = 0; i <= N; i++) for (let k = 0; k <= N; k++) {
      const x = R[i] + RW / 2 + 1.3, z = R[k] + RW / 2 + 1.3;
      const p = new THREE.Mesh(poleG, pMat); p.position.set(x, 1.85, z); scene.add(p); addCircle(x, z, 0.12, 'pole');
      const a = new THREE.Mesh(plate, nameMat(W.H[k], HA[k])); a.position.set(x, 3.2, z); scene.add(a);
      const b = new THREE.Mesh(plate, nameMat(W.V[i], VA[i])); b.position.set(x, 2.3, z); b.rotation.y = Math.PI / 2; scene.add(b);
    }
    // traffic lights around the central mosque
    W.tlights = [];
    const housing = new THREE.BoxGeometry(0.45, 1.3, 0.4), lampG = new THREE.SphereGeometry(0.13, 8, 6);
    for (const [x, z] of [[R[2], R[2]], [R[3], R[2]], [R[2], R[3]], [R[3], R[3]], [R[2], R[1]], [R[3], R[4]]]) {
      for (const [ox, oz, ry] of [[-RW / 2 - 0.6, -RW / 2 - 0.6, 0], [RW / 2 + 0.6, RW / 2 + 0.6, Math.PI]]) {
        const g = new THREE.Group(); g.position.set(x + ox, 0, z + oz); g.rotation.y = ry;
        const p = new THREE.Mesh(new THREE.CylinderGeometry(0.1, 0.12, 4.2, 6), pMat); p.position.y = 2.1; g.add(p);
        const h = new THREE.Mesh(housing, new THREE.MeshLambertMaterial({ color: 0x222 })); h.position.set(0, 4.4, 0); g.add(h);
        const L = [0xff2a1a, 0xffb800, 0x22dd55].map((c, i) => { const mm = new THREE.MeshBasicMaterial({ color: 0x222222 }); const s = new THREE.Mesh(lampG, mm); s.position.set(0, 4.8 - i * 0.4, 0.21); g.add(s); s.userData.c = c; return s; });
        scene.add(g); W.tlights.push({ L, phase: ry ? 0 : 6 }); addCircle(x + ox, z + oz, 0.15, 'pole');
      }
    }
  }

  // ---------------- outskirts ----------------
  function buildOutskirts(scene, rr) {
    const B = new Batch();
    for (let i = 0; i < 46; i++) {
      const a = rr(0, Math.PI * 2), d = rr(230, 420);
      B.add(new THREE.SphereGeometry(1, 10, 6), M.dune, Math.cos(a) * d, -rr(2, 5), Math.sin(a) * d, rr(0, 3), 0xffffff, 0, 0, 1);
      const g = B.lists.get(M.dune).slice(-1)[0];
      const sx = rr(14, 40), sy = rr(5, 12), sz = rr(10, 26);
      const p = g.attributes.position; g.computeBoundingBox(); const c = new THREE.Vector3(); g.boundingBox.getCenter(c);
      for (let k = 0; k < p.count; k++) p.setXYZ(k, c.x + (p.getX(k) - c.x) * sx, c.y + (p.getY(k) - c.y) * sy, c.z + (p.getZ(k) - c.z) * sz);
      g.computeVertexNormals();
    }
    for (let i = 0; i < 14; i++) { const a = rr(0, Math.PI * 2), d = rr(600, 800); B.add(new THREE.ConeGeometry(rr(60, 140), rr(40, 90), 5), M.plain, Math.cos(a) * d, 10, Math.sin(a) * d, rr(0, 3), 0xb08a63); }
    // billboard near the highway
    B.build(scene, false);
    const tex = signTex([['حفريات؟ اتصل ٩٤٠', 'bold 40px sans-serif'], ['REPORT DIGS & HOLES · DIAL 940', 'bold 20px sans-serif']], '#f4f1e8', '#0f7a4a', 384, 128);
    const bb = new THREE.Mesh(new THREE.PlaneGeometry(14, 4.6), new THREE.MeshLambertMaterial({ map: tex, emissive: 0xffffff, emissiveMap: tex, emissiveIntensity: 0, side: THREE.DoubleSide }));
    bb.position.set(R[2] + 14, 8, -HALF - 30); scene.add(bb); W.signMeshes.push(bb);
    const bp = new THREE.Mesh(new THREE.CylinderGeometry(0.3, 0.3, 6), new THREE.MeshLambertMaterial({ color: 0x777 })); bp.position.set(R[2] + 14, 3, -HALF - 30); scene.add(bp);
  }

  // ---------------- sky & lighting ----------------
  function buildSky(scene) {
    const g = new THREE.SphereGeometry(1200, 24, 12);
    const mat = new THREE.ShaderMaterial({
      side: THREE.BackSide, depthWrite: false, fog: false,
      uniforms: { top: { value: new THREE.Color(0x3d7fc4) }, hor: { value: new THREE.Color(0xf2d6a4) }, sunDir: { value: new THREE.Vector3(0, 1, 0) }, sunCol: { value: new THREE.Color(0xfff0c0) } },
      vertexShader: 'varying vec3 vP; void main(){ vP=normalize(position); gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
      fragmentShader: 'uniform vec3 top; uniform vec3 hor; uniform vec3 sunDir; uniform vec3 sunCol; varying vec3 vP; void main(){ float h=max(vP.y,0.0); vec3 c=mix(hor,top,pow(h,0.55)); float s=max(dot(vP,sunDir),0.0); c+=sunCol*pow(s,600.0)*1.5+sunCol*pow(s,8.0)*0.25; if(vP.y<0.0) c=hor*0.85; gl_FragColor=vec4(c,1.0); }',
    });
    W.sky = new THREE.Mesh(g, mat); W.sky.renderOrder = -1; scene.add(W.sky);
    const sp = []; for (let i = 0; i < 900; i++) { const a = Math.random() * Math.PI * 2, b = Math.random() * 0.48 * Math.PI + 0.06; sp.push(Math.cos(a) * Math.cos(b) * 1000, Math.sin(b) * 1000, Math.sin(a) * Math.cos(b) * 1000); }
    const sg = new THREE.BufferGeometry(); sg.setAttribute('position', new THREE.Float32BufferAttribute(sp, 3));
    W.stars = new THREE.Points(sg, new THREE.PointsMaterial({ color: 0xffffff, size: 2.2, sizeAttenuation: false, transparent: true, opacity: 0, fog: false, depthWrite: false }));
    scene.add(W.stars);
    W.moon = new THREE.Mesh(new THREE.SphereGeometry(22, 16, 10), new THREE.MeshBasicMaterial({ color: 0xf4f0e0, fog: false }));
    scene.add(W.moon);
    W.hemi = new THREE.HemisphereLight(0xcfe3ff, 0xc9a77a, 0.6); scene.add(W.hemi);
    W.sun = new THREE.DirectionalLight(0xffffff, 1);
    W.sun.castShadow = true; W.sun.shadow.mapSize.set(2048, 2048);
    const sc = W.sun.shadow.camera; sc.left = -70; sc.right = 70; sc.top = 70; sc.bottom = -70; sc.near = 1; sc.far = 400;
    W.sun.shadow.bias = -0.0006; W.sun.shadow.normalBias = 0.03;
    scene.add(W.sun, W.sun.target);
    scene.fog = new THREE.Fog(0xf2d6a4, 90, 520);
  }
  const C = (h) => new THREE.Color(h);
  const KEYS = [ // minute-of-day, sky top, horizon, sun color, sun int, hemi int, night factor
    [0, C(0x050912), C(0x101a2c), C(0x8fa8d8), 0.12, 0.16, 1],
    [300, C(0x0b1428), C(0x2a2a40), C(0x8fa8d8), 0.12, 0.18, 1],
    [345, C(0x2b3d66), C(0xe39a6a), C(0xffb070), 0.45, 0.3, 0.6],
    [420, C(0x4d8ad0), C(0xf2d6a4), C(0xfff0d0), 1.0, 0.55, 0],
    [720, C(0x3b7fd0), C(0xe9e2cf), C(0xffffff), 1.25, 0.62, 0],
    [1020, C(0x4c86c8), C(0xf0d3a0), C(0xffe6b8), 1.0, 0.55, 0],
    [1080, C(0x3a4a7a), C(0xf08a4a), C(0xff9a50), 0.6, 0.38, 0.35],
    [1125, C(0x141d3a), C(0x5a3a50), C(0x9fb0e0), 0.18, 0.22, 0.85],
    [1200, C(0x060b18), C(0x141c30), C(0x8fa8d8), 0.12, 0.16, 1],
    [1440, C(0x050912), C(0x101a2c), C(0x8fa8d8), 0.12, 0.16, 1],
  ];
  const _c1 = new THREE.Color(), _c2 = new THREE.Color(), _c3 = new THREE.Color();
  W.light = { night: 0 };
  W.updateSky = (minute, focus, dread) => {
    const m = ((minute % 1440) + 1440) % 1440;
    let a = KEYS[0], b = KEYS[1];
    for (let i = 0; i < KEYS.length - 1; i++) if (m >= KEYS[i][0] && m <= KEYS[i + 1][0]) { a = KEYS[i]; b = KEYS[i + 1]; break; }
    const t = (m - a[0]) / Math.max(1, b[0] - a[0]);
    const night = U.lerp(a[6], b[6], t);
    const dk = 1 - dread * 0.6;
    _c1.copy(a[1]).lerp(b[1], t).multiplyScalar(dk); _c2.copy(a[2]).lerp(b[2], t);
    _c3.set(0x1a1412); _c2.lerp(_c3, dread * 0.75);
    W.sky.material.uniforms.top.value.copy(_c1); W.sky.material.uniforms.hor.value.copy(_c2);
    W.scene.fog.color.copy(_c2);
    W.scene.fog.near = U.lerp(90, 8, dread); W.scene.fog.far = U.lerp(520 - night * 200, 60, dread);
    // sun path: rises east (+x) ~6:00, sets west ~18:00
    const ang = ((m - 360) / 720) * Math.PI;
    const sd = new THREE.Vector3(Math.cos(ang), Math.sin(ang), 0.35).normalize();
    const isNight = sd.y < 0.02;
    const ld = isNight ? new THREE.Vector3(-Math.cos(ang), -Math.sin(ang), -0.25).normalize() : sd; // moon opposite
    W.sky.material.uniforms.sunDir.value.copy(sd);
    W.sky.material.uniforms.sunCol.value.copy(a[3]).lerp(b[3], t).multiplyScalar(isNight ? 0 : 1);
    W.sun.color.copy(a[3]).lerp(b[3], t);
    W.sun.intensity = U.lerp(a[4], b[4], t) * (1 - dread * 0.75);
    W.hemi.intensity = U.lerp(a[5], b[5], t) * (1 - dread * 0.7);
    W.hemi.color.copy(_c1).lerp(_c3.set(0xffffff), 0.5);
    W.sun.position.set(focus.x + ld.x * 150, Math.max(ld.y, 0.15) * 150, focus.z + ld.z * 150);
    W.sun.target.position.set(focus.x, 0, focus.z); W.sun.target.updateMatrixWorld();
    W.moon.position.set(-sd.x * 900, -sd.y * 900, -sd.z * 900);
    W.moon.visible = isNight;
    W.stars.material.opacity = night * (1 - dread * 0.5);
    W.sky.position.set(focus.x, 0, focus.z); W.stars.position.copy(W.sky.position);
    W.light.night = night;
    const lampOn = night > 0.3 ? 1 : 0;
    W.lampPool.opacity = lampOn * 0.22 * (1 - dread * 0.8);
    M.lamp.color.setHex(lampOn ? 0xfff1c9 : 0x9a9a92);
    M.facade.emissiveIntensity = night * 0.9; M.glass.emissiveIntensity = night * 0.75;
    for (const s of W.signMeshes) s.material.emissiveIntensity = night * 0.55;
    return night;
  };

  // ---------------- traffic ----------------
  const cars = (W.cars = []);
  function carMesh(col) {
    const g = new THREE.Group();
    const body = new THREE.Mesh(new THREE.BoxGeometry(1.9, 0.7, 4.3), new THREE.MeshLambertMaterial({ color: col })); body.position.y = 0.65; g.add(body);
    const cab = new THREE.Mesh(new THREE.BoxGeometry(1.7, 0.6, 2.2), new THREE.MeshLambertMaterial({ color: 0x1d2a33 })); cab.position.set(0, 1.25, -0.2); g.add(cab);
    const wg = new THREE.CylinderGeometry(0.34, 0.34, 0.25, 10).rotateZ(Math.PI / 2), wm = new THREE.MeshLambertMaterial({ color: 0x151515 });
    for (const [x, z] of [[-0.9, 1.4], [0.9, 1.4], [-0.9, -1.4], [0.9, -1.4]]) { const w = new THREE.Mesh(wg, wm); w.position.set(x, 0.34, z); g.add(w); }
    const hl = new THREE.MeshBasicMaterial({ color: 0xfff6d0 }), tl = new THREE.MeshBasicMaterial({ color: 0xaa1010 });
    for (const x of [-0.6, 0.6]) { const h = new THREE.Mesh(new THREE.BoxGeometry(0.4, 0.15, 0.05), hl); h.position.set(x, 0.75, 2.16); g.add(h); const t = new THREE.Mesh(new THREE.BoxGeometry(0.4, 0.15, 0.05), tl); t.position.set(x, 0.75, -2.16); g.add(t); }
    g.traverse((o) => { if (o.isMesh) o.castShadow = true; });
    return g;
  }
  const DIRS = [[1, 0], [-1, 0], [0, 1], [0, -1]];
  function buildTraffic(scene) {
    const cols = [0xf4f4f4, 0xd9d9d9, 0x1b1b1b, 0x8c1c1c, 0x2b4a7a, 0xc9b28a, 0x6b6f73, 0xf4f4f4, 0x3a5a40, 0xffffff, 0x9a9a9a, 0x5a2a2a];
    for (let n = 0; n < 12; n++) {
      const mesh = carMesh(cols[n]); scene.add(mesh);
      const i = 1 + (n % 4), k = 1 + Math.floor(n / 4) % 4;
      const c = { mesh, ni: i, nk: k, dir: DIRS[n % 4], t: Math.random(), speed: U.rand(8, 11), wait: 0, col: { x: 0, z: 0, r: 1.6, tag: 'car' } };
      pickNext(c, true); cars.push(c); W.dynamic.push(c.col);
    }
  }
  function pickNext(c, first) {
    // from node (ni,nk), choose a direction
    const opts = DIRS.filter((d) => {
      const ti = c.ni + d[0], tk = c.nk + d[1];
      if (ti < 0 || ti > N || tk < 0 || tk > N) return false;
      return first || !(d[0] === -c.dir[0] && d[1] === -c.dir[1]);
    });
    c.dir = U.pick(opts.length ? opts : DIRS.filter((d) => { const ti = c.ni + d[0], tk = c.nk + d[1]; return ti >= 0 && ti <= N && tk >= 0 && tk <= N; }));
    c.t = 0;
  }
  W.updateTraffic = (dt, obstacles, minute) => {
    // traffic lights cycle
    for (const tl of W.tlights) { const ph = (minute * 2 + tl.phase) % 12; const st = ph < 5 ? 2 : ph < 6 ? 1 : 0; tl.L.forEach((s, i) => s.material.color.setHex(i === st ? s.userData.c : 0x222222)); }
    for (const c of cars) {
      const ax = R[c.ni], az = R[c.nk], bx = R[c.ni + c.dir[0]], bz = R[c.nk + c.dir[1]];
      const fx = c.dir[0], fz = c.dir[1], rx = -fz, rz = fx; // right-hand side
      const x = U.lerp(ax, bx, c.t) + rx * 3.5, z = U.lerp(az, bz, c.t) + rz * 3.5;
      // look ahead for obstacles in lane
      let blocked = false;
      for (const o of obstacles) {
        const dx = o.x - x, dz = o.z - z, ahead = dx * fx + dz * fz, side = Math.abs(dx * rx + dz * rz);
        if (ahead > 0 && ahead < (o.ahead || 11) && side < (o.w || 2.6)) { blocked = true; break; }
      }
      for (const o of cars) if (o !== c) { const dx = o.mesh.position.x - x, dz = o.mesh.position.z - z, ahead = dx * fx + dz * fz, side = Math.abs(dx * rx + dz * rz); if (ahead > 0 && ahead < 8 && side < 1.6) { blocked = true; break; } }
      if (blocked) {
        c.wait += dt;
        if (c.wait > 5) { // give up: U-turn
          c.ni += c.dir[0]; c.nk += c.dir[1]; c.dir = [-c.dir[0], -c.dir[1]]; c.t = 1 - c.t; c.wait = 0;
          if (Math.random() < 0.5) G.Audio.play('horn', { x, y: 1, z }, 0.5);
        }
      } else { c.wait = 0; c.t += (c.speed * dt) / P; }
      if (c.t >= 1) { c.ni += c.dir[0]; c.nk += c.dir[1]; pickNext(c); }
      const nx = U.lerp(R[c.ni], R[c.ni + c.dir[0]], c.t) + -c.dir[1] * 3.5, nz = U.lerp(R[c.nk], R[c.nk + c.dir[1]], c.t) + c.dir[0] * 3.5;
      c.mesh.position.set(nx, 0.02, nz);
      const want = Math.atan2(c.dir[0], c.dir[1]);
      c.mesh.rotation.y += U.angDiff(c.mesh.rotation.y, want) * Math.min(1, dt * 8);
      c.col.x = nx; c.col.z = nz;
    }
  };
})();

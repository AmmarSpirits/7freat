class_name Furniture
## Reusable interior/exterior furniture for HAFRIYAT, batched into a MeshBatch (one draw call per
## material). Everything is placed with a position + yaw (multiples of 90° when it needs collision).
## Materials come from a dictionary built by HQ (plain, wood, metal, fabric, leather, screen, glass,
## light, chrome, plant...). Rounded parts use cached primitive meshes so seats, cushions, pots and
## lamps read as soft, finished objects rather than raw blocks.

static var _meshes := {}

static func _cm(key: String, ctor: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = ctor.call()
	return _meshes[key]

static func rbox(w: float, h: float, d: float, r := 0.03) -> Mesh:
	## rounded box (bevelled cushion / desk edge look). The corner radius can't exceed half the
	## smallest side: beyond that the flat-face offsets went negative and the box turned inside out
	## (outer faces culled: hollow-looking head/tail lights, grilles, thin trims)
	r = minf(r, minf(w, minf(h, d)) * 0.5)
	return _cm("rb%.3f_%.3f_%.3f_%.3f" % [w, h, d, r], func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		# the faces stay flat whatever the tessellation; segments only round the edges, so small
		# radii (desk tops, armrests, cushions) need far fewer (measured: HQ interior 152k → see log)
		sm.radial_segments = 8 if r <= 0.02 else (12 if r <= 0.05 else 16)
		sm.rings = sm.radial_segments / 2
		var arr := sm.surface_get_arrays(0)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var N: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var I: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var half := Vector3(w / 2 - r, h / 2 - r, d / 2 - r)
		for k in I.size():
			var v: Vector3 = V[I[k]]
			var p := Vector3(signf(v.x) * half.x, signf(v.y) * half.y, signf(v.z) * half.z) + v * r
			st.set_normal(N[I[k]])
			st.set_uv(Vector2(p.x + p.z, p.y))
			st.add_vertex(p)
		st.index()
		return st.commit())

static func cyl(rt: float, rb: float, h: float, seg := 14) -> Mesh:
	return _cm("cy%.3f_%.3f_%.3f_%d" % [rt, rb, h, seg], func(): return U.cyl(rt, rb, h, seg))

static func sph(r: float, seg := 12) -> Mesh:
	return _cm("sp%.3f_%d" % [r, seg], func(): return U.sphere(r, seg, maxi(6, seg / 2)))

static func cap(r: float, h: float) -> Mesh:
	return _cm("ca%.3f_%.3f" % [r, h], func(): return U.capsule(r, h))

## place helper: local offset → world transform
static func xf(p: Vector3, ry: float, local: Vector3, extra := Basis.IDENTITY) -> Transform3D:
	var b := Basis(Vector3.UP, ry)
	return Transform3D(b * extra, p + b * local)

static func put(B: MeshBatch, mesh: Mesh, mat: Material, p: Vector3, ry: float, local: Vector3, col: Color, extra := Basis.IDENTITY) -> void:
	B.add_mesh(mesh, mat, xf(p, ry, local, extra), col)

static func bx(B: MeshBatch, mat: Material, p: Vector3, ry: float, local: Vector3, size: Vector3, col: Color) -> void:
	B.box(mat, p + Basis(Vector3.UP, ry) * local, size, col, ry)

# ------------------------------------------------------------------ office
static func desk(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, w := 1.6, d := 0.8, top := Color("#e8e4dc"), pc := true, clutter := 0) -> void:
	put(B, rbox(w, 0.04, d, 0.012), M.wood, p, ry, Vector3(0, 0.74, 0), top)
	for sx in [-1, 1]:
		bx(B, M.metal, p, ry, Vector3(sx * (w / 2 - 0.05), 0.37, 0), Vector3(0.05, 0.72, d - 0.1), Color("#6f757b"))
	bx(B, M.plain, p, ry, Vector3(0, 0.45, -d / 2 + 0.04), Vector3(w - 0.12, 0.5, 0.02), Color("#cfcac0"))
	# drawer pedestal
	put(B, rbox(0.42, 0.6, d - 0.12, 0.01), M.plain, p, ry, Vector3(w / 2 - 0.3, 0.32, 0.02), Color("#d9d5cc"))
	for i in 3:
		bx(B, M.chrome, p, ry, Vector3(w / 2 - 0.3, 0.5 - i * 0.18, d / 2 - 0.035), Vector3(0.14, 0.015, 0.015), Color("#b9bdc1"))
	if pc:
		monitor(B, M, p, ry, Vector3(0.05, 0.76, -d / 2 + 0.22))
		bx(B, M.plain, p, ry, Vector3(0.05, 0.765, 0.1), Vector3(0.44, 0.018, 0.15), Color("#2b2e33"))     # keyboard
		put(B, rbox(0.06, 0.025, 0.1, 0.012), M.plain, p, ry, Vector3(0.38, 0.77, 0.12), Color("#2b2e33"))  # mouse
	var r := int(abs(p.x * 7.3 + p.z * 3.1)) % 4
	if clutter > 0 or r == 0:
		papers(B, M, p, ry, Vector3(-w / 2 + 0.3, 0.76, 0.05))
	if r == 1 or clutter > 1:
		put(B, cyl(0.04, 0.035, 0.1, 10), M.plain, p, ry, Vector3(-w / 2 + 0.2, 0.81, -0.2), Color("#f4f1ea"))   # mug / tea glass
	if r == 2:
		put(B, cyl(0.05, 0.06, 0.12, 10), M.plain, p, ry, Vector3(-w / 2 + 0.18, 0.82, -0.22), Color("#2d6b52"))  # pen holder
		for k in 3:
			bx(B, M.plain, p, ry, Vector3(-w / 2 + 0.17 + k * 0.012, 0.9, -0.22), Vector3(0.006, 0.12, 0.006), [Color("#1a4fa0"), Color("#b3261e"), Color("#222222")][k])

static func monitor(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, local: Vector3, wide := 0.56) -> void:
	put(B, cyl(0.09, 0.11, 0.015, 12), M.metal, p, ry, local + Vector3(0, 0.0075, 0), Color("#3a3d42"))
	bx(B, M.metal, p, ry, local + Vector3(0, 0.17, -0.02), Vector3(0.04, 0.3, 0.03), Color("#3a3d42"))
	put(B, rbox(wide, 0.34, 0.035, 0.01), M.plain, p, ry, local + Vector3(0, 0.36, 0.0), Color("#1d1f22"))
	bx(B, M.screen, p, ry, local + Vector3(0, 0.365, 0.019), Vector3(wide - 0.04, 0.3, 0.004), Color.WHITE)

static func papers(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, local: Vector3) -> void:
	for i in 4:
		var c := Color("#f7f6f1") if i % 2 else Color("#eeeadf")
		B.box(M.plain, p + Basis(Vector3.UP, ry) * (local + Vector3(i * 0.01, i * 0.004, i * 0.006)), Vector3(0.21, 0.004, 0.297), c, ry + 0.08 * i - 0.1)
	bx(B, M.plain, p, ry, local + Vector3(0.18, 0.012, -0.02), Vector3(0.24, 0.024, 0.31), Color("#1f5f9e"))   # folder

static func office_chair(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, col := Color("#2a2d33")) -> void:
	# five-star base on casters, gas lift, contoured seat and backrest, armrests
	for i in 5:
		var a := i * TAU / 5.0
		var dir := Vector3(sin(a), 0, cos(a))
		B.add_mesh(cyl(0.018, 0.022, 0.3, 6), M.metal, Transform3D(Basis(Vector3.UP, ry + a) * Basis(Vector3.RIGHT, PI / 2), p + Basis(Vector3.UP, ry) * (dir * 0.15 + Vector3(0, 0.07, 0))), Color("#2b2b2b"))
		put(B, sph(0.028, 8), M.plain, p, ry, dir * 0.3 + Vector3(0, 0.03, 0), Color("#151515"))
	put(B, cyl(0.025, 0.025, 0.32, 8), M.chrome, p, ry, Vector3(0, 0.24, 0), Color("#a8adb2"))
	put(B, rbox(0.5, 0.09, 0.48, 0.04), M.fabric, p, ry, Vector3(0, 0.46, 0), col)
	put(B, rbox(0.46, 0.52, 0.07, 0.035), M.fabric, p, ry, Vector3(0, 0.82, -0.26), col, Basis(Vector3.RIGHT, -0.12))
	bx(B, M.metal, p, ry, Vector3(0, 0.6, -0.25), Vector3(0.06, 0.25, 0.03), Color("#2b2b2b"))
	for sx in [-1, 1]:
		put(B, rbox(0.05, 0.03, 0.26, 0.012), M.plain, p, ry, Vector3(sx * 0.25, 0.66, 0.0), Color("#1b1b1b"))
		bx(B, M.metal, p, ry, Vector3(sx * 0.25, 0.57, -0.05), Vector3(0.025, 0.18, 0.025), Color("#2b2b2b"))

static func guest_chair(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, col := Color("#7d8a96")) -> void:
	put(B, rbox(0.48, 0.08, 0.46, 0.03), M.fabric, p, ry, Vector3(0, 0.45, 0), col)
	put(B, rbox(0.46, 0.4, 0.06, 0.03), M.fabric, p, ry, Vector3(0, 0.75, -0.21), col, Basis(Vector3.RIGHT, -0.08))
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			bx(B, M.chrome, p, ry, Vector3(sx * 0.2, 0.21, sz * 0.19), Vector3(0.025, 0.42, 0.025), Color("#b5babd"))

static func sofa(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, w := 2.0, col := Color("#2f6b55")) -> void:
	var dk := col.darkened(0.15)
	put(B, rbox(w, 0.26, 0.86, 0.06), M.fabric, p, ry, Vector3(0, 0.25, 0), dk)
	var n := maxi(1, int(round((w - 0.4) / 0.62)))
	var cw := (w - 0.36) / n
	for i in n:
		var x := -w / 2 + 0.18 + cw * (i + 0.5)
		put(B, rbox(cw - 0.02, 0.15, 0.62, 0.06), M.fabric, p, ry, Vector3(x, 0.45, 0.08), col)
		put(B, rbox(cw - 0.03, 0.44, 0.2, 0.08), M.fabric, p, ry, Vector3(x, 0.66, -0.3), col, Basis(Vector3.RIGHT, -0.12))
	for sx in [-1, 1]:
		put(B, rbox(0.2, 0.42, 0.86, 0.08), M.fabric, p, ry, Vector3(sx * (w / 2 - 0.1), 0.46, 0), dk)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			put(B, cyl(0.025, 0.02, 0.1, 8), M.metal, p, ry, Vector3(sx * (w / 2 - 0.08), 0.05, sz * 0.36), Color("#2b2b2b"))

static func coffee_table(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, w := 1.1, d := 0.6) -> void:
	put(B, rbox(w, 0.04, d, 0.015), M.wood, p, ry, Vector3(0, 0.42, 0), Color("#6d4c35"))
	put(B, rbox(w - 0.1, 0.02, d - 0.1, 0.01), M.wood, p, ry, Vector3(0, 0.12, 0), Color("#6d4c35"))
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			bx(B, M.metal, p, ry, Vector3(sx * (w / 2 - 0.06), 0.21, sz * (d / 2 - 0.06)), Vector3(0.03, 0.42, 0.03), Color("#2b2b2b"))
	# Arabic coffee set: dallah + cups on a tray
	put(B, rbox(0.4, 0.015, 0.28, 0.006), M.chrome, p, ry, Vector3(0.15, 0.45, 0), Color("#c9a54a"))
	dallah(B, M, p, ry, Vector3(0.08, 0.46, 0))
	for k in 3:
		put(B, cyl(0.022, 0.016, 0.035, 8), M.plain, p, ry, Vector3(0.22 + (k % 2) * 0.06, 0.475, -0.06 + k * 0.05), Color("#f3efe6"))

static func dallah(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, local: Vector3) -> void:
	put(B, cyl(0.06, 0.075, 0.1, 12), M.chrome, p, ry, local + Vector3(0, 0.05, 0), Color("#d4b25a"))
	put(B, cyl(0.035, 0.06, 0.08, 12), M.chrome, p, ry, local + Vector3(0, 0.14, 0), Color("#d4b25a"))
	put(B, sph(0.03, 8), M.chrome, p, ry, local + Vector3(0, 0.2, 0), Color("#d4b25a"))
	B.add_mesh(cyl(0.008, 0.015, 0.14, 6), M.chrome, xf(p, ry, local + Vector3(0, 0.13, 0.08), Basis(Vector3.RIGHT, 0.9)), Color("#d4b25a"))

static func plant(B: MeshBatch, M: Dictionary, p: Vector3, size := 1.0, pot := Color("#e9e4da")) -> void:
	put(B, cyl(0.2 * size, 0.15 * size, 0.42 * size, 14), M.plain, p, 0, Vector3(0, 0.21 * size, 0), pot)
	put(B, cyl(0.19 * size, 0.19 * size, 0.02, 14), M.plain, p, 0, Vector3(0, 0.41 * size, 0), Color("#4a3628"))
	var h := 0.9 * size
	for i in 9:
		var a := i * 2.399
		var tilt := 0.35 + (i % 3) * 0.18
		var leaf := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, tilt)
		var base := p + Vector3(0, 0.42 * size, 0)
		B.add_mesh(sph(0.11 * size, 8), M.leaf, Transform3D(leaf * Basis.from_scale(Vector3(0.45, 2.6, 0.18) * size), base + leaf * Vector3(0, 0.26 * size, 0)), Color("#3f7d3a") if i % 2 else Color("#4f9445"))
	put(B, cyl(0.012, 0.018, h * 0.6, 6), M.plain, p, 0, Vector3(0, 0.42 * size + h * 0.3, 0), Color("#5b4a2e"))

static func palm_pot(B: MeshBatch, M: Dictionary, p: Vector3) -> void:
	put(B, rbox(0.7, 0.6, 0.7, 0.05), M.plain, p, 0, Vector3(0, 0.3, 0), Color("#d9cdb6"))
	for i in 7:
		var y := 0.6 + i * 0.22
		put(B, cyl(0.07, 0.09, 0.23, 8), M.plain, p, 0, Vector3(0, y + 0.11, 0), Color("#7b5a3a") if i % 2 else Color("#6d4f33"))
	var top := p + Vector3(0, 2.15, 0)
	for i in 9:
		var ang := i * TAU / 9.0
		var bas := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, 0.5 + (i % 2) * 0.25)
		B.add_mesh(sph(0.2, 8), M.leaf, Transform3D(bas * Basis.from_scale(Vector3(0.7, 0.08, 4.0)), top + bas * Vector3(0, 0, 0.75)), Color("#4f7a2e") if i % 2 else Color("#64903a"))

static func filing_cabinet(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, drawers := 4, col := Color("#b9bec3")) -> void:
	var h := drawers * 0.33 + 0.04
	put(B, rbox(0.47, h, 0.62, 0.012), M.metal, p, ry, Vector3(0, h / 2, 0), col)
	for i in drawers:
		var y := 0.2 + i * 0.33
		bx(B, M.metal, p, ry, Vector3(0, y, 0.312), Vector3(0.43, 0.3, 0.01), col.lightened(0.06))
		bx(B, M.chrome, p, ry, Vector3(0, y + 0.08, 0.322), Vector3(0.14, 0.022, 0.02), Color("#d6d9dc"))
		bx(B, M.plain, p, ry, Vector3(0, y + 0.03, 0.319), Vector3(0.08, 0.035, 0.005), Color("#f3f1ea"))

static func bookshelf(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, w := 1.6, h := 2.0, binders := true) -> void:
	var wood := Color("#8a6a4a")
	bx(B, M.wood, p, ry, Vector3(0, h / 2, -0.17), Vector3(w, h, 0.02), wood.darkened(0.1))
	for sx in [-1, 1]:
		bx(B, M.wood, p, ry, Vector3(sx * (w / 2 - 0.015), h / 2, 0), Vector3(0.03, h, 0.36), wood)
	var shelves := int(h / 0.4)
	var cols := [Color("#1f5f9e"), Color("#0f7a4a"), Color("#b3261e"), Color("#d8a42a"), Color("#3b3f44"), Color("#e8e4da")]
	for i in shelves + 1:
		var y := 0.03 + i * (h - 0.06) / shelves
		bx(B, M.wood, p, ry, Vector3(0, y, 0), Vector3(w - 0.03, 0.03, 0.34), wood)
		if i < shelves and binders:
			var x := -w / 2 + 0.06
			var k := int(abs(p.x * 13 + p.z * 7 + i * 5))
			while x < w / 2 - 0.12:
				var bw := 0.055 + float((k * 7) % 4) * 0.012
				var bh := 0.29 - float((k * 3) % 3) * 0.02
				bx(B, M.plain, p, ry, Vector3(x + bw / 2, y + 0.015 + bh / 2, 0.02), Vector3(bw - 0.006, bh, 0.27), cols[k % cols.size()])
				x += bw
				k += 3
				if k % 11 == 0:
					x += 0.12

static func water_cooler(B: MeshBatch, M: Dictionary, p: Vector3, ry: float) -> void:
	put(B, rbox(0.32, 1.0, 0.34, 0.03), M.plain, p, ry, Vector3(0, 0.5, 0), Color("#eceff1"))
	put(B, cyl(0.13, 0.13, 0.42, 16), M.glass, p, ry, Vector3(0, 1.22, 0), Color(0.55, 0.78, 0.95, 0.55))
	bx(B, M.plain, p, ry, Vector3(-0.06, 0.82, 0.17), Vector3(0.04, 0.05, 0.03), Color("#2a6fb5"))
	bx(B, M.plain, p, ry, Vector3(0.06, 0.82, 0.17), Vector3(0.04, 0.05, 0.03), Color("#c62828"))

static func printer(B: MeshBatch, M: Dictionary, p: Vector3, ry: float) -> void:
	put(B, rbox(0.62, 0.7, 0.55, 0.03), M.plain, p, ry, Vector3(0, 0.35, 0), Color("#d9dcde"))
	put(B, rbox(0.6, 0.18, 0.5, 0.03), M.plain, p, ry, Vector3(0, 0.79, 0), Color("#eceeef"))
	bx(B, M.screen, p, ry, Vector3(0.18, 0.89, 0.2), Vector3(0.14, 0.01, 0.08), Color.WHITE)
	bx(B, M.plain, p, ry, Vector3(-0.05, 0.72, 0.29), Vector3(0.34, 0.01, 0.1), Color("#fbfbf8"))

static func trash_bin(B: MeshBatch, M: Dictionary, p: Vector3) -> void:
	put(B, cyl(0.15, 0.13, 0.38, 12), M.metal, p, 0, Vector3(0, 0.19, 0), Color("#6c7177"))

static func ceiling_panel(B: MeshBatch, M: Dictionary, p: Vector3, w := 1.2, d := 0.6) -> void:
	B.box(M.plain, p + Vector3(0, 0.02, 0), Vector3(w + 0.06, 0.04, d + 0.06), Color("#d9dcde"))
	B.box(M.light, p, Vector3(w, 0.03, d), Color.WHITE)

static func meeting_table(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, w := 4.2, d := 1.4) -> void:
	put(B, rbox(w, 0.06, d, 0.03), M.wood, p, ry, Vector3(0, 0.75, 0), Color("#5e4130"))
	for sx in [-1, 1]:
		put(B, rbox(0.12, 0.7, d * 0.6, 0.03), M.metal, p, ry, Vector3(sx * (w / 2 - 0.5), 0.37, 0), Color("#2f3338"))
	for k in 3:
		bx(B, M.plain, p, ry, Vector3(-w / 2 + 0.7 + k * 1.3, 0.79, 0), Vector3(0.14, 0.03, 0.08), Color("#1d1f22"))   # mic / sockets
		papers(B, M, p, ry, Vector3(-w / 2 + 0.6 + k * 1.4, 0.785, -d / 2 + 0.28))

static func screen_tv(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, w := 1.6, h := 0.92, mat: Material = null) -> void:
	put(B, rbox(w + 0.06, h + 0.06, 0.06, 0.012), M.plain, p, ry, Vector3.ZERO, Color("#151719"))
	bx(B, mat if mat else M.screen, p, ry, Vector3(0, 0, 0.032), Vector3(w, h, 0.004), Color.WHITE)

static func poster(B: MeshBatch, M: Dictionary, mat: Material, p: Vector3, ry: float, w: float, h: float, frame := Color("#2b2b2b")) -> void:
	B.box(M.plain, p - Basis(Vector3.UP, ry) * Vector3(0, 0, 0.006), Vector3(w + 0.06, h + 0.06, 0.012), frame, ry)
	B.box(mat, p + Basis(Vector3.UP, ry) * Vector3(0, 0, 0.002), Vector3(w, h, 0.006), Color.WHITE, ry)

static func toilet(B: MeshBatch, M: Dictionary, p: Vector3, ry: float) -> void:
	put(B, rbox(0.38, 0.4, 0.5, 0.12), M.ceramic, p, ry, Vector3(0, 0.2, 0.05), Color("#f6f6f4"))
	put(B, rbox(0.4, 0.04, 0.52, 0.15), M.ceramic, p, ry, Vector3(0, 0.42, 0.06), Color("#ffffff"))
	put(B, rbox(0.42, 0.38, 0.17, 0.04), M.ceramic, p, ry, Vector3(0, 0.62, -0.22), Color("#f6f6f4"))

static func sink_counter(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, n := 2) -> void:
	var w := n * 0.8
	put(B, rbox(w, 0.06, 0.55, 0.02), M.stone_top, p, ry, Vector3(0, 0.86, 0), Color("#d8d3ca"))
	bx(B, M.plain, p, ry, Vector3(0, 0.45, -0.05), Vector3(w, 0.8, 0.45), Color("#7c6a58"))
	for i in n:
		var x := -w / 2 + 0.4 + i * 0.8
		put(B, cyl(0.2, 0.15, 0.12, 16), M.ceramic, p, ry, Vector3(x, 0.92, 0.03), Color("#fbfbfa"))
		put(B, cyl(0.015, 0.015, 0.2, 8), M.chrome, p, ry, Vector3(x, 1.0, -0.17), Color("#d9dde0"))
		bx(B, M.chrome, p, ry, Vector3(x, 1.1, -0.11), Vector3(0.025, 0.025, 0.14), Color("#d9dde0"))
	bx(B, M.mirror, p, ry, Vector3(0, 1.55, -0.26), Vector3(w - 0.1, 0.9, 0.02), Color.WHITE)

static func stall(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, w := 1.0, d := 1.5) -> void:
	var c := Color("#7f8c99")
	for sx in [-1, 1]:
		bx(B, M.plain, p, ry, Vector3(sx * w / 2, 1.05, 0), Vector3(0.03, 1.8, d), c)
	bx(B, M.plain, p, ry, Vector3(0.12, 1.05, d / 2), Vector3(w - 0.3, 1.8, 0.03), c.lightened(0.06))   # door (closed)
	bx(B, M.chrome, p, ry, Vector3(-w / 2 + 0.38, 1.05, d / 2 + 0.03), Vector3(0.03, 0.12, 0.03), Color("#d9dde0"))
	toilet(B, M, p, ry + PI)

static func kitchenette(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, w := 2.6) -> void:
	put(B, rbox(w, 0.05, 0.62, 0.015), M.stone_top, p, ry, Vector3(0, 0.92, 0), Color("#e6e1d6"))
	bx(B, M.wood, p, ry, Vector3(0, 0.45, -0.02), Vector3(w, 0.86, 0.58), Color("#f1ede4"))
	for i in int(w / 0.6):
		bx(B, M.chrome, p, ry, Vector3(-w / 2 + 0.3 + i * 0.6, 0.78, 0.275), Vector3(0.18, 0.015, 0.015), Color("#b9bdc1"))
	bx(B, M.wood, p, ry, Vector3(0, 1.85, -0.14), Vector3(w, 0.7, 0.35), Color("#f1ede4"))
	put(B, cyl(0.2, 0.17, 0.1, 14), M.chrome, p, ry, Vector3(-w / 2 + 0.55, 0.95, 0.02), Color("#c9ced2"))       # sink
	put(B, rbox(0.3, 0.38, 0.34, 0.03), M.plain, p, ry, Vector3(w / 2 - 0.35, 1.14, -0.05), Color("#2b2e33"))  # coffee machine
	dallah(B, M, p, ry, Vector3(w / 2 - 0.8, 0.945, 0.05))
	for k in 4:
		put(B, cyl(0.03, 0.025, 0.07, 8), M.glass, p, ry, Vector3(-0.2 + k * 0.09, 0.98, 0.1), Color(0.9, 0.6, 0.3, 0.7))
	put(B, rbox(0.7, 1.9, 0.68, 0.03), M.metal, p, ry, Vector3(w / 2 + 0.4, 0.95, 0), Color("#d8dbde"))     # fridge
	bx(B, M.chrome, p, ry, Vector3(w / 2 + 0.12, 1.2, 0.35), Vector3(0.025, 0.5, 0.03), Color("#b9bdc1"))

static func round_table(B: MeshBatch, M: Dictionary, p: Vector3, r := 0.5) -> void:
	put(B, cyl(r, r, 0.04, 24), M.wood, p, 0, Vector3(0, 0.74, 0), Color("#e9e4da"))
	put(B, cyl(0.04, 0.04, 0.72, 8), M.metal, p, 0, Vector3(0, 0.37, 0), Color("#2b2b2b"))
	put(B, cyl(0.25, 0.25, 0.02, 16), M.metal, p, 0, Vector3(0, 0.01, 0), Color("#2b2b2b"))

static func drafting_table(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, plan: Material) -> void:
	for sx in [-1, 1]:
		bx(B, M.metal, p, ry, Vector3(sx * 0.62, 0.45, 0), Vector3(0.05, 0.9, 0.7), Color("#3a3d42"))
	B.add_mesh(rbox(1.4, 0.035, 0.95, 0.01), M.wood, xf(p, ry, Vector3(0, 0.98, 0), Basis(Vector3.RIGHT, 0.32)), Color("#e8e4dc"))
	B.add_mesh(rbox(1.2, 0.004, 0.8, 0.001), plan, xf(p, ry, Vector3(0, 1.0, 0.007), Basis(Vector3.RIGHT, 0.32)), Color.WHITE)

static func hard_hat_rack(B: MeshBatch, M: Dictionary, p: Vector3, ry: float) -> void:
	bx(B, M.wood, p, ry, Vector3(0, 1.4, 0), Vector3(1.2, 0.05, 0.25), Color("#8a6a4a"))
	var cols := [Color("#f4f4ef"), Color("#f2c230"), Color("#f4f4ef")]
	for i in 3:
		put(B, sph(0.14, 12), M.plain, p, ry, Vector3(-0.4 + i * 0.4, 1.5, 0.02), cols[i], Basis().scaled(Vector3(1, 0.7, 1.1)))
	for i in 2:
		bx(B, M.fabric, p, ry, Vector3(-0.2 + i * 0.4, 1.05, 0.06), Vector3(0.36, 0.62, 0.05), Color("#c9f230"))  # hi-vis vests

static func bollard(B: MeshBatch, M: Dictionary, p: Vector3) -> void:
	put(B, cyl(0.11, 0.12, 0.9, 12), M.metal, p, 0, Vector3(0, 0.45, 0), Color("#3b3f44"))
	put(B, cyl(0.115, 0.115, 0.06, 12), M.plain, p, 0, Vector3(0, 0.78, 0), Color("#f2c230"))

static func bench(B: MeshBatch, M: Dictionary, p: Vector3, ry: float, w := 1.8) -> void:
	put(B, rbox(w, 0.06, 0.45, 0.02), M.wood, p, ry, Vector3(0, 0.45, 0), Color("#8a6a4a"))
	for sx in [-1, 1]:
		bx(B, M.stone_top, p, ry, Vector3(sx * (w / 2 - 0.2), 0.21, 0), Vector3(0.2, 0.42, 0.42), Color("#cfc4b0"))

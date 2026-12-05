class_name CarModel
## City cars: sedan, SUV, hatchback, family pickup, delivery van and taxi. Each kind is built once
## from extruded side profiles (TruckModel.extrude: chamfered edges, curved wheel arches) into a set
## of single-material meshes that every car of that kind shares; paint colour comes from vertex
## colour, so colour variety costs nothing. Moving cars get their wheels as separate spinning nodes;
## parked cars are merged whole into their block's MeshBatch.

const NEAR := 70.0         # moving cars switch to the proxy beyond this distance
const NEAR_PARKED := 110.0 # parked cars (batched per block) switch at this distance
const KINDS := ["sedan", "suv", "hatch", "pickup", "van", "taxi"]

# per kind: length, half width, wheel radius, front / rear axle z, sill, lower profile, greenhouse
const SPEC := {
	"sedan": {"hw": 0.9, "wr": 0.33, "fz": 1.38, "rz": -1.36, "sill": 0.3,
		"lower": [[2.3, 0.36], [2.34, 0.62], [2.24, 0.78], [1.15, 0.88], [-1.55, 0.92], [-2.2, 0.86], [-2.3, 0.4]],
		"glass": [[1.15, 0.88], [0.32, 1.38], [-0.72, 1.4], [-1.55, 0.92]]},
	"taxi": {"hw": 0.9, "wr": 0.33, "fz": 1.38, "rz": -1.36, "sill": 0.3,
		"lower": [[2.3, 0.36], [2.34, 0.62], [2.24, 0.78], [1.15, 0.88], [-1.55, 0.92], [-2.2, 0.86], [-2.3, 0.4]],
		"glass": [[1.15, 0.88], [0.32, 1.38], [-0.72, 1.4], [-1.55, 0.92]]},
	"suv": {"hw": 0.96, "wr": 0.39, "fz": 1.48, "rz": -1.42, "sill": 0.42,
		"lower": [[2.42, 0.48], [2.46, 0.82], [2.38, 1.0], [1.3, 1.08], [-2.32, 1.12], [-2.42, 0.95], [-2.44, 0.5]],
		"glass": [[1.3, 1.08], [0.58, 1.72], [-2.05, 1.76], [-2.32, 1.12]]},
	"hatch": {"hw": 0.86, "wr": 0.31, "fz": 1.25, "rz": -1.2, "sill": 0.3,
		"lower": [[2.0, 0.36], [2.04, 0.62], [1.94, 0.78], [1.0, 0.88], [-1.88, 0.94], [-2.02, 0.8], [-2.04, 0.4]],
		"glass": [[1.0, 0.88], [0.2, 1.4], [-1.55, 1.38], [-1.88, 0.94]]},
	"pickup": {"hw": 0.92, "wr": 0.37, "fz": 1.62, "rz": -1.55, "sill": 0.42,
		"lower": [[2.62, 0.5], [2.66, 0.82], [2.58, 1.0], [1.5, 1.08], [-2.6, 1.1], [-2.65, 0.5]],
		"glass": [[1.5, 1.08], [0.85, 1.7], [-0.5, 1.72], [-0.62, 1.1]]},
	"van": {"hw": 0.95, "wr": 0.35, "fz": 1.7, "rz": -1.5, "sill": 0.38,
		"lower": [[2.45, 0.45], [2.5, 0.86], [2.32, 1.06], [1.92, 1.12], [1.35, 2.06], [-2.42, 2.08], [-2.48, 1.9], [-2.5, 0.45]],
		"glass": [[1.93, 1.13], [1.36, 2.02], [0.9, 2.02], [0.9, 1.13]]},
}

static var _cache := {}
static var _mats := {}
static var _wheels := {}

static func mats() -> Dictionary:
	if not _mats.is_empty():
		return _mats
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true   # vertex colours are sRGB hex values
	paint.roughness = 0.3
	paint.metallic = 0.25
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.8
	paint.clearcoat_roughness = 0.1
	_mats.paint = paint
	# trim parts keep their own albedo (MeshBatch writes white vertex colours over everything)
	var vc := func(col: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metal
		return m
	_mats.trim = vc.call(Color("#1c1e21"), 0.55)
	_mats.rubber = vc.call(Color("#141517"), 0.92)
	_mats.chrome = vc.call(Color("#d9dde0"), 0.12, 1.0)
	_mats.alloy = vc.call(Color("#b4b9bf"), 0.3, 0.85)
	_mats.barrel = vc.call(Color("#3a3d40"), 0.5, 0.6)
	_mats.taxi_sign = vc.call(Color("#f2c200"), 0.4)
	_mats.seat = vc.call(Color("#2e3034"), 0.9)
	# what the build materials collapse into (vertex-coloured), to keep draw calls per car low
	var dark := StandardMaterial3D.new()
	dark.vertex_color_use_as_albedo = true
	dark.vertex_color_is_srgb = true   # vertex colours are sRGB hex values
	dark.roughness = 0.6
	dark.metallic = 0.2
	_mats.dark = dark
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true   # vertex colours are sRGB hex values
	metal.roughness = 0.22
	metal.metallic = 0.9
	_mats.metal = metal
	_mats.remap = {_mats.trim: [dark, Color("#1c1e21")], _mats.rubber: [dark, Color("#141517")], _mats.seat: [dark, Color("#2e3034")],
		_mats.barrel: [dark, Color("#3a3d40")], _mats.taxi_sign: [dark, Color("#f2c200")],
		_mats.chrome: [metal, Color("#d9dde0")], _mats.alloy: [metal, Color("#b4b9bf")]}
	var g := StandardMaterial3D.new()
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.albedo_color = Color(0.04, 0.06, 0.08, 0.9)
	g.roughness = 0.04
	g.metallic_specular = 0.9
	_mats.glass = g
	var plate := StandardMaterial3D.new()
	plate.albedo_texture = _plate_tex()
	plate.roughness = 0.5
	_mats.plate = plate
	var head := U.emissive(Color("#fff6d0"), 1.0)
	head.albedo_color = Color("#dfe6ea")
	_mats.head = head
	var tail := U.emissive(Color("#c01010"), 0.6)
	tail.albedo_color = Color("#6a1010")
	_mats.tail = tail
	return _mats

## Saudi plates as [digits, Latin letters]; the Arabic row is derived (one cell per character, each
## Arabic character directly above its Latin equivalent, as on the real plate). The last row is the
## municipality truck's plate.
const PLATES := [["3527", "BJD"], ["8140", "RSX"], ["6291", "LKZ"], ["1473", "HUN"], ["5086", "ETG"], ["9318", "AVB"], ["7007", "RST"]]
const TRUCK_PLATE := 6
## the 17 letters used on Saudi plates
const PLATE_LETTERS := {"A": "ا", "B": "ب", "J": "ح", "D": "د", "R": "ر", "S": "س", "X": "ص", "T": "ط", "E": "ع",
	"G": "ق", "K": "ك", "L": "ل", "Z": "م", "N": "ن", "H": "هـ", "U": "و", "V": "ى"}
const AR_DIGITS := "٠١٢٣٤٥٦٧٨٩"

static func _rect(vp: Node, col: Color, x: float, y: float, w: float, h: float) -> void:
	var r := ColorRect.new()
	r.color = col
	r.position = Vector2(x, y)
	r.size = Vector2(w, h)
	vp.add_child(r)

static func _cell(vp: Node, font: Font, text: String, size: int, col: Color, x: float, y: float, w: float, h: float) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = Vector2(x, y)
	l.size = Vector2(w, h)
	vp.add_child(l)

## Saudi private-vehicle plate layout: white plate with a black frame; the main field is split by a
## vertical rule into numbers (left) and letters (right), and by a horizontal rule into the Arabic
## row (top) and the Latin row (bottom); a vertical band at the right edge carries "السعودية" and
## K / S / A. Rendered once into a 512 x (128 x rows) atlas.
static func _plate_tex() -> Texture2D:
	var vp := SubViewport.new()
	var RH := 128
	vp.size = Vector2i(512, RH * PLATES.size())
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.disable_3d = true
	vp.transparent_bg = false
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	var ink := Color("#111111")
	for i in PLATES.size():
		var y0 := float(i * RH)
		_rect(vp, ink, 0, y0, 512, RH)
		_rect(vp, Color("#f5f5f1"), 6, y0 + 6, 500, RH - 12)
		# right band
		_rect(vp, ink, 440, y0 + 6, 4, RH - 12)
		_rect(vp, Color("#dfe9f3"), 444, y0 + 6, 62, RH - 12)
		_cell(vp, font, "السعودية", 13, Color("#1a3f7a"), 444, y0 + 8, 62, 26)
		for k in 3:
			_cell(vp, font, "KSA"[k], 18, ink, 444, y0 + 34 + k * 26, 62, 26)
		# field rules
		_rect(vp, ink, 6, y0 + RH / 2.0 - 2, 434, 4)
		_rect(vp, ink, 221, y0 + 6, 4, RH - 12)
		var digits: String = PLATES[i][0]
		var letters: String = PLATES[i][1]
		var cw := 215.0 / digits.length()
		for k in digits.length():
			var d := int(digits[k])
			_cell(vp, font, AR_DIGITS[d], 44, ink, 6 + k * cw, y0 + 4, cw, 60)
			_cell(vp, font, digits[k], 40, ink, 6 + k * cw, y0 + 64, cw, 58)
		var lw := 215.0 / letters.length()
		for k in letters.length():
			_cell(vp, font, PLATE_LETTERS[letters[k]], 44, ink, 225 + k * lw, y0 + 2, lw, 62)
			_cell(vp, font, letters[k], 40, ink, 225 + k * lw, y0 + 64, lw, 58)
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	root.add_child.call_deferred(vp)
	return vp.get_texture()

## plate quad for atlas row `row` (UVs pick the row)
static func plate_mesh(row: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v0 := float(row) / PLATES.size()
	var v1 := float(row + 1) / PLATES.size()
	var pts := [[Vector3(-0.26, -0.065, 0), Vector2(0, v1)], [Vector3(0.26, -0.065, 0), Vector2(1, v1)], [Vector3(0.26, 0.065, 0), Vector2(1, v0)], [Vector3(-0.26, 0.065, 0), Vector2(0, v0)]]
	for k in [0, 2, 1, 0, 3, 2]:
		st.set_normal(Vector3.BACK)
		st.set_uv(pts[k][1])
		st.add_vertex(pts[k][0])
	return st.commit()

static func _P(a: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for v in a:
		p.append(Vector2(v[0], v[1]))
	return p

## Builds (once) the shared meshes of a kind: {mat_name: ArrayMesh} for the body, plus wheel spots.
static func kind_meshes(kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var S: Dictionary = SPEC[kind]
	var M := mats()
	var hw: float = S.hw
	var wr: float = S.wr
	var sill: float = S.sill
	var B := MeshBatch.new()
	var white := Color.WHITE
	# lower body with both wheel arches cut into the sill line
	var lower := _P(S.lower)
	var front_bottom: Vector2 = lower[0]
	var back_bottom: Vector2 = lower[lower.size() - 1]
	var prof := PackedVector2Array()
	prof.append_array(lower)
	prof.append(Vector2(back_bottom.x, sill))
	for p in TruckModel.arch(S.rz, wr, wr + 0.1, sill, 9):
		prof.append(p)
	for p in TruckModel.arch(S.fz, wr, wr + 0.1, sill, 9):
		prof.append(p)
	prof.append(Vector2(front_bottom.x, sill))
	B.add_mesh(TruckModel.extrude(prof, -hw, hw, 0.07), M.paint, Transform3D.IDENTITY, white)
	# greenhouse (glass), roof skin and pillars
	var gl := _P(S.glass)
	B.add_mesh(TruckModel.extrude(gl, -hw + 0.07, hw - 0.07, 0.05), M.glass, Transform3D.IDENTITY, white)
	var r0: Vector2 = gl[1]
	var r1: Vector2 = gl[2]
	var roof := PackedVector2Array([Vector2(r0.x + 0.04, r0.y - 0.04), Vector2(r0.x - 0.02, r0.y + 0.03), Vector2(r1.x + 0.02, r1.y + 0.03), Vector2(r1.x - 0.04, r1.y - 0.04)])
	B.add_mesh(TruckModel.extrude(roof, -hw + 0.05, hw - 0.05, 0.03), M.paint, Transform3D.IDENTITY, white)
	for s in [-1.0, 1.0]:
		var x: float = s * (hw - 0.075)
		for seg in [[gl[0], gl[1]], [gl[2], gl[3]]]:
			var a := Vector3(x, seg[0].y, seg[0].x)
			var b := Vector3(x, seg[1].y, seg[1].x)
			var d := b - a
			B.add_mesh(U.box(0.06, d.length(), 0.08), M.paint, Transform3D(Basis(Vector3.RIGHT, atan2(d.z, d.y)), (a + b) / 2), white)
		if kind != "van":
			var bz: float = lerpf(gl[1].x, gl[2].x, 0.42)
			var by: float = (gl[0].y + r0.y) / 2
			B.box(M.paint, Vector3(x, by, bz), Vector3(0.06, r0.y - gl[0].y, 0.09), white)
		# mirrors, door seams, handles, lower trim
		B.add_mesh(Furniture.rbox(0.09, 0.13, 0.17, 0.03), M.paint, Transform3D(Basis.IDENTITY, Vector3(s * (hw + 0.1), gl[0].y + 0.08, gl[0].x - 0.15)), white)
		B.box(M.trim, Vector3(s * (hw + 0.04), gl[0].y + 0.06, gl[0].x - 0.08), Vector3(0.1, 0.03, 0.05), white)
		var door_z: Array = [lerpf(gl[0].x, gl[3].x, 0.12), lerpf(gl[0].x, gl[3].x, 0.5)] if kind != "van" else [gl[0].x - 0.05, gl[3].x]
		for z in door_z:
			B.box(M.trim, Vector3(s * (hw + 0.002), (sill + gl[0].y) / 2 + 0.02, z), Vector3(0.004, gl[0].y - sill - 0.08, 0.01), white)
			B.add_mesh(Furniture.rbox(0.03, 0.035, 0.15, 0.01), M.trim, Transform3D(Basis.IDENTITY, Vector3(s * (hw + 0.015), gl[0].y - 0.12, z - 0.25)), white)
		B.box(M.trim, Vector3(s * (hw + 0.004), sill + 0.06, (S.fz + S.rz) / 2), Vector3(0.012, 0.1, S.fz - S.rz - 2.0 * wr - 0.2), white)
	# bumpers, grille, lights, plates
	var fx: float = front_bottom.x
	var bx: float = back_bottom.x
	var fy: float = front_bottom.y
	var hood_y: float = lower[2].y
	B.add_mesh(Furniture.rbox(hw * 2 + 0.02, 0.22, 0.2, 0.08), M.trim, Transform3D(Basis.IDENTITY, Vector3(0, fy + 0.04, fx + 0.04)), white)
	B.add_mesh(Furniture.rbox(hw * 2 + 0.02, 0.22, 0.2, 0.08), M.trim, Transform3D(Basis.IDENTITY, Vector3(0, back_bottom.y + 0.04, bx - 0.04)), white)
	B.add_mesh(Furniture.rbox(hw * 0.9, (hood_y - fy) * 0.45, 0.04, 0.03), M.trim, Transform3D(Basis.IDENTITY, Vector3(0, (fy + hood_y) / 2 + 0.03, lower[1].x + 0.01)), white)
	B.box(M.chrome, Vector3(0, (fy + hood_y) / 2 + 0.06, lower[1].x + 0.035), Vector3(hw * 0.85, 0.02, 0.01), white)
	var q := plate_mesh(KINDS.find(kind))
	B.add_mesh(q, M.plate, Transform3D(Basis.IDENTITY, Vector3(0, fy + 0.05, fx + 0.15)), white)
	B.add_mesh(q, M.plate, Transform3D(Basis(Vector3.UP, PI), Vector3(0, back_bottom.y + 0.2, bx - 0.02)), white)
	# interior seen through the glass: dashboard, two front seats, rear bench
	var belt: float = gl[0].y
	var cz: float = (gl[0].x + gl[3].x) / 2
	B.add_mesh(Furniture.rbox(hw * 2 - 0.2, 0.18, 0.4, 0.06), M.trim, Transform3D(Basis.IDENTITY, Vector3(0, belt + 0.04, gl[0].x - 0.3)), white)
	var seats_z: Array = [gl[0].x - 0.95] if kind in ["pickup", "van"] else [gl[0].x - 1.0, gl[0].x - 1.85]
	for sz in seats_z:
		for sx in [-1.0, 1.0]:
			B.add_mesh(Furniture.rbox(0.46, 0.55, 0.12, 0.05), M.seat, Transform3D(Basis(Vector3.RIGHT, -0.15), Vector3(sx * hw * 0.45, belt + 0.12, sz)), white)
	if not kind in ["pickup", "van"]:
		B.box(M.trim, Vector3(0, belt + 0.01, cz), Vector3(hw * 2 - 0.2, 0.02, gl[0].x - gl[3].x - 0.2), white)
	if kind == "pickup":
		# open bed behind the cab: dark floor below the rails, tailgate handle
		B.box(M.trim, Vector3(0, 1.0, (gl[3].x + bx) / 2 - 0.05), Vector3(hw * 2 - 0.16, 0.06, gl[3].x - bx - 0.25), white)
		B.box(M.paint, Vector3(0, 0.95, gl[3].x - 0.08), Vector3(hw * 2 - 0.1, 0.3, 0.05), white)
	if kind == "taxi":
		B.add_mesh(Furniture.rbox(0.62, 0.17, 0.26, 0.05), M.taxi_sign, Transform3D(Basis.IDENTITY, Vector3(0, r0.y + 0.12, (r0.x + r1.x) / 2)), Color("#f2c200"))
	if kind == "van":
		# cab side windows and a sliding-door rail
		for s in [-1.0, 1.0]:
			B.box(M.glass, Vector3(s * (hw + 0.002), 1.6, 1.35), Vector3(0.01, 0.6, 0.85), white)
			B.box(M.trim, Vector3(s * (hw + 0.004), 1.95, -0.3), Vector3(0.01, 0.03, 2.0), white)
	var meshes := _extract(B)
	# lights (shared emissive materials)
	var L := MeshBatch.new()
	var lights := {}
	# lamps stay inside the flat front / rear faces: their outer ends used to overhang the bevelled
	# corners and stick out of the body like horns. The headlight sits on the sloped nose (z of the
	# front face at its height), the tail light on the tail.
	var ly: float = hood_y - 0.08
	var k := clampf((ly - lower[1].y) / maxf(0.001, lower[2].y - lower[1].y), 0.0, 1.0)
	var face_z: float = lerpf(lower[1].x, lower[2].x, k)
	for s in [-1.0, 1.0]:
		L.add_mesh(Furniture.rbox(0.32, 0.1, 0.05, 0.03), M.head, Transform3D(Basis(Vector3.UP, s * -0.08), Vector3(s * (hw - 0.3), ly, face_z - 0.005)), white)
		L.add_mesh(Furniture.rbox(0.28, 0.12, 0.05, 0.03), M.tail, Transform3D(Basis(Vector3.UP, s * 0.08), Vector3(s * (hw - 0.27), lower[lower.size() - 2].y - 0.1, bx + 0.012)), white)
	lights = _extract(L)
	var Pb := MeshBatch.new()
	Pb.add_mesh(TruckModel.extrude(prof, -hw, hw, 0.0), M.paint, Transform3D.IDENTITY, white)
	Pb.add_mesh(TruckModel.extrude(gl, -hw + 0.07, hw - 0.07, 0.0), M.glass, Transform3D.IDENTITY, white)
	var disc := U.cyl(wr, wr, 0.22, 8)
	for p in _wheel_spots(S):
		Pb.add_mesh(disc, M.rubber, Transform3D(Basis(Vector3.FORWARD, PI / 2), p), white)
	var out := {"meshes": meshes, "lights": lights, "proxy": _extract(Pb), "spec": S}
	_cache[kind] = out
	return out

## One wheel (tyre with rounded shoulders, alloy spokes, hub), as {mat: mesh}, per radius.
static func wheel_meshes(wr: float) -> Dictionary:
	var key := snappedf(wr, 0.01)
	if _wheels.has(key):
		return _wheels[key]
	var M := mats()
	var B := MeshBatch.new()
	var ax := Basis(Vector3.FORWARD, PI / 2)
	B.add_mesh(U.cyl(wr - 0.015, wr - 0.015, 0.18, 16), M.rubber, Transform3D(ax, Vector3.ZERO), Color.WHITE)
	var sh := TorusMesh.new()
	sh.inner_radius = wr - 0.12
	sh.outer_radius = wr
	sh.rings = 16
	sh.ring_segments = 4
	for sx in [-1.0, 1.0]:
		B.add_mesh(sh, M.rubber, Transform3D(ax, Vector3(sx * 0.06, 0, 0)), Color.WHITE)
	B.add_mesh(U.cyl(wr * 0.62, wr * 0.62, 0.2, 14), M.barrel, Transform3D(ax, Vector3.ZERO), Color.WHITE)
	for k in 5:
		var sb := Basis(Vector3.RIGHT, k * TAU / 5.0)
		for sx in [-1.0, 1.0]:
			B.add_mesh(U.box(0.025, wr * 0.5, 0.05), M.alloy, Transform3D(sb, Vector3(sx * 0.105, 0, 0) + sb * Vector3(0, wr * 0.3, 0)), Color.WHITE)
	for sx in [-1.0, 1.0]:
		B.add_mesh(U.cyl(0.05, 0.06, 0.03, 10), M.chrome, Transform3D(ax, Vector3(sx * 0.11, 0, 0)), Color.WHITE)
	var out := _extract(B, true)
	_wheels[key] = out
	return out

## MeshBatch -> {material: ArrayMesh}, without leaving nodes behind. Build materials listed in
## mats().remap collapse into the shared vertex-coloured dark / metal materials; with `all_dark`
## every non-paint part goes to dark (wheels: one draw call each).
static func _extract(B: MeshBatch, all_dark := false) -> Dictionary:
	var M := mats()
	var tmp := Node3D.new()
	var B2 := MeshBatch.new()
	for mi in B.build(tmp, true, "tmp"):
		var mat: Material = mi.mesh.surface_get_material(0)
		var to: Array = M.remap.get(mat, [mat, Color.WHITE])
		if all_dark and to[0] == M.metal:
			to = [M.dark, to[1]]
		B2.add_mesh(mi.mesh, to[0], Transform3D.IDENTITY, to[1])
	var out := {}
	for mi in B2.build(tmp, true, "tmp"):
		out[mi.mesh.surface_get_material(0)] = mi.mesh
	tmp.free()
	return out

static func _wheel_spots(S: Dictionary) -> Array:
	var x: float = S.hw - 0.12
	return [Vector3(x, S.wr, S.fz), Vector3(-x, S.wr, S.fz), Vector3(x, S.wr, S.rz), Vector3(-x, S.wr, S.rz)]

## A moving car: AnimatableBody3D (layer 16) with the shared body meshes painted `col`, its own tail
## light material (brake lights), and four spinning wheel nodes (meta "wheels", "wr").
static func make(col: Color, kind: String) -> AnimatableBody3D:
	var K := kind_meshes(kind)
	var S: Dictionary = K.spec
	var M := mats()
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = 16
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	var low: Array = S.lower
	var length: float = low[0][0] - low[low.size() - 1][0] + 0.1
	var top := 0.0
	for p in S.glass:
		top = maxf(top, p[1])
	sh.size = Vector3(S.hw * 2 + 0.05, top - 0.15, length)
	cs.shape = sh
	cs.position = Vector3(0, 0.15 + (top - 0.15) / 2, (low[0][0] + low[low.size() - 1][0]) / 2)
	b.add_child(cs)
	if kind == "taxi":
		col = Color("#f6f6f2")
	for mat in K.meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = K.meshes[mat]
		mi.visibility_range_end = NEAR
		if mat == M.paint:
			mi.material_override = _paint_for(col)
		b.add_child(mi)
	for mat in K.proxy:
		var mi := MeshInstance3D.new()
		mi.mesh = K.proxy[mat]
		mi.visibility_range_begin = NEAR
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mat == M.paint:
			mi.material_override = _paint_for(col)
		b.add_child(mi)
	var tail: StandardMaterial3D = M.tail.duplicate()
	for mat in K.lights:
		var mi := MeshInstance3D.new()
		mi.mesh = K.lights[mat]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mat == M.tail:
			mi.material_override = tail
		b.add_child(mi)
	var wheels := []
	var WM := wheel_meshes(S.wr)
	for p in _wheel_spots(S):
		var w := Node3D.new()
		w.position = p
		b.add_child(w)
		for mat in WM:
			var mi := MeshInstance3D.new()
			mi.mesh = WM[mat]
			mi.visibility_range_end = NEAR
			w.add_child(mi)
		wheels.append(w)
	if kind == "taxi":
		var l := Label3D.new()
		l.text = "تاكسي  TAXI"
		l.font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
		l.font_size = 48
		l.pixel_size = 0.0022
		l.modulate = Color("#1a1a1a")
		l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		l.double_sided = true
		var gl: Array = S.glass
		l.position = Vector3(0, gl[1][1] + 0.12, (gl[1][0] + gl[2][0]) / 2 + 0.135)
		b.add_child(l)
	b.set_meta("hl", M.head)
	b.set_meta("tail", tail)
	b.set_meta("wheels", wheels)
	b.set_meta("wr", S.wr)
	return b

static var _paints := {}
## paint materials are shared per colour (moving cars use material_override on the shared mesh)
static func _paint_for(col: Color) -> StandardMaterial3D:
	var key := col.to_html(false)
	if not _paints.has(key):
		var pm: StandardMaterial3D = mats().paint.duplicate()
		pm.vertex_color_use_as_albedo = false
		pm.albedo_color = col
		_paints[key] = pm
	return _paints[key]

## A parked car merged into MeshBatches (static: no node of its own): full detail into `B`, the
## proxy into `far` (build them with visibility ranges NEAR_PARKED).
static func add_parked(B: MeshBatch, far: MeshBatch, kind: String, col: Color, xf: Transform3D) -> void:
	var K := kind_meshes(kind)
	var S: Dictionary = K.spec
	var M := mats()
	if kind == "taxi":
		col = Color("#f6f6f2")
	for mat in K.proxy:
		if mat == M.paint:
			far.add_mesh(K.proxy[mat], mat, xf, col)
		else:
			far.add_mesh(K.proxy[mat], mat, xf, Color.WHITE, Vector2.ONE, true)
	for mat in K.meshes:
		if mat == M.paint:
			B.add_mesh(K.meshes[mat], mat, xf, col)
		else:
			B.add_mesh(K.meshes[mat], mat, xf, Color.WHITE, Vector2.ONE, true)
	for mat in K.lights:
		B.add_mesh(K.lights[mat], mat, xf, Color.WHITE)
	var WM := wheel_meshes(S.wr)
	for p in _wheel_spots(S):
		for mat in WM:
			B.add_mesh(WM[mat], mat, xf * Transform3D(Basis.IDENTITY, p), Color.WHITE, Vector2.ONE, true)

## roll the wheels of a car made by make() by `dist` metres
static func spin_wheels(node: Node3D, dist: float) -> void:
	if dist == 0.0:
		return
	var r: float = node.get_meta("wr")
	for w in node.get_meta("wheels"):
		w.rotation.x += dist / r

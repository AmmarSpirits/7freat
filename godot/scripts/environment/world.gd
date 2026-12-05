class_name World
extends Node3D
## Modern-day Al Rimal district: a 5×5 grid of blocks between ring roads, with residential villas,
## glass office towers, shop strips, a mosque, a park, the municipality depot, a construction site and
## two abandoned excavation lots. Builds visuals (batched), static collision, and answers spatial queries.

const N := 5
const P := 70.0
const RW := 14.0
const HALF := 175.0
const H_NAMES := ["Northern Ring Rd", "King Abdullah Rd", "Al-Urubah Rd", "Al-Tahlia St", "Makkah Rd", "Southern Ring Rd"]
const V_NAMES := ["Western Ring Rd", "Al-Takhassusi St", "Olaya St", "King Fahd Rd", "Abu Bakr Al-Siddiq Rd", "Eastern Ring Rd"]
const DISTRICTS := ["Al-Olaya", "Al-Malqa", "Al-Yasmin", "Al-Nakheel", "Al-Rawdah", "Al-Sulaimaniyah", "Al-Murabba", "Al-Wurud"]
const SHOPS := [["بقالة الحي", "GROCERY", "#127a4c"], ["شاورما الريم", "SHAWARMA", "#b3261e"], ["صيدلية الشفاء", "PHARMACY", "#1a6fb0"], ["حلاق الأناقة", "BARBER", "#5a3e8a"],
	["مخبز التنور", "BAKERY", "#b0700f"], ["مقهى الياسمين", "COFFEE", "#4a3426"], ["مندي وكبسة", "MANDI & KABSA", "#8a4b12"], ["عطور الشرق", "PERFUMES", "#8c2a5c"],
	["جوالات", "MOBILES", "#0d5a8a"], ["كفرات وزيوت", "TIRES & OIL", "#333333"]]
const PAL := ["#f3e9d8", "#ead9bd", "#f6f1e7", "#e9d3b4", "#efdccc", "#e2cfae", "#f1e4cf", "#fbf7ef"]

var R: Array[float] = []
var sites: Array = []
var blocks: Array = []
var hq: HQ
var depot := Vector3.ZERO
var depot_building := Vector3.ZERO
var lamp_pts: Array = []
var body: StaticBody3D
var M := {}
var night_mats: Array = []      # materials whose emission follows the night factor
var sign_labels: Array = []     # Label3D that glow at night
var font_ar: Font
var font_kufi: Font
var traffic: Node3D
var lamp_pool_mat: StandardMaterial3D
var bulb_mat: StandardMaterial3D
var tlights: Array = []
## signalised junctions (grid node indices) and the cycle: per axis 11 s green, 2.5 s amber, 0.5 s all-red
const SIGNALS := [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3), Vector2i(2, 1), Vector2i(3, 4), Vector2i(1, 1), Vector2i(4, 3)]
const SIG_CYCLE := 28.0
const SIG_GREEN := 11.0
const SIG_AMBER := 2.5
const SIG_GREEN_ST := 0
const SIG_AMBER_ST := 1
const SIG_RED_ST := 2
var signal_idx := {}
var _shop_i := 0
var parked_near := MeshBatch.new()   # parked cars of the block being built (full detail)
var parked_far := MeshBatch.new()    # their far-LOD proxies
var tree_keepout: Array = []   # Rect2 (x, z) where street trees must not stand: driveways, site gear
var street_trees := 0
var rnd: U.Seeded

func _init() -> void:
	for i in N + 1:
		R.append((i - N / 2.0) * P)

# ------------------------------------------------------------------ materials
func _tex_mat(tname: String, normal := "", rough := 0.9, vcol := false, scale := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = U.tex(tname)
	m.roughness = rough
	m.vertex_color_use_as_albedo = vcol
	m.vertex_color_is_srgb = true   # tints are sRGB hex colours (linear made every mid tone wash out)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = Vector3(scale, scale, 1)
	if normal != "":
		m.normal_enabled = true
		m.normal_texture = U.tex(normal)
		m.normal_scale = 0.8
	return m

## Asphalt: world-space shader over the asphalt textures (de-tiling, tone variation, wheel tracks,
## sealed cracks); see assets/shaders/road.gdshader.
func _road_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/road.gdshader")
	m.set_shader_parameter("albedo_tex", U.tex("asphalt"))
	m.set_shader_parameter("normal_tex", U.tex("asphalt_n"))
	var macro := NoiseTexture2D.new()
	macro.width = 256
	macro.height = 256
	macro.seamless = true
	macro.generate_mipmaps = true
	var mn := FastNoiseLite.new()
	mn.seed = 11
	mn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	mn.frequency = 0.012
	mn.fractal_octaves = 4
	macro.noise = mn
	m.set_shader_parameter("macro_tex", macro)
	var crack := NoiseTexture2D.new()
	crack.width = 512
	crack.height = 512
	crack.seamless = true
	crack.generate_mipmaps = true
	var cn := FastNoiseLite.new()
	cn.seed = 5
	cn.noise_type = FastNoiseLite.TYPE_CELLULAR
	cn.frequency = 0.02
	cn.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cn.fractal_type = FastNoiseLite.FRACTAL_NONE
	cn.domain_warp_enabled = true
	cn.domain_warp_amplitude = 18.0
	crack.noise = cn
	m.set_shader_parameter("crack_tex", crack)
	m.set_shader_parameter("grid_p", P)
	m.set_shader_parameter("grid_off", fposmod(R[0], P))
	m.set_shader_parameter("city_half", HALF + RW / 2)
	return m

## Window relief for the shared facade, derived from its window mask (the night-emission texture):
## a normal map that sets every window back into the wall (frames catch light and shadow) and a
## roughness map that makes the panes glossy while plaster stays matte. Generated once at load.
func _facade_relief(mat: StandardMaterial3D, mask_tex: Texture2D) -> void:
	var mask: Image = mask_tex.get_image()
	if mask == null:
		return
	mask = mask.duplicate()
	if mask.is_compressed():
		mask.decompress()
	mask.convert(Image.FORMAT_RGBA8)
	var w := mask.get_width()
	var h := mask.get_height()
	# height: wall = 1, window opening = 0, softened so the reveal has a bevel
	var ht := PackedFloat32Array()
	ht.resize(w * h)
	for y in h:
		for x in w:
			ht[y * w + x] = 1.0 - clampf(mask.get_pixel(x, y).get_luminance() * 3.0, 0.0, 1.0)
	for pass_i in 2:
		var nh := ht.duplicate()
		for y in h:
			for x in w:
				var acc := 0.0
				for o in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(0, 0)]:
					acc += ht[posmod(y + o.y, h) * w + posmod(x + o.x, w)]
				nh[y * w + x] = acc / 5.0
		ht = nh
	var nimg := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rimg := Image.create(w, h, false, Image.FORMAT_RGB8)
	var strength := 3.0
	for y in h:
		for x in w:
			var dx := (ht[y * w + posmod(x + 1, w)] - ht[y * w + posmod(x - 1, w)]) * strength
			var dy := (ht[posmod(y + 1, h) * w + x] - ht[posmod(y - 1, h) * w + x]) * strength
			var n := Vector3(-dx, dy, 1.0).normalized()
			nimg.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
			var win := 1.0 - ht[y * w + x]
			rimg.set_pixel(x, y, Color(lerpf(0.9, 0.18, win), 0, 0))
	nimg.generate_mipmaps()
	rimg.generate_mipmaps()
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(nimg)
	mat.normal_scale = 1.0
	mat.roughness = 1.0
	mat.roughness_texture = ImageTexture.create_from_image(rimg)
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

func _make_materials() -> void:
	font_ar = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	font_kufi = load("res://assets/fonts/ReemKufi.ttf")
	var plain := StandardMaterial3D.new()
	plain.vertex_color_use_as_albedo = true
	plain.vertex_color_is_srgb = true
	plain.roughness = 0.85
	M.plain = plain
	M.palm_frond = Palm.frond_material()
	M.palm_bark = Palm.bark_material()
	M.tree_leaf = ShadeTree.leaf_material()
	var shiny := StandardMaterial3D.new()
	shiny.vertex_color_use_as_albedo = true
	shiny.vertex_color_is_srgb = true
	shiny.roughness = 0.35
	shiny.metallic = 0.4
	M.metal = shiny
	M.facade = _tex_mat("facade", "", 0.88, true)
	M.facade.emission_enabled = true
	M.facade.emission_texture = U.tex("facade_em")
	M.facade.emission = Color("#ffb766")
	M.facade.emission_energy_multiplier = 0.0
	# MULTIPLY: only the lit windows of the emission texture glow (ADD lit the whole wall at night)
	M.facade.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_facade_relief(M.facade, U.tex("facade_em"))
	# curtain-wall glazing for the towers: see assets/shaders/tower_glass.gdshader
	M.glass = ShaderMaterial.new()
	M.glass.shader = load("res://assets/shaders/tower_glass.gdshader")
	M.glass.set_shader_parameter("albedo_tex", U.tex("glass"))
	M.glass.set_shader_parameter("normal_tex", U.tex("glass_n"))
	night_mats = [[M.facade, 2.4], [M.glass, 1.4]]
	M.sidewalk = _tex_mat("sidewalk", "sidewalk_n", 0.85, true)
	M.asphalt = _road_material()
	var iron := StandardMaterial3D.new()
	iron.vertex_color_use_as_albedo = true
	iron.vertex_color_is_srgb = true
	iron.roughness = 0.55
	iron.metallic = 0.65
	M.iron = iron
	M.patch = _tex_mat("patch", "patch_n", 0.9)
	M.sand = _tex_mat("sand", "sand_n", 0.97, true)
	M.grass = ShaderMaterial.new()
	M.grass.shader = load("res://assets/shaders/lawn.gdshader")
	M.grass.set_shader_parameter("albedo_tex", U.tex("grass"))
	M.grass.set_shader_parameter("normal_tex", U.tex("grass_n"))
	M.grass.set_shader_parameter("macro_tex", M.asphalt.get_shader_parameter("macro_tex"))
	M.concrete = _tex_mat("concrete", "concrete_n", 0.9, true)
	M.stone = _tex_mat("stone", "stone_n", 0.85, true)
	M.dirt = _tex_mat("dirt", "dirt_n", 1.0, true)
	M.gravel = _tex_mat("gravel", "gravel_n", 0.95, true)
	var mark := StandardMaterial3D.new()
	mark.vertex_color_use_as_albedo = true
	mark.vertex_color_is_srgb = true
	mark.roughness = 0.6
	mark.render_priority = 1
	M.mark = mark
	M.dune = _tex_mat("dune", "", 1.0, true)
	bulb_mat = U.emissive(Color("#fff1c9"), 0.0)
	M.bulb = bulb_mat

# ------------------------------------------------------------------ collision
func add_box(x0: float, z0: float, x1: float, z1: float, h := 50.0, y0 := 0.0) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(absf(x1 - x0), h - y0, absf(z1 - z0))
	cs.shape = sh
	cs.position = Vector3((x0 + x1) * 0.5, (h + y0) * 0.5, (z0 + z1) * 0.5)
	body.add_child(cs)
	return cs

func add_cyl(x: float, z: float, r: float, h := 6.0) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = Vector3(x, h * 0.5, z)
	body.add_child(cs)
	return cs

## rectangle minus a list of axis-aligned holes → list of [x0,z0,x1,z1]
static func rect_minus(r: Array, holes: Array) -> Array:
	var cur := [r]
	for h in holes:
		var nxt := []
		for q in cur:
			if h[0] >= q[2] or h[2] <= q[0] or h[1] >= q[3] or h[3] <= q[1]:
				nxt.append(q)
				continue
			var hx0: float = maxf(h[0], q[0])
			var hx1: float = minf(h[2], q[2])
			var hz0: float = maxf(h[1], q[1])
			var hz1: float = minf(h[3], q[3])
			if hx0 > q[0]:
				nxt.append([q[0], q[1], hx0, q[3]])
			if hx1 < q[2]:
				nxt.append([hx1, q[1], q[2], q[3]])
			if hz0 > q[1]:
				nxt.append([hx0, q[1], hx1, hz0])
			if hz1 < q[3]:
				nxt.append([hx0, hz1, hx1, q[3]])
		cur = nxt
	return cur

func _site_holes() -> Array:
	var out := []
	for s in sites:
		out.append([s.x - s.hx, s.z - s.hz, s.x + s.hx, s.z + s.hz])
	return out

# ------------------------------------------------------------------ build
## Builds the whole district. With a step callback (the boot loading screen) it reports progress and
## yields a frame between stages so the screen can draw; without one it never yields.
func build(step := Callable()) -> void:
	rnd = U.Seeded.new(7)
	Brands.lights.clear()
	Brands.placed.clear()
	Brands.drive_thrus.clear()
	_make_materials()
	body = StaticBody3D.new()
	body.name = "CityCollision"
	add_child(body)
	_make_sites()
	tree_keepout.clear()
	street_trees = 0
	for st in sites:
		tree_keepout.append(Rect2(st.x - st.hx - 2.0, st.z - st.hz - 2.0, st.hx * 2 + 4.0, st.hz * 2 + 4.0))
		for g in [st.valve, st.cabinet]:
			tree_keepout.append(Rect2(g.x - 2.5, g.y - 2.5, 5.0, 5.0))
	_make_blocks()
	await _stage(step, 0.08, "Laying out the streets…")
	var holes := _site_holes()
	# ground (desert sand) with holes, and its collision slab
	var gb := MeshBatch.new()
	for q in rect_minus([-450.0, -450.0, 450.0, 450.0], holes):
		gb.quad_y(M.sand, q[0], q[1], q[2], q[3], 0.0, Color.WHITE, 6.0)
		add_box(q[0], q[1], q[2], q[3], 0.0, -1.0)
	gb.build(self, false, "Ground")
	# roads: full horizontal strips, vertical strips between them
	var rb := MeshBatch.new()
	for k in N + 1:
		for q in rect_minus([-HALF - RW / 2, R[k] - RW / 2, HALF + RW / 2, R[k] + RW / 2], holes):
			rb.quad_y(M.asphalt, q[0], q[1], q[2], q[3], 0.02, Color.WHITE, 8.0)
		for j in N:
			for q in rect_minus([R[k] - RW / 2, R[j] + RW / 2, R[k] + RW / 2, R[j + 1] - RW / 2], holes):
				rb.quad_y(M.asphalt, q[0], q[1], q[2], q[3], 0.02, Color.WHITE, 8.0)
	# approach road into the desert (towards the airport, north)
	rb.quad_y(M.asphalt, R[2] - RW / 2, -HALF - 270, R[2] + RW / 2, -HALF - RW / 2, 0.018, Color.WHITE, 8.0)
	rb.build(self, false, "Roads")
	_lane_markings()
	for s in sites:
		s.build_lid(self)
	await _stage(step, 0.2, "Raising the buildings…")
	for i in blocks.size():
		_build_block(blocks[i])
		if i % 3 == 2:
			await _stage(step, 0.2 + 0.55 * float(i + 1) / blocks.size(), "Raising the buildings…")
	await _stage(step, 0.76, "Planting palms and street lights…")
	_street_furniture()
	await _stage(step, 0.84, "Opening the highways…")
	_highways()
	_outskirts()
	await _stage(step, 0.9, "Starting traffic…")
	# invisible boundary
	var e := HALF + 40
	add_box(-e - 5, -e - 5, e + 5, -e, 30)
	add_box(-e - 5, e, e + 5, e + 5, 30)
	add_box(-e - 5, -e, -e, e, 30)
	add_box(e, -e, e + 5, e, 30)
	traffic = preload("res://scripts/environment/traffic.gd").new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(self)

func _stage(step: Callable, k: float, text: String) -> void:
	if step.is_valid():
		step.call(k, text)
		await get_tree().process_frame

func _make_sites() -> void:
	var Site := preload("res://scripts/excavation/site.gd")
	var mk_road := func(id: String, horiz: bool, k: int, seg: int) -> void:
		var mid := (R[seg] + R[seg + 1]) / 2.0
		var s = Site.new()
		s.world = self
		s.id = id
		s.kind = "road"
		s.horiz = horiz
		if horiz:
			s.x = mid; s.z = R[k] + 3.5; s.hx = 3.1; s.hz = 2.1; s.axis = "x"
		else:
			s.x = R[k] - 3.5; s.z = mid; s.hx = 2.1; s.hz = 3.1; s.axis = "z"
		s.surface = 0.02
		s.floor_y = s.surface
		s.depth = 2.6
		var side := (R[k] + RW / 2 + 1.6) if horiz else (R[k] - RW / 2 - 1.6)
		s.valve = Vector2(mid + 6, side) if horiz else Vector2(side, mid + 6)
		s.cabinet = Vector2(mid - 7, side) if horiz else Vector2(side, mid - 7)
		s.street = H_NAMES[k] if horiz else V_NAMES[k]
		var cross: Array = [V_NAMES[seg], V_NAMES[seg + 1]] if horiz else [H_NAMES[seg], H_NAMES[seg + 1]]
		s.site_name = "%s, between %s & %s" % [s.street, cross[0], cross[1]]
		sites.append(s)
	mk_road.call("S1", true, 1, 1)
	mk_road.call("S2", true, 2, 3)
	mk_road.call("S3", false, 3, 1)
	mk_road.call("S4", false, 2, 3)
	mk_road.call("S5", true, 4, 2)
	mk_road.call("S6", false, 4, 2)
	mk_road.call("S7", true, 3, 0)
	mk_road.call("S8", false, 1, 4)
	var mk_lot := func(id: String, bi: int, bj: int, nm: String) -> void:
		var cx := (R[bi] + R[bi + 1]) / 2.0
		var cz := (R[bj] + R[bj + 1]) / 2.0
		var s = Site.new()
		s.world = self
		s.id = id
		s.kind = "lot"
		s.x = cx + 4; s.z = cz + 2; s.hx = 6; s.hz = 4.5; s.axis = "x"
		s.surface = 0.0
		s.floor_y = 0.0
		s.depth = 3.6
		s.site_name = nm
		s.street = nm
		s.valve = Vector2(cx - 10, cz + 14)
		s.cabinet = Vector2(cx + 16, cz - 12)
		sites.append(s)
	mk_lot.call("L1", 4, 4, "Al-Ward Tower Site (abandoned)")
	mk_lot.call("L2", 0, 4, "Old Al-Waha Works (abandoned)")

func _make_blocks() -> void:
	var types := {}
	var set_t := func(i: int, j: int, t: String) -> void: types[j * N + i] = t
	set_t.call(0, 0, "depot"); set_t.call(1, 0, "hq"); set_t.call(4, 0, "park"); set_t.call(2, 2, "mosque"); set_t.call(3, 3, "construction")
	set_t.call(4, 4, "lotA"); set_t.call(0, 4, "lotB")
	set_t.call(2, 1, "landmark"); set_t.call(1, 2, "commercial"); set_t.call(3, 2, "commercial"); set_t.call(2, 3, "commercial")
	set_t.call(3, 1, "shops"); set_t.call(1, 3, "shops"); set_t.call(1, 1, "dining")   # drive-thru restaurants south of the HQ
	set_t.call(0, 1, "fuel")   # the Aramco station, opposite the HQ gate
	for j in N:
		for i in N:
			var t: String = types.get(j * N + i, "residential")
			blocks.append({"i": i, "j": j, "cx": (R[i] + R[i + 1]) / 2.0, "cz": (R[j] + R[j + 1]) / 2.0, "type": t,
				"raised": not (t in ["lotA", "lotB", "construction"]), "name": DISTRICTS[(i * 3 + j * 5) % DISTRICTS.size()] + " District"})

# ------------------------------------------------------------------ markings
func _site_blocks(x: float, z: float) -> bool:
	for s in sites:
		if absf(x - s.x) < s.hx + 1.2 and absf(z - s.z) < s.hz + 1.2:
			return true
	return false

func _lane_markings() -> void:
	var mk := MeshBatch.new()
	var white := Color("#f2f2f2")
	var yellow := Color("#f0c419")
	for k in N + 1:
		for seg in N:
			var a := R[seg] + RW / 2 + 4
			while a < R[seg + 1] - RW / 2 - 3:
				if k != 0 and k != N:
					if not _site_blocks(a + 1.5, R[k]):
						mk.box(M.mark, Vector3(a + 1.5, 0.03, R[k]), Vector3(3, 0.01, 0.18), white)
					if not _site_blocks(R[k], a + 1.5):
						mk.box(M.mark, Vector3(R[k], 0.03, a + 1.5), Vector3(0.18, 0.01, 3), white)
				a += 7
	# crosswalks (zebra) and stop lines at every junction
	for i in N + 1:
		for k in N + 1:
			var x := R[i]
			var z := R[k]
			var s := -5.0
			while s <= 5.0:
				mk.box(M.mark, Vector3(x + s, 0.03, z - RW / 2 - 1.6), Vector3(0.7, 0.01, 2.6), white)
				mk.box(M.mark, Vector3(x + s, 0.03, z + RW / 2 + 1.6), Vector3(0.7, 0.01, 2.6), white)
				mk.box(M.mark, Vector3(x - RW / 2 - 1.6, 0.03, z + s), Vector3(2.6, 0.01, 0.7), white)
				mk.box(M.mark, Vector3(x + RW / 2 + 1.6, 0.03, z + s), Vector3(2.6, 0.01, 0.7), white)
				s += 1.4
	# ring-road edge lines (yellow)
	for k in [0, N]:
		mk.box(M.mark, Vector3(0, 0.03, R[k] - RW / 2 + 0.4), Vector3(HALF * 2, 0.01, 0.18), yellow)
		mk.box(M.mark, Vector3(0, 0.03, R[k] + RW / 2 - 0.4), Vector3(HALF * 2, 0.01, 0.18), yellow)
		mk.box(M.mark, Vector3(R[k] - RW / 2 + 0.4, 0.03, 0), Vector3(0.18, 0.01, HALF * 2), yellow)
		mk.box(M.mark, Vector3(R[k] + RW / 2 - 0.4, 0.03, 0), Vector3(0.18, 0.01, HALF * 2), yellow)
	# manhole covers in the lanes (one or two per road segment) and drain grates at the kerbs before
	# every junction
	var iron := Color("#34312d")
	var rim := Color("#55524c")
	var disc := U.cyl(0.36, 0.36, 0.025, 12)
	var ring := _ring_mesh(0.36, 0.42, 12)
	for k in N + 1:
		for seg in N:
			var mid := (R[seg] + R[seg + 1]) / 2.0
			for spot in [[mid - 9.0, 3.5], [mid + 13.0, -3.5]]:
				for horiz in [true, false]:
					var mx: float = spot[0] if horiz else R[k] + spot[1]
					var mz: float = R[k] + spot[1] if horiz else spot[0]
					if _site_blocks(mx, mz) or rnd.next() < 0.35:
						continue
					mk.add_mesh(disc, M.iron, Transform3D(Basis.IDENTITY, Vector3(mx, 0.028, mz)), iron)
					mk.add_mesh(ring, M.iron, Transform3D(Basis.IDENTITY, Vector3(mx, 0.031, mz)), rim)
					for bar in 3:
						mk.box(M.iron, Vector3(mx, 0.042, mz + (bar - 1) * 0.2), Vector3(0.6, 0.006, 0.05), rim)
	for i in N + 1:
		for k in N + 1:
			for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				for side in [-1.0, 1.0]:
					# approach to junction (R[i], R[k]) along direction d, grate at the kerb on `side`
					var along: float = RW / 2 + 5.2
					var gx: float = R[i] + d[0] * along + d[1] * side * (RW / 2 - 0.35)
					var gz: float = R[k] + d[1] * along + d[0] * side * (RW / 2 - 0.35)
					if absf(gx) > HALF + RW or absf(gz) > HALF + RW or _site_blocks(gx, gz):
						continue
					var ry := 0.0 if d[0] != 0 else PI / 2
					mk.box(M.iron, Vector3(gx, 0.024, gz), Vector3(0.9, 0.012, 0.42), Color("#141414"), ry)
					for bar in 3:
						var o := -0.24 + bar * 0.24
						var bp := Vector3(gx + (o if d[0] != 0 else 0.0), 0.034, gz + (o if d[1] != 0 else 0.0))
						mk.box(M.iron, bp, Vector3(0.04, 0.012, 0.42), iron, ry)
					mk.box(M.iron, Vector3(gx, 0.036, gz), Vector3(0.96, 0.014, 0.05), rim, ry)
	mk.build(self, false, "Markings")

# ------------------------------------------------------------------ blocks
func _label(text: String, pos: Vector3, ry: float, size := 64, col := Color.WHITE, outline := Color(0, 0, 0, 0), parent: Node = null, font: Font = null, width := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font if font else font_ar
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_size = 0 if outline.a == 0 else 8
	l.outline_modulate = outline
	l.position = pos
	l.rotation.y = ry
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if width > 0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = width
	(parent if parent else self).add_child(l)
	return l

## A sign board: coloured plate + Arabic line + English line, readable from the front.
func sign_board(pos: Vector3, ry: float, w: float, h: float, ar: String, en: String, bg: Color, fg := Color.WHITE, glow := true, parent: Node = null, back := false) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = ry
	(parent if parent else self).add_child(g)
	var plate := U.mesh_node(U.box(w, h, 0.12), U.mat(bg, 0.6), Vector3.ZERO, g)
	if glow:
		var m: StandardMaterial3D = plate.material_override
		m.emission_enabled = true
		m.emission = bg
		m.emission_energy_multiplier = 0.0
		night_mats.append([m, 0.5])
	var px := 0.01 * (h / 2.2)
	var fa := int(h * 34 / 2.2 * 2.6)
	var fe := int(h * 14 / 2.2 * 2.6)
	# shrink the text if it would overflow the plate
	var wa := font_ar.get_string_size(ar, HORIZONTAL_ALIGNMENT_LEFT, -1, fa).x * px
	var we := font_ar.get_string_size(en, HORIZONTAL_ALIGNMENT_LEFT, -1, fe).x * px
	var pa := px * minf(1.0, w * 0.9 / maxf(wa, 0.001))
	var pe := px * minf(1.0, w * 0.92 / maxf(we, 0.001))
	for side in ([1, -1] if back else [1]):
		var a := _label(ar, Vector3(0, h * 0.14, 0.07 * side), 0.0 if side > 0 else PI, fa, fg, Color(0, 0, 0, 0), g)
		a.pixel_size = pa
		var e := _label(en, Vector3(0, -h * 0.27, 0.07 * side), 0.0 if side > 0 else PI, fe, fg, Color(0, 0, 0, 0), g)
		e.pixel_size = pe
		sign_labels.append(a)
		sign_labels.append(e)
	return g

func _villa(B: MeshBatch, x: float, z: float, w: float, d: float, h: float, col: Color, face_angle: float) -> void:
	var tile := Vector2(4, 3.5)
	B.box(M.facade, Vector3(x, h / 2 + 0.15, z), Vector3(w, h, d), col, 0.0, tile)
	# parapet with Najdi triangular crenellations (shurafat)
	var trim := Color("#d9c6a4")
	B.box(M.stone, Vector3(x, h + 0.15 + 0.35, z), Vector3(w + 0.3, 0.7, d + 0.3), trim)
	var prism := PrismMesh.new()
	prism.size = Vector3(0.7, 0.6, 0.22)
	var a := -w / 2 + 0.6
	while a < w / 2 - 0.3:
		B.add_mesh(prism, M.stone, Transform3D(Basis.IDENTITY, Vector3(x + a, h + 0.15 + 1.0, z - d / 2 - 0.05)), trim)
		B.add_mesh(prism, M.stone, Transform3D(Basis.IDENTITY, Vector3(x + a, h + 0.15 + 1.0, z + d / 2 + 0.05)), trim)
		a += 1.3
	# horizontal band + roof penthouse + water tank
	B.box(M.stone, Vector3(x, h * 0.5 + 0.15, z), Vector3(w + 0.12, 0.3, d + 0.12), trim)
	var pw := w * rnd.rr(0.35, 0.5)
	var pd := d * rnd.rr(0.35, 0.5)
	var px := x + rnd.rr(-w / 4, w / 4)
	var pz := z + rnd.rr(-d / 4, d / 4)
	B.box(M.facade, Vector3(px, h + 0.15 + 1.6, pz), Vector3(pw, 3.2, pd), col, 0.0, tile)
	B.add_mesh(U.cyl(0.7, 0.7, 1.4, 12), M.plain, Transform3D(Basis.IDENTITY, Vector3(px + pw / 2 + 1.2, h + 0.15 + 0.7, pz)), Color("#e6e6e6"))
	# split AC units
	for i in 3:
		B.box(M.plain, Vector3(x + rnd.rr(-w / 2.5, w / 2.5), rnd.rr(2, h - 1), z + (d / 2 + 0.3) * (1 if i % 2 else -1)), Vector3(0.9, 0.6, 0.5), Color("#dcdcd6"))
	# entrance canopy and door
	var fx := sin(face_angle)
	var fz := cos(face_angle)
	B.box(M.plain, Vector3(x + fx * (d / 2 + 0.8), 3.2, z + fz * (d / 2 + 0.8)), Vector3(3, 0.25, 1.6), Color("#8a6a45"), face_angle)
	B.box(M.metal, Vector3(x + fx * (d / 2 + 0.03), 1.4, z + fz * (d / 2 + 0.03)), Vector3(1.6, 2.5, 0.08), Color("#6b4a2a"), face_angle)
	add_box(x - w / 2, z - d / 2, x + w / 2, z + d / 2, h + 3)

func _lot_wall(B: MeshBatch, x0: float, z0: float, x1: float, z1: float, col: Color, gate: String, gap := 2.2) -> void:
	var h := 2.4
	var t := 0.35
	var y := 0.15 + h / 2
	var seg := func(ax: float, az: float, bx: float, bz: float) -> void:
		var w := absf(bx - ax) if absf(bx - ax) > 0 else t
		var d := absf(bz - az) if absf(bz - az) > 0 else t
		B.box(M.stone, Vector3((ax + bx) / 2, y, (az + bz) / 2), Vector3(w, h, d), col)
		B.box(M.stone, Vector3((ax + bx) / 2, y + h / 2 + 0.06, (az + bz) / 2), Vector3(w + 0.08, 0.12, d + 0.08), col.darkened(0.08))
		add_box(minf(ax, bx) - t / 2, minf(az, bz) - t / 2, maxf(ax, bx) + t / 2, maxf(az, bz) + t / 2, h)
	var gx := (x0 + x1) / 2
	var gz := (z0 + z1) / 2
	if gate == "n":
		seg.call(x0, z0, gx - gap, z0); seg.call(gx + gap, z0, x1, z0)
	else:
		seg.call(x0, z0, x1, z0)
	if gate == "s":
		seg.call(x0, z1, gx - gap, z1); seg.call(gx + gap, z1, x1, z1)
	else:
		seg.call(x0, z1, x1, z1)
	if gate == "w":
		seg.call(x0, z0, x0, gz - gap); seg.call(x0, gz + gap, x0, z1)
	else:
		seg.call(x0, z0, x0, z1)
	if gate == "e":
		seg.call(x1, z0, x1, gz - gap); seg.call(x1, gz + gap, x1, z1)
	else:
		seg.call(x1, z0, x1, z1)

## Planting bed for a street / garden tree: an octagonal stone curb, a mulch disc slightly below the curb
## top, a root flare and low ground-cover tufts, so the trunk never pierces bare paving or floats on it.
func tree_bed(B: MeshBatch, x: float, z: float, r := 1.1, base := 0.156) -> float:
	var curb_h := 0.16
	var seg := 8
	var side := 2.0 * r * tan(PI / seg)
	for k in seg:
		var a := (k + 0.5) * TAU / seg
		B.box(M.concrete, Vector3(x + cos(a) * r, base + curb_h / 2 - 0.02, z + sin(a) * r), Vector3(0.16, curb_h + 0.04, side + 0.1), Color("#d6d0c4"), -a)
	var soil := base + curb_h - 0.05
	B.add_mesh(U.cyl(r - 0.06, r - 0.06, soil - base + 0.02, seg * 2), M.plain, Transform3D(Basis.IDENTITY, Vector3(x, (soil + base) / 2 - 0.01, z)), Color("#5a4130"))
	# low clipped shrubs ringing the trunk
	for i in 4:
		var a := i * TAU / 4.0 + x * 0.37
		var d := rnd.rr(0.5, r - 0.32)
		Shrub.add(B, M, Vector3(x + cos(a) * d, soil, z + sin(a) * d), rnd.rr(0.24, 0.32), Color("#8fb86a") if i % 2 else Color("#7fae5c"), 0.75, a)
	return soil

## palm inside its own planting bed
func bed_palm(B: MeshBatch, x: float, z: float, base := 0.156, r := 1.1) -> void:
	palm(B, x, z, tree_bed(B, x, z, r, base))

func palm(B: MeshBatch, x: float, z: float, base := 0.15) -> void:
	var h := rnd.rr(5, 8.5)
	Palm.build(B, M, rnd, Vector3(x, base, z), h)
	add_cyl(x, z, 0.3, h)

func _build_block(b: Dictionary) -> void:
	var B := MeshBatch.new()
	var cx: float = b.cx
	var cz: float = b.cz
	var S := 56.0
	var t: String = b.type
	if b.raised:
		B.box(M.sidewalk, Vector3(cx, 0.075, cz), Vector3(S, 0.15, S), Color.WHITE, 0.0, Vector2(2, 2))
		for e in [[cx, cz - S / 2, S, 0.3], [cx, cz + S / 2, S, 0.3], [cx - S / 2, cz, 0.3, S], [cx + S / 2, cz, 0.3, S]]:
			B.box(M.concrete, Vector3(e[0], 0.085, e[1]), Vector3(e[2], 0.17, e[3]), Color("#c9c9c0"))
		# chamfered sidewalk collider: walk / drive up the curb smoothly
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				pts.append(Vector3(sx * S / 2, 0.15, sz * S / 2))
				pts.append(Vector3(sx * (S / 2 + 0.7), 0.0, sz * (S / 2 + 0.7)))
				pts.append(Vector3(sx * (S / 2 + 0.7), -0.5, sz * (S / 2 + 0.7)))
		sh.points = pts
		cs.shape = sh
		cs.position = Vector3(cx, 0, cz)
		body.add_child(cs)
	var lot := func(col: Color, mat: Material = null) -> void:
		B.quad_y(mat if mat else M.plain, cx - (S - 7) / 2, cz - (S - 7) / 2, cx + (S - 7) / 2, cz + (S - 7) / 2, 0.156, col, 4.0)
	match t:
		"residential":
			lot.call(Color("#d8c3a0"), M.sand)
			for q in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
				var lx: float = cx + q[0] * 12.5
				var lz: float = cz + q[1] * 12.5
				var col := Color(PAL[int(rnd.next() * PAL.size())])
				_lot_wall(B, lx - 11, lz - 11, lx + 11, lz + 11, Color("#e7d8bf"), "n" if q[1] < 0 else "s")
				_villa(B, lx + rnd.rr(-1, 1), lz + rnd.rr(-1, 1), rnd.rr(11, 14), rnd.rr(10, 13), rnd.rr(6.5, 8.5), col, PI if q[1] < 0 else 0.0)
				if rnd.next() < 0.85:
					bed_palm(B, lx + q[0] * 8, lz - q[1] * 8)
				# parked family SUV by the gate
				if rnd.next() < 0.55:
					var gzz: float = lz + (-12.6 if q[1] < 0 else 12.6)
					traffic_parked(B, lx + 4.5, gzz, PI / 2)
		"commercial", "landmark":
			lot.call(Color("#cfc7b8"), M.concrete)
			if t == "landmark":
				_landmark_tower(B, cx, cz)
			else:
				var n := 1 if rnd.next() < 0.5 else 2
				for k in n:
					var w := rnd.rr(16, 22)
					var d := rnd.rr(16, 22)
					var h := rnd.rr(30, 66)
					var x := cx + (0.0 if n == 1 else (12.0 if k else -12.0))
					var z := cz + (0.0 if n == 1 else (-8.0 if k else 8.0))
					var tint: Color = [Color.WHITE, Color("#cfe3ef"), Color("#e0ecf0")][k % 3]
					B.box(M.glass, Vector3(x, h / 2 + 0.15, z), Vector3(w, h, d), tint, 0.0, Vector2(6, 4))
					B.box(M.plain, Vector3(x, h + 0.75, z), Vector3(w + 0.4, 1.2, d + 0.4), Color("#dedad2"))
					B.box(M.stone, Vector3(x, 3.0, z), Vector3(w + 0.6, 6.0, d + 0.6), Color("#e8dcc4"))
					B.box(M.plain, Vector3(x, h / 2 + 0.15, z - d / 2 - 0.15), Vector3(1.2, h, 0.4), Color("#dedad2"))
					add_box(x - w / 2 - 0.3, z - d / 2 - 0.3, x + w / 2 + 0.3, z + d / 2 + 0.3, h)
					if k == 0:
						var names := [["برج العليا", "OLAYA TOWER"], ["مركز الأعمال", "BUSINESS CENTER"], ["برج النخيل", "AL-NAKHEEL TOWER"], ["برج المملكة للتقنية", "TECH TOWER"]]
						var nm: Array = names[(b.i + b.j) % names.size()]
						sign_board(Vector3(x, h + 3.6, z + d / 2 - 1), 0.0, 10, 3.2, nm[0], nm[1], Color("#0d2b3e"), Color("#e9f2f7"))
			for i in 6:
				bed_palm(B, cx - 22 + i * 8.8, cz + 22.3, 0.156, 1.0)
		"fuel":
			lot.call(Color("#d8c3a0"), M.sand)
			Brands.aramco(self, B, cx, cz)
			# north-west corner: kerbed lawn with palms beside the station
			B.quad_y(M.grass, cx - 24.3, cz - 24.3, cx - 15.0, cz - 12.0, 0.17, Color.WHITE, 2.0)
			for e in [[cx - 19.65, cz - 11.9, 9.5, 0.2], [cx - 14.9, cz - 18.15, 0.2, 12.5]]:
				B.box(M.concrete, Vector3(e[0], 0.2, e[1]), Vector3(e[2], 0.1, e[3]), Color("#d6d0c4"))
			palm(B, cx - 21.0, cz - 21.0, 0.17)
			palm(B, cx - 18.0, cz - 15.5, 0.17)
			# south half: two villas, as in the neighbouring residential blocks
			for q in [[-1, 1], [1, 1]]:
				var lx: float = cx + q[0] * 12.5
				var lz: float = cz + q[1] * 12.5
				var col := Color(PAL[int(rnd.next() * PAL.size())])
				_lot_wall(B, lx - 11, lz - 9, lx + 11, lz + 11, Color("#e7d8bf"), "s")
				_villa(B, lx + rnd.rr(-1, 1), lz + 1.5, rnd.rr(11, 13), rnd.rr(9, 11), rnd.rr(6.5, 8.5), col, 0.0)
				bed_palm(B, lx + q[0] * 7.5, lz + 7.5)
		"dining":
			lot.call(Color("#d3c6ae"), M.concrete)
			Brands.albaik(self, B, Brands._frame(cx, cz, Vector3(0, 0, -1), 1.0))
			Brands.herfy(self, B, Brands._frame(cx, cz, Vector3(1, 0, 0), 1.0))
			Brands.kudu(self, B, Brands._frame(cx, cz, Vector3(0, 0, 1), 1.0))
			Brands.maestro(self, B, Brands._frame(cx, cz, Vector3(-1, 0, 0), 1.0))
			# planted cross between the four pads
			B.quad_y(M.grass, cx - 0.5, cz - 23.5, cx + 0.5, cz + 23.5, 0.17, Color.WHITE, 2.0)
			B.quad_y(M.grass, cx - 23.5, cz - 0.5, cx + 23.5, cz + 0.5, 0.171, Color.WHITE, 2.0)
			for k in 4:
				var a := k * PI / 2 + PI / 4
				bed_palm(B, cx + cos(a) * 3.2, cz + sin(a) * 3.2, 0.17, 0.9)
		"shops":
			lot.call(Color("#d3c6ae"), M.concrete)
			for side in [-1, 1]:
				var z: float = cz + side * 19
				B.box(M.facade, Vector3(cx, 2.9, z), Vector3(46, 5.5, 10), Color("#f0e6d4"), 0.0, Vector2(4, 3.5))
				B.box(M.stone, Vector3(cx, 5.9, z), Vector3(46.4, 0.6, 10.4), Color("#d9c6a4"))
				add_box(cx - 23, z - 5, cx + 23, z + 5, 6)
				B.box(M.plain, Vector3(cx, 3.6, z + side * 5.6), Vector3(46, 0.25, 1.4), Color("#6b5a44"))
				for i in 6:
					if b.i == 3 and b.j == 1 and side < 0 and i == 2:
						Brands.shawaya(self, B, Vector3(cx - 19.5 + i * 7.8, 0.15, z + side * 5.0), PI)
						continue
					var sh: Array = SHOPS[_shop_i % SHOPS.size()]
					_shop_i += 1
					sign_board(Vector3(cx - 19.5 + i * 7.8, 4.55, z + side * 5.12), PI if side < 0 else 0.0, 6.2, 1.5, sh[0], sh[1], Color(sh[2]))
					# glass shopfront
					B.box(M.glass, Vector3(cx - 19.5 + i * 7.8, 1.6, z + side * 5.02), Vector3(5.6, 2.6, 0.06), Color("#bcd6e6"))
			_villa(B, cx, cz, 14, 10, 9, Color("#eee2cc"), 0.0)
		"mosque":
			_mosque(B, cx, cz)
		"park":
			B.quad_y(M.grass, cx - (S - 7) / 2, cz - (S - 7) / 2, cx + (S - 7) / 2, cz + (S - 7) / 2, 0.157, Color.WHITE, 4.0)
			var bands := [[5.0, 7.4], [11.0, 13.6], [19.0, 22.0]]
			for i in 16:
				var bd: Array = bands[i % 3] if i < 14 else bands[2]
				var a := i * 2.399 + rnd.rr(-0.2, 0.2)
				var rr := rnd.rr(bd[0], bd[1])
				bed_palm(B, cx + cos(a) * rr, cz + sin(a) * rr, 0.157, 0.95)
			for i in 6:
				var ang := (i / 6.0) * TAU
				B.box(M.plain, Vector3(cx + cos(ang) * 9, 0.6, cz + sin(ang) * 9), Vector3(2.2, 0.15, 0.7), Color("#7b5a3a"), -ang)
			B.add_mesh(U.cyl(3, 3.4, 0.8, 24), M.stone, Transform3D(Basis.IDENTITY, Vector3(cx, 0.55, cz)), Color("#e1d8c8"))
			var water := U.mesh_node(U.cyl(2.7, 2.7, 0.1, 24), U.mat(Color("#3f9fc0"), 0.05, 0.1), Vector3(cx, 0.92, cz), self, false)
			water.name = "Fountain"
			add_cyl(cx, cz, 3.4, 1)
			# walking track ring (popular in Al Rimal parks)
			B.add_mesh(_ring_mesh(15, 17, 40), M.plain, Transform3D(Basis.IDENTITY, Vector3(cx, 0.165, cz)), Color("#b0553a"))
		"depot":
			_depot(B, cx, cz)
		"hq":
			hq = HQ.new()
			hq.name = "HQ"
			add_child(hq)
			hq.build(self, cx, cz)
		"construction":
			B.quad_y(M.plain, cx - (S - 2) / 2, cz - (S - 2) / 2, cx + (S - 2) / 2, cz + (S - 2) / 2, 0.01, Color("#a98a62"))
			for f in 5:
				B.box(M.concrete, Vector3(cx, 3.6 * (f + 1), cz), Vector3(24, 0.4, 18), Color.WHITE)
				if f < 4:
					for a in 4:
						for c in 3:
							B.box(M.concrete, Vector3(cx - 11 + a * 7.33, 3.6 * f + 1.8, cz - 8 + c * 8), Vector3(0.5, 3.6, 0.5), Color.WHITE)
			add_box(cx - 12, cz - 9, cx + 12, cz + 9, 19)
			var kx := cx + 18
			var kz := cz - 18
			var yel := Color("#f2b01e")
			B.box(M.metal, Vector3(kx, 18, kz), Vector3(1.4, 36, 1.4), yel)
			B.box(M.metal, Vector3(kx + 10, 36.5, kz), Vector3(30, 1, 1), yel)
			B.box(M.plain, Vector3(kx - 7, 36, kz), Vector3(4, 2, 2), Color("#777777"))
			B.box(M.metal, Vector3(kx + 1, 38, kz), Vector3(0.4, 3, 0.4), yel)
			B.box(M.plain, Vector3(kx + 18, 31, kz), Vector3(0.06, 10, 0.06), Color("#222222"))
			B.box(M.plain, Vector3(kx + 18, 25.8, kz), Vector3(1.5, 0.4, 1.5), Color("#333333"))
			B.box(M.metal, Vector3(kx + 1.2, 35.4, kz), Vector3(1.6, 1.4, 1.6), Color("#e0e0e0"))
			add_box(kx - 1, kz - 1, kx + 1, kz + 1, 40)
			_hoarding(B, cx, cz, 27, "w", false)
			B.add_mesh(_cone(3, 2.2), M.sand, Transform3D(Basis.IDENTITY, Vector3(cx + 16, 1.1, cz + 18)), Color("#c9a77a"))
			add_cyl(cx + 16, cz + 18, 2.6, 2)
			# parked excavator
			_excavator(B, cx - 16, cz + 16)
		"lotA", "lotB":
			_hoarding(B, cx, cz, 27, "n" if t == "lotA" else "e", true)
			for i in 8:
				var x := cx + rnd.rr(-22, 22)
				var z := cz + rnd.rr(-22, 22)
				if absf(x - cx - 4) < 9 and absf(z - cz - 2) < 7:
					continue
				var rock := SphereMesh.new()
				rock.radius = rnd.rr(0.4, 1.1)
				rock.height = rock.radius * 1.3
				rock.radial_segments = 6
				rock.rings = 3
				var rot := rnd.rr(0, 3)
				if t != "lotB":     # lot B's yard is the speed-bump arena: keep it clear
					B.add_mesh(rock, M.concrete, Transform3D(Basis(Vector3.UP, rot), Vector3(x, 0.3, z)), Color("#cccccc"))
			B.box(M.concrete, Vector3(cx - 15, 1.5, cz - 15), Vector3(6, 3, 6), Color("#bbbbbb"))
			add_box(cx - 18, cz - 18, cx - 12, cz - 12, 3)
			B.box(M.plain, Vector3(cx + 18, 1.3, cz + 16), Vector3(2.4, 2.6, 6), Color("#9a9a8a"))
			add_box(cx + 16.8, cz + 13, cx + 19.2, cz + 19, 3)
			b.raised = false
	_street_trees(B, b)
	B.build(self, true, "Block_%d_%d" % [b.i, b.j])
	for mi in parked_near.build(self, true, "Parked_%d_%d" % [b.i, b.j]):
		mi.visibility_range_end = CarModel.NEAR_PARKED
	for mi in parked_far.build(self, false, "ParkedFar_%d_%d" % [b.i, b.j]):
		mi.visibility_range_begin = CarModel.NEAR_PARKED
	parked_near = MeshBatch.new()
	parked_far = MeshBatch.new()

## Street trees in grates along the sidewalks, between the street lamps: date palms on commercial
## streets, round shade trees on residential ones. Skips driveways, site gear (valves, cabinets,
## hoardings) and blocks whose edges carry gates or hoardings.
func _street_trees(B: MeshBatch, b: Dictionary) -> void:
	var t: String = b.type
	if not b.raised or t in ["hq", "depot", "construction", "lotA", "lotB"]:
		return
	var cx: float = b.cx
	var cz: float = b.cz
	var lamps: Array = Brands._lamps(cx, cz)
	var shade := t == "residential"
	for side in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
		# trees alternate with this side's lamps: 7 m and 14 m either side of each lamp
		var us := []
		for l in lamps:
			var lu: float = (l.x - cx) if side.x == 0 else (l.z - cz)
			var ln: float = (l.z - cz) if side.x == 0 else (l.x - cx)
			if absf(ln - (side.y if side.x == 0 else side.x) * 27.1) > 0.5:
				continue
			for d in [-14.0, -7.0, 7.0, 14.0]:
				var u: float = lu + d
				if absf(u) > 23.5:
					continue
				var dup := false
				for o in us:
					if absf(o - u) < 3.0:
						dup = true
				if not dup:
					us.append(u)
		for u in us:
			var x: float = cx + side.x * 25.9 + (u if side.x == 0 else 0.0)
			var z: float = cz + side.y * 25.9 + (u if side.y == 0 else 0.0)
			var ok := true
			for l in lamps:
				if Vector2(l.x - x, l.z - z).length() < 3.0:
					ok = false
			for r in tree_keepout:
				if r.grow(0.8).has_point(Vector2(x, z)):
					ok = false
			if not ok:
				continue
			# grate: dark cast-iron square with a frame, flush with the paving
			B.box(M.plain, Vector3(x, 0.152, z), Vector3(1.3, 0.012, 1.3), Color("#3b3733"))
			for e in [[0.0, -0.62, 1.3, 0.06], [0.0, 0.62, 1.3, 0.06], [-0.62, 0.0, 0.06, 1.3], [0.62, 0.0, 0.06, 1.3]]:
				B.box(M.metal, Vector3(x + e[0], 0.156, z + e[1]), Vector3(e[2], 0.014, e[3]), Color("#55504a"))
			if shade:
				shade_tree(B, x, z, 0.155)
			else:
				palm(B, x, z, 0.155)
			street_trees += 1

## Round-crowned street tree (neem / conocarpus look): trunk, a few overlapping leaf masses.
func shade_tree(B: MeshBatch, x: float, z: float, base := 0.155) -> void:
	ShadeTree.build(B, M, rnd, Vector3(x, base, z))
	add_cyl(x, z, 0.22, 3.6)

func _cone(r: float, h: float, seg := 10) -> CylinderMesh:
	return U.cyl(0.001, r, h, seg)

func _ring_mesh(r0: float, r1: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := float(i) / seg * TAU
		var a1 := float(i + 1) / seg * TAU
		var p := [Vector3(cos(a0) * r0, 0, sin(a0) * r0), Vector3(cos(a0) * r1, 0, sin(a0) * r1), Vector3(cos(a1) * r1, 0, sin(a1) * r1), Vector3(cos(a1) * r0, 0, sin(a1) * r0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p[k].x, p[k].z) / 4.0)
			st.add_vertex(p[k])
	return st.commit()

func traffic_parked(B: MeshBatch, x: float, z: float, ry: float) -> void:
	var col: Color = [Color("#f4f4f4"), Color("#1b1b1b"), Color("#c9b28a"), Color("#6b6f73"), Color("#8c1c1c"), Color("#2b4a7a"), Color("#d9d9d9")][int(rnd.next() * 7)]
	var kind: String = ["sedan", "suv", "hatch", "pickup", "suv", "sedan", "van"][int(rnd.next() * 7)]
	CarModel.add_parked(parked_near, parked_far, kind, col, Transform3D(Basis(Vector3.UP, ry), Vector3(x, 0.0, z)))
	add_box(x - 2.4, z - 1.1, x + 2.4, z + 1.1, 2)

func _excavator(B: MeshBatch, x: float, z: float) -> void:
	var y := Color("#f2b01e")
	B.box(M.plain, Vector3(x, 0.45, z), Vector3(2.6, 0.9, 4.2), Color("#2a2a2a"))
	B.box(M.metal, Vector3(x, 1.5, z), Vector3(2.6, 1.3, 2.8), y)
	B.box(M.metal, Vector3(x + 0.6, 2.6, z - 0.4), Vector3(1.2, 1.2, 1.4), Color("#2b3a44"))
	B.box(M.metal, Vector3(x - 0.5, 2.8, z + 2.2), Vector3(0.5, 0.5, 3.6), y, 0.0, Vector2.ZERO, Basis(Vector3.RIGHT, -0.5))
	B.box(M.metal, Vector3(x - 0.5, 2.2, z + 4.2), Vector3(0.45, 2.4, 0.45), y, 0.0, Vector2.ZERO, Basis(Vector3.RIGHT, 0.4))
	B.box(M.plain, Vector3(x - 0.5, 0.9, z + 4.7), Vector3(1.1, 0.7, 0.8), Color("#3a3a3a"))
	add_box(x - 1.4, z - 2.2, x + 1.4, z + 5.1, 3.5)

func _landmark_tower(B: MeshBatch, cx: float, cz: float) -> void:
	# a sky-bridge tower: two tapering wings joined by a bridge near the top
	var h := 120.0
	var base := Color("#d8e6ef")
	for side in [-1, 1]:
		for k in 12:
			var y0 := k * h / 12.0
			var w := lerpf(9.0, 4.0, float(k) / 12.0)
			B.box(M.glass, Vector3(cx + side * (w / 2 + lerpf(2.0, 10.0, float(k) / 12.0) - w / 2), y0 + h / 24.0 + 0.15, cz), Vector3(w, h / 12.0, 26 - k * 0.8), base, 0.0, Vector2(6, 4))
	B.box(M.metal, Vector3(cx, h * 0.82, cz), Vector3(24, 3.5, 6), Color("#c8d2d8"))
	B.box(M.glass, Vector3(cx, 7, cz), Vector3(30, 14, 30), Color("#e8f0f4"), 0.0, Vector2(6, 4))
	B.box(M.stone, Vector3(cx, 14.4, cz), Vector3(31, 0.8, 31), Color("#e8dcc4"))
	add_box(cx - 15, cz - 15, cx + 15, cz + 15, h)
	sign_board(Vector3(cx, 17.5, cz + 15.4), 0.0, 12, 3.0, "مركز الرمال المالي", "AL RIMAL FINANCIAL CENTER", Color("#0d2b3e"), Color("#e9f2f7"))
	# aviation light
	var red := U.emissive(Color("#ff2a1a"), 4.0)
	U.mesh_node(U.sphere(0.6), red, Vector3(cx, h * 0.82 + 2.2, cz), self, false)

func _mosque(B: MeshBatch, cx: float, cz: float) -> void:
	var S := 56.0
	B.quad_y(M.stone, cx - (S - 7) / 2, cz - (S - 7) / 2, cx + (S - 7) / 2, cz + (S - 7) / 2, 0.156, Color("#efe7d6"), 3.0)
	var col := Color("#f4efe4")
	var trim := Color("#d9c6a4")
	B.box(M.facade, Vector3(cx, 5.65, cz), Vector3(22, 11, 22), col, 0.0, Vector2(4, 3.5))
	B.box(M.stone, Vector3(cx, 11.5, cz), Vector3(23, 0.8, 23), trim)
	var prism := PrismMesh.new()
	prism.size = Vector3(0.8, 0.9, 0.3)
	var a := -10.0
	while a <= 10.0:
		for s in [-1, 1]:
			B.add_mesh(prism, M.stone, Transform3D(Basis.IDENTITY, Vector3(cx + a, 12.35, cz + s * 11.3)), trim)
			B.add_mesh(prism, M.stone, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(cx + s * 11.3, 12.35, cz + a)), trim)
		a += 2.0
	B.add_mesh(U.cyl(6.2, 6.2, 2, 28), M.stone, Transform3D(Basis.IDENTITY, Vector3(cx, 12.9, cz)), col)
	B.add_mesh(U.sphere(6.2, 32, 14, true), M.metal, Transform3D(Basis.IDENTITY, Vector3(cx, 13.9, cz)), Color("#2f8f6a"))
	B.add_mesh(U.cyl(0.08, 0.15, 2, 6), M.metal, Transform3D(Basis.IDENTITY, Vector3(cx, 21.1, cz)), Color("#d4af37"))
	# Najdi square minaret, tapering, with a lantern
	var mx := cx + 15
	var mz := cz - 15
	for k in 6:
		var w := 3.4 - k * 0.32
		B.box(M.stone, Vector3(mx, 2.5 + k * 5, mz), Vector3(w, 5.0, w), col)
	B.box(M.stone, Vector3(mx, 30.6, mz), Vector3(3.6, 0.6, 3.6), trim)
	B.box(M.facade, Vector3(mx, 32.4, mz), Vector3(2.0, 3, 2.0), col, 0.0, Vector2(4, 3.5))
	B.add_mesh(_cone(1.5, 3.2, 4), M.metal, Transform3D(Basis(Vector3.UP, PI / 4), Vector3(mx, 35.5, mz)), Color("#2f8f6a"))
	add_box(cx - 11, cz - 11, cx + 11, cz + 11, 20)
	add_box(mx - 1.8, mz - 1.8, mx + 1.8, mz + 1.8, 36)
	for i in 8:
		bed_palm(B, cx - 22 + (i % 4) * 14.6, cz + (-22 if i < 4 else 22))
	sign_board(Vector3(cx, 8.5, cz + 11.1), 0.0, 7, 2.2, "جامع العليا", "OLAYA MOSQUE", Color("#f4efe4"), Color("#1f6b4f"), false)

func _depot(B: MeshBatch, cx: float, cz: float) -> void:
	B.quad_y(M.concrete, cx - (56 - 7) / 2.0, cz - (56 - 7) / 2.0, cx + (56 - 7) / 2.0, cz + (56 - 7) / 2.0, 0.156, Color("#9a9893"), 4.0)   # worn concrete yard
	var bx := cx - 12
	var bz := cz - 14
	B.box(M.facade, Vector3(bx, 4.15, bz), Vector3(26, 8, 14), Color("#f5f2ea"), 0.0, Vector2(4, 3.5))
	B.box(M.plain, Vector3(bx, 8.4, bz), Vector3(26.6, 0.6, 14.6), Color("#0f7a4a"))
	B.box(M.metal, Vector3(bx + 8, 2.5, bz + 7.05), Vector3(6, 4.6, 0.2), Color("#3b3f44"))
	add_box(bx - 13, bz - 7, bx + 13, bz + 7, 9)
	depot = Vector3(cx + 12, 0.15, cz + 4)
	for o in [[-5, -4], [5, -4], [-5, 4], [5, 4]]:
		B.box(M.metal, Vector3(depot.x + o[0], 3, depot.z + o[1]), Vector3(0.4, 6, 0.4), Color("#0f7a4a"))
		add_cyl(depot.x + o[0], depot.z + o[1], 0.3, 6)
	B.box(M.plain, Vector3(depot.x, 6.1, depot.z), Vector3(11, 0.3, 9), Color("#e8e8e2"))
	for i in 4:
		B.box(M.mark, Vector3(depot.x - 5 + i * 3.33 + 0.01, 0.17, depot.z), Vector3(0.18, 0.01, 8), Color("#f0c419"))
	B.add_mesh(_cone(3, 2.4), M.gravel, Transform3D(Basis.IDENTITY, Vector3(cx - 18, 1.35, cz + 14)), Color.WHITE)
	add_cyl(cx - 18, cz + 14, 2.6, 2.4)
	B.add_mesh(_cone(2.6, 2), M.sand, Transform3D(Basis.IDENTITY, Vector3(cx - 11, 1.15, cz + 18)), Color.WHITE)
	add_cyl(cx - 11, cz + 18, 2.3, 2)
	for i in 5:
		B.add_mesh(U.cyl(0.35, 0.35, 6, 12), M.plain, Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(cx + 2, 0.5 + (i % 2) * 0.6, cz + 20 + (i - 2) * 0.72)), Color("#2a6fb5"))
	add_box(cx - 1, cz + 18, cx + 5, cz + 22, 1.5)
	_lot_wall(B, cx - 27, cz - 27, cx + 27, cz + 27, Color("#0f7a4a"), "e", 9)
	sign_board(Vector3(bx, 6.4, bz + 7.15), 0.0, 14, 3.2, "أمانة الرمال · مستودع الصيانة", "AL RIMAL MUNICIPALITY · MAINTENANCE DEPOT", Color("#0f7a4a"))
	depot_building = Vector3(bx, 0, bz)

func _hoarding(B: MeshBatch, cx: float, cz: float, h: float, gate: String, broken: bool) -> void:
	var H := 2.6
	var white := Color("#f4f4f0")
	var green := Color("#0f7a4a")
	for side in ["n", "s", "w", "e"]:
		var horiz: bool = side == "n" or side == "s"
		var off: float = -h if (side == "n" or side == "w") else h
		for i in 9:
			var a := -27.0 + 3 + i * 6
			if side == gate and i == 4:
				continue
			if broken and (i * 7 + side.unicode_at(0)) % 5 == 0:
				continue
			var x := cx + a if horiz else cx + off
			var z := cz + off if horiz else cz + a
			var tilt := Basis(Vector3.FORWARD, ((i % 3) - 1) * 0.06) if broken else Basis.IDENTITY
			var ry := 0.0 if horiz else PI / 2
			B.box(M.plain, Vector3(x, H / 2, z), Vector3(6, H, 0.08), white, ry, Vector2.ZERO, tilt)
			B.box(M.plain, Vector3(x, H - 0.25, z), Vector3(6.02, 0.3, 0.1), green, ry, Vector2.ZERO, tilt)
			B.box(M.plain, Vector3(x, 0.25, z), Vector3(6.02, 0.3, 0.1), green, ry, Vector2.ZERO, tilt)
			if horiz:
				add_box(x - 3, z - 0.15, x + 3, z + 0.15, H)
			else:
				add_box(x - 0.15, z - 3, x + 0.15, z + 3, H)
			if i == 2 and side == ("s" if not broken else "w"):
				var lab := _label("مشروع قيد الإنشاء" if not broken else "خطر — ممنوع الدخول", Vector3(x + (0.0 if horiz else off / absf(off) * 0.06), 1.4, z + (off / absf(off) * 0.06 if horiz else 0.0)), (0.0 if off > 0 else PI) if horiz else (PI / 2 if off > 0 else -PI / 2), 60, green if not broken else Color("#c0241a"))
				lab.pixel_size = 0.008

# ------------------------------------------------------------------ street furniture
func _street_furniture() -> void:
	var pts := []
	for k in N + 1:
		for seg in N:
			var a := R[seg] + RW / 2 + 6
			while a < R[seg + 1] - RW / 2 - 4:
				pts.append([a, R[k] - RW / 2 - 0.9, 0.0])
				pts.append([a + 14, R[k] + RW / 2 + 0.9, PI])
				pts.append([R[k] - RW / 2 - 0.9, a + 14, PI / 2])
				pts.append([R[k] + RW / 2 + 0.9, a, -PI / 2])
				a += 28
	var n := pts.size()
	var pole_m := MultiMesh.new()
	pole_m.transform_format = MultiMesh.TRANSFORM_3D
	pole_m.mesh = U.cyl(0.09, 0.14, 8, 8)
	pole_m.instance_count = n
	var arm_m := MultiMesh.new()
	arm_m.transform_format = MultiMesh.TRANSFORM_3D
	arm_m.mesh = U.box(0.1, 0.1, 2.2)
	arm_m.instance_count = n
	var bulb_m := MultiMesh.new()
	bulb_m.transform_format = MultiMesh.TRANSFORM_3D
	bulb_m.mesh = U.box(0.5, 0.16, 0.9)
	bulb_m.instance_count = n
	var pool_m := MultiMesh.new()
	pool_m.transform_format = MultiMesh.TRANSFORM_3D
	var pq := PlaneMesh.new()
	pq.size = Vector2(12, 12)
	pool_m.mesh = pq
	pool_m.instance_count = n
	for i in n:
		var x: float = pts[i][0]
		var z: float = pts[i][1]
		var ry: float = pts[i][2]
		var dx := sin(ry)
		var dz := cos(ry)
		pole_m.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x, 4, z)))
		arm_m.set_instance_transform(i, Transform3D(Basis(Vector3.UP, ry), Vector3(x + dx * 1.1, 7.9, z + dz * 1.1)))
		bulb_m.set_instance_transform(i, Transform3D(Basis(Vector3.UP, ry), Vector3(x + dx * 2.1, 7.8, z + dz * 2.1)))
		pool_m.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x + dx * 2.6, 0.05, z + dz * 2.6)))
		add_cyl(x, z, 0.18, 8)
		lamp_pts.append(Vector3(x + dx * 2.1, 7.6, z + dz * 2.1))
	var steel := U.mat(Color("#8a8f94"), 0.4, 0.6)
	for mm in [[pole_m, steel], [arm_m, steel], [bulb_m, bulb_mat]]:
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm[0]
		mi.material_override = mm[1]
		add_child(mi)
	lamp_pool_mat = StandardMaterial3D.new()
	lamp_pool_mat.albedo_texture = U.tex("glow")
	lamp_pool_mat.albedo_color = Color(1, 0.85, 0.62, 0)
	lamp_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lamp_pool_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	lamp_pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_pool_mat.no_depth_test = false
	lamp_pool_mat.render_priority = 2
	var pmi := MultiMeshInstance3D.new()
	pmi.multimesh = pool_m
	pmi.material_override = lamp_pool_mat
	pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pmi)
	# street name plates at every junction (Arabic over English, Saudi style green plates)
	var pole_mat := U.mat(Color("#777c80"), 0.5, 0.5)
	for i in N + 1:
		for k in N + 1:
			var x := R[i] + RW / 2 + 1.3
			var z := R[k] + RW / 2 + 1.3
			U.mesh_node(U.cyl(0.06, 0.06, 3.6, 6), pole_mat, Vector3(x, 1.95, z), self)
			add_cyl(x, z, 0.12, 3.6)
			sign_board(Vector3(x, 3.35, z), 0.0, 2.4, 0.8, I18n.EXTRA.get(H_NAMES[k], H_NAMES[k]), H_NAMES[k], Color("#0f6b45"), Color.WHITE, false, null, true)
			sign_board(Vector3(x, 2.45, z), PI / 2, 2.4, 0.8, I18n.EXTRA.get(V_NAMES[i], V_NAMES[i]), V_NAMES[i], Color("#0f6b45"), Color.WHITE, false, null, true)
	# traffic lights around the central blocks
	var housing := U.box(0.45, 1.3, 0.4)
	var lamp_g := U.sphere(0.13, 10, 6)
	var dark := U.mat(Color("#222222"), 0.6)
	signal_idx.clear()
	for j in SIGNALS.size():
		signal_idx[SIGNALS[j]] = j
		var p := [R[SIGNALS[j].x], R[SIGNALS[j].y]]
		# two poles on opposite corners; each carries a head for the north-south approach (upper) and one
		# for the east-west approach (lower, turned 90°), so every approach sees a signal across the junction
		for o in [[-RW / 2 - 0.6, -RW / 2 - 0.6, 0.0], [RW / 2 + 0.6, RW / 2 + 0.6, PI]]:
			var g := Node3D.new()
			g.position = Vector3(p[0] + o[0], 0, p[1] + o[1])
			g.rotation.y = o[2]
			add_child(g)
			U.mesh_node(U.cyl(0.1, 0.12, 4.2, 8), pole_mat, Vector3(0, 2.1, 0), g)
			for head in [[0.0, 4.4, true], [PI / 2, 3.0, false]]:
				var hn := Node3D.new()
				hn.rotation.y = head[0]
				g.add_child(hn)
				U.mesh_node(housing, dark, Vector3(0, head[1], 0), hn)
				var lamps := []
				for li in 3:
					var c: Color = [Color("#ff2a1a"), Color("#ffb800"), Color("#22dd55")][li]
					var lm := U.emissive(c, 0.0)
					lm.albedo_color = Color("#222222")
					U.mesh_node(lamp_g, lm, Vector3(0, head[1] + 0.4 - li * 0.4, 0.21), hn, false)
					lamps.append([lm, c])
				tlights.append({"L": lamps, "j": j, "z": head[2], "st": -1})
			add_cyl(p[0] + o[0], p[1] + o[1], 0.15, 4.5)

func _highways() -> void:
	# ring roads: concrete median barriers (with gaps at junctions) + overhead direction gantries
	var B := MeshBatch.new()
	var conc := Color("#d8d4cc")
	for k in [0, N]:
		for seg in N:
			var a0 := R[seg] + RW / 2 + 2
			var a1 := R[seg + 1] - RW / 2 - 2
			var mid := (a0 + a1) / 2
			var ln := a1 - a0
			B.box(M.concrete, Vector3(mid, 0.45, R[k]), Vector3(ln, 0.9, 0.5), conc)
			add_box(a0, R[k] - 0.3, a1, R[k] + 0.3, 1)
			B.box(M.concrete, Vector3(R[k], 0.45, mid), Vector3(0.5, 0.9, ln), conc)
			add_box(R[k] - 0.3, a0, R[k] + 0.3, a1, 1)
	B.build(self, true, "Medians")
	_ring_verge()
	var gm := U.mat(Color("#9aa0a4"), 0.4, 0.7)
	var gantries := [[Vector3(-HALF + 35, 0, R[0]), 0.0, "الدائري الشمالي ← طريق الملك فهد", "Northern Ring Rd → King Fahd Rd"],
		[Vector3(R[N], 0, -HALF + 105), PI / 2, "الدائري الشرقي ← مطار الملك خالد", "Eastern Ring Rd → King Khalid Airport"],
		[Vector3(HALF - 35, 0, R[N]), PI, "الدائري الجنوبي ← طريق مكة", "Southern Ring Rd → Makkah Rd"],
		[Vector3(R[0], 0, HALF - 105), -PI / 2, "الدائري الغربي ← الدرعية", "Western Ring Rd → Diriyah"]]
	for g in gantries:
		var n := Node3D.new()
		n.position = g[0]
		n.rotation.y = g[1]
		add_child(n)
		for s in [-1, 1]:
			U.mesh_node(U.box(0.35, 7.2, 0.35), gm, Vector3(s * (RW / 2 + 0.8), 3.6, 0), n)
		U.mesh_node(U.box(RW + 2, 0.4, 0.4), gm, Vector3(0, 7.0, 0), n)
		sign_board(Vector3(0, 6.0, 0.25), 0.0, RW - 1, 2.2, g[2], g[3], Color("#0f6b45"), Color.WHITE, true, n)
		var b := n.global_transform
		var p1 := b * Vector3(-(RW / 2 + 0.8), 0, 0)
		var p2 := b * Vector3(RW / 2 + 0.8, 0, 0)
		add_cyl(p1.x, p1.z, 0.3, 7)
		add_cyl(p2.x, p2.z, 0.3, 7)
	# speed limit signs (Saudi style: red ring, black numerals)
	for i in [1, 3]:
		for k in [1, 4]:
			var x := R[i] + RW / 2 + 1.2
			var z := R[k] - RW / 2 - 8
			U.mesh_node(U.cyl(0.05, 0.05, 2.6, 6), gm, Vector3(x, 1.3, z), self)
			var disc := U.mesh_node(U.cyl(0.42, 0.42, 0.04, 24), U.mat(Color("#d21d1d"), 0.5), Vector3(x, 2.7, z), self)
			disc.rotation.x = PI / 2
			var inner := U.mesh_node(U.cyl(0.33, 0.33, 0.05, 24), U.mat(Color.WHITE, 0.5), Vector3(x, 2.7, z), self)
			inner.rotation.x = PI / 2
			var l := _label("60", Vector3(x, 2.7, z + 0.035), 0.0, 40, Color.BLACK)
			l.pixel_size = 0.009

## Outer verge of the ring roads: a kerbed 5 m strip of desert gravel with drought-tolerant shrubs and
## date palms every 17.5 m, broken where the approach road leaves the city, with palm clusters at
## the four outer corners.
var verge_palms := 0
func _ring_verge() -> void:
	# one batch per 70 m chunk of each side, so chunks are frustum- and shadow-culled individually
	var chunks := {}
	var chunk := func(p: Vector3) -> MeshBatch:
		var key := "%d_%d" % [int(floor((p.x + 400.0) / 70.0)), int(floor((p.z + 400.0) / 70.0))]
		if not chunks.has(key):
			chunks[key] = MeshBatch.new()
		return chunks[key]
	var e0 := HALF + RW / 2 + 0.6      # kerb line, just off the asphalt
	var e1 := e0 + 5.0
	var em := (e0 + e1) / 2
	var gap_lo := R[2] - RW / 2 - 3.0   # approach road (north side, x around R[2])
	var gap_hi := R[2] + RW / 2 + 3.0
	verge_palms = 0
	for sd in 4:
		# along: coordinate along the road; the strip spans [-e1, e1] so the corners join up
		var pieces := [[-e1, e1]]
		if sd == 0:
			pieces = [[-e1, gap_lo], [gap_hi, e1]]
		var split := []
		for pc in pieces:
			var a: float = pc[0]
			while a < pc[1] - 0.01:
				var b := minf(pc[1], floor((a + 400.0) / 70.0) * 70.0 - 400.0 + 70.0)
				split.append([a, b])
				a = b
		for pc in split:
			var a0: float = pc[0]
			var a1: float = pc[1]
			var ln := a1 - a0
			var mid := (a0 + a1) / 2
			var c := Vector3.ZERO
			var sz := Vector3.ZERO
			match sd:
				0: c = Vector3(mid, 0, -em); sz = Vector3(ln, 0, 5.0)
				1: c = Vector3(mid, 0, em); sz = Vector3(ln, 0, 5.0)
				2: c = Vector3(-em, 0, mid); sz = Vector3(5.0, 0, ln)
				3: c = Vector3(em, 0, mid); sz = Vector3(5.0, 0, ln)
			var B: MeshBatch = chunk.call(c)
			B.box(M.plain, c + Vector3(0, 0.05, 0), Vector3(sz.x, 0.1, sz.z), Color("#5f5140"))          # desert gravel
			for ed in [-1.0, 1.0]:
				var kp := c + (Vector3(0, 0.09, ed * 2.5) if sd < 2 else Vector3(ed * 2.5, 0.09, 0))
				B.box(M.concrete, kp, Vector3(sz.x if sd < 2 else 0.25, 0.18, 0.25 if sd < 2 else sz.z), Color("#d6d0c4"))
			var u := a0 + 4.0
			var k := 0
			while u < a1 - 3.0:
				var p := Vector3(u, 0, -em) if sd == 0 else (Vector3(u, 0, em) if sd == 1 else (Vector3(-em, 0, u) if sd == 2 else Vector3(em, 0, u)))
				B = chunk.call(p)
				if k % 2 == 0 and absf(u) < e0 - 2.0:
					palm(B, p.x, p.z, 0.1)
					verge_palms += 1
				else:
					# shrub clump: low rounded masses in sage / olive greens
					for j in 3:
						var off := Vector3(rnd.rr(-1.6, 1.6), 0, rnd.rr(-1.2, 1.2)) if sd < 2 else Vector3(rnd.rr(-1.2, 1.2), 0, rnd.rr(-1.6, 1.6))
						var r := rnd.rr(0.35, 0.6)
						Shrub.add(B, M, p + off + Vector3(0, 0.08, 0), r * 1.2, [Color("#b8b878"), Color("#9aaa66"), Color("#c2c08a")][j], 0.65, rnd.rr(0, TAU))
				u += 8.75
				k += 1
	# palm clusters at the four outer corners
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			for j in 3:
				var p := Vector3(cx * (em + [0.0, 1.2, -1.2][j] * 0.0 + [0.0, 1.6, 0.0][j]), 0, cz * (em + [0.0, 0.0, 1.6][j]))
				palm(chunk.call(p), p.x + cx * 0.6 * j, p.z + cz * 0.6 * j, 0.1)
				verge_palms += 1
	for key in chunks:
		chunks[key].build(self, true, "Verge_" + key)

func _outskirts() -> void:
	var B := MeshBatch.new()
	for i in 46:
		var a := rnd.rr(0, TAU)
		var d := rnd.rr(240, 430)
		var sx := rnd.rr(14, 40)
		var sy := rnd.rr(5, 12)
		var sz := rnd.rr(10, 26)
		var bas := Basis(Vector3.UP, rnd.rr(0, 3)).scaled(Vector3(sx, sy, sz))
		B.add_mesh(U.sphere(1.0, 14, 8), M.dune, Transform3D(bas, Vector3(cos(a) * d, -rnd.rr(2, 5), sin(a) * d)), Color.WHITE, Vector2(6, 3))
	# far desert floor out to the horizon features (visual only; the play area ends at 450 m)
	for q in [[-1100.0, -1100.0, 1100.0, -450.0], [-1100.0, 450.0, 1100.0, 1100.0], [-1100.0, -450.0, -450.0, 450.0], [450.0, -450.0, 1100.0, 450.0]]:
		B.quad_y(M.sand, q[0], q[1], q[2], q[3], -0.02, Color.WHITE, 6.0)
	# the Tuwaiq escarpment on the western horizon: one continuous ridge (talus slope, banded cliff,
	# flat plateau), see _escarpment
	B.add_mesh(_escarpment(), M.plain, Transform3D.IDENTITY, Color.WHITE, Vector2.ONE, true)
	# rounded rocky hills further round the horizon
	for i in 10:
		var a := rnd.rr(0.6, 5.2)
		var d := rnd.rr(650, 820)
		var r := rnd.rr(60, 130)
		var hh := rnd.rr(40, 75)
		var bas := Basis(Vector3.UP, rnd.rr(0, 3)).scaled(Vector3(r, hh, r * rnd.rr(0.6, 1.0)))
		# sunk well below the ground line so only the upper dome shows (no floating rounded underside)
		B.add_mesh(U.sphere(1.0, 16, 8), M.plain, Transform3D(bas, Vector3(cos(a) * d, -hh * 0.55, sin(a) * d)), Color("#a8835e"))
	B.build(self, false, "Outskirts")
	# billboards on the approach road
	var pm := U.mat(Color("#777777"), 0.5, 0.5)
	for bb in [[Vector3(R[2] + 14, 0, -HALF - 30), "مترو الرمال · الآن في الخدمة", "AL RIMAL METRO · NOW OPEN", Color("#0a4a7a")],
			[Vector3(R[2] - 14, 0, -HALF - 90), "بلّغ عن تلف الطرق · اتصل 940", "REPORT ROAD DAMAGE · DIAL 940", Color("#0f7a4a")]]:
		var p: Vector3 = bb[0]
		U.mesh_node(U.cyl(0.3, 0.3, 6, 8), pm, p + Vector3(0, 3, 0), self)
		sign_board(p + Vector3(0, 8, 0), 0.0, 14, 4.6, bb[1], bb[2], bb[3], Color.WHITE, true, null, true)
		add_cyl(p.x, p.z, 0.35, 6)

## The escarpment west of the city: cross-sections every 20 m along z, each a profile in x from the
## desert floor up a talus slope, a near-vertical banded cliff and back across the plateau. Height and
## position wander with two sine octaves; vertex colours give sandy talus, layered rock and a pale top.
func _escarpment() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sections := []
	var z := -900.0
	while z <= 900.0:
		var w := sin(z * 0.004) * 40.0 + sin(z * 0.013 + 1.3) * 14.0
		var h := 88.0 + sin(z * 0.006 + 0.4) * 16.0 + sin(z * 0.021) * 6.0
		var x0 := -640.0 + w             # foot of the talus
		var pts := [Vector2(x0 + 30.0, -2.0), Vector2(x0, 0.0), Vector2(x0 - 34.0, h * 0.38), Vector2(x0 - 41.0, h * 0.7),
			Vector2(x0 - 44.0, h), Vector2(x0 - 300.0, h + 4.0)]
		sections.append([z, pts])
		z += 20.0
	var cols := [Color("#c9a77b"), Color("#c3a074"), Color("#b38a60"), Color("#9c7350"), Color("#d2b58c"), Color("#d8bd94")]
	for i in sections.size() - 1:
		var a: Array = sections[i]
		var b: Array = sections[i + 1]
		for k in a[1].size() - 1:
			var p00 := Vector3(a[1][k].x, a[1][k].y, a[0])
			var p01 := Vector3(a[1][k + 1].x, a[1][k + 1].y, a[0])
			var p10 := Vector3(b[1][k].x, b[1][k].y, b[0])
			var p11 := Vector3(b[1][k + 1].x, b[1][k + 1].y, b[0])
			var n := (p01 - p00).cross(p10 - p00).normalized()
			if n.x < 0:
				n = -n
			for t in [[p00, p11, p01], [p00, p10, p11]]:   # front faces towards the city (+x)
				for v in t:
					# rock strata on the cliff band: alternate lighter / darker layers by height
					var c: Color = cols[k]
					if k == 3 or k == 2:
						c = c.darkened(0.12 * (0.5 + 0.5 * sin(v.y * 0.9)))
					st.set_color(c)
					st.set_normal(n)
					st.add_vertex(v)
	st.generate_normals()
	return st.commit()

# ------------------------------------------------------------------ queries
func ground_height(x: float, z: float) -> float:
	for s in sites:
		if s.open and absf(x - s.x) < s.hx and absf(z - s.z) < s.hz:
			return s.floor_y
	var b = block_at(x, z)
	if b != null and b.raised and absf(x - b.cx) <= 28 and absf(z - b.cz) <= 28:
		return 0.15
	return 0.0

func base_height(x: float, z: float) -> float:
	for s in sites:
		if absf(x - s.x) < s.hx and absf(z - s.z) < s.hz:
			return s.surface
	var b = block_at(x, z)
	if b != null and b.raised and absf(x - b.cx) <= 28 and absf(z - b.cz) <= 28:
		return 0.15
	return 0.0

func site_at(x: float, z: float, pad := 0.0):
	for s in sites:
		if s.open and absf(x - s.x) < s.hx + pad and absf(z - s.z) < s.hz + pad:
			return s
	return null

func site_by_id(id: String):
	for s in sites:
		if s.id == id:
			return s
	return null

func block_at(x: float, z: float):
	var bi := int(floor((x + HALF) / P))
	var bj := int(floor((z + HALF) / P))
	if bi >= 0 and bi < N and bj >= 0 and bj < N:
		return blocks[bj * N + bi]
	return null

## nearest street description ("King Fahd Rd, between X & Y") for waypoints and reports
func describe(x: float, z: float) -> String:
	var best_d := 1e9
	var best_name := ""
	var horiz := true
	for k in N + 1:
		var dh := absf(z - R[k])
		if dh < best_d:
			best_d = dh; best_name = H_NAMES[k]; horiz = true
		var dv := absf(x - R[k])
		if dv < best_d:
			best_d = dv; best_name = V_NAMES[k]; horiz = false
	if best_d > RW:
		var b = block_at(x, z)
		return b.name if b != null else "Outskirts"
	var coord := x if horiz else z
	var names: Array = V_NAMES if horiz else H_NAMES
	var i := clampi(int(floor((coord + HALF) / P)), 0, N - 1)
	return "%s, between %s & %s" % [best_name, names[i], names[i + 1]]

func set_night(night: float, dread: float) -> void:
	for nm in night_mats:
		if nm[0] is ShaderMaterial:
			nm[0].set_shader_parameter("night", night * nm[1])
		else:
			nm[0].emission_energy_multiplier = night * nm[1]
	bulb_mat.emission_energy_multiplier = 6.0 if night > 0.3 else 0.0
	bulb_mat.albedo_color = Color("#fff1c9") if night > 0.3 else Color("#9a9a92")
	lamp_pool_mat.albedo_color.a = (0.2 if night > 0.3 else 0.0) * (1.0 - dread * 0.8)
	for l in Brands.lights:
		l[0].light_energy = l[1] if night > 0.3 else 0.0
		l[0].visible = night > 0.3

## Signal timing, shared by the lamps and the traffic that obeys them. t is the traffic's own running time
## in seconds (it keeps going on the title screen). Each junction runs north-south green, amber, a short
## all-red, then the same for east-west; junctions are offset so the whole grid doesn't switch at once.
func signal_state(j: int, along_z: bool, t: float) -> int:
	var ph := fmod(t + j * 5.0, SIG_CYCLE)
	if not along_z:
		ph = fmod(ph + SIG_CYCLE * 0.5, SIG_CYCLE)
	return SIG_GREEN_ST if ph < SIG_GREEN else (SIG_AMBER_ST if ph < SIG_GREEN + SIG_AMBER else SIG_RED_ST)

## the signal index of grid junction (i, k), or -1 when it has no lights
func signal_at(i: int, k: int) -> int:
	return signal_idx.get(Vector2i(i, k), -1)

func update_lights(t: float) -> void:
	for tl in tlights:
		var st := signal_state(tl.j, tl.z, t)
		if st == tl.st:
			continue
		tl.st = st
		var lit: int = [2, 1, 0][st]   # lamp rows top to bottom: red, amber, green
		for i in 3:
			var lm: StandardMaterial3D = tl.L[i][0]
			var on := i == lit
			lm.albedo_color = tl.L[i][1] if on else Color("#222222")
			lm.emission_energy_multiplier = 3.0 if on else 0.0

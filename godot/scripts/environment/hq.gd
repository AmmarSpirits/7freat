class_name HQ
extends Node3D
## Al Rimal Municipality headquarters ("الأمانة") — the game's starting point.
## A modern two-storey government office (sand-stone cladding, glass curtain wall, vertical sun fins,
## an entrance portal with the الأمانة sign and a canopy) with a COMPLETE interior you can walk:
##   Ground floor: double-height lobby with reception, waiting lounge, information screens, glass lift,
##                 grand staircase, security office, restrooms, the open-plan service office and the
##                 manager's glass office.
##   First floor : gallery over the atrium, the engineer's office (your desk + computer, Al Rimal map,
##                 plans, equipment), meeting room, staff lounge with kitchenette, planning department
##                 and the director's office.
## Outside: plaza with palms, flags and the monument sign, bollards, a car park with the maintenance
## truck and other municipal vehicles, and a guarded vehicle gate with a boom barrier.
## All geometry is batched per material; walls, furniture, stairs and the lift have real collision.

const F0 := 0.17            # ground floor finished level
const FH := 4.4             # storey height
const F1 := F0 + FH         # first floor
const F2 := F1 + FH         # roof
const HX := 18.0            # half width (X)
const HZ := 11.0            # half depth (Z); the front faces +Z (south, King Abdullah Rd side)

var W                        # World
var ox := 0.0                # building centre (world)
var oz := 0.0
var cx := 0.0                # block centre (world)
var cz := 0.0
var M := {}
var BX: MeshBatch            # exterior
var BI: MeshBatch            # interior
var BG: MeshBatch            # glass (no shadows)
var doors: Array = []
var elevator: Elevator
var npcs: Array = []
var lights: Array = []
var lights_on := true
var spawn := Vector3.ZERO     # player start (engineer's office)
var spawn_yaw := PI
var truck_spot := Vector3.ZERO
var truck_yaw := 0.0
var computer := Vector3.ZERO  # engineer's workstation (interactable)
var barrier: Node3D
var barrier_t := 0.0
var gate := Vector3.ZERO
var tex := {}
var windows: Array = []    # [axis, c, out_sign, a0, a1, y0, y1] for blinds

# ------------------------------------------------------------------ helpers (local → world)
func wp(x: float, y: float, z: float) -> Vector3:
	return Vector3(ox + x, y, oz + z)

func coll(x0: float, z0: float, x1: float, z1: float, y0: float, y1: float) -> void:
	W.add_box(ox + minf(x0, x1), oz + minf(z0, z1), ox + maxf(x0, x1), oz + maxf(z0, z1), y1, y0)

func bx(B: MeshBatch, mat: Material, x: float, y: float, z: float, sx: float, sy: float, sz: float, col := Color.WHITE, tile := Vector2.ZERO) -> void:
	B.box(mat, wp(x, y, z), Vector3(sx, sy, sz), col, 0.0, tile)

func floor_q(mat: Material, x0: float, z0: float, x1: float, z1: float, y: float, col := Color.WHITE, tile := 1.2) -> void:
	BI.quad_y(mat, ox + x0, oz + z0, ox + x1, oz + z1, y, col, tile)

func _piece(B: MeshBatch, mat: Material, col: Color, axis: String, c: float, a0: float, a1: float, y0: float, y1: float, t: float, collide: bool, tile: Vector2) -> void:
	if a1 - a0 < 0.002 or y1 - y0 < 0.002:
		return
	if axis == "x":
		bx(B, mat, (a0 + a1) / 2, (y0 + y1) / 2, c, a1 - a0, y1 - y0, t, col, tile)
		if collide:
			coll(a0, c - t / 2, a1, c + t / 2, y0, y1)
	else:
		bx(B, mat, c, (y0 + y1) / 2, (a0 + a1) / 2, t, y1 - y0, a1 - a0, col, tile)
		if collide:
			coll(c - t / 2, a0, c + t / 2, a1, y0, y1)

## Wall along `axis` at coordinate c from a0 to a1, height y0..y1, thickness t.
## holes: [h0, h1, v0, v1, kind] with kind "win" (glazed), "door"/"open" (walkable gap).
func wall(B: MeshBatch, mat: Material, col: Color, axis: String, c: float, a0: float, a1: float, y0: float, y1: float, t: float, holes := [], collide := true, glaze := true, tile := Vector2.ZERO) -> void:
	var hs := holes.duplicate()
	hs.sort_custom(func(p, q): return p[0] < q[0])
	var cur := a0
	for h in hs:
		var h0: float = h[0]
		var h1: float = h[1]
		var v0: float = h[2]
		var v1: float = h[3]
		var kind: String = h[4] if h.size() > 4 else "win"
		_piece(B, mat, col, axis, c, cur, h0, y0, y1, t, collide, tile)
		_piece(B, mat, col, axis, c, h0, h1, y0, v0, t, collide, tile)
		_piece(B, mat, col, axis, c, h0, h1, v1, y1, t, collide, tile)
		if kind == "win" and glaze:
			glazing(axis, c, h0, h1, v0, v1, 1.5)
		cur = h1
	_piece(B, mat, col, axis, c, cur, a1, y0, y1, t, collide, tile)

## Glass pane with an aluminium frame and mullions (collides).
func glazing(axis: String, c: float, a0: float, a1: float, y0: float, y1: float, pitch := 1.5, frame := Color("#3a3f44"), collide := true) -> void:
	var w := a1 - a0
	var h := y1 - y0
	var mid := (a0 + a1) / 2
	if axis == "x":
		bx(BG, M.glass, mid, (y0 + y1) / 2, c, w, h, 0.02)
	else:
		bx(BG, M.glass, c, (y0 + y1) / 2, mid, 0.02, h, w)
	var n := maxi(1, int(round(w / pitch)))
	for i in n + 1:
		var a := a0 + w * i / n
		var fw := 0.07 if (i == 0 or i == n) else 0.05
		if axis == "x":
			bx(BX, M.metal, a, (y0 + y1) / 2, c, fw, h, 0.09, frame)
		else:
			bx(BX, M.metal, c, (y0 + y1) / 2, a, 0.09, h, fw, frame)
	for yy in [y0 + 0.035, y1 - 0.035]:
		if axis == "x":
			bx(BX, M.metal, mid, yy, c, w, 0.07, 0.09, frame)
		else:
			bx(BX, M.metal, c, yy, mid, 0.09, 0.07, w, frame)
	if collide:
		if axis == "x":
			coll(a0, c - 0.05, a1, c + 0.05, y0, y1)
		else:
			coll(c - 0.05, a0, c + 0.05, a1, y0, y1)

## Exterior wall: stone cladding outside, painted plaster inside, windows evenly spaced between the
## given partition coordinates (so no window ever hits an interior wall).
func ext_wall(axis: String, c: float, out_sign: float, a0: float, a1: float, y0: float, y1: float, parts: Array, sill: float, head: float, extra_holes := [], skip := [], fins := false) -> void:
	var holes := extra_holes.duplicate()
	var cuts := [a0] + parts + [a1]
	for i in cuts.size() - 1:
		var s0: float = cuts[i] + 0.7
		var s1: float = cuts[i + 1] - 0.7
		var span := s1 - s0
		if span < 1.2:
			continue
		var n := maxi(1, int(span / 3.2))
		var ww := minf(2.6, span / n - 0.7)
		for k in n:
			var m := s0 + span * (k + 0.5) / n
			var blocked := false
			for sk in skip:
				if m + ww / 2 > sk[0] and m - ww / 2 < sk[1]:
					blocked = true
			for eh in extra_holes:
				if m + ww / 2 > eh[0] - 0.4 and m - ww / 2 < eh[1] + 0.4:
					blocked = true
			if not blocked:
				holes.append([m - ww / 2, m + ww / 2, y0 + sill, y0 + head, "win"])
				windows.append([axis, c, out_sign, m - ww / 2, m + ww / 2, y0 + sill, y0 + head])
	var co := c + out_sign * 0.08
	var ci := c - out_sign * 0.1
	wall(BX, M.cladding, Color("#e8dcc4"), axis, co, a0, a1, y0, y1, 0.17, holes, true, true, Vector2(2.5, 2.5))
	var inner := []
	for h in holes:
		inner.append([h[0], h[1], h[2], h[3], "open"])
	wall(BI, M.plain, Color("#f1ede5"), axis, ci, a0 + 0.17, a1 - 0.17, y0, y1, 0.1, inner, false, false)
	# window reveals / sills
	for h in holes:
		if h.size() > 4 and h[4] == "win":
			var m: float = (h[0] + h[1]) / 2
			var w: float = h[1] - h[0]
			if axis == "x":
				bx(BX, M.stone_top, m, h[2] - 0.03, c + out_sign * 0.12, w + 0.12, 0.06, 0.3, Color("#d4c4a6"))
			else:
				bx(BX, M.stone_top, c + out_sign * 0.12, h[2] - 0.03, m, 0.3, 0.06, w + 0.12, Color("#d4c4a6"))
	if fins:
		var a := a0 + 0.75
		while a < a1 - 0.5:
			if axis == "x":
				bx(BX, M.cladding, a, (y0 + y1) / 2 + 0.2, c + out_sign * 0.45, 0.14, y1 - y0 - 0.2, 0.6, Color("#dccfb4"), Vector2(2.5, 2.5))
			else:
				bx(BX, M.cladding, c + out_sign * 0.45, (y0 + y1) / 2 + 0.2, a, 0.6, y1 - y0 - 0.2, 0.14, Color("#dccfb4"), Vector2(2.5, 2.5))
			a += 1.5

## interior partition (plaster both sides)
func part(axis: String, c: float, a0: float, a1: float, y0: float, y1: float, holes := [], col := Color("#f1ede5")) -> void:
	wall(BI, M.plain, col, axis, c, a0, a1, y0, y1, 0.14, holes, true, true)
	# skirting
	var hs := holes.duplicate()
	for s in [-1, 1]:
		wall(BI, M.plain, Color("#8c857a"), axis, c + s * 0.075, a0, a1, y0, y0 + 0.1, 0.012, _door_cuts(hs), false, false)

func _door_cuts(holes: Array) -> Array:
	var out := []
	for h in holes:
		if h[2] <= F0 + 0.05 or absf(h[2] - F1) < 0.05:
			out.append([h[0], h[1], h[2], h[2] + 0.2, "open"])
	return out

## glass office partition with a door gap
func glass_part(axis: String, c: float, a0: float, a1: float, y0: float, gap: Array) -> void:
	var h := 2.7
	if gap.is_empty():
		glazing(axis, c, a0, a1, y0, y0 + h, 1.2, Color("#2b2f33"))
	else:
		glazing(axis, c, a0, gap[0], y0, y0 + h, 1.2, Color("#2b2f33"))
		glazing(axis, c, gap[1], a1, y0, y0 + h, 1.2, Color("#2b2f33"))
		if axis == "x":
			bx(BI, M.metal, (gap[0] + gap[1]) / 2, y0 + 2.3 + 0.2, c, gap[1] - gap[0], 0.4, 0.09, Color("#2b2f33"))
		else:
			bx(BI, M.metal, c, y0 + 2.3 + 0.2, (gap[0] + gap[1]) / 2, 0.09, 0.4, gap[1] - gap[0], Color("#2b2f33"))
	# solid header up to the ceiling
	if axis == "x":
		bx(BI, M.plain, (a0 + a1) / 2, (y0 + h + y0 + FH - 0.3) / 2, c, a1 - a0, FH - 0.3 - h, 0.12, Color("#f1ede5"))
	else:
		bx(BI, M.plain, c, (y0 + h + y0 + FH - 0.3) / 2, (a0 + a1) / 2, 0.12, FH - 0.3 - h, a1 - a0, Color("#f1ede5"))

func door(kind: String, x: float, y: float, z: float, w: float, h: float, axis: String) -> Door:
	var d := Door.new()
	add_child(d)
	d.position = wp(x, y, z)
	d.setup(kind, w, h, axis, M)
	if kind == "slide":
		d.radius = 3.6
	doors.append(d)
	return d

func wsign(x: float, y: float, z: float, ry: float, ar: String, en: String, w := 1.3, bg := Color("#0f7a4a")) -> void:
	var g := Node3D.new()
	add_child(g)
	g.position = wp(x, y, z)
	g.rotation.y = ry
	var plate := U.mesh_node(Furniture.rbox(w, 0.36, 0.04, 0.015), U.mat(bg, 0.5), Vector3.ZERO, g)
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var a: Label3D = W._label(ar, Vector3(0, 0.055, 0.024), 0.0, 40, Color.WHITE, Color(0, 0, 0, 0), g)
	a.pixel_size = 0.0042
	var e: Label3D = W._label(en, Vector3(0, -0.105, 0.024), 0.0, 22, Color(1, 1, 1, 0.85), Color(0, 0, 0, 0), g)
	e.pixel_size = 0.0036
	for l in [a, e]:
		var tw: float = l.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x * l.pixel_size
		if tw > w * 0.9:
			l.pixel_size *= w * 0.9 / tw

## shrink a label so it fits a given width (metres)
func _fit(l: Label3D, w: float) -> void:
	if l.font == null:
		return
	var tw: float = l.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x * l.pixel_size
	if tw > w:
		l.pixel_size *= w / tw

func light(x: float, y: float, z: float, rng := 8.0, energy := 0.9) -> void:
	var l := OmniLight3D.new()
	add_child(l)
	l.position = wp(x, y, z)
	l.omni_range = rng
	l.light_energy = energy * 0.78   # SSIL (High preset) adds bounce; keep direct light for contrast
	l.light_color = Color("#fff3e0")
	l.shadow_enabled = false
	l.light_specular = 0.3
	lights.append(l)

func panels(x0: float, z0: float, x1: float, z1: float, y: float, step := 2.4) -> void:
	var x := x0 + step / 2
	while x < x1:
		var z := z0 + step / 2
		while z < z1:
			Furniture.ceiling_panel(BI, M, wp(x, y - 0.03, z))
			z += step
		x += step

# ------------------------------------------------------------------ materials & generated textures
func _materials() -> void:
	var vc := func(rough: float, metal := 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = rough
		m.metallic = metal
		return m
	M.plain = W.M.plain
	M.metal = W.M.metal
	M.wood = vc.call(0.5)
	M.chrome = vc.call(0.15, 0.9)
	M.fabric = vc.call(1.0)
	M.leaf = vc.call(0.7)
	M.ceramic = vc.call(0.12)
	M.stone_top = vc.call(0.3)
	M.cladding = W._tex_mat("stone", "stone_n", 0.85, true)
	# Every pane is a thin box, so back-face culling still shows one face from either side. Drawn double-sided
	# (as before) each pane blended twice over the full screen from inside the lobby; one face at the
	# compounded opacity (1 - (1 - 0.24)^2 = 0.42) looks the same for half the fill. (Panes must keep
	# receiving shadows: without them indoor glass catches sun through the roof and turns milky.)
	var g := StandardMaterial3D.new()
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.albedo_color = Color(0.62, 0.78, 0.84, 0.42)
	g.metallic = 0.4
	g.roughness = 0.04
	g.specular = 0.9
	g.emission = Color("#ffd9a0")      # far-away night glow, faded in by update()
	M.glass = g
	var gd := g.duplicate()
	gd.albedo_color = Color(0.7, 0.85, 0.9, 0.36)
	M.glass_door = gd
	# emission is compiled in from the start and only its energy changes: switching emission_enabled at
	# run time builds a new shader on the spot (an ~85 ms hitch when driving away from the HQ at night)
	g.emission_enabled = true
	g.emission_energy_multiplier = 0.0
	var mirror := StandardMaterial3D.new()
	mirror.albedo_color = Color("#d9e2e6")
	mirror.metallic = 1.0
	mirror.roughness = 0.03
	M.mirror = mirror
	M.light = U.emissive(Color("#fffaf0"), 1.6)
	M.frame = U.mat(Color("#2b2f33"), 0.4, 0.5)
	M.chrome_m = U.mat(Color("#cfd4d8"), 0.15, 0.9)
	M.door_wood = U.mat(Color("#8a6446"), 0.5)
	M.cab_floor = U.mat(Color("#3b3f44"), 0.5, 0.3)
	M.lift_door = U.mat(Color("#b9bec3"), 0.25, 0.85)
	M.tile = _tile_mat(Color("#dcd4c5"), Color("#c4bba9"), 0.22, 48)   # polished limestone, not paper white
	M.carpet = _noise_mat(Color("#5e6b78"), 1.0)
	M.wc_tile = _tile_mat(Color("#f4f4f2"), Color("#c9ccce"), 0.15, 24)
	M.asphalt = W.M.asphalt
	M.paving = W.M.sidewalk
	M.grass = W.M.grass
	M.mark = W.M.mark
	tex.screen = _screen_tex()
	tex.map = _map_tex()
	tex.plan = _plan_tex()
	tex.slide = _slide_tex()
	tex.info = _info_tex()
	for k in ["dunes", "skyline", "najdi", "pattern", "palms"]:
		M["art_" + k] = _paper_mat(_art_tex(k))
	M.blind = _blind_mat()
	M.cork = _noise_mat(Color("#b98d5e"), 0.95)
	M.marble_dk = _tile_mat(Color("#6b5a48"), Color("#5a4b3c"), 0.18, 48)
	M.screen = _emit_mat(tex.screen, 0.9)
	M.map = _paper_mat(tex.map)
	M.plan = _paper_mat(tex.plan)
	M.slide = _emit_mat(tex.slide, 1.0)
	M.info = _emit_mat(tex.info, 1.1)

func _emit_mat(t: Texture2D, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.emission_enabled = true
	m.emission_texture = t
	m.emission_energy_multiplier = e
	m.roughness = 0.2
	return m

func _paper_mat(t: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.roughness = 0.8
	return m

func _tile_mat(a: Color, grout: Color, rough: float, px: int) -> StandardMaterial3D:
	var img := Image.create(128, 128, true, Image.FORMAT_RGB8)
	var r := U.Seeded.new(5)
	for y in 128:
		for x in 128:
			var gx := x % 64 < 1 or x % 64 > 62
			var gy := y % 64 < 1 or y % 64 > 62
			var n := r.rr(-0.02, 0.02) + 0.03 * sin(x * 0.07 + y * 0.03)
			img.set_pixel(x, y, grout if (gx or gy) else Color(a.r + n, a.g + n, a.b + n))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic_specular = 0.6
	return m

func _noise_mat(c: Color, rough: float) -> StandardMaterial3D:
	var img := Image.create(64, 64, true, Image.FORMAT_RGB8)
	var r := U.Seeded.new(9)
	for y in 64:
		for x in 64:
			var n := r.rr(-0.05, 0.05)
			img.set_pixel(x, y, Color(c.r + n, c.g + n, c.b + n))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	return m

func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, maxi(w, 1), maxi(h, 1)), c)

func _screen_tex() -> Texture2D:
	var img := Image.create(256, 160, false, Image.FORMAT_RGB8)
	img.fill(Color("#e9eef2"))
	_rect(img, 0, 0, 256, 18, Color("#0f7a4a"))
	_rect(img, 6, 6, 40, 6, Color("#e8f5ee"))
	_rect(img, 0, 18, 46, 142, Color("#d7e0e6"))
	for i in 7:
		_rect(img, 6, 28 + i * 16, 32, 5, Color("#8aa0ae"))
	for i in 8:
		var y := 30 + i * 15
		_rect(img, 56, y, 120, 4, Color("#9aaab5"))
		_rect(img, 186, y, 30, 4, Color("#0f7a4a") if i % 3 else Color("#d23a2a"))
	_rect(img, 56, 26, 190, 1, Color("#b8c4cc"))
	return ImageTexture.create_from_image(img)

func _map_tex() -> Texture2D:
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	img.fill(Color("#e9dcc0"))
	var s := n / 400.0
	var to := func(v: float) -> int: return int((v + 200.0) * s)
	for b in W.blocks:
		var col := Color("#f3ead6")
		match b.type:
			"park": col = Color("#a9cf98")
			"depot", "hq": col = Color("#9fd1b4")
			"mosque": col = Color("#eadfc3")
			"commercial", "landmark", "shops": col = Color("#d9dde3")
			"construction", "lotA", "lotB": col = Color("#dcc39a")
		_rect(img, to.call(b.cx - 28), to.call(b.cz - 28), int(56 * s), int(56 * s), col)
	for k in W.R.size():
		var r: float = W.R[k]
		_rect(img, to.call(-W.HALF - 7), to.call(r - 7), int((W.HALF * 2 + 14) * s), int(14 * s), Color("#6d7176"))
		_rect(img, to.call(r - 7), to.call(-W.HALF - 7), int(14 * s), int((W.HALF * 2 + 14) * s), Color("#6d7176"))
	for k in W.R.size():
		var r: float = W.R[k]
		_rect(img, to.call(-W.HALF), to.call(r), int(W.HALF * 2 * s), 1, Color("#f2c230"))
		_rect(img, to.call(r), to.call(-W.HALF), 1, int(W.HALF * 2 * s), Color("#f2c230"))
	for st in W.sites:
		_rect(img, to.call(st.x) - 3, to.call(st.z) - 3, 7, 7, Color("#d23a2a"))
	_rect(img, to.call(ox) - 5, to.call(oz) - 5, 11, 11, Color("#0f7a4a"))
	# frame + title band
	_rect(img, 0, 0, n, 6, Color("#0f7a4a"))
	_rect(img, 0, n - 6, n, 6, Color("#0f7a4a"))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _plan_tex() -> Texture2D:
	var img := Image.create(256, 180, true, Image.FORMAT_RGB8)
	img.fill(Color("#1f4f8f"))
	for i in range(0, 256, 16):
		_rect(img, i, 0, 1, 180, Color("#2d63a8"))
	for i in range(0, 180, 16):
		_rect(img, 0, i, 256, 1, Color("#2d63a8"))
	var wcol := Color("#e9f1fb")
	# road cross-section: layers, a pipe and a manhole
	_rect(img, 20, 40, 216, 3, wcol)
	_rect(img, 20, 58, 216, 1, wcol)
	_rect(img, 20, 76, 216, 1, wcol)
	for a in 40:
		var t := a / 40.0 * TAU
		img.set_pixel(int(128 + cos(t) * 18), int(112 + sin(t) * 18), wcol)
	_rect(img, 60, 43, 3, 100, wcol)
	_rect(img, 60, 143, 30, 3, wcol)
	_rect(img, 20, 150, 216, 1, Color("#f2c230"))
	for k in 6:
		_rect(img, 24 + k * 36, 146, 1, 9, Color("#f2c230"))
	_rect(img, 170, 20, 66, 14, wcol)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _slide_tex() -> Texture2D:
	var img := Image.create(320, 180, false, Image.FORMAT_RGB8)
	img.fill(Color("#f7f6f2"))
	_rect(img, 0, 0, 320, 30, Color("#0f7a4a"))
	_rect(img, 200, 10, 108, 10, Color("#e8f5ee"))
	var hs := [60, 85, 70, 110, 95, 125]
	for i in hs.size():
		_rect(img, 30 + i * 30, 160 - hs[i], 20, hs[i], Color("#0f7a4a") if i % 2 == 0 else Color("#2fbf7a"))
	_rect(img, 25, 160, 190, 2, Color("#555555"))
	for i in 4:
		_rect(img, 232, 50 + i * 22, 70, 8, Color("#9aaab5"))
		_rect(img, 222, 50 + i * 22, 6, 8, [Color("#0f7a4a"), Color("#f2b01e"), Color("#d23a2a"), Color("#1a6fb0")][i])
	return ImageTexture.create_from_image(img)

func _info_tex() -> Texture2D:
	var img := Image.create(256, 144, false, Image.FORMAT_RGB8)
	img.fill(Color("#0b3d2a"))
	_rect(img, 0, 0, 256, 6, Color("#2fbf7a"))
	_rect(img, 0, 138, 256, 6, Color("#2fbf7a"))
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------------ build
func build(world, bcx: float, bcz: float) -> void:
	W = world
	cx = bcx
	cz = bcz
	ox = cx - 4
	oz = cz - 13
	_materials()
	BX = MeshBatch.new()
	BI = MeshBatch.new()
	BG = MeshBatch.new()
	_site()
	_shell()
	_ground_floor()
	_first_floor()
	_stairs()
	_lift()
	_roof()
	_decor()
	_interior_light()
	_people()
	BX.build(self, true, "HQExterior")
	BI.build(self, true, "HQInterior")
	BG.build(self, false, "HQGlass")

func _shell() -> void:
	# ground floor slab (sits on the raised block) and its collider
	coll(-HX, -HZ, HX, HZ, 0.0, F0)
	# plinth / base course: stops just under the finished ground-floor level (it used to rise 0.43 m
	# above it, swallowing the floor finishes, chair legs and sofa bases on the whole ground floor)
	bx(BX, M.cladding, 0, (F0 - 0.004) / 2, 0, HX * 2 + 0.4, F0 - 0.004, HZ * 2 + 0.4, Color("#bfae8e"), Vector2(2.5, 2.5))
	# --- exterior walls, ground floor
	var gx_parts := [-12.0, -6.0, 6.0]     # partitions meeting the front/back walls (west wing rooms, lobby, east office)
	ext_wall("x", HZ, 1, -HX, -6.0, F0, F1, [-11.0], 0.9, 3.4)
	ext_wall("x", HZ, 1, 6.0, HX, F0, F1, [], 0.9, 3.4)
	ext_wall("x", -HZ, -1, -HX, HX, F0, F1, [-12.0, -6.0, 6.0, 13.0], 1.6, 3.4, [], [[-6.0, 6.0]])
	ext_wall("z", -HX, -1, -HZ, HZ, F0, F1, [-2.0, 1.0], 1.0, 3.4)
	ext_wall("z", HX, 1, -HZ, HZ, F0, F1, [-5.0], 0.9, 3.4)
	# --- first floor: ribbon windows behind vertical sun fins
	ext_wall("x", HZ, 1, -HX, -6.0, F1, F2, [-11.0], 0.8, 3.5, [], [], true)
	ext_wall("x", HZ, 1, 6.0, HX, F1, F2, [], 0.8, 3.5, [], [], true)
	ext_wall("x", -HZ, -1, -HX, HX, F1, F2, [-6.0, 6.0, 13.0], 0.8, 3.5, [], [[1.6, 5.0]], true)
	ext_wall("z", -HX, -1, -HZ, HZ, F1, F2, [-2.0, 1.0], 0.8, 3.5, [], [], true)
	ext_wall("z", HX, 1, -HZ, HZ, F1, F2, [-5.0], 0.8, 3.5, [], [], true)
	# --- lobby curtain wall (double height) with the automatic entrance
	var cw_y0 := F0
	var cw_y1 := F2
	glazing("x", HZ, -6.0, -1.7, cw_y0, cw_y1, 1.45)
	glazing("x", HZ, 1.7, 6.0, cw_y0, cw_y1, 1.45)
	glazing("x", HZ, -1.7, 1.7, F0 + 3.0, cw_y1, 1.7)
	bx(BX, M.metal, 0, F0 + 2.95, HZ, 3.5, 0.14, 0.16, Color("#2b2f33"))
	for s in [-1, 1]:
		bx(BX, M.metal, s * 1.7, F0 + 1.5, HZ, 0.1, 3.0, 0.16, Color("#2b2f33"))
	# floor band between storeys on the facade
	bx(BX, M.cladding, -12.0, F1 - 0.1, HZ + 0.1, 12.3, 0.45, 0.22, Color("#d6c7aa"), Vector2(2.5, 2.5))
	bx(BX, M.cladding, 12.0, F1 - 0.1, HZ + 0.1, 12.3, 0.45, 0.22, Color("#d6c7aa"), Vector2(2.5, 2.5))
	door("slide", 0, F0, HZ, 3.3, 2.85, "x")
	# --- entrance portal with الأمانة, canopy
	for s in [-1, 1]:
		bx(BX, M.cladding, s * 6.75, (F2 + 2.4) / 2, HZ + 0.8, 1.2, F2 + 2.4, 1.6, Color("#efe5d2"), Vector2(2.5, 2.5))
		coll(s * 6.75 - 0.6, HZ, s * 6.75 + 0.6, HZ + 1.6, 0, F2 + 2.4)
	bx(BX, M.cladding, 0, F2 + 1.65, HZ + 0.8, 14.7, 1.5, 1.6, Color("#efe5d2"), Vector2(2.5, 2.5))
	bx(BX, M.plain, 0, F2 + 0.95, HZ + 1.62, 14.7, 0.12, 0.05, Color("#0f7a4a"))
	var big: Label3D = W._label("الأمانة", wp(0, F2 + 1.7, HZ + 1.63), 0.0, 220, Color("#0f7a4a"), Color(0, 0, 0, 0), self, W.font_kufi)
	big.pixel_size = 0.0055
	_fit(big, 13.0)
	W.sign_labels.append(big)
	var sub: Label3D = W._label("أمانة منطقة الرمال · AL RIMAL REGION MUNICIPALITY", wp(0, F2 + 1.08, HZ + 1.63), 0.0, 64, Color("#3a3f44"), Color(0, 0, 0, 0), self)
	sub.pixel_size = 0.0055
	_fit(sub, 13.5)
	# canopy
	bx(BX, M.plain, 0, 4.0, HZ + 2.2, 10.5, 0.24, 4.4, Color("#f4f2ec"))
	bx(BX, M.light, 0, 3.87, HZ + 2.2, 8.0, 0.02, 0.4)
	for s in [-1, 1]:
		BX.add_mesh(Furniture.cyl(0.12, 0.12, 3.9, 12), M.metal, Transform3D(Basis.IDENTITY, wp(s * 4.6, 1.95, HZ + 4.0)), Color("#d9dde0"))
		W.add_cyl(ox + s * 4.6, oz + HZ + 4.0, 0.15, 4)
	# entrance mat + ramp edge
	bx(BX, M.fabric, 0, F0 + 0.004, HZ + 1.4, 3.6, 0.01, 2.2, Color("#2a2d30"))

func _ground_floor() -> void:
	var y := F0
	# floors
	floor_q(M.tile, -6, -HZ, 6, HZ, y + 0.003, Color.WHITE, 1.2)              # lobby (polished tiles)
	floor_q(M.tile, -HX, -2, -6, 1, y + 0.003, Color("#e9e3d6"), 1.2)          # west hallway
	floor_q(M.carpet, -HX, 1, -6, HZ, y + 0.003, Color("#d0d6dc"), 2.0)        # security office
	floor_q(M.wc_tile, -HX, -HZ, -6, -2, y + 0.003, Color.WHITE, 0.6)          # restrooms
	floor_q(M.carpet, 6, -HZ, HX, HZ, y + 0.003, Color("#dfe5ea"), 2.0)        # open office
	# partitions
	part("z", -6.0, -HZ, HZ, y, F1, [[-1.6, 0.6, y, y + 2.7, "open"]])
	part("x", 1.0, -HX, -6.0, y, F1, [[-9.4, -8.3, y, y + 2.2, "door"]])
	part("x", -2.0, -HX, -6.0, y, F1, [[-15.6, -14.5, y, y + 2.2, "door"], [-9.6, -8.5, y, y + 2.2, "door"]])
	part("z", -12.0, -HZ, -2.0, y, F1)
	# lobby | open office: glazed screen with a wide opening
	glass_part("z", 6.0, -HZ, HZ, y, [2.2, 4.8])
	# manager's glass office in the open office
	glass_part("z", 13.0, -HZ, -5.0, y, [-7.6, -6.5])
	glass_part("x", -5.0, 13.0, HX, y, [])
	door("swing", -8.85, y, 1.0, 1.1, 2.2, "x")
	door("swing", -15.05, y, -2.0, 1.1, 2.2, "x")
	door("swing", -9.05, y, -2.0, 1.1, 2.2, "x")
	door("swing", 13.0, y, -7.05, 1.1, 2.3, "z")
	# ceiling lights + lamps
	panels(-6, -HZ, 6, 1, F1 - 0.3, 2.4)
	panels(6, -HZ, HX, HZ, F1 - 0.3, 2.4)
	panels(-HX, 1, -6, HZ, F1 - 0.3, 3.0)
	panels(-HX, -HZ, -6, -2, F1 - 0.3, 3.0)
	for p in [[0, 7], [0, -6], [12, 4], [12, -6], [-12, 6], [-12, -6]]:
		light(p[0], F1 - 0.6, p[1], 9.0, 0.8)
	_lobby()
	_security_office()
	_restrooms()
	_open_office()

func _lobby() -> void:
	var y := F0
	# reception desk: curved counter facing the entrance, with the municipality logo panel
	var rc := wp(0, y, 3.2)
	for i in 9:
		var a := lerpf(-1.0, 1.0, i / 8.0)
		var px := sin(a) * 3.0
		var pz := cos(a) * 3.0 - 3.0
		var ry := a
		BI.add_mesh(Furniture.rbox(0.72, 1.08, 0.5, 0.03), M.wood, Transform3D(Basis(Vector3.UP, ry), rc + Vector3(px, 0.54, pz)), Color("#f1ede4"))
		BI.add_mesh(Furniture.rbox(0.78, 0.05, 0.66, 0.02), M.stone_top, Transform3D(Basis(Vector3.UP, ry), rc + Vector3(px, 1.1, pz - 0.05)), Color("#2f3a35"))
		BI.add_mesh(Furniture.rbox(0.7, 0.07, 0.52, 0.02), M.wood, Transform3D(Basis(Vector3.UP, ry), rc + Vector3(px * 0.92, 0.76, pz * 0.92 - 0.35)), Color("#d9d2c3"))
	BI.box(M.plain, rc + Vector3(0, 0.6, 0.27), Vector3(1.6, 0.5, 0.02), Color("#0f7a4a"))
	var lg: Label3D = W._label("أمانة منطقة الرمال", rc + Vector3(0, 0.66, 0.29), 0.0, 48, Color.WHITE, Color(0, 0, 0, 0), self)
	lg.pixel_size = 0.0045
	_fit(lg, 1.5)
	var lg2: Label3D = W._label("RECEPTION · الاستقبال", rc + Vector3(0, 0.5, 0.29), 0.0, 30, Color(1, 1, 1, 0.85), Color(0, 0, 0, 0), self)
	lg2.pixel_size = 0.0045
	_fit(lg2, 1.5)
	coll(-2.9, 1.4, 2.9, 3.6, y, y + 1.1)
	Furniture.monitor(BI, M, wp(-0.7, y, 2.4), PI, Vector3(0, 0.78, 0))
	Furniture.monitor(BI, M, wp(0.8, y, 2.4), PI, Vector3(0, 0.78, 0))
	Furniture.office_chair(BI, M, wp(-0.5, y, 1.6), 0.0, Color("#1f5f4a"))
	Furniture.papers(BI, M, wp(1.4, y + 0.78, 2.6), 0.2, Vector3.ZERO)
	Furniture.plant(BI, M, wp(-3.4, y, 4.6), 1.2)
	Furniture.plant(BI, M, wp(3.4, y, 4.6), 1.2)
	# waiting lounge (east side of the lobby)
	Furniture.sofa(BI, M, wp(4.7, y, 7.3), -PI / 2, 2.6, Color("#2f6b55"))
	Furniture.sofa(BI, M, wp(2.6, y, 9.6), PI, 2.2, Color("#2f6b55"))
	Furniture.coffee_table(BI, M, wp(3.1, y, 7.4), PI / 2, 1.2, 0.7)
	coll(4.2, 6.0, 5.2, 8.6, y, y + 0.8)
	coll(1.5, 9.15, 3.7, 10.1, y, y + 0.8)
	coll(2.75, 6.8, 3.45, 8.0, y, y + 0.45)
	Furniture.palm_pot(BI, M, wp(5.3, y, 10.2))
	Furniture.palm_pot(BI, M, wp(-5.2, y, 10.2))
	Furniture.water_cooler(BI, M, wp(5.6, y, 4.2), -PI / 2)
	coll(5.4, 4.0, 5.8, 4.4, y, y + 1.4)
	# information screens on the back wall of the atrium + queue display
	var sx := wp(-2.2, y + 3.0, -HZ + 0.3)
	Furniture.screen_tv(BI, M, sx, 0.0, 2.6, 1.45, M.info)
	var t1: Label3D = W._label("مرحباً بكم في أمانة منطقة الرمال", sx + Vector3(0, 0.38, 0.05), 0.0, 64, Color.WHITE, Color(0, 0, 0, 0), self)
	t1.pixel_size = 0.0034
	_fit(t1, 2.4)
	var t2: Label3D = W._label("بلّغ عن الحفر والتسربات عبر تطبيق بلدي أو 940", sx + Vector3(0, 0.05, 0.05), 0.0, 44, Color("#bdf5d6"), Color(0, 0, 0, 0), self)
	t2.pixel_size = 0.0034
	_fit(t2, 2.4)
	var t3: Label3D = W._label("Welcome · Report road damage on Balady or call 940", sx + Vector3(0, -0.3, 0.05), 0.0, 40, Color(1, 1, 1, 0.8), Color(0, 0, 0, 0), self)
	t3.pixel_size = 0.0034
	_fit(t3, 2.4)
	var qx := wp(5.9 - 0.06, y + 2.5, 1.2)
	Furniture.screen_tv(BI, M, qx, -PI / 2, 1.3, 0.75, M.info)
	var q1: Label3D = W._label("رقم الانتظار  A-217", qx + Vector3(-0.05, 0.12, 0), -PI / 2, 56, Color.WHITE, Color(0, 0, 0, 0), self)
	q1.pixel_size = 0.0034
	_fit(q1, 1.2)
	var q2: Label3D = W._label("الكاونتر 3", qx + Vector3(-0.05, -0.15, 0), -PI / 2, 44, Color("#bdf5d6"), Color(0, 0, 0, 0), self)
	q2.pixel_size = 0.0034
	_fit(q2, 1.2)
	# direction signs
	wsign(-6.0 + 0.1, y + 2.85, 2.6, PI / 2, "→ الأمن · دورات المياه", "Security · Restrooms", 1.5)
	wsign(6.0 - 0.1, y + 2.85, 6.2, -PI / 2, "خدمة المراجعين ←", "Customer service office", 1.5)
	wsign(-5.1, y + 2.7, 9.3, 0.0, "الدور الأول ↑", "First floor · Engineers", 1.2)
	wsign(3.3, y + 2.9, -8.1, 0.0, "المصعد", "Lift", 0.9)
	Furniture.plant(BI, M, wp(-5.3, y, -10.2), 1.0)
	Furniture.plant(BI, M, wp(0.8, y, -10.2), 1.0)
	Furniture.bench(BI, M, wp(-3.6, y, -9.9), 0.0, 2.0)
	coll(-4.6, -10.2, -2.6, -9.6, y, y + 0.5)
	# atrium: big pendant lights + light from the skylight
	for p in [[-2.0, 6.5], [2.0, 6.5], [0.0, 3.0]]:
		BI.add_mesh(Furniture.cyl(0.006, 0.006, 3.5, 4), M.metal, Transform3D(Basis.IDENTITY, wp(p[0], F2 - 1.9, p[1])), Color("#222222"))
		BI.add_mesh(Furniture.cyl(0.55, 0.65, 0.12, 24), M.light, Transform3D(Basis.IDENTITY, wp(p[0], F2 - 3.7, p[1])), Color.WHITE)
		BI.add_mesh(Furniture.cyl(0.66, 0.66, 0.05, 24), M.metal, Transform3D(Basis.IDENTITY, wp(p[0], F2 - 3.63, p[1])), Color("#2b2f33"))
	light(0, F2 - 4.2, 6.0, 11.0, 1.1)

func _security_office() -> void:
	var y := F0
	Furniture.desk(BI, M, wp(-12.0, y, 7.0), PI, 2.2, 0.85, Color("#d9d5cc"))
	coll(-13.1, 6.55, -10.9, 7.45, y, y + 0.78)
	Furniture.monitor(BI, M, wp(-11.2, y, 7.0), PI, Vector3(0, 0.76, 0.1))
	Furniture.office_chair(BI, M, wp(-12.0, y, 6.1), 0.0)
	# CCTV wall
	for i in 3:
		for j in 2:
			Furniture.screen_tv(BI, M, wp(-15.0 + i * 1.15, y + 1.7 + j * 0.7, HZ - 0.18), PI, 1.05, 0.6, M.screen)
	Furniture.filing_cabinet(BI, M, wp(-17.5, y, 3.0), PI / 2, 4, Color("#9aa1a8"))
	Furniture.filing_cabinet(BI, M, wp(-17.5, y, 3.55), PI / 2, 4, Color("#9aa1a8"))
	coll(-17.85, 2.7, -17.2, 3.85, y, y + 1.4)
	Furniture.water_cooler(BI, M, wp(-7.0, y, 9.8), PI)
	BI.box(M.plain, wp(-17.86, y + 1.6, 7.5), Vector3(0.03, 0.8, 1.6), Color("#e6eaee"))     # key cabinet
	for k in 12:
		BI.box(M.chrome, wp(-17.83, y + 1.3 + (k / 6) * 0.3, 6.9 + (k % 6) * 0.22), Vector3(0.03, 0.06, 0.03), Color("#d4b25a"))
	wsign(-8.85, y + 2.55, 1.08, PI, "مكتب الأمن", "Security office", 1.1, Color("#1f3b5a"))

func _restrooms() -> void:
	var y := F0
	for side in [[-HX, -12.0, "دورات مياه الرجال", "Men"], [-12.0, -6.0, "دورات مياه النساء", "Women"]]:
		var x0: float = side[0]
		var x1: float = side[1]
		var mid := (x0 + x1) / 2
		for i in 3:
			Furniture.stall(BI, M, wp(x0 + 1.0 + i * 1.25, y, -HZ + 0.9), 0.0, 1.15, 1.6)
		coll(x0 + 0.3, -HZ, x0 + 4.4, -HZ + 1.7, y, y + 1.9)
		Furniture.sink_counter(BI, M, wp(x1 - 0.42, y, -5.0), -PI / 2, 2)
		coll(x1 - 0.72, -5.85, x1 - 0.1, -4.15, y, y + 0.9)
		wsign(mid if side[3] == "Men" else -9.05, y + 2.55, -2.0 + 0.09, 0.0, side[2], side[3], 1.2, Color("#3a3f44"))
		light(mid, F1 - 0.6, -6.5, 6.0, 0.6)

func _open_office() -> void:
	var y := F0
	# three rows of workstations
	var rows := [-8.5, -2.6, 3.2]
	var seats := []
	for r in rows.size():
		for c in 3:
			if r == 0 and c == 2:
				continue       # manager's office corner
			var x := 7.9 + c * 1.75 if r == 0 else 7.9 + c * 3.2
			var z: float = rows[r]
			if r > 0:
				Furniture.desk(BI, M, wp(x, y, z), 0.0, 1.6, 0.8)
				Furniture.office_chair(BI, M, wp(x, y, z + 0.72), PI)
				coll(x - 0.8, z - 0.4, x + 0.8, z + 0.4, y, y + 0.78)
				seats.append(wp(x, y, z + 0.72))
				# low divider screen
				bx(BI, M.fabric, x, y + 0.95, z - 0.43, 1.6, 0.4, 0.04, Color("#6f8a7a"))
	# customer service counter near the lobby opening
	for i in 4:
		Furniture.guest_chair(BI, M, wp(7.4 + i * 0.6, y, 8.9), PI)
	BI.add_mesh(Furniture.rbox(4.2, 1.05, 0.7, 0.03), M.wood, Transform3D(Basis.IDENTITY, wp(10.2, y + 0.53, 7.4)), Color("#f1ede4"))
	BI.add_mesh(Furniture.rbox(4.3, 0.05, 0.85, 0.02), M.stone_top, Transform3D(Basis.IDENTITY, wp(10.2, y + 1.07, 7.4)), Color("#2f3a35"))
	coll(8.1, 7.05, 12.3, 7.75, y, y + 1.1)
	Furniture.monitor(BI, M, wp(9.0, y + 0.31, 7.2), PI, Vector3.ZERO, 0.5)
	Furniture.monitor(BI, M, wp(11.4, y + 0.31, 7.2), PI, Vector3.ZERO, 0.5)
	wsign(10.2, y + 2.6, 7.4, 0.0, "خدمة المراجعين", "Customer service", 1.6)
	# filing wall + printer
	for i in 5:
		Furniture.filing_cabinet(BI, M, wp(HX - 0.5, y, 0.6 + i * 0.5), -PI / 2, 4)
	coll(HX - 0.85, 0.3, HX - 0.15, 3.1, y, y + 1.4)
	Furniture.bookshelf(BI, M, wp(HX - 0.35, y, -1.6), -PI / 2, 1.8, 2.0)
	coll(HX - 0.55, -2.5, HX - 0.1, -0.7, y, y + 2.0)
	Furniture.printer(BI, M, wp(7.0, y, -0.4), PI / 2)
	coll(6.7, -0.7, 7.3, -0.1, y, y + 0.9)
	Furniture.plant(BI, M, wp(HX - 0.6, y, HZ - 0.7), 1.1)
	Furniture.plant(BI, M, wp(6.6, y, -HZ + 0.6), 1.0)
	Furniture.trash_bin(BI, M, wp(9.3, y, -2.0))
	# manager's office
	Furniture.desk(BI, M, wp(15.6, y, -8.6), 0.0, 1.9, 0.9, Color("#6d4c35"), true, 2)
	coll(14.65, -9.05, 16.55, -8.15, y, y + 0.78)
	Furniture.office_chair(BI, M, wp(15.6, y, -9.4), 0.0, Color("#3b2a20"))
	Furniture.guest_chair(BI, M, wp(15.0, y, -7.5), PI)
	Furniture.guest_chair(BI, M, wp(16.2, y, -7.5), PI)
	Furniture.bookshelf(BI, M, wp(HX - 0.35, y, -8.0), -PI / 2, 2.0, 2.0)
	Furniture.poster(BI, M, M.map, wp(15.5, y + 1.8, -HZ + 0.2), 0.0, 1.6, 1.6)
	wsign(13.0 - 0.09, y + 2.55, -7.05, -PI / 2, "مدير إدارة الخدمات", "Services manager", 1.3, Color("#3a3f44"))
	wsign(6.0 + 0.09, y + 3.1, 3.5, PI / 2, "إدارة خدمات المدينة", "City services department", 1.7)
	office_seats = seats

var office_seats := []

func _first_floor() -> void:
	var y := F1
	# slabs: wings, gallery (behind the atrium void), minus the lift shaft
	for r in [[-HX, -HZ, -6.0, HZ], [6.0, -HZ, HX, HZ]]:
		_slab(r[0], r[1], r[2], r[3], y)
	for q in W.rect_minus([-6.0, -HZ, 6.0, 1.0], [[1.9, -HZ, 4.7, -8.2]]):
		_slab(q[0], q[1], q[2], q[3], y)
	# floors
	floor_q(M.tile, -6, -HZ, 6, 1, y + 0.003, Color.WHITE, 1.2)
	floor_q(M.tile, -HX, -2, -6, 1, y + 0.003, Color("#e9e3d6"), 1.2)
	floor_q(M.carpet, -HX, 1, -11, HZ, y + 0.003, Color("#c8d2dc"), 2.0)      # engineer's office
	floor_q(M.tile, -11, 1, -6, HZ, y + 0.003, Color("#efe6d6"), 1.2)         # staff lounge
	floor_q(M.carpet, -HX, -HZ, -6, -2, y + 0.003, Color("#b7c3cf"), 2.0)     # meeting room
	floor_q(M.carpet, 6, -HZ, HX, HZ, y + 0.003, Color("#d6dde4"), 2.0)       # planning
	# partitions
	part("z", -6.0, -HZ, 1.0, y, F2, [[-1.6, 0.6, y, y + 2.7, "open"]])
	part("z", -6.0, 1.0, HZ, y, F2)
	part("x", 1.0, -HX, -6.0, y, F2, [[-13.6, -12.5, y, y + 2.2, "door"], [-8.9, -7.8, y, y + 2.2, "door"]])
	part("z", -11.0, 1.0, HZ, y, F2)
	glass_part("x", -2.0, -HX, -6.0, y, [-10.2, -9.1])
	glass_part("z", 6.0, -HZ, 1.0, y, [-1.6, 0.6])
	glazing("z", 6.0, 1.0, HZ, y, y + 2.7, 1.2, Color("#2b2f33"))
	bx(BI, M.plain, 6.0, (y + 2.7 + F2 - 0.3) / 2, 6.0, 0.12, F2 - 0.3 - y - 2.7, 10.0, Color("#f1ede5"))
	glass_part("z", 13.0, -HZ, -5.0, y, [-7.6, -6.5])
	glass_part("x", -5.0, 13.0, HX, y, [])
	door("swing", -13.05, y, 1.0, 1.1, 2.2, "x")
	door("swing", -8.35, y, 1.0, 1.1, 2.2, "x")
	door("swing", -9.65, y, -2.0, 1.1, 2.3, "x")
	door("swing", 13.0, y, -7.05, 1.1, 2.3, "z")
	# gallery balustrade over the atrium (glass with a steel handrail)
	_balustrade("x", 1.0, -4.25, 6.0, y)
	panels(-6, -HZ, 6, 1, F2 - 0.3, 2.4)
	panels(-HX, 1, -11, HZ, F2 - 0.3, 2.4)
	panels(-11, 1, -6, HZ, F2 - 0.3, 2.5)
	panels(-HX, -HZ, -6, -2, F2 - 0.3, 2.4)
	panels(6, -HZ, HX, HZ, F2 - 0.3, 2.4)
	for p in [[0, -5], [-14.5, 6], [-8.5, 6], [-12, -6.5], [12, 4], [12, -5]]:
		light(p[0], F2 - 0.6, p[1], 9.0, 0.85)
	_engineer_office()
	_lounge()
	_meeting_room()
	_planning()
	_gallery()

func _slab(x0: float, z0: float, x1: float, z1: float, y: float) -> void:
	bx(BI, M.plain, (x0 + x1) / 2, y - 0.16, (z0 + z1) / 2, x1 - x0, 0.32, z1 - z0, Color("#f4f2ec"))
	coll(x0, z0, x1, z1, y - 0.32, y)

func _balustrade(axis: String, c: float, a0: float, a1: float, y: float) -> void:
	glazing(axis, c, a0, a1, y, y + 1.05, 1.2, Color("#9aa1a8"), true)
	if axis == "x":
		bx(BI, M.chrome, (a0 + a1) / 2, y + 1.08, c, a1 - a0, 0.06, 0.08, Color("#cfd4d8"))
	else:
		bx(BI, M.chrome, c, y + 1.08, (a0 + a1) / 2, 0.08, 0.06, a1 - a0, Color("#cfd4d8"))

func _engineer_office() -> void:
	var y := F1
	# your workstation, facing the room with the window behind
	var dp := wp(-14.5, y, 7.4)
	Furniture.desk(BI, M, dp, 0.0, 1.9, 0.9, Color("#6d4c35"), true, 2)
	Furniture.monitor(BI, M, dp, 0.0, Vector3(-0.55, 0.76, -0.24), 0.5)
	coll(-15.45, 6.95, -13.55, 7.85, y, y + 0.78)
	Furniture.office_chair(BI, M, wp(-14.5, y, 8.25), PI, Color("#1f5f4a"))
	computer = wp(-14.5, y, 8.3)
	spawn = wp(-14.0, y + 0.05, 9.4)
	spawn_yaw = PI
	# name plate
	BI.add_mesh(Furniture.rbox(0.32, 0.08, 0.04, 0.01), M.wood, Transform3D(Basis(Vector3.RIGHT, -0.4), dp + Vector3(0.6, 0.8, -0.3)), Color("#2b2b2b"))
	var np: Label3D = W._label("م. الوحدة 07", dp + Vector3(0.6, 0.81, -0.277), PI, 30, Color("#d4b25a"), Color(0, 0, 0, 0), self)
	np.pixel_size = 0.0028
	_fit(np, 0.3)
	np.rotation.x = 0.4
	# guest chairs, plans, map, equipment storage
	Furniture.guest_chair(BI, M, wp(-15.0, y, 6.2), 0.0)
	Furniture.guest_chair(BI, M, wp(-14.0, y, 6.2), 0.0)
	Furniture.poster(BI, M, M.map, wp(-HX + 0.2, y + 1.75, 5.5), PI / 2, 2.2, 2.2)
	var cap: Label3D = W._label("خريطة الرمال · مواقع البلاغات", wp(-HX + 0.21, y + 3.0, 5.5), PI / 2, 40, Color("#14201b"), Color(0, 0, 0, 0), self)
	cap.pixel_size = 0.004
	_fit(cap, 2.1)
	Furniture.poster(BI, M, M.plan, wp(-14.65, y + 1.7, 1.0 + 0.09), 0.0, 1.5, 1.05, Color("#e8e4dc"))   # between the door and the second plan
	Furniture.poster(BI, M, M.plan, wp(-16.4, y + 1.7, 1.0 + 0.09), 0.0, 1.3, 0.9, Color("#e8e4dc"))
	Furniture.drafting_table(BI, M, wp(-12.2, y, 4.0), -PI / 2, M.plan)
	coll(-12.7, 3.3, -11.7, 4.7, y, y + 1.0)
	Furniture.hard_hat_rack(BI, M, wp(-11.2, y, 8.0), -PI / 2)
	Furniture.filing_cabinet(BI, M, wp(-17.5, y, 9.6), PI / 2, 3)
	Furniture.filing_cabinet(BI, M, wp(-17.5, y, 2.0), PI / 2, 4)
	coll(-17.85, 9.3, -17.2, 9.9, y, y + 1.1)
	coll(-17.85, 1.7, -17.2, 2.3, y, y + 1.4)
	Furniture.bookshelf(BI, M, wp(-11.35, y, 5.8), -PI / 2, 1.4, 2.0)
	coll(-11.55, 5.1, -11.1, 6.5, y, y + 2.0)
	# rolled plans + survey gear in the corner
	for i in 4:
		BI.add_mesh(Furniture.cyl(0.04, 0.04, 0.9, 10), M.plain, Transform3D(Basis(Vector3.FORWARD, 0.15 * i - 0.2), wp(-17.4 + i * 0.07, y + 0.45, 4.2)), Color("#e9e4d4"))
	BI.add_mesh(Furniture.cyl(0.015, 0.015, 1.5, 6), M.metal, Transform3D(Basis(Vector3.FORWARD, 0.2), wp(-17.4, y + 0.75, 3.6)), Color("#f2c230"))
	Furniture.plant(BI, M, wp(-11.5, y, 10.3), 1.0)
	wsign(-13.05, y + 2.55, 1.08, PI, "مكتب المهندس", "Engineer's office · Unit 07", 1.3)

func _lounge() -> void:
	var y := F1
	Furniture.kitchenette(BI, M, wp(-8.6, y, 10.55), PI, 2.6)
	coll(-10.3, 10.2, -6.9, 10.95, y, y + 2.2)
	Furniture.round_table(BI, M, wp(-8.4, y, 6.0), 0.55)
	for a in 4:
		var ang := a * PI / 2 + PI / 4
		Furniture.guest_chair(BI, M, wp(-8.4 + sin(ang) * 0.85, y, 6.0 + cos(ang) * 0.85), ang + PI, Color("#c88b3a"))
	coll(-8.9, 5.5, -7.9, 6.5, y, y + 0.75)
	Furniture.sofa(BI, M, wp(-10.45, y, 3.6), PI / 2, 2.2, Color("#8a5a3c"))
	coll(-10.9, 2.5, -10.0, 4.7, y, y + 0.8)
	Furniture.water_cooler(BI, M, wp(-6.5, y, 2.0), -PI / 2)
	Furniture.plant(BI, M, wp(-6.6, y, 4.2), 1.0)
	wsign(-8.35, y + 2.55, 1.08, PI, "استراحة الموظفين", "Staff lounge", 1.3, Color("#8a5a3c"))

func _meeting_room() -> void:
	var y := F1
	Furniture.meeting_table(BI, M, wp(-12.0, y, -6.5), 0.0, 5.0, 1.6)
	coll(-14.5, -7.3, -9.5, -5.7, y, y + 0.8)
	for i in 5:
		for s in [-1, 1]:
			Furniture.office_chair(BI, M, wp(-14.0 + i * 1.0, y, -6.5 + s * 1.15), 0.0 if s < 0 else PI, Color("#3b4652"))
	# presentation screen + plans on the wall
	var sp := wp(-HX + 0.2, y + 1.9, -6.5)
	Furniture.screen_tv(BI, M, sp, PI / 2, 2.6, 1.46, M.slide)
	var st: Label3D = W._label("مشاريع صيانة الطرق ٢٠٢٦", sp + Vector3(0.06, 0.57, 0.6), PI / 2, 40, Color.WHITE, Color(0, 0, 0, 0), self)
	st.pixel_size = 0.0034
	_fit(st, 2.4)
	Furniture.poster(BI, M, M.plan, wp(-9.0, y + 1.7, -HZ + 0.2), 0.0, 1.6, 1.1, Color("#e8e4dc"))
	Furniture.poster(BI, M, M.map, wp(-13.5, y + 1.75, -HZ + 0.2), 0.0, 1.6, 1.6)
	Furniture.plant(BI, M, wp(-6.6, y, -10.4), 1.0)
	wsign(-9.65, y + 2.55, -2.0 + 0.09, 0.0, "قاعة الاجتماعات", "Meeting room", 1.3)

func _planning() -> void:
	var y := F1
	for c in 3:
		for r in 2:
			var x := 8.2 + c * 3.1
			var z := 2.4 + r * 4.4
			Furniture.desk(BI, M, wp(x, y, z), 0.0, 1.6, 0.8)
			Furniture.office_chair(BI, M, wp(x, y, z + 0.72), PI)
			coll(x - 0.8, z - 0.4, x + 0.8, z + 0.4, y, y + 0.78)
	Furniture.drafting_table(BI, M, wp(9.0, y, -2.8), 0.0, M.plan)
	Furniture.drafting_table(BI, M, wp(11.6, y, -2.8), 0.0, M.plan)
	coll(8.2, -3.3, 12.4, -2.3, y, y + 1.0)
	Furniture.poster(BI, M, M.map, wp(HX - 0.2, y + 1.85, 3.0), -PI / 2, 2.6, 2.6)
	Furniture.poster(BI, M, M.plan, wp(HX - 0.2, y + 1.7, 7.4), -PI / 2, 1.6, 1.1, Color("#e8e4dc"))
	for i in 6:
		Furniture.bookshelf(BI, M, wp(6.55, y, -9.8 + i * 1.62), PI / 2, 1.6, 2.0)
	coll(6.1, -10.6, 6.75, -0.3, y, y + 2.0)
	Furniture.printer(BI, M, wp(12.2, y, -1.2), 0.0)
	coll(11.9, -1.5, 12.5, -0.9, y, y + 0.9)
	Furniture.plant(BI, M, wp(HX - 0.6, y, HZ - 0.6), 1.2)
	# director's office
	Furniture.desk(BI, M, wp(15.6, y, -8.4), 0.0, 2.0, 0.95, Color("#5e4130"), true, 2)
	coll(14.6, -8.9, 16.6, -7.9, y, y + 0.78)
	Furniture.office_chair(BI, M, wp(15.6, y, -9.3), 0.0, Color("#3b2a20"))
	Furniture.sofa(BI, M, wp(HX - 0.6, y, -6.0), -PI / 2, 1.8, Color("#5a4636"))
	Furniture.coffee_table(BI, M, wp(16.3, y, -6.0), PI / 2, 0.9, 0.55)
	wsign(13.0 - 0.09, y + 2.55, -7.05, -PI / 2, "مكتب المدير العام", "Director", 1.2, Color("#3a3f44"))
	wsign(6.0 + 0.09, y + 2.9, -0.5, PI / 2, "إدارة التخطيط والمشاريع", "Planning & projects", 1.7)

func _gallery() -> void:
	var y := F1
	Furniture.sofa(BI, M, wp(-1.6, y, -3.2), 0.0, 2.4, Color("#2f6b55"))
	Furniture.coffee_table(BI, M, wp(-1.6, y, -2.1), 0.0, 1.1, 0.55)
	coll(-2.8, -3.65, -0.4, -2.75, y, y + 0.8)
	Furniture.plant(BI, M, wp(-5.4, y, -10.3), 1.0)
	Furniture.water_cooler(BI, M, wp(0.5, y, -10.6), 0.0)
	wsign(-6.0 + 0.09, y + 2.85, -0.5, PI / 2, "← مكتب المهندس · قاعة الاجتماعات · الاستراحة", "Engineer's office · Meeting room · Lounge", 2.0)
	wsign(3.3, y + 2.9, -8.1, 0.0, "المصعد", "Lift", 0.9)
	# glass display of a city model
	BI.add_mesh(Furniture.rbox(1.6, 0.9, 1.0, 0.02), M.wood, Transform3D(Basis.IDENTITY, wp(-3.0, y + 0.45, -7.5)), Color("#f1ede4"))
	for i in 12:
		var hh := 0.05 + float((i * 7) % 5) * 0.06
		BI.box(M.plain, wp(-3.6 + (i % 4) * 0.4, y + 0.9 + hh / 2, -7.8 + (i / 4) * 0.3), Vector3(0.22, hh, 0.18), Color("#e8dcc4") if i % 3 else Color("#9fc4d4"))
	coll(-3.8, -8.0, -2.2, -7.0, y, y + 1.0)

func _stairs() -> void:
	# grand staircase along the west side of the atrium: ground floor (south) → gallery (north)
	var x0 := -5.92
	var x1 := -4.3
	var zb := 8.7
	var zt := 1.0
	var n := 24
	var run := (zb - zt) / n
	var rise := FH / n
	for i in n:
		var ztop := zb - (i + 1) * run
		var yt := F0 + (i + 1) * rise
		bx(BI, M.stone_top, (x0 + x1) / 2, yt - 0.025, ztop + run / 2, x1 - x0, 0.05, run + 0.02, Color("#ece6da"))
		bx(BI, M.plain, (x0 + x1) / 2, yt - rise / 2 - 0.025, ztop + run, x1 - x0, rise, 0.02, Color("#d8d1c4"))
	# stringer / solid side under the flight (shows as a clean sloped volume from the lobby)
	var steps := []
	for i in n:
		steps.append(i)
	for i in n:
		var zc := zb - (i + 0.5) * run
		var h := F0 + (i + 1) * rise - 0.05
		bx(BI, M.plain, (x0 + x1) / 2, h / 2, zc, x1 - x0 - 0.04, h, run, Color("#f1ede5"))
	# walkable ramp collider (convex prism) following the nosings
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = PackedVector3Array([
		wp(x0, F0, zb + 0.25), wp(x1, F0, zb + 0.25), wp(x0, F1, zt), wp(x1, F1, zt),
		wp(x0, F0, zt), wp(x1, F0, zt)])
	cs.shape = sh
	W.body.add_child(cs)
	# glass balustrade on the open side (stepped colliders) + wall handrail
	var segs := 8
	for i in segs:
		var za := zb - (zb - zt) * i / segs
		var zc2 := zb - (zb - zt) * (i + 1) / segs
		var ya := F0 + FH * float(i) / segs
		bx(BG, M.glass, x1 + 0.03, ya + 0.6 + FH / segs / 2, (za + zc2) / 2, 0.02, 1.0, za - zc2)
		coll(x1, zc2, x1 + 0.08, za, ya, ya + FH / segs + 1.1)
	var hr_len := sqrt(pow(zb - zt, 2) + FH * FH)
	var ang := atan2(FH, zb - zt)
	for xx in [x1 + 0.03, x0 + 0.06]:
		BI.add_mesh(Furniture.cyl(0.025, 0.025, hr_len, 8), M.chrome, Transform3D(Basis(Vector3.RIGHT, PI / 2 - ang), wp(xx, (F0 + F1) / 2 + 1.0, (zb + zt) / 2)), Color("#cfd4d8"))

func _lift() -> void:
	# glass shaft at the back of the atrium, doors facing the lobby (+Z)
	var x0 := 2.0
	var x1 := 4.6
	var z0 := -HZ + 0.12
	var z1 := -8.3
	glazing("z", x0, z0, z1, F0, F2, 1.3, Color("#2b2f33"))
	glazing("z", x1, z0, z1, F0, F2, 1.3, Color("#2b2f33"))
	for fy in [F0, F1]:
		glazing("x", z1, x0, 2.6, fy, fy + 2.4, 1.0, Color("#2b2f33"))
		glazing("x", z1, 4.0, x1, fy, fy + 2.4, 1.0, Color("#2b2f33"))
		bx(BI, M.metal, 3.3, fy + 2.35, z1, 1.4, 0.1, 0.12, Color("#2b2f33"))
	glazing("x", z1, x0, x1, F0 + 2.4, F1, 1.3, Color("#2b2f33"))
	glazing("x", z1, x0, x1, F1 + 2.4, F2, 1.3, Color("#2b2f33"))
	coll(x0, z0, x1, z1, F2 - 0.2, F2)
	elevator = Elevator.new()
	add_child(elevator)
	elevator.position = wp(3.3, 0, (z0 + z1) / 2)
	elevator.setup([F0, F1] as Array[float], x1 - x0 - 0.1, z1 - z0 - 0.08, M)
	# call buttons
	for fy in [F0, F1]:
		bx(BI, M.chrome, 4.3, fy + 1.15, z1 + 0.07, 0.1, 0.22, 0.03, Color("#cfd4d8"))
		bx(BI, M.light, 4.3, fy + 1.15, z1 + 0.09, 0.04, 0.04, 0.01)

func _roof() -> void:
	# roof slab over everything (the atrium gets a skylight)
	for q in W.rect_minus([-HX, -HZ, HX, HZ], [[-5.0, 2.0, 5.0, 10.0]]):
		bx(BX, M.plain, (q[0] + q[2]) / 2, F2 + 0.15, (q[1] + q[3]) / 2, q[2] - q[0], 0.3, q[3] - q[1], Color("#d9d3c6"))
		coll(q[0], q[1], q[2], q[3], F2, F2 + 0.3)
	bx(BG, M.glass, 0, F2 + 0.2, 6.0, 10.0, 0.04, 8.0)
	for i in 6:
		bx(BX, M.metal, -5.0 + i * 2.0, F2 + 0.24, 6.0, 0.08, 0.1, 8.0, Color("#3a3f44"))
	coll(-5, 2, 5, 10, F2, F2 + 0.3)
	# parapet
	for e in [["x", HZ, -HX, HX], ["x", -HZ, -HX, HX], ["z", HX, -HZ, HZ], ["z", -HX, -HZ, HZ]]:
		if e[0] == "x":
			bx(BX, M.cladding, 0, F2 + 0.6, e[1], HX * 2 + 0.3, 1.2, 0.3, Color("#e8dcc4"), Vector2(2.5, 2.5))
			bx(BX, M.stone_top, 0, F2 + 1.23, e[1], HX * 2 + 0.4, 0.06, 0.4, Color("#cbbb9c"))
		else:
			bx(BX, M.cladding, e[1], F2 + 0.6, 0, 0.3, 1.2, HZ * 2 + 0.3, Color("#e8dcc4"), Vector2(2.5, 2.5))
			bx(BX, M.stone_top, e[1], F2 + 1.23, 0, 0.4, 0.06, HZ * 2 + 0.4, Color("#cbbb9c"))
	# plant room, AC units, antenna
	bx(BX, M.cladding, -10.0, F2 + 1.8, -6.0, 9.0, 3.0, 6.0, Color("#e2d6be"), Vector2(2.5, 2.5))
	for i in 4:
		bx(BX, M.metal, 3.0 + i * 2.6, F2 + 0.9, -7.5, 2.0, 1.2, 1.6, Color("#c9ced2"))
		BX.add_mesh(Furniture.cyl(0.55, 0.55, 0.06, 18), M.metal, Transform3D(Basis.IDENTITY, wp(3.0 + i * 2.6, F2 + 1.53, -7.5)), Color("#3a3f44"))
	BX.add_mesh(Furniture.cyl(0.05, 0.08, 6.0, 8), M.metal, Transform3D(Basis.IDENTITY, wp(-13.0, F2 + 6.0, -7.5)), Color("#cfd4d8"))

# ------------------------------------------------------------------ site: plaza, car park, gate
func _site() -> void:
	var y := 0.155
	var B := BX
	# plaza paving in front of the building and around it
	B.quad_y(M.paving, cx - 27.5, cz - 27.5, cx + 27.5, cz + 6.0, y, Color("#efe6d3"), 2.0)
	# car park (asphalt) with bays
	B.quad_y(M.asphalt, cx - 27.5, cz + 6.0, cx + 27.5, cz + 26.0, y + 0.002, Color.WHITE, 8.0)
	for row in [[cz + 6.4, cz + 11.9], [cz + 20.1, cz + 25.6]]:
		var x := cx - 24.0
		while x <= cx + 24.01:
			B.box(M.mark, Vector3(x, y + 0.008, (row[0] + row[1]) / 2), Vector3(0.12, 0.01, row[1] - row[0]), Color("#f4f4f2"))
			x += 2.8
	for k in 8:
		B.box(M.mark, Vector3(cx - 22.0 + k * 6.0, y + 0.008, cz + 16.0), Vector3(2.6, 0.01, 0.15), Color("#f4f4f2"))
	# raised planters along the plaza: hollow stone walls with a coping, soil set 8 cm below the coping,
	# low shrubs around the palm's root flare (was: a solid block with a grass sheet laid on top)
	for px in [-24.0, -16.0, 8.0, 16.0, 24.0]:
		var pc := Vector3(cx + px, y, cz + 3.5)
		for e in [[0.0, -0.92, 3.0, 0.16], [0.0, 0.92, 3.0, 0.16], [-1.42, 0.0, 0.16, 2.0], [1.42, 0.0, 0.16, 2.0]]:
			B.box(M.cladding, pc + Vector3(e[0], 0.24, e[1]), Vector3(e[2], 0.48, e[3]), Color("#d9cbb0"), 0.0, Vector2(2.5, 2.5))
		for e in [[0.0, -0.92, 3.12, 0.24], [0.0, 0.92, 3.12, 0.24], [-1.42, 0.0, 0.24, 2.08], [1.42, 0.0, 0.24, 2.08]]:
			B.box(M.stone_top, pc + Vector3(e[0], 0.5, e[1]), Vector3(e[2], 0.05, e[3]), Color("#e6dccb"))
		B.box(M.plain, pc + Vector3(0, 0.21, 0), Vector3(2.7, 0.42, 1.7), Color("#4e3a2b"))
		var rs := U.Seeded.new(int(px * 3 + 50))
		for i in 9:
			var sxp := rs.rr(-1.1, 1.1)
			var szp := rs.rr(-0.6, 0.6)
			if absf(sxp) < 0.45 and absf(szp) < 0.4:
				sxp += 0.6 * signf(sxp + 0.01)
			var sr := rs.rr(0.2, 0.32)
			Shrub.add(B, W.M, pc + Vector3(sxp, 0.42, szp), sr * 1.1, Color("#8fb86a") if i % 2 else Color("#9cc274"), 0.8, float(i))
		W.palm(B, cx + px, cz + 3.5, y + 0.42)
		W.add_box(cx + px - 1.5, cz + 2.5, cx + px + 1.5, cz + 4.5, y + 0.53)
	# lawns along the sides of the building: concrete edging kerb, lawn set flush inside, a soil strip
	# along the building wall, shrub rows and two palms in beds, kept clear of the side paths
	for gx in [[cx - 27.5, cx - 22.6], [cx + 14.6, cx + 27.5]]:
		var x0: float = gx[0] + 0.12
		var x1: float = gx[1] - 0.12
		var z0 := cz - 26.4
		var z1 := cz - 3.12
		B.quad_y(M.grass, x0, z0, x1, z1, y + 0.03, Color.WHITE, 2.0)
		for e in [[(x0 + x1) / 2, z0 - 0.06, x1 - x0 + 0.24, 0.12], [(x0 + x1) / 2, z1 + 0.06, x1 - x0 + 0.24, 0.12], [x0 - 0.06, (z0 + z1) / 2, 0.12, z1 - z0], [x1 + 0.06, (z0 + z1) / 2, 0.12, z1 - z0]]:
			B.box(W.M.concrete, Vector3(e[0], y + 0.05, e[1]), Vector3(e[2], 0.1, e[3]), Color("#d6d0c4"))
		var inner: float = x1 if gx[0] < cx else x0
		var sgn := -1.0 if gx[0] < cx else 1.0
		B.quad_y(M.plain, minf(inner, inner + sgn * 0.9), z0, maxf(inner, inner + sgn * 0.9), z1, y + 0.033, Color("#5a4130"), 2.0)
		var rs := U.Seeded.new(int(gx[0]))
		var zz := z0 + 0.6
		while zz < z1 - 0.5:
			var sr := rs.rr(0.28, 0.4)
			Shrub.add(B, W.M, Vector3(inner + sgn * 0.45, y + 0.03, zz), sr * 1.1, Color("#86b262") if int(zz) % 2 else Color("#96be6e"), 0.85, zz)
			zz += 0.85
		var mx: float = (x0 + x1) / 2 - sgn * 0.4
		for pz in [cz - 21.0, cz - 10.0]:
			W.palm(B, mx, pz, y + 0.03)
			W.add_cyl(mx, pz, 0.3, 4)
	# flag poles
	for i in 3:
		var fx := cx - 20.0 + i * 2.2
		B.add_mesh(Furniture.cyl(0.06, 0.09, 10.0, 8), M.metal, Transform3D(Basis.IDENTITY, Vector3(fx, y + 5.0, cz + 1.0)), Color("#d9dde0"))
		W.add_cyl(fx, cz + 1.0, 0.12, 10)
		var flag := MeshInstance3D.new()
		flag.mesh = U.box(1.8, 1.2, 0.02)
		flag.material_override = U.mat(Color("#0f7a4a") if i != 1 else Color("#127a4c"), 0.8)
		add_child(flag)
		flag.position = Vector3(fx + 0.95, y + 9.2, cz + 1.0)
		flags.append(flag)
		if i == 1:
			var em: Label3D = W._label("أمانة", Vector3(0.0, 0.0, 0.015), 0.0, 60, Color.WHITE, Color(0, 0, 0, 0), flag)
			em.pixel_size = 0.006
	# monument sign by the road
	var ms := Vector3(cx + 8.0, y, cz + 27.0)
	B.box(M.cladding, ms + Vector3(0, 0.9, 0), Vector3(7.0, 1.8, 0.8), Color("#efe5d2"), 0.0, Vector2(2.5, 2.5))
	B.box(M.plain, ms + Vector3(-3.0, 0.9, 0.42), Vector3(0.5, 1.5, 0.05), Color("#0f7a4a"))
	W.add_box(ms.x - 3.5, ms.z - 0.4, ms.x + 3.5, ms.z + 0.4, 1.8)
	var m1: Label3D = W._label("الأمانة", ms + Vector3(0.3, 1.15, 0.42), 0.0, 120, Color("#0f7a4a"), Color(0, 0, 0, 0), self, W.font_kufi)
	m1.pixel_size = 0.0055
	_fit(m1, 5.4)
	var m2: Label3D = W._label("أمانة منطقة الرمال · Al Rimal Region Municipality", ms + Vector3(0.3, 0.45, 0.42), 0.0, 48, Color("#3a3f44"), Color(0, 0, 0, 0), self)
	m2.pixel_size = 0.0052
	_fit(m2, 6.2)
	W.sign_labels.append(m1)
	# perimeter: low wall + railings (north/east), bollards along the street front, west vehicle gate
	var wall_c := Color("#e3d6bd")
	var lw := func(x0: float, z0: float, x1: float, z1: float) -> void:
		B.box(M.cladding, Vector3((x0 + x1) / 2, y + 0.45, (z0 + z1) / 2), Vector3(maxf(absf(x1 - x0), 0.3), 0.9, maxf(absf(z1 - z0), 0.3)), wall_c, 0.0, Vector2(2.5, 2.5))
		W.add_box(minf(x0, x1) - 0.15, minf(z0, z1) - 0.15, maxf(x0, x1) + 0.15, maxf(z0, z1) + 0.15, y + 1.6)
		for k in int(maxf(absf(x1 - x0), absf(z1 - z0)) / 2.0) + 1:
			var t := float(k) / maxf(1.0, float(int(maxf(absf(x1 - x0), absf(z1 - z0)) / 2.0)))
			B.box(M.metal, Vector3(lerpf(x0, x1, t), y + 1.25, lerpf(z0, z1, t)), Vector3(0.06, 0.7, 0.06), Color("#2b2f33"))
		B.box(M.metal, Vector3((x0 + x1) / 2, y + 1.58, (z0 + z1) / 2), Vector3(maxf(absf(x1 - x0), 0.06), 0.05, maxf(absf(z1 - z0), 0.06)), Color("#2b2f33"))
	lw.call(cx - 27.6, cz - 27.6, cx + 27.6, cz - 27.6)
	lw.call(cx + 27.6, cz - 27.6, cx + 27.6, cz + 27.6)
	lw.call(cx - 27.6, cz - 27.6, cx - 27.6, cz + 11.2)
	lw.call(cx - 27.6, cz + 20.8, cx - 27.6, cz + 27.6)
	# street front (south): bollards with gaps for pedestrians
	var bxp := cx - 26.0
	while bxp < cx + 27.0:
		if absf(bxp - (cx + 8.0)) > 4.2:
			Furniture.bollard(B, M, Vector3(bxp, y, cz + 27.4))
			W.add_cyl(bxp, cz + 27.4, 0.14, 1.0)
		bxp += 1.6
	# west vehicle gate with a boom barrier and a guard booth (faces the depot across Al-Takhassusi St)
	gate = Vector3(cx - 27.6, y, cz + 16.0)
	var booth := Vector3(cx - 25.5, y, cz + 22.6)
	B.box(M.cladding, booth + Vector3(0, 1.3, 0), Vector3(2.2, 2.6, 2.2), Color("#efe5d2"), 0.0, Vector2(2.5, 2.5))
	B.box(M.plain, booth + Vector3(0, 2.7, 0), Vector3(2.6, 0.2, 2.6), Color("#0f7a4a"))
	BG.box(M.glass, booth + Vector3(0, 1.6, -1.11), Vector3(1.6, 1.0, 0.02), Color.WHITE)
	W.add_box(booth.x - 1.1, booth.z - 1.1, booth.x + 1.1, booth.z + 1.1, 2.8)
	var post := Vector3(cx - 26.6, y, cz + 20.3)
	B.box(M.plain, post + Vector3(0, 0.55, 0), Vector3(0.4, 1.1, 0.4), Color("#f2c230"))
	W.add_box(post.x - 0.2, post.z - 0.2, post.x + 0.2, post.z + 0.2, 1.2)
	barrier = Node3D.new()
	add_child(barrier)
	barrier.position = post + Vector3(0, 1.0, 0)
	var arm := U.mesh_node(U.box(0.1, 0.1, 7.6), U.mat(Color("#f4f4f2"), 0.5), Vector3(0, 0, -3.8), barrier)
	for k in 5:
		U.mesh_node(U.box(0.105, 0.105, 0.7), U.mat(Color("#d23a2a"), 0.5), Vector3(0, 0, -0.8 - k * 1.5), barrier)
	arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	W.sign_board(Vector3(cx - 27.9, 3.2, cz + 22.6), -PI / 2, 4.2, 1.0, "الأمانة · بوابة المركبات", "MUNICIPALITY HQ · VEHICLE GATE", Color("#0f7a4a"), Color.WHITE, true, self, true)
	# the maintenance truck's bay and other municipal vehicles
	truck_spot = Vector3(cx - 8.6, y, cz + 9.2)
	truck_yaw = 0.0
	var bay: Label3D = W._label("وحدة 07", Vector3(truck_spot.x, y + 0.02, cz + 11.2), 0.0, 90, Color("#f2c230"), Color(0, 0, 0, 0), self)
	bay.rotation = Vector3(-PI / 2, 0, 0)
	bay.pixel_size = 0.006
	_pickup(Vector3(cx - 11.4, y, cz + 9.2), 0.0, true)
	_pickup(Vector3(cx - 3.0, y, cz + 9.2), 0.0, true)
	_pickup(Vector3(cx - 14.4, y, cz + 22.9), PI, true)
	var cols := [Color("#f4f4f4"), Color("#1b1b1b"), Color("#c9b28a"), Color("#6b6f73"), Color("#8c1c1c"), Color("#2a4a6b")]
	var k := 0
	for px in [-22.8, -20.0, 0.2, 8.6, 14.2, 19.8]:
		_car(Vector3(cx + px, y, cz + 9.2), 0.0, cols[k % cols.size()])
		k += 1
	for px in [-17.2, -8.8, 11.4, 17.0, 22.6]:
		_car(Vector3(cx + px, y, cz + 22.9), PI, cols[k % cols.size()])
		k += 1
	# pedestrian path from the car park to the entrance
	B.quad_y(M.paving, cx + 2.3, cz + 6.0, cx + 5.7, cz + 26.0, y + 0.004, Color("#d9cdb6"), 1.5)
	for k2 in 7:
		B.box(M.mark, Vector3(cx + 4.0, y + 0.01, cz + 12.6 + k2 * 1.0), Vector3(3.2, 0.01, 0.45), Color("#f4f4f2"))

var flags := []

## staff car: one of the city car models, merged into the HQ batch
func _car(p: Vector3, ry: float, col: Color) -> void:
	var kind: String = ["sedan", "suv", "hatch", "suv", "pickup", "sedan"][int(absf(p.x * 7.0 + p.z)) % 6]
	CarModel.add_parked(BX, MeshBatch.new(), kind, col, Transform3D(Basis(Vector3.UP, ry), p))
	W.add_box(p.x - 1.0, p.z - 2.4, p.x + 1.0, p.z + 2.4, p.y + 1.6)

## parked municipal service pickup: the same model as the player's truck, with its door livery
func _pickup(p: Vector3, ry: float, municipal: bool) -> void:
	var holder := Node3D.new()
	holder.position = p
	holder.rotation.y = ry
	add_child(holder)
	var parts: Dictionary = TruckModel.new().build(holder)
	var body: Node3D = parts.body
	for s in [-1, 1]:
		for spec in [[0.95, 1.0, "أمانة منطقة الرمال", 160, W.font_kufi], [0.95, 0.88, "AL RIMAL REGION MUNICIPALITY", 60, W.font_ar]]:
			var l := Label3D.new()
			l.font = spec[4]
			l.text = spec[2]
			l.font_size = spec[3]
			l.pixel_size = 0.001
			l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
			l.position = Vector3(s * (TruckModel.W + 0.012), spec[1], spec[0])
			l.rotation.y = s * PI / 2
			body.add_child(l)
	W.add_box(p.x - 1.1, p.z - 3.2, p.x + 1.1, p.z + 3.2, p.y + 2.0)

# ------------------------------------------------------------------ people
func _people() -> void:
	var y0 := F0
	var y1 := F1
	var npc := func(v: String, role: String, p: Vector3, yaw: float, nm: String, lines: Array) -> OfficeNPC:
		var n := OfficeNPC.new()
		add_child(n)
		n.setup(v, role, p, yaw, nm, lines)
		npcs.append(n)
		return n
	npc.call("receptionist", "reception", wp(0.0, y0, 1.9), 0.0, "Receptionist", [
		"Good morning, Engineer! Your first assignment is waiting on your office computer upstairs.",
		"The lift is behind me, or take the stairs on the left.",
		"Citizens have been calling 940 all night about King Abdullah Road."])
	npc.call("security", "guard", wp(4.3, y0, 9.4), -PI / 2 - 0.3, "Security officer", [
		"Morning. Badge looks good — go ahead.",
		"Your truck is parked out front, bay 07. Keys are in it.",
		"Stay out of the old excavation lots after Maghrib. Trust me."])
	npc.call("clerk_glasses", "desk", office_seats[0], PI, "Customer service clerk", [
		"Three more complaints about potholes this morning. Busy day.",
		"Remember to submit your work order from the tablet when you finish."])
	npc.call("officer_woman", "desk", office_seats[2], PI, "Service coordinator", [
		"I log every citizen report before it goes to dispatch.",
		"The depot sells gravel, asphalt and pipe. Restock before you leave."])
	npc.call("clerk_shemagh", "desk", office_seats[4], PI, "Records officer", [
		"Old maps say there were wells under the city. Nobody knows where all of them are."])
	var mgr: OfficeNPC = npc.call("manager", "phone", wp(15.4, y0, -7.0), PI, "Services manager", [
		"Engineer! Good. King Abdullah Road can't wait — get your truck and go.",
		"Grade S on every job and I'll put you up for promotion."])
	mgr.set_path([wp(14.5, y0, -6.4), wp(16.8, y0, -6.4), wp(16.8, y0, -9.8), wp(14.5, y0, -9.8)], [2.0, 3.0, 2.0, 3.0], 0.55)
	npc.call("citizen_elder", "desk", wp(4.6, y0 + 0.02, 7.3), -PI / 2, "Visitor", [
		"I am waiting to complain about the hole on my street. Third time this month!"])
	var vis: OfficeNPC = npc.call("citizen_young", "walk", wp(-1.0, y0, 8.5), PI, "Visitor", [
		"Is this where I report a water leak?"])
	vis.set_path([wp(-1.0, y0, 9.0), wp(-0.8, y0, 4.3), wp(3.5, y0, 4.6), wp(8.0, y0, 9.8), wp(3.0, y0, 10.4)], [1.0, 5.0, 1.0, 6.0, 2.0], 1.15)
	var cw: OfficeNPC = npc.call("citizen_woman", "talk", wp(9.0, y0, 8.3), PI, "Visitor", ["The street lights on our road have been off for a week."])
	var cl: OfficeNPC = npc.call("officer_woman", "talk", wp(9.0, y0, 6.75), 0.0, "Service coordinator", ["We'll send a technician today, insha'Allah."])
	cw.partner = cl
	cl.partner = cw
	# first floor
	var stair: OfficeNPC = npc.call("clerk_glasses", "walk", wp(-3.0, y0, 9.6), PI, "Archive clerk", ["Stairs are good exercise. The lift is for the director."])
	stair.set_path([wp(-3.2, y0, 9.8), wp(-5.1, y0, 9.4), wp(-5.1, y0, 8.75), wp(-5.1, y1, 0.95), wp(-5.1, y1, -0.6), wp(-1.0, y1, -6.0), wp(4.0, y1, -1.2),
		wp(-5.1, y1, -0.6), wp(-5.1, y1, 0.95), wp(-5.1, y0, 8.75), wp(-5.1, y0, 9.4)], [3.0, 0.0, 0.0, 0.0, 0.0, 4.0, 3.0, 0.0, 0.0, 0.0, 0.0], 1.1)
	npc.call("clerk_shemagh", "desk", wp(8.2, y1, 3.12), PI, "Planning engineer", ["We're redesigning the drainage on Olaya Street. Don't dig there without asking us."])
	npc.call("receptionist", "desk", wp(14.4, y1, 7.52), PI, "GIS analyst", ["Every report you close updates the city map. Good data, good decisions."])
	npc.call("officer_woman", "desk", wp(11.3, y1, 7.52), PI, "Projects officer", ["The Al-Ward Tower site has been abandoned for years. Strange noises at night, they say."])
	var t1: OfficeNPC = npc.call("manager", "talk", wp(-15.0, y1, -4.1), PI / 2, "Director", ["Welcome to the team, Engineer. Al Rimal is counting on you."])
	var t2: OfficeNPC = npc.call("worker", "talk", wp(-13.6, y1, -4.1), -PI / 2, "Site supervisor", ["Shoring first, then digging. Always."])
	t1.partner = t2
	t2.partner = t1
	var l1: OfficeNPC = npc.call("security", "talk", wp(-8.9, y1, 8.3), PI / 2 + 0.4, "Security officer", ["Tea? It's fresh."])
	var l2: OfficeNPC = npc.call("citizen_casual", "talk", wp(-7.7, y1, 8.6), -PI / 2 - 0.3, "IT technician", ["If your tablet freezes, turn it off and on again."])
	l1.partner = l2
	l2.partner = l1
	var walker: OfficeNPC = npc.call("clerk_shemagh", "walk", wp(-1.0, y1, -1.5), 0.0, "Planning engineer", ["Have you seen the new drainage plans?"])
	walker.set_path([wp(-1.0, y1, -1.0), wp(-5.4, y1, -0.5), wp(-9.6, y1, -0.5), wp(-9.6, y1, -0.5), wp(-5.4, y1, -0.5), wp(3.0, y1, -0.8), wp(7.6, y1, -0.5), wp(9.5, y1, 0.0), wp(7.6, y1, -0.5)],
		[2.0, 0.0, 5.0, 0.0, 0.0, 0.0, 0.0, 6.0, 0.0], 1.2)
	# outdoors: gate guard + crew by the trucks
	npc.call("security", "guard", Vector3(cx - 25.5, 0.155, cz + 20.7), PI / 2, "Gate guard", ["Drive safe, Engineer. The barrier opens when you come close."])
	var c1: OfficeNPC = npc.call("worker", "talk", Vector3(cx - 13.0, 0.155, cz + 12.8), PI / 2, "Field crew", ["We loaded cones and barriers in your truck this morning."])
	var c2: OfficeNPC = npc.call("citizen_casual", "talk", Vector3(cx - 11.7, 0.155, cz + 13.4), -PI / 2 - 0.4, "Driver", ["Watch the gate barrier — it's slow."])
	c1.partner = c2
	c2.partner = c1

# ------------------------------------------------------------------ runtime
func inside(p: Vector3) -> bool:
	return absf(p.x - ox) < HX and absf(p.z - oz) < HZ and p.y < F2

func floor_of(p: Vector3) -> int:
	return 1 if p.y > F1 - 0.5 else 0

var _glow := -1.0
func update(dt: float, player_pos: Vector3, truck_pos: Vector3, minute: float) -> void:
	var near := Vector2(player_pos.x - ox, player_pos.z - oz).length() < 90.0
	# beyond 90 m the interior lights are switched off (cost); at night the windows then glow with a warm
	# office light instead, so the HQ doesn't stand black among lit buildings or pop on when you approach
	var glow: float = 0.0 if near or Game.sky == null else clampf(Game.sky.night, 0.0, 1.0)
	if absf(glow - _glow) > 0.02 or (glow == 0.0) != (_glow == 0.0):
		_glow = glow
		var gm: StandardMaterial3D = M.glass
		gm.emission_energy_multiplier = 0.9 * glow
	if near != lights_on:
		lights_on = near
		for l in lights:
			l.visible = near
		# far away: staff are hidden and their animation trees stop (they cost CPU otherwise)
		for n in npcs:
			n.visible = near
			n.rig.set_process(near)
	var actors := [player_pos]
	if near:
		for n in npcs:
			n.update(dt, player_pos)
			if n.role == "walk":
				actors.append(n.global_position)
		for d in doors:
			d.update(dt, actors)
		elevator.update(dt, actors, player_pos)
	# boom barrier opens for the truck / player
	var dg := minf(Vector2(truck_pos.x - gate.x, truck_pos.z - gate.z).length(), Vector2(player_pos.x - gate.x, player_pos.z - gate.z).length())
	barrier_t = move_toward(barrier_t, 1.0 if dg < 14.0 else 0.0, dt * 0.8)
	barrier.rotation.x = barrier_t * 1.45
	for i in flags.size():
		flags[i].rotation.y = sin(Time.get_ticks_msec() / 900.0 + i) * 0.12

## E-interactions offered while near: the engineer's computer, people, the lift.
func options(pp: Vector3) -> Array:
	var out := []
	var dc := Vector2(pp.x - computer.x, pp.z - computer.z).length()
	if dc < 1.6 and absf(pp.y - computer.y) < 1.0:
		out.append({"d": dc, "label": "Office computer — today's assignments", "act": "computer"})
	for n in npcs:
		var np: Vector3 = n.global_position
		var d := Vector2(pp.x - np.x, pp.z - np.z).length()
		if d < 1.9 and absf(pp.y - np.y) < 1.2:
			out.append({"d": d + 0.2, "label": I18n.t("Talk to {n}", {"n": I18n.t(n.display_name)}), "act": "talk", "npc": n})
	if elevator.inside(pp) and elevator.state == "idle":
		out.append({"d": 0.5, "label": "Ride the lift", "act": "lift"})
	return out


# ------------------------------------------------------------------ interior finish: art, clocks, blinds, inlays
## generated wall art (no real logos or photographs): dunes, a city skyline, Najdi mud architecture,
## an eight-point geometric pattern and a palm grove — framed prints for offices and corridors
func _art_tex(kind: String) -> Texture2D:
	var w := 192
	var h := 144
	var img := Image.create(w, h, true, Image.FORMAT_RGB8)
	var r := U.Seeded.new(kind.length() * 7)
	match kind:
		"dunes":
			for y in h:
				for x in w:
					var sky := Color("#f3d9a8").lerp(Color("#e9a865"), float(y) / h)
					img.set_pixel(x, y, sky)
			for layer in 4:
				var base := 70 + layer * 20
				var col := Color("#d9a066").darkened(layer * 0.12)
				for x in w:
					var top := base + int(10 * sin(x * 0.035 + layer * 1.7) + 6 * sin(x * 0.09 + layer))
					for y in range(clampi(top, 0, h), h):
						img.set_pixel(x, y, col.lerp(col.darkened(0.2), float(y - top) / 40.0))
			_rect(img, 150, 24, 14, 14, Color("#fff3d6"))
		"skyline":
			for y in h:
				for x in w:
					img.set_pixel(x, y, Color("#2b3a55").lerp(Color("#e8956a"), float(y) / h))
			for i in 16:
				var bw := int(r.rr(8, 18))
				var bh := int(r.rr(20, 70))
				var bx0 := int(r.rr(0, w - bw))
				_rect(img, bx0, h - 30 - bh, bw, bh + 30, Color("#1d2433"))
				for k in 6:
					_rect(img, bx0 + 2 + (k % 2) * (bw / 2), h - 26 - bh + (k / 2) * 9, 2, 3, Color("#f2c27a"))
			# two landmark towers (generic shapes)
			_rect(img, 60, 22, 14, 92, Color("#141a26"))
			for y in range(8, 22):
				_rect(img, 67 - (y - 8) / 3, y, 1 + (y - 8) * 2 / 3, 1, Color("#141a26"))
			_rect(img, 120, 30, 18, 84, Color("#141a26"))
			_rect(img, 126, 36, 6, 16, Color("#e8956a"))
			_rect(img, 0, h - 30, w, 30, Color("#11151d"))
		"najdi":
			img.fill(Color("#f0e2c4"))
			_rect(img, 0, 100, w, 44, Color("#d8b98a"))
			for b in 3:
				var x0 := 18 + b * 58
				var top := 40 + (b % 2) * 14
				_rect(img, x0, top, 50, 100 - top, Color("#c48a55"))
				for k in 6:
					var tx := x0 + 2 + k * 8
					for t in 6:
						_rect(img, tx + t / 2, top - t, 6 - t, 1, Color("#c48a55"))
				for k in 3:
					_rect(img, x0 + 8 + k * 14, top + 14, 5, 5, Color("#5b3b22"))
					_rect(img, x0 + 8 + k * 14, top + 34, 3, 6, Color("#5b3b22"))
				_rect(img, x0 + 20, 82, 10, 18, Color("#6b4a2a"))
		"pattern":
			img.fill(Color("#0f5a3c"))
			for y in h:
				for x in w:
					var u := fposmod(x, 32.0) - 16.0
					var v := fposmod(y, 32.0) - 16.0
					var d1 := maxf(absf(u), absf(v))
					var d2 := (absf(u) + absf(v)) * 0.7071
					var d := maxf(d1, d2)
					if absf(d - 9.0) < 1.2 or absf(d - 13.5) < 0.8:
						img.set_pixel(x, y, Color("#d9b65c"))
		"palms":
			for y in h:
				for x in w:
					img.set_pixel(x, y, Color("#bfe1ef").lerp(Color("#f6e7c8"), float(y) / h))
			_rect(img, 0, 110, w, 34, Color("#d9bf8c"))
			for i in 5:
				var px := 20 + i * 38
				var top := 40 + (i % 2) * 12
				for y in range(top, 112):
					_rect(img, px + (y - top) / 20, y, 3, 1, Color("#7b5a3a"))
				for k in 7:
					var a := k * 0.9
					for t in 22:
						var xx := px + int(cos(a) * t)
						var yy := top + int(-sin(a) * t * 0.5 + t * t * 0.02)
						if xx >= 0 and xx < w and yy >= 0 and yy < h:
							img.set_pixel(xx, yy, Color("#4f7a2e"))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _blind_mat() -> StandardMaterial3D:
	var img := Image.create(8, 64, true, Image.FORMAT_RGB8)
	for y in 64:
		var c := Color("#ece6da") if y % 8 < 6 else Color("#b9b1a3")
		for x in 8:
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.6
	m.uv1_scale = Vector3(1, 6, 1)
	return m

func art(kind: String, x: float, y: float, z: float, ry: float, w := 1.0, h := 0.75) -> void:
	Furniture.poster(BI, M, M["art_" + kind], wp(x, y, z), ry, w, h, Color("#3b2f25"))
	# passe-partout
	var b := Basis(Vector3.UP, ry)
	BI.box(M.plain, wp(x, y, z) - b * Vector3(0, 0, 0.002), Vector3(w + 0.14, h + 0.14, 0.008), Color("#f4f1ea"), ry)

func clock(x: float, y: float, z: float, ry: float) -> void:
	var b := Basis(Vector3.UP, ry) * Basis(Vector3.RIGHT, PI / 2)
	BI.add_mesh(Furniture.cyl(0.2, 0.2, 0.05, 24), M.plain, Transform3D(b, wp(x, y, z)), Color("#2b2f33"))
	BI.add_mesh(Furniture.cyl(0.18, 0.18, 0.052, 24), M.plain, Transform3D(b, wp(x, y, z) + Basis(Vector3.UP, ry) * Vector3(0, 0, 0.002)), Color("#f7f5f0"))
	var fwd := Basis(Vector3.UP, ry) * Vector3(0, 0, 0.03)
	for k in 12:
		var a := k * TAU / 12
		var o := Basis(Vector3.UP, ry) * Vector3(sin(a) * 0.15, cos(a) * 0.15, 0)
		BI.box(M.plain, wp(x, y, z) + o + fwd, Vector3(0.012, 0.03 if k % 3 == 0 else 0.015, 0.004), Color("#2b2f33"), ry, Vector2.ZERO, Basis(Vector3.FORWARD, -a))
	BI.box(M.plain, wp(x, y, z) + fwd * 1.2 + Basis(Vector3.UP, ry) * Vector3(0.03, 0.04, 0), Vector3(0.012, 0.11, 0.004), Color("#151515"), ry, Vector2.ZERO, Basis(Vector3.FORWARD, -0.6))
	BI.box(M.plain, wp(x, y, z) + fwd * 1.3 + Basis(Vector3.UP, ry) * Vector3(-0.05, -0.02, 0), Vector3(0.008, 0.14, 0.004), Color("#151515"), ry, Vector2.ZERO, Basis(Vector3.FORWARD, 1.9))

func notice_board(x: float, y: float, z: float, ry: float, w := 1.4, h := 0.9) -> void:
	var b := Basis(Vector3.UP, ry)
	BI.box(M.wood, wp(x, y, z), Vector3(w + 0.06, h + 0.06, 0.03), Color("#6d4c35"), ry)
	BI.box(M.cork, wp(x, y, z) + b * Vector3(0, 0, 0.017), Vector3(w, h, 0.006), Color.WHITE, ry)
	var r := U.Seeded.new(int(x * 13 + z * 7))
	for i in 7:
		var px := r.rr(-w / 2 + 0.15, w / 2 - 0.15)
		var py := r.rr(-h / 2 + 0.15, h / 2 - 0.15)
		var col: Color = [Color("#fbfaf6"), Color("#fff5b8"), Color("#dff0e6"), Color("#fbfaf6")][i % 4]
		BI.box(M.plain, wp(x, y, z) + b * Vector3(px, py, 0.022), Vector3(0.21, 0.28, 0.003), col, ry, Vector2.ZERO, Basis(Vector3.FORWARD, r.rr(-0.08, 0.08)))
		BI.box(M.plain, wp(x, y, z) + b * Vector3(px, py + 0.12, 0.026), Vector3(0.02, 0.02, 0.006), Color("#d23a2a"), ry)

## framed wall art, clocks, notice boards, blinds, the lobby feature wall and marble inlays
func _decor() -> void:
	var y0 := F0
	var y1 := F1
	# --- lobby: wood-slat feature wall behind the information screens, marble border + 8-point star inlay
	var slat := Color("#8a5a36")
	BI.box(M.wood, wp(-2.0, y0 + 2.1, -HZ + 0.17), Vector3(7.6, 4.0, 0.03), Color("#5e3d24"))
	var xs := -5.75
	while xs < 1.75:
		BI.box(M.wood, wp(xs, y0 + 2.1, -HZ + 0.2), Vector3(0.09, 4.0, 0.05), slat)
		xs += 0.18
	BI.box(M.metal, wp(-2.0, y0 + 4.12, -HZ + 0.22), Vector3(7.7, 0.06, 0.08), Color("#2b2f33"))
	var lg: Label3D = W._label("أمانة منطقة الرمال", wp(-2.2, y0 + 1.25, -HZ + 0.25), 0.0, 90, Color("#f3e7cf"), Color(0, 0, 0, 0), self, W.font_kufi)
	lg.pixel_size = 0.005
	_fit(lg, 4.0)
	for e in [[-5.6, -HZ + 0.6, 5.6, -HZ + 0.85], [-5.6, 10.15, 5.6, 10.4], [-5.6, -HZ + 0.6, -5.35, 10.4], [5.35, -HZ + 0.6, 5.6, 10.4]]:
		BI.quad_y(M.marble_dk, ox + e[0], oz + e[1], ox + e[2], oz + e[3], y0 + 0.006, Color.WHITE, 1.2)
	var sc := wp(0.0, y0 + 0.007, 6.6)
	BI.add_mesh(Furniture.cyl(1.55, 1.55, 0.004, 40), M.marble_dk, Transform3D(Basis.IDENTITY, sc), Color.WHITE)
	BI.add_mesh(Furniture.cyl(1.4, 1.4, 0.004, 40), M.tile, Transform3D(Basis.IDENTITY, sc + Vector3(0, 0.002, 0)), Color("#f6efe2"))
	for a in [0.0, PI / 4]:
		BI.box(M.plain, sc + Vector3(0, 0.004, 0), Vector3(1.75, 0.003, 1.75), Color("#0f7a4a"), a)
	BI.add_mesh(Furniture.cyl(0.55, 0.55, 0.004, 32), M.tile, Transform3D(Basis.IDENTITY, sc + Vector3(0, 0.006, 0)), Color("#e9dcc3"))
	# --- framed art & clocks
	art("dunes", -6.08, y0 + 1.75, 6.5, -PI / 2, 1.3, 0.9)                      # security office
	clock(-6.09, y0 + 2.7, 3.2, -PI / 2)
	clock(6.08, y0 + 3.3, -3.0, PI / 2)                                           # open office
	art("skyline", -10.92, y1 + 1.65, 3.6, PI / 2, 1.5, 1.0)                     # lounge, above the sofa
	clock(-6.09, y1 + 2.4, 7.2, -PI / 2)
	notice_board(-6.09, y1 + 1.5, 4.4, -PI / 2)
	art("najdi", -6.09, y1 + 1.7, -8.8, -PI / 2, 1.2, 0.85)                       # meeting room
	clock(-6.09, y1 + 2.5, -4.4, -PI / 2)
	art("pattern", -5.92, y1 + 1.7, -5.2, PI / 2, 1.0, 1.0)                       # gallery
	art("palms", -5.92, y1 + 1.7, -8.6, PI / 2, 1.3, 0.9)
	clock(-11.08, y1 + 2.45, 3.2, -PI / 2)                                        # engineer's office
	art("najdi", -11.08, y1 + 1.7, 9.7, -PI / 2, 0.9, 0.65)
	# --- blinds on the office windows (not the lobby): partly lowered, varied heights
	var rr := U.Seeded.new(3)
	for wv in windows:
		var axis: String = wv[0]
		var c: float = wv[1]
		var o: float = wv[2]
		var a0: float = wv[3]
		var a1: float = wv[4]
		var v0: float = wv[5]
		var v1: float = wv[6]
		if axis == "x" and absf(c) > HZ - 0.5 and (a0 + a1) / 2 > -6.0 and (a0 + a1) / 2 < 6.0:
			continue
		var drop := (v1 - v0) * rr.rr(0.18, 0.55)
		var ci := c - o * 0.22
		var mid := (a0 + a1) / 2
		var ww := a1 - a0 + 0.08
		var yc := v1 - drop / 2
		if axis == "x":
			BI.box(M.blind, wp(mid, yc, ci), Vector3(ww, drop, 0.012), Color.WHITE)
			BI.box(M.plain, wp(mid, v1 + 0.03, ci), Vector3(ww + 0.04, 0.06, 0.05), Color("#e6e1d6"))
		else:
			BI.box(M.blind, wp(ci, yc, mid), Vector3(0.012, drop, ww), Color.WHITE)
			BI.box(M.plain, wp(ci, v1 + 0.03, mid), Vector3(0.05, 0.06, ww + 0.04), Color("#e6e1d6"))
	# --- restrooms: tiled walls to 1.5 m
	var tl := Color("#eef1f2")
	var wt := func(axis: String, c: float, a0: float, a1: float, holes: Array) -> void:
		var cuts := [a0]
		for h in holes:
			cuts.append(h[0])
			cuts.append(h[1])
		cuts.append(a1)
		for i in range(0, cuts.size(), 2):
			var p0: float = cuts[i]
			var p1: float = cuts[i + 1]
			if p1 - p0 < 0.05:
				continue
			if axis == "x":
				BI.box(M.wc_tile, wp((p0 + p1) / 2, y0 + 0.75, c), Vector3(p1 - p0, 1.5, 0.012), tl, 0.0, Vector2(p1 - p0, 1.5))
			else:
				BI.box(M.wc_tile, wp(c, y0 + 0.75, (p0 + p1) / 2), Vector3(0.012, 1.5, p1 - p0), tl, 0.0, Vector2(p1 - p0, 1.5))
	wt.call("x", -HZ + 0.162, -HX + 0.16, -12.07, [])
	wt.call("x", -HZ + 0.162, -11.93, -6.07, [])
	wt.call("z", -HX + 0.162, -HZ + 0.16, -2.07, [])
	wt.call("z", -12.077, -HZ + 0.16, -2.07, [])
	wt.call("z", -11.923, -HZ + 0.16, -2.07, [])
	wt.call("z", -6.077, -HZ + 0.16, -2.07, [])
	wt.call("x", -2.077, -HX + 0.16, -12.07, [[-15.6, -14.5]])
	wt.call("x", -2.077, -11.93, -6.07, [[-9.6, -8.5]])
	# --- rugs: waiting lounge, director, lounge
	BI.box(M.fabric, wp(3.4, y0 + 0.008, 8.2), Vector3(3.0, 0.01, 3.4), Color("#7a3b2e"))
	BI.box(M.fabric, wp(3.4, y0 + 0.011, 8.2), Vector3(2.6, 0.01, 3.0), Color("#a8553f"))
	BI.box(M.fabric, wp(16.3, y1 + 0.008, -6.0), Vector3(1.8, 0.01, 2.4), Color("#5a4636"))
	BI.box(M.fabric, wp(-8.4, y1 + 0.008, 6.0), Vector3(2.6, 0.01, 2.6), Color("#c9b48a"))

## Indoor ambient: the sky's ambient light would flood the interior (washed-out walls and floors).
## One interior reflection probe per storey supplies a warm, lower indoor ambient and local reflections.
func _interior_light() -> void:
	for fl in [[F0, FH], [F1, FH]]:
		var pr := ReflectionProbe.new()
		add_child(pr)
		pr.position = wp(0, fl[0] + fl[1] / 2, 0)
		pr.size = Vector3(HX * 2 - 0.3, fl[1], HZ * 2 - 0.3)
		pr.interior = true
		pr.box_projection = true
		pr.update_mode = ReflectionProbe.UPDATE_ONCE
		pr.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		pr.ambient_color = Color("#e9dcc6")
		pr.ambient_color_energy = 0.38
		pr.intensity = 0.5
		pr.blend_distance = 0.5

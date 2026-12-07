class_name SpeedBumpBoss
extends Node3D
## Boss: "مطب الحارة" — The Neighbourhood Speed Bump. A seven-segment living speed bump of cracked asphalt
## and worn hazard paint, with cat's-eye road studs for eyes, a crack of a mouth lined with asphalt chunks,
## rebar poking out of its joints and a glowing core under its back plates.
##
## Arena: the yard of Old Al-Waha Works (lot B) is paved as a square road arena with lane markings, jersey
## barriers, tyre stacks (the designated crash obstacles), and floodlights.
## Phases: 1 Road Hazard (asphalt launch, ridge, slam), 2 Traffic Chaos (+ cars that hit it and crash into the
## tyre stacks, shockwave rings to jump over, potholes), 3 Enraged (faster, bigger, + the Rolling Wave).
## Openings: after a slam, or when a car smashes into it, the back plates open and the core is exposed (weak
## spot, double damage; the asphalt shell takes reduced damage). Intro cutscene, boss bar, music, death.

const C := Vector3(-140.0, 0.0, 140.0)
const HALF := 22.0
const MAX_HP := 2400.0
const OPEN_CAP := 400.0     # the core snaps shut after this much damage in one opening
const NAME_AR := "مطب الحارة"
const NAME_EN := "The Neighbourhood Speed Bump"
const REWARD_MONEY := 2500
const REWARD_XP := 600
const SEGS := 7
const BASE := 1.6         # model scale: the bump is ~11 m long, 1 m high, 3 m wide
const SEG_L := 1.02
const HW := 0.95          # hump half width
const HH := 0.62          # hump height

var m: Dictionary
var arena: Node3D
var body: Node3D
var segs: Array = []
var core: MeshInstance3D
var core_light: OmniLight3D
var eyes: Array = []
var lip: Node3D
var mat: ShaderMaterial
var hp := MAX_HP
var phase := 1
var state := "dormant"      # dormant, intro, fight, transition, dying, dead; Story Mode's finale: slain
## Story Mode, Mission 3 (the game's ending): the same fight, but at 0 HP the bump does not shatter. It
## writhes, then lies there, flattened and lifeless ("slain"), takes no more damage, and `on_slain` is
## called exactly once (Story starts Cinematic Three). The finale is played over the real defeated bump.
var story_final := false
var on_slain := Callable()
var slain_fired := false
var finale_done := false     # set by Story when Cinematic Three has finished (the work-order step closes)
const SLAIN_H := 0.82        # the dead bump's segment height (of the crest at full size)
const SLAIN_SIZE := 1.1      # ... and its size (× BASE) once it has deflated
var st_t := 0.0
var yaw := 0.0
var pos := C
var sink := 0.0             # how far it is under the asphalt
var size_k := BASE
var open_t := 0.0           # core exposed while > 0
var open_k := 0.0
var open_dmg := 0.0
var _atk := ""
var _atk_t := 0.0
var _atk_data := {}
var _cd := {}
var _hurt_flash := 0.0
var _contact_cd := 0.0
var _snd_t := 3.0
var _tele: Array = []
var chunks: Array = []
var ridges: Array = []
var rings: Array = []
var holes: Array = []
var cars: Array = []
var wrecks: Array = []
var pieces: Array = []
var waves_left := 0
var phase_names := {1: ["خطر الطريق", "Road Hazard"], 2: ["فوضى المرور", "Traffic Chaos"], 3: ["الغضب", "Enraged"]}
var _intro_done := false
var defeated := false
var stats := {"openings": 0, "car_hits": 0, "attacks": {}}

static func create(parent: Node3D, mission: Dictionary) -> SpeedBumpBoss:
	var b := SpeedBumpBoss.new()
	b.name = "SpeedBumpBoss"
	b.m = mission
	parent.add_child(b)
	b._build_arena()
	b._build_body()
	b.body.visible = false
	return b

## a cinematic stand-in (Mission 3's opening: the bump loose in the streets): the creature only, no arena.
## The cinematic moves it (pos, yaw, sink, _atk/_atk_t for the slam) and calls puppet_tick(dt).
static func puppet(parent: Node3D, at: Vector3, face: float) -> SpeedBumpBoss:
	var b := SpeedBumpBoss.new()
	b.name = "SpeedBumpPuppet"
	b.m = {}
	parent.add_child(b)
	b._build_body()
	b.pos = Vector3(at.x, 0, at.z)
	b.yaw = face
	b.state = "fight"
	b.phase = 2
	b.sink = 1.3
	return b

func puppet_tick(dt: float) -> void:
	st_t += dt
	_atk_t += dt
	_hurt_flash = maxf(0.0, _hurt_flash - dt * 4.0)
	_animate(dt)

# ------------------------------------------------------------------ arena
func _sbox(p: Vector3, size: Vector3, ry := 0.0) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	arena.add_child(sb)
	sb.global_position = p
	sb.rotation.y = ry

func _quad(p: Vector3, w: float, d: float, col: Color, ry := 0.0, mat_o: Material = null) -> MeshInstance3D:
	var q := PlaneMesh.new()
	q.size = Vector2(w, d)
	var mi := U.mesh_node(q, mat_o if mat_o else U.mat(col, 0.7), p, arena, false)
	mi.rotation.y = ry
	return mi

func _build_arena() -> void:
	arena = Node3D.new()
	arena.name = "BumpArena"
	add_child(arena)
	# asphalt pad
	var am := StandardMaterial3D.new()
	am.albedo_texture = U.tex("asphalt") if ResourceLoader.exists("res://assets/textures/asphalt.png") else null
	am.albedo_color = Color("#5c5c60") if am.albedo_texture else Color("#2e2f33")
	am.uv1_scale = Vector3(11, 11, 1)
	am.roughness = 0.9
	var pad := _quad(C + Vector3(0, 0.02, 0), HALF * 2, HALF * 2, Color.WHITE, 0.0, am)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var white := U.mat(Color("#e8e6df"), 0.6)
	var yellow := U.mat(Color("#e0a91c"), 0.6)
	# edge lines
	for s in [-1.0, 1.0]:
		_quad(C + Vector3(s * (HALF - 0.6), 0.03, 0), 0.25, HALF * 2 - 1.0, Color.WHITE, 0.0, white)
		_quad(C + Vector3(0, 0.03, s * (HALF - 0.6)), HALF * 2 - 1.0, 0.25, Color.WHITE, 0.0, white)
	# square lane loop (dashed yellow) and the centre lane the cars use
	for s in [-1.0, 1.0]:
		var k := -13.0
		while k < 13.0:
			_quad(C + Vector3(s * 13.0, 0.03, k + 1.0), 0.18, 2.0, Color.WHITE, 0.0, yellow)
			_quad(C + Vector3(k + 1.0, 0.03, s * 13.0), 2.0, 0.18, Color.WHITE, 0.0, yellow)
			k += 4.0
	var k2 := -20.0
	while k2 < 22.0:
		_quad(C + Vector3(k2, 0.03, 0), 2.4, 0.16, Color.WHITE, 0.0, white)
		k2 += 5.0
	# "SLOW / هدّئ السرعة" road text and bump warning chevrons near the gate
	var lab := Label3D.new()
	lab.text = "هدّئ السرعة   SLOW"
	lab.font = Game.world.font_ar if Game.world else null
	lab.font_size = 96
	lab.pixel_size = 0.0055
	lab.modulate = Color("#e8e6df")
	lab.outline_size = 0
	# lying on the road, readable by a driver coming in through the east gate (heading west)
	lab.basis = Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3.UP)
	lab.position = C + Vector3(17.5, 0.035, 0)
	arena.add_child(lab)
	for i in 4:
		var ch := _quad(C + Vector3(10.0 + i * 1.4, 0.032, 0), 0.5, 4.0, Color.WHITE, 0.0, white)
		ch.scale = Vector3(1, 1, 1)
	# tyre stacks (designated crash obstacles) along the west edge, one per lane
	var tyre := U.mat(Color("#141416"), 0.85)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.22
	torus.outer_radius = 0.42
	torus.rings = 16
	torus.ring_segments = 8
	for lz in [-6.0, 0.0, 6.0]:
		for dx in [0.0, 0.85]:
			for dz in [-0.9, 0.0, 0.9]:
				var h := 4 + int(absf(dz) < 0.1)
				for j in h:
					var t := U.mesh_node(torus, tyre, C + Vector3(-19.2 - dx, 0.12 + j * 0.2, lz + dz), arena)
					t.rotation.y = j * 0.7
		_sbox(C + Vector3(-19.6, 0.5, lz), Vector3(1.9, 1.0, 2.8))
	# jersey barriers along the west and north/south edges (with red/white reflector bands)
	var jersey := TruckModel.extrude(PackedVector2Array([Vector2(-0.3, 0), Vector2(0.3, 0), Vector2(0.3, 0.08), Vector2(0.12, 0.3), Vector2(0.1, 0.82), Vector2(-0.1, 0.82), Vector2(-0.12, 0.3), Vector2(-0.3, 0.08)]), -1.5, 1.5, 0.0)
	var conc := U.mat(Color("#c8c4ba"), 0.85)
	var red := U.mat(Color("#c0241a"), 0.6)
	var jpos := []
	for z in [-15.0, -10.5, 10.5, 15.0]:
		jpos.append([C + Vector3(-21.0, 0, z), PI / 2])
	for x in [-15.0, -6.0, 6.0]:
		jpos.append([C + Vector3(x, 0, -21.0), 0.0])
		jpos.append([C + Vector3(x, 0, 21.0), 0.0])
	for j in jpos:
		var n := U.mesh_node(jersey, conc, j[0], arena)
		n.rotation.y = j[1] + PI / 2
		var band := U.mesh_node(U.box(3.02, 0.1, 0.62), red, j[0] + Vector3(0, 0.55, 0), arena, false)
		band.rotation.y = j[1] + PI / 2
		band.scale = Vector3(1, 1, 0.42)
		_sbox(j[0] + Vector3(0, 0.41, 0), Vector3(3.0, 0.82, 0.6), j[1] + PI / 2)
	# floodlights in the corners (lit at night)
	var pole := U.mat(Color("#6d7174"), 0.5, 0.7)
	var lampm := U.emissive(Color("#fff2d6"), 0.0)
	arena.set_meta("lampm", lampm)
	var lights := []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := C + Vector3(sx * 20.5, 0, sz * 20.5)
			U.mesh_node(U.cyl(0.09, 0.13, 8.0, 8), pole, p + Vector3(0, 4.0, 0), arena)
			var head := U.mesh_node(U.box(0.9, 0.35, 0.5), lampm, p + Vector3(-sx * 0.3, 8.0, -sz * 0.3), arena)
			head.rotation.y = atan2(-sx, -sz)
			var sl := SpotLight3D.new()
			sl.light_color = Color("#fff0d0")
			sl.spot_range = 40
			sl.spot_angle = 50
			U.light_e(sl, 0.0)
			sl.shadow_enabled = false
			arena.add_child(sl)
			sl.global_position = p + Vector3(-sx * 0.4, 7.9, -sz * 0.4)
			sl.look_at(C + Vector3(0, 0, 0), Vector3.UP)
			lights.append(sl)
			_sbox(p + Vector3(0, 4, 0), Vector3(0.3, 8, 0.3))
	arena.set_meta("lights", lights)

# ------------------------------------------------------------------ boss model
func _hump_half(x0: float, x1: float, side: float, u0: float) -> ArrayMesh:
	## one half (side +1 front / -1 back) of a hump segment, extruded along x, with end caps.
	## UV.x = metres along the whole bump (stripes run across segments), UV.y = 0 base .. 1 crest.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var prof := []
	for i in n + 1:
		var t := float(i) / n           # 0 = base edge, 1 = crest
		var z := side * HW * (1.0 - t)
		var y := HH * pow(clampf(1.0 - pow(1.0 - t, 2.0), 0, 1), 0.85)
		prof.append(Vector2(z, y))
	for i in n:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		var tg := (b - a).normalized()
		var na := Vector3(0, tg.x * side, -tg.y * side)
		if na.y < 0:
			na = -na
		var quad := [Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x)]
		var uvs := [Vector2(u0, float(i) / n), Vector2(u0 + (x1 - x0), float(i) / n), Vector2(u0 + (x1 - x0), float(i + 1) / n), Vector2(u0, float(i + 1) / n)]
		var order := [0, 2, 1, 0, 3, 2] if side > 0 else [0, 1, 2, 0, 2, 3]
		for k in order:
			st.set_normal(na)
			st.set_uv(uvs[k])
			st.add_vertex(quad[k])
	# end caps
	for cap in [[x0, -1.0], [x1, 1.0]]:
		for i in n:
			var a: Vector2 = prof[i]
			var b: Vector2 = prof[i + 1]
			var tri := [Vector3(cap[0], 0, 0), Vector3(cap[0], a.y, a.x), Vector3(cap[0], b.y, b.x)]
			var flip: bool = (cap[1] > 0) != (side > 0)
			var idx := [0, 2, 1] if flip else [0, 1, 2]
			for k in idx:
				st.set_normal(Vector3(cap[1], 0, 0))
				st.set_uv(Vector2(u0, tri[k].y / HH * 0.2))
				st.add_vertex(tri[k])
	return st.commit()

func _build_body() -> void:
	body = Node3D.new()
	body.name = "Bump"
	add_child(body)
	mat = ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/speed_bump.gdshader")
	var asphalt := U.mat(Color("#1c1c1f"), 0.95)
	var rebar := U.mat(Color("#6a3a1e"), 0.6, 0.5)
	var stud_m := U.emissive(Color("#ffb21a"), 2.5)
	var house := U.mat(Color("#d9d9d4"), 0.4, 0.2)
	var eye_m := U.emissive(Color("#fff6c0"), 5.0)
	var inner := U.emissive(Color("#ff3a12"), 2.0)
	for i in SEGS:
		var x := (i - (SEGS - 1) / 2.0) * SEG_L
		var piv := Node3D.new()
		piv.position = Vector3(x, 0, 0)
		body.add_child(piv)
		var halves := {}
		for side in [1.0, -1.0]:
			var hinge := Node3D.new()
			hinge.position = Vector3(0, 0, side * HW)
			piv.add_child(hinge)
			var mi := MeshInstance3D.new()
			mi.mesh = _hump_half(-SEG_L / 2 + 0.02, SEG_L / 2 - 0.02, side, x - SEG_L / 2 + 3.6)
			mi.material_override = mat
			mi.position = Vector3(0, 0, -side * HW)
			hinge.add_child(mi)
			halves[side] = hinge
		# loose asphalt chunks and a road stud on the crest
		for k in 2:
			var ch := U.mesh_node(U.box(randf_range(0.12, 0.25), randf_range(0.05, 0.1), randf_range(0.1, 0.2)), asphalt, Vector3(randf_range(-0.35, 0.35), HH - 0.02, randf_range(-0.3, 0.3)), halves[1.0 if k == 0 else -1.0].get_child(0))
			ch.rotation = Vector3(randf_range(-0.3, 0.3), randf(), randf_range(-0.3, 0.3))
		var stud := U.mesh_node(U.box(0.12, 0.05, 0.1), stud_m, Vector3(0, HH + 0.01, 0.0), halves[1.0].get_child(0), false)
		stud.rotation.x = 0.0
		segs.append({"piv": piv, "front": halves[1.0], "back": halves[-1.0], "x": x, "stud": stud})
		# rebar sticking out of the joint to the next segment
		if i < SEGS - 1:
			for k in 2:
				var r := U.mesh_node(U.cyl(0.014, 0.014, randf_range(0.5, 0.9), 5), rebar, Vector3(SEG_L / 2, HH * 0.6, (k - 0.5) * 0.7), piv)
				r.rotation = Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.5, 0.5))
	# glowing core inside the middle (exposed when the back plates open)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color("#3a0a04")
	cm.emission_enabled = true
	cm.emission = Color("#ff4a12")
	cm.emission_energy_multiplier = 3.0
	cm.roughness = 0.3
	core = U.mesh_node(U.sphere(0.5, 18, 12), cm, Vector3(0, 0.12, -0.15), body, false)
	core.scale = Vector3(2.4, 0.8, 1.0)
	core_light = OmniLight3D.new()
	core_light.light_color = Color("#ff5a20")
	core_light.omni_range = 5.0
	U.light_e(core_light, 0.0)
	core_light.position = Vector3(0, 0.8, -0.2)
	body.add_child(core_light)
	# cat's-eye eyes on the front slope of the middle segment + the mouth crack under them
	var mid: Node3D = segs[3].front.get_child(0)
	for s in [-1.0, 1.0]:
		var e := Node3D.new()
		e.position = Vector3(s * 0.42, HH * 0.72, HW * 0.5)
		e.rotation.x = -0.75
		mid.add_child(e)
		U.mesh_node(U.box(0.34, 0.1, 0.22), house, Vector3.ZERO, e)
		var lens := U.mesh_node(U.box(0.24, 0.05, 0.03), eye_m, Vector3(0, 0.03, 0.115), e, false)
		lens.rotation.x = 0.5
		var gl := OmniLight3D.new()
		gl.light_color = Color("#fff0b0")
		gl.omni_range = 2.5
		U.light_e(gl, 1.2)
		gl.position = Vector3(0, 0.1, 0.25)
		e.add_child(gl)
		eyes.append({"node": e, "mat": eye_m, "light": gl})
	# mouth: a dark glowing crack across three segments with broken-asphalt teeth; the lower lip drops open
	var mouth_root := Node3D.new()
	mouth_root.position = Vector3(0, 0.2, HW * 0.78)
	body.add_child(mouth_root)
	var slit := U.mesh_node(U.box(2.9, 0.16, 0.05), inner, Vector3(0, 0.02, -0.06), mouth_root, false)
	slit.rotation.x = -0.9
	for k in 13:
		var tx := -1.4 + k * (2.8 / 12.0)
		var tooth := U.mesh_node(U.cyl(0.0, 0.07, randf_range(0.1, 0.18), 4), asphalt, Vector3(tx, 0.08, 0.0), mouth_root)
		tooth.rotation = Vector3(PI, randf(), 0)
	lip = Node3D.new()
	lip.position = Vector3(0, -0.04, 0.02)
	mouth_root.add_child(lip)
	U.mesh_node(U.box(3.0, 0.12, 0.2), asphalt, Vector3(0, -0.02, 0.06), lip)
	for k in 12:
		var tooth := U.mesh_node(U.cyl(0.0, 0.065, randf_range(0.1, 0.16), 4), asphalt, Vector3(-1.35 + k * (2.7 / 11.0), 0.08, 0.04), lip)
		tooth.rotation.y = randf()

# ------------------------------------------------------------------ helpers
func _player() -> Player:
	return Game.player

func _me() -> Vector3:
	var p := _player()
	return Game.truck.global_position if p.in_vehicle else p.global_position

func _on_foot_here() -> bool:
	var p := _player()
	return not p.in_vehicle and not p.dead and _in_arena(p.global_position, 0.5)

func _in_arena(p: Vector3, pad := 0.0) -> bool:
	return absf(p.x - C.x) < HALF + pad and absf(p.z - C.z) < HALF + pad

func _set_state(s: String) -> void:
	state = s
	st_t = 0.0

func _clear_tele() -> void:
	for t in _tele:
		if is_instance_valid(t):
			t.queue_free()
	_tele.clear()

func _wind(t: float) -> float:
	return t * (0.8 if phase == 3 else 1.0)

func _fwd() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func _local(p: Vector3) -> Vector3:
	return (p - pos).rotated(Vector3.UP, -yaw)

## the player is under the boss's footprint
func _on_body(p: Vector3, pad := 0.0) -> bool:
	var l := _local(p) / size_k
	return absf(l.x) < SEGS * SEG_L / 2 + pad and absf(l.z) < HW + pad

func _grounded(p: Player) -> bool:
	return p.global_position.y < 0.45

func _hit_player(dmg: float, from: Vector3, knock: Vector3, launch := 0.0) -> void:
	var p := _player()
	if p.dead or p.in_vehicle:
		return
	p.hurt(dmg, from, "monster")
	p.knock = knock
	if launch > 0.0:
		p.velocity.y = launch

func is_vulnerable() -> bool:
	return state == "fight" and sink < 0.3

func core_exposed() -> bool:
	return open_k > 0.6

# ------------------------------------------------------------------ rifle interface
func ray_hit(o: Vector3, d: Vector3, max_t: float) -> Dictionary:
	if not body.visible or state in ["dormant", "dead"] or sink > 0.6:
		return {}
	var best := {}
	if core_exposed():
		var t := Creatures.ray_sphere(o, d, core.global_position + Vector3(0, 0.15 * size_k, 0), 0.75 * size_k)
		if t >= 0.0 and t < max_t:
			best = {"t": t, "zone": "weak"}
	for s in segs:
		var c: Vector3 = (s.piv as Node3D).global_transform * Vector3(0, HH * 0.45, 0)
		var t := Creatures.ray_sphere(o, d, c, 0.72 * size_k)
		if t >= 0.0 and t < max_t and (best.is_empty() or t < best.t - 0.25):
			best = {"t": t, "zone": "armor"}
	return best

func shot(h: Dictionary, dmg: float, _dir: Vector3) -> Dictionary:
	var weak: bool = h.get("zone", "") == "weak"
	var d := dmg * 0.6 if weak else dmg * 0.3
	var applied := damage(d)
	return {"killed": hp <= 0.0 and applied > 0.0, "dmg": applied, "sound": "imp_body" if weak else "imp_concrete", "fx": "spark" if weak else "asphalt"}

func melee(from: Vector3, fwd: Vector3, mult: float) -> bool:
	if not is_vulnerable():
		return false
	var rel := pos - from
	rel.y = 0
	if _on_body(from + Vector3(fwd.x, 0, fwd.z).normalized() * 1.0, 0.6):
		damage(mult * (30.0 if core_exposed() else 10.0))
		Game.fx.burst("asphalt", from + fwd * 1.0 + Vector3(0, 0.6, 0), 10)
		return true
	return false

func damage(d: float) -> float:
	if state == "transition" or state == "intro" or state == "dying" or state == "dead" or state == "dormant" or state == "slain":
		return 0.0
	hp = maxf(0.0, hp - d)
	_hurt_flash = 1.0
	if open_t > 0.0:
		open_dmg += d
		if open_dmg >= OPEN_CAP:
			open_t = 0.0      # it slams its plates shut
			Sfx.play("bump_slam", pos, 0.6, 1.4)
	var frac := hp / MAX_HP
	if hp <= 0.0:
		_die()
	elif phase == 1 and frac <= 2.0 / 3.0:
		_phase_to(2)
	elif phase == 2 and frac <= 1.0 / 3.0:
		_phase_to(3)
	return d

# ------------------------------------------------------------------ flow
func _phase_to(n: int) -> void:
	phase = n
	_cancel_attack()
	open_t = 0.0
	_set_state("transition")
	Sfx.play("bump_roar", pos + Vector3(0, 1, 0), 1.0, 0.9 if n == 3 else 1.0)
	Sfx.play("boss_sting", null, 0.7)
	if Game.cam:
		Game.cam.shake(0.8)
	if Game.combat_hud:
		Game.combat_hud.boss_phase = n
		Game.combat_hud.boss_phase_name = "%s · %s" % [phase_names[n][0], phase_names[n][1]]
		Game.combat_hud.title_card(phase_names[n][0], phase_names[n][1], I18n.t("Phase {n} of 3", {"n": n}), 2.6)
	if n == 3:
		Sfx.music("boss_rage", 0.6)
		_cd["wave"] = 1.0
	if n == 2:
		_cd["traffic"] = 2.0
		_cd["potholes"] = 5.0

func _die() -> void:
	_cancel_attack()
	defeated = true
	open_t = 0.0
	if story_final:
		hp = 0.0
		_set_state("slain")
		Sfx.music("", 0.0)
		Sfx.play("bump_roar", pos + Vector3(0, 1, 0), 1.0, 0.6)
		if Game.combat_hud:
			Game.combat_hud.boss_frac = 0.0
		return
	_set_state("dying")
	Sfx.music("", 0.0)
	Sfx.play("bump_roar", pos + Vector3(0, 1, 0), 1.0, 0.7)
	if Game.combat_hud:
		Game.combat_hud.boss_frac = 0.0

func _cancel_attack() -> void:
	_clear_tele()
	_atk = ""
	_atk_data = {}
	for r in ridges:
		r.node.queue_free()
	ridges.clear()
	for r in rings:
		r.node.queue_free()
	rings.clear()

func _start_intro() -> void:
	_set_state("intro")
	var p := _player()
	p.controls = false
	p.velocity = Vector3.ZERO
	Sfx.play("boss_sting", null, 0.9)
	pos = C
	yaw = atan2(p.global_position.x - C.x, p.global_position.z - C.z)
	sink = 1.3
	body.visible = true
	if Game.hud:
		Game.hud.hud_layer.visible = false

func _end_intro() -> void:
	_intro_done = true
	if Game.hud:
		Game.hud.hud_layer.visible = true
	_player().controls = true
	if Game.cam:
		Game.cam.free_cam = null
		Game.cam.yaw = atan2(Game.cam.cam.global_position.x - _player().global_position.x, Game.cam.cam.global_position.z - _player().global_position.z)
	if Game.combat_hud:
		Game.combat_hud.letterbox = 0.0
		Game.combat_hud.show_boss(NAME_AR, NAME_EN)
		Game.combat_hud.boss_phase = 1
		Game.combat_hud.boss_phase_name = "%s · %s" % [phase_names[1][0], phase_names[1][1]]
	_cd = {"launch": 1.5, "ridge": 4.0, "slam": 7.0, "traffic": 99.0, "potholes": 99.0, "wave": 99.0}
	_set_state("fight")

## autotest / skip
func skip_intro() -> void:
	if state == "dormant":
		_start_intro()
	if state == "intro":
		Sfx.music("boss", 0.55)
		sink = 0.0
		_end_intro()

func update(dt: float) -> void:
	st_t += dt
	_hurt_flash = maxf(0.0, _hurt_flash - dt * 4.0)
	_contact_cd -= dt
	for k in _cd:
		_cd[k] -= dt * (1.5 if phase == 3 else 1.0)
	_update_projectiles(dt)
	_update_cars(dt)
	_update_holes(dt)
	var night: float = Game.sky.night if Game.sky else 0.0
	for sl in arena.get_meta("lights"):
		U.light_e(sl, 2.2 * clampf(night * 1.5, 0, 1))
	(arena.get_meta("lampm") as StandardMaterial3D).emission_energy_multiplier = 3.5 * clampf(night * 1.5, 0, 1)
	match state:
		"dormant":
			if _on_foot_here() and Vector2(_me().x - C.x, _me().z - C.z).length() < 19.0:
				_start_intro()
		"intro":
			_run_intro(dt)
		"fight":
			_run_fight(dt)
		"transition":
			open_t = 0.0
			if st_t > 2.6:
				_set_state("fight")
		"dying":
			_run_death(dt)
		"slain":
			_run_slain(dt)
		"dead":
			_update_pieces(dt)
	if Game.combat_hud and state in ["fight", "transition"]:
		Game.combat_hud.boss_frac = hp / MAX_HP
	# a player who leaves the arena mid-fight: the boss resets its attacks and waits
	_animate(dt)

func _run_intro(dt: float) -> void:
	var t := st_t
	var hud = Game.combat_hud
	if hud:
		hud.letterbox = minf(1.0, t / 0.5) if t < 6.0 else maxf(0.0, 1.0 - (t - 6.0) / 0.5)
	# orbiting camera on the arena while the bump tears itself out of the road
	var a := yaw + PI + 0.9 - t * 0.22
	var r := 13.0 - t * 0.6
	if Game.cam:
		Game.cam.free_cam = [C + Vector3(sin(a) * r, 3.2 + t * 0.35, cos(a) * r), pos + Vector3(0, 0.6, 0)]
	if t > 0.8 and t < 3.4:
		sink = lerpf(1.3, 0.0, clampf((t - 0.8) / 2.4, 0, 1))
		if randf() < dt * 14:
			Game.fx.burst("asphalt", pos + Vector3(randf_range(-3.5, 3.5), 0.2, randf_range(-1, 1)).rotated(Vector3.UP, yaw), 5)
			Game.fx.burst("dust", pos + Vector3(randf_range(-3.5, 3.5), 0.2, randf_range(-1, 1)).rotated(Vector3.UP, yaw), 3)
		if Game.cam and randf() < dt * 6:
			Game.cam.shake(0.15)
	if t > 3.0 and t - dt <= 3.0:
		Sfx.play("bump_roar", pos + Vector3(0, 1, 0), 1.0)
		Sfx.music("boss", 0.55)
		if hud:
			hud.title_card(NAME_AR, NAME_EN, I18n.t("It has wrecked four thousand suspensions. Tonight it wants yours."), 3.6)
	if t > 6.5:
		_end_intro()

func _pick_attack(dist: float) -> String:
	var opts := []
	if _cd.launch <= 0 and dist > 5.0:
		opts.append("launch")
	if _cd.ridge <= 0 and dist > 4.0 and dist < 24.0:
		opts.append("ridge")
	if _cd.slam <= 0 and dist < 9.0:
		opts.append("slam")
	if phase >= 2 and _cd.traffic <= 0:
		opts.append("traffic")
	if phase >= 2 and _cd.potholes <= 0:
		opts.append("potholes")
	if phase == 3 and _cd.wave <= 0:
		return "wave"
	if opts.has("traffic"):
		return "traffic"
	if opts.has("potholes"):
		return "potholes"
	return "" if opts.is_empty() else U.pick(opts)

func _run_fight(dt: float) -> void:
	var p := _player()
	var me := _me()
	var to := me - pos
	to.y = 0
	var dist := to.length()
	open_t -= dt
	if not _on_foot_here():
		# wait for the player; drop any half-done attack
		if _atk != "" and _atk != "traffic":
			_cancel_attack()
		return
	if _atk == "":
		if open_t > 0.0:
			return
		var a := _pick_attack(dist)
		if a != "":
			_begin(a, me)
		else:
			# lurch towards the player (undulating crawl), turning to face them broadside-on
			var spd: float = [0.0, 2.2, 2.9, 4.0][phase]
			if dist > 3.5:
				var n := pos + to.normalized() * spd * dt
				n.x = clampf(n.x, C.x - HALF + 7, C.x + HALF - 7)
				n.z = clampf(n.z, C.z - HALF + 7, C.z + HALF - 7)
				pos = n
			yaw += U.ang_diff(yaw, atan2(to.x, to.z)) * minf(1.0, dt * 1.6)
	else:
		_atk_t += dt
		_run_attack(dt, me, dist)
	# rolling over the player hurts
	if _contact_cd <= 0.0 and sink < 0.3 and _on_body(p.global_position, 0.25) and _grounded(p):
		_contact_cd = 1.0
		var away := (p.global_position - pos)
		away.y = 0
		_hit_player(12.0, pos, away.normalized() * 8.0, 4.0)
	_snd_t -= dt
	if _snd_t < 0.0:
		_snd_t = randf_range(4.0, 8.0)
		Sfx.play("bump_roar", pos + Vector3(0, 1, 0), 0.45, randf_range(1.1, 1.3))

func _begin(a: String, me: Vector3) -> void:
	_atk = a
	_atk_t = 0.0
	_atk_data = {}
	stats.attacks[a] = int(stats.attacks.get(a, 0)) + 1
	var root: Node = Game.main
	match a:
		"launch":
			var n := 3 if phase == 1 else 4
			var tg := []
			var pv: Vector3 = _player().velocity
			for i in n:
				var t := me + Vector3(pv.x, 0, pv.z) * (0.5 if i == 0 else 0.0) + (Vector3.ZERO if i == 0 else Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)))
				t.x = clampf(t.x, C.x - HALF + 1, C.x + HALF - 1)
				t.z = clampf(t.z, C.z - HALF + 1, C.z + HALF - 1)
				tg.append(t)
				_tele.append(Telegraph.disc(root, t, 1.9, _wind(1.3)))
			_atk_data.targets = tg
			Sfx.play("telegraph", pos + Vector3(0, 1, 0), 0.6)
			_cd.launch = 5.0
		"ridge":
			var d := (me - pos)
			d.y = 0
			d = d.normalized()
			var a0 := pos + d * 1.5
			var a1 := pos + d * 24.0
			a1.x = clampf(a1.x, C.x - HALF, C.x + HALF)
			a1.z = clampf(a1.z, C.z - HALF, C.z + HALF)
			_atk_data = {"a": a0, "b": a1, "d": d}
			_tele.append(Telegraph.strip(root, a0, a1, 2.4, _wind(0.95)))
			Sfx.play("telegraph", pos + Vector3(0, 1, 0), 0.6, 1.3)
			_cd.ridge = 6.0
		"slam":
			_tele.append(Telegraph.disc(root, pos, 4.0 * size_k, _wind(1.05)))
			Sfx.play("telegraph", pos + Vector3(0, 1, 0), 0.7, 0.8)
			Sfx.play("bump_roar", pos + Vector3(0, 1, 0), 0.7, 1.2)
			_cd.slam = 7.5
		"potholes":
			var hs := []
			for i in 3:
				var t := me + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5)) if i > 0 else me
				t.x = clampf(t.x, C.x - HALF + 2, C.x + HALF - 2)
				t.z = clampf(t.z, C.z - HALF + 2, C.z + HALF - 2)
				hs.append(t)
				_tele.append(Telegraph.disc(root, t, 1.7, _wind(1.25), Color(1.0, 0.5, 0.08)))
			_atk_data.holes = hs
			Sfx.play("telegraph", pos + Vector3(0, 1, 0), 0.6, 1.1)
			_cd.potholes = 12.0
		"traffic":
			var lanes := [-6.0, 0.0, 6.0]
			var lz: float = C.z + U.pick(lanes)
			_atk_data = {"lz": lz, "block": Vector3(C.x + 3.0, 0, lz), "stage": 0}
			Sfx.play("bump_roar", pos + Vector3(0, 1, 0), 0.9, 0.85)
			_cd.traffic = 15.0
		"wave":
			_atk_data = {"stage": 0, "n": 2}
			Sfx.play("bump_roar", pos + Vector3(0, 1, 0), 1.0, 0.75)
			_cd.wave = 26.0

func _end_attack(opening := 0.0) -> void:
	_atk = ""
	_clear_tele()
	if opening > 0.0:
		open_t = opening
		open_dmg = 0.0
		stats.openings = int(stats.openings) + 1
		Sfx.play("stagger", pos + Vector3(0, 1, 0), 1.0, 0.8)
		if Game.hud and stats.openings <= 2:
			Game.hud.toast("Its core is exposed — shoot the glowing core!", "info", 3)

func _run_attack(dt: float, me: Vector3, _dist: float) -> void:
	var p := _player()
	var t := _atk_t
	match _atk:
		"launch":
			var w := _wind(1.3)
			if t >= w * 0.25 and not _atk_data.has("thrown"):
				_atk_data.thrown = true
				Sfx.play("bump_launch", pos + Vector3(0, 1, 0), 0.9)
				for tg in _atk_data.targets:
					_throw_chunk(pos + Vector3(0, 0.9, 0), tg, w * 0.75)
			if t > w + 0.4:
				_end_attack()
		"ridge":
			var w := _wind(0.95)
			if t >= w and not _atk_data.has("ridge"):
				_atk_data.ridge = true
				_clear_tele()
				var n := MeshInstance3D.new()
				n.mesh = _hump_half(-1.2, 1.2, 1.0, 0.0)
				var n2 := MeshInstance3D.new()
				n2.mesh = _hump_half(-1.2, 1.2, -1.0, 0.0)
				n.add_child(n2)
				n.material_override = mat
				n2.material_override = mat
				Game.main.add_child(n)
				ridges.append({"node": n, "a": _atk_data.a, "b": _atk_data.b, "d": _atk_data.d, "s": 0.0, "hit": false})
				Sfx.play("bump_launch", _atk_data.a, 1.0, 0.8)
			if t > w + 1.4:
				_end_attack()
		"slam":
			var w := _wind(1.05)
			if t >= w and not _atk_data.has("hit"):
				_atk_data.hit = true
				_clear_tele()
				Sfx.play("bump_slam", pos, 1.0)
				Sfx.play("shockwave", pos, 0.8)
				if Game.cam:
					Game.cam.shake(0.7)
				for i in 14:
					Game.fx.burst("asphalt", pos + Vector3(randf_range(-4, 4), 0.2, randf_range(-4, 4)), 3)
				Game.fx.burst("dust", pos + Vector3(0, 0.3, 0), 24)
				var rel := me - pos
				rel.y = 0
				if rel.length() < 4.0 * size_k and _grounded(p):
					_hit_player(24.0, pos, rel.normalized() * 10.0, 3.5)
				if phase >= 2:
					_spawn_ring()
			if t > w + 0.5:
				_end_attack(2.8 if phase == 1 else (2.3 if phase == 2 else 1.8))
		"potholes":
			var w := _wind(1.25)
			if t >= w and not _atk_data.has("done"):
				_atk_data.done = true
				_clear_tele()
				Sfx.play("bump_slam", pos, 0.8, 1.3)
				for h in _atk_data.holes:
					_spawn_hole(h)
			if t > w + 0.4:
				_end_attack()
		"traffic":
			_run_traffic(dt, t)
		"wave":
			_run_wave(dt, t)

# ---- launched asphalt chunks
func _throw_chunk(from: Vector3, to: Vector3, flight: float) -> void:
	var n := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(randf_range(0.5, 0.8), randf_range(0.25, 0.4), randf_range(0.45, 0.7))
	n.mesh = bm
	n.material_override = mat
	Game.main.add_child(n)
	n.global_position = from
	chunks.append({"node": n, "a": from, "b": to, "t": 0.0, "dur": flight, "spin": Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)), "landed": false, "life": 4.0})

func _update_projectiles(dt: float) -> void:
	var p := _player()
	var keep := []
	for c in chunks:
		var n: MeshInstance3D = c.node
		if not c.landed:
			c.t += dt
			var k: float = clampf(c.t / c.dur, 0, 1)
			var pp: Vector3 = c.a.lerp(c.b, k)
			pp.y = lerpf(c.a.y, c.b.y + 0.2, k) + sin(k * PI) * 7.0
			n.global_position = pp
			n.rotation += c.spin * dt
			if k >= 1.0:
				c.landed = true
				Sfx.play("bump_land", c.b, 0.9)
				Game.fx.burst("asphalt", c.b + Vector3(0, 0.2, 0), 12)
				Game.fx.burst("dust", c.b + Vector3(0, 0.2, 0), 8)
				if Game.cam:
					Game.cam.shake(0.15)
				var q := p.global_position
				if not p.in_vehicle and Vector2(q.x - c.b.x, q.z - c.b.z).length() < 1.9 and q.y < 2.0:
					_hit_player(16.0, c.b, (q - c.b).normalized() * 6.0)
		else:
			c.life -= dt
			if c.life < 1.0:
				n.global_position.y -= dt * 0.4
		if c.life > 0.0:
			keep.append(c)
		else:
			n.queue_free()
	chunks = keep
	# travelling ridges
	var rk := []
	for r in ridges:
		r.s += dt * (22.0 if phase < 3 else 27.0)
		var L: float = Vector2(r.b.x - r.a.x, r.b.z - r.a.z).length()
		var at: Vector3 = r.a + r.d * r.s
		var n: MeshInstance3D = r.node
		n.global_position = at
		n.rotation.y = atan2(r.d.x, r.d.z) + PI / 2
		n.scale = Vector3(1.0, 1.4 * sin(clampf(r.s / L, 0, 1) * PI) + 0.3, 1.2)
		if randf() < 0.5:
			Game.fx.burst("asphalt", at + Vector3(0, 0.2, 0), 2)
		var q := p.global_position
		var rel := q - at
		rel.y = 0
		var along: float = rel.dot(r.d)
		var side: float = (rel - r.d * along).length()
		if not r.hit and absf(along) < 1.1 and side < 1.3 and _grounded(p) and not p.in_vehicle:
			r.hit = true
			_hit_player(18.0, at, r.d * 6.0, 7.5)
			Sfx.play("bump_launch", q, 0.9, 1.2)
		if r.s < L:
			rk.append(r)
		else:
			n.queue_free()
	ridges = rk
	# shockwave rings (jump over them)
	var gk := []
	for r in rings:
		r.r += dt * 11.0
		var n: MeshInstance3D = r.node
		n.scale = Vector3(r.r, 1.0, r.r)
		var q := p.global_position
		var d := Vector2(q.x - r.c.x, q.z - r.c.z).length()
		if not r.hit and absf(d - r.r) < 0.75 and _grounded(p) and not p.in_vehicle and _in_arena(q):
			r.hit = true
			_hit_player(16.0, r.c, (q - r.c).normalized() * 7.0, 5.0)
		(n.material_override as StandardMaterial3D).albedo_color.a = clampf(1.0 - r.r / 26.0, 0, 1)
		if r.r < 26.0:
			gk.append(r)
		else:
			n.queue_free()
	rings = gk

func _spawn_ring() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 64
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		# a low wedge: inner edge on the ground, crest at r = 1, outer edge back down
		var prof := [[0.94, 0.0], [1.0, 0.55], [1.04, 0.0]]
		for k in 2:
			var p0: Array = prof[k]
			var p1: Array = prof[k + 1]
			var q := [Vector3(cos(a0) * p0[0], p0[1], sin(a0) * p0[0]), Vector3(cos(a1) * p0[0], p0[1], sin(a1) * p0[0]),
				Vector3(cos(a1) * p1[0], p1[1], sin(a1) * p1[0]), Vector3(cos(a0) * p1[0], p1[1], sin(a0) * p1[0])]
			for v in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.add_vertex(q[v])
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1.0, 0.45, 0.12, 1.0)
	rm.emission_enabled = true
	rm.emission = Color(1.0, 0.35, 0.08)
	rm.emission_energy_multiplier = 2.5
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	n.material_override = rm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.main.add_child(n)
	n.global_position = Vector3(pos.x, 0.03, pos.z)
	n.scale = Vector3(1, 1, 1)
	rings.append({"node": n, "c": Vector3(pos.x, 0, pos.z), "r": 1.0, "hit": false})
	if Game.hud and stats.attacks.get("slam", 0) <= 3:
		Game.hud.toast("Shockwave — JUMP over it (Space)!", "warn", 2.5)

# ---- potholes (road changes)
func _spawn_hole(at: Vector3) -> void:
	var g := Node3D.new()
	Game.main.add_child(g)
	g.global_position = Vector3(at.x, 0.0, at.z)
	var dm := U.mat(Color("#070707"), 0.95)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.5
	disc.bottom_radius = 1.2
	disc.height = 0.04
	disc.radial_segments = 20
	U.mesh_node(disc, dm, Vector3(0, 0.035, 0), g, false)
	for k in 10:
		var a := TAU * k / 10.0 + randf() * 0.3
		var ch := U.mesh_node(U.box(randf_range(0.3, 0.5), randf_range(0.08, 0.16), randf_range(0.2, 0.35)), mat, Vector3(cos(a) * 1.6, 0.06, sin(a) * 1.6), g)
		ch.rotation = Vector3(randf_range(-0.4, 0.4), -a, randf_range(-0.3, 0.3))
	Game.fx.burst("asphalt", g.global_position + Vector3(0, 0.3, 0), 14)
	holes.append({"node": g, "p": g.global_position, "t": 14.0, "cd": 0.0})

func _update_holes(dt: float) -> void:
	var p := _player()
	var keep := []
	for h in holes:
		h.t -= dt
		h.cd -= dt
		var q := p.global_position
		if h.cd <= 0.0 and not p.in_vehicle and Vector2(q.x - h.p.x, q.z - h.p.z).length() < 1.45 and _grounded(p):
			h.cd = 1.2
			_hit_player(9.0, h.p, Vector3.ZERO, 3.0)
		if h.t < 1.0:
			h.node.position.y = -0.2 * (1.0 - h.t)
		if h.t > 0.0:
			keep.append(h)
		else:
			h.node.queue_free()
	holes = keep

# ---- traffic chaos: a car hits the bump, launches and crashes into a tyre stack
func _run_traffic(dt: float, t: float) -> void:
	var d := _atk_data
	match int(d.stage):
		0:
			# lurch into the lane, lying across it like a real speed bump
			var blk: Vector3 = d.block
			var rel := blk - pos
			rel.y = 0
			if rel.length() > 0.3:
				pos += rel.normalized() * minf(rel.length(), 7.0 * dt)
			yaw += U.ang_diff(yaw, PI / 2) * minf(1.0, dt * 3.0)
			if (rel.length() <= 0.3 and absf(U.ang_diff(yaw, PI / 2)) < 0.08) or t > 5.0:
				pos = Vector3(blk.x, 0, blk.z)
				yaw = PI / 2
				d.stage = 1
				d.t1 = t
				_tele.append(Telegraph.strip(Game.main, Vector3(C.x + 26, 0, d.lz), Vector3(C.x - 18.5, 0, d.lz), 2.8, 1.8, Color(1.0, 0.55, 0.05)))
				Sfx.play("horn", Vector3(C.x + 30, 1, C.z), 1.0)
				var col: Color = U.pick([Color("#c9ccd1"), Color("#1e2b4a"), Color("#f2f2ee"), Color("#7a1b1b"), Color("#2f3a33")])
				var car := CarModel.make(col, U.pick(["sedan", "suv", "hatch", "taxi"]))
				car.collision_layer = 0
				car.collision_mask = 0
				Game.main.add_child(car)
				car.global_position = Vector3(C.x + 48, 0, C.z)
				car.rotation.y = -PI / 2
				cars.append({"node": car, "x": C.x + 48.0, "z": C.z, "y": 0.0, "lz": d.lz, "v": 20.0, "vy": 0.0, "stage": "drive", "spin": Vector3.ZERO, "t": 0.0, "hit_p": false})
				d.car = cars[-1]
		1:
			var car: Dictionary = d.car
			if car.stage == "wreck" or car.stage == "gone":
				if not d.has("ended"):
					d.ended = true
					_end_attack(4.2 if car.get("hit_boss", false) else 0.0)

func _update_cars(dt: float) -> void:
	var p := _player()
	for c in cars:
		var n: Node3D = c.node
		if not is_instance_valid(n):
			continue
		c.t += dt
		match c.stage:
			"drive":
				c.x -= c.v * dt
				# swing from the gate (centre line) into the chosen lane
				var k := clampf((C.x + 26.0 - c.x) / 8.0, 0.0, 1.0)
				var tz: float = lerpf(C.z, c.lz, k * k * (3.0 - 2.0 * k))
				var dz: float = tz - c.z
				c.z = tz
				n.rotation.y = -PI / 2 + atan2(dz, c.v * dt) * 0.8
				if c.t > 0.3 and c.t - dt <= 0.3:
					Sfx.play("tire_screech", n.global_position, 0.8)
				# reaches the bump (if the boss is lying in the lane) → launch
				var hit_boss := state == "fight" and absf(c.z - pos.z) < SEGS * SEG_L / 2 * size_k and absf(c.x - pos.x) < 1.6 and sink < 0.3
				if hit_boss:
					c.stage = "air"
					c.vy = 7.0
					c.v = 15.0
					c.spin = Vector3(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5), randf_range(2.0, 4.0) * U.pick([-1.0, 1.0]))
					c.hit_boss = true
					stats.car_hits = int(stats.car_hits) + 1
					Sfx.play("crash", n.global_position, 1.0)
					Sfx.play("bump_launch", n.global_position, 1.0)
					Game.fx.burst("asphalt", n.global_position + Vector3(0, 0.5, 0), 20)
					Game.fx.burst("spark", n.global_position + Vector3(0, 0.5, 0), 14)
					damage(150.0)
					_hurt_flash = 1.0
					if Game.cam:
						Game.cam.shake(0.5)
				elif c.x < C.x - 18.0:
					_crash(c)
			"air":
				c.x -= c.v * dt
				c.vy -= 16.0 * dt
				c.y += c.vy * dt
				n.rotation += c.spin * dt
				if c.y <= 0.0 and c.vy < 0:
					c.y = 0.0
					if c.vy < -2.5:
						# heavy landing: one bounce, then it slides on its roof/side towards the stacks
						c.vy = -c.vy * 0.25
						c.v = maxf(9.0, c.v * 0.8)
						c.spin *= 0.5
						Sfx.play("crash", n.global_position, 0.8, 1.2)
						Game.fx.burst("spark", n.global_position, 10)
					else:
						c.vy = 0.0
						c.stage = "slide"
						c.spin = Vector3.ZERO
				if c.x < C.x - 18.0:
					_crash(c)
			"slide":
				c.v = maxf(7.0, c.v - 6.0 * dt)
				c.x -= c.v * dt
				if randf() < 0.5:
					Game.fx.burst("spark", n.global_position + Vector3(0, 0.1, 0), 2)
				if c.x < C.x - 18.0:
					_crash(c)
			"wreck":
				c.smoke_t = c.get("smoke_t", 0.0) - dt
				if c.smoke_t <= 0.0:
					c.smoke_t = 0.25
					Game.fx.burst("dust", n.global_position + Vector3(0, 1.0, 0), 2)
		if c.stage in ["drive", "air", "slide"]:
			n.global_position = Vector3(c.x, c.y, c.z)
			CarModel.spin_wheels(n, c.v * dt)
			# the car itself is deadly while it moves
			var q := p.global_position
			if not c.hit_p and not p.in_vehicle and absf(q.x - c.x) < 2.4 and absf(q.z - c.z) < 1.2 and q.y < c.y + 1.6:
				c.hit_p = true
				_hit_player(30.0, n.global_position, Vector3(-c.v * 0.6, 0, signf(q.z - c.z + 0.01) * 6.0), 4.0)

func _crash(c: Dictionary) -> void:
	var n: Node3D = c.node
	c.stage = "wreck"
	c.x = C.x - 18.0
	n.global_position = Vector3(c.x, 0.05, c.z)
	n.rotation = Vector3(randf_range(-0.15, 0.15), -PI / 2 + randf_range(-0.6, 0.6), randf_range(-0.2, 0.2))
	Sfx.play("crash", n.global_position, 1.0)
	Sfx.play("shockwave", n.global_position, 0.8)
	Game.fx.burst("spark", n.global_position + Vector3(0, 0.6, 0), 24)
	Game.fx.burst("dust", n.global_position + Vector3(0, 0.6, 0), 20)
	Game.fx.burst("concrete", n.global_position + Vector3(0, 0.9, 0), 12)
	if Game.cam:
		Game.cam.shake(0.45)
	var q := _player().global_position
	var rel := q - n.global_position
	rel.y = 0
	if rel.length() < 4.0:
		_hit_player(15.0, n.global_position, rel.normalized() * 8.0, 3.0)
	wrecks.append(n)
	_tele.append(Telegraph.disc(Game.main, n.global_position, 4.0, 0.05, Color(1.0, 0.6, 0.1)))

# ---- the Rolling Wave (phase 3 signature): the bump dives under the asphalt and sweeps the whole arena
func _run_wave(dt: float, t: float) -> void:
	var d := _atk_data
	match int(d.stage):
		0:
			sink = minf(1.4, sink + dt * 1.6)
			if sink >= 1.4:
				d.stage = 1
				d.t1 = t
				d.gap = randf_range(-14.0, 14.0)
				d.dir = U.pick([-1.0, 1.0]) if not d.has("dir") else -float(d.dir)
				var z0: float = C.z - HALF * d.dir
				var z1: float = C.z + HALF * d.dir
				var gl: float = d.gap - 2.8
				var gr: float = d.gap + 2.8
				if gl > -HALF:
					_tele.append(Telegraph.strip(Game.main, Vector3(C.x + (-HALF + gl) / 2, 0, z0), Vector3(C.x + (-HALF + gl) / 2, 0, z1), gl + HALF, 1.7))
				if gr < HALF:
					_tele.append(Telegraph.strip(Game.main, Vector3(C.x + (HALF + gr) / 2, 0, z0), Vector3(C.x + (HALF + gr) / 2, 0, z1), HALF - gr, 1.7))
				_tele.append(Telegraph.strip(Game.main, Vector3(C.x + d.gap, 0, z0), Vector3(C.x + d.gap, 0, z1), 5.6, 1.7, Color(0.2, 1.0, 0.4)))
				Sfx.play("telegraph", _me(), 0.9, 0.7)
				if Game.hud and not d.has("told"):
					d.told = true
					Game.hud.toast("ROLLING WAVE — get into the green gap!", "danger", 3)
		1:
			if t - d.t1 >= 1.7:
				_clear_tele()
				d.stage = 2
				d.wz = C.z - HALF * d.dir
				var w := Node3D.new()
				Game.main.add_child(w)
				for side in [[-HALF, d.gap - 2.8], [d.gap + 2.8, HALF]]:
					var len: float = side[1] - side[0]
					if len <= 0.2:
						continue
					for s2 in [1.0, -1.0]:
						var mi := MeshInstance3D.new()
						mi.mesh = _hump_half(side[0], side[1], s2, 0.0)
						mi.material_override = mat
						w.add_child(mi)
				w.scale = Vector3(1.0, 2.2, 1.6)
				w.global_position = Vector3(C.x, 0, d.wz)
				d.wave = w
				d.hit = false
				Sfx.play("bump_roar", Vector3(C.x, 1, d.wz), 1.0, 0.7)
				Sfx.play("shockwave", Vector3(C.x, 1, d.wz), 1.0)
		2:
			d.wz = float(d.wz) + float(d.dir) * 10.5 * dt
			var w: Node3D = d.wave
			w.global_position = Vector3(C.x, 0, d.wz)
			if randf() < 0.7:
				Game.fx.burst("asphalt", Vector3(C.x + randf_range(-HALF, HALF), 0.3, d.wz), 2)
			var p := _player()
			var q := p.global_position
			var in_gap := absf(q.x - (C.x + d.gap)) < 2.8
			if not d.hit and absf(q.z - d.wz) < 1.3 and not in_gap and _in_arena(q) and not p.in_vehicle and q.y < 1.6:
				d.hit = true
				_hit_player(32.0, Vector3(q.x, 0, d.wz - d.dir), Vector3(0, 0, d.dir * 9.0), 7.0)
			if absf(d.wz - C.z) > HALF + 1.0:
				w.queue_free()
				d.n = int(d.n) - 1
				if d.n > 0:
					d.stage = 0
				else:
					d.stage = 3
					pos = C
		3:
			sink = maxf(0.0, sink - dt * 1.4)
			if sink <= 0.0:
				Sfx.play("bump_slam", pos, 1.0)
				_end_attack(5.0)

# ---- death
func _run_death(dt: float) -> void:
	var t := st_t
	if t < 1.8:
		if randf() < dt * 12:
			Game.fx.burst("asphalt", pos + Vector3(randf_range(-3.5, 3.5), 0.6, randf_range(-1, 1)).rotated(Vector3.UP, yaw), 4)
		if Game.cam and randf() < dt * 5:
			Game.cam.shake(0.2)
	elif not _atk_data.has("burst"):
		_atk_data.burst = true
		Sfx.play("bump_slam", pos, 1.0, 0.8)
		Sfx.play("crash", pos, 0.8, 0.7)
		Sfx.play("boss_win", null, 0.9)
		if Game.cam:
			Game.cam.shake(1.0)
		# the segments break apart and tumble
		for s in segs:
			var piv: Node3D = s.piv
			var gt := piv.global_transform
			body.remove_child(piv)
			Game.main.add_child(piv)
			piv.global_transform = gt
			var out := (gt.origin - pos)
			out.y = 0
			pieces.append({"node": piv, "v": out.normalized() * randf_range(2.0, 4.5) + Vector3(0, randf_range(4.0, 7.0), 0), "w": Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4)), "rest": false})
		for i in 30:
			Game.fx.burst("asphalt", pos + Vector3(randf_range(-4, 4), 0.5, randf_range(-1.5, 1.5)).rotated(Vector3.UP, yaw), 3)
		Game.fx.burst("dust", pos + Vector3(0, 0.5, 0), 40)
		core.visible = false
		U.light_e(core_light, 0.0)
		lip.get_parent().visible = false
		_set_state("dead")
		_reward()
	_update_pieces(dt)

## Story finale: the death throes in place, the bump sags flat and goes dark; then Cinematic Three.
## The bounty is paid without the victory title card (the ending is the finale's to show).
func _run_slain(dt: float) -> void:
	var t := st_t
	sink = maxf(0.0, sink - dt)
	if t < 1.8:
		if randf() < dt * 12:
			Game.fx.burst("asphalt", pos + Vector3(randf_range(-3.5, 3.5), 0.6, randf_range(-1, 1)).rotated(Vector3.UP, yaw), 4)
		if Game.cam and randf() < dt * 5:
			Game.cam.shake(0.2)
	elif not _atk_data.has("slumped"):
		_atk_data.slumped = true
		Sfx.play("bump_slam", pos, 1.0, 0.7)
		Game.fx.burst("dust", pos + Vector3(0, 0.4, 0), 30)
		if Game.cam:
			Game.cam.shake(0.6)
		Game.S.money = int(Game.S.money) + REWARD_MONEY
		Game.add_xp(REWARD_XP)
		if Game.combat_hud:
			Game.combat_hud.hide_boss()
		Game.changed()
	if t > 2.6 and not slain_fired:
		slain_fired = true
		if on_slain.is_valid():
			on_slain.call(self)

## the dead bump's crest height and half width (metres) as it lies now, for the bus
func profile() -> Dictionary:
	var h := 0.0
	for sg in segs:
		h += (sg.piv as Node3D).scale.y
	h /= segs.size()
	return {"h": HH * size_k * h, "w": HW * size_k, "len": SEGS * SEG_L * size_k}

func _update_pieces(dt: float) -> void:
	for pc in pieces:
		if pc.rest:
			continue
		var n: Node3D = pc.node
		pc.v.y -= 16.0 * dt
		n.global_position += pc.v * dt
		n.rotation += pc.w * dt
		if n.global_position.y < 0.0:
			n.global_position.y = 0.0
			pc.v *= Vector3(0.4, -0.3, 0.4)
			pc.w *= 0.4
			if pc.v.length() < 0.8:
				pc.rest = true
				n.rotation.x = 0.0
				n.rotation.z = randf_range(-0.3, 0.3)

func _reward() -> void:
	Game.S.money = int(Game.S.money) + REWARD_MONEY
	var up := Game.add_xp(REWARD_XP)
	if Game.combat_hud:
		Game.combat_hud.hide_boss()
		Game.combat_hud.title_card("انتصار", "Speed bump flattened", I18n.t("Bounty {m} · +{x} XP", {"m": U.money(REWARD_MONEY), "x": REWARD_XP}), 4.0)
	if Game.hud:
		Game.hud.toast(I18n.t("{n} defeated! Bounty +{m}, +{x} XP", {"n": NAME_AR, "m": U.money(REWARD_MONEY), "x": REWARD_XP}), "ok", 6)
		if up:
			Game.hud.toast(I18n.t("Level up! You are now level {n}.", {"n": Game.S.level}), "ok", 4)
	Game.changed()

func cleanup() -> void:
	_cancel_attack()
	for arr in [chunks, holes]:
		for c in arr:
			if is_instance_valid(c.node):
				c.node.queue_free()
	for c in cars:
		if is_instance_valid(c.node):
			c.node.queue_free()
	for pc in pieces:
		if is_instance_valid(pc.node):
			pc.node.queue_free()
	if Game.combat_hud:
		Game.combat_hud.hide_boss()
		Game.combat_hud.letterbox = 0.0
	if state == "intro" or state == "fight" or state == "transition":
		Sfx.music("", 0.0)
	if Game.cam and state == "intro":
		Game.cam.free_cam = null
		_player().controls = true
	queue_free()

# ------------------------------------------------------------------ animation
func _animate(dt: float) -> void:
	if state == "dead" or state == "dormant":
		return
	var tt := Game.time
	var slain := state == "slain"
	var limp := clampf((st_t - 1.8) / 0.8, 0.0, 1.0) if slain else 0.0
	size_k = U.damp(size_k, BASE * (SLAIN_SIZE if slain and limp > 0.0 else (1.25 if phase == 3 else 1.0)), 2.0, dt)
	body.scale = Vector3.ONE * size_k
	body.global_position = Vector3(pos.x, -sink * HH * 1.6 * size_k, pos.z)
	body.rotation.y = yaw
	var opening := open_t > 0.0 and state == "fight"
	open_k = U.damp(open_k, 1.0 if opening else 0.0, 6.0, dt)
	var rage := 1.0 if phase == 3 else (0.35 if phase == 2 else 0.0)
	if slain:
		rage = 0.0
	mat.set_shader_parameter("rage", rage)
	mat.set_shader_parameter("hurt", _hurt_flash)
	# segment wave: a travelling undulation when crawling, rearing for the slam, trembling while telegraphing
	var crawling := state == "fight" and _atk == "" and not opening
	for i in segs.size():
		var s: Dictionary = segs[i]
		var piv: Node3D = s.piv
		var u := float(i) / (SEGS - 1)
		var h := 1.0 + 0.12 * sin(tt * 2.0 + i * 0.9)
		var lift := 0.0
		if crawling:
			h += 0.25 * maxf(0.0, sin(tt * 6.0 - i * 1.1))
			lift = 0.05 * maxf(0.0, sin(tt * 6.0 - i * 1.1))
		if _atk == "slam":
			var w := clampf(_atk_t / _wind(1.05), 0, 1)
			if _atk_t < _wind(1.05):
				h += 0.9 * w * sin(u * PI)
				lift = 0.5 * w * sin(u * PI)
			else:
				h = maxf(0.6, h - 0.4)
		if _atk == "launch" or _atk == "potholes" or (_atk == "ridge" and not _atk_data.has("ridge")):
			h += 0.08 * sin(tt * 40.0 + i)
		if state == "dying" or (slain and limp <= 0.0):
			h = 1.0 + 0.25 * sin(tt * 30.0 + i * 2.0)
		elif slain:
			h = lerpf(1.0, SLAIN_H, limp)
			lift = 0.0
		if state == "transition":
			h += 0.5 * sin(tt * 14.0 + i)
		piv.scale = Vector3(1, maxf(0.3, h), 1)
		piv.position.y = lift
		# back plates hinge open over the core during an opening
		var middle := i >= 2 and i <= 4
		var back: Node3D = s.back
		back.rotation.x = -1.9 * open_k if middle else -0.25 * open_k
		var front: Node3D = s.front
		front.rotation.x = 0.0
		(s.stud as MeshInstance3D).material_override.emission_energy_multiplier = 1.5 + 2.0 * maxf(0.0, sin(tt * 3.0 - i * 0.8))
	core.position.y = 0.12 + 0.35 * open_k
	U.light_e(core_light, 3.0 * open_k + rage * 0.6)
	(core.material_override as StandardMaterial3D).emission_energy_multiplier = 3.0 + 3.0 * open_k * (0.7 + 0.3 * sin(tt * 10.0))
	# mouth and eyes
	var jaw := 0.15 + 0.1 * sin(tt * 1.3)
	if _atk != "" or state == "transition":
		jaw = 0.7
	if slain:
		jaw = 0.75 if limp <= 0.0 else 0.45
	if opening:
		jaw = 0.05
	lip.rotation.x = lerpf(lip.rotation.x, jaw, minf(1.0, dt * 8.0))
	for e in eyes:
		var em: StandardMaterial3D = e.mat
		em.emission = Color("#fff6c0").lerp(Color("#ff3a12"), rage)
		em.emission_energy_multiplier = (1.0 if opening else 5.0) * (1.0 + 0.4 * rage)
		U.light_e(e.light, 0.3 if opening else 1.2)
		if slain:
			em.emission_energy_multiplier = 5.0 * (1.0 - limp) + 0.05
			U.light_e(e.light, 1.2 * (1.0 - limp))
	if slain:
		U.light_e(core_light, 0.0)
		(core.material_override as StandardMaterial3D).emission_energy_multiplier = 3.0 * (1.0 - limp)
		for sg in segs:
			(sg.stud as MeshInstance3D).material_override.emission_energy_multiplier = 1.5 * (1.0 - limp)
class_name Truck
extends CharacterBody3D
## Riyadh Municipality maintenance pickup (Unit 07): model, arcade driving physics with weight transfer
## and handbrake slides, collisions, headlights / beacon, engine audio, and the cargo shown in the bed.

var yaw := PI
var v := 0.0          # forward speed m/s
var vl := 0.0         # lateral slip
var steer := 0.0
var occupied := false
var beacon := true
var lights := false
var rpm := 0.0
var pitch_v := 0.0
var roll_v := 0.0
# visual suspension (spring-damper on the body): heave (m), pitch / roll (rad) and their rates
var heave := 0.0
var heave_r := 0.0
var pitch_r := 0.0
var roll_r := 0.0
var _v_prev := 0.0
var _vy_prev := 0.0
var _ax := 0.0
var susp_peak := {"pitch_min": 0.0, "pitch_max": 0.0, "roll_min": 0.0, "roll_max": 0.0}   # read by the autotest
const SUSP_PITCH_HZ := 1.5
const SUSP_ROLL_HZ := 1.3
const SUSP_HEAVE_HZ := 1.8
const SUSP_ZETA := 0.45
var crash_cd := 0.0
var towing := false
var parked_at_site := false
var controls := true
var body: Node3D
var wheels := []
var cargo: Node3D
var heads := []
var head_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D
var beacon_mats := []
var beacon_light: OmniLight3D
var _thr := 0.0
var _brk := 0.0

func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 4
	collision_mask = 1 | 2 | 16
	wall_min_slide_angle = deg_to_rad(5)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.15, 1.45, 5.7)
	cs.shape = sh
	cs.position = Vector3(0, 1.05, 0.1)
	add_child(cs)
	_build_model()
	refresh_cargo()

func _bx(w: float, h: float, d: float, m: Material, x: float, y: float, z: float, p: Node3D = null) -> MeshInstance3D:
	return U.mesh_node(U.box(w, h, d), m, Vector3(x, y, z), p if p else body)

func _build_model() -> void:
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	var white := U.mat(Color("#f6f6f2"), 0.25, 0.15)
	white.clearcoat_enabled = true
	white.clearcoat = 0.6
	var glass := U.mat(Color("#1a2630"), 0.05, 0.6)
	var dark := U.mat(Color("#2a2c2f"), 0.6)
	var green := U.mat(Color("#0f7a4a"), 0.4)
	var yellow := U.mat(Color("#f2b01e"), 0.4)
	var chrome := U.mat(Color("#cfd4d8"), 0.15, 0.9)
	_bx(2.0, 0.35, 5.3, dark, 0, 0.55, 0)
	_bx(2.1, 0.95, 2.1, white, 0, 1.22, 0.95)
	_bx(2.08, 0.55, 1.35, white, 0, 0.98, 2.35)
	_bx(2.0, 0.12, 1.25, white, 0, 1.28, 2.33).rotation.x = -0.06
	_bx(2.14, 0.24, 0.35, dark, 0, 0.75, 3.02)
	_bx(1.5, 0.3, 0.06, chrome, 0, 1.0, 3.04)
	var ws := _bx(1.9, 0.66, 0.06, glass, 0, 1.58, 1.98)
	ws.rotation.x = -0.38
	_bx(2.12, 0.48, 1.45, glass, 0, 1.47, 0.85)
	_bx(2.14, 0.08, 2.1, white, 0, 1.74, 0.95)
	_bx(1.6, 0.42, 0.06, glass, 0, 1.46, -0.12)
	for s in [-1, 1]:
		_bx(0.22, 0.14, 0.06, dark, s * 1.16, 1.5, 1.85)  # mirrors
		_bx(0.04, 0.5, 2.0, green, s * 1.065, 0.98, 0.9)    # door stripe
		_bx(0.04, 0.1, 5.0, yellow, s * 1.07, 0.7, 0.2)
	# bed
	_bx(2.1, 0.1, 2.8, dark, 0, 0.8, -1.5)
	_bx(0.08, 0.55, 2.8, white, 1.03, 1.05, -1.5)
	_bx(0.08, 0.55, 2.8, white, -1.03, 1.05, -1.5)
	_bx(0.09, 0.14, 2.8, green, 1.04, 1.25, -1.5)
	_bx(0.09, 0.14, 2.8, green, -1.04, 1.25, -1.5)
	_bx(2.1, 0.55, 0.08, white, 0, 1.05, -2.9)
	_bx(2.1, 0.1, 0.1, green, 0, 1.34, -2.9)
	# headache rack + light bar
	_bx(2.0, 0.08, 0.08, dark, 0, 1.97, -0.15)
	_bx(0.08, 0.9, 0.08, dark, 0.95, 1.52, -0.15)
	_bx(0.08, 0.9, 0.08, dark, -0.95, 1.52, -0.15)
	_bx(1.9, 0.05, 0.3, dark, 0, 1.79, 0.6)
	for i in 4:
		var m := U.emissive(Color("#ffa21a"), 0.0)
		m.albedo_color = Color("#553300")
		beacon_mats.append(m)
		_bx(0.38, 0.14, 0.24, m, -0.66 + i * 0.44, 1.86, 0.6)
	beacon_light = OmniLight3D.new()
	beacon_light.light_color = Color("#ffa21a")
	beacon_light.omni_range = 9
	beacon_light.light_energy = 0
	beacon_light.position = Vector3(0, 2.2, 0.6)
	body.add_child(beacon_light)
	# lights
	head_mat = U.emissive(Color("#fffbe8"), 0.0)
	tail_mat = U.emissive(Color("#ff2020"), 0.3)
	tail_mat.albedo_color = Color("#661010")
	for s in [-1, 1]:
		_bx(0.42, 0.18, 0.05, head_mat, s * 0.72, 1.08, 3.03)
		_bx(0.18, 0.3, 0.05, tail_mat, s * 0.92, 1.0, -2.95)
		var sp := SpotLight3D.new()
		sp.light_color = Color("#fff4dc")
		sp.spot_range = 60
		sp.spot_angle = 30
		sp.spot_attenuation = 1.0
		sp.light_energy = 0
		sp.shadow_enabled = s < 0
		sp.position = Vector3(s * 0.7, 1.1, 3.1)
		sp.rotation = Vector3(-0.08, PI, 0)
		body.add_child(sp)
		heads.append(sp)
	# livery: Arabic + English municipal text on doors and bed sides
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	for s in [-1, 1]:
		for spec in [[0.9, 1.35, "أمانة الرياض", 44, Color("#0f7a4a")], [0.9, 1.12, "RIYADH MUNICIPALITY · ROAD MAINTENANCE", 16, Color("#2a2c2f")], [-1.5, 1.06, "صيانة الطرق · 940", 30, Color.WHITE], [0.9, 0.98, "UNIT 07", 18, Color.WHITE]]:
			var l := Label3D.new()
			l.font = font
			l.text = spec[2]
			l.font_size = spec[3]
			l.pixel_size = 0.004
			l.modulate = spec[4]
			l.outline_size = 0
			l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
			l.position = Vector3(s * 1.092, spec[1], spec[0])
			l.rotation.y = s * PI / 2
			body.add_child(l)
	var plate := Label3D.new()
	plate.font = font
	plate.text = "ح ف ر  7007"
	plate.font_size = 40
	plate.pixel_size = 0.0035
	plate.modulate = Color.BLACK
	plate.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	plate.position = Vector3(0, 0.78, -2.98)
	plate.rotation.y = PI
	body.add_child(plate)
	_bx(0.5, 0.13, 0.02, U.mat(Color.WHITE, 0.4), 0, 0.78, -2.965)
	# wheels
	var tire := U.cyl(0.42, 0.42, 0.32, 20)
	var hub := U.cyl(0.24, 0.24, 0.34, 10)
	var tm := U.mat(Color("#161616"), 0.9)
	var hm := U.mat(Color("#b8bcc0"), 0.25, 0.8)
	for w in [[0.98, 1.95, true], [-0.98, 1.95, true], [0.98, -1.75, false], [-0.98, -1.75, false]]:
		var sg := Node3D.new()
		sg.position = Vector3(w[0], 0.42, w[1])
		add_child(sg)
		var spin := Node3D.new()
		sg.add_child(spin)
		var t := U.mesh_node(tire, tm, Vector3.ZERO, spin)
		t.rotation.z = PI / 2
		var h := U.mesh_node(hub, hm, Vector3.ZERO, spin)
		h.rotation.z = PI / 2
		wheels.append({"steer": sg, "spin": spin, "front": w[2]})
	cargo = Node3D.new()
	cargo.name = "Cargo"
	body.add_child(cargo)

func refresh_cargo() -> void:
	if cargo == null:
		return
	for c in cargo.get_children():
		c.queue_free()
	var S := Game.S
	var add := func(o: Node3D, p: Vector3, rot := Vector3.ZERO) -> void:
		o.position = p
		o.rotation = rot
		cargo.add_child(o)
	add.call(ToolModels.model("shovel"), Vector3(0.6, 2.0, -0.35), Vector3(0.25, 0, 0))
	add.call(ToolModels.model("pickaxe"), Vector3(-0.55, 1.9, -0.35), Vector3(0.25, 0, 0))
	if S.owned.has("jackhammer"):
		add.call(ToolModels.model("jackhammer"), Vector3(0, 1.6, -0.4))
	for i in 3:
		add.call(ToolModels.cone(), Vector3(0.65, 0.85 + i * 0.12, -2.55))
	var stack := func(n: int, color: Color, x0: float, z0: float, maxn: int) -> void:
		for i in mini(n, maxn):
			var c := i % 2
			var row := (i / 2) % 2
			var lay := i / 4
			add.call(ToolModels.bag(color), Vector3(x0 + (lay % 2) * 0.03, 0.86 + lay * 0.23, z0 - row * 0.42), Vector3(0, c * 0.08, 0))
	var st: Dictionary = S.stock
	stack.call(int(st.gravel), Color("#9a968e"), -0.55, -0.7, 8)
	stack.call(int(st.concrete), Color("#dedbd2"), -0.55, -1.75, 6)
	stack.call(int(st.asphalt), Color("#2b2c30"), 0.1, -0.7, 6)
	for i in mini(int(st.pipe), 4):
		var p := U.mesh_node(U.cyl(0.12, 0.12, 2.4, 12), U.mat(Color("#2a6fb5"), 0.5), Vector3(0.75 - (i % 2) * 0.26, 0.98 + (i / 2) * 0.24, -1.6), cargo)
		p.rotation.x = PI / 2
	for i in mini(int(st.timber), 4):
		U.mesh_node(U.box(0.16, 0.1, 2.5), U.mat(Color("#a87a4a"), 0.8), Vector3(0.2 + i * 0.18, 1.35, -1.55), cargo)
	for i in mini(int(st.cable), 3):
		U.mesh_node(U.box(0.3, 0.2, 0.3), U.mat(Color("#e05a1a"), 0.6), Vector3(0.1 + i * 0.32, 0.92, -2.5), cargo)

# ------------------------------------------------------------------ helpers
func world_pt(lx: float, lz: float) -> Vector3:
	var c := cos(yaw)
	var s := sin(yaw)
	return Vector3(global_position.x + lx * c + lz * s, 0, global_position.z - lx * s + lz * c)

func door_pos() -> Vector3: return world_pt(1.55, 0.9)
func rear_pos() -> Vector3: return world_pt(0, -3.4)
func speed_kmh() -> float: return absf(v) * 3.6

func place(p: Vector3, y_: float) -> void:
	yaw = y_
	v = 0
	vl = 0
	global_position = Vector3(p.x, Game.world.ground_height(p.x, p.z), p.z)
	rotation.y = yaw
	towing = false
	heave = 0.0
	heave_r = 0.0
	pitch_r = 0.0
	roll_r = 0.0
	_v_prev = 0.0
	_vy_prev = 0.0
	_ax = 0.0
	reset_physics_interpolation()

func exit_spot() -> Vector3:
	var space := get_world_3d().direct_space_state
	var sph := SphereShape3D.new()
	sph.radius = 0.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sph
	q.collision_mask = 1 | 4 | 16
	for c in [[1.9, 0.9], [-1.9, 0.9], [0, -3.9], [0, 4.3]]:
		var p := world_pt(c[0], c[1])
		q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, Game.world.ground_height(p.x, p.z) + 0.9, p.z))
		if space.intersect_shape(q, 1).is_empty() and Game.world.site_at(p.x, p.z, 0.3) == null:
			return p
	return world_pt(1.9, 0.9)

# ------------------------------------------------------------------ update
## Body on springs: the terrain sets the rest attitude, measured longitudinal acceleration pitches the
## body (squat under power, nose-dive under braking), lateral acceleration rolls it outwards in turns,
## and sudden changes of ride height (kerbs, ramps) kick the heave spring. Underdamped, so the body
## overshoots a little and settles, like a loaded municipal pickup.
func _suspension(dt: float, gf: float, gb: float, gl: float, gr: float, yaw_rate: float) -> void:
	dt = maxf(dt, 0.0001)
	var ax_raw := (v - _v_prev) / dt
	_v_prev = v
	_ax = lerpf(_ax, clampf(ax_raw, -20.0, 20.0), minf(1.0, dt * 12.0))
	var ay := v * yaw_rate
	var vy := velocity.y
	var az := clampf((vy - _vy_prev) / dt, -60.0, 60.0)
	_vy_prev = vy
	var pitch_t := -atan2(gf - gb, 3.8) + clampf(-_ax * 0.0035, -0.035, 0.045)
	var roll_t := atan2(gl - gr, 1.8) + clampf(ay * 0.006, -0.04, 0.04)
	var wp := TAU * SUSP_PITCH_HZ
	var wr := TAU * SUSP_ROLL_HZ
	var wh := TAU * SUSP_HEAVE_HZ
	pitch_r += (wp * wp * (pitch_t - pitch_v) - 2.0 * SUSP_ZETA * wp * pitch_r) * dt
	pitch_v += pitch_r * dt
	roll_r += (wr * wr * (roll_t - roll_v) - 2.0 * SUSP_ZETA * wr * roll_r) * dt
	roll_v += roll_r * dt
	heave_r += (-wh * wh * heave - 2.0 * SUSP_ZETA * wh * heave_r - az * 0.6) * dt
	heave = clampf(heave + heave_r * dt, -0.08, 0.08)
	body.rotation = Vector3(pitch_v, 0, roll_v)
	body.position.y = heave
	susp_peak.pitch_min = minf(susp_peak.pitch_min, pitch_v)
	susp_peak.pitch_max = maxf(susp_peak.pitch_max, pitch_v)
	susp_peak.roll_min = minf(susp_peak.roll_min, roll_v)
	susp_peak.roll_max = maxf(susp_peak.roll_max, roll_v)

func reset_susp_peak() -> void:
	susp_peak = {"pitch_min": pitch_v, "pitch_max": pitch_v, "roll_min": roll_v, "roll_max": roll_v}

func update(dt: float) -> void:
	crash_cd -= dt
	var S := Game.S
	var eng := 1.0 + 0.12 * int(S.upg.engine)
	var thr := 0.0
	var brk := 0.0
	var st_in := 0.0
	var hb := false
	if occupied and controls and not Game.ui_open:
		thr = Input.get_action_strength("move_forward")
		brk = Input.get_action_strength("move_back")
		st_in = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
		hb = Input.is_action_pressed("jump")
		if Input.is_action_just_pressed("lights"):
			lights = not lights
			Sfx.play("click", null, 0.4)
		if Input.is_action_just_pressed("beacon"):
			beacon = not beacon
			Sfx.play("click", null, 0.4)
		if Input.is_action_just_pressed("medkit"):
			Sfx.play("horn", global_position + Vector3(0, 1, 0), 0.9)
	_thr = thr
	_brk = brk
	var max_f := 21.0 * eng
	var max_r := 6.0
	var acc := 7.5 * eng
	if thr > 0:
		if v < -0.3:
			v += 16 * dt * thr
		else:
			v += acc * thr * (1.0 - maxf(0, v) / max_f) * dt
	if brk > 0:
		if v > 0.3:
			v -= 16 * dt * brk
		else:
			v -= 5 * brk * (1 + v / max_r) * dt
	if thr == 0 and brk == 0:
		v *= exp(-0.35 * dt)
	if hb:
		v *= exp(-1.8 * dt)
	if not occupied:
		v *= exp(-3 * dt)
	if absf(v) < 0.05 and thr == 0 and brk == 0:
		v = 0
	var max_steer := 0.6 / (1 + absf(v) * 0.07)
	steer = U.damp(steer, st_in * max_steer, 6, dt)
	var yaw_rate := (v / 3.7) * tan(steer)
	if hb:
		yaw_rate *= 1.5
		vl += v * yaw_rate * 0.25 * dt
	vl *= exp(-(1.5 if hb else 9.0) * dt)
	yaw += yaw_rate * dt
	var s := sin(yaw)
	var c := cos(yaw)
	var hv := Vector3(s * v + c * vl, 0, c * v - s * vl)
	# ground following (the body floats; height comes from the city's ground model)
	var f := world_pt(0, 1.9)
	var b := world_pt(0, -1.9)
	var l := world_pt(0.9, 0)
	var r := world_pt(-0.9, 0)
	var W = Game.world
	var gf: float = W.ground_height(f.x, f.z)
	var gb: float = W.ground_height(b.x, b.z)
	var gl: float = W.ground_height(l.x, l.z)
	var gr: float = W.ground_height(r.x, r.z)
	var gy: float = W.ground_height(global_position.x, global_position.z)
	var ty := maxf(gy, (gf + gb) / 2)
	var ny := U.damp(global_position.y, ty, 10, dt)
	velocity = hv
	velocity.y = (ny - global_position.y) / maxf(dt, 0.0001)
	rotation.y = yaw
	var pre := absf(v)
	move_and_slide()
	var hit := get_slide_collision_count() > 0
	if hit:
		var coll := get_slide_collision(0)
		var other = coll.get_collider()
		var tag := "wall"
		if other is AnimatableBody3D:
			tag = "car"
		elif other is Player:
			tag = "person"
		var n := coll.get_normal()
		var fwd := Vector3(s, 0, c)
		var head_on := absf(n.dot(fwd)) > 0.35
		if head_on:
			if pre > 3.5 and crash_cd < 0:
				crash_cd = 0.8
				Sfx.play("crash", global_position + Vector3(0, 1, 0), minf(1.0, pre / 12.0))
				if Game.cam:
					Game.cam.shake(minf(0.8, pre / 15.0))
				var limit := 11.0 if int(S.upg.bumper) > 0 else 5.5
				if pre > limit and Game.missions:
					Game.missions.event("crash", {"speed": pre, "tag": tag})
				if other is Player:
					other.hurt(minf(60.0, pre * 3.0), global_position, "car")
			v *= -0.25 if pre > 3.5 else 0.6
	_suspension(dt, gf, gb, gl, gr, yaw_rate)
	# fell into an open excavation?
	var site = W.site_at(global_position.x, global_position.z, -0.6)
	if site != null and site.surface - site.floor_y > 1 and not towing:
		towing = true
		if Game.main:
			Game.main.truck_in_pit(site)
	for w in wheels:
		w.spin.rotation.x += (v * dt) / 0.42
		if w.front:
			w.steer.rotation.y = steer
	# lights & beacon
	var night: float = Game.sky.night if Game.sky else 0.0
	var on := lights or night > 0.4
	var e := (3.2 if int(S.upg.lights) > 0 else 2.1) if on else 0.0
	for h in heads:
		h.light_energy = e
		h.spot_range = 90.0 if int(S.upg.lights) > 0 else 60.0
	head_mat.emission_energy_multiplier = 3.0 if on else 0.0
	tail_mat.emission_energy_multiplier = 4.0 if (brk > 0 and v > 0.2) else (1.5 if on else 0.2)
	var bk := beacon and (occupied or parked_at_site)
	var any := false
	for i in beacon_mats.size():
		var ph := fmod(Game.time * 6 + (i % 2) * 0.5, 1.0)
		var lit := bk and ph < 0.5
		beacon_mats[i].emission_energy_multiplier = 5.0 if lit else 0.0
		beacon_mats[i].albedo_color = Color("#ffa21a") if lit else Color("#553300")
		any = any or lit
	beacon_light.light_energy = (1.6 if any else 0.0) * (0.4 + night)
	# engine
	var spd := absf(v)
	var gear := mini(4, int(spd / 6))
	var tr := (0.15 + ((spd - gear * 6) / 6.0) * 0.75 + (0.1 if thr > 0 else 0.0)) if occupied else 0.0
	rpm = U.damp(rpm, tr, 6, dt)
	Sfx.engine(occupied, rpm, thr, spd)

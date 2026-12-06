class_name Truck
extends CharacterBody3D
## Al Rimal Municipality maintenance pickup (Unit 07): model, arcade driving physics with weight transfer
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
## cinematic driver: follow the lane line a→b at `speed` m/s, braking to a stop at `stop` (or null),
## easing off for traffic ahead. Only while occupied; the real physics, lights and sound run as usual.
var auto = null
var body: Node3D
var door: Node3D          # driver's door hinge (rotates about y; 0 = shut)
var door_inner: Node3D
var door_a := 0.0         # how far open, radians
var _door_hold := 0.0
var _door_w := 0.0
const DOOR_OPEN := 1.15
const DOOR_LEN := TruckModel.DZ1 - TruckModel.DZ0
var wheels := []
var cargo: Node3D
var heads := []
var head_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D
var rev_mat: StandardMaterial3D
var ind_mats: Array = []
var _ind_t := 0.0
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
	var parts: Dictionary = TruckModel.new().build(self)
	body = parts.body
	door = parts.door
	door_inner = parts.door_inner
	wheels = parts.wheels
	head_mat = parts.head_mat
	tail_mat = parts.tail_mat
	rev_mat = parts.rev_mat
	ind_mats = parts.ind_mats
	beacon_mats = parts.beacon_mats
	beacon_light = OmniLight3D.new()
	beacon_light.light_color = Color("#ffa21a")
	beacon_light.omni_range = 9
	U.light_e(beacon_light, 0)
	beacon_light.position = Vector3(0, 2.3, 0.6)
	body.add_child(beacon_light)
	for s in [-1, 1]:
		var sp := SpotLight3D.new()
		sp.light_color = Color("#fff4dc")
		sp.spot_range = 60
		sp.spot_angle = 30
		sp.spot_attenuation = 1.0
		U.light_e(sp, 0)
		sp.shadow_enabled = s < 0
		sp.position = Vector3(s * 0.72, 1.08, 3.15)
		sp.rotation = Vector3(-0.08, PI, 0)
		body.add_child(sp)
		heads.append(sp)
	# livery: Arabic + English municipal identification on the doors, service text on the bed sides
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	var kufi: Font = load("res://assets/fonts/ReemKufi.ttf")
	# the municipal emblem is on the front doors (on the driver's side it swings with the door), the
	# unit number on the rear doors
	for s in [-1, 1]:
		for spec in [[1.07, 1.0, "أمانة منطقة الرمال", 34, Color.WHITE, kufi], [1.07, 0.88, "AL RIMAL REGION MUNICIPALITY", 13, Color(1, 1, 1, 0.92), font],
				# bed side: Arabic service name above the band (clear of the rear arch), English in the
				# band between the cab and the arch
				[-1.62, 1.27, "صيانة الطرق والحفريات", 26, Color("#0c7447"), font], [-0.7, 1.0, "ROAD MAINTENANCE · 940", 13, Color(1, 1, 1, 0.92), font],
				[0.3, 1.29, "الوحدة ٠٧", 16, Color("#1d2023"), font], [0.3, 1.21, "UNIT 07", 14, Color("#1d2023"), font]]:
			var l := Label3D.new()
			l.font = spec[5]
			l.text = spec[2]
			l.font_size = spec[3] * 4
			l.pixel_size = 0.001   # glyphs rendered 4x and scaled down: crisp at close range
			l.modulate = spec[4]
			l.outline_size = 0
			l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
			l.position = Vector3(s * (TruckModel.W + 0.012), spec[1], spec[0])
			l.rotation.y = s * PI / 2
			var on_door: bool = s > 0 and spec[0] > TruckModel.DZ0 and spec[0] < TruckModel.DZ1
			(door_inner if on_door else body).add_child(l)
	# Saudi plates front and rear (shared plate atlas, the truck's own row), just proud of the mounts
	var pm := CarModel.plate_mesh(CarModel.TRUCK_PLATE)
	for pl in [[Vector3(0, 0.64, 3.2075), 0.0], [Vector3(0, 0.75, -3.1375), PI]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = CarModel.mats().plate
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = pl[0]
		mi.rotation.y = pl[1]
		body.add_child(mi)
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

## the truck as traffic sees it: points along its axis, so a truck parked across a lane blocks the lane
## anywhere along its length, and one crossing a junction holds up the cars about to hit its side
func road_obstacles() -> Array:
	var out := []
	for lz in [-2.4, -1.2, 0.0, 1.2, 2.4]:
		var p := world_pt(0.0, 0.1 + lz)
		out.append({"x": p.x, "z": p.z, "ahead": 10.0, "w": 2.3, "r": 1.05})
	return out

func door_pos() -> Vector3: return world_pt(1.55, 0.9)
## where the driver stands to open the door: behind its swing
func door_stand() -> Vector3: return world_pt(1.5, 0.12)

## open the driver's door and keep it open for `hold` seconds, then it swings shut (with the slam)
func open_door(hold: float) -> void:
	_door_hold = maxf(_door_hold, hold)

## how far the door may open without passing through the player standing by it
func _door_clear() -> float:
	var P = Game.player
	if P == null or P.in_vehicle:
		return DOOR_OPEN
	var r: Vector3 = body.to_local(P.global_position) - Vector3(TruckModel.W, 0, TruckModel.DZ1)
	var d := Vector2(r.x, r.z).length()
	var R := 0.32
	if d > DOOR_LEN + R or r.x < -0.1:
		return DOOR_OPEN
	if d <= R:
		return 0.0
	return clampf(atan2(r.x, -r.z) - asin(R / d), 0.0, DOOR_OPEN)

func _update_door(dt: float) -> void:
	if door == null:
		return
	_door_hold -= dt
	var want := minf(DOOR_OPEN if _door_hold > 0.0 else 0.0, _door_clear())
	var was := door_a
	if want >= door_a:
		door_a = U.damp(door_a, want, 9.0, dt)    # eases open
		_door_w = 0.0
	else:
		_door_w += dt * 9.0                        # swings shut, picking up speed
		door_a = maxf(want, door_a - _door_w * dt)
		if door_a <= 0.001 and was > 0.001:
			door_a = 0.0
			_door_w = 0.0
			Sfx.play("door", door.global_position + Vector3(0, 1, 0), 0.8)
	door.rotation.y = -door_a
func rear_pos() -> Vector3: return world_pt(0, -3.4)

## (throttle, brake, steer) for the cinematic driver (see `auto`)
func _autopilot(_dt: float) -> Vector3:
	var a: Vector3 = auto.a
	var b: Vector3 = auto.b
	var ld := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var p := global_position
	var s := Vector3(p.x - a.x, 0, p.z - a.z).dot(ld)
	var look := a + ld * (s + 6.0 + absf(v) * 0.5)
	var want := atan2(look.x - p.x, look.z - p.z)
	var st_in := clampf(U.ang_diff(yaw, want) * 2.4, -1.0, 1.0)
	var tv: float = auto.speed
	if auto.get("stop") != null:
		var rem: float = Vector3(auto.stop.x - p.x, 0, auto.stop.z - p.z).dot(ld)
		tv = minf(tv, sqrt(maxf(0.0, 2.0 * 2.6 * rem)))
		if rem < 0.25:
			tv = 0.0
	# traffic in our path: hold back to a safe gap
	if Game.world and Game.world.traffic:
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		for c in Game.world.traffic.cars:
			var cp: Vector3 = c.node.position
			var rel := Vector3(cp.x - p.x, 0, cp.z - p.z)
			var ahead := rel.dot(fwd)
			if ahead > 2.0 and ahead < 18.0 and absf(rel.dot(Vector3(fwd.z, 0, -fwd.x))) < 2.4:
				tv = minf(tv, maxf(0.0, (ahead - 8.0) * 0.9))
			# crossing traffic (the cinematic driver does not wait for the signals): if a car ahead of us
			# will be where we will be within the next two seconds, give way rather than be clipped side-on
			elif ahead > 1.0 and ahead < 26.0:
				var oy: float = c.node.rotation.y
				var cdir := Vector3(sin(oy), 0, cos(oy))
				for t in [0.5, 1.0, 1.5, 2.0]:
					var cf: Vector3 = rel + cdir * float(c.v) * t
					var me: Vector3 = fwd * absf(v) * t
					if Vector2(cf.x - me.x, cf.z - me.z).length() < 4.0:
						tv = minf(tv, maxf(0.0, (ahead - 7.0) * 0.6))
						break
	var thr := clampf((tv - v) * 0.6, 0.0, 1.0)
	var brk := clampf((v - tv) * 0.5, 0.0, 1.0) if v > tv + 0.25 else 0.0
	if tv <= 0.0 and absf(v) < 0.3:
		v = 0.0
		brk = 0.0
	return Vector3(thr, brk, st_in)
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
	for c in [[1.9, 0.3], [-1.9, 0.9], [0, -3.9], [0, 4.3]]:   # driver's side: clear of the door's swing
		var p := world_pt(c[0], c[1])
		q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, Game.world.ground_height(p.x, p.z) + 0.9, p.z))
		if space.intersect_shape(q, 1).is_empty() and Game.world.site_at(p.x, p.z, 0.3) == null:
			return p
	return world_pt(1.9, 0.3)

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
	_update_door(dt)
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
	elif occupied and auto != null:
		var r := _autopilot(dt)
		thr = r.x
		brk = r.y
		st_in = r.z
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
		U.light_e(h, e)
		h.spot_range = 90.0 if int(S.upg.lights) > 0 else 60.0
	head_mat.emission_energy_multiplier = 3.0 if on else 0.0
	tail_mat.emission_energy_multiplier = 4.0 if (brk > 0 and v > 0.2) else (1.5 if on else 0.2)
	rev_mat.emission_energy_multiplier = 3.0 if v < -0.2 else 0.0
	# indicators: follow the steering input at town speeds; hazards while parked at a work site
	var hazard := parked_at_site and not occupied
	var want_l := hazard or (occupied and st_in > 0.3 and absf(v) < 8.5)
	var want_r := hazard or (occupied and st_in < -0.3 and absf(v) < 8.5)
	if want_l or want_r:
		var was := fmod(_ind_t, 0.7) < 0.35
		_ind_t += dt
		var lit := fmod(_ind_t, 0.7) < 0.35
		if lit != was and occupied:
			Sfx.play("click", global_position + Vector3(0, 1, 0), 0.12)
		ind_mats[0].emission_energy_multiplier = 3.5 if (lit and want_r) else 0.0
		ind_mats[1].emission_energy_multiplier = 3.5 if (lit and want_l) else 0.0
	else:
		_ind_t = 0.0
		ind_mats[0].emission_energy_multiplier = 0.0
		ind_mats[1].emission_energy_multiplier = 0.0
	var bk := beacon and (occupied or parked_at_site)
	var any := false
	for i in beacon_mats.size():
		var ph := fmod(Game.time * 6 + (i % 2) * 0.5, 1.0)
		var lit := bk and ph < 0.5
		beacon_mats[i].emission_energy_multiplier = 5.0 if lit else 0.0
		beacon_mats[i].albedo_color = Color("#ffa21a") if lit else Color("#553300")
		any = any or lit
	U.light_e(beacon_light, (1.6 if any else 0.0) * (0.4 + night))
	# engine
	var spd := absf(v)
	var gear := mini(4, int(spd / 6))
	var tr := (0.15 + ((spd - gear * 6) / 6.0) * 0.75 + (0.1 if thr > 0 else 0.0)) if occupied else 0.0
	rpm = U.damp(rpm, tr, 6, dt)
	Sfx.engine(occupied, rpm, thr, spd)

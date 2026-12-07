class_name SchoolBus
extends Node3D
## A full-size school bus of Al Rimal Schools (مدارس الرمال, fictional): the classic conventional
## ("Type C") yellow bus. Long box body with split side windows, rounded roof, hood and black fenders over
## the front axle, grille and round headlights, the 8-way amber/red flasher lights on both headers with
## "حافلة مدرسية / SCHOOL BUS", black rub rails, stop arm, crossview and side mirrors, rear emergency door,
## dual rear wheels. A real interior (green bench seats, driver's station, ceiling lights) shows through
## the glass, and passengers ride in it (seat(): any StoryActor, carried by the sprung body).
##
## Motion is a deterministic rigid-body simulation in the bus's pitch plane, stepped at a fixed 600 Hz so a
## look-ahead (predict()) and the live run agree exactly:
##   * the body (11 t, pitch inertia of an 11.9 m box) on two sprung axles (spring + damper, 22 cm of
##     travel to the bump stop); beyond the stop the axle meets the ground inelastically (an impulse that
##     stops the wheel going into the ground, restitution 0.15), so a hump launches the bus instead of
##     catapulting it like a trampoline;
##   * the wheels roll over the ground's true shape (the wheel radius' envelope of the profile);
##   * the underbody (bumpers, sills) touches the ground too: tail strikes, a body resting on the hump;
##   * an external support force at the front bumper for whoever holds the bus up (Cinematic Three's
##     engineer): armed with a catch height, it engages as the falling nose comes down through it, gives a
##     little (catch_h - give), holds, then lowers at a steady rate to below the bumper's resting height (so
##     the wheels take the weight back). A spring-damper to that moving target, clamped to `fmax`, and the
##     forward speed is scrubbed off while held (his boots skid). The bus keeps moving the whole time.
## The bus drives along a path (set_path, polyline): the simulation's x is the distance along it; the
## ground is flat except for `hump` (a speed-bump profile across the path, height h, half-width w).

const PAINT := Color("#f5b000")
const HW := 1.22             # body half width
const Z_FRONT := 4.45        # front bumper face
const Z_REAR := -7.45        # rear bumper face
const Z_WALL := 2.3          # the passenger body's front wall (windshield)
const ZF := 3.3              # front axle
const ZR := -3.3             # rear axle (duals)
const WR := 0.52             # wheel radius
const ZC := -0.6             # centre of mass (body frame, static)
const YC := 1.25
const MASS := 11000.0
const INERTIA := MASS * (11.9 * 11.9 + 3.0 * 3.0) / 12.0
const MOUNT_Y := 0.82        # axle mount height (body frame)
const L0 := 0.42             # the wheel hangs at most this far below its mount
const CMAX := 0.22           # spring travel before the bump stop
const STATIC_C := 0.12       # static spring compression
const NOSE := Vector2(4.4, 0.64)    # (z, y): the front bumper, where hands go
const UNDER := [Vector2(4.45, 0.45), Vector2(2.0, 0.5), Vector2(0.0, 0.5), Vector2(-2.0, 0.5), Vector2(-4.5, 0.5), Vector2(-6.0, 0.52), Vector2(-7.4, 0.55)]
const DT := 1.0 / 600.0
const G := 9.8
const FLOOR_Y := 1.0
const CUSHION_Y := 1.4
const ROWS := 10
const ROW_Z0 := 0.55         # first passenger row (z of the seat's front edge)
const ROW_STEP := 0.78

var body: Node3D
var wheels: Array = []
var path := PackedVector3Array()
var cum := PackedFloat32Array()
var st := {}
var hump := {}               # {"s": crest line (path distance), "h": height, "w": half width}
var support := {}            # {"armed", "catch_h", "give", "hold", "lower", "floor_h", "k", "c", "fmax", "push"}
var target_speed := 0.0
var lights_on := true
var flashers := false
var mats := {}
var _acc := 0.0
var _flash_t := 0.0
var _spin := 0.0
var _head_l: Array = []
var _in_l: Array = []
var _k := {}
var _c := {}

static func make(parent: Node, name_ := "SchoolBus") -> SchoolBus:
	var b := SchoolBus.new()
	b.name = name_
	parent.add_child(b)
	return b

func _ready() -> void:
	process_priority = -20      # before the actors, the cinematic camera and anything else that follows it
	var share_f := (ZC - ZR) / (ZF - ZR)
	_k = {ZF: share_f * MASS * G / STATIC_C, ZR: (1.0 - share_f) * MASS * G / STATIC_C}
	_c = {ZF: 2.0 * 0.35 * sqrt(_k[ZF] * MASS * share_f), ZR: 2.0 * 0.35 * sqrt(_k[ZR] * MASS * (1.0 - share_f))}
	st = {"x": ZC, "y": YC, "th": 0.0, "vx": 0.0, "vy": 0.0, "w": 0.0, "t": 0.0, "on": 2, "sup_f": 0.0, "sup_on": false, "sup_done": false, "sup_t": 0.0, "sup_target": 0.0, "air_t": 0.0, "peak": 0.0}
	_build()

# ================================================================ path & simulation
func set_path(pts: Array, start_s := 0.0) -> void:
	path = PackedVector3Array()
	cum = PackedFloat32Array()
	var acc := 0.0
	for i in pts.size():
		var p: Vector3 = pts[i]
		if i > 0:
			acc += Vector2(p.x - path[i - 1].x, p.z - path[i - 1].z).length()
		path.append(Vector3(p.x, 0.0, p.z))
		cum.append(acc)
	st.x = start_s + ZC
	_pose(0.0)

func path_length() -> float:
	return cum[cum.size() - 1] if cum.size() > 0 else 0.0

## world point and heading of the path at distance s (straight on past either end)
func at(s: float) -> Vector3:
	var n := path.size()
	if n < 2:
		return global_position
	if s <= 0.0:
		return path[0] + (path[1] - path[0]).normalized() * s
	if s >= cum[n - 1]:
		return path[n - 1] + (path[n - 1] - path[n - 2]).normalized() * (s - cum[n - 1])
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	var k := (s - cum[lo]) / maxf(0.0001, cum[hi] - cum[lo])
	return path[lo].lerp(path[hi], k)

## the ground's height along the path (the hump; flat elsewhere)
func ground(s: float) -> float:
	if hump.is_empty():
		return 0.0
	var x: float = (s - float(hump.s)) / float(hump.w)
	if absf(x) >= 1.0:
		return 0.0
	return float(hump.h) * pow(1.0 - x * x, 0.85)

## what a wheel centred over s rests on: the profile under the whole tyre (its radius' envelope)
func wheel_ground(s: float) -> float:
	if hump.is_empty() or absf(s - float(hump.s)) > float(hump.w) + WR:
		return 0.0
	var best := 0.0
	for i in range(-12, 13):
		var u := WR * i / 12.0
		best = maxf(best, ground(s + u) - (WR - sqrt(maxf(0.0, WR * WR - u * u))))
	return best

func _arm(s: Dictionary, z: float, y: float) -> Vector2:
	var c := cos(s.th)
	var sn := sin(s.th)
	var dz := z - ZC
	var dy := y - YC
	return Vector2(dz * c - dy * sn, dz * sn + dy * c)

## one fixed step of the simulation on state `s` (the live state or a prediction's copy)
func tick(s: Dictionary, dt: float) -> void:
	var fy := -MASS * G
	var tau := 0.0
	var on := 0
	var hits := []
	for z in [ZF, ZR]:
		var r := _arm(s, z, MOUNT_Y)
		var mx: float = s.x + r.x
		var my: float = s.y + r.y
		var g := wheel_ground(mx)
		var comp := (g + WR) - (my - L0)
		if comp > 0.0:
			on += 1
			var mvy: float = s.vy + s.w * r.x
			var f := maxf(0.0, _k[z] * minf(comp, CMAX) - _c[z] * mvy)
			fy += f
			tau += r.x * f
			if comp > CMAX:
				var dg := (wheel_ground(mx + 0.01) - wheel_ground(mx - 0.01)) / 0.02
				hits.append([r.x, s.vx * dg, comp - CMAX])
	var scrape := false
	for p in UNDER:
		var r := _arm(s, p.x, p.y)
		var px: float = s.x + r.x
		var py: float = s.y + r.y
		var g := ground(px)
		if py < g:
			var dg := (ground(px + 0.01) - ground(px - 0.01)) / 0.02
			hits.append([r.x, s.vx * dg, g - py])
			scrape = true
	s.sup_f = 0.0
	if support.get("armed", false):
		var r := _arm(s, NOSE.x, NOSE.y)
		var nx: float = s.x + r.x
		var ny: float = s.y + r.y
		var nvy: float = s.vy + s.w * r.x
		if not s.sup_on and not s.sup_done and nvy < -0.5 and ny <= float(support.catch_h) and not hump.is_empty() and nx > float(hump.s) + float(hump.w):
			s.sup_on = true
			s.sup_t = 0.0
			s.sup_target = float(support.catch_h) - float(support.give)
		if s.sup_on:
			s.sup_t += dt
			if s.sup_t > float(support.hold):
				s.sup_target = maxf(float(support.floor_h), s.sup_target - float(support.lower) * dt)
			var f := clampf(float(support.k) * (s.sup_target - ny) - float(support.c) * nvy, 0.0, float(support.fmax))
			fy += f
			tau += r.x * f
			s.sup_f = f
			s.vx *= 1.0 - float(support.push) * dt
			if s.sup_target <= float(support.floor_h) + 1e-4 and on == 2 and f <= 1.0:
				s.sup_on = false
				s.sup_done = true
	if on > 0 and not s.sup_on and not s.sup_done:
		var grip := 1.0 if on == 2 else 0.5
		var dv: float = s.get("target", target_speed) - s.vx
		s.vx += clampf(dv * 1.5, -4.5, 3.2) * grip * dt
	if s.sup_done and on > 0:
		s.vx = move_toward(s.vx, 0.0, 6.0 * dt)       # set down: the driver stands on the brake
	if scrape:
		s.vx -= 2.5 * dt
	s.vx = maxf(0.0, s.vx - 0.02 * dt)
	s.vy += fy / MASS * dt
	s.w += tau / INERTIA * dt
	for h in hits:
		var vm: float = s.vy + s.w * h[0]
		if vm < h[1]:
			var meff: float = 1.0 / (1.0 / MASS + h[0] * h[0] / INERTIA)
			var j: float = meff * (h[1] - vm) * 1.15
			s.vy += j / MASS
			s.w += j * h[0] / INERTIA
		s.y += h[2] * 0.5
	s.x += s.vx * dt
	s.y += s.vy * dt
	s.th += s.w * dt
	s.on = on
	s.t += dt
	s.air_t = s.air_t + dt if on == 0 else 0.0
	s.peak = maxf(float(s.peak), s.y + _arm(s, NOSE.x, NOSE.y).y)

## where the front bumper (the hands' spot) is: path distance and height
func nose_of(s: Dictionary) -> Vector2:
	var r := _arm(s, NOSE.x, NOSE.y)
	return Vector2(s.x + r.x, s.y + r.y)

## the rear bumper's path distance (the tail clears the hump once this is past it)
func tail_of(s: Dictionary) -> float:
	return s.x + _arm(s, Z_REAR, 0.55).x

## run the live state forward `secs` without touching it: [{t, nose, on, th, x}] every `every` seconds
func predict(secs: float, every := 1.0 / 60.0, s0 = null) -> Array:
	var s: Dictionary = (st if s0 == null else s0).duplicate()
	if not s.has("target"):
		s.target = target_speed
	var out := []
	var acc := 0.0
	var t := 0.0
	while t < secs:
		tick(s, DT)
		t += DT
		acc += DT
		if acc >= every - 1e-6:
			acc = 0.0
			out.append({"t": t, "nose": nose_of(s), "on": s.on, "th": s.th, "x": s.x, "y": s.y, "tail": tail_of(s), "vx": s.vx, "sup_on": s.sup_on, "sup_done": s.sup_done, "sup_f": s.sup_f, "nvy": s.vy + s.w * _arm(s, NOSE.x, NOSE.y).x})
	return out

var running := false
func _process(dt: float) -> void:
	if running:
		step(dt)

func step(dt: float) -> void:
	_acc += dt
	st.target = target_speed
	while _acc >= DT:
		_acc -= DT
		tick(st, DT)
	_pose(dt)

func speed() -> float:
	return st.vx

func world_nose() -> Vector3:
	var n := nose_of(st)
	var p := at(n.x)
	return Vector3(p.x, n.y, p.z)

## body-frame point → world (follows the sprung body)
func body_pt(p: Vector3) -> Vector3:
	return body.global_transform * p

func _pose(dt: float) -> void:
	if path.size() < 2:
		return
	var s_root: float = st.x - ZC
	var p := at(s_root)
	var d := at(s_root + 3.3) - at(s_root - 3.3)
	var yaw := atan2(d.x, d.z)
	global_position = p
	rotation = Vector3(0, yaw, 0)
	var R := Basis(Vector3.RIGHT, -st.th)
	var c0 := Vector3(0, YC, ZC)
	var c1 := Vector3(0, st.y, ZC)
	# a little body roll in the turns (lean out of the curve)
	var d2 := at(s_root + 6.0) - at(s_root)
	var curv := U.ang_diff(atan2(d.x, d.z), atan2(d2.x, d2.z)) / 6.0
	var roll := clampf(curv * st.vx * st.vx * 0.06, -0.06, 0.06)
	body.transform = Transform3D(Basis(Vector3.BACK, roll) * R, c1 - R * c0)
	var dist: float = st.vx * dt
	_spin += dist / WR
	for wd in wheels:
		var m: Vector3 = body.transform * Vector3(wd.x, MOUNT_Y, wd.z)
		var g := wheel_ground(s_root + m.z)
		var y := clampf(g + WR, m.y - L0, m.y - L0 + CMAX)
		wd.node.position = Vector3(wd.x, y, m.z)
		wd.node.rotation = Vector3(_spin, 0, 0)
	var braking: bool = st.vx > target_speed + 0.4 or st.sup_on
	(mats.brake as StandardMaterial3D).emission_energy_multiplier = 4.5 if braking else (1.4 if lights_on else 0.0)
	_flash_t += dt
	var a_on := flashers and fmod(_flash_t, 0.8) < 0.4
	(mats.flash_a as StandardMaterial3D).emission_energy_multiplier = 5.0 if a_on else 0.15
	(mats.flash_b as StandardMaterial3D).emission_energy_multiplier = 5.0 if (flashers and not a_on) else 0.15

func set_lights(on: bool) -> void:
	lights_on = on
	for l in _head_l:
		U.light_e(l, 3.2 if on else 0.0)
	for l in _in_l:
		U.light_e(l, 0.9 if on else 0.0)
	(mats.head as StandardMaterial3D).emission_energy_multiplier = 3.0 if on else 0.0
	(mats.cabin as StandardMaterial3D).emission_energy_multiplier = 1.6 if on else 0.0

# ================================================================ passengers
## seat transform (body frame) for an actor sitting at `row` (0 = front), side +1 (left) / -1 (right),
## `window` true for the window seat; `pelvis` is the actor's pelvis height over its own origin
static func seat_xf(row: int, side: float, window: bool, pelvis: float) -> Transform3D:
	var z := ROW_Z0 - row * ROW_STEP - 0.31
	var x := side * (0.88 if window else 0.42)
	return Transform3D(Basis.IDENTITY, Vector3(x, CUSHION_Y - pelvis + 0.03, z))

## passengers ride as children of the sprung body (no lag behind it at speed), posed by the bus
var passengers: Array = []
func seat(a: StoryActor, row: int, side: float, window := true) -> void:
	var pelvis := 0.51
	if a.child:
		pelvis = a.rig.position.y + a.child_scale * 0.51
	_board(a, seat_xf(row, side, window, pelvis))

## the driver's seat (left-hand drive): an adult in the "drive" pose
func seat_driver(a: StoryActor) -> void:
	_board(a, Transform3D(Basis.IDENTITY, Vector3(0.6, CUSHION_Y + 0.02 - 0.51, 1.43)))

func _board(a: StoryActor, xf: Transform3D) -> void:
	if a.get_parent() != body:
		a.get_parent().remove_child(a)
		body.add_child(a)
	a.posed = true
	a.transform = xf
	passengers.append(a)

# ================================================================ model
func _m(col: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _lamp(col: Color, e: float, albedo := Color(0, 0, 0)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo if albedo != Color(0, 0, 0) else col.darkened(0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	m.roughness = 0.15
	return m

func _build() -> void:
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	var paint := _m(PAINT, 0.26, 0.08)
	paint.clearcoat_enabled = true
	paint.clearcoat = 1.0
	paint.clearcoat_roughness = 0.06
	mats.paint = paint
	var black := _m(Color("#17181a"), 0.55)
	var rubber := _m(Color("#111214"), 0.93)
	var chrome := _m(Color("#dfe3e6"), 0.12, 1.0)
	var steel := _m(Color("#c9ccd0"), 0.35, 0.8)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.62, 0.72, 0.78, 0.22)
	glass.roughness = 0.03
	glass.metallic = 0.3
	glass.metallic_specular = 1.0
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats.glass = glass
	var wall := _m(Color("#dcdcd2"), 0.8)
	var ceiling := _m(Color("#efefe8"), 0.85)
	var floor_m := _m(Color("#3b3e42"), 0.9)
	var seat_m := _m(Color("#245e3d"), 0.55)
	seat_m.clearcoat_enabled = true
	seat_m.clearcoat = 0.35
	var seat_frame := _m(Color("#9a9ea3"), 0.4, 0.7)
	mats.head = _lamp(Color("#fff7dc"), 3.0, Color("#eef2f4"))
	mats.tail = _lamp(Color("#d21010"), 1.4)
	mats.brake = _lamp(Color("#ff1a10"), 1.4)
	mats.amber = _lamp(Color("#ffa316"), 1.2)
	mats.flash_a = _lamp(Color("#ffa316"), 0.15)       # the inboard amber flashers
	mats.flash_b = _lamp(Color("#ff1c12"), 0.15)       # the outboard red flashers
	mats.cabin = _lamp(Color("#fff3d6"), 1.6, Color("#f4f1e8"))
	var B := MeshBatch.new()
	var W := Color.WHITE
	var front_win_z := 1.05
	# ---- the passenger body: lower side panels (the door cut on the right, -x), sills, rub rails
	for sd in [1.0, -1.0]:
		var x: float = sd * (HW - 0.025)
		if sd > 0:
			B.add_mesh(Furniture.rbox(0.05, 1.0, Z_WALL - Z_REAR, 0.02), paint, Transform3D(Basis.IDENTITY, Vector3(x, 1.12, (Z_WALL + Z_REAR) / 2)), W)
		else:
			B.add_mesh(Furniture.rbox(0.05, 1.0, 1.22 - Z_REAR, 0.02), paint, Transform3D(Basis.IDENTITY, Vector3(x, 1.12, (1.22 + Z_REAR) / 2)), W)
			B.box(paint, Vector3(x, 1.12, Z_WALL - 0.04), Vector3(0.05, 1.0, 0.08), W)
		for ry in [0.78, 1.08, 1.42]:
			B.box(black, Vector3(sd * (HW + 0.004), ry, (Z_WALL + Z_REAR) / 2 - (0.0 if sd > 0 else 0.0)), Vector3(0.03, 0.07, (Z_WALL - Z_REAR) - (0.0 if sd > 0 else 1.15)), W)
		B.box(black, Vector3(sd * (HW + 0.004), 1.62, (Z_WALL + Z_REAR) / 2), Vector3(0.03, 0.05, Z_WALL - Z_REAR), W)
		# skirt below the floor and the inner wall (seen through the windows)
		B.box(black, Vector3(sd * (HW - 0.05), 0.55, (Z_WALL + Z_REAR) / 2), Vector3(0.06, 0.16, Z_WALL - Z_REAR - 0.1), W)
		B.box(wall, Vector3(sd * (HW - 0.065), 1.3, (Z_WALL + Z_REAR) / 2), Vector3(0.02, 0.6, Z_WALL - Z_REAR - 0.12), W)
	# ---- window band: posts, split sashes, glass (9 windows a side behind the driver / door)
	var wz := front_win_z
	var win_w := 0.74
	var post := 0.1
	var n_win := 0
	while wz - win_w > Z_REAR + 0.6:
		for sd in [1.0, -1.0]:
			var x: float = sd * (HW - 0.025)
			B.box(paint, Vector3(x, 2.04, wz + post / 2), Vector3(0.05, 0.84, post), W)
			B.box(paint, Vector3(x, 2.1, wz - win_w / 2), Vector3(0.052, 0.035, win_w), W)     # the split sash bar
			B.box(glass, Vector3(sd * (HW - 0.045), 2.04, wz - win_w / 2), Vector3(0.012, 0.8, win_w), W)
			B.box(black, Vector3(sd * (HW - 0.02), 1.655, wz - win_w / 2), Vector3(0.03, 0.03, win_w), W)
		wz -= win_w + post
		n_win += 1
	# the last post and the solid panel to the rear corner
	for sd in [1.0, -1.0]:
		var x: float = sd * (HW - 0.025)
		B.box(paint, Vector3(x, 2.04, (wz + post + Z_REAR) / 2), Vector3(0.05, 0.84, wz + post - Z_REAR), W)
		# front of the window band: the driver's window (left) / the door's upper glass (right)
		B.box(paint, Vector3(x, 2.04, front_win_z + post + 0.02), Vector3(0.05, 0.84, 0.04), W)
		B.box(paint, Vector3(x, 2.04, Z_WALL - 0.05), Vector3(0.05, 0.84, 0.1), W)
		B.box(glass, Vector3(sd * (HW - 0.045), 2.02, (front_win_z + Z_WALL) / 2 + 0.02), Vector3(0.012, 0.78, Z_WALL - front_win_z - 0.2), W)
	# the entrance door (right side): two folding glass leaves in black frames, step well
	for k in 2:
		var dz := 1.48 + k * 0.42
		B.box(black, Vector3(-(HW - 0.02), 1.28, dz), Vector3(0.04, 1.5, 0.42), W)
		B.box(glass, Vector3(-(HW + 0.0), 1.55, dz), Vector3(0.012, 1.15, 0.34), W)
		B.box(glass, Vector3(-(HW + 0.0), 0.88, dz), Vector3(0.012, 0.35, 0.34), W)
	B.box(steel, Vector3(-(HW - 0.3), 0.72, 1.7), Vector3(0.5, 0.04, 0.8), W)
	# ---- roof: a rounded shell (outer and inner arcs), emergency hatches, clearance lamps
	var prof := PackedVector2Array()
	var steps := 10
	for i in steps + 1:
		var a := PI * float(i) / steps
		var x := -cos(a) * HW
		var y := 2.46 + sin(a) * 0.6 * pow(sin(a), 0.4)
		prof.append(Vector2(x, y))
	for i in range(steps, -1, -1):
		var a := PI * float(i) / steps
		var x := -cos(a) * (HW - 0.05)
		var y := 2.44 + sin(a) * 0.55 * pow(sin(a), 0.4)
		prof.append(Vector2(x, y))
	var roof := TruckModel.extrude(prof, -Z_WALL, -Z_REAR, 0.04)
	B.add_mesh(roof, paint, Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO), W)
	var ceil_prof := PackedVector2Array()
	for i in steps + 1:
		var a := PI * float(i) / steps
		ceil_prof.append(Vector2(-cos(a) * (HW - 0.07), 2.42 + sin(a) * 0.5 * pow(sin(a), 0.4)))
	ceil_prof.append(Vector2(HW - 0.07, 2.4))
	ceil_prof.append(Vector2(-(HW - 0.07), 2.4))
	B.add_mesh(TruckModel.extrude(ceil_prof, -Z_WALL + 0.05, -Z_REAR - 0.05, 0.0), ceiling, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, -0.02, 0)), W)
	for hz in [-0.9, -4.6]:
		B.add_mesh(Furniture.rbox(0.62, 0.07, 0.62, 0.03), _m(Color("#d6d6d0"), 0.6), Transform3D(Basis.IDENTITY, Vector3(0, 3.06, hz)), W)
	# ---- floor, aisle, seats (green vinyl benches on steel frames), the driver's station
	B.box(floor_m, Vector3(0, FLOOR_Y - 0.03, (Z_WALL + Z_REAR) / 2), Vector3(HW * 2 - 0.12, 0.06, Z_WALL - Z_REAR - 0.1), W)
	B.box(_m(Color("#2c2f33"), 0.95), Vector3(0, FLOOR_Y + 0.003, (Z_WALL + Z_REAR) / 2 - 0.3), Vector3(0.5, 0.004, Z_WALL - Z_REAR - 1.2), W)
	for row in ROWS:
		var z := ROW_Z0 - row * ROW_STEP
		for sd in [1.0, -1.0]:
			var cx: float = sd * 0.66
			B.add_mesh(Furniture.rbox(0.86, 0.13, 0.44, 0.05), seat_m, Transform3D(Basis.IDENTITY, Vector3(cx, CUSHION_Y - 0.06, z - 0.22)), W)
			B.add_mesh(Furniture.rbox(0.86, 0.66, 0.11, 0.05), seat_m, Transform3D(Basis(Vector3.RIGHT, 0.1), Vector3(cx, CUSHION_Y + 0.26, z - 0.47)), W)
			B.box(seat_frame, Vector3(cx - sd * 0.38, (FLOOR_Y + CUSHION_Y) / 2 - 0.05, z - 0.22), Vector3(0.04, CUSHION_Y - FLOOR_Y - 0.1, 0.04), W)
			B.box(seat_frame, Vector3(cx, CUSHION_Y + 0.6, z - 0.5), Vector3(0.84, 0.03, 0.03), W)
	B.add_mesh(Furniture.rbox(0.5, 0.12, 0.48, 0.05), _m(Color("#26282b"), 0.7), Transform3D(Basis.IDENTITY, Vector3(0.6, CUSHION_Y - 0.06, 1.55)), W)
	B.add_mesh(Furniture.rbox(0.5, 0.7, 0.12, 0.05), _m(Color("#26282b"), 0.7), Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.6, CUSHION_Y + 0.3, 1.27)), W)
	B.add_mesh(Furniture.rbox(HW * 2 - 0.2, 0.32, 0.5, 0.08), black, Transform3D(Basis.IDENTITY, Vector3(0, 1.62, Z_WALL - 0.28)), W)
	var wheel_t := TorusMesh.new()
	wheel_t.inner_radius = 0.2
	wheel_t.outer_radius = 0.235
	wheel_t.rings = 20
	wheel_t.ring_segments = 6
	B.add_mesh(wheel_t, black, Transform3D(Basis(Vector3.RIGHT, -0.95), Vector3(0.6, 1.88, 2.0)), W)
	B.add_mesh(U.cyl(0.02, 0.02, 0.5, 6), black, Transform3D(Basis(Vector3.RIGHT, -0.95 + PI / 2), Vector3(0.6, 1.72, 2.15)), W)
	for pz in [1.25, 2.1]:
		B.add_mesh(U.cyl(0.018, 0.018, 1.75, 8), chrome, Transform3D(Basis.IDENTITY, Vector3(-0.55, FLOOR_Y + 0.87, pz)), W)
	# ceiling light strips
	for sd in [1.0, -1.0]:
		B.box(mats.cabin, Vector3(sd * 0.55, 2.78, -2.6), Vector3(0.12, 0.02, 8.4), W)
	# ---- front wall, windshield (two panes, centre post), header with the flasher lights
	B.box(paint, Vector3(0, 2.58, Z_WALL + 0.02), Vector3(HW * 2, 0.32, 0.06), W)
	B.box(paint, Vector3(0, 1.66, Z_WALL + 0.02), Vector3(HW * 2, 0.12, 0.06), W)
	for x in [-(HW - 0.06), 0.0, HW - 0.06]:
		B.box(black if x == 0.0 else paint, Vector3(x, 2.07, Z_WALL + 0.02), Vector3(0.1 if x != 0.0 else 0.06, 0.88, 0.06), W)
	for sd in [1.0, -1.0]:
		B.add_mesh(U.box(HW - 0.1, 0.8, 0.012), glass, Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3(sd * (HW / 2), 2.08, Z_WALL + 0.04)), W)
		# 8-way lights: amber inboard, red outboard, under black visors
		for li in 2:
			var lx: float = sd * (0.62 + li * 0.38)
			var lm: Material = mats.flash_a if li == 0 else mats.flash_b
			B.add_mesh(U.cyl(0.085, 0.085, 0.05, 16), lm, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(lx, 2.6, Z_WALL + 0.07)), W)
			B.add_mesh(U.cyl(0.105, 0.105, 0.06, 16, ), black, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(lx, 2.6, Z_WALL + 0.045)), W)
			B.box(black, Vector3(lx, 2.71, Z_WALL + 0.1), Vector3(0.24, 0.02, 0.1), W)
	# ---- hood, cowl and the black fenders over the front wheels
	var hood := PackedVector2Array([Vector2(Z_WALL - 0.02, 0.92), Vector2(Z_WALL - 0.02, 1.64), Vector2(3.55, 1.56), Vector2(4.02, 1.47), Vector2(4.2, 1.33), Vector2(4.22, 0.9)])
	B.add_mesh(TruckModel.extrude(hood, -0.86, 0.86, 0.09), paint, Transform3D.IDENTITY, W)
	for sd in [1.0, -1.0]:
		var fp := PackedVector2Array([Vector2(2.45, 0.74), Vector2(2.45, 1.08), Vector2(2.9, 1.3), Vector2(3.75, 1.3), Vector2(4.18, 1.12), Vector2(4.18, 0.74)])
		var fender := PackedVector2Array()
		fender.append(fp[5])
		fender.append(fp[4])
		fender.append(fp[3])
		fender.append(fp[2])
		fender.append(fp[1])
		fender.append(fp[0])
		for q in TruckModel.arch(ZF, WR, WR + 0.12, 0.74, 10):
			fender.append(q)
		var x0: float = 0.84 if sd > 0 else -1.2
		B.add_mesh(TruckModel.extrude(fender, x0, x0 + 0.36, 0.05), black, Transform3D.IDENTITY, W)
		# headlights: twin round lamps in a black bezel on the fender front, an amber signal below
		for hx in [0.72, 1.0]:
			B.add_mesh(U.cyl(0.085, 0.085, 0.04, 18), mats.head, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(sd * hx, 1.0, 4.2)), W)
			B.add_mesh(U.cyl(0.105, 0.105, 0.03, 18), chrome, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(sd * hx, 1.0, 4.185)), W)
		B.add_mesh(Furniture.rbox(0.2, 0.08, 0.04, 0.02), mats.amber, Transform3D(Basis.IDENTITY, Vector3(sd * 0.86, 0.84, 4.2)), W)
		# crossview mirror on the fender corner, rear-view mirror at the windshield
		B.add_mesh(U.cyl(0.012, 0.012, 0.5, 6), black, Transform3D(Basis(Vector3.BACK, sd * 0.5), Vector3(sd * 1.15, 1.45, 4.08)), W)
		var cv := U.mesh_node(U.sphere(0.13, 14, 8), _m(Color("#2a2d31"), 0.2, 0.6), Vector3.ZERO, null, true)
		B.add_mesh(cv.mesh, cv.material_override, Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1, 0.45)), Vector3(sd * 1.28, 1.68, 4.12)), W)
		cv.free()
		B.add_mesh(U.cyl(0.015, 0.015, 0.55, 6), black, Transform3D(Basis(Vector3.BACK, sd * 1.25), Vector3(sd * (HW + 0.22), 2.2, Z_WALL + 0.08)), W)
		B.add_mesh(Furniture.rbox(0.07, 0.42, 0.22, 0.03), black, Transform3D(Basis.IDENTITY, Vector3(sd * (HW + 0.46), 2.05, Z_WALL + 0.08)), W)
		B.box(_m(Color("#5b6670"), 0.05, 0.9), Vector3(sd * (HW + 0.46), 2.05, Z_WALL - 0.035), Vector3(0.05, 0.36, 0.01), W)
	# grille: black with chrome horizontal bars in a chrome surround, the bumper below
	B.add_mesh(Furniture.rbox(1.08, 0.58, 0.05, 0.04), chrome, Transform3D(Basis.IDENTITY, Vector3(0, 1.08, 4.215)), W)
	B.box(black, Vector3(0, 1.08, 4.235), Vector3(1.0, 0.5, 0.02), W)
	for gy in 5:
		B.box(chrome, Vector3(0, 0.87 + gy * 0.1, 4.25), Vector3(0.96, 0.025, 0.012), W)
	B.add_mesh(Furniture.rbox(2.44, 0.27, 0.22, 0.06), black, Transform3D(Basis.IDENTITY, Vector3(0, 0.64, 4.34)), W)
	B.box(paint, Vector3(0, 0.66, 4.46), Vector3(0.52, 0.12, 0.01), W)
	# ---- rear wall: the emergency door (windows, black outline), rear windows, lamps, bumper, header
	B.box(paint, Vector3(0, 1.75, Z_REAR + 0.03), Vector3(HW * 2, 2.1, 0.06), W)
	for x in [-0.78, 0.78]:
		B.box(glass, Vector3(x, 2.05, Z_REAR - 0.005), Vector3(0.66, 0.72, 0.012), W)
	B.box(glass, Vector3(0, 2.1, Z_REAR - 0.005), Vector3(0.62, 0.62, 0.012), W)
	B.box(glass, Vector3(0, 1.4, Z_REAR - 0.005), Vector3(0.62, 0.5, 0.012), W)
	for e in [[0, 2.42, 0.82, 0.04], [0, 0.95, 0.82, 0.04], [-0.41, 1.68, 0.04, 1.5], [0.41, 1.68, 0.04, 1.5]]:
		B.box(black, Vector3(e[0], e[1], Z_REAR - 0.01), Vector3(e[2], e[3], 0.02), W)
	B.box(chrome, Vector3(0.26, 1.72, Z_REAR - 0.03), Vector3(0.16, 0.04, 0.04), W)
	for sd in [1.0, -1.0]:
		for ly in [[1.25, mats.tail], [1.03, mats.brake], [0.82, mats.amber]]:
			B.add_mesh(U.cyl(0.085, 0.085, 0.04, 16), ly[1], Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(sd * 0.98, ly[0], Z_REAR - 0.02)), W)
			B.add_mesh(U.cyl(0.105, 0.105, 0.03, 16), black, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(sd * 0.98, ly[0], Z_REAR - 0.005)), W)
		for li in 2:
			var lx: float = sd * (0.62 + li * 0.38)
			B.add_mesh(U.cyl(0.085, 0.085, 0.05, 16), mats.flash_a if li == 0 else mats.flash_b, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(lx, 2.6, Z_REAR - 0.03)), W)
		for rz in [Z_REAR + 0.15, Z_WALL - 0.15]:
			B.add_mesh(U.sphere(0.04, 8, 6), mats.amber, Transform3D(Basis.IDENTITY, Vector3(sd * (HW - 0.12), 3.02, rz)), W)
	B.add_mesh(Furniture.rbox(2.46, 0.3, 0.2, 0.06), black, Transform3D(Basis.IDENTITY, Vector3(0, 0.62, Z_REAR - 0.08)), W)
	# ---- chassis under the body: frame rails, fuel tank, axles' housings, steps
	for sd in [1.0, -1.0]:
		B.box(black, Vector3(sd * 0.48, 0.5, -1.6), Vector3(0.12, 0.2, 11.0), W)
	B.add_mesh(U.cyl(0.24, 0.24, 1.1, 14), _m(Color("#6a6e72"), 0.5, 0.6), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.75, 0.6, -0.6)), W)
	B.box(black, Vector3(0, 0.45, ZR), Vector3(1.9, 0.18, 0.2), W)
	B.box(black, Vector3(0, 0.5, ZF), Vector3(1.7, 0.12, 0.14), W)
	for mi in B.build(body, true, "BusBody"):
		mi.name = "BusPart"
	# the stop arm (folded flat on the driver's side): a red octagon sign
	var arm := Node3D.new()
	arm.position = Vector3(HW + 0.03, 1.9, 0.75)
	body.add_child(arm)
	var octo := CylinderMesh.new()
	octo.top_radius = 0.24
	octo.bottom_radius = 0.24
	octo.height = 0.02
	octo.radial_segments = 8
	var om := U.mesh_node(octo, _m(Color("#c8141c"), 0.4), Vector3.ZERO, arm)
	om.rotation = Vector3(0, 0, PI / 2)
	om.rotation.x = PI / 8
	_label(arm, "قف", Vector3(0.012, 0.035, 0), PI / 2, 72, Color.WHITE, 0.0028)
	_label(arm, "STOP", Vector3(0.012, -0.08, 0), PI / 2, 44, Color.WHITE, 0.0028)
	# ---- lettering: front and rear headers, the sides (school name, bus number)
	# the header between the flasher lights: Arabic over English
	for hdr in [[Z_WALL + 0.055, 0.0], [Z_REAR - 0.012, PI]]:
		_label(body, "حافلة مدرسية", Vector3(0, 2.665, hdr[0]), hdr[1], 64, Color("#111111"), 0.0021)
		_label(body, "SCHOOL BUS", Vector3(0, 2.505, hdr[0]), hdr[1], 52, Color("#111111"), 0.0019)
	for sd in [1.0, -1.0]:
		var ry: float = PI / 2 if sd > 0 else -PI / 2
		var x: float = sd * (HW + 0.006)
		_label(body, "مدارس الرمال", Vector3(x, 1.25, -2.6), ry, 150, Color("#111111"), 0.0035)
		_label(body, "AL RIMAL SCHOOLS", Vector3(x, 0.935, -2.6), ry, 64, Color("#111111"), 0.0028)
		_label(body, "١٢", Vector3(x, 1.25, 1.7 if sd > 0 else -6.4), ry, 150, Color("#111111"), 0.0035)
	_label(body, "١٢", Vector3(0, 1.25, Z_REAR - 0.04), PI, 140, Color("#111111"), 0.0035)
	# ---- wheels: steel discs with lug nuts and a chrome hub; single front, dual rear
	var tyre := U.cyl(WR, WR, 0.26, 26)
	var sh := TorusMesh.new()
	sh.inner_radius = WR - 0.13
	sh.outer_radius = WR
	sh.rings = 26
	sh.ring_segments = 6
	var disc := U.cyl(0.3, 0.3, 0.27, 20)
	var nut := U.cyl(0.018, 0.018, 0.03, 6)
	var WB := {}
	for kind in ["single", "dual"]:
		var wb := MeshBatch.new()
		var ax := Basis(Vector3.BACK, PI / 2)
		var offs: Array = [0.0] if kind == "single" else [-0.13, 0.13]
		for o in offs:
			wb.add_mesh(tyre, rubber, Transform3D(ax, Vector3(o, 0, 0)), W)
			for sx in [-1.0, 1.0]:
				wb.add_mesh(sh, rubber, Transform3D(ax, Vector3(o + sx * 0.06, 0, 0)), W)
		var outer: float = offs[offs.size() - 1]
		wb.add_mesh(disc, _m(Color("#e8e8e4"), 0.4, 0.5), Transform3D(ax, Vector3(outer + 0.005, 0, 0)), W)
		for k in 8:
			var a := TAU * k / 8.0
			wb.add_mesh(nut, chrome, Transform3D(ax, Vector3(outer + 0.15, cos(a) * 0.16, sin(a) * 0.16)), W)
		wb.add_mesh(U.cyl(0.09, 0.11, 0.06, 14), chrome, Transform3D(ax, Vector3(outer + 0.16, 0, 0)), W)
		WB[kind] = wb
	for wdef in [[1.04, ZF, "single"], [-1.04, ZF, "single"], [0.98, ZR, "dual"], [-0.98, ZR, "dual"]]:
		var wn := Node3D.new()
		wn.name = "Wheel"
		add_child(wn)
		var inner := Node3D.new()
		inner.scale = Vector3(1.0 if wdef[0] > 0 else -1.0, 1, 1)     # the disc faces outwards on both sides
		wn.add_child(inner)
		WB[wdef[2]].build(inner, true, "Wheel")
		wheels.append({"node": wn, "x": wdef[0], "z": wdef[1]})
	# ---- lights: headlights, the cabin
	for sd in [1.0, -1.0]:
		var l := SpotLight3D.new()
		l.light_color = Color("#fff3da")
		l.spot_range = 30.0
		l.spot_angle = 34.0
		l.shadow_enabled = sd > 0
		l.position = Vector3(sd * 0.86, 1.0, 4.3)
		l.rotation = Vector3(-0.06, PI, 0)
		body.add_child(l)
		_head_l.append(l)
	for z in [0.4, -2.6, -5.6]:
		var o := OmniLight3D.new()
		o.light_color = Color("#ffe9c4")
		o.omni_range = 3.4
		o.omni_attenuation = 1.2
		o.position = Vector3(0, 2.55, z)
		body.add_child(o)
		_in_l.append(o)
	set_lights(true)

func _label(parent: Node3D, t: String, at: Vector3, ry: float, size: int, col: Color, px := 0.003) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.position = at
	l.rotation.y = ry
	parent.add_child(l)
	return l

class_name CameraRig
extends Node3D
## Third-person orbit camera: mouse look, wall collision (pulls in when geometry blocks the view),
## tighter framing inside excavations, auto-follow behind the truck while driving, screen shake.

var cam: Camera3D
var yaw := PI * 0.75
var pitch := 0.32
var dir := Vector3(0, 0, -1)
var last_mouse := 0.0
var shake_v := 0.0
var steady := Transform3D()   # camera transform without shake
var zoom := 1.0
var sensitivity := 1.0
var _dist := 4.4
var _ads := 0.0
var title_mode := true
var _title_a := 0.0

var _probe := PhysicsShapeQueryParameters3D.new()
var _lift := 0.0   # extra downward tilt that gives the camera room inside an excavation
var _ease = null   # recentre in progress: {p0, p1, y0, y1 (or null), t, dur}

## Ease the view to a comfortable pitch (and optionally a yaw) after a scripted move: a ladder climb,
## getting out of the truck. Any mouse look cancels it, so it never fights the player.
func recenter(p1: float, y1 = null, dur := 0.6) -> void:
	_ease = {"p0": pitch, "p1": p1, "y0": yaw, "y1": y1, "t": 0.0, "dur": maxf(0.05, dur)}

func _ready() -> void:
	var sph := SphereShape3D.new()
	sph.radius = 0.3
	_probe.shape = sph
	_probe.collision_mask = 1
	cam = Camera3D.new()
	cam.fov = 62
	cam.near = 0.08
	cam.far = 2500
	add_child(cam)
	cam.current = true
	var cfg := ConfigFile.new()
	if cfg.load(I18n.SETTINGS) == OK:
		sensitivity = float(cfg.get_value("input", "sensitivity", 1.0))

func shake(v: float) -> void:
	shake_v = minf(1.2, shake_v + v)

func _unhandled_input(e: InputEvent) -> void:
	if title_mode or Game.ui_open:
		return
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Input.is_action_pressed("look_hold"):
			yaw -= e.relative.x * 0.0026 * sensitivity
			pitch = clampf(pitch + e.relative.y * 0.0022 * sensitivity, -0.45, 1.25)
			last_mouse = 0.0
			_ease = null
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom - 0.1, 0.6, 1.8)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom + 0.1, 0.6, 1.8)

func update_title(dt: float) -> void:
	_title_a += dt * 0.04
	cam.global_position = Vector3(cos(_title_a) * 150, 62, sin(_title_a) * 150)
	cam.look_at(Vector3(0, 10, 0))

var free_cam = null   # dev: [position, look_at] overrides the follow camera (screenshot tours)

func update(dt: float) -> void:
	if free_cam != null:
		cam.global_position = free_cam[0]
		cam.look_at(free_cam[1])
		dir = (free_cam[1] - free_cam[0]).normalized()
		return
	var P: Player = Game.player
	var T = Game.truck
	last_mouse += dt
	if _ease != null:
		_ease.t += dt
		var k: float = smoothstep(0.0, 1.0, minf(1.0, _ease.t / _ease.dur))
		pitch = lerpf(_ease.p0, _ease.p1, k)
		if _ease.y1 != null:
			yaw = _ease.y0 + U.ang_diff(_ease.y0, _ease.y1) * k
		if k >= 1.0:
			_ease = null
	var target: Vector3
	var dist: float
	var exclude: Array[RID] = [P.get_rid(), T.get_rid()]
	if P.in_vehicle:
		var tp: Vector3 = T.get_global_transform_interpolated().origin
		target = tp + Vector3(0, 1.9, 0)
		if last_mouse > 1.4:
			yaw += U.ang_diff(yaw, T.yaw + PI) * minf(1.0, dt * 2.5)
			pitch = U.damp(pitch, 0.24, 2, dt)
		dist = (8.8 + absf(T.v) * 0.08) * zoom
	else:
		var pp: Vector3 = P.get_global_transform_interpolated().origin
		var rx := cos(yaw)
		var rz := -sin(yaw)
		var cr := 0.0 if P.climbing != null else P.rig.action_w * 0.25
		# aiming the rifle: tighter over-the-shoulder view
		var ads: float = Game.weapon.ready_k if Game.weapon and P.tool == "ak47" and Game.weapon.aiming else 0.0
		_ads = U.damp(_ads, ads, 10, dt)
		var so := 0.5 + 0.18 * _ads
		target = pp + Vector3(rx * so, 1.62 - cr - 0.04 * _ads, rz * so)
		dist = (3.2 if P.in_pit() else 4.4) * zoom * (1.0 - 0.45 * _ads)
	_dist = U.damp(_dist, dist, 6.0 + 10.0 * _ads, dt)
	var space := get_world_3d().direct_space_state
	_probe.transform = Transform3D(Basis(), target)
	_probe.exclude = exclude
	# in a narrow excavation a level view runs straight into the wall behind and the camera ends up at
	# the back of the head: lift it (look down more) until it has room, rising over the rim if need be.
	# Your own pitch is untouched; the lift eases in and out.
	var lift_want := 0.0
	if not P.in_vehicle and P.in_pit() and _ads < 0.5:
		for extra in [0.0, 0.2, 0.4, 0.6, 0.8]:
			var pe := minf(pitch + extra, 1.3)
			var w2 := target + Vector3(sin(yaw) * cos(pe), sin(pe), cos(yaw) * cos(pe)) * _dist
			_probe.motion = w2 - target
			lift_want = pe - pitch
			if space.cast_motion(_probe)[0] * _dist >= minf(_dist, 2.2):
				break
	_lift = U.damp(_lift, lift_want, 5.0, dt)
	var pv := pitch + _lift
	var cp := cos(pv)
	var want := target + Vector3(sin(yaw) * cp * _dist, sin(pv) * _dist, cos(yaw) * cp * _dist)
	# pull in when a wall is in the way
	# swept sphere, not a ray: a pillar just beside the line of sight still sits inside the near view
	# and would fill half the screen (the depot canopy posts did); the sphere keeps that much clearance
	_probe.motion = want - target
	var frac: PackedFloat32Array = space.cast_motion(_probe)
	var f: float = frac[0]
	if frac[1] <= 0.0:
		# the sphere starts touching something (shoulder against a wall): fall back to the line of sight
		var q := PhysicsRayQueryParameters3D.create(target, want, 1)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		f = (target.distance_to(hit.position) / maxf(0.001, target.distance_to(want))) * 0.9 if hit else 1.0
	if f < 1.0:
		want = target + (want - target) * f
		if (want - target).length() < 0.6:
			want = target + (want - target).normalized() * 0.6
	var gy: float = Game.world.ground_height(want.x, want.z)
	if want.y < gy + 0.35:
		want.y = gy + 0.35
	var pos := want
	# the view before screen shake: aiming (crosshair ray, rifle, torso) uses this, so shake stays a purely
	# visual effect and doesn't jolt the body or the bullets
	if (target - pos).length() > 0.01:
		steady = Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)
	if shake_v > 0:
		var s := shake_v * 0.18
		pos += Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))
		shake_v = maxf(0, shake_v - dt * 2)
	cam.global_position = pos
	if (target - pos).length() > 0.01:
		cam.look_at(target)
	dir = (target - pos).normalized()

class_name OfficeNPC
extends Node3D
## A municipality employee or visitor with a daily routine:
##  "desk"     – sits at a workstation typing, now and then leans back and looks around
##  "reception"– stands behind the counter, types, greets people who walk up
##  "guard"    – stands at a post, scans the lobby, sometimes takes a radio/phone call
##  "talk"     – chats with a partner (alternating talking and listening)
##  "walk"     – walks a loop of waypoints (corridors, stairs, offices), pausing at stops
##  "phone"    – paces slowly while on a call
## Everyone turns their head towards the player when he is close, stops instead of walking
## through him, and has a few lines of dialogue (press E nearby).

var rig: HumanRig
var role := "desk"
var display_name := "Employee"
var lines: Array = []
var line_i := 0
var path: Array = []           # Array[Vector3] world positions (walk)
var stops: Array = []          # wait seconds per waypoint
var wp := 0
var wait := 0.0
var speed := 1.2
var yaw := 0.0
var home := Vector3.ZERO
var partner: OfficeNPC = null
var _t := 0.0
var _phase := 0.0
var _act := ""
var _cur_speed := 0.0
var body: AnimatableBody3D
var talk_cool := 0.0
var _side := 0.0

func setup(variant: String, r: String, pos: Vector3, face: float, nm: String, say: Array) -> OfficeNPC:
	role = r
	display_name = nm
	lines = say
	home = pos
	yaw = face
	rig = HumanRig.new(variant, variant)
	add_child(rig)
	position = pos
	rig.rotation.y = yaw
	_phase = randf() * 6.0
	body = AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.88 if role != "desk" else 0.6
	body.add_child(cs)
	add_child(body)
	return self

func set_path(pts: Array, waits: Array, spd := 1.2) -> void:
	path = pts
	stops = waits
	speed = spd
	wp = 0

func update(dt: float, player_pos: Vector3) -> void:
	_t += dt
	talk_cool = maxf(0.0, talk_cool - dt)
	var me := global_position
	var to_p := player_pos - me
	var pd := Vector2(to_p.x, to_p.z).length()
	var near := pd < 3.2 and absf(to_p.y) < 1.6
	# head look towards the player when close
	if rig.aim_mod:
		var look := 0.0
		if near:
			var ang := atan2(to_p.x, to_p.z)
			look = clampf(wrapf(ang - yaw, -PI, PI), -1.1, 1.1)
		rig.aim_mod.look_yaw = look
	match role:
		"desk":
			var cyc := fmod(_t + _phase, 26.0)
			_act = "sit_idle" if cyc > 21.0 or (near and talk_cool > 0) else "sit_type"
			rig.set_locomotion(0, 0, 0, dt)
		"reception":
			var cyc := fmod(_t + _phase, 14.0)
			_act = "talk" if near or cyc > 11.0 else ("hands" if cyc > 7.0 else "")
			_turn_to(atan2(to_p.x, to_p.z) if near else _home(), dt)
			rig.set_locomotion(0, 0, 0, dt)
		"guard":
			var cyc := fmod(_t + _phase, 30.0)
			_act = "phone" if cyc > 24.0 else ""
			var scan := home_yaw_scan()
			_turn_to(atan2(to_p.x, to_p.z) if near else scan, dt)
			rig.set_locomotion(0, 0, 0, dt)
		"talk":
			var cyc := fmod(_t + _phase, 7.0)
			_act = "talk" if cyc < 3.4 else ""
			if partner:
				var q := partner.global_position - me
				_turn_to(atan2(q.x, q.z), dt)
			rig.set_locomotion(0, 0, 0, dt)
		"phone":
			_act = "phone"
			_walk(dt, player_pos, 0.55)
		"walk":
			_act = ""
			_walk(dt, player_pos, speed)
	rig.set_action(_act, dt)
	rig.rotation.y = yaw
	body.global_position = global_position
	if role in ["walk", "phone"]:
		body.collision_layer = 1 if _cur_speed < 0.08 else 0

var _home_yaw := INF
func _home() -> float:
	if _home_yaw == INF:
		_home_yaw = yaw
	return _home_yaw

func home_yaw_scan() -> float:
	if _home_yaw == INF:
		_home_yaw = yaw
	return _home_yaw + sin((_t + _phase) * 0.25) * 0.7

func _turn_to(target: float, dt: float) -> float:
	var d := wrapf(target - yaw, -PI, PI)
	yaw += d * (1.0 - exp(-4.0 * dt))
	return yaw

func _walk(dt: float, player_pos: Vector3, spd: float) -> void:
	if path.is_empty():
		rig.set_locomotion(0, 0, 0, dt)
		return
	var target: Vector3 = path[wp]
	var me := global_position
	var d := Vector3(target.x - me.x, 0, target.z - me.z)
	var dist := d.length()
	var want := spd
	if wait > 0:
		wait -= dt
		want = 0.0
	elif dist < 0.25:
		wait = float(stops[wp]) if wp < stops.size() else 0.0
		wp = (wp + 1) % path.size()
		want = 0.0 if wait > 0 else spd
	# give way to the player: stop, and step aside (a little) instead of shoving through
	var tp := player_pos - me
	var tpd := Vector2(tp.x, tp.z).length()
	if absf(tp.y) < 1.5 and tpd < 1.3 and (dist < 0.05 or d.normalized().dot(Vector3(tp.x, 0, tp.z).normalized()) > 0.0):
		want = 0.0
		if _side < 0.7 and tpd < 1.0:
			var side := Vector3(-d.z, 0, d.x).normalized() if dist > 0.05 else Vector3(-tp.z, 0, tp.x).normalized()
			if side.dot(Vector3(tp.x, 0, tp.z)) > 0:
				side = -side
			var st := 1.1 * dt
			global_position += side * st
			_side += st
	elif tpd > 2.0:
		_side = maxf(0.0, _side - dt * 0.5)
	_cur_speed = U.damp(_cur_speed, want, 6.0, dt)
	if dist > 0.05 and wait <= 0:
		_turn_to(atan2(d.x, d.z), dt * 1.6)
		var step := minf(_cur_speed * dt, dist)
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		global_position += fwd * step
		# follow stairs / floors: height is interpolated along each path segment
		global_position.y = me.y + (target.y - me.y) * clampf(step / maxf(dist, 0.001), 0.0, 1.0)
	var k := clampf(_cur_speed / maxf(spd, 0.1), 0.0, 1.0)
	rig.anim_speed = clampf(_cur_speed / 1.4, 0.35, 1.3) if k > 0.05 else 1.0
	rig.set_locomotion(3.3 * k, 0.0, 0.0, dt)

func say() -> String:
	if lines.is_empty():
		return ""
	var l: String = lines[line_i % lines.size()]
	line_i += 1
	talk_cool = 6.0
	return l

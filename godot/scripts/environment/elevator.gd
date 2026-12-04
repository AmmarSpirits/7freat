class_name Elevator
extends Node3D
## Glass passenger lift between the ground floor and the first floor. A real moving cab
## (AnimatableBody3D, so the player rides it physically), sliding landing doors on each floor that
## only open when the cab is there, auto-call when someone waits at a landing, and an auto-ride
## when a passenger stands in the cab (or presses E inside it).

signal arrived(floor: int)

var floors: Array[float] = []
var cab: AnimatableBody3D
var size := Vector2(2.3, 2.3)
var y := 0.0
var cur := 0
var target := 0
var state := "idle"         # idle, closing, moving, opening
var timer := 0.0
var ride_t := 0.0
var landing_doors: Array = []   # per floor: [left, right] Node3D
var door_t: Array[float] = []
var door_block: Array[CollisionShape3D] = []
var front_z := 0.0
var speed := 1.25

func setup(fl: Array[float], w: float, d: float, M: Dictionary) -> Elevator:
	floors = fl
	size = Vector2(w, d)
	y = floors[0]
	cab = AnimatableBody3D.new()
	cab.sync_to_physics = true
	add_child(cab)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w - 0.08, 0.2, d - 0.08)
	cs.shape = bs
	cs.position.y = -0.1
	cab.add_child(cs)
	var floor_m := MeshInstance3D.new()
	floor_m.mesh = U.box(w - 0.08, 0.2, d - 0.08)
	floor_m.material_override = M.cab_floor
	floor_m.position.y = -0.1
	cab.add_child(floor_m)
	var roof := MeshInstance3D.new()
	roof.mesh = U.box(w - 0.08, 0.12, d - 0.08)
	roof.material_override = M.frame
	roof.position.y = 2.6
	cab.add_child(roof)
	var lamp := MeshInstance3D.new()
	lamp.mesh = U.box(w * 0.6, 0.02, d * 0.6)
	lamp.material_override = M.light
	lamp.position.y = 2.53
	cab.add_child(lamp)
	# back handrail and corner posts (the cab itself is glass on three sides)
	var rail := MeshInstance3D.new()
	rail.mesh = U.box(w - 0.3, 0.04, 0.04)
	rail.material_override = M.chrome_m
	rail.position = Vector3(0, 0.95, -d / 2 + 0.12)
	cab.add_child(rail)
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var post := MeshInstance3D.new()
		post.mesh = U.box(0.06, 2.6, 0.06)
		post.material_override = M.frame
		post.position = Vector3(c.x * (w / 2 - 0.07), 1.3, c.y * (d / 2 - 0.07))
		cab.add_child(post)
	# landing doors (front side, +Z) on every floor
	front_z = d / 2
	for i in floors.size():
		var pair := []
		for s in [-1, 1]:
			var leaf := MeshInstance3D.new()
			leaf.mesh = U.box(0.62, 2.25, 0.04)
			leaf.material_override = M.lift_door
			leaf.position = Vector3(s * 0.31, floors[i] + 1.125, front_z + 0.04)
			add_child(leaf)
			pair.append(leaf)
		landing_doors.append(pair)
		door_t.append(0.0)
		var sb := StaticBody3D.new()
		add_child(sb)
		var bc := CollisionShape3D.new()
		var bb := BoxShape3D.new()
		bb.size = Vector3(1.3, 2.3, 0.1)
		bc.shape = bb
		bc.position = Vector3(0, floors[i] + 1.15, front_z + 0.04)
		sb.add_child(bc)
		door_block.append(bc)
	_apply()
	return self

func _apply() -> void:
	cab.position = Vector3(0, y, 0)

func inside(p: Vector3) -> bool:
	var l := to_local(p)
	return absf(l.x) < size.x / 2 - 0.05 and absf(l.z) < size.y / 2 - 0.05 and absf(l.y - y) < 1.2

func waiting_at(p: Vector3) -> int:
	var l := to_local(p)
	if absf(l.x) > 1.6 or l.z < front_z or l.z > front_z + 2.6:
		return -1
	for i in floors.size():
		if absf(l.y - floors[i]) < 1.2:
			return i
	return -1

func call_to(i: int) -> void:
	if state == "idle" and i != cur:
		target = i
		state = "closing"
		timer = 0.0

func ride() -> void:
	call_to(1 - cur if floors.size() == 2 else (cur + 1) % floors.size())

func update(dt: float, actors: Array, player_pos: Vector3) -> void:
	var rider := inside(player_pos)
	match state:
		"idle":
			if rider:
				ride_t += dt
				if ride_t > 1.6:
					ride()
			else:
				ride_t = 0.0
				for a in actors:
					var w := waiting_at(a)
					if w >= 0 and w != cur:
						call_to(w)
						break
		"closing":
			timer += dt
			if timer > 0.7:
				state = "moving"
				Sfx.play("door", global_position + Vector3(0, y + 1, 0), 0.3)
		"moving":
			var ty: float = floors[target]
			y = move_toward(y, ty, speed * dt)
			_apply()
			if absf(y - ty) < 0.001:
				cur = target
				state = "opening"
				timer = 0.0
				Sfx.play("click", global_position + Vector3(0, y + 1, 0), 0.6)
				arrived.emit(cur)
		"opening":
			timer += dt
			if timer > 0.5:
				state = "idle"
				ride_t = -1.5
	# landing doors: open only where the cab is parked and idle/opening
	for i in floors.size():
		var want := 1.0 if (i == cur and state in ["idle", "opening"]) else 0.0
		door_t[i] = move_toward(door_t[i], want, dt * 1.8)
		var e := door_t[i] * door_t[i] * (3.0 - 2.0 * door_t[i])
		landing_doors[i][0].position.x = -0.31 - e * 0.6
		landing_doors[i][1].position.x = 0.31 + e * 0.6
		door_block[i].disabled = door_t[i] > 0.7

func status() -> String:
	if state == "moving" or state == "closing":
		return "Lift moving…"
	return "Lift — ground floor" if cur == 0 else "Lift — first floor"

class_name Door
extends Node3D
## Automatic door. "slide": a pair of glass leaves that part when someone approaches (main entrance,
## blocks the doorway while closed). "swing": a single hinged leaf that swings away from whoever
## walks up to it (interior rooms). Doors open for the player and for NPCs passed to update().

var kind := "swing"
var width := 1.0
var height := 2.2
var radius := 2.4
var t := 0.0
var _dir := 1.0
var leaves: Array[Node3D] = []
var blocker: CollisionShape3D
var sound := true

## axis: "x" when the door plane runs along X (walk through along Z), "z" otherwise.
func setup(k: String, w: float, h: float, axis: String, M: Dictionary) -> Door:
	kind = k
	width = w
	height = h
	if axis == "z":
		rotation.y = PI / 2
	if kind == "slide":
		for s in [-1, 1]:
			var leaf := Node3D.new()
			add_child(leaf)
			leaf.position.x = s * w / 4
			var glass := MeshInstance3D.new()
			glass.mesh = U.box(w / 2 - 0.02, h - 0.06, 0.03)
			glass.material_override = M.glass_door
			glass.position.y = h / 2
			glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			leaf.add_child(glass)
			for e in [[0, h - 0.03, w / 2, 0.06], [0, 0.03, w / 2, 0.06], [-s * (w / 4 - 0.025), h / 2, 0.05, h]]:
				var fr := MeshInstance3D.new()
				fr.mesh = U.box(e[2], e[3], 0.05)
				fr.material_override = M.frame
				fr.position = Vector3(e[0], e[1], 0)
				leaf.add_child(fr)
			var bar := MeshInstance3D.new()
			bar.mesh = U.box(0.03, 0.9, 0.06)
			bar.material_override = M.chrome_m
			bar.position = Vector3(-s * (w / 4 - 0.12), 1.05, 0)
			leaf.add_child(bar)
			leaves.append(leaf)
		var sb := StaticBody3D.new()
		add_child(sb)
		blocker = CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(w, h, 0.12)
		blocker.shape = bs
		blocker.position.y = h / 2
		sb.add_child(blocker)
	else:
		var hinge := Node3D.new()
		add_child(hinge)
		hinge.position.x = -w / 2
		var leaf := MeshInstance3D.new()
		leaf.mesh = Furniture.rbox(w - 0.04, h - 0.02, 0.045, 0.01)
		leaf.material_override = M.door_wood
		leaf.position = Vector3(w / 2, h / 2, 0)
		hinge.add_child(leaf)
		var handle := MeshInstance3D.new()
		handle.mesh = U.box(0.14, 0.025, 0.05)
		handle.material_override = M.chrome_m
		handle.position = Vector3(w - 0.14, 1.02, 0.04)
		hinge.add_child(handle)
		var h2 := handle.duplicate()
		h2.position.z = -0.04
		hinge.add_child(h2)
		leaves.append(hinge)
	return self

func update(dt: float, actors: Array) -> void:
	var near := false
	var side := 0.0
	var me := global_position
	var fwd := global_transform.basis.z
	for a in actors:
		var p: Vector3 = a
		if absf(p.y - me.y) > 2.0:
			continue
		var d := Vector2(p.x - me.x, p.z - me.z).length()
		if d < radius:
			near = true
			side = signf((p - me).dot(fwd))
			break
	var was := t
	if near and t < 0.05 and side != 0.0:
		_dir = -side      # swing away from the person
	t = move_toward(t, 1.0 if near else 0.0, dt * (1.6 if kind == "slide" else 1.9))
	if sound and was < 0.01 and t > 0.0 and Game.started:
		Sfx.play("door", me + Vector3(0, 1, 0), 0.35 if kind == "slide" else 0.25)
	var e := t * t * (3.0 - 2.0 * t)
	if kind == "slide":
		for i in leaves.size():
			var s := -1.0 if i == 0 else 1.0
			leaves[i].position.x = s * (width / 4 + e * width / 2 * 0.92)
		blocker.disabled = t > 0.35
	else:
		leaves[0].rotation.y = _dir * e * 1.75

func is_open() -> bool:
	return t > 0.6

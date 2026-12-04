class_name Markers
extends Node3D
## Floating diamond + ground ring that mark task targets. Green = ready, amber = needs something,
## red = wrong tool. Drawn on top of geometry so targets inside pits stay visible.

var pool := []

func _ready() -> void:
	var dia := SphereMesh.new()
	dia.radius = 0.16
	dia.height = 0.4
	dia.radial_segments = 4
	dia.rings = 2
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.52
	ring.rings = 32
	ring.ring_segments = 4
	for i in 12:
		var g := Node3D.new()
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.no_depth_test = true
		dm.albedo_color = Color("#35e08a")
		dm.render_priority = 10
		var d := U.mesh_node(dia, dm, Vector3(0, 1.25, 0), g, false)
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color = Color(0.2, 0.88, 0.54, 0.7)
		var r := U.mesh_node(ring, rm, Vector3(0, 0.03, 0), g, false)
		r.scale = Vector3(1, 0.1, 1)
		g.visible = false
		add_child(g)
		pool.append({"g": g, "d": d, "r": r, "dm": dm, "rm": rm})

## list of {pos: Vector3, ok: bool, warn: bool, r: float}
func show_list(list: Array) -> void:
	for i in pool.size():
		var P: Dictionary = pool[i]
		var g: Node3D = P.g
		if i >= list.size():
			g.visible = false
			continue
		var t: Dictionary = list[i]
		g.visible = true
		g.global_position = t.pos
		P.d.position.y = 1.25 + sin(Game.time * 3 + i) * 0.1
		P.d.rotation.y = Game.time * 2
		var c := Color("#35e08a") if t.ok else (Color("#ff5a3c") if t.warn else Color("#f2b01e"))
		P.dm.albedo_color = c
		P.rm.albedo_color = Color(c.r, c.g, c.b, 0.7)
		var rs: float = (t.r / 0.5 * 0.6) if t.get("r", 0.0) > 0 else 1.0
		P.r.scale = Vector3(rs, 0.1, rs)

extends Node3D
## Ambient traffic: sedans, SUVs and pickups driving on the right-hand lanes of the grid, turning at
## junctions, stopping for work zones / the truck / pedestrians, and honking + U-turning if stuck.

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
var W
var cars := []

func setup(world) -> void:
	W = world
	var cols := ["#f4f4f4", "#d9d9d9", "#1b1b1b", "#8c1c1c", "#2b4a7a", "#c9b28a", "#6b6f73", "#f4f4f4", "#3a5a40", "#ffffff", "#9a9a9a", "#5a2a2a", "#e8e4da", "#202a36", "#b9b9b9", "#f4f4f4"]
	for n in 16:
		var kind: String = ["sedan", "suv", "pickup", "suv"][n % 4]
		var car := _car_model(Color(cols[n]), kind)
		add_child(car)
		var c := {"node": car, "ni": 1 + (n % 4), "nk": 1 + (n / 4) % 4, "dir": DIRS[n % 4], "t": randf(), "speed": randf_range(8, 11.5), "wait": 0.0}
		_pick_next(c, true)
		cars.append(c)

func _car_model(col: Color, kind: String) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = 16
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	var length := 4.4 if kind == "sedan" else 4.9
	sh.size = Vector3(1.9, 1.5, length)
	cs.shape = sh
	cs.position = Vector3(0, 0.85, 0)
	b.add_child(cs)
	var paint := U.mat(col, 0.22, 0.3)
	paint.clearcoat_enabled = true
	var glass := U.mat(Color("#1d2a33"), 0.05, 0.5)
	var dark := U.mat(Color("#151515"), 0.8)
	match kind:
		"sedan":
			U.mesh_node(U.box(1.85, 0.62, 4.4), paint, Vector3(0, 0.66, 0), b)
			U.mesh_node(U.box(1.68, 0.55, 2.2), glass, Vector3(0, 1.22, -0.15), b)
			U.mesh_node(U.box(1.66, 0.06, 2.0), paint, Vector3(0, 1.5, -0.15), b)
		"suv":
			U.mesh_node(U.box(1.95, 0.85, 4.9), paint, Vector3(0, 0.82, 0), b)
			U.mesh_node(U.box(1.85, 0.62, 3.2), glass, Vector3(0, 1.55, -0.35), b)
			U.mesh_node(U.box(1.86, 0.08, 3.1), paint, Vector3(0, 1.9, -0.35), b)
			U.mesh_node(U.box(1.5, 0.05, 2.4), dark, Vector3(0, 1.97, -0.35), b)
		"pickup":
			U.mesh_node(U.box(1.9, 0.75, 4.9), paint, Vector3(0, 0.78, 0), b)
			U.mesh_node(U.box(1.85, 0.62, 1.7), glass, Vector3(0, 1.45, 0.55), b)
			U.mesh_node(U.box(1.86, 0.06, 1.6), paint, Vector3(0, 1.78, 0.55), b)
			U.mesh_node(U.box(1.8, 0.1, 2.0), dark, Vector3(0, 1.17, -1.3), b)
	var hl := U.emissive(Color("#fff6d0"), 1.5)
	var tl := U.emissive(Color("#aa1010"), 1.2)
	var half := length / 2 + 0.01
	for x in [-0.62, 0.62]:
		U.mesh_node(U.box(0.38, 0.14, 0.05), hl, Vector3(x, 0.82, half), b, false)
		U.mesh_node(U.box(0.38, 0.14, 0.05), tl, Vector3(x, 0.85, -half), b, false)
	var wheel := U.cyl(0.36, 0.36, 0.26, 14)
	for p in [Vector3(-0.92, 0.36, length * 0.32), Vector3(0.92, 0.36, length * 0.32), Vector3(-0.92, 0.36, -length * 0.32), Vector3(0.92, 0.36, -length * 0.32)]:
		var w := U.mesh_node(wheel, dark, p, b)
		w.rotation.z = PI / 2
	b.set_meta("hl", hl)
	return b

func _pick_next(c: Dictionary, first := false) -> void:
	var opts := []
	for d in DIRS:
		var ti: int = c.ni + d.x
		var tk: int = c.nk + d.y
		if ti < 0 or ti > W.N or tk < 0 or tk > W.N:
			continue
		if not first and d == -c.dir:
			continue
		opts.append(d)
	if opts.is_empty():
		for d in DIRS:
			var ti: int = c.ni + d.x
			var tk: int = c.nk + d.y
			if ti >= 0 and ti <= W.N and tk >= 0 and tk <= W.N:
				opts.append(d)
	c.dir = U.pick(opts)
	c.t = 0.0

## obstacles: [{x, z, ahead, w}]
func update(dt: float, obstacles: Array, minute: float, night: float) -> void:
	W.update_lights(minute)
	for c in cars:
		var R: Array = W.R
		var d: Vector2i = c.dir
		var fx := float(d.x)
		var fz := float(d.y)
		var rx := -fz
		var rz := fx
		var x := lerpf(R[c.ni], R[c.ni + d.x], c.t) + rx * 3.5
		var z := lerpf(R[c.nk], R[c.nk + d.y], c.t) + rz * 3.5
		var blocked := false
		for o in obstacles:
			var dx: float = o.x - x
			var dz: float = o.z - z
			var ahead := dx * fx + dz * fz
			var side := absf(dx * rx + dz * rz)
			if ahead > 0 and ahead < o.get("ahead", 11.0) and side < o.get("w", 2.6):
				blocked = true
				break
		if not blocked:
			for o in cars:
				if o == c:
					continue
				var p: Vector3 = o.node.position
				var dx := p.x - x
				var dz := p.z - z
				var ahead := dx * fx + dz * fz
				if ahead > 0 and ahead < 8 and absf(dx * rx + dz * rz) < 1.6:
					blocked = true
					break
		if blocked:
			c.wait += dt
			if c.wait > 5:
				c.ni += d.x
				c.nk += d.y
				c.dir = -d
				c.t = 1.0 - c.t
				c.wait = 0.0
				if randf() < 0.5:
					Sfx.play("horn", Vector3(x, 1, z), 0.5)
		else:
			c.wait = 0.0
			c.t += (c.speed * dt) / W.P
		if c.t >= 1.0:
			c.ni += c.dir.x
			c.nk += c.dir.y
			_pick_next(c)
		var d2: Vector2i = c.dir
		var nx := lerpf(R[c.ni], R[c.ni + d2.x], c.t) - d2.y * 3.5
		var nz := lerpf(R[c.nk], R[c.nk + d2.y], c.t) + d2.x * 3.5
		var node: AnimatableBody3D = c.node
		node.position = Vector3(nx, 0.02, nz)
		var want := atan2(float(d2.x), float(d2.y))
		node.rotation.y += U.ang_diff(node.rotation.y, want) * minf(1.0, dt * 8)
		var hl: StandardMaterial3D = node.get_meta("hl")
		hl.emission_energy_multiplier = 1.0 + night * 4.0

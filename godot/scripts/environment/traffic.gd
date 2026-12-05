extends Node3D
## Ambient traffic: sedans, SUVs, hatchbacks, pickups, vans and taxis driving on the right-hand lanes of the grid, turning at
## junctions, stopping for work zones / the truck / pedestrians, and honking + U-turning if stuck.

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
var W
var cars := []

func setup(world) -> void:
	W = world
	var cols := ["#f4f4f4", "#d9d9d9", "#1b1b1b", "#8c1c1c", "#2b4a7a", "#c9b28a", "#6b6f73", "#f4f4f4", "#3a5a40", "#ffffff", "#9a9a9a", "#5a2a2a", "#e8e4da", "#202a36", "#b9b9b9", "#f4f4f4"]
	for n in 16:
		var kind: String = ["sedan", "suv", "hatch", "pickup", "sedan", "van", "taxi", "suv"][n % 8]
		var car := _car_model(Color(cols[n]), kind)
		add_child(car)
		var c := {"node": car, "ni": 1 + (n % 4), "nk": 1 + (n / 4) % 4, "dir": DIRS[n % 4], "t": randf(), "speed": randf_range(8, 11.5), "v": 0.0, "wait": 0.0}
		_pick_next(c, true)
		cars.append(c)

func _car_model(col: Color, kind: String) -> AnimatableBody3D:
	return CarModel.make(col, kind)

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
		# ease towards cruising speed, brake firmly when blocked (brake lights follow)
		var v0: float = c.v
		c.v = maxf(0.0, c.v - 14.0 * dt) if blocked else minf(c.speed, c.v + 3.2 * dt)
		if blocked:
			c.wait += dt
			if c.wait > 5:
				c.ni += d.x
				c.nk += d.y
				c.dir = -d
				c.t = 1.0 - c.t
				c.wait = 0.0
				c.v = 0.0
				if randf() < 0.5:
					Sfx.play("horn", Vector3(x, 1, z), 0.5)
		else:
			c.wait = 0.0
		c.t += (c.v * dt) / W.P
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
		var tl: StandardMaterial3D = node.get_meta("tail")
		tl.emission_energy_multiplier = 4.0 if (c.v < v0 - 0.001 or (blocked and c.v < 0.5)) else 0.4 + night * 1.2
		CarModel.spin_wheels(node, c.v * dt)

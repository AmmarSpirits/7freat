extends Node3D
## Ambient traffic: sedans, SUVs, hatchbacks, pickups, vans and taxis driving on the right-hand lanes of the grid, turning at
## junctions, stopping at red lights (queueing behind each other), stopping for work zones / the truck /
## pedestrians, and honking + U-turning only if stuck behind something that isn't a red light.

const STOP_BACK := 10.5   # car centre to junction centre when waiting at the stop line (m)
const BRAKE := 4.5        # comfortable braking for lights and queues (m/s²)
const GAP := 7.0          # centre-to-centre distance when queued behind another car (m)

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
var W
var cars := []
var sig_t := 0.0          # signal clock (s); runs on the title screen too

func setup(world) -> void:
	W = world
	var cols := ["#f4f4f4", "#d9d9d9", "#1b1b1b", "#8c1c1c", "#2b4a7a", "#c9b28a", "#6b6f73", "#f4f4f4", "#3a5a40", "#ffffff", "#9a9a9a", "#5a2a2a", "#e8e4da", "#202a36", "#b9b9b9", "#f4f4f4"]
	for n in 16:
		var kind: String = ["sedan", "suv", "hatch", "pickup", "sedan", "van", "taxi", "suv"][n % 8]
		var car := _car_model(Color(cols[n]), kind)
		add_child(car)
		var c := {"node": car, "ni": 1 + (n % 4), "nk": 1 + (n / 4) % 4, "dir": DIRS[n % 4], "t": randf(), "speed": randf_range(8, 11.5), "v": 0.0, "wait": 0.0, "queued": false, "red": false}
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
func update(dt: float, obstacles: Array, _minute: float, night: float) -> void:
	sig_t += dt
	W.update_lights(sig_t)
	for c in cars:
		var R: Array = W.R
		var d: Vector2i = c.dir
		var fx := float(d.x)
		var fz := float(d.y)
		var rx := -fz
		var rz := fx
		var x := lerpf(R[c.ni], R[c.ni + d.x], c.t) + rx * 3.5
		var z := lerpf(R[c.nk], R[c.nk + d.y], c.t) + rz * 3.5
		# hard obstacles (work zones, the truck, the player, drive-thru queues)
		var blocked := false
		for o in obstacles:
			var dx: float = o.x - x
			var dz: float = o.z - z
			var ahead := dx * fx + dz * fz
			var side := absf(dx * rx + dz * rz)
			if ahead > 0 and ahead < o.get("ahead", 11.0) and side < o.get("w", 2.6):
				blocked = true
				break
		# speed cap from the car ahead in the same lane: ease into a queue rather than stamp on the brakes
		var vmax: float = c.speed
		var lead = null
		var lead_gap := 22.0
		for o in cars:
			if o == c:
				continue
			var p: Vector3 = o.node.position
			var dx := p.x - x
			var dz := p.z - z
			var ahead := dx * fx + dz * fz
			if ahead > 0 and ahead < lead_gap and absf(dx * rx + dz * rz) < 1.6:
				lead_gap = ahead
				lead = o
		if lead != null:
			vmax = minf(vmax, sqrt(2.0 * BRAKE * maxf(0.0, lead_gap - GAP)))
			if lead_gap < GAP - 1.5:
				blocked = true
		# the signal at the junction this car is driving towards: stop at the line on red, and on amber
		# unless it is too close to stop comfortably (then it clears the junction)
		c.red = false
		var j: int = W.signal_at(c.ni + d.x, c.nk + d.y)
		if j >= 0:
			var st: int = W.signal_state(j, d.y != 0, sig_t)
			var to_line: float = (1.0 - c.t) * W.P - STOP_BACK
			if st != W.SIG_GREEN_ST and to_line > -0.5:
				if st == W.SIG_RED_ST or c.v * c.v / (2.0 * 6.0) < to_line + 0.5:
					c.red = true
					vmax = minf(vmax, sqrt(2.0 * BRAKE * maxf(0.0, to_line)))
		# waiting at a red light, or in the queue behind one, is not being stuck
		c.queued = c.red or (lead != null and lead_gap < GAP + 3.0 and lead.queued)
		# ease towards the allowed speed, brake firmly when blocked (brake lights follow)
		var v0: float = c.v
		if blocked:
			c.v = maxf(0.0, c.v - 14.0 * dt)
		elif c.v > vmax:
			c.v = maxf(vmax, c.v - 9.0 * dt)
		else:
			c.v = minf(vmax, c.v + 3.2 * dt)
		if (blocked or c.v < 0.3) and not c.queued:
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
		tl.emission_energy_multiplier = 4.0 if (c.v < v0 - 0.001 or c.v < 0.5) else 0.4 + night * 1.2
		CarModel.spin_wheels(node, c.v * dt)

extends Node3D
## Ambient traffic: sedans, SUVs, hatchbacks, pickups, vans and taxis driving on the right-hand lanes of the grid, turning at
## junctions, stopping at red lights (queueing behind each other), stopping for work zones / the truck /
## pedestrians, and honking + U-turning only if stuck behind something that isn't a red light.

const STOP_BACK := 10.5   # car centre to junction centre when waiting at the stop line (m)
const BRAKE := 4.5        # comfortable braking for lights and queues (m/s²)
const GAP := 7.0          # centre-to-centre distance when queued behind another car (m)
const TURN_E := 7.0       # turns start/end this far from the junction centre (inside the junction box)
const A_LAT := 4.0        # comfortable sideways acceleration through a turn (m/s²)
const LANE := 3.5         # lane centre offset from the road centre line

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
		var c := {"node": car, "ni": 1 + (n % 4), "nk": 1 + (n / 4) % 4, "dir": DIRS[n % 4], "t": randf(), "speed": randf_range(8, 11.5), "v": 0.0, "wait": 0.0, "queued": false, "red": false, "turn": null, "nxt": Vector2i.ZERO}
		_pick_next(c, true)
		c.t = randf() * (1.0 - TURN_E / W.P)
		cars.append(c)

func _car_model(col: Color, kind: String) -> AnimatableBody3D:
	return CarModel.make(col, kind)

## the way a car leaves junction (ji, jk) when arriving along d: any road but back, unless it is a dead end
func _next_dir(ji: int, jk: int, d: Vector2i) -> Vector2i:
	var opts := []
	for e in DIRS:
		var ti: int = ji + e.x
		var tk: int = jk + e.y
		if ti < 0 or ti > W.N or tk < 0 or tk > W.N or e == -d:
			continue
		opts.append(e)
	return U.pick(opts) if not opts.is_empty() else -d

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
	c.dir = U.pick(opts)
	c.t = 0.0
	c.turn = null
	c.nxt = _next_dir(c.ni + c.dir.x, c.nk + c.dir.y, c.dir)

## put a car on a segment (tests, respawns): clears any turn in progress and picks where it goes next
func place_car(c: Dictionary, ni: int, nk: int, dir: Vector2i, t: float) -> void:
	c.ni = ni
	c.nk = nk
	c.dir = dir
	c.t = t
	c.turn = null
	c.nxt = _next_dir(ni + dir.x, nk + dir.y, dir)

static func _right(d: Vector2i) -> Vector2:
	return Vector2(-d.y, d.x)

## lane centre on the segment from junction (ni, nk) along d, at fraction t
func _lane_pt(ni: int, nk: int, d: Vector2i, t: float) -> Vector2:
	var R: Array = W.R
	return Vector2(lerpf(R[ni], R[ni + d.x], t), lerpf(R[nk], R[nk + d.y], t)) + _right(d) * LANE

## turning radius of the path from d onto e (right turns are tight, left turns sweep wide)
func _turn_radius(d: Vector2i, e: Vector2i) -> float:
	if e == d:
		return 1000.0
	if e == -d:
		return LANE
	return TURN_E - LANE if Vector2(e) == _right(d) else TURN_E + LANE

func _turn_speed(c: Dictionary) -> float:
	return minf(c.speed, sqrt(A_LAT * _turn_radius(c.dir, c.nxt)))

static func _bez(p: Array, u: float) -> Vector2:
	var a: Vector2 = p[0].lerp(p[1], u)
	var b: Vector2 = p[1].lerp(p[2], u)
	var cc: Vector2 = p[2].lerp(p[3], u)
	var ab := a.lerp(b, u)
	return ab.lerp(b.lerp(cc, u), u)

static func _bez_d(p: Array, u: float) -> Vector2:
	var v := 1.0 - u
	return 3.0 * v * v * (p[1] - p[0]) + 6.0 * v * u * (p[2] - p[1]) + 3.0 * u * u * (p[3] - p[2])

## a cubic path from p0 heading d0 to p3 heading d3; handles of length k (0.5523 r is a quarter circle)
func _make_turn(p0: Vector2, d0: Vector2, p3: Vector2, d3: Vector2, k: float, vt: float, after: Dictionary) -> Dictionary:
	var pts := [p0, p0 + d0 * k, p3 - d3 * k, p3]
	var L := 0.0
	var prev := p0
	for i in range(1, 17):
		var q := _bez(pts, i / 16.0)
		L += prev.distance_to(q)
		prev = q
	return {"p": pts, "u": 0.0, "len": maxf(L, 0.5), "vt": vt, "after": after}

## through the junction ahead: from the lane TURN_E before its centre to the new lane TURN_E after it
func _start_turn(c: Dictionary) -> void:
	var d: Vector2i = c.dir
	var e: Vector2i = c.nxt
	var ji: int = c.ni + d.x
	var jk: int = c.nk + d.y
	var J := Vector2(W.R[ji], W.R[jk])
	var p0 := J + _right(d) * LANE - Vector2(d) * TURN_E
	var p3 := J + _right(e) * LANE + Vector2(e) * TURN_E
	var r := _turn_radius(d, e)
	var k := TURN_E * 1.1 if e == -d else 0.5523 * r
	c.turn = _make_turn(p0, Vector2(d), p3, Vector2(e), k, _turn_speed(c), {"ni": ji, "nk": jk, "dir": e, "t": TURN_E / W.P})

## Clear a spot (the story places the truck in a live lane): any car within `r` m of `p` is moved to
## a segment well away from it, and its stop/turn state is reset.
func clear_around(p: Vector3, r := 9.0) -> int:
	return clear_along(p, p, r)

## The same along a route (a scripted drive from `a` to `b`): every car within `r` m of the segment
## goes to a lane at least 40 m from any point of it.
func clear_along(a: Vector3, b: Vector3, r := 9.0) -> int:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var moved := 0
	for c in cars:
		var n: Node3D = c.node
		if _seg_dist(Vector2(n.position.x, n.position.z), a2, b2) > r:
			continue
		for attempt in 32:
			var ni := randi_range(0, W.N)
			var nk := randi_range(0, W.N)
			var d: Vector2i = DIRS[randi() % 4]
			if ni + d.x < 0 or ni + d.x > W.N or nk + d.y < 0 or nk + d.y > W.N:
				continue
			var t := randf_range(0.2, 0.7)
			var q := _lane_pt(ni, nk, d, t)
			if _seg_dist(q, a2, b2) < 40.0:
				continue
			place_car(c, ni, nk, d, t)
			c.v = 0.0
			c.wait = 0.0
			c.queued = false
			n.position = Vector3(q.x, 0.02, q.y)
			moved += 1
			break
	return moved

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))

## obstacles: [{x, z, ahead, w, r}] (r optional: the obstacle's half-width, kept clear of while swinging round)
func update(dt: float, obstacles: Array, _minute: float, night: float) -> void:
	sig_t += dt
	W.update_lights(sig_t)
	for c in cars:
		var d: Vector2i = c.dir
		# where the car is and which way it faces: on its lane, or part-way round a turn
		var pos: Vector2
		var fwd: Vector2
		if c.turn != null:
			pos = _bez(c.turn.p, c.turn.u)
			fwd = _bez_d(c.turn.p, c.turn.u).normalized()
		else:
			pos = _lane_pt(c.ni, c.nk, d, c.t)
			fwd = Vector2(d)
		var x := pos.x
		var z := pos.y
		var fx := fwd.x
		var fz := fwd.y
		var rx := -fz
		var rz := fx
		# hard obstacles (work zones, the truck, the player, drive-thru queues)
		# swinging round (stuck U-turn): the path bulges ~3.4 m forward, so only what is that close blocks it
		var uturn: bool = c.turn != null and c.turn.get("uturn", false)
		var blocked := false
		for o in obstacles:
			var dx: float = o.x - x
			var dz: float = o.z - z
			var ahead := dx * fx + dz * fz
			var side := absf(dx * rx + dz * rz)
			# r: the obstacle's own half-width along our path (the truck's body around its axis points)
			var lim: float = minf(o.get("ahead", 11.0), 4.5 + o.get("r", 0.0)) if uturn else o.get("ahead", 11.0)
			# a point already alongside our own front (less than 1.6 m ahead, more than 1 m to the side)
			# is something we are passing, not something to stop for: stopping there would leave us
			# parked across the truck's nose, each waiting for the other
			if ahead < 1.6 and side > 1.0:
				continue
			if ahead > 0 and ahead < lim and side < o.get("w", 2.6):
				blocked = true
				break
		# speed cap from the car ahead in the same lane: ease into a queue rather than stamp on the brakes
		var vmax: float = c.speed
		var lead = null
		var lead_gap := 22.0
		for o in cars:
			if o == c:
				continue
			# only traffic going our way is "the car ahead"; crossing traffic is the signals' job (two
			# cars turning through one junction would otherwise each wait for the other for ever)
			var oy: float = o.node.rotation.y
			if sin(oy) * fx + cos(oy) * fz < 0.5:
				continue
			var p: Vector3 = o.node.position
			var dx := p.x - x
			var dz := p.z - z
			var ahead := dx * fx + dz * fz
			if ahead > 0 and ahead < lead_gap and absf(dx * rx + dz * rz) < 1.6:
				lead_gap = ahead
				lead = o
		if lead != null and uturn:
			if lead_gap < 4.5:
				blocked = true
		elif lead != null:
			vmax = minf(vmax, sqrt(2.0 * BRAKE * maxf(0.0, lead_gap - GAP)))
			if lead_gap < GAP - 1.5:
				blocked = true
		# the signal at the junction this car is driving towards: stop at the line on red, and on amber
		# unless it is too close to stop comfortably (then it clears the junction)
		c.red = false
		# slow for the turn ahead (or hold the turn speed through it)
		if c.turn != null:
			vmax = minf(vmax, c.turn.vt)
		elif c.nxt != d:
			var to_turn: float = (1.0 - c.t) * W.P - TURN_E
			var vt := _turn_speed(c)
			vmax = minf(vmax, sqrt(vt * vt + 2.0 * BRAKE * maxf(0.0, to_turn)))
		var j: int = W.signal_at(c.ni + d.x, c.nk + d.y) if c.turn == null else -1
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
		if (blocked or c.v < 0.3) and not c.queued and c.turn == null:
			c.wait += dt
			if c.wait > 5:
				# stuck behind something that won't move: swing round onto the opposite lane (a tight
				# U-turn path, not a jump), then carry on the other way
				var back := -d
				c.turn = _make_turn(pos, fwd, pos + _right(d) * (-2.0 * LANE), Vector2(back), 4.5, 3.0,
					{"ni": c.ni + d.x, "nk": c.nk + d.y, "dir": back, "t": 1.0 - c.t})
				c.turn.uturn = true
				c.wait = 0.0
				c.v = 0.0
				if randf() < 0.5:
					Sfx.play("horn", Vector3(x, 1, z), 0.5)
		elif c.turn != null and (blocked or c.v < 0.3) and not c.queued:
			# boxed in part-way round a turn (or the swing round): finish it at once rather than block the junction
			c.wait += dt
			if c.wait > 5:
				var a0: Dictionary = c.turn.after
				place_car(c, a0.ni, a0.nk, a0.dir, a0.t)
				c.wait = 0.0
		else:
			c.wait = 0.0
		var step: float = c.v * dt
		if c.turn != null:
			c.turn.u += step / c.turn.len
			if c.turn.u >= 1.0:
				var over: float = (c.turn.u - 1.0) * c.turn.len
				var a: Dictionary = c.turn.after
				place_car(c, a.ni, a.nk, a.dir, a.t + over / W.P)
		else:
			c.t += step / W.P
			if c.nxt != c.dir and (1.0 - c.t) * W.P <= TURN_E:
				var over2: float = TURN_E - (1.0 - c.t) * W.P
				_start_turn(c)
				c.turn.u = over2 / c.turn.len
			elif c.t >= 1.0:
				# straight on through the junction
				place_car(c, c.ni + c.dir.x, c.nk + c.dir.y, c.dir, c.t - 1.0)
		var npos: Vector2
		var nfwd: Vector2
		if c.turn != null:
			npos = _bez(c.turn.p, minf(c.turn.u, 1.0))
			nfwd = _bez_d(c.turn.p, minf(c.turn.u, 1.0))
		else:
			npos = _lane_pt(c.ni, c.nk, c.dir, c.t)
			nfwd = Vector2(c.dir)
		var node: AnimatableBody3D = c.node
		node.position = Vector3(npos.x, 0.02, npos.y)
		if nfwd.length_squared() > 1e-6:
			node.rotation.y = atan2(nfwd.x, nfwd.y)
		var hl: StandardMaterial3D = node.get_meta("hl")
		hl.emission_energy_multiplier = 1.0 + night * 4.0
		var tl: StandardMaterial3D = node.get_meta("tail")
		tl.emission_energy_multiplier = 4.0 if (c.v < v0 - 0.001 or c.v < 0.5) else 0.4 + night * 1.2
		CarModel.spin_wheels(node, c.v * dt)

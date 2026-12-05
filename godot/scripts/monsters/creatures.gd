class_name Creatures
extends Node3D
## Underground creatures (Hafar, crawlers, the Matriarch) with a state-machine AI, and road flares.
## States: dormant → emerge → idle ⇄ patrol → detect → chase → attack → … → retreat → hide → emerge
## Light (flashlight cone, flares, site work-light) builds fear; enough fear drives them back underground.

var list: Array = []
var flares: Array = []
var flare_lights: Array = []
var danger := 0.0
var tool_noise := 0.0
var pipes: Array = []          # PipeBeast instances (they run their own AI)

func _ready() -> void:
	for i in 2:
		var l := OmniLight3D.new()
		l.light_color = Color("#ff3020")
		l.omni_range = 16
		l.omni_attenuation = 1.6
		l.light_energy = 0
		add_child(l)
		flare_lights.append(l)

# ------------------------------------------------------------------ models
static func _piv(p: Node3D, pos: Vector3) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	p.add_child(g)
	return g

static func _glow(p: Node3D, col: Color, size: float, pos: Vector3) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.albedo_texture = U.tex("glow")
	m.albedo_color = col
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	U.mesh_node(q, m, pos, p, false)

static func _cone(r: float, h: float) -> CylinderMesh:
	return U.cyl(0.001, r, h, 5)

func _hafar_model(boss: bool) -> Dictionary:
	var sc := 1.55 if boss else 1.0
	var root := Node3D.new()
	var body := _piv(root, Vector3.ZERO)
	body.scale = Vector3.ONE * sc
	var skin := U.mat(Color("#2a1c1a") if boss else Color("#2e2822"), 0.55)
	skin.rim_enabled = true
	skin.rim = 0.4
	var pale := U.mat(Color("#6a5a4a"), 0.7)
	var dark := U.mat(Color("#1a1512"), 0.8)
	var bone := U.mat(Color("#e8dcc0"), 0.5)
	var eye_c := Color("#ff2a10") if boss else Color("#fff0a0")
	var hips := _piv(body, Vector3(0, 0.95, 0))
	var torso := _piv(hips, Vector3.ZERO)
	torso.rotation.x = 0.65
	U.mesh_node(U.sphere(0.5, 16, 10), skin, Vector3(0, 0.45, 0.05), torso).scale = Vector3(0.95, 1.25, 0.8)
	U.mesh_node(U.sphere(0.42, 12, 8), pale, Vector3(0, 0.35, 0.22), torso).scale = Vector3(0.8, 1.0, 0.5)
	for i in 6:
		var sp := U.mesh_node(_cone(0.05, 0.22), dark, Vector3(0, 0.15 + i * 0.16, -0.38 + sin(i * 0.5) * 0.03), torso)
		sp.rotation.x = -1.2 - PI / 2 + PI
	var neck := _piv(torso, Vector3(0, 0.95, 0.12))
	var head := _piv(neck, Vector3(0, 0.08, 0.1))
	U.mesh_node(U.sphere(0.26, 14, 10), skin, Vector3(0, 0, 0.1), head).scale = Vector3(0.9, 0.75, 1.3)
	var jaw := _piv(head, Vector3(0, -0.08, 0.02))
	U.mesh_node(U.box(0.3, 0.07, 0.42), dark, Vector3(0, -0.04, 0.2), jaw)
	for i in 7:
		var tt := U.mesh_node(_cone(0.018, 0.08), bone, Vector3(-0.12 + i * 0.04, 0.02, 0.38 - absf(i - 3) * 0.02), jaw, false)
		tt.rotation.x = 0.0
		var tu := U.mesh_node(_cone(0.016, 0.07), bone, Vector3(-0.12 + i * 0.04, -0.07, 0.36 - absf(i - 3) * 0.02), head, false)
		tu.rotation.x = PI
	var eyes := []
	var em := U.emissive(eye_c, 6.0)
	for x in [-0.09, 0.09]:
		eyes.append(U.mesh_node(U.sphere(0.035, 8, 6), em, Vector3(x, 0.06, 0.38), head, false))
		_glow(head, eye_c, 0.35, Vector3(x, 0.06, 0.41))
	var arm := func(s: float) -> Dictionary:
		var sh := _piv(torso, Vector3(s * 0.42, 0.75, 0.15))
		U.mesh_node(U.capsule(0.07, 0.8), skin, Vector3(0, -0.36, 0), sh)
		var el := _piv(sh, Vector3(0, -0.72, 0))
		U.mesh_node(U.capsule(0.055, 0.85), skin, Vector3(0, -0.38, 0), el)
		var hand := _piv(el, Vector3(0, -0.8, 0))
		for i in 3:
			var cl := U.mesh_node(_cone(0.025, 0.28), bone, Vector3((i - 1) * 0.05, -0.12, 0.04), hand)
			cl.rotation.x = 0.4 + PI
		return {"sh": sh, "el": el}
	var leg := func(s: float) -> Dictionary:
		var th := _piv(hips, Vector3(s * 0.22, 0, 0))
		U.mesh_node(U.capsule(0.09, 0.6), skin, Vector3(0, -0.25, 0), th)
		var kn := _piv(th, Vector3(0, -0.5, 0))
		U.mesh_node(U.capsule(0.07, 0.55), skin, Vector3(0, -0.22, 0), kn)
		U.mesh_node(U.box(0.16, 0.06, 0.3), dark, Vector3(0, -0.47, 0.08), kn)
		return {"th": th, "kn": kn}
	return {"root": root, "sc": sc, "parts": {"body": body, "hips": hips, "torso": torso, "neck": neck, "head": head, "jaw": jaw,
		"aL": arm.call(-1.0), "aR": arm.call(1.0), "lL": leg.call(-1.0), "lR": leg.call(1.0), "eyes": eyes}}

func _crawler_model() -> Dictionary:
	var root := Node3D.new()
	var body := _piv(root, Vector3(0, 0.18, 0))
	var m := U.mat(Color("#b9a48e"), 0.5)
	var d := U.mat(Color("#6a5444"), 0.6)
	U.mesh_node(U.sphere(0.16, 10, 6), m, Vector3(0, 0, 0.1), body).scale = Vector3(1, 0.7, 1.4)
	U.mesh_node(U.sphere(0.13, 10, 6), d, Vector3(0, 0.01, -0.18), body).scale = Vector3(1, 0.7, 1.5)
	var tail := U.mesh_node(_cone(0.04, 0.35), d, Vector3(0, 0.02, -0.45), body)
	tail.rotation.x = -PI / 2
	var em := U.emissive(Color("#ff2020"), 6.0)
	for x in [-0.05, 0.05]:
		U.mesh_node(U.sphere(0.02, 6, 4), em, Vector3(x, 0.06, 0.3), body, false)
	_glow(body, Color("#ff2020"), 0.22, Vector3(0, 0.06, 0.32))
	var legs := []
	for i in 6:
		var s := 1.0 if i % 2 else -1.0
		var z := 0.15 - (i / 2) * 0.15
		var p := _piv(body, Vector3(s * 0.12, 0, z))
		var l := U.mesh_node(U.box(0.22, 0.02, 0.02), d, Vector3(s * 0.11, -0.04, 0), p)
		l.rotation.z = s * -0.6
		legs.append(p)
	return {"root": root, "sc": 1.0, "parts": {"body": body, "legs": legs}}

# ------------------------------------------------------------------ spawn
func spawn(type: String, o: Dictionary) -> Dictionary:
	var boss := type == "boss"
	var M := _crawler_model() if type == "crawler" else _hafar_model(boss)
	add_child(M.root)
	var home: Vector3 = o.home
	var hide: Vector3 = o.get("hide", home)
	var c := {
		"type": "crawler" if type == "crawler" else "hafar", "boss": boss, "mesh": M.root, "parts": M.parts, "sc": M.sc,
		"home": home, "hide": hide, "site": o.site, "x": hide.x, "z": hide.z, "y": home.y,
		"yaw": 0.0, "state": o.get("state", "dormant"), "t": 0.0, "hp": 2.0 if type == "crawler" else (40.0 if boss else 18.0),
		"fear": 0.0, "aware": 0.0, "atk_done": false, "retreats": 0,
		"speed": 4.6 if type == "crawler" else (4.7 if boss else 4.1), "walk": 2.2 if type == "crawler" else 1.5,
		"snd_t": randf_range(1, 4), "ph": randf() * 10, "leash": 9.0 if type == "crawler" else 26.0,
		"sealed": false, "dead": false, "gone": false, "wake": false, "hide_t": 0.0, "stun": 0.0, "tx": 0.0, "tz": 0.0, "twitch": 0.0,
	}
	M.root.visible = c.state != "dormant" and c.state != "hide"
	M.root.position = Vector3(c.x, c.y, c.z)
	list.append(c)
	return c

func clear() -> void:
	for c in list:
		c.mesh.queue_free()
	list.clear()
	clear_pipes()

func clear_pipes() -> void:
	for b in pipes:
		if is_instance_valid(b):
			for p in b.puddles:
				p.node.queue_free()
			b.queue_free()
	pipes.clear()

func spawn_pipe(site, pit_floor: Vector3) -> PipeBeast:
	var b := PipeBeast.create(self, site, pit_floor)
	pipes.append(b)
	return b

# ------------------------------------------------------------------ rifle hits
## distance along a unit ray to a sphere, or -1
static func ray_sphere(o: Vector3, d: Vector3, c: Vector3, r: float) -> float:
	var oc := o - c
	var b := oc.dot(d)
	var cc := oc.dot(oc) - r * r
	var h := b * b - cc
	if h < 0.0:
		return -1.0
	var t := -b - sqrt(h)
	if t < 0.0:
		t = -b + sqrt(h)
	return t if t >= 0.0 else -1.0

## closest creature hit volume along the ray: {"t", "zone", "c" | "pipe"} or {}
func ray_hit(o: Vector3, d: Vector3, max_t: float) -> Dictionary:
	var best := {}
	for c in list:
		if c.dead or not c.mesh.visible or c.state in ["dormant", "hide"]:
			continue
		var vols := []
		if c.type == "crawler":
			vols = [[c.parts.body.global_position, 0.32, "body"]]
		else:
			var sc: float = c.sc
			vols = [[c.parts.head.global_transform * Vector3(0, 0, 0.12), 0.3 * sc, "weak"],
				[c.parts.torso.global_transform * Vector3(0, 0.45, 0.05), 0.55 * sc, "body"],
				[c.parts.hips.global_position, 0.4 * sc, "body"]]
		for v in vols:
			var t := ray_sphere(o, d, v[0], v[1])
			if t >= 0.0 and t < max_t and (best.is_empty() or t < best.t):
				best = {"t": t, "zone": v[2], "c": c}
	for b in pipes:
		if not is_instance_valid(b):
			continue
		var h: Dictionary = b.ray_hit(o, d, max_t)
		if not h.is_empty() and (best.is_empty() or h.t < best.t):
			best = h
			best.pipe = b
	return best

## apply a bullet: Hafar take real damage from a rifle (bhp pool), crawlers pop, the Matriarch is tougher
func shot(h: Dictionary, dmg: float, dir: Vector3) -> Dictionary:
	if h.has("pipe"):
		return h.pipe.shot(h, dmg, dir)
	var c: Dictionary = h.c
	var crawler: bool = c.type == "crawler"
	if not c.has("bhp"):
		c.bhp = 16.0 if crawler else (420.0 if c.boss else 110.0)
	c.bhp -= dmg
	c.stun = 0.12
	c.fear += (0.0 if crawler else dmg / (900.0 if c.boss else 260.0))
	c.twitch = randf_range(-0.8, 0.8)
	_scream(c, "skitter" if crawler else "screech", 0.5, randf_range(1.3, 1.7) if crawler else randf_range(0.9, 1.1))
	if c.state in ["patrol", "idle"]:
		_st(c, "detect")
	var killed := false
	if c.bhp <= 0.0 and not c.dead:
		killed = true
		c.dead = true
		_st(c, "die")
		if not crawler:
			_scream(c, "screech", 1.0, 0.5 if c.boss else 0.8)
		if Game.missions:
			Game.missions.event("kill", {"c": c})
	return {"killed": killed, "dmg": dmg, "sound": "imp_body", "fx": "hit"}

func wake_all() -> void:
	for c in list:
		c.wake = true

func _st(c: Dictionary, s: String) -> void:
	c.state = s
	c.t = 0.0

func _pos(c: Dictionary) -> Vector3:
	return Vector3(c.x, c.y + 1, c.z)

func _scream(c: Dictionary, kind: String, vol := 1.0, pitch := 1.0) -> void:
	Sfx.play(kind, _pos(c), vol, pitch)

func light_exposure(c: Dictionary) -> float:
	var P: Player = Game.player
	var e := 0.0
	if not P.in_vehicle and P.tool == "flashlight" and P.light_on and P.spot.light_energy > 0.5:
		var to := Vector3(c.x, c.y + 1, c.z) - (P.global_position + Vector3(0, 1.5, 0))
		var d := to.length()
		if d < 17:
			var dot := to.dot(Game.cam.dir) / maxf(d, 0.001)
			if dot > cos(0.45):
				e = clampf(1.2 - d / 17.0, 0.35, 1.0)
	for f in flares:
		if f.t > 0 and Vector2(c.x - f.p.x, c.z - f.p.z).length() < 9:
			e = maxf(e, 2.2)
	var night: float = Game.sky.night if Game.sky else 0.0
	for s in Game.world.sites:
		if s.work_light_on and s.open and Vector2(c.x - s.x, c.z - s.z).length() < 4 and night > 0.4:
			e = maxf(e, 0.15)
	return e

func _blocked(x: float, z: float, r: float) -> bool:
	# only buildings / walls stop them (they climb in and out of pits freely)
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = r
	q.shape = sph
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, Vector3(x, 1.3, z))
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _move_to(c: Dictionary, tx: float, tz: float, spd: float, dt: float) -> float:
	var dx: float = tx - c.x
	var dz: float = tz - c.z
	var d := sqrt(dx * dx + dz * dz)
	if d < 0.05:
		return d
	var st := minf(d, spd * dt)
	var nx: float = c.x + dx / d * st
	var nz: float = c.z + dz / d * st
	var r: float = 0.2 if c.type == "crawler" else 0.45 * c.sc
	if not _blocked(nx, nz, r):
		c.x = nx
		c.z = nz
	elif not _blocked(nx, c.z, r):
		c.x = nx
	elif not _blocked(c.x, nz, r):
		c.z = nz
	c.yaw += U.ang_diff(c.yaw, atan2(dx, dz)) * minf(1.0, dt * 8)
	return d

## melee from the player: hits the closest visible creature in a short cone in front
func hit(from: Vector3, fwd: Vector3, dmg: float) -> bool:
	var best = null
	var bd := 2.4
	for c in list:
		if c.dead or not c.mesh.visible:
			continue
		var dx: float = c.x - from.x
		var dz: float = c.z - from.z
		var d := sqrt(dx * dx + dz * dz)
		if d < bd and (dx * fwd.x + dz * fwd.z) / maxf(d, 0.001) > 0.3:
			best = c
			bd = d
	if best == null:
		for b in pipes:
			if is_instance_valid(b) and b.alive_visible():
				var rel: Vector3 = b.global_position - from
				rel.y = 0
				if rel.length() < 3.0 and rel.normalized().dot(Vector3(fwd.x, 0, fwd.z).normalized()) > 0.2:
					b.damage(dmg * 12.0, fwd)
					Game.fx.burst("spark", b.global_position + Vector3(0, 1.2, 0), 10)
					Sfx.play("imp_metal", b.global_position + Vector3(0, 1.2, 0), 0.8)
					return true
		return false
	var c: Dictionary = best
	var crawler: bool = c.type == "crawler"
	c.hp -= dmg
	c.fear += 1.0 if crawler else (0.12 if c.boss else 0.22)
	c.stun = 0.35
	c.x += fwd.x * (1.2 if crawler else 0.4)
	c.z += fwd.z * (1.2 if crawler else 0.4)
	Game.fx.burst("hit", Vector3(c.x, c.y + 0.6 * c.sc, c.z), 14)
	_scream(c, "skitter" if crawler else "screech", 0.8, 1.6 if crawler else 0.9)
	if crawler and c.hp <= 0:
		c.dead = true
		_st(c, "die")
		if Game.missions:
			Game.missions.event("kill", {"c": c})
	if c.state == "patrol" or c.state == "idle":
		_st(c, "chase")
	return true

# ------------------------------------------------------------------ update
func update(dt: float) -> void:
	var P: Player = Game.player
	var T: Truck = Game.truck
	var me: Vector3 = T.global_position if P.in_vehicle else P.global_position
	var px := me.x
	var pz := me.z
	var py := me.y
	danger = 0.0
	var flick := 0.0
	tool_noise = U.damp(tool_noise, 0.0, 3, dt)
	var noise: float = P.noise + tool_noise
	for c in list:
		if c.gone:
			continue
		c.t += dt
		c.ph += dt
		c.stun -= dt
		var crawler: bool = c.type == "crawler"
		var dx: float = px - c.x
		var dz: float = pz - c.z
		var dist := sqrt(dx * dx + dz * dz)
		var vis: bool = c.mesh.visible
		var ex := light_exposure(c) if vis else 0.0
		if ex > 0:
			c.fear += ex * dt * (2.2 if crawler else (0.32 if c.boss else 0.55))
		else:
			c.fear = maxf(0, c.fear - dt * 0.07)
		var can_see := not P.in_vehicle and not P.dead
		var detect_r := (6.0 if crawler else 8.5) + noise * 9 + (4.0 if ex > 0 else 0.0)
		var home_d := Vector2(c.x - c.home.x, c.z - c.home.z).length()
		var moving := 0
		match c.state:
			"dormant":
				c.mesh.visible = false
				c.aware += noise * dt * (0.35 / (1 + dist / 7))
				if c.wake or c.aware > 1:
					_st(c, "emerge")
					c.x = c.hide.x
					c.z = c.hide.z
					_scream(c, "skitter" if crawler else "screech", 1.0, 0.6 if c.boss else 1.0)
					if Game.missions:
						Game.missions.event("emerge", {"c": c})
			"emerge":
				c.mesh.visible = true
				var k := minf(1.0, c.t / (0.6 if crawler else 1.8))
				c.x = lerpf(c.hide.x, c.home.x, k)
				c.z = lerpf(c.hide.z, c.home.z, k)
				c.yaw = atan2(c.home.x - c.hide.x, c.home.z - c.hide.z)
				moving = 1
				if k >= 1:
					_st(c, "detect" if dist < 12 and can_see else "idle")
			"idle":
				if can_see and dist < detect_r:
					_st(c, "detect")
				elif c.t > randf_range(1.5, 3.5):
					_st(c, "patrol")
					var a := randf() * TAU
					var r := randf_range(1.5, 4.0 if crawler else 7.0)
					c.tx = c.site.x + cos(a) * r
					c.tz = c.site.z + sin(a) * r
			"patrol":
				if can_see and dist < detect_r:
					_st(c, "detect")
				else:
					moving = 1
					if _move_to(c, c.tx, c.tz, c.walk, dt) < 0.4 or c.t > 8:
						_st(c, "idle")
			"detect":
				c.yaw += U.ang_diff(c.yaw, atan2(dx, dz)) * minf(1.0, dt * 6)
				if c.t < dt * 1.5:
					_scream(c, "skitter" if crawler else ("growl_boss" if c.boss else "growl"))
				if c.t > (0.3 if crawler else 0.85):
					_st(c, "chase")
			"chase":
				if not can_see or dist > 24 or home_d > c.leash:
					_st(c, "retreat" if crawler and home_d > c.leash else "patrol")
					c.tx = c.home.x
					c.tz = c.home.z
				elif c.stun <= 0:
					moving = 2
					_move_to(c, px, pz, c.speed * (0.55 if ex > 0 else 1.0), dt)
					if dist < (0.9 if crawler else 1.6 * c.sc):
						_st(c, "attack")
			"attack":
				c.yaw += U.ang_diff(c.yaw, atan2(dx, dz)) * minf(1.0, dt * 10)
				var wind := 0.25 if crawler else 0.5
				if c.t >= wind and not c.atk_done:
					c.atk_done = true
					if dist < (1.3 if crawler else 2.3 * c.sc) and can_see and absf(py - c.y) < 2.2:
						P.hurt(5.0 if crawler else (26.0 if c.boss else 17.0), Vector3(c.x, 0, c.z), "monster")
						if not crawler:
							_scream(c, "growl", 0.9, 1.3)
				if c.t > wind + (0.5 if crawler else 0.8):
					c.atk_done = false
					_st(c, "chase")
			"retreat":
				moving = 2
				if _move_to(c, c.home.x, c.home.z, c.speed * 1.25, dt) < 0.6:
					_st(c, "hide")
					c.mesh.visible = false
					c.retreats += 1
					c.fear = 0.0
					c.hide_t = randf_range(10, 16) if crawler else (randf_range(13, 17) if c.boss else randf_range(18, 24))
					if Game.missions:
						Game.missions.event("retreat", {"c": c})
			"hide":
				c.mesh.visible = false
				if c.sealed:
					c.gone = true
				elif c.t > c.hide_t:
					_st(c, "emerge")
					_scream(c, "skitter" if crawler else "screech", 1.0, 0.6 if c.boss else 1.1)
			"die":
				# crawlers flip over; a shot Hafar folds onto its side and lies there a moment
				c.mesh.rotation.z = minf(PI, c.t * 6) if crawler else minf(PI / 2, c.t * 2.4)
				if c.t > (1.2 if crawler else 3.0):
					if not crawler:
						Game.fx.burst("dust", Vector3(c.x, c.y + 0.4, c.z), 18)
					c.gone = true
					c.mesh.visible = false
		if c.fear >= 1 and c.state in ["idle", "patrol", "detect", "chase", "attack"]:
			_st(c, "retreat")
			_scream(c, "screech", 1.0, 0.55 if c.boss else (2.2 if crawler else 1.2))
		c.snd_t -= dt
		if c.snd_t < 0 and c.mesh.visible:
			c.snd_t = randf_range(3, 7)
			if crawler:
				_scream(c, "skitter", 0.6)
			else:
				_scream(c, "growl" if c.state == "chase" else "breath", 0.9, 0.7 if c.boss else 1.0)
		if c.mesh.visible and not crawler:
			flick = maxf(flick, clampf(1 - dist / 13, 0, 1))
		if c.mesh.visible and c.state in ["chase", "attack", "detect"]:
			danger = maxf(danger, clampf(1 - dist / 20, 0, 1) * (0.5 if crawler else 1.0))
		var gy: float = Game.world.ground_height(c.x, c.z)
		c.y = U.damp(c.y, gy, 20.0 if c.state == "emerge" else 7.0, dt)
		_animate(c, dt, moving)
		c.mesh.position = Vector3(c.x, c.y, c.z)
		c.mesh.rotation.y = c.yaw
	var pkeep := []
	for b in pipes:
		if is_instance_valid(b) and not b.gone:
			b.update(dt)
			danger = maxf(danger, b.danger(me))
			pkeep.append(b)
		elif is_instance_valid(b) and b.puddles.is_empty():
			b.queue_free()
	pipes = pkeep
	P.flicker = flick
	var keep := []
	for c in list:
		if c.gone and c.state != "hide":
			c.mesh.queue_free()
		else:
			keep.append(c)
	list = keep
	_update_flares(dt)

func _animate(c: Dictionary, dt: float, moving: int) -> void:
	var p: Dictionary = c.parts
	var k := minf(1.0, dt * 10)
	if c.type == "crawler":
		var i := 0
		for l in p.legs:
			l.rotation.y = sin(c.ph * (22 if moving else 3) + i * 1.7) * (0.6 if moving else 0.1)
			i += 1
		p.body.position.y = 0.18 + absf(sin(c.ph * 22)) * 0.02 * moving
		return
	var sp := 9.0 if moving == 2 else 5.0
	var s := sin(c.ph * sp)
	var a := (0.8 if moving == 2 else 0.45) if moving else 0.0
	var L := func(o: Node3D, v: float) -> void:
		o.rotation.x += (v - o.rotation.x) * k
	L.call(p.lL.th, -0.5 + s * a)
	L.call(p.lR.th, -0.5 - s * a)
	L.call(p.lL.kn, 0.9 + maxf(0, s) * a)
	L.call(p.lR.kn, 0.9 + maxf(0, -s) * a)
	var arm_a := -0.3 - s * a * 0.6
	var arm_b := -0.3 + s * a * 0.6
	var el := -0.5
	var jaw := 0.08 + sin(c.ph * 1.3) * 0.04
	var tor := 0.65
	match c.state:
		"chase":
			arm_a = -1.1 + s * 0.5
			arm_b = -1.1 - s * 0.5
			tor = 0.9
			jaw = 0.25
		"attack":
			var w: float = -2.6 * (c.t / 0.5) if c.t < 0.5 else -2.6 + (c.t - 0.5) * 9
			arm_a = minf(-0.2, w)
			arm_b = arm_a
			jaw = 0.55
			tor = 0.4 if c.t < 0.5 else 1.1
		"detect", "emerge":
			jaw = 0.5
			tor = 0.3
			arm_a = -0.9
			arm_b = -0.9
		"retreat":
			tor = 1.1
			arm_a = 0.4
			arm_b = 0.4
	L.call(p.aL.sh, arm_a)
	L.call(p.aR.sh, arm_b)
	L.call(p.aL.el, el)
	L.call(p.aR.el, el)
	L.call(p.jaw, jaw)
	L.call(p.torso, tor)
	if randf() < dt * 1.5:
		c.twitch = randf_range(-0.6, 0.6)
	c.twitch *= exp(-dt * 3)
	p.head.rotation.z = c.twitch
	p.head.rotation.y = sin(c.ph * 0.7) * 0.3
	p.hips.position.y = 0.95 + sin(c.ph * sp * 2) * 0.03 * (1.0 if moving else 0.3)
	p.torso.scale = Vector3.ONE * (1 + sin(c.ph * 2.2) * 0.02)

# ------------------------------------------------------------------ flares
func throw_flare() -> void:
	var P: Player = Game.player
	var d: Vector3 = Game.cam.dir
	var m := U.mesh_node(U.cyl(0.03, 0.03, 0.3, 6), U.emissive(Color("#ff4020"), 5.0), Vector3.ZERO, self, false)
	var f := {"m": m, "p": P.global_position + Vector3(d.x * 0.6, 1.5, d.z * 0.6), "v": Vector3(d.x * 9, 3 + d.y * 6, d.z * 9), "t": 25.0}
	m.position = f.p
	flares.append(f)
	if flares.size() > 2:
		var o = flares.pop_front()
		o.m.queue_free()
	Sfx.play("flare", f.p, 0.8)

func _update_flares(dt: float) -> void:
	var i := 0
	for f in flares:
		f.t -= dt
		var gy: float = Game.world.ground_height(f.p.x, f.p.z) + 0.03
		if f.p.y > gy:
			f.v.y -= 14 * dt
			var np: Vector3 = f.p + f.v * dt
			if _blocked(np.x, np.z, 0.1) and np.y < 3:
				f.v.x *= -0.3
				f.v.z *= -0.3
				np.x = f.p.x
				np.z = f.p.z
			f.p = np
		if f.p.y <= gy:
			f.p.y = gy
			f.v = Vector3.ZERO
		f.m.position = f.p + Vector3(0, 0.05, 0)
		f.m.rotation.z = f.t * 8 if f.v != Vector3.ZERO else PI / 2
		if f.t > 0 and randf() < 0.6:
			Game.fx.burst("flare", f.p + Vector3(0, 0.1, 0), 1)
		var L: OmniLight3D = flare_lights[i]
		L.position = f.p + Vector3(0, 0.4, 0)
		L.light_energy = 2.2 + randf() * 0.8 if f.t > 0 else 0.0
		i += 1
	for j in range(flares.size(), 2):
		flare_lights[j].light_energy = 0
	var keep := []
	for f in flares:
		if f.t < -2:
			f.m.queue_free()
		else:
			keep.append(f)
	flares = keep

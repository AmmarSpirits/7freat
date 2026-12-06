class_name Weapon
extends Node3D
## The AK-47: equip / holster (sling on the back), low ready_k vs shouldered aim (RMB), automatic and
## semi-automatic fire (V), 600 rpm, hitscan ballistics from the muzzle towards the crosshair target
## (walls stop bullets; enemies are tested against their hit volumes along the same ray), spread that
## grows with sustained fire and movement, recoil (rifle kick through RifleIK + camera climb with
## recovery), 30-round magazine with an unlimited reserve (Game.S.ak), reloads with a dry click and a bolt rack only
## when the magazine ran empty. Effects: muzzle flash + light, tracers, ejected brass, impact sparks /
## dust with bullet-hole decals, hit markers and floating damage numbers.

const MAG_CAP := 30
const RPM := 600.0
const DAMAGE := 14.0
const WEAK_MUL := 2.2
const RANGE := 220.0
const BULLET_MASK := 1 | 4 | 16 | 32   # world, truck, traffic cars: all stop bullets
const RELOAD_FULL := 2.4      # empty: includes racking the charging handle
const RELOAD_TAC := 1.85      # rounds left: no rack

var model: Dictionary = {}
var ik = null                 # HumanRig.RifleIK
var equip := 0.0
var ready_k := 0.0
var fire_hold := 0.0
var cd := 0.0
var reload_t := -1.0
var reload_len := RELOAD_FULL
var _reload_snd := 0
var _reload_had := 0
var spread := 0.0
var recoil := 0.0
var _cam_debt := 0.0          # camera climb still to be recovered
var _trig_was := false
var _dry_t := 0.0
var _was_equipped := false
var shots_fired := 0
var hits := 0
var last_shot := {}           # for tests: {"from", "dir", "end", "hit"}
var hit_marker := 0.0         # HUD: time left on the hit marker
var hit_kind := ""            # "", "weak", "kill"
var aiming := false
## Story cinematics fire the rifle: hold the trigger (cine_trigger) at a point (cine_aim); cine_targets
## are extra things the bullets can hit (the puppet pipe monster, which isn't one of the creatures).
var cine_trigger := false
var cine_aim = null
var cine_targets: Array = []

var flash: MeshInstance3D
var flash_light: OmniLight3D
var _flash_t := 0.0
var tracers: Array = []
var shells: Array = []
var holes: Array = []
var _hole_i := 0
var numbers: Array = []
var _num_i := 0
var drops: Array = []
var _shell_mesh: Mesh
var _shell_mat: StandardMaterial3D

## Ammunition: 30-round magazine, unlimited reserve. Every reload (R, or automatically after the dry
## click of an empty magazine) refills the magazine to 30; the reserve never decreases or runs out.
const RESERVE_INFINITE := true

static func S() -> Dictionary:
	return Game.S.ak

func owned() -> bool:
	return bool(S().get("owned", false))

# ------------------------------------------------------------------ setup
func _ready() -> void:
	flash = MeshInstance3D.new()
	flash.mesh = _flash_mesh()
	flash.material_override = _additive(_flash_tex(), Color(1.0, 0.82, 0.5), 6.0)
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.visible = false
	add_child(flash)
	flash_light = OmniLight3D.new()
	flash_light.light_color = Color("#ffc070")
	flash_light.omni_range = 9.0
	U.light_e(flash_light, 0.0)
	flash_light.shadow_enabled = false
	add_child(flash_light)
	var tmat := _additive(null, Color(1.0, 0.78, 0.42), 9.0)
	for i in 8:
		var t := MeshInstance3D.new()
		t.mesh = U.box(0.016, 0.016, 2.6)
		t.material_override = tmat
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.visible = false
		add_child(t)
		tracers.append({"n": t, "a": Vector3.ZERO, "b": Vector3.ZERO, "t": 0.0, "len": 0.0})
	_shell_mesh = U.cyl(0.0055, 0.0055, 0.039, 8)
	_shell_mat = U.mat(Color("#c9a24a"), 0.3, 0.9)
	for i in 14:
		var s := MeshInstance3D.new()
		s.mesh = _shell_mesh
		s.material_override = _shell_mat
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.visible = false
		add_child(s)
		shells.append({"n": s, "v": Vector3.ZERO, "w": Vector3.ZERO, "t": 0.0, "bounced": false})
	var hole_tex := _hole_tex()
	for i in 40:
		var d := Decal.new()
		d.texture_albedo = hole_tex
		d.size = Vector3(0.09, 0.12, 0.09)
		d.upper_fade = 0.2
		d.lower_fade = 0.2
		d.cull_mask = 1
		d.visible = false
		add_child(d)
		holes.append(d)
	for i in 14:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0011
		l.font_size = 34
		l.outline_size = 10
		l.outline_modulate = Color(0, 0, 0, 0.85)
		l.font = Game.world.font_ar if Game.world else null
		l.visible = false
		add_child(l)
		numbers.append({"n": l, "t": 0.0, "p": Vector3.ZERO})

func _additive(tex: Texture2D, col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = col * energy * 0.25
	m.albedo_color.a = 1.0
	if tex:
		m.albedo_texture = tex
	return m

## four-pointed muzzle star + forward plume (three crossed quads)
func _flash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(c: Vector3, u: Vector3, v: Vector3) -> void:
		var p := [c - u - v, c + u - v, c + u + v, c - u + v]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[k])
			st.add_vertex(p[k])
	quad.call(Vector3(0, 0, 0.0), Vector3(0.09, 0, 0), Vector3(0, 0.09, 0))           # facing the camera behind
	quad.call(Vector3(0, 0, 0.11), Vector3(0.05, 0, 0), Vector3(0, 0, 0.12))          # plume, horizontal
	quad.call(Vector3(0, 0, 0.11), Vector3(0, 0.05, 0), Vector3(0, 0, 0.12))          # plume, vertical
	return st.commit()

func _flash_tex() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0) / (n / 2.0)
			var r := p.length()
			var a := atan2(p.y, p.x)
			var star := pow(absf(cos(a * 2.0)), 18.0) * 0.8 + pow(absf(cos(a * 3.0 + 0.4)), 30.0) * 0.4
			var v := clampf(exp(-r * r * 9.0) * 1.2 + star * clampf(1.0 - r, 0, 1) * 1.1, 0, 1)
			img.set_pixel(x, y, Color(1, 0.85 + 0.15 * (1 - r), 0.6 + 0.4 * exp(-r * 6), v))
	return ImageTexture.create_from_image(img)

func _hole_tex() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var fn := FastNoiseLite.new()
	fn.frequency = 0.18
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0) / (n / 2.0)
			var r := p.length() + fn.get_noise_2d(x, y) * 0.18
			var core := 1.0 - smoothstep(0.16, 0.24, r)
			var chip := (1.0 - smoothstep(0.3, 0.85, r)) * 0.55
			var a := clampf(core + chip, 0, 1)
			var c := Color(0.05, 0.045, 0.04).lerp(Color(0.55, 0.53, 0.5), clampf((r - 0.2) * 1.6, 0, 1) * (1.0 - core))
			c.a = a
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _ensure_model(P: Player) -> void:
	if not model.is_empty():
		return
	if P.rig == null or P.rig.skel == null:
		return
	model = AK47Model.build()
	# the rifle is posed every rendered frame from the hand bone (RifleIK), never on physics ticks, so it must
	# not be physics-interpolated: interpolation made it trail the hands at frame rates above 60
	model.root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	P.rig.skel.add_child(model.root)
	model.skinned = AK47Model.skin_to(model, P.rig.skel)
	ik = HumanRig.RifleIK.new()
	ik.rig = P.rig
	ik.gun = model.root
	ik.mag = model.mag
	ik.handle = model.handle
	P.rig.skel.add_child(ik)
	P.rig.rifle = ik

# ------------------------------------------------------------------ per-frame (physics)
func update(dt: float) -> void:
	var P: Player = Game.player
	if P == null:
		return
	_update_fx(dt)
	if not owned():
		if not model.is_empty():
			model.root.visible = false
			for m in model.skinned:
				m.visible = false
		return
	_ensure_model(P)
	if model.is_empty():
		return
	var equipped := P.tool == "ak47" and not P.in_vehicle and not P.dead and P.climbing == null
	model.root.visible = not P.in_vehicle
	for m in model.skinned:
		m.visible = model.root.visible
	if equipped and not _was_equipped:
		Sfx.play("ak_equip", P.global_position + Vector3(0, 1.2, 0), 0.8)
	if not equipped and _was_equipped and reload_t >= 0.0:
		reload_t = -1.0       # holstering cancels the reload (nothing transferred yet if before the insert)
	_was_equipped = equipped
	equip = move_toward(equip, 1.0 if equipped else 0.0, dt / 0.42)
	cd -= dt
	fire_hold -= dt
	_dry_t -= dt
	hit_marker = maxf(0.0, hit_marker - dt)
	var can_input := equipped and P.controls and not Game.ui_open and Game.started
	var running := Input.is_action_pressed("run") and P.speed_now > 4.0
	aiming = can_input and Input.is_action_pressed("aim") and not running
	if can_input and Input.is_action_just_pressed("fire_mode"):
		S().mode = "semi" if S().get("mode", "auto") == "auto" else "auto"
		Sfx.play("ak_mode", P.global_position + Vector3(0, 1.3, 0), 0.7)
		if Game.hud:
			Game.hud.toast("Fire mode: semi-automatic" if S().mode == "semi" else "Fire mode: automatic", "info", 1.5)
	if can_input and Input.is_action_just_pressed("reload"):
		start_reload()
	var trig := (can_input and Input.is_action_pressed("use_tool") and not running) or (cine_trigger and equipped)
	if cine_trigger and equipped:
		aiming = true
	var pressed := trig and not _trig_was
	_trig_was = trig
	# reload progress (sounds and the ammo transfer happen at the matching moments of the animation)
	if reload_t >= 0.0:
		reload_t += dt
		var marks := [[0.42, "ak_mag_out"], [1.5, "ak_mag_in"], [1.97, "ak_bolt"]]
		while _reload_snd < marks.size() and reload_t >= marks[_reload_snd][0]:
			var mk: Array = marks[_reload_snd]
			if mk[1] != "ak_bolt" or reload_len >= RELOAD_FULL:
				Sfx.play(mk[1], model.root.global_position, 0.85)
			if mk[1] == "ak_mag_out":
				_drop_mag()
			if mk[1] == "ak_mag_in":
				S().mag = MAG_CAP      # fresh magazine; the reserve is unlimited
				Game.changed()
			_reload_snd += 1
		if reload_t >= reload_len:
			reload_t = -1.0
	var want_ready := 1.0 if (aiming or fire_hold > 0.0 or trig) and not running else 0.0
	ready_k = move_toward(ready_k, want_ready, dt * (7.0 if want_ready > ready_k else 3.0))
	# firing
	var auto: bool = S().get("mode", "auto") == "auto"
	if trig and reload_t < 0.0 and equip > 0.95 and (pressed or auto):
		fire_hold = 1.2
		if int(S().mag) <= 0:
			if pressed or _dry_t <= 0.0:
				Sfx.play("ak_dry", model.root.global_position, 0.8)
				_dry_t = 0.45
				start_reload()
		elif cd <= 0.0 and ready_k > 0.55:
			fire()
	# recoil recovery and spread decay
	recoil = maxf(0.0, recoil - dt * 9.0)
	spread = maxf(0.0, spread - dt * (0.09 if cd < -0.08 else 0.0))
	if cd < -0.12 and _cam_debt > 0.0 and Game.cam:
		var r := minf(_cam_debt, dt * 0.22)
		Game.cam.pitch += r
		_cam_debt -= r
	if ik:
		var rt := reload_t if reload_t >= 0.0 else -1.0
		if reload_len < RELOAD_FULL and reload_t >= 1.6:
			rt = minf(2.4, 2.15 + (reload_t - 1.6) * (0.25 / (RELOAD_TAC - 1.6)))   # skip the rack
		_sprint_k = move_toward(_sprint_k, 1.0 if (running or P.rifle_carry) and not aiming else 0.0, dt * 5.0)
		# RifleIK reads these every rendered frame: keep this tick's and last tick's values and interpolate
		# between them in _process (like the engine does for the body), so blends don't step at 60 Hz
		_ik_prev = _ik_cur
		_ik_cur = {"equip": equip, "ready": ready_k, "recoil": recoil, "reload": rt, "sprint": _sprint_k}
		if _ik_prev.is_empty() or (rt >= 0.0) != (float(_ik_prev.reload) >= 0.0):
			_ik_prev = _ik_cur
		_apply_ik(1.0)

var _ik_prev := {}
var _ik_cur := {}
var _sprint_k := 0.0

func _apply_ik(f: float) -> void:
	if _ik_cur.is_empty():
		return
	var a: Dictionary = _ik_prev
	var b: Dictionary = _ik_cur
	ik.equip = lerpf(a.equip, b.equip, f)
	ik.ready_k = lerpf(a.ready, b.ready, f)
	ik.recoil = lerpf(a.recoil, b.recoil, f) if b.recoil <= a.recoil else b.recoil   # a new kick lands at once
	ik.reload_t = lerpf(a.reload, b.reload, f) if b.reload >= 0.0 else -1.0
	ik.sprint = lerpf(a.sprint, b.sprint, f)

## The aim is refreshed every rendered frame (not only on physics ticks): the camera turns per frame and the
## body is drawn at its interpolated transform, so a 60 Hz aim made the upper body stair-step at high fps.
var _aim_dist := -1.0
func _process(_dt: float) -> void:
	if ik == null or Game.player == null:
		return
	_apply_ik(Engine.get_physics_interpolation_fraction())
	if equip <= 0.0 or not Game.started:
		ik.has_aim = false
		return
	# keep the crosshair direction exact but ease its depth: when the crosshair slides off a lamp post onto
	# the far street the hit distance jumps, and because the rifle aims from the shoulder (not the camera)
	# that parallax jump would yank the torso. Bullets still go to the exact point (fire() raycasts).
	if cine_aim != null:      # a cinematic aims the rifle at a world point, whatever the camera does
		ik.aim_world = cine_aim
		ik.has_aim = true
		return
	var cam: Camera3D = Game.cam.cam if Game.cam else null
	var hit := crosshair_point()
	if cam:
		var cxf: Transform3D = Game.cam.steady if Game.cam.steady != Transform3D() and Game.cam.free_cam == null else cam.global_transform
		var o := cxf.origin
		var d := -cxf.basis.z.normalized()
		var dist := maxf(2.0, (hit - o).dot(d))
		_aim_dist = dist if _aim_dist < 0.0 else exp(lerpf(log(_aim_dist), log(dist), 1.0 - exp(-_dt * 14.0)))
		hit = o + d * _aim_dist
	ik.aim_world = hit
	ik.has_aim = true

## world point under the crosshair (camera ray), used to aim the rifle and the bullets
var _last_aim = null

func crosshair_point() -> Vector3:
	if cine_aim != null:
		return cine_aim
	var cam: Camera3D = Game.cam.cam if Game.cam else null
	if cam == null:
		return Game.player.global_position + Vector3(0, 1.4, 10)
	# cinematic / free camera: keep aiming where the player was aiming
	if Game.cam.free_cam != null and _last_aim != null:
		return _last_aim
	_last_aim = _crosshair_ray(cam)
	return _last_aim

func _crosshair_ray(cam: Camera3D) -> Vector3:
	var xf: Transform3D = cam.global_transform
	if Game.cam and Game.cam.steady != Transform3D() and Game.cam.free_cam == null:
		xf = Game.cam.steady          # ignore screen shake
	var o := xf.origin
	var d := -xf.basis.z
	var q := PhysicsRayQueryParameters3D.create(o + d * 0.5, o + d * RANGE, BULLET_MASK)
	q.exclude = [Game.player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var far: Vector3 = hit.position if hit else o + d * RANGE
	# enemies under the crosshair count too (they have no physics bodies)
	var e := _enemy_ray(o, d, (far - o).length())
	if not e.is_empty():
		return o + d * float(e.t)
	return far

func _enemy_ray(o: Vector3, d: Vector3, max_t: float) -> Dictionary:
	var best := {}
	for src in [Game.creatures, Game.boss] + cine_targets:
		if src == null or not is_instance_valid(src):
			continue
		var h: Dictionary = src.ray_hit(o, d, max_t)
		if not h.is_empty() and (best.is_empty() or float(h.t) < float(best.t)):
			best = h
			best.src = src
	return best

func start_reload() -> void:
	if reload_t >= 0.0 or int(S().mag) >= MAG_CAP or equip < 0.9:
		return
	reload_len = RELOAD_FULL if int(S().mag) == 0 else RELOAD_TAC
	reload_t = 0.0
	_reload_snd = 0
	fire_hold = 0.0

func fire() -> void:
	var P: Player = Game.player
	S().mag = int(S().mag) - 1
	cd += 60.0 / RPM
	if cd < 0.0:
		cd = 0.0
	shots_fired += 1
	var muzzle: Vector3 = model.muzzle.global_position
	var aim_pt := crosshair_point()
	var dir := (aim_pt - muzzle).normalized()
	# spread: tight when shouldered and still, grows with sustained fire and movement
	var moving := clampf(P.speed_now / 3.3, 0.0, 1.0)
	var cone := (0.0035 if aiming else 0.016) + moving * 0.014 + spread
	var side := dir.cross(Vector3.UP).normalized()
	var upv := side.cross(dir).normalized()
	var a := randf() * TAU
	var rr := sqrt(randf()) * cone
	dir = (dir + side * cos(a) * rr + upv * sin(a) * rr).normalized()
	spread = minf(0.045, spread + 0.0042)
	# world first, then enemies along the same ray up to the wall
	var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + dir * RANGE, BULLET_MASK)
	q.exclude = [P.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var wall_t: float = muzzle.distance_to(hit.position) if hit else RANGE
	var e := _enemy_ray(muzzle, dir, wall_t)
	var end: Vector3
	if not e.is_empty():
		end = muzzle + dir * float(e.t)
		var weak: bool = e.get("zone", "body") == "weak"
		var dmg := DAMAGE * (WEAK_MUL if weak else 1.0) * randf_range(0.92, 1.08)
		var res: Dictionary = e.src.shot(e, dmg, dir)
		hits += 1
		hit_marker = 0.16
		hit_kind = "kill" if res.get("killed", false) else ("weak" if weak else "")
		Sfx.play(String(res.get("sound", "imp_metal")), end, 0.7)
		Sfx.play("hit_kill" if res.get("killed", false) else "hit_tick", null, 0.45 if res.get("killed", false) else 0.3)
		Game.fx.burst(String(res.get("fx", "spark")), end, 8)
		if res.get("dmg", 0.0) > 0.0 and Game.cinematic == null:     # no floating numbers in a cinematic
			_number(end + Vector3(0, 0.2, 0), int(round(res.dmg)), weak)
		last_shot = {"from": muzzle, "dir": dir, "end": end, "hit": "enemy", "zone": e.get("zone", "body")}
	elif hit:
		end = hit.position
		var n: Vector3 = hit.normal
		var ground := n.y > 0.7
		Game.fx.burst("dust" if ground else "concrete", end + n * 0.03, 5)
		Game.fx.burst("spark", end + n * 0.03, 3)
		Sfx.play("imp_concrete", end, 0.55)
		_hole(end, n)
		last_shot = {"from": muzzle, "dir": dir, "end": end, "hit": "world"}
	else:
		end = muzzle + dir * RANGE
		last_shot = {"from": muzzle, "dir": dir, "end": end, "hit": "none"}
	_tracer(muzzle, end)
	_muzzle_flash()
	_eject()
	Sfx.gun("ak_shot%d" % randi_range(1, 3), 0.95)
	recoil = minf(1.0, recoil + 0.85)
	if Game.cam:
		var kick := (0.009 if aiming else 0.012) * randf_range(0.85, 1.15)
		Game.cam.pitch -= kick
		Game.cam.yaw += randf_range(-0.0035, 0.0035)
		_cam_debt += kick * 0.7
		Game.cam.shake(0.025)
	if Game.creatures:
		Game.creatures.tool_noise = 1.0
	Game.changed_ammo()

# ------------------------------------------------------------------ effects
func _muzzle_flash() -> void:
	var m: Node3D = model.muzzle
	flash.global_transform = Transform3D(m.global_transform.basis.orthonormalized() * Basis(Vector3.BACK, randf() * TAU), m.global_position)
	flash.scale = Vector3.ONE * randf_range(0.8, 1.25)
	flash.visible = true
	flash_light.global_position = m.global_position
	U.light_e(flash_light, 3.5)
	_flash_t = 0.045

func _tracer(a: Vector3, b: Vector3) -> void:
	var L := a.distance_to(b)
	if L < 3.0:
		return
	for t in tracers:
		if t.t <= 0.0:
			t.a = a
			t.b = b
			t.len = L
			t.t = L / 520.0
			t.n.visible = true
			return

func _eject() -> void:
	for s in shells:
		if s.t <= 0.0:
			var e: Node3D = model.eject
			var gb: Basis = model.root.global_transform.basis
			s.n.global_position = e.global_position
			s.v = (-gb.x * randf_range(2.2, 3.0) + gb.y * randf_range(1.2, 2.0) - gb.z * randf_range(0.0, 0.6))
			s.w = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))
			s.t = 3.0
			s.bounced = false
			s.n.visible = true
			return

func _hole(p: Vector3, n: Vector3) -> void:
	var d: Decal = holes[_hole_i]
	_hole_i = (_hole_i + 1) % holes.size()
	var up := n.normalized()
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := ref.cross(up).normalized()
	d.global_transform = Transform3D(Basis(x, up, x.cross(up)).rotated(up, randf() * TAU), p)
	d.visible = true

func _number(p: Vector3, v: int, weak: bool) -> void:
	var it: Dictionary = numbers[_num_i]
	_num_i = (_num_i + 1) % numbers.size()
	var l: Label3D = it.n
	l.text = str(v)
	l.modulate = Color("#ffb020") if weak else Color.WHITE
	l.font_size = 44 if weak else 34
	it.p = p + Vector3(randf_range(-0.15, 0.15), 0, randf_range(-0.15, 0.15))
	it.t = 0.85
	l.global_position = it.p
	l.visible = true

func _drop_mag() -> void:
	var m := MeshInstance3D.new()
	m.mesh = AK47Model._mag_mesh()
	m.material_override = AK47Model.mats().bakelite
	add_child(m)
	m.global_transform = model.mag.global_transform
	drops.append({"n": m, "v": Vector3(0, -1.0, 0), "t": 6.0})

func _update_fx(dt: float) -> void:
	_flash_t -= dt
	if _flash_t <= 0.0:
		flash.visible = false
		U.light_e(flash_light, 0.0)
	for t in tracers:
		if t.t > 0.0:
			t.t -= dt
			var k: float = 1.0 - maxf(0.0, t.t) / (t.len / 520.0)
			var head: Vector3 = t.a.lerp(t.b, minf(1.0, k + 2.6 / t.len))
			var tail: Vector3 = t.a.lerp(t.b, k)
			var mid: Vector3 = (head + tail) * 0.5
			if head.distance_to(tail) > 0.05:
				t.n.global_transform = Transform3D(Basis.looking_at(head - tail, Vector3.UP), mid)
				t.n.scale = Vector3(1, 1, head.distance_to(tail) / 2.6)
			if t.t <= 0.0:
				t.n.visible = false
	for s in shells:
		if s.t > 0.0:
			s.t -= dt
			s.v.y -= 9.8 * dt
			var p: Vector3 = s.n.global_position + s.v * dt
			var gy: float = Game.world.ground_height(p.x, p.z) + 0.006
			if p.y < gy:
				p.y = gy
				if not s.bounced:
					s.bounced = true
					s.v = Vector3(s.v.x * 0.35, -s.v.y * 0.3, s.v.z * 0.35)
					Sfx.play("brass", p, 0.25)
				else:
					s.v = Vector3.ZERO
					s.w = Vector3.ZERO
			s.n.global_position = p
			s.n.rotation += s.w * dt
			if s.t <= 0.0:
				s.n.visible = false
	for it in numbers:
		if it.t > 0.0:
			it.t -= dt
			it.p += Vector3(0, dt * 0.9, 0)
			it.n.global_position = it.p
			it.n.modulate.a = clampf(it.t / 0.35, 0, 1)
			if it.t <= 0.0:
				it.n.visible = false
	var keep := []
	for d in drops:
		d.t -= dt
		var n: MeshInstance3D = d.n
		var gy: float = Game.world.ground_height(n.global_position.x, n.global_position.z) + 0.03
		if n.global_position.y > gy:
			d.v.y -= 9.8 * dt
			n.global_position += d.v * dt
			n.rotation.x += dt * 3.0
		if d.t > 0.0:
			keep.append(d)
		else:
			n.queue_free()
	drops = keep

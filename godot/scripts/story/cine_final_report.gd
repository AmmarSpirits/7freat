extends RefCounted
## Mission 3 opening: The Final Report. About forty-five seconds, then the real boss fight is the player's.
##
##  A  Al Rimal at night, a quiet avenue: traffic both ways. The asphalt bulges, cracks, and مطب الحارة
##     rises out of the road (the boss model as a puppet, with its own crawl, slam and roar).
##  B  Chaos: a sedan hits it at speed and is launched end over end onto its roof; the bump lunges across
##     the road and shoves an SUV into a parked car; a taxi swerves, brakes and drops a wheel into the
##     potholes of its slam. Wrecks smoke, horns blare, a siren wails somewhere.
##  C  Citizens at a distance on the pavements: screaming, pleading, running.
##  D  The engineer, parked at the kerb in Unit 07: the cab at night, the engine idling. His phone chimes;
##     the close-up: «بلاغ طارئ: مطب الحارة يتسبب في فوضى ويدمر المركبات في المدينة. نحتاج تدخلك فوراً.»
##     His face. He sets the location (the Old Al-Waha yard), the beacon goes on and he pulls away.
## Then gameplay: the speed-bump work order (story m3) is accepted with the route on the map.

const ST_X := -35.0          # the avenue (vertical road 2) and the stretch the bump takes over
const BUMP_Z := 72.0
const REPORT := "Emergency report: Matab Al-Harah is causing chaos and destroying vehicles in the city. We need you to intervene immediately."

static func run(c: Cinematic) -> void:
	var W = Game.world
	var T: Truck = Game.truck
	var P: Player = Game.player
	var ST = Game.main.story
	Game.S.clock = 1 * 60 + 47.0         # 1:47 AM
	c.black()
	c.letterbox(true)
	Sfx.music("drone", 0.25, 0.85)
	Sfx.loop("cine", "city", true, null, 0.35)
	# the engineer waits in his truck across town (he is shown later; keep him out of this street)
	ST.unseat_player()
	W.traffic.clear_around(Story.M3_START, 12.0)
	T.place(Story.M3_START, 0.0)
	T.v = 0.0
	T.auto = null
	T.lights = true
	T.beacon = false
	ST.seat_player()
	P.cine_action = ""
	var nb := ST_X - 3.5        # northbound lane
	var sb := ST_X + 3.5        # southbound lane
	W.traffic.clear_along(Vector3(ST_X, 0, 0), Vector3(ST_X, 0, 150), 40.0)

	# ---------------------------------------------------------- A. the avenue, and what comes out of it
	var ch := _Chaos.new()
	W.add_child(ch)
	ST.prop(ch)
	var bump := SpeedBumpBoss.puppet(W, Vector3(nb + 1.2, 0, BUMP_Z), 0.0)
	ST.prop(bump)
	ch.bump = bump
	bump.body.visible = false
	# the sedan is timed to reach the bump just after it has risen (6.9 s of staging below, at 15 m/s)
	var car_a := ch.car(Color("#c9ccd1"), "sedan", Vector3(nb, 0, BUMP_Z - 26.0 - 15.0 * 6.9), 0.0, 15.0)
	var car_c := ch.car(Color("#f2c418"), "taxi", Vector3(nb, 0, BUMP_Z - 160), 0.0, 0.0)     # waiting off-stage
	var car_b := ch.car(Color("#1e2b4a"), "suv", Vector3(sb, 0, BUMP_Z + 160), PI, 0.0)
	var car_d := ch.car(Color("#7a1b1b"), "hatch", Vector3(sb + 2.6, 0, BUMP_Z + 0.5), PI, 0.0)    # parked at the kerb
	var car_e := ch.car(Color("#2f3a33"), "pickup", Vector3(sb + 2.6, 0, BUMP_Z + 16.0), PI, 0.0)
	c.move(Vector3(ST_X + 16, 15, BUMP_Z - 46), Vector3(ST_X - 2, 0, BUMP_Z), Vector3(ST_X + 9, 9, BUMP_Z - 34), Vector3(ST_X - 1, 0.5, BUMP_Z + 2), 6.0, 48, 44)
	c.fade(false, 0.8)
	c.title("Al Rimal · 1:47 AM")
	if not await c.wait(3.0): return
	c.hide_title()
	# the road bulges and splits
	Sfx.play("rumble", Vector3(nb, 0.5, BUMP_Z), 1.0)
	c.shake(0.4)
	for i in 8:
		Game.fx.burst("asphalt", Vector3(nb + 1.2 + randf_range(-4, 4), 0.2, BUMP_Z + randf_range(-1, 1)), 6)
	if not await c.wait(1.3): return
	# out of the asphalt: low, from the kerb
	bump.body.visible = true
	ch.rise = true
	Sfx.play("bump_roar", bump.pos + Vector3(0, 1, 0), 1.0)
	Sfx.play("growl_boss", bump.pos + Vector3(0, 1, 0), 0.7)
	c.move(Vector3(nb - 6.5, 0.5, BUMP_Z + 6.5), bump.pos + Vector3(0, 0.6, 0), Vector3(nb - 5.5, 0.6, BUMP_Z + 5.0), bump.pos + Vector3(0, 0.9, 0), 2.8, 40, 36)
	for i in 6:
		if not await c.wait(0.3): return
		Game.fx.burst("asphalt", bump.pos + Vector3(randf_range(-4, 4), 0.4, randf_range(-1, 1)), 5)
		c.shake(0.15)
	if not await c.wait(0.8): return

	# ---------------------------------------------------------- B. chaos
	# the sedan doesn't see it in time: launched end over end
	c.follow(func(): return car_a.global_position + Vector3(0, 0.8, 0), func(): return Vector3(-9.5, 2.4, -3.0), 46, 5.0, 0.4)
	Sfx.play("horn", car_a.global_position, 0.8)
	if not await c.wait_until(func(): return ch.state(car_a) != "drive", 3.0): return
	c.slowmo(0.45, 8.0)
	Sfx.play("story_slowmo", null, 0.6)
	if not await c.wait_until(func(): return ch.state(car_a) == "wreck", 3.5): return
	c.slowmo(1.0, 6.0)
	if not await c.wait(0.9): return
	# it lunges across the road into the SUV: shoved into the parked hatchback
	ch.place(car_b, Vector3(sb, 0, BUMP_Z + 24.0), 12.0)
	ch.lunge = {"to": Vector3(sb - 1.5, 0, BUMP_Z + 8.0), "t": 0.0, "target": car_b, "into": car_d}
	c.watch(Vector3(ST_X - 9.0, 2.2, BUMP_Z - 8.0), bump, Vector3(0, 0.6, 3.0), 46)
	Sfx.play("horn", car_b.global_position, 1.0, 0.9)
	if not await c.wait_until(func(): return ch.state(car_b) == "wreck", 4.5): return
	if not await c.wait(0.9): return
	# the taxi brakes and swerves; the bump slams: a shockwave and potholes, and it drops a wheel in
	ch.place(car_c, Vector3(nb, 0, BUMP_Z - 30.0), 12.0)
	ch.brake = {"car": car_c, "at": BUMP_Z - 10.0}
	c.track(car_c, Vector3(2.8, 1.3, 5.5), Vector3(0, 0.8, 0), 44, 4.0)
	if not await c.wait_until(func(): return ch.state(car_c) == "stopped", 4.0): return
	# the slam opens potholes under the taxi's front wheel and beside it
	var cf := Vector3(sin(car_c.rotation.y), 0, cos(car_c.rotation.y))
	var cl := Vector3(cf.z, 0, -cf.x)
	ch.holes = [car_c.global_position + cf * 1.35 + cl * 0.75, car_c.global_position + cf * 5.5 - cl * 2.5]
	ch.slam = 0.01
	c.watch(Vector3(ST_X + 8.0, 1.6, BUMP_Z - 26.0), car_c, Vector3(0, 0.7, 6.0), 44)
	if not await c.wait_until(func(): return ch.slam < 0.0, 3.0): return
	ch.sink(car_c)
	if not await c.wait(1.4): return
	Sfx.play("story_siren", Vector3(ST_X + 60, 4, BUMP_Z - 60), 0.8)

	# ---------------------------------------------------------- C. people, at a distance
	var people := []
	for spec in [["citizen_casual", Vector3(ST_X - 9.2, 0, BUMP_Z - 21.0), "plead"], ["citizen_woman", Vector3(ST_X - 10.0, 0, BUMP_Z - 23.0), "cry"],
			["citizen_elder", Vector3(ST_X + 9.6, 0, BUMP_Z - 19.0), "flail"], ["citizen_young", Vector3(ST_X + 10.4, 0, BUMP_Z - 17.0), "wave"]]:
		var p: Vector3 = spec[1]
		p.y = W.ground_height(p.x, p.z)
		var a := StoryActor.make(W, spec[0], p, atan2(nb - p.x, BUMP_Z - p.z))
		ST.prop(a)
		a.act(spec[2])
		people.append(a)
	var runner := StoryActor.make(W, "citizen_young", Vector3(ST_X + 10.2, W.ground_height(ST_X + 10.2, BUMP_Z - 4.0), BUMP_Z - 4.0), PI)
	ST.prop(runner)
	runner.walk_to(Vector3(ST_X + 10.2, 0, BUMP_Z - 30.0), 4.2)
	Sfx.play("story_scream", Vector3(ST_X - 9.5, 1.6, BUMP_Z - 22.0), 0.9)
	var pc: Vector3 = (people[0].global_position + people[1].global_position) * 0.5
	c.move(pc + Vector3(-1.6, 1.7, -3.2), Vector3(nb, 0.8, BUMP_Z), pc + Vector3(-0.9, 1.6, -2.4), Vector3(nb, 0.9, BUMP_Z), 3.4, 44, 40)
	if not await c.wait(2.4): return
	# the far pavement: an old man waving his arms, the boy running for it
	c.watch(Vector3(ST_X + 6.5, 1.5, BUMP_Z - 26.0), people[2], Vector3(0, 1.3, 6.0), 42)
	Sfx.play("story_scream", Vector3(ST_X + 10, 1.6, BUMP_Z - 18.0), 0.7, 1.15)
	if not await c.wait(2.4): return
	# the whole street: smoke, horns, the thing roaring in the middle of it
	ch.slam = 0.01
	Sfx.play("horn", car_e.global_position, 0.6, 1.1)
	c.move(Vector3(ST_X - 12, 10, BUMP_Z - 30), Vector3(ST_X, 0, BUMP_Z), Vector3(ST_X - 15, 13, BUMP_Z - 38), Vector3(ST_X, 0, BUMP_Z + 4), 4.0, 50, 50)
	if not await c.wait(3.4): return
	c.fade(true, 1.4)
	if not await c.wait(1.0): return
	Sfx.loop("cine", "", false)

	# ---------------------------------------------------------- D. Unit 07, across town
	for n in [bump, car_a, car_b, car_c, car_d, car_e, runner] + people:
		if is_instance_valid(n) and n is Node3D:
			n.visible = false
	ch.stop = true
	Sfx.loop("cine", "engine", true, null, 0.22)
	Sfx.music("drone", 0.14, 0.75)
	var body: Node3D = T.body
	# outside: the parked truck at the kerb, the cab lit by the dash
	var dash := OmniLight3D.new()
	dash.light_color = Color("#9fd0ff")
	dash.light_energy = 0.35
	dash.omni_range = 1.4
	dash.position = Vector3(0.45, 1.45, 1.2)
	body.add_child(dash)
	ST.prop(dash)
	c.cut(T.world_pt(4.5, 7.0) + Vector3(0, 1.6, 0), T.global_position + Vector3(0, 1.4, 0.0), 46)
	c.fade(false, 1.0)
	if not await c.wait(2.6): return
	# in the cab: from the passenger seat, the engineer at the wheel
	c.track(body, Vector3(-0.42, 1.68, 1.05), Vector3(0.45, 1.66, 0.62), 50)
	if not await c.wait(1.6): return
	# the phone: a chime, a buzz
	Sfx.play("story_ping", body.global_transform * Vector3(0.45, 1.4, 0.9), 0.9)
	Sfx.play("story_buzz", body.global_transform * Vector3(0.45, 1.4, 0.9), 0.6)
	if not await c.wait(0.7): return
	P.cine_action = "drive_phone"
	var phone := Phone.make(P)
	ST.prop(phone)
	phone.page(0)
	if not await c.wait(1.2): return
	# the report, readable: over his shoulder, a slow push onto the screen
	c.follow(func(): return phone.screen_pt(), func(): return phone.view_dir() * 0.36 + Vector3(0, 0.02, 0), 34, 20.0, 0.2)
	if not await c.wait(1.0): return
	c.follow(func(): return phone.screen_pt(), func(): return phone.view_dir() * 0.27, 32, 20.0, 0.2)
	Sfx.play("story_ping", phone.global_position, 0.5)
	if not await c.wait(4.6): return
	# his face as it sinks in
	P.cine_action = "drive_shock"
	var head: Node3D = P.rig.head_att
	# a little below his eyes, looking up into his face (the helmet brim must not hide it)
	c.follow(func(): return head.global_position + Vector3(0, 0.08, 0), func(): return (T.global_basis * Vector3(-0.3, -0.3, 0.62)).normalized() * 0.85, 32, 12.0, 0.2)
	Sfx.play("story_slowmo", null, 0.3)
	c.say("Engineer", "Matab Al-Harah…!", 2.4)
	if not await c.wait(2.6): return
	# the location, set
	P.cine_action = "drive_phone"
	phone.page(1)
	Sfx.play("click", phone.global_position, 0.6)
	c.follow(func(): return phone.screen_pt() - phone.global_basis.y * 0.012, func(): return phone.view_dir() * 0.33 - phone.global_basis.x * 0.03, 32, 20.0, 0.2)
	if not await c.wait(0.5): return
	Sfx.play("story_ping", phone.global_position, 0.5, 1.2)
	if not await c.wait(2.4): return
	# phone in the cradle, beacon on, away
	P.cine_action = ""
	phone.visible = false
	Sfx.play("radio", body.global_transform * Vector3(0.0, 1.5, 1.1), 0.45)
	c.say("Engineer", "Unit 07 en route.", 2.2)
	if not await c.wait(0.6): return
	T.beacon = true
	c.track(T, Vector3(1.8, 3.0, -3.0), Vector3(0, 1.8, 0.8), 50)
	if not await c.wait(1.6): return
	Sfx.loop("cine", "", false)
	ST.drive(Vector3(T.global_position.x, 0, -170), Vector3(T.global_position.x, 0, 170), T.global_position, 3.0)
	c.track(T, Vector3(-3.0, 0.8, 9.0), Vector3(0, 1.1, 0), 44, 3.0)
	if not await c.wait(2.6): return
	c.fade(true, 1.2)
	if not await c.wait(1.0): return

## the engineer's phone: in his right hand, its screen turned to his face (placed every frame from the hand
## and head bones, so it stays in the hand whatever the arm does). Page 0: the report; page 1: the map pin.
class Phone:
	extends Node3D
	var P: Player
	var screen: Node3D
	var pages: Array = []
	const W_ := 0.072
	const H_ := 0.152

	static func make(p: Player) -> Phone:
		var ph := Phone.new()
		ph.P = p
		Game.world.add_child(ph)
		ph._build()
		return ph

	func _build() -> void:
		var case_m := U.mat(Color("#16181b"), 0.35, 0.4)
		U.mesh_node(Furniture.rbox(W_, H_, 0.009, 0.006), case_m, Vector3(0, 0, -0.0045), self, false)
		screen = Node3D.new()
		screen.position = Vector3(0, 0, 0.0002)
		add_child(screen)
		var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
		var fontr: Font = load("res://assets/fonts/IBMPlexSansArabic-Regular.ttf")
		var quad := func(parent: Node3D, w: float, h: float, col: Color, at: Vector3) -> MeshInstance3D:
			var q := QuadMesh.new()
			q.size = Vector2(w, h)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = col
			return U.mesh_node(q, m, at, parent, false)
		var text := func(parent: Node3D, t: String, at: Vector3, h: float, col: Color, w: float, bold := true) -> Label3D:
			var l := Label3D.new()
			l.text = t
			l.font = font if bold else fontr
			l.font_size = 64
			l.pixel_size = h / 64.0
			l.modulate = col
			l.outline_size = 0
			l.shaded = false
			l.double_sided = false
			l.width = w / l.pixel_size
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.position = at
			parent.add_child(l)
			return l
		# page 0: the lock screen with the operations notification
		var p0 := Node3D.new()
		screen.add_child(p0)
		quad.call(p0, W_ - 0.005, H_ - 0.006, Color("#0d1b2a"), Vector3.ZERO)
		text.call(p0, "01:52", Vector3(0, 0.05, 0.0003), 0.016, Color(1, 1, 1, 0.9), 0.06)
		var card := Node3D.new()
		card.position = Vector3(0, -0.006, 0.0004)
		p0.add_child(card)
		quad.call(card, W_ - 0.011, 0.074, Color("#f4f1ea"), Vector3.ZERO)
		quad.call(card, W_ - 0.011, 0.014, Color("#d32f2f"), Vector3(0, 0.03, 0.0002))
		text.call(card, I18n.t("Al Rimal Municipality · Operations") + " · " + I18n.t("now"), Vector3(0, 0.0305, 0.0004), 0.0042, Color.WHITE, 0.058)
		text.call(card, I18n.t(REPORT), Vector3(0, -0.006, 0.0004), 0.0058, Color("#1c1c1c"), 0.056)
		pages.append(p0)
		# page 1: the map, the yard pinned, navigation on
		var p1 := Node3D.new()
		screen.add_child(p1)
		quad.call(p1, W_ - 0.005, H_ - 0.006, Color("#1f2a24"), Vector3.ZERO)
		for k in 5:
			quad.call(p1, W_ - 0.005, 0.0022, Color("#3d4a42"), Vector3(0, -0.05 + k * 0.025, 0.0002))
			quad.call(p1, 0.0022, H_ - 0.006, Color("#3d4a42"), Vector3(-0.026 + k * 0.013, 0, 0.0002))
		var route: MeshInstance3D = quad.call(p1, 0.0035, 0.06, Color("#3aa0ff"), Vector3(0.006, -0.012, 0.0003))
		route.rotation.z = 0.5
		var pin: MeshInstance3D = quad.call(p1, 0.011, 0.011, Color("#e53935"), Vector3(0.018, 0.02, 0.0004))
		pin.rotation.z = PI / 4
		quad.call(p1, W_ - 0.011, 0.034, Color("#f4f1ea"), Vector3(0, -0.05, 0.0004))
		text.call(p1, I18n.t("Location set: Old Al-Waha Works yard"), Vector3(0, -0.044, 0.0006), 0.0052, Color("#1c1c1c"), 0.056)
		quad.call(p1, 0.04, 0.009, Color("#2e7d32"), Vector3(0, -0.059, 0.0006))
		text.call(p1, I18n.t("Navigate"), Vector3(0, -0.059, 0.0008), 0.0045, Color.WHITE, 0.04)
		pages.append(p1)
		page(0)

	func page(i: int) -> void:
		for k in pages.size():
			pages[k].visible = k == i

	func screen_pt() -> Vector3:
		return screen.global_position

	## from the screen towards the reader's eye (unit)
	func view_dir() -> Vector3:
		return global_basis.z.normalized()

	func _process(_dt: float) -> void:
		if not is_instance_valid(P):
			return
		var sk: Skeleton3D = P.rig.skel
		var wr: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand.R")).origin
		var el: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("forearm.R")).origin
		var head: Vector3 = P.rig.head_att.global_position + Vector3(0, 0.05, 0)
		var palm := wr + (wr - el).normalized() * 0.07
		var to_eye := (head - palm).normalized()
		# screen (+z) faces the eye, the long side up along the forearm's direction
		var up := (wr - el).normalized()
		up = (up - to_eye * up.dot(to_eye)).normalized()
		if up.length() < 0.1:
			up = Vector3.UP
		var x := up.cross(to_eye).normalized()
		global_basis = Basis(x, up, to_eye)
		# held by its lower end, in front of the fingers: the screen is clear of the hand
		global_position = palm + to_eye * 0.03 + up * 0.05

## the street's puppets: the cars' simple physics, the bump's rise, lunge and slam, the wrecks smoking
class _Chaos:
	extends Node
	var bump: SpeedBumpBoss
	var cars: Array = []
	var rise := false
	var lunge := {}
	var brake := {}
	var slam := -1.0
	var holes: Array = []
	var stop := false
	var _sweep := 0.0

	func car(col: Color, kind: String, at: Vector3, face: float, v: float) -> Node3D:
		var n := CarModel.make(col, kind)
		n.collision_layer = 0
		n.collision_mask = 0
		Game.world.add_child(n)
		Game.main.story.prop(n)
		n.global_position = at + Vector3(0, 0.02, 0)
		n.rotation.y = face
		cars.append({"n": n, "v": v, "stage": "drive" if v > 0.0 else "parked", "vel": Vector3.ZERO, "spin": Vector3.ZERO, "smoke": 0.0})
		return n

	func _c(n: Node3D) -> Dictionary:
		for c in cars:
			if c.n == n:
				return c
		return {}

	func state(n: Node3D) -> String:
		return _c(n).get("stage", "")

	func place(n: Node3D, at: Vector3, v: float) -> void:
		var c := _c(n)
		n.global_position = at + Vector3(0, 0.02, 0)
		c.v = v
		c.stage = "drive"

	## the front wheel drops into the pothole: nose down, leaning
	func sink(n: Node3D) -> void:
		var c := _c(n)
		c.stage = "wreck"
		n.global_position.y = -0.1
		n.rotation = Vector3(0.14, n.rotation.y, -0.1)
		Sfx.play("crash", n.global_position, 0.7, 1.2)
		Game.fx.burst("asphalt", n.global_position + Vector3(0, 0.3, 0), 12)

	## a car flung into a parked one: both shunted, sparks and glass
	func _shunt(c: Dictionary) -> void:
		var n: Node3D = c.n
		if not c.has("into") or not is_instance_valid(c.into) or n.global_position.distance_to(c.into.global_position) > 3.0:
			return
		var o: Node3D = c.into
		c.erase("into")
		Sfx.play("crash", o.global_position, 1.0, 0.9)
		Sfx.play("imp_metal", o.global_position, 0.8)
		Game.fx.burst("spark", o.global_position + Vector3(0, 0.7, 0), 20)
		Game.fx.burst("concrete", o.global_position + Vector3(0, 0.9, 0), 10)
		o.global_position += Vector3(0.6, 0, -1.4)
		o.rotation.y += 0.5
		_c(o).stage = "wreck"
		c.vel *= Vector3(0.1, 1.0, 0.1)
		c.spin *= 0.3
		Game.cam.shake(0.3)

	func _process(dt: float) -> void:
		if stop or not is_instance_valid(bump):
			return
		# keep the city's own traffic off this stretch
		_sweep -= dt
		if _sweep <= 0.0:
			_sweep = 1.0
			Game.world.traffic.clear_along(Vector3(ST_X, 0, BUMP_Z - 70), Vector3(ST_X, 0, BUMP_Z + 70), 30.0)
		if rise:
			bump.sink = maxf(0.0, bump.sink - dt * 0.65)
		if not lunge.is_empty():
			lunge.t += dt
			var to: Vector3 = lunge.to
			var rel := to - bump.pos
			rel.y = 0
			if rel.length() > 0.1 and lunge.t > 0.35:
				bump.pos += rel.normalized() * minf(rel.length(), dt * 9.0)
				bump.yaw += U.ang_diff(bump.yaw, 0.35) * minf(1.0, dt * 3.0)
				bump._atk = "launch"
			else:
				bump._atk = ""
			var tc := _c(lunge.target)
			if tc.stage == "drive" and (lunge.target as Node3D).global_position.distance_to(bump.pos) < 6.2:
				tc.stage = "air"
				tc.vel = Vector3(2.6, 3.0, -12.0)
				tc.spin = Vector3(0.0, 4.5, 1.2)
				Sfx.play("crash", (lunge.target as Node3D).global_position, 1.0)
				Sfx.play("bump_slam", bump.pos, 0.9)
				Game.fx.burst("spark", (lunge.target as Node3D).global_position + Vector3(0, 0.6, 0), 14)
				Game.cam.shake(0.3)
				bump._hurt_flash = 1.0
				tc.into = lunge.into
		if not brake.is_empty():
			var bc := _c(brake.car)
			var bn: Node3D = brake.car
			if bc.stage == "drive" and bn.global_position.z > float(brake.at) - 14.0:
				bc.stage = "braking"
				Sfx.play("tire_screech", bn.global_position, 1.0)
		if slam >= 0.0:
			slam += dt
			bump._atk = "slam"
			bump._atk_t = slam
			if slam > 1.05 and not bump._atk_data.has("slammed"):
				bump._atk_data.slammed = true
				Sfx.play("bump_slam", bump.pos, 1.0)
				Sfx.play("shockwave", bump.pos, 0.8)
				Game.fx.burst("asphalt", bump.pos + Vector3(0, 0.4, 0), 30)
				Game.fx.burst("dust", bump.pos + Vector3(0, 0.4, 0), 20)
				Game.cam.shake(0.6)
				bump._spawn_ring()
				for h in holes:
					bump._spawn_hole(h)
				holes.clear()
			if slam > 1.9:
				slam = -1.0
				bump._atk = ""
				bump._atk_data.erase("slammed")
		bump.rings = bump.rings.filter(func(r): return is_instance_valid(r.node) and not r.node.is_queued_for_deletion())
		for r in bump.rings:
			r.r += dt * 9.0
			(r.node as Node3D).scale = Vector3(r.r, 1, r.r)
			if r.r > 22.0:
				r.node.queue_free()
		bump.puppet_tick(dt)
		for c in cars:
			var n: Node3D = c.n
			if not is_instance_valid(n):
				continue
			var fwd := Vector3(sin(n.rotation.y), 0, cos(n.rotation.y))
			match c.stage:
				"drive":
					n.global_position += fwd * c.v * dt
					CarModel.spin_wheels(n, c.v * dt)
					# reaching the bump at speed: launched
					var lp := Basis(Vector3.UP, bump.yaw).inverse() * (n.global_position - bump.pos)
					if absf(lp.z) < 2.6 and absf(lp.x) < SpeedBumpBoss.SEGS * SpeedBumpBoss.SEG_L * bump.size_k * 0.5 and bump.sink < 0.2 and lunge.is_empty():
						c.stage = "air"
						c.vel = fwd * c.v * 0.85 + Vector3(0, 8.5, 0)
						c.spin = Vector3(4.2, 0.6, 1.4)
						Sfx.play("crash", n.global_position, 1.0)
						Sfx.play("bump_launch", n.global_position, 1.0)
						Game.fx.burst("asphalt", n.global_position + Vector3(0, 0.5, 0), 20)
						Game.fx.burst("spark", n.global_position + Vector3(0, 0.5, 0), 14)
						Game.cam.shake(0.5)
						bump._hurt_flash = 1.0
				"braking":
					c.v = maxf(0.0, c.v - 11.0 * dt)
					n.global_position += fwd * c.v * dt
					n.rotation.y += sin(Time.get_ticks_msec() * 0.02) * dt * 0.8 + dt * 0.35
					if randf() < 0.6:
						Game.fx.burst("dust", n.global_position + Vector3(0, 0.15, 0), 1)
					if c.v <= 0.0:
						c.stage = "stopped"
						Sfx.play("horn", n.global_position, 0.8)
				"air":
					c.vel.y -= 14.0 * dt
					n.global_position += c.vel * dt
					n.rotation += c.spin * dt
					_shunt(c)
					if n.global_position.y <= 0.02 and c.vel.y < 0.0:
						n.global_position.y = 0.02
						if c.vel.y < -3.0:
							c.vel = Vector3(c.vel.x * 0.6, -c.vel.y * 0.25, c.vel.z * 0.6)
							c.spin *= 0.5
							Sfx.play("crash", n.global_position, 0.9, 1.1)
							Game.fx.burst("spark", n.global_position, 12)
							Game.cam.shake(0.25)
						else:
							c.stage = "slide"
							# settle on its roof or wheels, whichever is nearer
							var rx := wrapf(n.rotation.x, -PI, PI)
							n.rotation.x = PI if absf(rx) > PI / 2 else 0.0
							n.rotation.z = 0.0
							if absf(rx) > PI / 2:
								n.global_position.y = 1.45
				"slide":
					_shunt(c)
					var hv := Vector3(c.vel.x, 0, c.vel.z)
					var sp := maxf(0.0, hv.length() - 7.0 * dt)
					c.vel = hv.normalized() * sp if hv.length() > 0.01 else Vector3.ZERO
					n.global_position += c.vel * dt
					if randf() < 0.7 and sp > 0.5:
						Game.fx.burst("spark", n.global_position + Vector3(0, 0.05, 0), 2)
					if sp <= 0.05:
						c.stage = "wreck"
				"wreck", "stopped":
					c.smoke -= dt
					if c.stage == "wreck" and c.smoke <= 0.0:
						c.smoke = 0.18
						Game.fx.burst("dust", n.global_position + Vector3(0, 1.0, 0), 2)

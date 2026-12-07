extends RefCounted
## Cinematic Three: the game's ending. Starts by itself, once, the moment مطب الحارة's HP reaches zero in
## Mission 3 (Story._on_slain); it plays over the real defeated bump, wherever and however it died.
##
##  A  Moments later: the bump lies dead in the yard, flattened and dark; the engineer, catching his breath.
##  B  A school bus (Al Rimal Schools, bus 12, twelve children singing) comes up the road; the road is
##     closed, so the driver cuts through the old yard. Wide: it swings in through the gate, headlights on.
##  C  The engineer sees it: «وقّف! المطب!». Too late. Low by the bump: the front wheels hit the dead hump,
##     the springs bottom out, the nose rears up; side-on, tracking, the whole bus is airborne; inside, the
##     children scream (unhurt: seated, arms over their heads); from below, eleven tonnes against the sky.
##  D  The rescue: the engineer leaps (a superhero arc), lands on one knee in its path, rises with his arms up
##     and catches the falling nose. Seen from behind him, a black silhouette against its headlights. The
##     catch is a real force on the simulated bus: it gives a little, his boots skid, the bus keeps moving,
##     the rear wheels come down; he holds it, then lowers the nose until all four wheels are on the ground.
##     The children cheer.
##  E  The reveal: he walks out in front of the bus and strikes a hero's pose. Push in on his face: he is
##     dead (cartoon dead: X eyes, tongue out, grey). A pause. A sad trombone. He topples over backwards,
##     stiff as a plank. The last shot: his face, close. Fade out; the ending screen.
##
## The bus (SchoolBus) is a rigid-body simulation in its pitch plane: nothing is keyframed. Its speed is
## chosen before it appears by running the same simulation ahead against the dead bump's actual size, so
## the jump, the catch and the set-down work for any bump the fight left behind. The route into the yard is
## planned around whatever is there (barriers, tyre stacks, wrecked cars); if there is no clear line across
## the bump, the scene is restaged during the opening fade (the bump laid across the yard's middle).

static var last_block := ""
const RUN := 24.0           # straight run-up before the crest (m)
const AFTER := 19.0         # clear road needed past the crest
const LEAP_T := 1.05        # the leap's flight time (game seconds)
const GATE := Vector3(-113.0, 0.0, 140.0)
const LANE_X := -108.5      # the road outside, northbound lane
const KID_SCALE := 0.62
const ROAD_V := 7.5         # the bus's speed on the road and through the gate; past the gate the driver floors it

static func run(c: Cinematic) -> void:
	var W = Game.world
	var P: Player = Game.player
	var T: Truck = Game.truck
	var ST = Game.main.story
	var b: SpeedBumpBoss = ST.finale_bump
	if b == null or not is_instance_valid(b):
		b = ST._dead_bump()
		ST.finale_bump = b
	var stats := {"started_at": Engine.get_process_frames(), "hp": b.hp, "state": b.state}
	ST.finale_stats = stats
	c.letterbox(true)
	c.fade(true, 2.5)
	Sfx.music("", 0.0)
	if not await c.wait(0.45): return
	# ------------------------------------------------------------ staging (under the fade)
	var hidden_at := P.global_position
	var hidden_yaw := P.yaw
	P.visible = false
	P.set_tool("")
	if Game.combat_hud:
		Game.combat_hud.hide_boss()
	var t_plan := Time.get_ticks_msec()
	var route := plan(b, P, T)
	stats.ms_plan = Time.get_ticks_msec() - t_plan
	stats.route = {"staged": route.staged, "ang": route.ang, "dir": route.dir, "crest": route.crest_s, "len": route.path.size(), "blocked_by": last_block}
	# the truck must not stand in the bus's way on the road outside
	_clear_road(route, T)
	var prof: Dictionary = b.profile()
	var bus := SchoolBus.make(W)
	ST.prop(bus)
	bus.set_path(route.path, 0.0)
	bus.hump = {"s": route.crest_s, "h": prof.h, "w": prof.w / cos(route.ang)}
	stats.hump = bus.hump.duplicate()
	var driver := StoryActor.make(W, "citizen_elder", bus.global_position, 0.0)
	bus.seat_driver(driver)
	driver.act("drive")
	var kids: Array = []
	for i in 12:
		var k := StoryActor.make(W, "toddler_ahli" if i % 3 != 1 else "toddler_nassr", bus.global_position, 0.0, true, KID_SCALE)
		k.dress("res://assets/characters/kits/school_white.png" if i % 2 == 0 else "res://assets/characters/kits/school_blue.png",
			{"sleeve": "#f6f6f2" if i % 2 == 0 else "#a8cce8", "stripe": "#f6f6f2" if i % 2 == 0 else "#a8cce8", "collar": "#f6f6f2" if i % 2 == 0 else "#a8cce8",
			"collar_line": "#16305a", "cuff": "#f6f6f2" if i % 2 == 0 else "#a8cce8", "cuff_line": "#16305a"})
		bus.seat(k, 1 + i / 2, 1.0 if i % 2 == 0 else -1.0)
		k.act("sit_happy")
		kids.append(k)
	stats.kids = kids.size()
	# the engineer (his double for the stunt work: the same model, rig and outfit), catching his breath
	var e0: Vector3 = route.e0
	var eng := StoryActor.make(W, "engineer", e0, atan2(b.pos.x - e0.x, b.pos.z - e0.z))
	ST.prop(eng)
	ST.finale_engineer = eng
	var F := _Fin.new()
	F.bus = bus
	F.eng = eng
	F.kids = kids
	F.route = route
	F.cleared = _clear_props(route, b)
	F.stats = stats
	W.add_child(F)
	ST.prop(F)
	# how high his hands reach overhead, and how far in front of him in the squat (measured on the rig)
	eng.posed = true
	eng.rig.set_pose_blend(HumanRig.LIFT_HIGH, HumanRig.LIFT_LOW, 0.0, 1.0)
	for i in 4:
		await c.get_tree().process_frame
	var hh: Vector3 = F.hands() - eng.global_position
	eng.rig.set_pose_blend(HumanRig.LIFT_HIGH, HumanRig.LIFT_LOW, 1.0, 1.0)
	for i in 4:
		await c.get_tree().process_frame
	stats.hands_low = (F.hands() - eng.global_position).y
	eng.rig.clear_pose_blend()
	eng.posed = false
	var catch_h: float = hh.y + 0.12               # the bumper's centre, with his palms under it
	stats.hands_high = hh.y
	# the speed that makes the jump and the catch work for this bump
	var t_tune := Time.get_ticks_msec()
	var tune := tune_speed(bus, catch_h, route.gate_s)
	stats.ms_tune = Time.get_ticks_msec() - t_tune
	stats.tune = tune
	bus.st.vx = ROAD_V
	bus.target_speed = ROAD_V
	F.run_v = tune.v
	bus.support = tune.support
	bus.set_lights(true)
	F.catch_h = catch_h
	F.catch_s = tune.catch_s
	Sfx.loop("bus", "kids", true, bus.global_position + Vector3(0, 2, 0), 0.35)

	# ------------------------------------------------------------ A. moments later
	var X: Vector3 = route.cross
	var d: Vector3 = route.dir
	var lat: Vector3 = route.lat
	c.move(X - d * 7.0 + lat * 9.0 + Vector3(0, 3.0, 0), X + d * 2.0, X - d * 5.5 + lat * 7.5 + Vector3(0, 2.2, 0), (X + e0) * 0.5 + Vector3(0, 0.6, 0), 3.6, 46, 42)
	c.fade(false, 0.9)
	eng.act("")
	Sfx.play("breath", e0 + Vector3(0, 1.6, 0), 0.7)
	if not await c.wait(3.0): return

	# ------------------------------------------------------------ B. the bus
	bus.running = true
	Sfx.loop("bus_engine", "bus_engine", true, bus.global_position, 0.6)
	F.sound = true
	c.follow(func(): return bus.body_pt(Vector3(0, 1.8, -1.0)), func(): return (bus.global_basis * Vector3(-7.5, 0.4, 2.5)), 46, 4.0, 0.5)
	c.say("Bus driver", "Road's closed… we'll cut through the old yard, kids!", 3.4)
	if not await c.wait_until(func(): return bus.st.x - SchoolBus.ZC > route.gate_s - 9.0, 6.0): return
	Sfx.play("bus_horn", bus.body_pt(Vector3(0, 1, 4)), 0.9)
	# wide: from past the dead bump (in the foreground), the bus swings in through the gate, headlights first
	c.watch(X + d * 9.0 + lat * 5.5 + Vector3(0, 2.0, 0), bus.body, Vector3(0, 1.4, 0), 40)
	if not await c.wait_until(func(): return bus.st.x - SchoolBus.ZC + SchoolBus.ZF > route.crest_s - 15.0, 5.0): return
	# he sees it
	eng.yaw = atan2(-d.x, -d.z)
	eng.act("wave")
	c.watch(eng.global_position + (d * 2.2 + lat * 1.6).normalized() * 2.6 + Vector3(0, 1.6, 0), eng, Vector3(0, 1.55, 0), 40)
	c.say("Engineer", "STOP! The bump!", 1.8)
	Sfx.play("story_scream", eng.global_position + Vector3(0, 1.6, 0), 0.5, 0.8)
	if not await c.wait_until(func(): return bus.st.x - SchoolBus.ZC + SchoolBus.ZF > route.crest_s - 4.5, 3.0): return

	# ------------------------------------------------------------ C. the jump
	# low by the bump as the front wheels hit it
	# (past the end of the bump, along its crest, on the engineer's side: never inside it, however long it is)
	var along: Vector3 = Basis(Vector3.UP, b.yaw) * Vector3.RIGHT
	along *= signf(along.dot(lat)) if absf(along.dot(lat)) > 0.01 else 1.0
	var low_cam: Vector3 = X + along * (float(prof.len) * 0.5 + 3.6) - d * 2.0 + Vector3(0, 0.4, 0)
	c.cut(low_cam, X - d * 1.0 + Vector3(0, 0.9, 0), 52)
	if not await c.wait_until(func(): return bus.st.x - SchoolBus.ZC + SchoolBus.ZF > route.crest_s - 1.6, 2.0): return
	c.slowmo(0.33, 10.0)
	Sfx.play("story_slowmo", null, 0.6)
	F.time_hit = bus.st.t
	F.plan_leap()
	if not await c.wait_until(func(): return int(bus.st.on) == 0 and float(bus.st.air_t) > 0.12, 2.5): return
	# side-on, tracking: the whole bus in the air
	stats.airborne = true
	for k in kids:
		k.act("sit_scared")
	Sfx.loop("bus", "", false)
	Sfx.play("kids_scream", bus.body_pt(Vector3(0, 2, -2)), 1.0)
	# side-on, tracking the bus through the air: he leaps across the foreground (the leap starts at the hit,
	# planned from the bus's own simulation: the catch is only ~1.1 game seconds after the hit)
	F.plan_leap()     # again, from where the bus really is now
	c.follow(func(): return bus.body_pt(Vector3(0, 1.2, -1.5)).lerp(eng.global_position + Vector3(0, 1.0, 0), 0.25), func(): return lat * 14.0 - d * 1.0 + Vector3(0, -0.6, 0), 54, 8.0, 0.4)
	if not await c.wait_until(func(): return F.stage != "wait" and F.stage != "leap", 1.6): return
	stats.timeline = {"landed": snappedf(bus.st.t - F.time_hit, 0.01), "leap_at": snappedf(F.leap_at - F.time_hit, 0.01), "leap_t": snappedf(F.leap_t, 0.01)}
	# inside: the aisle, the children (scared, unhurt, in their seats)
	if not bool(bus.st.sup_on):
		c.track(bus.body, Vector3(0.0, 2.6, 1.3), Vector3(0.0, 1.55, -3.6), 66)
		if not await c.wait_until(func(): return bool(bus.st.sup_on), 0.16): return
	# from below, ahead of it on the ground: eleven tonnes coming down on him, arms up
	if not bool(bus.st.sup_on):
		var cs: Vector3 = bus.at(F.catch_s)
		var low := cs + d * 5.5 - lat * 1.6 + Vector3(0, 0.3, 0)
		c.follow(func(): return bus.world_nose().lerp(cs + Vector3(0, 1.2, 0), 0.35), func(): return low - bus.world_nose().lerp(cs + Vector3(0, 1.2, 0), 0.35), 64, 30.0, 0.2)
		if not await c.wait_until(func(): return float(bus.world_nose().y) < F.catch_h + 0.9, 0.2): return
	stats.leapt = true

	# ------------------------------------------------------------ D. the catch: a silhouette
	# low behind him, looking up past him at the falling bus: he stays in the lower third, the headlights over him
	var sil_aim := func() -> Vector3: return (eng.global_position + Vector3(0, 1.4, 0)).lerp(bus.world_nose(), 0.35)
	c.follow(sil_aim, func(): return eng.global_position + d * 3.4 + lat * 0.6 + Vector3(0, 0.5, 0) - sil_aim.call(), 52, 10.0, 0.4)
	await c.get_tree().process_frame
	F.sil = true      # from the first frame drawn from behind him
	if not await c.wait_until(func(): return F.stage == "hold", 2.5): return
	stats.catch_frame = Engine.get_process_frames()
	c.flash(0.3)
	c.shake(0.9)
	Sfx.play("story_impact", bus.world_nose(), 1.0)
	Sfx.play("screech", eng.global_position, 0.8, 0.6)
	Sfx.music("story_hero", 0.65)
	Game.fx.burst("dust", eng.global_position + Vector3(0, 0.2, 0) - d * 0.6, 14)
	Game.fx.burst("asphalt", eng.global_position + Vector3(0, 0.1, 0), 10)
	if not await c.wait(0.18): return
	c.slowmo(0.6, 2.5)
	if not await c.wait(0.5): return
	F.sil = false
	c.slowmo(1.0, 2.0)
	# side-on: he holds it, the rear wheels come down, he lowers the nose
	c.follow(func(): return (eng.global_position + Vector3(0, 1.1, 0)).lerp(bus.body_pt(Vector3(0, 1.4, 0)), 0.3), func(): return lat * 6.0 - d * 1.2 + Vector3(0, 0.7, 0), 50, 3.0, 0.4)
	Sfx.play("metal_creak", bus.world_nose(), 0.8)
	if not await c.wait_until(func(): return float(bus.st.sup_t) > float(bus.support.hold) + 0.3, 3.0): return
	Sfx.play("metal_creak", bus.world_nose(), 0.7, 0.85)
	if not await c.wait_until(func(): return bool(bus.st.sup_done), 6.0): return
	stats.set_down = true
	Sfx.play("bump_land", bus.world_nose(), 0.6)
	Game.fx.burst("dust", bus.world_nose() + Vector3(0, -0.3, 0), 16)
	c.shake(0.2)
	if not await c.wait(0.9): return
	# the children, safe: cheering at the windows
	for k in kids:
		k.act("sit_cheer")
	bus.flashers = true
	Sfx.play("kids_cheer", bus.body_pt(Vector3(0, 2, -2)), 1.0)
	c.track(bus.body, Vector3(-SchoolBus.HW - 2.6, 2.0, -0.6), Vector3(0, 1.9, -1.9), 44)
	if not await c.wait(2.6): return

	# ------------------------------------------------------------ E. the reveal
	F.stage = "stand"
	if not await c.wait(0.9): return
	var front: Vector3 = eng.global_position + d * 3.0
	eng.posed = false
	eng.rig.clear_pose_blend()
	eng.walk_to(front, 1.1)
	c.watch(front + d * 6.5 + lat * 1.2 + Vector3(0, 1.0, 0), eng, Vector3(0, 1.3, 0), 44)
	if not await c.wait_until(func(): return eng.arrived(), 4.0): return
	eng.yaw = atan2(d.x, d.z)
	eng.act("hero")
	# a warm light on his face for the reveal (the bus's headlights are behind him)
	var fill := OmniLight3D.new()
	fill.light_color = Color("#ffe2b8")
	fill.light_energy = 1.4
	fill.omni_range = 4.0
	W.add_child(fill)
	ST.prop(fill)
	fill.global_position = eng.global_position + d * 1.6 + Vector3(0, 1.9, 0)
	if not await c.wait(2.2): return
	# push in on his face
	eng.act("dead_stiff")
	eng.go_lifeless(1.0)
	stats.lifeless = true
	var hp: Vector3 = eng.face_point() + Vector3(0, -0.03, 0)
	Sfx.music("story_hero", 0.0)
	c.move(hp + d * 3.0 + Vector3(0, 0.05, 0), hp + Vector3(0, -0.15, 0), hp + d * 0.62 + Vector3(0, 0.0, 0), hp, 3.4, 40, 34)
	if not await c.wait(3.4): return
	stats.face_dist = Game.cam.cam.global_position.distance_to(eng.face_point())
	stats.reveal_frame = Engine.get_process_frames()
	Sfx.music("", 0.0)
	# the pause … and the sting
	if not await c.wait(1.4): return
	Sfx.play("story_trombone", null, 0.9)
	if not await c.wait(2.0): return
	# stiff as a plank: over backwards
	c.watch(eng.global_position + lat * 3.6 + d * 0.8 + Vector3(0, 1.1, 0), eng, Vector3(0, 0.6, 0), 46)
	F.stage = "topple"
	if not await c.wait_until(func(): return F.stage == "down", 2.5): return
	Sfx.play("story_thud", eng.global_position, 1.0)
	Game.fx.burst("dust", eng.global_position - d * 0.9 + Vector3(0, 0.1, 0), 18)
	c.shake(0.25)
	if not await c.wait(0.9): return
	# the last shot: his face
	var hd: Vector3 = eng.face_point()
	c.cut(hd + Vector3(0, 0.7, 0) + d * 0.22, hd, 34)
	stats.final_frame = Engine.get_process_frames()
	if not await c.wait(2.8): return
	stats.final_face_dist = Game.cam.cam.global_position.distance_to(eng.face_point())
	c.fade(true, 0.7)
	if not await c.wait(1.6): return
	stats.completed = true
	ST.finale_end = {"pos": eng.global_position, "yaw": eng.yaw}
	if P.global_position.distance_to(hidden_at) < 0.01:
		P.yaw = hidden_yaw

# ================================================================ route
## a line across the dead bump the bus can take: from the road outside, in through the east gate, a
## straight run-up across the crest and clear ground beyond it. Restages the bump if nothing fits.
static func plan(b: SpeedBumpBoss, P: Player, T: Truck) -> Dictionary:
	for attempt in 2:
		var X := Vector3(b.pos.x, 0, b.pos.z)
		var crest := Basis(Vector3.UP, b.yaw) * Vector3.RIGHT
		var nrm := Basis(Vector3.UP, b.yaw) * Vector3.BACK
		var best := {}
		for ang in [0.0, 0.18, -0.18, 0.34, -0.34]:
			for sgn in [1.0, -1.0]:
				var d: Vector3 = (nrm * sgn).rotated(Vector3.UP, ang).normalized()
				for run_len in [RUN, RUN - 5.0]:
					var r := _try(X, d, ang, run_len, b, P, T)
					if r.is_empty():
						continue
					var score: float = -absf(ang) * 10.0 + run_len * 0.2 - r.bend
					if best.is_empty() or score > best.score:
						r.score = score
						best = r
		if not best.is_empty():
			best.staged = attempt > 0
			_side(best, b)
			return best
		# nothing fits: lay the bump across the middle of the yard, clear what's in the line (wrecks)
		b.pos = SpeedBumpBoss.C + Vector3(-1.5, 0, 0)
		b.yaw = PI / 2
		b._animate(0.016)
		for w in b.wrecks:
			if is_instance_valid(w) and absf(w.global_position.z - SpeedBumpBoss.C.z) < 6.0:
				w.visible = false
				w.global_position += Vector3(0, -20, 0)
	# the staged line always fits; never get here
	var r2 := _try(SpeedBumpBoss.C, Vector3.LEFT, 0.0, RUN, b, P, T, true)
	r2.staged = true
	_side(r2, b)
	return r2

static func _try(X: Vector3, d: Vector3, ang: float, run_len: float, b: SpeedBumpBoss, P: Player, T: Truck, force := false) -> Dictionary:
	var A := X - d * run_len
	var E := X + d * (AFTER + 8.0)
	var L := SpeedBumpBoss.C
	var inside := func(p: Vector3, m: float) -> bool: return absf(p.x - L.x) < 25.5 - m and absf(p.z - L.z) < 25.5 - m
	if not force and (not inside.call(A, 2.0) or not inside.call(X + d * AFTER, 2.0)):
		return {}
	# the road outside: up the northbound lane, left through the gate
	var pts: Array = []
	var s0 := Vector3(LANE_X, 0, GATE.z - 62.0)
	var s1 := Vector3(LANE_X, 0, GATE.z - 11.0)
	pts.append(s0)
	_line(pts, s0, s1)
	var g1 := Vector3(GATE.x - 3.0, 0, GATE.z)
	_bez(pts, s1, s1 + Vector3(0, 0, 6.5), g1 + Vector3(6.5, 0, 0), g1)
	var gate_s := _len(pts)
	# inside: a smooth curve onto the run-up line
	var hl: float = clampf(g1.distance_to(A) * 0.42, 3.0, 14.0)
	_bez(pts, g1, g1 + Vector3(-hl, 0, 0), A - d * hl, A)
	var bend := _bend(pts, gate_s)
	if not force and bend > 1.0 / 6.5:
		return {}
	_line(pts, A, E)
	var crest_s := _len_to(pts, X)
	# clear of the arena's barriers, stacks, poles, the fence and wrecked cars, from the gate to past the crest
	if not force:
		var space: PhysicsDirectSpaceState3D = Game.world.get_world_3d().direct_space_state
		var q := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.9, 2.6, 1.4)
		q.shape = box
		q.collision_mask = 1
		# the tyre stacks are moved aside for the scene wherever the line runs (_clear_props)
		var ex: Array[RID] = [P.get_rid(), T.get_rid()]
		for sb in _tyre_blocks(b):
			ex.append(sb.get_rid())
		q.exclude = ex
		var acc := 0.0
		for i in range(1, pts.size()):
			var a: Vector3 = pts[i - 1]
			var c: Vector3 = pts[i]
			acc += a.distance_to(c)
			if acc < gate_s - 4.0 or acc > crest_s + AFTER:
				continue
			var dd := (c - a)
			if dd.length() < 0.01:
				continue
			q.transform = Transform3D(Basis.looking_at(dd.normalized(), Vector3.UP), c + Vector3(0, 1.75, 0))
			var hit := space.intersect_shape(q, 1)
			if not hit.is_empty():
				var col = hit[0].collider
				last_block = "%s at (%.1f, %.1f)" % [col.name if col else "?", c.x, c.z]
				return {}
			for w in b.wrecks:
				if is_instance_valid(w) and w.visible and Vector2(w.global_position.x - c.x, w.global_position.z - c.z).length() < 3.2:
					last_block = "wreck at (%.1f, %.1f)" % [c.x, c.z]
					return {}
	return {"path": pts, "crest_s": crest_s, "gate_s": gate_s, "cross": X, "dir": d, "ang": ang, "bend": bend}

## which side of the line the engineer waits on (the one with room), and where
static func _side(r: Dictionary, b: SpeedBumpBoss) -> void:
	var d: Vector3 = r.dir
	var lat := d.cross(Vector3.UP).normalized()
	var X: Vector3 = r.cross
	var space: PhysicsDirectSpaceState3D = Game.world.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.2
	q.shape = sph
	q.collision_mask = 1
	var pick := lat
	for sgn in [1.0, -1.0]:
		var p: Vector3 = X + d * 7.0 + lat * sgn * 6.5
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.3, 0))
		var L := SpeedBumpBoss.C
		if space.intersect_shape(q, 1).is_empty() and absf(p.x - L.x) < 23.0 and absf(p.z - L.z) < 23.0:
			pick = lat * sgn
			break
	r.lat = pick
	r.e0 = X + d * 7.0 + pick * 6.5

static func _line(pts: Array, a: Vector3, b: Vector3) -> void:
	var n := maxi(1, int(a.distance_to(b) / 0.5))
	for i in range(1, n + 1):
		pts.append(a.lerp(b, float(i) / n))

static func _bez(pts: Array, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	var n := maxi(8, int(p0.distance_to(p3) / 0.4))
	for i in range(1, n + 1):
		var t := float(i) / n
		var u := 1.0 - t
		pts.append(p0 * u * u * u + p1 * 3.0 * u * u * t + p2 * 3.0 * u * t * t + p3 * t * t * t)

static func _len(pts: Array) -> float:
	var acc := 0.0
	for i in range(1, pts.size()):
		acc += (pts[i - 1] as Vector3).distance_to(pts[i])
	return acc

static func _len_to(pts: Array, X: Vector3) -> float:
	var acc := 0.0
	var best := INF
	var best_s := 0.0
	for i in range(1, pts.size()):
		acc += (pts[i - 1] as Vector3).distance_to(pts[i])
		var dd := Vector2(pts[i].x - X.x, pts[i].z - X.z).length()
		if dd < best:
			best = dd
			best_s = acc
	return best_s

## the sharpest turn past the gate (1 / radius)
static func _bend(pts: Array, from_s: float) -> float:
	var acc := 0.0
	var worst := 0.0
	for i in range(2, pts.size()):
		var a: Vector3 = pts[i - 2]
		var m: Vector3 = pts[i - 1]
		var c: Vector3 = pts[i]
		acc += a.distance_to(m)
		if acc < from_s + 1.0:
			continue
		var d1 := Vector2(m.x - a.x, m.z - a.z)
		var d2 := Vector2(c.x - m.x, c.z - m.z)
		var l := (d1.length() + d2.length()) * 0.5
		if l < 0.05:
			continue
		worst = maxf(worst, absf(d1.angle_to(d2)) / l)
	return worst

## the road outside the gate: the engineer's truck and the city's traffic out of the bus's way
## the yard's tyre stacks (and their blocks) that stand within reach of the bus's path inside the yard are
## moved aside for the scene (put back when it ends): the route planner ignores them for that reason
static func _clear_props(r: Dictionary, b: SpeedBumpBoss) -> Array:
	var out := []
	if b == null or not is_instance_valid(b) or b.arena == null:
		return out
	# the path inside the yard (past the gate), every metre
	var pts: Array = r.path
	var inner := []
	var acc := 0.0
	for i in range(1, pts.size()):
		acc += (pts[i] as Vector3).distance_to(pts[i - 1])
		if acc > float(r.gate_s) - 2.0 and i % 2 == 0:
			inner.append(pts[i])
	var blocks := _tyre_blocks(b)
	for n in b.arena.get_children():
		var is_tyre: bool = n is MeshInstance3D and (n as MeshInstance3D).mesh is TorusMesh
		if not (is_tyre or n in blocks):
			continue
		var p: Vector3 = n.global_position
		for q in inner:
			if Vector2(p.x - q.x, p.z - q.z).length() < 3.6:
				out.append([n, p])
				n.global_position += Vector3(0, -40, 0)
				break
	return out

## the tyre stacks' collision blocks (the boss arena's crash obstacles)
static func _tyre_blocks(b: SpeedBumpBoss) -> Array:
	var out := []
	if b == null or not is_instance_valid(b) or b.arena == null:
		return out
	for n in b.arena.get_children():
		if n is StaticBody3D and n.get_child_count() == 1 and n.get_child(0) is CollisionShape3D:
			var sh: Shape3D = (n.get_child(0) as CollisionShape3D).shape
			if sh is BoxShape3D and (sh as BoxShape3D).size.is_equal_approx(Vector3(1.9, 1.0, 2.8)):
				out.append(n)
	return out

static func _clear_road(r: Dictionary, T: Truck) -> void:
	var a := Vector3(LANE_X, 0, GATE.z - 70.0)
	Game.world.traffic.clear_along(a, GATE, 12.0)
	var tp := T.global_position
	if absf(tp.x - LANE_X) < 5.5 and tp.z > GATE.z - 70.0 and tp.z < GATE.z + 6.0 or Vector2(tp.x - GATE.x, tp.z - GATE.z).length() < 9.0:
		var spot := Vector3(-101.5, 0, GATE.z + 16.0)
		Game.world.traffic.clear_around(spot)
		T.place(spot, PI)
		T.v = 0.0

# ================================================================ the jump, tuned
## the bus's speed for this bump: the same simulation run ahead from the run-up, for a range of speeds;
## the one whose jump is big (nose 3.4–5.6 m up), whose nose comes down where he can catch it, and that
## ends on four wheels with the tail clear of the bump.
static func tune_speed(bus: SchoolBus, catch_h: float, gate_s: float) -> Dictionary:
	var crest: float = bus.hump.s
	var sup := {"armed": true, "catch_h": catch_h, "give": 0.3, "hold": 0.9, "lower": 0.5, "floor_h": 0.45, "k": 2.5e6, "c": 3.0e5, "fmax": 450000.0, "push": 1.6}
	var best := {}
	var tried := []
	var saved: Dictionary = bus.support
	bus.support = sup
	var v := 7.0
	while v <= 13.51:
		var s0: Dictionary = bus.st.duplicate()
		s0.x = gate_s + SchoolBus.ZC
		s0.vx = ROAD_V
		s0.target = v
		var r := _sim(bus, s0, crest)
		r.v = v
		tried.append({"v": v, "ok": r.ok, "peak": snappedf(r.peak, 0.01), "catch": snappedf(r.catch_x, 0.1), "why": r.why})
		var score: float = -absf(r.peak - 4.3)
		if r.ok and (best.is_empty() or score > best.score):
			r.score = score
			best = r
		v += 0.5
	bus.support = saved
	if best.is_empty():
		# none qualified: the biggest jump that still came down on its wheels
		for t in tried:
			if best.is_empty() or t.peak > best.peak:
				best = {"v": t.v, "peak": t.peak, "ok": false, "catch_s": crest + 10.0, "t_catch_from_hit": 1.6, "why": t.why}
	best.support = sup
	best.tried = tried
	return best

static func _sim(bus: SchoolBus, s: Dictionary, crest: float) -> Dictionary:
	var out := {"ok": false, "peak": 0.0, "catch_x": 0.0, "catch_s": 0.0, "t_catch_from_hit": 0.0, "why": ""}
	var t := 0.0
	var t_hit := -1.0
	var air := 0.0
	var max_th := 0.0
	while t < 16.0:
		bus.tick(s, SchoolBus.DT)
		t += SchoolBus.DT
		var front: float = s.x - SchoolBus.ZC + SchoolBus.ZF
		if t_hit < 0.0 and front > crest - 1.6:
			t_hit = t
		if int(s.on) == 0:
			air += SchoolBus.DT
		max_th = maxf(max_th, absf(float(s.th)))
		if bool(s.sup_on) and out.catch_s == 0.0:
			var n := bus.nose_of(s)
			out.catch_s = n.x
			out.catch_x = n.x - crest
			out.t_catch_from_hit = t - t_hit
		if bool(s.sup_done) and absf(float(s.vx)) < 0.05 and absf(float(s.w)) < 0.02 and absf(float(s.vy)) < 0.02:
			break
	out.peak = s.peak
	out.air = air
	out.final = {"on": s.on, "th": s.th, "tail": bus.tail_of(s) - crest, "x": s.x}
	var why := []
	if air < 0.5:
		why.append("no air")
	if s.peak < 3.4 or s.peak > 5.6:
		why.append("peak %.2f" % s.peak)
	if out.catch_s == 0.0:
		why.append("no catch")
	elif out.catch_x < 6.0 or out.catch_x > 15.0:
		why.append("catch at %.1f" % out.catch_x)
	if not bool(s.sup_done) or int(s.on) != 2:
		why.append("not set down")
	if bus.tail_of(s) < crest + float(bus.hump.w) + 0.4:
		why.append("tail on the bump")
	if absf(float(s.th)) > 0.04:
		why.append("not level")
	if max_th > 0.75:
		why.append("pitched %.2f" % max_th)
	out.why = ", ".join(why)
	out.ok = why.is_empty()
	return out

# ================================================================ the engineer and the bus, every frame
## runs after the bus has stepped (process priority) and before the camera: the engineer's leap, his
## hands kept under the bumper while he holds it, the pose following the nose down, the kids, the sound.
class _Fin:
	extends Node
	var bus: SchoolBus
	var eng: StoryActor
	var kids: Array = []
	var route: Dictionary
	var stats: Dictionary
	var stage := "wait"
	var catch_h := 2.1
	var catch_s := 0.0
	var run_v := 9.0
	var leap_at := INF
	var leap_t := LEAP_T

	## when to leap so he lands ~0.4 s before the bus's nose meets his hands: the bus's own simulation,
	## run ahead from its state right now (if that is too soon for a full leap, the leap is quicker)
	func plan_leap() -> void:
		if stage != "wait":
			return
		var s0: Dictionary = bus.st.duplicate()
		s0.target = bus.target_speed
		for f in bus.predict(4.0, 1.0 / 120.0, s0):
			if bool(f.sup_on):
				var until: float = float(f.t)        # from now
				leap_t = clampf(until - 0.4, 0.55, LEAP_T)
				leap_at = bus.st.t + until - 0.4 - leap_t
				stats.leap_plan = {"until_catch": snappedf(until, 0.01), "leap_t": snappedf(leap_t, 0.01)}
				return
	var time_hit := INF
	var sound := false
	var sil := false
	var _t := 0.0
	var _p0 := Vector3.ZERO
	var _p1 := Vector3.ZERO
	var _w := 0.0
	var _k := 0.0
	var _skid := 0.0
	var _skid_clear := 0.0
	var _sil_k := 0.0
	var _fall := 0.0
	var _fall_v := 0.0
	var _wheel_hit := {}
	var max_hand_err := 0.0
	var nose_track: Array = []

	var fill: OmniLight3D
	var cleared := []
	func _exit_tree() -> void:
		for c in cleared:
			if is_instance_valid(c[0]):
				c[0].global_position = c[1]
		cleared = []

	func _ready() -> void:
		process_priority = -10
		# a warm work-light glow on him once he has the bus (the headlights all point away from him)
		fill = OmniLight3D.new()
		fill.light_color = Color(1.0, 0.85, 0.65)
		fill.light_energy = 0.0
		fill.omni_range = 6.0
		fill.shadow_enabled = false
		add_child(fill)

	## the palms as drawn (recorded by the rig's last modifier); the rig itself moved since then by `moved`
	func hands() -> Vector3:
		return eng.rig.palms

	func _face_bus() -> void:
		var d: Vector3 = route.dir
		eng.rotation = Vector3(0, atan2(-d.x, -d.z), 0)
		eng.yaw = eng.rotation.y

	func _process(dt: float) -> void:
		if not is_instance_valid(bus) or not is_instance_valid(eng):
			return
		var d: Vector3 = route.dir
		# keep the city's traffic out of the bus's lane until it is through the gate
		_skid_clear -= dt
		if _skid_clear <= 0.0 and bus.st.x - SchoolBus.ZC < float(route.gate_s):
			_skid_clear = 0.8
			Game.world.traffic.clear_along(Vector3(LANE_X, 0, GATE.z - 75.0), GATE, 9.0)
		if bus.running and bus.st.x - SchoolBus.ZC >= float(route.gate_s) and bus.target_speed != run_v:
			bus.target_speed = run_v
			Sfx.play("bus_horn", bus.body_pt(Vector3(0, 1, 4)), 0.7, 0.95)
		if sound:
			Sfx.loop("bus_engine", "bus_engine", true, bus.body_pt(Vector3(0, 1.0, 3.2)), 0.55 if int(bus.st.on) > 0 else 0.3)
		# dust and asphalt where the wheels meet the bump, once per wheel
		if bus.hump.size() > 0:
			for z in [SchoolBus.ZF, SchoolBus.ZR]:
				var ws: float = bus.st.x - SchoolBus.ZC + z
				if absf(ws - float(bus.hump.s)) < float(bus.hump.w) * 0.6 and not _wheel_hit.has(z):
					_wheel_hit[z] = true
					var p := bus.at(ws) + Vector3(0, float(bus.hump.h), 0)
					Game.fx.burst("asphalt", p, 18)
					Game.fx.burst("dust", p, 14)
					Sfx.play("bump_slam", p, 0.9, 1.25)
					Sfx.play("crash", p, 0.5, 0.7)
					Game.cam.shake(0.35)
		# a trace of the nose (the test checks the fall is slowed, not frozen)
		if bool(bus.st.sup_on) or (stage == "hold" and not bool(bus.st.sup_done)):
			nose_track.append({"t": bus.st.t, "y": bus.world_nose().y, "f": bus.st.sup_f, "vx": bus.st.vx})
		var lit: bool = stage in ["hold", "stand"] and not sil
		fill.light_energy = move_toward(fill.light_energy, 1.6 if lit else 0.0, dt * 3.0 / maxf(0.2, Engine.time_scale))
		fill.global_position = eng.global_position + Vector3(0, 1.6, 0) - route.dir * 1.0 + route.lat * 1.8
		_sil_k = move_toward(_sil_k, 1.0 if sil else 0.0, dt * (8.0 if sil else 2.0) / maxf(0.2, Engine.time_scale))
		eng.rig.body_mat.set_shader_parameter("silhouette", _sil_k)
		match stage:
			"wait":
				if bus.running and bus.st.t >= leap_at:
					stage = "leap"
					_t = 0.0
					_p0 = eng.global_position
					var cs: Vector3 = bus.at(catch_s + 0.45)
					_p1 = Vector3(cs.x, 0.0, cs.z)
					eng.posed = true
					eng.act("leap")
					Sfx.play("story_whoosh", _p0 + Vector3(0, 1, 0), 1.0)
					Game.fx.burst("dust", _p0, 10)
			"leap":
				_t += dt
				var u := clampf(_t / leap_t, 0.0, 1.0)
				var p := _p0.lerp(_p1, u) + Vector3(0, 4.2 * 4.0 * u * (1.0 - u), 0)
				eng.global_position = p
				var tv := _p1 - _p0
				eng.rotation = Vector3(-0.25 * (1.0 - u), atan2(tv.x, tv.z), 0)
				if u >= 1.0:
					stage = "landed"
					_t = 0.0
					_face_bus()
					eng.global_position = _p1
					eng.act("land3")
					Game.fx.burst("dust", _p1 + Vector3(0, 0.1, 0), 14)
					Game.fx.burst("asphalt", _p1 + Vector3(0, 0.05, 0), 10)
					Sfx.play("bump_land", _p1, 1.0, 1.2)
					Game.cam.shake(0.5)
			"landed":
				# up from the landing with his arms raised (a held pose blended over whatever plays)
				_t += dt
				_w = clampf((_t - 0.12) / 0.28, 0.0, 1.0)
				eng.rig.set_pose_blend(HumanRig.LIFT_HIGH, HumanRig.LIFT_LOW, 0.0, _w)
				if _w > 0.0:
					eng.act("lift_high")
				_align(0.35 * _w)
				if bool(bus.st.sup_on):
					stage = "hold"     # the same frame the bus meets his hands
			"hold":
				# the blend between the two poses is steered so his palms stay at the bumper (the palms read back
				# are last frame's, drawn; the nose moves slowly while he holds it, so a plain feedback settles)
				var tgt_y: float = bus.body_pt(Vector3(0, SchoolBus.NOSE.y - 0.12, SchoolBus.NOSE.x - 0.14)).y
				var span: float = maxf(0.3, float(stats.get("hands_high", 2.0)) - float(stats.get("hands_low", 0.6)))
				_k = clampf(_k + (hands().y - tgt_y) / span * 0.8, 0.0, 1.0)
				var k := _k
				eng.act("lift_high" if k < 0.5 else "lift_low")
				eng.rig.set_pose_blend(HumanRig.LIFT_HIGH, HumanRig.LIFT_LOW, k, 1.0)
				_align(1.0)
				# his boots skid while the bus's momentum carries him back
				if float(bus.st.vx) > 0.4:
					_skid -= dt
					if _skid <= 0.0:
						_skid = 0.05
						Game.fx.burst("dust", eng.global_position + Vector3(0, 0.05, 0), 3)
			"stand":
				_w = maxf(0.0, _w - dt * 1.6)
				eng.rig.set_pose_blend(HumanRig.LIFT_HIGH, HumanRig.LIFT_LOW, _k, _w)
				eng.act("")
			"topple":
				# a rigid body tipping over its heels: θ'' = (3g / 2L) sin θ
				_fall_v += 1.5 * 9.8 / 1.8 * sin(maxf(_fall, 0.04)) * dt
				_fall = minf(PI / 2, _fall + _fall_v * dt)
				var face := atan2(d.x, d.z)
				eng.posed = true
				eng.global_basis = Basis(Vector3.UP, face) * Basis(Vector3.RIGHT, -_fall)
				eng.global_position.y = 0.13 * sin(_fall)
				if _fall >= PI / 2:
					stage = "down"

	## move him (on the ground) so his palms are under the bumper; `amt` < 1 eases him there
	func _align(amt: float) -> void:
		var tgt: Vector3 = bus.body_pt(Vector3(0, SchoolBus.NOSE.y - 0.12, SchoolBus.NOSE.x - 0.14))
		if stage == "landed":
			# before the catch: under where the nose will be
			var cs: Vector3 = bus.at(catch_s - 0.14)
			tgt = Vector3(cs.x, catch_h - 0.12, cs.z)
		var h := hands()
		var e := tgt - h
		e.y = 0.0
		eng.global_position += e * amt
		eng.global_position.y = 0.0
		if stage == "hold":
			var err := (tgt - (h + e * amt)).length()     # the palms were drawn where `h` is, before this move
			if bus.st.sup_t > 0.25 and err > max_hand_err:
				stats.hand_worst = {"t": snappedf(bus.st.sup_t, 0.01), "h": h, "tgt": tgt, "e": e, "k": _k, "moved": (h + e * amt) - tgt, "nose": bus.world_nose()}
			max_hand_err = maxf(max_hand_err, err) if bus.st.sup_t > 0.25 else max_hand_err
			stats.hand_err = max_hand_err

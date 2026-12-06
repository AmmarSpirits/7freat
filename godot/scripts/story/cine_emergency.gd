extends RefCounted
## Cinematic Two: An Unusual Report. One continuous sequence that opens Mission 2.
##
##  A  The office at night: the engineer at his desk; the alarm, the monitor turns red:
##     «بلاغ طارئ: طفل في خطر داخل موقع حفريات.»; he's up and out of the room.
##  B  The rush: out of headquarters at a run, into Unit 07, beacon on, racing across Al Rimal.
##  C  The excavation (site S2, flooded): a mother crying at the barrier; the water boils and Abu
##     Mawasir, the pipe monster, rises out of the pit holding a toddler in an Al Ahli shirt up by the collar.
##  D  The standoff: across the pit, western style: the axis wide, the eyes, the hand, the toddler.
##  E  The throw: the monster hurls the child; slow motion, head first, a long comic dive across the pit;
##     on the frame he lands in the engineer's arms the shirt becomes Al Nassr's.
##  F  The fight: the child up on his shoulders, the AK-47 off his back, a burst; the monster collapses
##     into the water.
##  G  A Shawayat Al Khaleej delivery van screams past. He hands the boy back to his mother, smells the
##     grill, and sprints after the van (the chase hands over to gameplay in the next update).
##
## Everything is the live game: the HQ office, the truck on its autopilot, the real site, the pipe
## monster as a puppet, the player's rig and his rifle (cinematic trigger, real bullets and hits).

static func run(c: Cinematic) -> void:
	var W = Game.world
	var H = W.hq
	var T: Truck = Game.truck
	var P: Player = Game.player
	var ST = Game.main.story
	var s = W.site_by_id("S2")
	Game.S.clock = 23 * 60 + 20.0
	c.black()
	c.letterbox(true)
	Sfx.music("drone", 0.22, 0.8)

	# ---------------------------------------------------------- A. the office at night
	var y1: float = H.computer.y
	var chair: Vector3 = H.wp(-14.5, y1, 8.25)
	var dp: Vector3 = H.wp(-14.5, y1, 7.4)
	ST.unseat_player()
	T.place(H.truck_spot, H.truck_yaw)
	T.lights = false
	T.beacon = false
	P.place_at(chair + Vector3(0, 0.03, -0.05), PI)
	P.set_tool("")
	P.cine_action = "sit_type"
	var screen := _monitor(ST, dp + Vector3(-0.55, 1.125, -0.2185))
	# outside: the lit building at night, slowly craning down to the first floor windows
	var hc: Vector3 = H.wp(0, 0, 0)
	c.move(hc + Vector3(24, 16, 46), hc + Vector3(-2, 6, 0), hc + Vector3(14, 8, 34), hc + Vector3(-6, 6.5, 2), 5.0, 46, 40)
	await c.wait(0.3)
	c.fade(false, 1.0)
	if not await c.wait(4.4): return
	# over his shoulder: typing a late report
	c.move(chair + Vector3(0.55, 1.45, 0.75), dp + Vector3(-0.55, 1.05, -0.2), chair + Vector3(0.4, 1.38, 0.45), dp + Vector3(-0.55, 1.1, -0.2), 3.2, 44, 38)
	if not await c.wait(1.8): return
	# the alarm, and the screen goes red
	Sfx.play("story_alarm", dp, 0.9)
	screen.visible = true
	if not await c.wait(1.4): return
	# the monitor: the report, readable
	c.cut(dp + Vector3(-0.55, 1.13, 0.42), dp + Vector3(-0.55, 1.125, -0.2), 40)
	Sfx.play("story_alarm", dp, 0.9)
	if not await c.wait(2.6): return
	# his face, lit red
	var glow := OmniLight3D.new()
	glow.light_color = Color("#ff3b30")
	glow.light_energy = 1.4
	glow.omni_range = 1.6
	glow.position = dp + Vector3(-0.55, 1.12, 0.05)
	W.add_child(glow)
	ST.prop(glow)
	c.track(P.rig.head_att, Vector3(0.18, 0.13, 0.72), Vector3(0, 0.11, 0), 34)
	if not await c.wait(1.6): return
	# up, and out of the room (round the desk to the door)
	P.cine_action = ""
	P.auto_run = true
	var w1: Vector3 = H.wp(-13.0, y1, 8.7)
	var w2: Vector3 = H.wp(-13.0, y1, 2.2)
	c.watch(H.wp(-16.6, y1 + 1.6, 9.6), P, Vector3(0, 1.2, 0), 54)
	P.auto_move = w1
	if not await c.wait_until(func(): return _near(P, w1, 0.4), 3.0): return
	P.auto_move = w2
	if not await c.wait(1.4): return
	glow.queue_free()

	# ---------------------------------------------------------- B. the rush
	var ent: Vector3 = H.wp(0, 0, HQ.HZ + 2.6)
	var door := T.door_pos()
	P.auto_move = null
	P.place_at(Vector3(ent.x, W.ground_height(ent.x, ent.z) + 0.05, ent.z), PI * 0.75)
	P.auto_move = door + Vector3(0.35, 0, -0.2)
	P.auto_run = true
	Sfx.music("drone", 0.3, 1.0)
	c.watch(ent + Vector3(2.6, 1.7, -1.4), P, Vector3(0, 1.1, 0), 50)
	if not await c.wait_until(func(): return _near(P, door + Vector3(0.35, 0, -0.2), 0.5), 6.0): return
	P.auto_move = null
	P.auto_run = false
	P.yaw = atan2(T.global_position.x - door.x, T.global_position.z - door.z)
	P.rig.rotation.y = P.yaw
	P.rig.play_oneshot("enter_vehicle")
	T.open_door(0.55)
	var dcam := T.world_pt(3.6, 3.0)
	c.cut(Vector3(dcam.x, 1.3, dcam.z), T.global_position + Vector3(0, 1.2, 0), 46)
	if not await c.wait(0.9): return
	ST.seat_player()
	T.lights = true
	if not await c.wait(0.4): return
	T.beacon = true
	Sfx.play("horn", T.global_position, 0.6)
	# the beacon bar lighting up, from above the cab
	c.track(T, Vector3(1.6, 3.2, -2.6), Vector3(0, 1.9, 0.6), 50)
	if not await c.wait(1.6): return
	# racing across the city: the eastbound lane of Al-Urubah Rd towards the site
	var lane_z: float = W.R[2] + 3.5
	var stop := Vector3(s.x - s.hx - 6.5, 0, lane_z)
	ST.drive(Vector3(-175, 0, lane_z), Vector3(175, 0, lane_z), Vector3(-30, 0, lane_z), 14.0, stop)
	c.track(T, Vector3(-2.6, 0.7, 7.0), Vector3(0, 1.0, 0), 52, 6.0)
	if not await c.wait(2.6): return
	c.track(T, Vector3(4.6, 1.2, 1.2), Vector3(0, 1.0, 0.8), 46, 6.0)
	if not await c.wait(2.2): return

	# ---------------------------------------------------------- C. the excavation
	ST.open_site(s, 2.3)
	s.set_water(s.floor_y + 1.15)
	if s.lamp:
		U.light_e(s.lamp, 2.0)
	ST.work_lamp(Vector3(s.x - s.hx - 1.0, 0, s.z + s.hz + 0.9), Vector3(s.x + 1.5, 0.5, s.z))
	ST.work_lamp(Vector3(s.x + s.hx + 3.2, 0, s.z - s.hz - 1.4), Vector3(s.x - 1.0, 1.5, s.z))
	# the mother: at the barrier on the engineer's side of the pit (his paths to her and away stay clear of it)
	var mom := StoryActor.make(W, "citizen_woman", Vector3(s.x - s.hx - 2.4, 0.02, s.z + s.hz + 1.7), PI * 0.85)
	ST.prop(mom)
	mom.act("cry")
	var kid := StoryActor.make(W, "toddler_ahli", Vector3(s.x + 1.8, s.floor_y - 2.0, s.z), -PI / 2, true)
	ST.prop(kid)
	kid.act("flail")
	var beast := PipeBeast.create(W, s, Vector3(s.x + 1.8, s.floor_y, s.z))
	ST.prop(beast)
	beast.puppet = true
	beast.state = "cine"
	beast.yaw = -PI / 2
	beast.visible = false
	beast.pose = {"arm_r": -2.75, "fore_r": -0.1, "spr_r": -0.15, "arm_l": 0.3, "jaw": 0.35, "wheel_spd": 3.0}
	var ticker := _Ticker.new()
	ticker.beast = beast
	W.add_child(ticker)
	ST.prop(ticker)
	# the site at night: work lamp, barriers, a mother at the edge; the truck pulls up behind
	Sfx.play("story_sob", mom.global_position + Vector3(0, 1.5, 0), 0.8)
	c.watch(Vector3(s.x + 7.0, 1.7, s.z + s.hz + 5.5), T, Vector3(0, 1.0, 0), 48)
	if not await c.wait_until(func(): return absf(T.v) < 0.2 and T.global_position.distance_to(stop) < 3.0, 9.0): return
	T.auto = null
	# out, running for the rim
	Game.main.exit_truck()
	P.controls = false
	var rim := Vector3(s.x - s.hx - 1.3, 0, s.z)
	P.auto_run = true
	P.auto_move = rim
	c.watch(Vector3(s.x - 2.0, 1.4, s.z + s.hz + 4.5), P, Vector3(0, 1.1, 0), 50)
	if not await c.wait(1.2): return
	# the mother: "My son! That thing took my son!"
	mom.act("plead")
	c.track(mom, Vector3(0.9, 1.55, 1.7), Vector3(0, 1.45, 0), 40, 3.0)
	c.say("Mother", "My son! That thing took my son!", 2.8)
	Sfx.play("story_sob", mom.global_position + Vector3(0, 1.5, 0), 0.9, 1.05)
	if not await c.wait(2.4): return
	P.auto_move = rim
	if not await c.wait_until(func(): return _near(P, rim, 0.35), 3.0): return
	P.auto_move = null
	P.auto_run = false
	P.yaw = PI / 2
	P.rig.rotation.y = P.yaw
	# the water boils, and it rises: low, from the engineer's side of the pit
	Sfx.play("pipe_burst", Vector3(s.x + 1.8, 0.5, s.z), 1.0)
	Sfx.play("rumble", Vector3(s.x + 1.8, 0.5, s.z), 0.8)
	Game.fx.burst("water", Vector3(s.x + 1.8, s.floor_y + 1.2, s.z), 40)
	c.shake(0.5)
	beast.visible = true
	beast.global_position = Vector3(s.x + 1.8, s.floor_y - 3.4, s.z)
	kid.hang = beast.P.aR.hand
	kid.hang_drop = 0.9
	kid.yaw = -PI / 2
	c.move(Vector3(s.x - s.hx - 2.6, 0.7, s.z - 2.2), Vector3(s.x + 1.8, 0.2, s.z), Vector3(s.x - s.hx - 2.4, 0.6, s.z - 2.6), Vector3(s.x + 1.8, 3.2, s.z), 3.6, 50, 44)
	var t_rise := 0.0
	while t_rise < 3.2:
		if not await c.wait(0.05): return
		t_rise += 0.05
		var k := 1.0 - pow(1.0 - clampf(t_rise / 3.0, 0, 1), 2.4)
		beast.global_position.y = lerpf(s.floor_y - 3.4, s.floor_y - 0.2, k)
		if randf() < 0.35:
			Game.fx.burst("water", Vector3(s.x + 1.8 + randf_range(-1, 1), s.floor_y + 1.2, s.z + randf_range(-1, 1)), 5)
		if t_rise > 1.0 and t_rise < 1.06:
			Sfx.play("pipe_roar", beast.global_position + Vector3(0, 3, 0), 1.0)
			Sfx.play("story_wail", kid.global_position, 0.8)
	# up onto the far rim
	var brim := Vector3(s.x + s.hx + 1.4, 0.02, s.z)
	var b0 := beast.global_position
	beast.pose.moving = 1.0
	var t_hop := 0.0
	c.watch(Vector3(s.x + 0.5, 1.8, s.z - 6.2), beast, Vector3(0, 2.4, 0), 48)
	while t_hop < 1.3:
		if not await c.wait(0.03): return
		t_hop += 0.03
		var k := clampf(t_hop / 1.3, 0, 1)
		beast.global_position = b0.lerp(brim, k) + Vector3(0, sin(k * PI) * 1.2, 0)
	beast.global_position = brim
	beast.pose.moving = 0.0
	Sfx.play("pipe_step", brim, 0.9, 0.8)
	c.shake(0.3)

	# ---------------------------------------------------------- D. the standoff
	Sfx.music("tension", 0.5, 1.0)
	Sfx.loop("cine", "wind", true, null, 0.35)
	P.cine_action = "standoff"
	mom.act("cry")
	# the axis: low across the pit, the engineer left, the monster right (wide lens, Leone)
	c.move(Vector3(s.x, 0.4, s.z - 7.4), Vector3(s.x, 1.7, s.z), Vector3(s.x, 0.45, s.z - 6.8), Vector3(s.x, 1.7, s.z), 3.2, 58)
	Sfx.play("story_whistle", null, 0.55)
	if not await c.wait(3.0): return
	# his eyes
	c.track(P.rig.head_att, Vector3(0.0, 0.13, 0.42), Vector3(0, 0.13, 0), 22)
	if not await c.wait(1.4): return
	# its eyes: the pressure gauges, needles twitching
	beast.pose.needle = 1.6
	c.track(beast.P.head, Vector3(0.0, 0.25, 1.35), Vector3(0, 0.2, 0.2), 24)
	if not await c.wait(1.3): return
	beast.pose.needle = -0.4
	# his hand, hovering
	c.track(P.rig, Vector3(-0.95, 0.95, 0.75), Vector3(-0.28, 0.85, 0.0), 30)
	if not await c.wait(1.4): return
	# the toddler, dangling between them
	c.track(kid, Vector3(-0.2, 0.55, 1.2), Vector3(0, 0.5, 0), 30)
	Sfx.play("story_giggle", kid.global_position, 0.6)
	if not await c.wait(1.4): return
	# back on the axis, tighter
	c.cut(Vector3(s.x, 0.6, s.z - 5.6), Vector3(s.x, 1.8, s.z), 54)
	if not await c.wait(1.2): return

	# ---------------------------------------------------------- E. the throw (slow motion)
	Sfx.loop("cine", "", false)
	Sfx.music("", 0.0)
	# wind-up: the arm goes back
	beast.pose.arm_r = -3.5
	beast.pose.spine = 0.25
	beast.pose.rate = 6.0
	Sfx.play("pipe_groan", beast.global_position + Vector3(0, 2, 0), 1.0)
	if not await c.wait(0.7): return
	# the throw
	beast.pose.arm_r = -1.1
	beast.pose.spine = 0.85
	beast.pose.rate = 22.0
	Sfx.play("swoosh", beast.global_position + Vector3(0, 2, 0), 1.0)
	if not await c.wait(0.12): return
	var catch_at := P.global_position + Vector3(sin(P.yaw), 0, cos(P.yaw)) * 0.42 + Vector3(0, 0.62, 0)
	var start := kid.global_position
	var tf := 1.25
	var vel := (catch_at - start) / tf + Vector3(0, 0.5 * 9.8 * tf, 0)
	kid.head_first = true
	kid.throw(vel, Vector3(0, 2.2, 0))
	kid.act("flail")
	P.cine_action = "catch"
	c.slowmo(0.13, 6.0)
	Sfx.play("story_slowmo", null, 0.9)
	Sfx.play("story_wail", kid.global_position, 0.9, 0.55)
	# alongside the flight, a little ahead of him
	var mid := (start + catch_at) * 0.5
	c.move(Vector3(start.x - 0.8, start.y + 0.2, s.z - 4.2), start + Vector3(-1.0, 0, 0), Vector3(catch_at.x + 1.6, catch_at.y + 0.6, s.z - 3.6), catch_at + Vector3(-0.2, 0.2, 0), tf, 44)
	var t_fly := 0.0
	while t_fly < tf:
		await c.get_tree().process_frame
		if c.skipped: return
		t_fly += c.get_process_delta_time()
		if t_fly > tf * 0.55 and c.shot.get("k") == "move" and c.shot.get("dur") == tf:
			# the last stretch: right in front of his face as he dives into the arms
			c.move(c.shot.p1, c.shot.l1, catch_at + Vector3(0.9, 0.45, -1.4), catch_at + Vector3(-0.1, 0.1, 0), tf * 0.45, 40)
	# the impact frame: caught, and the shirt is Al Nassr's
	kid.airborne = false
	kid.head_first = false
	kid.set_kit("toddler_nassr")
	kid.carry(P.rig, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.66, 0.4)))
	kid.act("cling")
	c.flash(0.9)
	c.shake(0.6)
	Sfx.play("story_boing", catch_at, 1.0)
	Sfx.play("imp_body", catch_at, 0.7)
	c.slowmo(1.0, 3.0)
	c.cut(catch_at + Vector3(1.0, 0.35, -1.3), catch_at + Vector3(-0.1, 0.05, 0), 38)
	if not await c.wait(1.0): return
	# he looks down at the new shirt
	c.track(P.rig, Vector3(-0.55, 1.65, 1.25), Vector3(0, 1.1, 0.35), 36)
	c.say("Engineer", "…Nassrawi now?", 2.2)
	Sfx.play("story_giggle", kid.global_position, 0.7)
	if not await c.wait(2.0): return

	# ---------------------------------------------------------- F. the fight
	# up on his shoulders, rifle off his back
	kid.carry(P.rig.head_att, Transform3D(Basis.IDENTITY, Vector3(0, -0.24, -0.02)))
	kid.act("ride")
	P.cine_action = ""
	P.set_tool("ak47")
	beast.pose.arm_r = -0.2
	beast.pose.arm_l = -0.2
	beast.pose.spine = 0.6
	beast.pose.rate = 9.0
	beast.pose.jaw = 0.6
	Sfx.play("pipe_roar", beast.global_position + Vector3(0, 2.5, 0), 1.0)
	Sfx.music("drone", 0.35, 1.2)
	c.move(P.global_position + Vector3(-2.4, 1.8, -2.2), beast.global_position + Vector3(0, 1.8, 0), P.global_position + Vector3(-2.0, 1.6, -1.6), beast.global_position + Vector3(0, 1.9, 0), 2.0, 46)
	if not await c.wait(0.9): return
	var WP = Game.weapon
	beast.hp = 75.0
	WP.cine_targets = [beast]
	var aim_at: Vector3 = beast.P.chest.global_position + Vector3(0, 0.2, 0)
	WP.cine_aim = aim_at
	if not await c.wait(0.6): return
	# a burst, a breath, another, and the head
	for burst in 3:
		if beast.dead:
			break
		WP.cine_aim = (beast.P.head.global_position if burst == 2 else beast.P.chest.global_position + Vector3(0, 0.25, 0))
		WP.cine_trigger = true
		if burst == 1:
			c.cut(beast.global_position + Vector3(-3.2, 1.6, -2.6), beast.global_position + Vector3(0, 2.0, 0), 44)
		if not await c.wait(0.45): return
		WP.cine_trigger = false
		if not await c.wait(0.35): return
	WP.cine_trigger = false
	if not beast.dead:
		beast.damage(999.0, Vector3(1, 0, 0), true)
	# it topples back into the flooded pit
	Sfx.play("splash", Vector3(s.x + 1.5, 0, s.z), 1.0)
	c.watch(Vector3(s.x - 1.5, 2.2, s.z - 6.4), beast, Vector3(0, 1.0, 0), 48)
	var b1 := beast.global_position
	var t_fall := 0.0
	while t_fall < 2.6:
		if not await c.wait(0.03): return
		t_fall += 0.03
		var k := clampf((t_fall - 0.6) / 1.6, 0, 1)
		beast.global_position = b1.lerp(Vector3(s.x + 1.6, s.floor_y - 0.6, s.z), k * k)
		if t_fall > 1.6 and t_fall < 1.64:
			Game.fx.burst("water", Vector3(s.x + 1.6, s.floor_y + 1.2, s.z), 50)
			Sfx.play("splash", Vector3(s.x + 1.6, 0, s.z), 1.0, 0.8)
			c.shake(0.5)
	WP.cine_aim = null
	WP.cine_targets.clear()
	P.set_tool("")
	Sfx.play("boss_win", null, 0.5)
	Sfx.music("", 0.0)

	# ---------------------------------------------------------- G. the van, and the sprint
	var van := DeliveryVan.make(W, Vector3(s.x + 70.0, 0.02, W.R[2] - 3.5), -PI / 2)
	ST.prop(van)
	van.v = 22.0
	van.drive([Vector3(-150, 0.02, W.R[2] - 3.5)], 22.0)
	Sfx.play("horn", van.global_position, 0.9, 1.15)
	Sfx.loop("cine", "engine", true, van.global_position, 0.9)
	# a low wide on the road as it screams past behind him
	c.watch(Vector3(s.x - 5.0, 0.7, W.R[2] - 0.6), van, Vector3(0, 1.2, 0), 54)
	var t_van := 0.0
	while van.global_position.x > s.x - 12.0 and t_van < 6.0:
		if not await c.wait(0.03): return
		t_van += 0.03
		var lp = Sfx.loops.get("cine")
		if lp != null and is_instance_valid(lp) and lp is AudioStreamPlayer3D:
			lp.global_position = van.global_position
	Sfx.play("tire_screech", van.global_position, 0.4)
	# his head turns after it (the grill smell)
	P.yaw = -PI / 2
	P.rig.rotation.y = P.yaw
	c.track(P.rig, Vector3(0.9, 1.75, 1.6), Vector3(0, 1.6, 0), 40)
	if not await c.wait(1.0): return
	Sfx.loop("cine", "", false)
	# the boy back to his mother
	var to_mom := mom.global_position + Vector3(0.3, 0, -0.8)
	P.yaw = 0.0
	P.auto_move = to_mom
	c.watch(Vector3(s.x - s.hx - 6.5, 1.6, s.z - 3.0), P, Vector3(0, 1.3, 0), 46)
	if not await c.wait_until(func(): return _near(P, to_mom, 0.4), 4.0): return
	P.auto_move = null
	P.yaw = 0.0
	P.rig.rotation.y = 0.0
	mom.yaw = PI
	mom.act("catch")
	P.cine_action = "hands"
	c.say("Engineer", "He's safe. Stay here.", 2.4)
	if not await c.wait(0.9): return
	kid.carry(mom.rig, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.68, 0.38)))
	kid.act("cling")
	P.cine_action = ""
	Sfx.play("story_giggle", kid.global_position, 0.6)
	if not await c.wait(1.3): return
	# and after the van, flat out
	var chase := Vector3(s.x - 40.0, 0, W.R[2] - 1.0)
	P.auto_run = true
	P.auto_move = chase
	c.say("Engineer", "Hey! Shawayat Al Khaleej! Wait!", 2.6)
	c.move(P.global_position + Vector3(4.0, 1.4, 1.5), P.global_position + Vector3(-6, 1.2, -2.5), P.global_position + Vector3(-4.0, 1.8, 2.0), P.global_position + Vector3(-20, 1.0, -4.5), 3.6, 50)
	if not await c.wait(3.0): return
	c.fade(true, 1.4)
	if not await c.wait(1.0): return

## the office monitor's emergency screen (hidden until the alarm): red header, the report in Arabic,
## the operations-room footer; laid over the real monitor's screen
static func _monitor(ST, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "EmergencyScreen"
	Game.world.add_child(root)
	ST.prop(root)
	root.global_position = at
	root.visible = false
	var bg := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.46, 0.3)
	bg.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#2a0606")
	bg.material_override = m
	root.add_child(bg)
	var band := MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(0.46, 0.06)
	band.mesh = q2
	var m2 := StandardMaterial3D.new()
	m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m2.albedo_color = Color("#e0271d")
	band.material_override = m2
	band.position = Vector3(0, 0.12, 0.0005)
	root.add_child(band)
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	var mk := func(t: String, y: float, h: float, col: Color, w: float) -> Label3D:
		var l := Label3D.new()
		l.text = t
		l.font = font
		l.font_size = 64
		l.pixel_size = h / 64.0
		l.modulate = col
		l.outline_size = 0
		l.shaded = false
		l.double_sided = false
		l.width = w / l.pixel_size
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = Vector3(0, y, 0.001)
		root.add_child(l)
		return l
	mk.call("⚠  " + I18n.t("EMERGENCY") + "  ⚠", 0.12, 0.032, Color.WHITE, 0.44)
	mk.call(I18n.t("Emergency report: a child in danger inside an excavation site."), 0.015, 0.03, Color("#ffe1dc"), 0.42)
	mk.call(I18n.t("Al Rimal Municipality · Operations"), -0.115, 0.016, Color("#ff8a80"), 0.42)
	# the red header pulses with the alarm
	var tw := root.create_tween().set_loops()
	tw.tween_property(m2, "albedo_color", Color("#7a120c"), 0.3)
	tw.tween_property(m2, "albedo_color", Color("#e0271d"), 0.3)
	return root

static func _near(P: Node3D, p: Vector3, r: float) -> bool:
	return Vector2(P.global_position.x - p.x, P.global_position.z - p.z).length() < r

## steps the puppet monster every frame (it isn't one of the creatures, so nothing else updates it)
class _Ticker:
	extends Node
	var beast: PipeBeast
	func _process(dt: float) -> void:
		if is_instance_valid(beast):
			beast.update(dt)

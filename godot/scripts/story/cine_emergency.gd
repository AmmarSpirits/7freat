extends RefCounted
## Cinematic Two: An Unusual Report. One continuous sequence that opens Mission 2.
##
##  A  The office at night: the engineer at his desk; the alarm, the monitor turns red:
##     «بلاغ طارئ: طفل في خطر داخل موقع حفريات.»; he's up and out of the room.
##  B  The rush: out of headquarters at a run, into Unit 07, beacon on, racing across Al Rimal.
##  C  The excavation (site S2, flooded): a mother crying at the barrier; the water boils and Abu
##     Mawasir, the pipe monster, rises out of the pit holding a toddler in an Al Ahli shirt up by the collar.
##  D  The standoff: across the pit, western style: the axis wide, the eyes, the hand, the toddler.
##  E  The throw: the monster hurls the child; one continuous shot follows him through the air, head
##     first, a quick comic dive across the pit (a touch of slow motion, no floating); on the exact frame
##     his head touches the ground the shirt becomes Al Nassr's; he bounces (unhurt, cartoon physics)
##     straight up into the engineer's arms. No line is spoken: the shirt tells the joke.
##  F  The fight: the child up on his shoulders, the AK-47 off his back, a burst; the monster collapses
##     into the water.
##  G  A Shwaiat Al-Khalij (شواية الخليج) delivery van screams in and pulls up down the road, its
##     livery in close-up. He hands the boy back to his mother, smells the grill, sees the van pull away,
##     and sprints after it (the chase hands over to gameplay in the next update).
##
## Pacing: about two and a half minutes. Each beat holds long enough to read; camera moves are slow
## dollies, push-ins and drifting watches rather than quick cuts; slow motion only for the throw, and
## only a little of it (release to impact is under two seconds on screen).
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
	# outside: the lit building at night, a slow crane down to the first floor windows
	var hc: Vector3 = H.wp(0, 0, 0)
	c.move(hc + Vector3(26, 17, 48), hc + Vector3(-2, 6, 0), hc + Vector3(14, 8, 34), hc + Vector3(-6, 6.5, 2), 7.0, 46, 40)
	await c.wait(0.3)
	c.fade(false, 0.7)
	if not await c.wait(6.4): return
	# over his shoulder: a quiet late shift, typing a report
	c.move(chair + Vector3(0.6, 1.5, 0.85), dp + Vector3(-0.55, 1.05, -0.2), chair + Vector3(0.42, 1.4, 0.5), dp + Vector3(-0.55, 1.1, -0.2), 6.5, 44, 38)
	if not await c.wait(3.2): return
	# the alarm: the screen goes red, his hands stop
	Sfx.play("story_alarm", dp, 0.9)
	screen.visible = true
	P.cine_action = "sit_idle"
	if not await c.wait(2.6): return
	# the monitor: the report, readable, a slow push in
	var scr := dp + Vector3(-0.55, 1.125, -0.2)
	c.move(scr + Vector3(0.05, 0.01, 0.62), scr, scr + Vector3(0, 0.005, 0.4), scr, 4.6, 40, 38)
	Sfx.play("story_alarm", dp, 0.9)
	if not await c.wait(2.3): return
	Sfx.play("story_alarm", dp, 0.75)
	if not await c.wait(2.3): return
	# his face, lit red, as it sinks in
	var glow := OmniLight3D.new()
	glow.light_color = Color("#ff3b30")
	glow.light_energy = 1.4
	glow.omni_range = 1.6
	glow.position = dp + Vector3(-0.55, 1.12, 0.05)
	W.add_child(glow)
	ST.prop(glow)
	var hp: Vector3 = P.rig.head_att.global_position
	var fwd_h := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var side_h := Vector3(fwd_h.z, 0, -fwd_h.x)
	c.move(hp + fwd_h * 0.95 + side_h * 0.25 + Vector3(0, 0.12, 0), hp + Vector3(0, 0.1, 0), hp + fwd_h * 0.62 + side_h * 0.16 + Vector3(0, 0.1, 0), hp + Vector3(0, 0.1, 0), 3.4, 34, 30)
	if not await c.wait(3.2): return
	# he's up: radio to operations, then out
	P.cine_action = ""
	if not await c.wait(0.5): return
	P.cine_action = "phone"
	Sfx.play("radio", P.global_position + Vector3(0, 1.5, 0), 0.6)
	c.watch(H.wp(-12.2, y1 + 1.45, 10.4), P, Vector3(0, 1.45, 0), 44, Vector3(-0.08, 0, -0.05))
	c.say("Engineer", "A child?! Operations, Unit 07 here — I'm on my way!", 3.2)
	if not await c.wait(3.3): return
	P.cine_action = ""
	P.auto_run = true
	var w1: Vector3 = H.wp(-13.0, y1, 8.7)
	var w2: Vector3 = H.wp(-13.0, y1, 2.2)
	c.watch(H.wp(-16.6, y1 + 1.6, 9.6), P, Vector3(0, 1.2, 0), 54)
	P.auto_move = w1
	if not await c.wait_until(func(): return _near(P, w1, 0.4), 3.0): return
	P.auto_move = w2
	if not await c.wait(1.6): return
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
	if not await c.wait(1.2): return
	ST.seat_player()
	T.lights = true
	if not await c.wait(0.7): return
	T.beacon = true
	Sfx.play("horn", T.global_position, 0.6)
	# the beacon bar lighting up, from above the cab
	c.track(T, Vector3(1.6, 3.2, -2.6), Vector3(0, 1.9, 0.6), 50)
	if not await c.wait(2.4): return
	# racing across the city: the eastbound lane of Al-Manarah Rd, from the junction west of the office
	var lane_z: float = W.R[2] + 3.5
	var stop := Vector3(s.x - s.hx - 6.5, 0, lane_z)
	ST.drive(Vector3(-175, 0, lane_z), Vector3(175, 0, lane_z), Vector3(-98, 0, lane_z), 14.0, stop)
	c.track(T, Vector3(-2.6, 0.7, 7.0), Vector3(0, 1.0, 0), 52, 6.0)
	if not await c.wait(3.4): return
	c.track(T, Vector3(4.6, 1.2, 1.2), Vector3(0, 1.0, 0.8), 46, 6.0)
	if not await c.wait(3.0): return
	# high over the boulevard, the beacon sweeping the shopfronts
	c.track(T, Vector3(7.0, 9.5, -12.0), Vector3(0, 0.0, 9.0), 48, 3.0)
	if not await c.wait(3.0): return
	# low ahead of the truck as it bears down on the camera
	c.track(T, Vector3(-0.8, 0.55, 15.0), Vector3(0, 1.1, 0), 40, 2.0)
	if not await c.wait(2.4): return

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
	# the site at night: work lamps, barriers, a mother at the edge; the truck pulls up behind
	Sfx.play("story_sob", mom.global_position + Vector3(0, 1.5, 0), 0.8)
	c.watch(Vector3(s.x + 7.0, 1.7, s.z + s.hz + 5.5), T, Vector3(0, 1.0, 0), 48)
	if not await c.wait_until(func(): return absf(T.v) < 0.2 and T.global_position.distance_to(stop) < 3.0, 12.0): return
	T.auto = null
	if not await c.wait(0.8): return
	# the mother, alone at the barrier: a slow push in while she sobs
	var mp: Vector3 = mom.global_position
	var mf := Vector3(sin(mom.yaw), 0, cos(mom.yaw))
	var ms := Vector3(mf.z, 0, -mf.x)
	c.move(mp + mf * 1.9 + ms * 0.5 + Vector3(0, 1.45, 0), mp + Vector3(0, 1.35, 0), mp + mf * 1.15 + ms * 0.3 + Vector3(0, 1.5, 0), mp + Vector3(0, 1.45, 0), 3.4, 42, 36)
	Sfx.play("story_sob", mp + Vector3(0, 1.5, 0), 0.9, 0.95)
	if not await c.wait(3.2): return
	# out, running for the rim
	Game.main.exit_truck()
	P.controls = false
	var rim := Vector3(s.x - s.hx - 1.3, 0, s.z)
	P.auto_run = true
	P.auto_move = rim
	c.watch(Vector3(s.x - 2.0, 1.4, s.z + s.hz + 4.5), P, Vector3(0, 1.1, 0), 50)
	if not await c.wait(1.6): return
	# the mother: "My son! That thing took my son!"
	mom.act("plead")
	c.track(mom, Vector3(0.9, 1.55, 1.7), Vector3(0, 1.45, 0), 40, 3.0)
	c.say("Mother", "My son! That thing took my son!", 3.2)
	Sfx.play("story_sob", mom.global_position + Vector3(0, 1.5, 0), 0.9, 1.05)
	if not await c.wait(3.2): return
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
	c.move(Vector3(s.x - s.hx - 2.6, 0.7, s.z - 2.2), Vector3(s.x + 1.8, 0.2, s.z), Vector3(s.x - s.hx - 2.4, 0.6, s.z - 2.6), Vector3(s.x + 1.8, 3.2, s.z), 4.4, 50, 44)
	var t_rise := 0.0
	while t_rise < 4.0:
		if not await c.wait(0.05): return
		t_rise += 0.05
		var k := 1.0 - pow(1.0 - clampf(t_rise / 3.8, 0, 1), 2.4)
		beast.global_position.y = lerpf(s.floor_y - 3.4, s.floor_y - 0.2, k)
		if randf() < 0.35:
			Game.fx.burst("water", Vector3(s.x + 1.8 + randf_range(-1, 1), s.floor_y + 1.2, s.z + randf_range(-1, 1)), 5)
		if t_rise > 1.2 and t_rise < 1.26:
			Sfx.play("pipe_roar", beast.global_position + Vector3(0, 3, 0), 1.0)
			Sfx.play("story_wail", kid.global_position, 0.8)
	# the boy, held up by the collar: his Al Ahli shirt, his legs going
	c.track(kid, Vector3(0.35, 0.3, 1.25), Vector3(0, 0.32, 0), 34, 4.0)
	Sfx.play("story_wail", kid.global_position, 0.75, 1.08)
	if not await c.wait(2.8): return
	# the engineer sees it
	c.track(P.rig.head_att, Vector3(0.12, 0.08, 0.6), Vector3(0, 0.08, 0), 30, 4.0)
	if not await c.wait(1.6): return
	# up onto the far rim
	var brim := Vector3(s.x + s.hx + 1.4, 0.02, s.z)
	var b0 := beast.global_position
	beast.pose.moving = 1.0
	var t_hop := 0.0
	c.watch(Vector3(s.x + 0.5, 1.8, s.z - 6.2), beast, Vector3(0, 2.4, 0), 48)
	while t_hop < 1.4:
		if not await c.wait(0.03): return
		t_hop += 0.03
		var k := clampf(t_hop / 1.4, 0, 1)
		beast.global_position = b0.lerp(brim, k) + Vector3(0, sin(k * PI) * 1.2, 0)
	beast.global_position = brim
	beast.pose.moving = 0.0
	Sfx.play("pipe_step", brim, 0.9, 0.8)
	c.shake(0.3)
	if not await c.wait(1.0): return

	# ---------------------------------------------------------- D. the standoff
	Sfx.music("tension", 0.5, 1.0)
	Sfx.loop("cine", "wind", true, null, 0.35)
	P.cine_action = "standoff"
	mom.act("cry")
	# the axis: low across the pit, the engineer left, the monster right (wide lens, a slow creep in)
	c.move(Vector3(s.x, 0.4, s.z - 7.8), Vector3(s.x, 1.7, s.z), Vector3(s.x, 0.45, s.z - 6.6), Vector3(s.x, 1.7, s.z), 4.8, 58, 54)
	Sfx.play("story_whistle", null, 0.55)
	if not await c.wait(4.6): return
	# his eyes
	c.track(P.rig.head_att, Vector3(0.0, 0.13, 0.42), Vector3(0, 0.13, 0), 22)
	if not await c.wait(2.3): return
	# its eyes: the pressure gauges, needles twitching
	beast.pose.needle = 1.6
	c.track(beast.P.head, Vector3(0.0, 0.25, 1.35), Vector3(0, 0.2, 0.2), 24)
	if not await c.wait(1.1): return
	beast.pose.needle = -0.4
	if not await c.wait(1.0): return
	# his hand, hovering
	c.track(P.rig, Vector3(-0.95, 0.95, 0.75), Vector3(-0.28, 0.85, 0.0), 30)
	if not await c.wait(2.3): return
	# the toddler, dangling between them
	c.track(kid, Vector3(-0.2, 0.55, 1.2), Vector3(0, 0.5, 0), 30)
	Sfx.play("story_giggle", kid.global_position, 0.6)
	if not await c.wait(2.2): return
	# the mother, hands up, not breathing
	mom.act("plead")
	c.track(mom, Vector3(-0.7, 1.5, 1.5), Vector3(0, 1.4, 0), 36)
	if not await c.wait(1.8): return
	# back on the axis, tighter
	c.move(Vector3(s.x, 0.6, s.z - 5.8), Vector3(s.x, 1.8, s.z), Vector3(s.x, 0.62, s.z - 5.2), Vector3(s.x, 1.8, s.z), 2.4, 54, 50)
	if not await c.wait(2.2): return

	# ---------------------------------------------------------- E. the throw
	Sfx.loop("cine", "", false)
	Sfx.music("", 0.0)
	# wind-up: the arm goes back, slowly, from under the monster
	c.watch(brim + Vector3(-1.6, 0.5, -3.4), beast, Vector3(0, 2.6, 0), 44)
	beast.pose.arm_r = -3.5
	beast.pose.spine = 0.25
	beast.pose.rate = 4.0
	Sfx.play("pipe_groan", beast.global_position + Vector3(0, 2, 0), 1.0)
	if not await c.wait(1.0): return
	# the throw
	beast.pose.arm_r = -1.1
	beast.pose.spine = 0.85
	beast.pose.rate = 22.0
	Sfx.play("swoosh", beast.global_position + Vector3(0, 2, 0), 1.0)
	if not await c.wait(0.08): return       # let go mid-swing, so the arm and the flight are one motion
	# he lands head first on the dirt a step in front of the engineer: aim the body so the head arrives there
	var pf := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var land := P.global_position + pf * 0.95
	land.y = W.ground_height(land.x, land.z)
	var start := kid.global_position
	# the pit's ladder stands on the rim; if the flight would brush it, slide the landing spot along
	# the engineer's front (sideways to the flight) until the path clears it comfortably
	var lad: Vector3 = s.ladder_g.global_position
	var fl_dir := Vector3(land.x - start.x, 0, land.z - start.z).normalized()
	var across := fl_dir.cross(Vector3.UP).normalized()
	var lad_off := (lad - land).dot(across)
	if absf(lad_off) < 1.2:
		land -= across * (signf(lad_off) if lad_off != 0.0 else 1.0) * (1.2 - absf(lad_off))
		land.y = W.ground_height(land.x, land.z)
	var tf := 0.85
	var aim := land + Vector3(0, 0.62, 0)
	var vel := (aim - start) / tf + Vector3(0, 0.5 * 9.8 * tf, 0)
	var v_end := vel - Vector3(0, 9.8 * tf, 0)
	aim = land - v_end.normalized() * 0.5
	vel = (aim - start) / tf + Vector3(0, 0.5 * 9.8 * tf, 0)
	kid.head_first = true
	kid.throw(vel, Vector3(0, 2.2, 0))
	kid.act("flail")
	P.cine_action = "catch"
	c.slowmo(0.75, 10.0)
	Sfx.play("story_slowmo", null, 0.9)
	Sfx.play("story_wail", kid.global_position, 0.9, 0.55)
	# one shot, from the hand to the dirt: the camera rides alongside him, side on to the flight (the open
	# side of the pit, so neither the monster nor the engineer comes between), keeping him in the middle
	# of the frame; it drops and closes in as he comes down so the head-first landing fills the frame
	var dir := land - start
	dir.y = 0.0
	var span := maxf(0.5, dir.length())
	dir /= span
	var side := dir.cross(Vector3.UP).normalized()
	if (s.ladder_g.global_position - land).dot(side) > 0.0:
		side = -side           # away from the pit's ladder, which would otherwise pass in front of him at the end
	var aim_kid := func() -> Vector3: return (kid.global_position + kid.rig.head_att.global_position) * 0.5
	var off_kid := func() -> Vector3:
		var k := clampf((kid.global_position - start).dot(dir) / span, 0.0, 1.0)
		return side * lerpf(2.7, 1.6, k) - dir * lerpf(0.5, 0.25, k) + Vector3(0, lerpf(0.6, 0.18, k), 0)
	c.follow(aim_kid, off_kid, 48, 14.0, 0.3)
	var t_fly := 0.0
	var low := false
	while true:
		await c.get_tree().process_frame
		if c.skipped: return
		t_fly += c.get_process_delta_time()
		var head: Vector3 = kid.rig.head_att.global_position
		if not low and (t_fly > tf * 0.75 or head.y < land.y + 0.8):
			# the last stretch: a little slower, so the head-first landing reads
			low = true
			c.slowmo(0.35, 8.0)
		if head.y <= land.y + 0.06 or t_fly > tf * 1.6:
			break
	# the impact frame: the head touches the ground, and the shirt is Al Nassr's
	var hy: float = kid.rig.head_att.global_position.y
	var was: String = kid.variant
	kid.set_kit("toddler_nassr")
	kid.impact = {"frame": Engine.get_process_frames(), "head_y": hy, "ground": land.y, "before": was}
	kid.frozen = true
	kid.squash = 1.0
	c.flash(0.5)           # a punch, but light enough to see the head-first landing through it
	c.shake(0.6)
	Sfx.play("story_boing", land, 1.0)
	Sfx.play("imp_body", land, 0.5)
	if not await c.wait(0.16): return
	# boing: straight back up, flipping upright, into the engineer's arms
	var catch_at := P.global_position + pf * 0.42 + Vector3(0, 0.62, 0)
	kid.head_first = false
	c.slowmo(0.35, 8.0)
	var tb := 0.42
	var vb := (catch_at - kid.global_position) / tb + Vector3(0, 0.5 * 9.8 * tb, 0)
	kid.throw(vb, Vector3(-PI / tb, 0, 0))
	# (the same shot stays on him through the bounce, up into the engineer's arms)
	if not await c.wait_until(func(): return kid.vel.y < 0.0 and kid.global_position.y <= catch_at.y + 0.05, 1.0): return
	kid.carry(P.rig, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.66, 0.4)))
	kid.act("cling")
	Sfx.play("imp_body", catch_at, 0.6, 1.3)
	c.slowmo(1.0, 3.0)
	c.cut(catch_at + Vector3(1.0, 0.35, -1.3), catch_at + Vector3(-0.1, 0.05, 0), 38)
	if not await c.wait(1.6): return
	# he turns him round and holds him up in front of him: the new shirt, crest and sponsor, with
	# the engineer's puzzled face just behind (a slow push-in from the front)
	kid.carry(P.rig, Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0.45)))
	kid.act("flail")
	c.move(P.rig.global_transform * Vector3(0.3, 1.2, 2.3), P.rig.global_transform * Vector3(0, 1.15, 0.4),
		P.rig.global_transform * Vector3(0.18, 1.2, 1.55), P.rig.global_transform * Vector3(0, 1.2, 0.4), 3.0, 38, 34)
	Sfx.play("story_giggle", kid.global_position, 0.7)
	if not await c.wait(3.0): return
	# a three-quarter angle: the boy, delighted, the engineer looking down at the shirt
	c.track(P.rig, Vector3(1.25, 1.0, 1.35), Vector3(0, 1.15, 0.4), 36)
	Sfx.play("story_giggle", kid.global_position, 0.75, 1.1)
	if not await c.wait(2.2): return

	# ---------------------------------------------------------- F. the fight
	# up on his shoulders
	kid.carry(P.rig.head_att, Transform3D(Basis.IDENTITY, Vector3(0, -0.24, -0.02)))
	kid.act("ride")
	P.cine_action = ""
	c.track(P.rig, Vector3(-1.6, 1.4, 2.0), Vector3(0, 1.5, 0), 44)
	if not await c.wait(1.8): return
	# the rifle comes off his back: a low hero angle
	P.set_tool("ak47")
	c.track(P.rig, Vector3(0.9, 0.55, 1.7), Vector3(0, 1.4, 0), 40)
	if not await c.wait(2.0): return
	# it roars back
	beast.pose.arm_r = -0.2
	beast.pose.arm_l = -0.2
	beast.pose.spine = 0.6
	beast.pose.rate = 9.0
	beast.pose.jaw = 0.6
	Sfx.play("pipe_roar", beast.global_position + Vector3(0, 2.5, 0), 1.0)
	Sfx.music("drone", 0.35, 1.2)
	c.track(beast.P.head, Vector3(-0.4, 0.2, 2.2), Vector3(0, 0.1, 0), 34)
	if not await c.wait(1.8): return
	# over his shoulder, the sights coming up
	c.move(P.global_position + Vector3(-2.4, 1.8, -2.2), beast.global_position + Vector3(0, 1.8, 0), P.global_position + Vector3(-2.0, 1.6, -1.6), beast.global_position + Vector3(0, 1.9, 0), 2.4, 46)
	if not await c.wait(1.0): return
	var WP = Game.weapon
	beast.hp = 75.0
	WP.cine_targets = [beast]
	var aim_at: Vector3 = beast.P.chest.global_position + Vector3(0, 0.2, 0)
	WP.cine_aim = aim_at
	if not await c.wait(0.8): return
	# a burst, a breath, another, and the head
	for burst in 3:
		if beast.dead:
			break
		WP.cine_aim = (beast.P.head.global_position if burst == 2 else beast.P.chest.global_position + Vector3(0, 0.25, 0))
		WP.cine_trigger = true
		if burst == 1:
			c.cut(beast.global_position + Vector3(-3.2, 1.6, -2.6), beast.global_position + Vector3(0, 2.0, 0), 44)
		if not await c.wait(0.5): return
		WP.cine_trigger = false
		if not await c.wait(0.6): return
	WP.cine_trigger = false
	if not beast.dead:
		beast.damage(999.0, Vector3(1, 0, 0), true)
	# it topples back into the flooded pit
	Sfx.play("splash", Vector3(s.x + 1.5, 0, s.z), 1.0)
	c.watch(Vector3(s.x - 1.5, 2.2, s.z - 6.4), beast, Vector3(0, 1.0, 0), 48)
	var b1 := beast.global_position
	var t_fall := 0.0
	while t_fall < 2.8:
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
	Sfx.play("boss_win", null, 0.5)
	Sfx.music("", 0.0)
	# the water settles; the boy cheers on his shoulders
	c.move(Vector3(s.x - 0.5, 1.2, s.z - 3.0), Vector3(s.x + 1.6, s.floor_y + 1.0, s.z), Vector3(s.x - 0.8, 1.6, s.z - 3.4), Vector3(s.x + 1.6, s.floor_y + 1.1, s.z), 2.0, 46)
	if not await c.wait(1.8): return
	P.set_tool("")

	# ---------------------------------------------------------- G. the van, and the sprint
	# a horn, far off down the road: headlights coming
	var van_z: float = W.R[2] - 3.5
	var van_stop := Vector3(s.x - 24.0, 0.02, van_z)
	var van := DeliveryVan.make(W, Vector3(s.x + 110.0, 0.02, van_z), -PI / 2)
	ST.prop(van)
	# the street light over the spot where it pulls up (the kerb lamps here are dim): its livery reads
	var lamp := SpotLight3D.new()
	lamp.light_color = Color("#fff1d6")
	lamp.light_energy = 4.0
	lamp.spot_range = 16.0
	lamp.spot_angle = 38.0
	lamp.shadow_enabled = true
	W.add_child(lamp)
	ST.prop(lamp)
	lamp.global_position = Vector3(van_stop.x + 0.5, 6.5, van_z + 6.5)
	lamp.look_at(Vector3(van_stop.x + 0.5, 1.2, van_z), Vector3.UP)
	W.traffic.clear_along(Vector3(s.x + 115.0, 0, van_z), Vector3(s.x - 160.0, 0, van_z))
	van.v = 20.0
	van.drive([Vector3(-170, 0.02, van_z)], 20.0)
	van.stop_at = van_stop
	Sfx.play("horn", van.global_position, 1.0, 1.15)
	P.yaw = PI / 2
	P.rig.rotation.y = P.yaw
	c.track(P.rig, Vector3(-0.7, 1.75, -1.3), Vector3(0, 1.55, 3.0), 46)
	if not await c.wait(1.4): return
	# down the road: the van's lamps growing, the roof sign lit
	c.watch(Vector3(s.x - 6.0, 1.3, van_z + 1.6), van, Vector3(0, 1.4, 0), 16)
	Sfx.loop("cine", "engine", true, van.global_position, 0.9)
	var follow_engine := func() -> void:
		var lp = Sfx.loops.get("cine")
		if lp != null and is_instance_valid(lp) and lp is AudioStreamPlayer3D:
			lp.global_position = van.global_position
	var t_van := 0.0
	while van.global_position.x > s.x + 22.0 and t_van < 5.0:
		if not await c.wait(0.03): return
		t_van += 0.03
		follow_engine.call()
	# screaming past behind the engineer, low on the tarmac, and braking hard
	c.watch(Vector3(s.x - 4.0, 0.5, van_z + 2.4), van, Vector3(0, 1.1, 0), 50)
	var screeched := false
	t_van = 0.0
	while van.v > 0.05 and t_van < 7.0:
		if not await c.wait(0.03): return
		t_van += 0.03
		follow_engine.call()
		if not screeched and van.global_position.x < van_stop.x + 14.0:
			screeched = true
			Sfx.play("tire_screech", van.global_position, 0.9)
	Sfx.loop("cine", "engine", true, van.global_position, 0.45)
	follow_engine.call()
	# the livery, up close: a slow dolly down its side, badge to name
	var vp := van.global_position
	c.move(vp + Vector3(-2.6, 1.25, 3.3), vp + Vector3(-1.4, 1.3, 0.9), vp + Vector3(0.9, 1.35, 3.0), vp + Vector3(1.0, 1.25, 0.9), 3.8, 44, 40)
	if not await c.wait(3.6): return
	# the roof sign, glowing
	c.cut(vp + Vector3(-1.2, 2.6, 2.6), vp + Vector3(0.7, 2.25, 0.0), 36)
	if not await c.wait(1.6): return
	# the boy back to his mother (the van idling down the road behind them)
	var to_mom := mom.global_position + Vector3(0.3, 0, -0.8)
	P.yaw = 0.0
	P.auto_move = to_mom
	c.watch(Vector3(s.x - s.hx - 6.5, 1.6, s.z - 3.0), P, Vector3(0, 1.3, 0), 46)
	if not await c.wait_until(func(): return _near(P, to_mom, 0.4), 5.0): return
	P.auto_move = null
	P.yaw = 0.0
	P.rig.rotation.y = 0.0
	mom.yaw = PI
	mom.act("catch")
	P.cine_action = "hands"
	kid.carry(P.rig, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.66, 0.4)))
	kid.act("cling")
	c.move(to_mom + Vector3(2.4, 1.5, 1.4), to_mom + Vector3(0, 1.2, 0.5), to_mom + Vector3(1.8, 1.4, 1.0), to_mom + Vector3(0, 1.15, 0.5), 3.4, 42)
	c.say("Engineer", "He's safe. Stay here.", 2.6)
	if not await c.wait(1.2): return
	kid.carry(mom.rig, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.68, 0.38)))
	kid.act("cling")
	P.cine_action = ""
	Sfx.play("story_giggle", kid.global_position, 0.6)
	if not await c.wait(2.0): return
	# ...and the smell of the grill reaches him
	P.yaw = -PI / 2
	P.rig.rotation.y = P.yaw
	c.track(P.rig.head_att, Vector3(0.45, 0.06, 0.5), Vector3(0, 0.08, 0), 32, 4.0)
	c.say("Engineer", "…Shawaya?", 1.8)
	if not await c.wait(1.9): return
	# his eyes find it: the van, the badge, pulling away
	c.watch(van_stop + Vector3(9.0, 1.35, 1.6), van, Vector3(0, 1.3, 0), 30)
	van.stop_at = null
	van.speed = 13.0
	Sfx.play("horn", van.global_position, 0.8, 1.2)
	Sfx.loop("cine", "engine", true, van.global_position, 0.9)
	if not await c.wait(1.8): return
	# and after the van, flat out
	var chase := Vector3(s.x - 40.0, 0, W.R[2] - 1.0)
	W.traffic.clear_along(P.global_position, chase)
	P.auto_run = true
	P.auto_move = chase
	c.say("Engineer", "Hey! Shawayat Al Khaleej! Wait!", 3.0)
	c.move(P.global_position + Vector3(4.0, 1.4, 1.5), P.global_position + Vector3(-6, 1.2, -2.5), P.global_position + Vector3(-4.0, 1.8, 2.0), P.global_position + Vector3(-20, 1.0, -4.5), 4.2, 50)
	var t_run := 0.0
	while t_run < 3.4:
		if not await c.wait(0.05): return
		t_run += 0.05
		follow_engine.call()
	Sfx.loop("cine", "", false)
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

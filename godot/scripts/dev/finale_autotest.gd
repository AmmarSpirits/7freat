extends RefCounted
## Story Mode, Mission 3 and the ending, played through the real game (driven from autotest.gd):
##   1. the Story tab's Mission 3 card → the opening cinematic (the chaos, the phone report) → gameplay
##   2. the real boss fight, won with the rifle (combat_autotest.fight_boss) → the finale starts by itself
##      at 0 HP, once; the boss takes no more damage
##   3. the finale, measured: the bus (model, children), the jump, the catch (a force: the fall slowed, not
##      frozen), the hands under the bumper, the silhouette, four wheels down, the reveal, the last shot
##   4. the ending screen → main menu → continue → the ending watched again from the Story tab
##   5. the same finale after a different defeat: a car launched off the bump deals the final blow, and a
##      death far off the yard's centre at an odd angle (route planning)

var at
var main
var P: Player
var CB
var shots_taken := {}

func _init(a, cb) -> void:
	at = a
	main = a.main
	P = a.P
	CB = cb

func shot(name: String) -> void:
	if shots_taken.has(name):
		return
	shots_taken[name] = true
	await at.shot(name)

var _wreck_frames := 0
var _people_frames := 0

func run_all() -> void:
	at.log_("--- story mission 3 and the ending")
	var ST = main.story
	var M = main.missions
	if M.active:
		M.abandon()
	ST.finale_played = false
	# 1. the card, the opening cinematic
	main.hud.tab = "story"
	main.hud.open("dispatch")
	await at.frames(4)
	var go = main.hud.find_child("StoryStart_m3", true, false)
	at.check("Story: Mission 3 (The Final Report) is on the Story tab and can be started", go != null and ST.playable("m3"))
	await shot("m3_story_tab")
	if go == null:
		return
	Game.S.story.seen.erase("final_report")
	go.pressed.emit()
	await opening()
	# 2. gameplay: the work order, the drive, the fight
	var m = M.active
	at.check("Story: after the call, the speed-bump work order is active, flagged as the story finale, the engineer at the wheel",
		m != null and m.r.type == "speedbump" and m.r.get("story", "") == "m3" and m.bump != null and m.bump.story_final and P.in_vehicle and P.controls,
		"%s" % (str(m.r.type) + " " + str(m.r.get("story", "")) if m else "none"))
	if m == null or "--openingonly" in OS.get_cmdline_user_args():
		return
	# a knockout (or an abandon) returns the order to the reports list; taken again from there, its boss
	# must still end the story
	M.abandon()
	var back = null
	for pr in M.pending:
		if pr.get("story", "") == "m3":
			back = pr
	if back != null:
		M.accept(back)
	m = M.active
	at.check("Story: Mission 3's order, returned by a knockout and taken again from the reports list, still ends the story",
		back != null and m != null and m.bump != null and m.bump.story_final and m.bump.on_slain.is_valid(), "returned %s" % str(back != null))
	if m == null:
		return
	var B: SpeedBumpBoss = m.bump
	var T: Truck = main.truck
	# drive the last stretch quickly: parked outside the gate, out, in on foot like a player
	main.world.traffic.clear_around(Vector3(-101.5, 0, 150), 12.0)
	T.place(Vector3(-101.5, 0, 152), PI)
	await at.frames(3)
	main.exit_truck()
	await at.wait(0.8)
	var watcher := {"hp_at_death": -1.0, "state_at_death": "", "frame": -1, "fires": 0}
	B.on_slain = func(bb):
		watcher.fires += 1
		ST._on_slain(bb)
	var won: bool = await CB.fight_boss(m, true)
	watcher.hp_at_death = B.hp
	watcher.state_at_death = B.state
	at.check("Story: Mission 3 is won in the real fight (all three phases, rifle, car hits)", won and B.defeated, "state %s hp %.0f car hits %d" % [B.state, B.hp, B.stats.car_hits])
	await death_and_finale(B, watcher, true)
	# 4. the ending screen, the menu, the replay
	await ending_screen(true)
	# 5. other defeats
	await other_defeat("car")
	await other_defeat("corner")

## --busfaces: studio views by day: the bus (outside, inside, children), the engineer's lifeless face
func studio() -> void:
	var W = main.world
	main.hud.hud_layer.visible = false
	Game.S.clock = 10 * 60
	var base := Vector3(-140.0, 0.0, 140.0)
	P.place_at(base + Vector3(20, 0.2, 18), 0.0)
	var bus := SchoolBus.make(W)
	var pts := [base + Vector3(0, 0, -20), base + Vector3(0, 0, 20)]
	bus.set_path(pts, 20.0)
	var kids := []
	for i in 12:
		var k := StoryActor.make(W, "toddler_ahli" if i % 3 != 1 else "toddler_nassr", base, 0.0, true, 0.62)
		k.dress("res://assets/characters/kits/school_white.png" if i % 2 == 0 else "res://assets/characters/kits/school_blue.png", {"collar_line": "#16305a", "cuff_line": "#16305a"})
		bus.seat(k, 1 + i / 2, 1.0 if i % 2 == 0 else -1.0)
		k.act("sit_happy")
		kids.append(k)
	var drv := StoryActor.make(W, "citizen_elder", base, 0.0)
	bus.seat_driver(drv)
	drv.act("drive")
	await at.wait(1.0)
	var c: Vector3 = bus.global_position + Vector3(0, 1.4, -1.5)
	for v in [["bus01_front34", Vector3(5.5, 2.2, 9.5), Vector3(0, 1.3, 2.0)], ["bus02_side", Vector3(12.0, 2.0, -1.5), Vector3(0, 1.5, -1.5)],
			["bus03_rear34", Vector3(-5.0, 2.4, -14.0), Vector3(0, 1.5, -6.0)], ["bus04_front", Vector3(0.0, 1.6, 9.0), Vector3(0, 1.4, 3.0)],
			["bus05_wheel", Vector3(2.6, 0.7, 5.0), Vector3(1.0, 0.6, 3.3)], ["bus06_door_side", Vector3(-7.0, 1.8, 2.5), Vector3(0, 1.5, 0.0)],
			["bus07_interior", Vector3(0.0, 2.25, 2.0), Vector3(0, 1.7, -4.0)], ["bus08_window_kids", Vector3(3.0, 2.1, -2.0), Vector3(0.8, 1.9, -2.6)],
			["bus09_top", Vector3(6.0, 9.0, -1.0), Vector3(0, 1.0, -1.5)]]:
		main.cam.free_cam = [bus.global_position + v[1], bus.global_position + v[2]]
		await at.wait(0.4)
		await shot(v[0])
	# the engineer: hero pose, then cartoon-dead, close
	var e := StoryActor.make(W, "engineer", base + Vector3(8, 0, 8), 0.0)
	e.act("hero")
	await at.wait(0.6)
	var key := OmniLight3D.new()
	key.light_energy = 1.2
	key.omni_range = 4.0
	W.add_child(key)
	key.global_position = e.global_position + Vector3(0.6, 1.9, 1.2)
	var eyes: Array = StoryActor.eye_centres(e.rig)
	at.log_("  eyes " + str(eyes) + " head rest " + str(e.rig.world_pos["head"]))
	var face: Vector3 = e.rig.head_att.global_transform * ((eyes[0].c + eyes[1].c) * 0.5 - e.rig.world_pos["head"]) if eyes.size() == 2 else e.rig.head_att.global_position
	main.cam.free_cam = [face + Vector3(0, 0.02, 0.75), face]
	await at.wait(0.3)
	await shot("face01_alive")
	e.act("dead_stiff")
	e.go_lifeless(1.0)
	await at.wait(0.3)
	await shot("face02_dead")
	main.cam.free_cam = [face + Vector3(0.45, 0.05, 0.6), face]
	await at.wait(0.3)
	await shot("face03_dead_34")
	main.cam.free_cam = [face + Vector3(0, -0.2, 2.6), face + Vector3(0, -0.6, 0)]
	await at.wait(0.3)
	await shot("face04_dead_body")
	main.cam.free_cam = null
	for n in kids + [bus, e, key]:
		n.queue_free()

## --signs: a junction's street plates and a ring-road gantry, close, by day
func signs() -> void:
	var W = main.world
	main.hud.hud_layer.visible = false
	Game.S.clock = 10 * 60
	var x: float = W.R[2] + W.RW / 2 + 1.3
	var z: float = W.R[2] + W.RW / 2 + 1.3
	main.cam.free_cam = [Vector3(x + 2.6, 2.9, z + 2.6), Vector3(x, 2.9, z)]
	await at.wait(0.6)
	await shot("sign_plates")
	main.cam.free_cam = [Vector3(-W.HALF + 35 + 14, 4.0, W.R[0] + 10), Vector3(-W.HALF + 35, 6.0, W.R[0])]
	await at.wait(0.6)
	await shot("sign_gantry")
	main.cam.free_cam = null

## --finaleonly: the ending over a stand-in dead bump (fast iteration on the finale itself)
func finale_only() -> void:
	var ST = main.story
	if main.missions.active:
		main.missions.abandon()
	Game.S.clock = 1 * 60 + 58.0
	ST.replay("finale")
	var k := 0
	while (Game.cinematic == null or Game.cinematic.name != "Cinematic_finale") and k < 120:
		await at.frames(1)
		k += 1
	if Game.cinematic == null:
		at.check("Story: the finale replay starts", false)
		return
	await watch_finale(Game.cinematic, true)
	await ending_screen(false, false)

# ---------------------------------------------------------------- 1
func opening() -> void:
	var ST = main.story
	var k := 0
	while Game.cinematic == null and k < 120:
		await at.frames(1)
		k += 1
	var c: Cinematic = Game.cinematic
	at.check("Story: Mission 3's opening cinematic starts", c != null and c.name == "Cinematic_final_report")
	if c == null:
		return
	if "--skipopening" in OS.get_cmdline_user_args():
		# like a player pressing Enter during the phone scene
		await at.wait(float(OS.get_environment("SKIP_AT")) if OS.get_environment("SKIP_AT") != "" else 22.0)
		c.skip()
		while Game.cinematic != null:
			await at.frames(1)
		at.log_("  opening skipped; boss flagged: %s" % str(main.missions.active != null and main.missions.active.get("bump") != null and main.missions.active.bump.story_final))
		return
	var seen := {"launched": 0, "wrecks": 0, "report": false, "report_dist": 99.0, "people": 0, "phone_close": false, "loc": false}
	var t0 := Time.get_ticks_msec()
	var report_ar: String = Story.AR["Emergency report: Matab Al-Harah is causing chaos and destroying vehicles in the city. We need you to intervene immediately."]
	while Game.cinematic == c and Time.get_ticks_msec() - t0 < 240000:
		await at.frames(1)
		var ch: Node = null
		for n in main.world.get_children():
			if n.has_method("state") and "cars" in n and "lunge" in n:
				ch = n
		if ch != null:
			var wr := 0
			for cc in ch.cars:
				if cc.stage == "wreck":
					wr += 1
			seen.wrecks = maxi(seen.wrecks, wr)
			for cc in ch.cars:
				if cc.stage == "air":
					seen.launched = maxi(seen.launched, 1)
			if ch.bump and is_instance_valid(ch.bump) and ch.bump.body.visible and ch.bump.sink < 0.05 and not shots_taken.has("m3_chaos_bump"):
				await shot("m3_chaos_bump")
			for cc in ch.cars:
				if cc.stage == "air" and not shots_taken.has("m3_chaos_launch"):
					await shot("m3_chaos_launch")
			if wr >= 2 and not shots_taken.has("m3_chaos_wrecks"):
				_wreck_frames += 1
				if _wreck_frames == 30:
					await shot("m3_chaos_wrecks")
		# the citizens on the pavements
		var ppl := 0
		for n in main.world.get_children():
			if n is StoryActor and n.visible and not n.child:
				ppl += 1
		if ppl >= 4:
			seen.people = maxi(seen.people, ppl)
			_people_frames += 1
			if _people_frames == 60:
				await shot("m3_chaos_people")
		# the phone: the report on screen, readable (close to the camera, inside the frame)
		var cam: Camera3D = main.cam.cam
		for l in _labels(main.world):
			if l.text == report_ar or l.text == I18n.t("Emergency report: Matab Al-Harah is causing chaos and destroying vehicles in the city. We need you to intervene immediately."):
				if l.is_visible_in_tree() and not cam.is_position_behind(l.global_position):
					var sp := cam.unproject_position(l.global_position)
					var vs := cam.get_viewport().get_visible_rect().size
					var dd := cam.global_position.distance_to(l.global_position)
					if sp.x > 0 and sp.x < vs.x and sp.y > 0 and sp.y < vs.y:
						seen.report = true
						seen.report_dist = minf(seen.report_dist, dd)
						if dd < 0.4:
							seen.phone_close = true
							await shot("m3_phone_report")
			elif l.text == I18n.t("Location set: Old Al-Waha Works yard") and l.is_visible_in_tree():
				seen.loc = true
				await shot("m3_phone_location")
		if P.cine_action == "drive_shock":
			await shot("m3_engineer_reaction")
	at.log_("  opening: " + str(seen))
	at.check("Story: the opening shows the bump wrecking the street (cars launched and wrecked, people reacting at a distance)", seen.launched >= 1 and seen.wrecks >= 2 and seen.people >= 4, str(seen))
	at.check("Story: the phone close-up shows the Arabic report «بلاغ طارئ: مطب الحارة …», then the location set", seen.report and seen.phone_close and seen.loc and I18n.t("Emergency report: Matab Al-Harah is causing chaos and destroying vehicles in the city. We need you to intervene immediately.") == "بلاغ طارئ: مطب الحارة يتسبب في فوضى ويدمر المركبات في المدينة. نحتاج تدخلك فوراً.", "closest %.2f m" % seen.report_dist)

func _labels(n: Node) -> Array:
	var out := []
	for ch in n.get_children():
		if ch is Label3D:
			out.append(ch)
		out.append_array(_labels(ch))
	return out

# ---------------------------------------------------------------- 2–3
func death_and_finale(B: SpeedBumpBoss, watcher: Dictionary, full: bool) -> void:
	var ST = main.story
	at.check("Story: the boss's HP is exactly 0 when it dies, and it lies there (slain, not shattered)", B.hp == 0.0 and B.state == "slain" and B.pieces.is_empty(), "hp %.3f state %s" % [B.hp, B.state])
	# combat is over: no more damage, no attack running
	var dealt: float = B.damage(500.0)
	at.check("Story: the dead boss takes no more damage and stops attacking", dealt == 0.0 and B.hp == 0.0 and B._atk == "", "dealt %.0f" % dealt)
	var k := 0
	while (Game.cinematic == null or Game.cinematic.name != "Cinematic_finale") and k < 60 * 6:
		await at.frames(1)
		k += 1
	var c: Cinematic = Game.cinematic
	at.check("Story: Cinematic Three starts by itself once the boss is dead", c != null and c.name == "Cinematic_finale", "after %.1f s" % (k / 60.0))
	if c == null:
		return
	# a second trigger (the callback again, the boss's own guard) does not start it twice
	ST._on_slain(B)
	B.slain_fired = false
	await at.frames(2)
	var cines := 0
	for n in ST.get_children():
		if n is Cinematic and not n.is_queued_for_deletion() and n.running:
			cines += 1
	at.check("Story: the finale cannot start twice", ST.finale_count == 1 and cines == 1 and watcher.fires <= 2, "count %d running %d" % [ST.finale_count, cines])
	await watch_finale(c, full)

func watch_finale(c: Cinematic, full: bool) -> void:
	var ST = main.story
	var cam: Camera3D = main.cam.cam
	var r := {"frames": 0, "peak": 0.0, "air_frames": 0, "sil": [], "catch_face": "", "cheer": false}
	var bus: SchoolBus = null
	var nose_y: Array = []
	while Game.cinematic == c:
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_pre_draw
		else:
			await at.get_tree().process_frame
		r.frames += 1
		if bus == null:
			for n in main.world.get_children():
				if n is SchoolBus:
					bus = n
			if bus != null:
				at.check("Story: the school bus is a full model (body, glass, interior seats, wheels, lights, signs) carrying twelve children and a driver",
					_bus_quality(bus) == "", _bus_quality(bus))
			continue
		var st: Dictionary = bus.st
		r.peak = maxf(r.peak, bus.world_nose().y)
		if int(st.on) == 0:
			r.air_frames += 1
		var F = _fin()
		var stage: String = F.stage if F else ""
		# measured while the bus and the engineer still exist (a replay clears them as it ends)
		if F and not r.has("bus_checked") and stage in ["stand", "topple", "down"]:
			r.bus_checked = true
			r.caught = _caught_not_frozen(F.nose_track)
			r.four = _four_wheels(bus)
			var kids_ok := true
			for k in F.kids:
				kids_ok = kids_ok and is_instance_valid(k) and k.get_parent() == bus.body and k.posed
			r.kids_ok = kids_ok and F.kids.size() == 12
		if F and stage == "down":
			r.dead = _dead_parts()
		var sname := ""
		if bus.running and bus.st.x - SchoolBus.ZC < float(F.route.gate_s) + 4.0 and bus.st.x - SchoolBus.ZC > float(F.route.gate_s) - 6.0:
			sname = "fin_02_bus_gate"
		if F and F.time_hit < INF and int(st.on) > 0 and not bool(st.sup_on) and bus.st.t - F.time_hit < 0.4 and bus.st.t - F.time_hit > 0.12:
			sname = "fin_04_low_hit"
		if int(st.on) == 0 and float(st.air_t) > 0.2 and float(st.air_t) < 0.4:
			sname = "fin_05_airborne_side"
		if c.shot.get("k", "") == "track" and c.shot.n == bus.body and int(st.on) == 0:
			sname = "fin_06_interior"
		if stage == "leap" and F._t > F.leap_t * 0.5:
			sname = "fin_07_leap"
		if stage == "landed":
			sname = "fin_08_landed"
		if F and F.sil:
			# the face is hidden: the camera is behind him, and he is dark against the headlights
			var head: Node3D = F.eng.rig.head_att
			var fwd: Vector3 = F.eng.global_basis.z.normalized()
			var to_cam: Vector3 = (cam.global_position - head.global_position).normalized()
			r.sil.append(fwd.dot(to_cam))
			if stage == "hold" and F._sil_k > 0.95:
				sname = "fin_09_catch_silhouette"
		if bool(st.sup_on) and float(st.sup_t) > 1.0 and float(st.sup_t) < 1.1:
			sname = "fin_10_holding"
		if bool(st.sup_done) and stage == "hold":
			sname = "fin_11_set_down"
		if stage == "hold" and not F.kids.is_empty() and F.kids[0].action == "sit_cheer":
			r.cheer = true
			sname = "fin_12_cheer"
		if stage == "stand" and F.eng.action == "hero" and float(c.shot.get("t", 0.0)) > 1.0:
			sname = "fin_13_hero"
		if ST.finale_stats.has("reveal_frame") and not ST.finale_stats.has("trombone_shot"):
			ST.finale_stats.trombone_shot = true
			sname = "fin_14_reveal_face"
		if stage == "down" and ST.finale_stats.has("final_frame"):
			sname = "fin_15_final_face"
		if stage == "wait" and bus.running and r.frames > 30 and not shots_taken.has("fin_01_dead_bump"):
			sname = "fin_01_dead_bump"
		if sname != "" and full:
			await shot(sname)
	var S: Dictionary = ST.finale_stats
	at.log_("  finale: " + str(S).left(1800))
	at.log_("  finale timeline: %s, leap %s, route %s" % [str(S.get("timeline", {})), str(S.get("leap_plan", {})), str(S.get("route", {}))])
	at.log_("  finale stalls: plan %d ms, speed tuning %d ms" % [int(S.get("ms_plan", -1)), int(S.get("ms_tune", -1))])
	at.log_("  finale frames %d, nose peak %.2f m, airborne frames %d" % [r.frames, r.peak, r.air_frames])
	at.check("Story: the finale plays to the end", S.get("completed", false) or c.skipped, "")
	var tune: Dictionary = S.get("tune", {})
	at.check("Story: the bus's speed was found by running its simulation ahead against this bump", tune.get("ok", false), "v %.2f peak %.2f catch %.1f m past the crest; tried %s" % [tune.get("v", 0.0), tune.get("peak", 0.0), tune.get("catch_x", 0.0), str(tune.get("tried", [])).left(500)])
	at.check("Story: the bus hits the dead bump and goes airborne, nose well up in the air", r.peak > 3.0 and r.air_frames > 20, "nose peak %.2f m, %d frames airborne" % [r.peak, r.air_frames])
	var sil: Array = r.sil
	var behind := 0
	for v in sil:
		if v < -0.2:
			behind += 1
	at.check("Story: in the main catch shot his face is hidden (camera behind him, silhouette against the headlights)", sil.size() > 3 and behind == sil.size(), "%d of %d frames from behind" % [behind, sil.size()])
	at.check("Story: the catch is a force on the bus: the fall is slowed over time (not frozen), the bus keeps moving", r.get("caught", "not measured") == "", str(r.get("caught", "not measured")))
	at.check("Story: his hands stay under the front bumper while he holds it", float(S.get("hand_err", 9.0)) < 0.12, "worst %.3f m %s" % [float(S.get("hand_err", 9.0)), str(S.get("hand_worst", ""))])
	at.check("Story: the bus ends on all four wheels, level, clear of the bump", r.get("four", "not measured") == "", str(r.get("four", "not measured")))
	at.check("Story: the twelve children ride it out in their seats and cheer", r.get("kids_ok", false) and r.cheer)
	at.check("Story: the reveal: a push-in to his face, cartoon-dead (X eyes, tongue, pallor), then a sting, a stiff fall, and his face is the last shot",
		S.get("lifeless", false) and float(S.get("face_dist", 9.0)) < 0.8 and float(S.get("final_face_dist", 9.0)) < 0.9 and r.get("dead", false), "face %.2f m, final %.2f m" % [float(S.get("face_dist", 9.0)), float(S.get("final_face_dist", 9.0))])

func _fin() -> Node:
	for n in main.world.get_children():
		if n.has_method("hands") and "nose_track" in n:
			return n
	return null

func _dead_parts() -> bool:
	var e: StoryActor = main.story.finale_engineer
	if e == null or not is_instance_valid(e):
		return false
	var n := 0
	for p in e.lifeless_parts:
		n += 1 if p.visible else 0
	return n >= 3 and float(e.rig.body_mat.get_shader_parameter("lifeless")) > 0.5

func _bus_quality(bus: SchoolBus) -> String:
	var why := []
	var tris := 0
	for mi in bus.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.get_parent() is Skeleton3D:
			continue
		tris += mi.mesh.get_faces().size() / 3
	if tris < 8000:
		why.append("only %d triangles" % tris)
	if bus.wheels.size() != 4:
		why.append("%d wheels" % bus.wheels.size())
	var lights := bus.find_children("*", "Light3D", true, false).size()
	if lights < 4:
		why.append("%d lights" % lights)
	var labels := []
	for l in bus.find_children("*", "Label3D", true, false):
		labels.append(l.text)
	for t in ["حافلة مدرسية", "SCHOOL BUS", "مدارس الرمال"]:
		if not t in labels:
			why.append("no '%s' sign" % t)
	if not bus.mats.glass.transparency:
		why.append("opaque glass")
	var kids := 0
	var adults := 0
	for a in bus.passengers:
		if a.child:
			kids += 1
		else:
			adults += 1
	if kids != 12 or adults != 1:
		why.append("%d children, %d adults" % [kids, adults])
	return ", ".join(why) if not why.is_empty() else ""

## the nose's trace while held: it decelerates over several frames (a force, not a snap), keeps moving,
## the support force varies, and the bus's forward speed bleeds off gradually
func _caught_not_frozen(tr: Array) -> String:
	if tr.size() < 30:
		return "only %d frames held" % tr.size()
	var vy0 := 0.0
	var frames_to_stop := 0
	for i in range(1, mini(tr.size(), 60)):
		var dt: float = tr[i].t - tr[i - 1].t
		if dt <= 0.0:
			continue
		var vy: float = (tr[i].y - tr[i - 1].y) / dt
		if i == 1:
			vy0 = vy
		if vy > vy0 * 0.1:
			frames_to_stop = i
			break
	var ys := []
	var fs := []
	for p in tr:
		ys.append(p.y)
		fs.append(p.f)
	var drop: float = float(ys[0]) - float(ys[ys.size() - 1])
	var fmin: float = fs.min()
	var fmax: float = fs.max()
	var vx0: float = tr[0].vx
	var why := []
	if vy0 > -0.5:
		why.append("nose not falling at the catch (%.2f m/s)" % vy0)
	if frames_to_stop < 2:
		why.append("stopped in %d frame(s)" % frames_to_stop)
	if drop < 0.6:
		why.append("only lowered %.2f m" % drop)
	if fmax - fmin < 20000.0:
		why.append("constant force")
	if vx0 < 1.0:
		why.append("no forward speed to scrub (%.2f)" % vx0)
	return ", ".join(why) + (" (vy at catch %.2f, decel over %d frames, lowered %.2f m, force %.0f–%.0f N, vx %.2f)" % [vy0, frames_to_stop, drop, fmin, fmax, vx0] if not why.is_empty() else "")

func _four_wheels(bus: SchoolBus) -> String:
	var why := []
	var root_s: float = bus.st.x - SchoolBus.ZC
	for wd in bus.wheels:
		var n: Node3D = wd.node
		var g := bus.wheel_ground(root_s + float(wd.z))
		if absf(n.position.y - (g + SchoolBus.WR)) > 0.03:
			why.append("wheel z %.1f %.2f m off the ground" % [wd.z, n.position.y - g - SchoolBus.WR])
	if int(bus.st.on) != 2:
		why.append("axles on %d" % bus.st.on)
	if absf(float(bus.st.th)) > 0.04:
		why.append("pitch %.3f" % bus.st.th)
	if bus.tail_of(bus.st) < float(bus.hump.s) + float(bus.hump.w):
		why.append("tail on the bump")
	return ", ".join(why)

# ---------------------------------------------------------------- 4
func ending_screen(full: bool, story_run := true) -> void:
	var ST = main.story
	var k := 0
	while (ST.ending_layer == null or not is_instance_valid(ST.ending_layer)) and k < 60 * 5:
		await at.frames(1)
		k += 1
	await at.wait(2.0)
	var lay: Control = ST.ending_layer
	var title: Label = lay.find_child("EndingTitle", true, false) if lay else null
	var menu: Button = lay.find_child("EndingMenu", true, false) if lay else null
	var cont: Button = lay.find_child("EndingContinue", true, false) if lay else null
	at.check("Story: the ending screen: the main story is complete, with Return to main menu", lay != null and lay.visible and title != null and title.text == I18n.t("The main story is complete") and menu != null and cont != null,
		title.text if title else "no screen")
	if story_run:
		at.check("Story: Mission 3 is recorded as complete, its work order filed", ST.status("m3") == "done" and main.missions.active == null)
	if full:
		await shot("fin_16_ending_ar")
		I18n.set_lang("en")
		ST.show_ending()
		await at.wait(2.0)
		await shot("fin_16_ending_en")
		I18n.set_lang("ar")
		ST.show_ending()
		await at.wait(1.0)
	if not full:
		cont.pressed.emit()
		await at.frames(3)
		at.check("Story: Keep playing returns to the open game on foot", ST.ending_layer == null and P.controls and not Game.ui_open and P.visible)
		return
	menu = ST.ending_layer.find_child("EndingMenu", true, false)
	menu.pressed.emit()
	await at.wait(1.0)
	at.check("Story: Return to main menu shows the title screen", main.hud.title_layer != null and not Game.started and ST.ending_layer == null)
	await shot("fin_17_title_after")
	main.start_game(false)
	await at.wait(1.0)
	# watch the ending again from the Story tab
	main.hud.tab = "story"
	main.hud.open("dispatch")
	await at.frames(4)
	var we = main.hud.find_child("StoryEnding_m3", true, false)
	at.check("Story: the Story tab offers the ending again (Watch the ending) once Mission 3 is done", we != null)
	if we == null:
		return
	ST.finale_count = 0
	we.pressed.emit()
	k = 0
	while (Game.cinematic == null or Game.cinematic.name != "Cinematic_finale") and k < 120:
		await at.frames(1)
		k += 1
	var c: Cinematic = Game.cinematic
	at.check("Story: watching the ending replays Cinematic Three over a stand-in dead bump", c != null and c.name == "Cinematic_finale")
	if c != null:
		await watch_finale(c, false)
	k = 0
	while ST.ending_layer == null and k < 300:
		await at.frames(1)
		k += 1
	at.check("Story: the replay ends on the ending screen too", ST.ending_layer != null)
	var cb: Button = ST.ending_layer.find_child("EndingContinue", true, false) if ST.ending_layer else null
	if cb:
		cb.pressed.emit()
	await at.frames(4)
	var left := 0
	for n in main.world.get_children():
		if n is SchoolBus or n is SpeedBumpBoss:
			left += 1
	for n in main.get_children():
		if n is SpeedBumpBoss and not n.is_queued_for_deletion():
			left += 1
	at.check("Story: after the replay the world is put back (no bus, no stand-in bump), controls back", left == 0 and P.controls and P.visible, "%d left" % left)

# ---------------------------------------------------------------- 5
func other_defeat(how: String) -> void:
	var ST = main.story
	var M = main.missions
	at.log_("  finale after another kind of defeat: " + how)
	ST.start("m3", false)
	await at.frames(5)
	var m = M.active
	if m == null:
		at.check("Story: Mission 3 restarts (%s)" % how, false)
		return
	var B: SpeedBumpBoss = m.bump
	var T: Truck = main.truck
	main.world.traffic.clear_around(Vector3(-101.5, 0, 150), 12.0)
	T.place(Vector3(-101.5, 0, 152), PI)
	await at.frames(3)
	main.exit_truck()
	P.place_at(SpeedBumpBoss.C + Vector3(10, 0.2, 6), 0.0)
	await at.frames(3)
	B.skip_intro()
	await at.frames(3)
	var watcher := {"fires": 0}
	B.on_slain = func(bb):
		watcher.fires += 1
		ST._on_slain(bb)
	if how == "car":
		# phase 2's traffic attack: the car that hits the bump deals the final 150
		B._phase_to(2)
		await at.wait(3.0)
		B.hp = 120.0
		B._cd = {"launch": 99, "ridge": 99, "slam": 99, "traffic": 99, "potholes": 99, "wave": 99}
		B._begin("traffic", P.global_position)
		var k := 0
		while not B.defeated and k < 60 * 20:
			await at.frames(1)
			k += 1
		at.check("Story: a car launched off the bump can deal the final blow (HP 0, slain)", B.defeated and B.stats.car_hits >= 1, "car hits %d hp %.0f" % [B.stats.car_hits, B.hp])
	else:
		# killed far off the yard's centre, lying at an odd angle
		B.pos = SpeedBumpBoss.C + Vector3(14.0, 0, -13.0)
		B.yaw = 0.7
		await at.frames(2)
		B.damage(B.hp)
		at.check("Story: killed far from the middle at an odd angle (HP 0, slain)", B.defeated and B.hp == 0.0)
	ST.finale_count = 0
	await death_and_finale(B, watcher, false)
	at.log_("  route: " + str(ST.finale_stats.get("route", {})))
	await ending_screen(false)

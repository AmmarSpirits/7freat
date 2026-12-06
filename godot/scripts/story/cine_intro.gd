extends RefCounted
## Cinematic One — Night Shift. Opens the story (Mission 1).
##
##  A  Al Rimal at night: an aerial drift over the towers, then a street-level wide on a lit avenue.
##  B  Unit 07 on the road: wide, front three-quarter, side and rear tracking, the front wheel, the
##     headlights on the asphalt, the dashboard, the wheel and hands, the engineer's face.
##  C  Arrival: braking (brake lights), stopping, beacon on, the driver's door, out, tools from the
##     tailgate, the walk to the cracked road.
##  D  Repair montage: inspecting the crack, breaking it out, digging under the work lamp, compacting
##     and raking the patch; the repaired road with the engineer by his truck; the title.
## Ends in Story.begin_m1 (also when skipped).
##
## Everything is the live game: the real truck (driven by its autopilot), the player's rig and gait,
## real site S3 on King Fahd Rd, real traffic and street lighting.

static func run(c: Cinematic) -> void:
	var W = Game.world
	var R: Array = W.R
	var T: Truck = Game.truck
	var P: Player = Game.player
	var ST = Game.main.story
	var s = W.site_by_id("S3")
	Game.S.clock = 22 * 60 + 5.0
	c.black()
	c.letterbox(true)
	Sfx.music("drone", 0.32, 0.85)

	# ---------------------------------------------------------- A. the city at night
	# truck already rolling on Makkah Rd's neighbour (Al-Urubah side, road k=2) for the street shots
	var xa: float = ST.lane_x(2)
	ST.drive(Vector3(xa, 0, -170), Vector3(xa, 0, 170), Vector3(xa, 0, -150), 11.0)
	T.lights = true
	T.beacon = false
	c.move(Vector3(-150, 95, -10), Vector3(0, 10, 40), Vector3(-95, 70, -60), Vector3(30, 5, 10), 7.5, 46, 42)
	await c.wait(0.4)
	c.fade(false, 0.9)
	if not await c.wait(6.6): return
	# a lit avenue with traffic: low, slowly pushing in along King Fahd Rd
	var xk: float = R[3]
	# from between the lanes, traffic passing either side
	c.move(Vector3(xk + 0.2, 1.4, 64), Vector3(xk + 0.2, 2.0, -60), Vector3(xk + 0.2, 1.8, 50), Vector3(xk + 0.2, 1.9, -70), 5.0, 50)
	if not await c.wait(4.8): return

	# ---------------------------------------------------------- B. on the road
	# wide exterior: a fixed camera on the verge, panning with the truck as it comes past
	# (about 27 s of driving at 10 m/s from here: well short of the ring road at the far end)
	ST.drive(Vector3(xa, 0, -170), Vector3(xa, 0, 170), Vector3(xa, 0, -152), 10.0)
	c.watch(Vector3(xa - 5.4, 1.9, -136), T, Vector3(0, 1.0, 0), 46, Vector3(0, 0, 0.5))
	if not await c.wait(4.2): return
	# front three-quarter tracking (passenger side, ahead)
	c.track(T, Vector3(-3.4, 1.35, 7.2), Vector3(0, 1.1, 0), 50, 5.0)
	if not await c.wait(3.2): return
	# side tracking (driver's side)
	c.track(T, Vector3(5.2, 1.3, 0.6), Vector3(0, 1.05, 0.4), 48, 5.0)
	if not await c.wait(3.0): return
	# rear tracking, high: the beacon bar, the tail lights, the road ahead
	c.track(T, Vector3(0.9, 2.6, -9.5), Vector3(0, 1.2, 5.0), 52, 4.0)
	if not await c.wait(3.0): return
	# the front wheel turning, low and close
	c.track(T, Vector3(2.15, 0.42, 3.1), Vector3(1.0, 0.45, 1.85), 40)
	if not await c.wait(2.4): return
	# headlights on the asphalt: low on the nose looking down the lit road
	c.track(T, Vector3(-0.35, 0.62, 3.7), Vector3(0.6, 0.35, 14.0), 56)
	if not await c.wait(2.6): return
	# the cab at night: the instrument glow on his face and hands (a small, cool light on the dash)
	var dash := OmniLight3D.new()
	dash.light_color = Color("#9cc3ff")
	dash.light_energy = 0.0
	dash.omni_range = 1.3
	dash.omni_attenuation = 1.4
	dash.shadow_enabled = false
	dash.position = Vector3(0.45, 1.42, 1.32)
	T.body.add_child(dash)
	var tw := dash.create_tween()
	tw.tween_property(dash, "light_energy", 1.1, 0.4)
	# dashboard: from the rear bench over the dash and out through the windscreen
	c.track(T.body, Vector3(0.05, 1.72, 0.05), Vector3(0.2, 1.3, 8.0), 62)
	if not await c.wait(2.8): return
	# the wheel and his hands: from the passenger seat
	c.track(T.body, Vector3(-0.42, 1.55, 0.95), Vector3(0.45, 1.3, 1.22), 50)
	if not await c.wait(2.6): return
	# his face, from the windscreen, the street lights sliding over him
	c.track(T.body, Vector3(0.22, 1.62, 1.5), Vector3(0.45, 1.58, 0.72), 46)
	if not await c.wait(2.8): return

	dash.queue_free()

	# ---------------------------------------------------------- C. arrival at the excavation
	var xs: float = ST.lane_x(3)
	var stop := Vector3(xs, 0, ST.M1_STOP_Z)
	ST.drive(Vector3(xs, 0, -170), Vector3(xs, 0, 170), Vector3(xs, 0, -114), 9.0, stop)
	s.prepare()
	SiteProps.road_crack(s, s.x - 0.3, s.z - 1.2, 2.6)
	c.watch(Vector3(xs - 7.0, 1.6, ST.M1_STOP_Z + 9.0), T, Vector3(0, 1.0, 0), 50)
	if not await c.wait(3.2): return
	# brake lights as it pulls up
	c.track(T, Vector3(-1.6, 1.05, -6.8), Vector3(0, 1.0, 0), 46, 3.0)
	if not await c.wait_until(func(): return absf(T.v) < 0.15, 7.0): return
	T.auto = null
	T.beacon = true
	Sfx.play("click", T.global_position + Vector3(0, 1.5, 0), 0.5)
	if not await c.wait(0.9): return
	# the driver's door, and out
	var dcam := T.world_pt(4.2, 2.4)
	c.watch(Vector3(dcam.x, 1.5, dcam.z), T, Vector3(0, 1.2, 0), 48)
	if not await c.wait(0.4): return
	Game.main.exit_truck()
	P.controls = false
	if not await c.wait(1.5): return
	# round to the tailgate for his tools
	var side_back := T.world_pt(1.9, -3.4)
	var tail := T.world_pt(0.3, -4.2)
	var tcam := T.world_pt(4.0, -7.5)
	c.watch(Vector3(tcam.x, 1.8, tcam.z), P, Vector3(0, 1.1, 0), 50)
	P.auto_move = side_back
	if not await c.wait_until(func(): return P.global_position.distance_to(side_back) < 0.35, 5.0): return
	P.auto_move = tail
	if not await c.wait_until(func(): return Vector2(P.global_position.x - tail.x, P.global_position.z - tail.z).length() < 0.3, 3.0): return
	P.auto_move = null
	P.yaw = T.yaw
	P.rig.rotation.y = P.yaw
	P.cine_action = "hands"
	Sfx.play("pick", P.global_position + Vector3(0, 1, 0), 0.4)
	if not await c.wait(1.2): return
	P.cine_action = ""
	P.set_tool("pickaxe")
	# the walk to the cracked road
	var rim := Vector3(s.x - 1.0, 0, s.z - s.hz - 0.9)
	c.watch(Vector3(s.x + 4.5, 2.2, s.z - s.hz - 2.5), P, Vector3(0, 1.0, 0), 50)
	P.auto_move = rim
	if not await c.wait_until(func(): return Vector2(P.global_position.x - rim.x, P.global_position.z - rim.z).length() < 0.3, 9.0): return
	P.auto_move = null

	# ---------------------------------------------------------- D. repair montage
	# his tripod work lamp goes up over the crack and lights the whole montage
	ST.work_lamp(Vector3(s.x - s.hx - 1.1, 0, s.z - s.hz - 1.0), Vector3(s.x, 0, s.z))
	# inspecting the crack: low across the road, his boots and the broken asphalt in the lamp light
	P.yaw = 0.0
	P.rig.rotation.y = 0.0
	P.cine_action = "measure"
	c.move(Vector3(s.x + 1.6, 0.6, s.z - s.hz + 0.9), Vector3(s.x - 0.8, 0.45, s.z - s.hz - 0.7),
		Vector3(s.x + 1.3, 0.75, s.z - s.hz + 1.2), Vector3(s.x - 0.9, 0.5, s.z - s.hz - 0.8), 2.8, 50)
	if not await c.wait(2.6): return
	# breaking it out: the pickaxe close up from the front, dust off every strike
	P.cine_action = "swing"
	var pp := P.global_position
	c.move(pp + Vector3(1.5, 1.1, 2.2), pp + Vector3(0.0, 0.7, 0.6), pp + Vector3(1.2, 0.9, 1.9), pp + Vector3(0.0, 0.6, 0.7), 3.0, 46)
	for i in 5:
		if not await c.wait(0.6): return
		Game.fx.burst("dust", Vector3(s.x - 0.8, 0.1, s.z - s.hz + 0.4), 10)
		Sfx.play("pick", pp, 0.6, randf_range(0.92, 1.08))
	# digging under the work lamp
	s.open_pit(1.4, "dirt")
	if s.lamp:
		U.light_e(s.lamp, 2.4)
		var lm = s.lamp_head.material_override
		if lm is StandardMaterial3D:
			lm.emission_energy_multiplier = 4.0
	P.place_at(Vector3(s.x + 0.2, s.floor_y + 0.05, s.z + 0.7), PI)
	P.set_tool("shovel")
	P.cine_action = "dig"
	c.move(Vector3(s.x + 3.8, 2.7, s.z - 4.6), Vector3(s.x, s.floor_y + 0.8, s.z + 0.4),
		Vector3(s.x + 3.0, 2.2, s.z - 3.8), Vector3(s.x, s.floor_y + 0.7, s.z + 0.5), 3.8, 50)
	for i in 6:
		if not await c.wait(0.62): return
		Game.fx.burst("dust", Vector3(s.x + 0.1, s.floor_y + 0.15, s.z + 0.2), 8)
		Sfx.play("shovel", P.global_position, 0.6, randf_range(0.9, 1.1))
	# the patch going down: compactor plate close to the asphalt
	s.close(true)
	P.place_at(Vector3(s.x + 0.4, 0.06, s.z - 0.6), 0.0)
	P.set_tool("compactor")
	P.cine_action = "push"
	Sfx.loop("cine", "compactor", true, P.global_position, 0.6)
	c.move(Vector3(s.x + 2.0, 0.9, s.z + 1.6), Vector3(s.x + 0.4, 0.45, s.z - 0.4), Vector3(s.x + 1.7, 0.8, s.z + 1.3), Vector3(s.x + 0.4, 0.4, s.z - 0.3), 2.6, 46)
	for i in 4:
		if not await c.wait(0.6): return
		Game.fx.burst("dust", Vector3(s.x + 0.4, 0.08, s.z), 6)
	Sfx.loop("cine", "", false)
	# raking the edges
	P.set_tool("rake")
	P.cine_action = "rake"
	c.move(Vector3(s.x - 1.8, 1.1, s.z + 1.0), Vector3(s.x + 0.2, 0.3, s.z - 0.4), Vector3(s.x - 1.5, 1.0, s.z + 0.6), Vector3(s.x + 0.2, 0.3, s.z - 0.5), 2.4, 46)
	for i in 3:
		if not await c.wait(0.7): return
		Sfx.play("rake", P.global_position, 0.5)

	# ---------------------------------------------------------- the repaired road, and the title
	P.cine_action = ""
	P.set_tool("")
	var by := T.world_pt(2.3, 0.6)
	P.place_at(Vector3(by.x, 0.05, by.z), PI * 0.5)
	c.move(Vector3(s.x + 5.0, 1.3, s.z - 3.0), Vector3(s.x - 0.5, 1.0, s.z - 6.0), Vector3(s.x + 10.0, 6.0, s.z - 1.0), Vector3(s.x - 1.0, 0.5, s.z - 7.5), 7.0, 50, 44)
	Sfx.music("", 0.0)
	if not await c.wait(1.6): return
	c.title("HAFRIYAT — حفريات", I18n.t("Night Shift"))
	Sfx.play("boss_sting", null, 0.35, 0.7)
	if not await c.wait(4.2): return
	c.hide_title()
	if not await c.wait(1.0): return

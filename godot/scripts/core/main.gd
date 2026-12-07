extends Node3D
## HAFRIYAT bootstrap + game loop. Builds the Al Rimal district, systems, player, truck, camera and UI,
## then runs gameplay in _physics_process (fixed 60 Hz, interpolated) and camera / sky / HUD per frame.
## Contextual "E" interactions (truck door, tailgate storage, depot, ladders, notes) live here.

var world: World
var sky: SkyCycle
var fx: FX
var markers: Markers
var creatures: Creatures
var missions: Missions
var player: Player
var truck: Truck
var cam: CameraRig
var hud: HUD
var story: Story
var beam: MeshInstance3D
var beam_mat: StandardMaterial3D
var saved_career := false
var dread_s := 0.0
var _enter_t := -1.0
var _report_timers: Array = []
var booting := true   # true while _ready is still building the city under the loading screen

func _ready() -> void:
	Game.main = self
	# the saved display mode (windowed / borderless / fullscreen); test runs keep their --resolution window
	if not Game.autotest or "--displayboot" in OS.get_cmdline_user_args():
		Display.apply_saved()
	else:
		Display.load_settings()
	Display.watch_ui_scale()
	saved_career = Game.load_save()
	# the city takes a few seconds to build: show the loading screen and build in stages under it
	var loading = preload("res://scripts/ui/loading_screen.gd").new()
	loading.name = "Loading"
	add_child(loading)
	await get_tree().process_frame
	world = World.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(world)
	await world.build(loading.progress)
	world.process_mode = Node.PROCESS_MODE_INHERIT
	loading.progress(0.95, "Calling in the crew…")
	await get_tree().process_frame
	Game.world = world
	sky = SkyCycle.new()
	sky.name = "Sky"
	add_child(sky)
	sky.setup(self)
	Game.sky = sky
	fx = FX.new()
	fx.name = "FX"
	add_child(fx)
	Game.fx = fx
	markers = Markers.new()
	markers.name = "Markers"
	add_child(markers)
	Game.markers = markers
	creatures = Creatures.new()
	creatures.name = "Creatures"
	add_child(creatures)
	Game.creatures = creatures
	var weapon := Weapon.new()
	weapon.name = "Weapon"
	add_child(weapon)
	Game.weapon = weapon
	missions = Missions.new()
	missions.name = "Missions"
	add_child(missions)
	Game.missions = missions
	player = Player.new()
	player.name = "Player"
	add_child(player)
	Game.player = player
	truck = Truck.new()
	truck.name = "Truck"
	add_child(truck)
	Game.truck = truck
	cam = CameraRig.new()
	cam.name = "CameraRig"
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	Game.cam = cam
	beam_mat = StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.18, 0.75, 0.48, 0.2)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam = U.mesh_node(U.cyl(1.2, 1.2, 120, 16), beam_mat, Vector3(0, 60, 0), self, false)
	beam.visible = false
	hud = HUD.new()
	hud.name = "HUD"
	add_child(hud)
	Game.hud = hud
	var ch := CombatHUD.new()
	ch.name = "CombatHUD"
	hud.add_child(ch)
	Game.combat_hud = ch
	story = Story.new()
	story.name = "Story"
	add_child(story)
	park_at_depot()
	player.set_tool("")
	truck.refresh_cargo()
	Sfx.start_ambience()
	get_tree().root.focus_exited.connect(func():
		if Game.started and not Game.ui_open and not Game.autotest:
			hud.open("pause"))
	booting = false
	loading.finish(Game.autotest)
	if Game.autotest:
		var at = load("res://scripts/dev/autotest.gd").new()
		at.name = "AutoTest"
		add_child(at)
	else:
		hud.show_title()

# ------------------------------------------------------------------ flow
func start_game(fresh: bool) -> void:
	if fresh:
		Game.erase_save()
		Game.S = Game.default_state()
		missions.pending.clear()
		if missions.active:
			missions.abandon()
			missions.pending.clear()
	Game.started = true
	hud.hide_title()
	if not Game.autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	cam.title_mode = false
	# every shift starts at the desk in the municipality headquarters; the truck waits in bay 07
	start_at_hq()
	truck.refresh_cargo()
	player.set_tool("")
	Game.changed()
	if int(Game.S.get("intro", 2)) == 0:
		hud.radio("Dispatch", "Good morning, Engineer, and welcome to Al Rimal Municipality. Your first assignment is on your office computer. Walk over to the desk and press E.")
	else:
		hud.radio("Dispatch", "Morning, Unit 07. You're at headquarters. Your truck is in bay 07 in the car park — check your tablet (Tab) for reports.")
		if not Game.autotest:
			get_tree().create_timer(3.5).timeout.connect(func(): missions.make_report())
	hud.radio("Dispatch", "Tools ride on your belt (1–6). Materials stay in the truck: walk to the tailgate and press E to load up.")
	if not Game.autotest:
		get_tree().create_timer(60.0).timeout.connect(func():
			if missions.pending.size() < 2 and int(Game.S.get("intro", 2)) >= 2:
				missions.make_report())

func start_at_hq() -> void:
	var H: HQ = world.hq
	truck.place(H.truck_spot, H.truck_yaw)
	if player.in_vehicle:
		player.in_vehicle = false
		truck.occupied = false
		player.visible = true
		player.get_node("CollisionShape3D").disabled = false
	player.place_at(H.spawn, H.spawn_yaw)
	cam.yaw = H.spawn_yaw + PI
	cam.pitch = 0.22

## The office computer: the first time it hands out the first work order, afterwards it opens dispatch.
func use_computer() -> void:
	if int(Game.S.get("intro", 2)) == 0:
		missions.make_report("collapse")
		Game.S.intro = 1
		hud.radio("Dispatch", "There it is: a road collapse on Al-Sanabel Rd, right outside the building. Read the report, accept it, then head out to your truck in bay 07.")
	Sfx.play("ui")
	hud.open("dispatch")

func new_career() -> void:
	hud.close()
	start_game(true)
	hud.toast("New career started.", "ok")

## back to the title screen (the ending's "Return to main menu"): the career is saved and can be continued
func return_to_title() -> void:
	if Game.started:
		Game.save()
	saved_career = true
	Game.started = false
	if missions.active and missions.active.r.has("story"):
		missions.abandon()
	cam.free_cam = null
	cam.title_mode = true
	hud.close()
	hud.show_title()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func quit_game() -> void:
	if Game.started:
		Game.save()
	get_tree().quit()

func park_at_depot() -> void:
	var d: Vector3 = world.depot
	truck.place(d, PI / 2)
	if not player.in_vehicle:
		player.place_at(Vector3(d.x - 1, d.y + 0.05, d.z + 3.2), PI)

func set_beacon(t) -> void:
	if t == null:
		beam.visible = false
		return
	var me: Vector3 = truck.global_position if player.in_vehicle else player.global_position
	var d := Vector2(t.x - me.x, t.z - me.z).length()
	beam.visible = d > 18
	beam.global_position = Vector3(t.x, 60, t.z)
	beam_mat.albedo_color.a = clampf((d - 18) / 60.0, 0, 1) * 0.22

func truck_in_pit(site) -> void:
	Sfx.play("crash", Vector3(site.x, 0, site.z), 1.0)
	cam.shake(1.0)
	hud.set_fade(1.0)
	missions.event("truckpit", {})
	get_tree().create_timer(0.9).timeout.connect(func():
		var off: Vector3
		if site.kind == "road":
			off = Vector3(site.x + 9, 0, site.z - 7) if site.horiz else Vector3(site.x + 7, 0, site.z + 9)
		else:
			off = Vector3(site.x, 0, site.z + site.hz + 6)
		truck.place(off, truck.yaw)
		Game.S.money = maxi(0, int(Game.S.money) - 250)
		hud.set_fade(0.0)
		hud.radio("Dispatch", U.pick(["Unit 07... did you just park IN the excavation? Tow truck fee is coming out of your pay. SAR 250.", "The tow driver says this is a first. It is not a compliment. SAR 250 deducted."]))
		Game.changed())

func knockout(kind: String) -> void:
	Sfx.play("hurt")
	hud.set_fade(1.0)
	# what happened, in a sentence; the consequences are listed on the KO sheet itself
	var story := "You blacked out on the job. A colleague drove you back to the depot."
	var cause := "Exhaustion"
	if kind == "monster":
		story = "Something dragged you across the excavation floor. The crew found you on the sidewalk at dawn prayers, clutching your flashlight."
		cause = "Attacked underground"
	elif kind == "shock":
		story = "The cable won. You woke up in the ambulance with very interesting hair."
		cause = "Electric shock"
	get_tree().create_timer(1.2).timeout.connect(func():
		var had_job: bool = missions.active != null
		if had_job:
			missions.abandon()
		hud.clear_toasts()   # the KO sheet lists the returned work order itself
		var m0 := int(Game.S.money)
		Game.S.money = maxi(0, m0 - 300)
		player.in_vehicle = false
		truck.occupied = false
		player.climbing = null
		player.get_node("CollisionShape3D").disabled = false
		park_at_depot()
		player.hp = 60
		player.st = 100
		player.dead = false
		hud.set_fade(0.0)
		hud.open("ko", {"story": story, "cause": cause, "paid": m0 - int(Game.S.money), "job": had_job, "hp": 60})
		Game.save())

# ------------------------------------------------------------------ input
func _unhandled_input(e: InputEvent) -> void:
	if booting:
		return
	# F11 or Alt+Enter toggles fullscreen anywhere (title screen included)
	if e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed)):
		Display.toggle_fullscreen()
		if hud.panel == "pause":
			hud.render_panel()
		get_viewport().set_input_as_handled()
		return
	if not Game.started:
		return
	if e is InputEventMouseButton and e.pressed and not Game.ui_open and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()

func _handle_keys() -> void:
	var P := player
	var S := Game.S
	if Input.is_action_just_pressed("tablet"):
		if hud.panel == "dispatch":
			hud.close()
		else:
			if missions.active and missions.active.complete:
				hud.tab = "order"
			hud.open("dispatch")
		return
	if Input.is_action_just_pressed("map"):
		if hud.panel == "map":
			hud.close()
		else:
			hud.open("map")
		return
	if Input.is_action_just_pressed("pause"):
		if Game.ui_open:
			hud.close()
		else:
			hud.open("pause")
		return
	if Game.ui_open:
		return
	if not P.in_vehicle and P.climbing == null and _enter_t < 0:
		var cap: int = Items.belt_cap()
		for i in 6:
			if Input.is_action_just_pressed("tool_%d" % (i + 1)) and i < S.belt.size() and i < cap:
				P.set_tool("" if P.tool == S.belt[i] else S.belt[i])
				Game.changed()
		if Input.is_action_just_pressed("weapon") and int(S.ak.get("owned", 0)) > 0:
			P.set_tool("" if P.tool == "ak47" else "ak47")
			Game.changed()
		if Input.is_action_just_pressed("holster"):
			P.set_tool("")
			Game.changed()
		if Input.is_action_just_pressed("flashlight"):
			if P.tool == "flashlight":
				P.light_on = not P.light_on
				Sfx.play("click", null, 0.5)
			elif S.belt.has("flashlight"):
				P.set_tool("flashlight")
				Game.changed()
			else:
				hud.toast("Your flashlight is in the truck.", "warn")
		if Input.is_action_just_pressed("flare"):
			if int(S.carry.flare) > 0:
				S.carry.flare = int(S.carry.flare) - 1
				creatures.throw_flare()
				P.rig.play_oneshot("interact")
				Game.changed()
			else:
				hud.toast("No flares carried — take some from the truck.", "warn")
		if Input.is_action_just_pressed("medkit"):
			if int(S.carry.medkit) > 0 and P.hp < 100:
				S.carry.medkit = int(S.carry.medkit) - 1
				P.hp = minf(100, P.hp + 50)
				Sfx.play("ok", null, 0.4)
				hud.toast("First aid applied (+50).", "ok")
				Game.changed()
			elif P.hp < 100:
				hud.toast("No first-aid kit carried.", "warn")

func enter_truck() -> void:
	var P := player
	_enter_t = 0.0
	P.using = false
	P.controls = false
	var door := truck.door_pos()
	P.yaw = atan2(truck.global_position.x - door.x, truck.global_position.z - door.z)
	P.rig.rotation.y = P.yaw
	P.rig.play_oneshot("enter_vehicle")
	# the door opens as soon as the driver is clear of its swing and shuts (with the slam) once seated
	truck.open_door(0.55)

func _finish_enter() -> void:
	_enter_t = -1.0
	player.in_vehicle = true
	player.controls = true
	truck.occupied = true
	player.get_node("CollisionShape3D").disabled = true
	cam.yaw = truck.yaw + PI
	if int(Game.S.get("intro", 2)) == 1:
		Game.S.intro = 2
		hud.radio("Dispatch", "Good, you're rolling. Leave through the vehicle gate on the west side — the barrier lifts as you approach. Follow the GPS to the site.")
	Game.changed()

func exit_truck() -> void:
	var P := player
	var p := truck.exit_spot()
	P.in_vehicle = false
	truck.occupied = false
	P.get_node("CollisionShape3D").disabled = false
	P.place_at(Vector3(p.x, world.ground_height(p.x, p.z) + 0.05, p.z), truck.yaw + PI / 2)
	P.rig.play_oneshot("exit_vehicle")
	if truck.body.to_local(p).x > 1.0:
		truck.open_door(0.5)      # out through the driver's door; it slams behind you
	else:
		Sfx.play("door", truck.global_position + Vector3(0, 1, 0), 0.8)
	Sfx.engine(false, 0, 0, 0)
	cam.yaw = truck.yaw + PI
	cam.recenter(0.3, null, 0.5)     # from the driving camera's height to the on-foot view
	Game.changed()

func climb(s, down: bool) -> void:
	var L: Dictionary = s.ladder
	var top := Vector3(L.top.x, s.surface, L.top.y)
	var bottom := Vector3(L.bottom.x, s.floor_y, L.bottom.y)
	var face := atan2(L.pos.x - L.top.x, L.pos.y - L.top.y)
	var dur: float = 0.6 + (s.surface - s.floor_y) * 0.35
	if down:
		player.start_climb(top, bottom, dur, face)
	else:
		player.start_climb(bottom, top, dur, face)
	# settle the tilt: looking down into the pit going down, a level view coming out (whatever tilt was
	# left from before); the heading stays the player's, the pit walls already pull the camera in
	cam.recenter(0.5 if down else 0.3, null, dur * 0.6)

func _context_interact() -> void:
	var P := player
	var T := truck
	var E := Input.is_action_just_pressed("interact") and not Game.ui_open
	if P.climbing != null or P.dead or _enter_t >= 0:
		return
	if P.in_vehicle:
		if E:
			if absf(T.v) > 2.5:
				hud.toast("Stop the truck before getting out.", "warn")
			else:
				exit_truck()
		return
	var pp := P.global_position
	var opts := []
	var door := T.door_pos()
	var rear := T.rear_pos()
	var dd := Vector2(pp.x - door.x, pp.z - door.z).length()
	var dr := Vector2(pp.x - rear.x, pp.z - rear.z).length()
	if dd < 1.9:
		opts.append({"d": dd, "label": "Get in the truck", "act": enter_truck})
	if dr < 2.0:
		opts.append({"d": dr, "label": "Truck storage — tools & materials", "act": func(): hud.open("truck")})
	var dp: Vector3 = world.depot
	var ddp := Vector2(pp.x - dp.x, pp.z - dp.z).length()
	if ddp < 9:
		opts.append({"d": ddp + 1.5, "label": "Depot services — buy, upgrade, rest", "act": func():
			hud.dtab = "mats"
			hud.open("depot")})
	if world.hq:
		for o in world.hq.options(pp):
			match o.act:
				"computer":
					opts.append({"d": o.d, "label": o.label, "act": use_computer})
				"talk":
					var n: OfficeNPC = o.npc
					opts.append({"d": o.d, "label": o.label, "act": func():
						var line: String = n.say()
						if line != "":
							hud.say(n.display_name, line)})
				"lift":
					opts.append({"d": o.d, "label": o.label, "act": func(): world.hq.elevator.ride()})
	for s in world.sites:
		if not s.open or s.ladder.is_empty() or s.surface - s.floor_y < 0.9:
			continue
		var L: Dictionary = s.ladder
		if P.in_pit():
			var d := Vector2(pp.x - L.bottom.x, pp.z - L.bottom.y).length()
			if d < 1.4 and P.pit_site() == s:
				var ss = s
				opts.append({"d": d, "label": "Climb out (ladder)", "act": func(): climb(ss, false)})
		else:
			var d := Vector2(pp.x - L.top.x, pp.z - L.top.y).length()
			if d < 1.6:
				var ss = s
				opts.append({"d": d, "label": "Climb down into the excavation", "act": func(): climb(ss, true)})
		for r in s.readables:
			var d := Vector2(pp.x - r.x, pp.z - r.z).length()
			if d < 1.6 and absf(pp.y - r.y) < 2.2:
				var txt: String = r.text
				opts.append({"d": d, "label": "Read the note", "act": func(): hud.toast(txt, "warn", 8)})
	if opts.is_empty():
		return
	opts.sort_custom(func(a, b): return a.d < b.d)
	var o: Dictionary = opts[0]
	hud.ctx_prompt(o.label, "Press E")
	if E and not missions.cur_hand():
		o.act.call()

# ------------------------------------------------------------------ loops
func _physics_process(dt: float) -> void:
	if booting:
		return
	if not Game.started:
		world.traffic.update(dt, [], Game.S.clock, sky.night)
		return
	var cine: bool = Game.cinematic != null
	if not cine:
		_handle_keys()
	if Game.ui_open:
		truck.velocity = Vector3.ZERO
		return
	Game.real_time += dt
	Game.S.clock = fmod(float(Game.S.clock) + dt, 1440.0)
	if _enter_t >= 0:
		_enter_t += dt
		# step back behind the door's swing (a few tens of cm when stood at the door)
		var to: Vector3 = truck.door_stand() - player.global_position
		to.y = 0.0
		var step := minf(to.length(), 2.5 * dt)
		if step > 0.001:
			player.global_position += to.normalized() * step
		player.rig.set_locomotion(step / maxf(dt, 0.0001), 0, 0, dt)
		if _enter_t > 0.45:
			_finish_enter()
	player.update(dt, cam.yaw, cam.pitch, cam.dir)
	truck.update(dt)
	missions.update_dispatch(dt)
	if world.hq:
		world.hq.update(dt, player.global_position, truck.global_position, Game.S.clock)
	hud._ctx = null
	if not cine:
		missions.update(dt)
	Game.weapon.update(dt)      # its input is gated on player.controls (off in cinematics); it also hides the rifle in the cab
	if Game.boss:
		Game.boss.update(dt)
	if not cine:
		_context_interact()
	fx.update(dt)
	var obs := []
	for s in world.sites:
		if s.open or (s.surf != null and s.surf.get_child_count() > 0):
			obs.append({"x": s.x, "z": s.z, "ahead": 14.0, "w": 3.2})
	obs.append_array(truck.road_obstacles())
	if not player.in_vehicle:
		obs.append({"x": player.global_position.x, "z": player.global_position.z, "ahead": 9.0, "w": 2.2})
	for dtn in Brands.drive_thrus:
		obs.append_array(dtn.road_obstacles())
	world.traffic.update(dt, obs, Game.S.clock, sky.night)
	if not player.in_vehicle and not player.dead:
		for c in world.traffic.cars:
			var cp: Vector3 = c.node.position
			if Vector2(cp.x - player.global_position.x, cp.z - player.global_position.z).length() < 1.6 and c.v > 1.0 and player.last_hurt > 1.0:
				player.hurt(8, cp, "car")
				Sfx.play("horn", player.global_position + Vector3(0, 1, 0), 1.0)

func _process(dt: float) -> void:
	if booting:
		return
	var me: Vector3 = truck.global_position if player.in_vehicle else player.global_position
	if not Game.started:
		cam.update_title(dt)
		sky.update(Game.S.clock, Vector3.ZERO, 0.0, dt)
		return
	cam.update(dt)
	var dread: float = missions.dread_at(me.x, me.z)
	dread_s = U.damp(dread_s, dread, 1.2, dt)
	var night := sky.update(Game.S.clock, me, dread_s, dt)
	Sfx.update(dt, {"night": night, "dread": dread_s, "underground": player.in_pit(), "danger": creatures.danger, "pos": me})
	hud.update(dt)

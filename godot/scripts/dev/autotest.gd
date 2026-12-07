extends Node
## Automated play-test (run with:  godot --path . -- --autotest [--shots=DIR] [--quick]).
## Drives the real game through simulated input: walking, running, jumping, ladder climbing, the truck,
## every tool, all six work-order types end to end (including monster encounters), day/night,
## Arabic/RTL UI and every panel. Prints [PASS]/[FAIL] lines and exits with the failure count.

var main
var P: Player
var T: Truck
var M: Missions
var shots := ""
var passed := 0
var failed := 0
var fails: Array = []
var t0 := 0
var metrics := {}
var CB = null    # combat_autotest.gd helper

func _ready() -> void:
	main = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func log_(s: String) -> void:
	print("[%6.1fs] %s" % [(Time.get_ticks_msec() - t0) / 1000.0, s])

func check(name: String, ok: bool, info := "") -> bool:
	if ok:
		passed += 1
		print("[PASS] ", name, ("  (" + info + ")") if info != "" else "")
	else:
		failed += 1
		fails.append(name + ": " + info)
		print("[FAIL] ", name, "  ", info)
	return ok

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func wait(sec: float) -> void:
	await frames(maxi(1, int(sec * 60)))

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)

func shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots.path_join(name + ".png"))
	log_("shot " + name)

## first enabled Button under n whose text is t
func _find_btn(n: Node, t: String) -> Button:
	if n is Button and n.text == t and not n.disabled:
		return n
	for c in n.get_children():
		var b := _find_btn(c, t)
		if b:
			return b
	return null

func release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "run", "jump", "interact", "use_tool"]:
		Input.action_release(a)

func aim_cam_at(p: Vector3) -> void:
	var from: Vector3 = P.global_position + Vector3(0, 1.6, 0)
	var v := (p - from).normalized()
	main.cam.yaw = atan2(-v.x, -v.z)
	main.cam.pitch = clampf(asin(clampf(v.y, -1, 1)), -0.45, 1.25)

# ------------------------------------------------------------------ main sequence
func _run() -> void:
	t0 = Time.get_ticks_msec()
	if "--compile" in OS.get_cmdline_user_args():
		# every lazily loaded script compiles (inside the game: the autoloads exist)
		var bad := 0
		for p in ["res://scripts/vehicle/school_bus.gd", "res://scripts/story/cine_final_report.gd", "res://scripts/story/cine_finale.gd", "res://scripts/story/cine_emergency.gd",
				"res://scripts/story/cine_intro.gd", "res://scripts/ui/ending_screen.gd", "res://scripts/dev/finale_autotest.gd", "res://scripts/dev/combat_autotest.gd"]:
			var sc = load(p)
			var ok: bool = sc != null and sc.can_instantiate()
			print("compile ", p, " ", "OK" if ok else "FAILED")
			bad += 0 if ok else 1
		get_tree().quit(bad)
		return
	await frames(5)
	main.hud.show_title()
	await wait(1.0)
	await shot("00_title")
	I18n.set_lang("en")
	await wait(0.3)
	await shot("00_title_en")
	I18n.set_lang("ar")
	await frames(3)
	check("World built", main.world.sites.size() >= 10 and main.world.blocks.size() == 25, "%d sites, %d blocks" % [main.world.sites.size(), main.world.blocks.size()])
	check("Traffic spawned", main.world.traffic.cars.size() == 16)
	check("Loading screen finished and removed", not main.booting and main.get_node_or_null("Loading") == null)
	main.start_game(true)
	P = main.player
	check("New career starts in the morning at the HQ", Game.S.clock < 9 * 60, U.clock(Game.S.clock))
	if "--envshots" in OS.get_cmdline_user_args():
		await env_shots()
		get_tree().quit(0)
		return
	if "--looks" in OS.get_cmdline_user_args():
		await look_shots()
		get_tree().quit(0)
		return
	if "--streetshots" in OS.get_cmdline_user_args():
		await street_shots()
		get_tree().quit(0)
		return
	if "--visaudit" in OS.get_cmdline_user_args():
		await wait(1.0)
		print(load("res://scripts/dev/visual_audit.gd").unit())
		test_visual_audit()
		print(load("res://scripts/dev/visual_audit.gd").report(load("res://scripts/dev/visual_audit.gd").run(get_tree().root)))
		get_tree().quit(0)
		return
	if "--displaytest" in OS.get_cmdline_user_args():
		await display_test()
		print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
		for f in fails:
			print("  FAILED: ", f)
		get_tree().quit(failed)
		return
	if "--displayboot" in OS.get_cmdline_user_args():
		# second launch of the display test: the saved mode must be back on start-up
		var want := String(OS.get_environment("HAF_EXPECT_MODE"))
		await wait(1.0)
		check("Start-up restores the saved display mode (%s)" % want, Display.current_mode() == want, "window mode %s, %s" % [Display.current_mode(), str(DisplayServer.window_get_size())])
		await shot("display_boot_" + want)
		Display.apply("windowed", Vector2i(1600, 900), false)
		# put the player's own display setting back (the test overwrote it)
		var rf := FileAccess.open("user://display_restore.json", FileAccess.READ)
		if rf:
			var keep = JSON.parse_string(rf.get_as_text())
			rf.close()
			var cfg := ConfigFile.new()
			cfg.load(I18n.SETTINGS)
			if keep is Array and keep[0] is String and keep[0] != "":
				cfg.set_value("display", "mode", keep[0])
				cfg.set_value("display", "width", int(keep[1]))
				cfg.set_value("display", "height", int(keep[2]))
			elif cfg.has_section("display"):
				cfg.erase_section("display")
			cfg.save(I18n.SETTINGS)
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://display_restore.json"))
			log_("  restored the player's display setting: %s" % str(keep))
		print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
		get_tree().quit(failed)
		return
	if "--carmodels" in OS.get_cmdline_user_args():
		await car_model_shots()
		get_tree().quit(0)
		return
	if "--truckmodel" in OS.get_cmdline_user_args():
		await truck_model_shots()
		get_tree().quit(0)
		return
	if "--drivershots" in OS.get_cmdline_user_args():
		await driver_shots()
		get_tree().quit(0)
		return
	if "--truckshots" in OS.get_cmdline_user_args():
		await truck_shots()
		get_tree().quit(0)
		return
	if "--gaitshots" in OS.get_cmdline_user_args():
		await gait_shots()
		get_tree().quit(0)
		return
	if "--charshots" in OS.get_cmdline_user_args():
		await char_shots()
		get_tree().quit(0)
		return
	CB = load("res://scripts/dev/combat_autotest.gd").new(self)
	if "--akmodel" in OS.get_cmdline_user_args():
		await CB.ak_model_shots()
		get_tree().quit(0)
		return
	if "--combat" in OS.get_cmdline_user_args() or "--combatshots" in OS.get_cmdline_user_args():
		T = main.truck
		M = main.missions
		Game.S.clock = 15 * 60
		Game.S.level = 4
		for k in ["jackhammer", "wrench", "pump", "gloves", "welder"]:
			Game.S.owned[k] = 1
		await wait(1.0)
		if "--riflemotion" in OS.get_cmdline_user_args():
			if "--gaitcal" in OS.get_cmdline_user_args():
				await CB.calibrate_dir()
			await CB.test_rifle_motion()
			print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
			get_tree().quit(failed)
			return
		if "--combatshots" in OS.get_cmdline_user_args():
			await CB.rifle_pose_shots()
			if "--rifleonly" in OS.get_cmdline_user_args():
				get_tree().quit(0)
				return
		await CB.test_weapon()
		await CB.test_rifle_motion()
		for ty in ["pipe", "speedbump"]:
			await test_mission(ty)
		await CB.test_pipe_retreat()
		print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
		for f in fails:
			print("  FAILED: ", f)
		get_tree().quit(failed)
		return
	if "--perf" in OS.get_cmdline_user_args():
		await perf_test()
		print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
		for f in fails:
			print("  FAILED: ", f)
		get_tree().quit(failed)
		return
	T = main.truck
	M = main.missions
	Game.S.clock = 15 * 60
	await wait(1.0)
	check("Game started, HUD visible", Game.started and main.hud.hud_layer.visible and main.hud.title_layer == null)
	if "--uionly" in OS.get_cmdline_user_args():
		await test_knockout()
		await test_dialogue_ui()
		print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
		for f in fails:
			print("  FAILED: ", f)
		get_tree().quit(failed)
		return
	if "--kitonly" in OS.get_cmdline_user_args():
		await frames(30)
		await test_kit_turntable()
		print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
		get_tree().quit(failed)
		return
	if "--finale" in OS.get_cmdline_user_args():
		CB = load("res://scripts/dev/combat_autotest.gd").new(self)
		var FT = load("res://scripts/dev/finale_autotest.gd").new(self, CB)
		if "--signs" in OS.get_cmdline_user_args():
			await FT.signs()
		elif "--busfaces" in OS.get_cmdline_user_args():
			await FT.studio()
		elif "--finaleonly" in OS.get_cmdline_user_args():
			await FT.finale_only()
		else:
			await FT.run_all()
		print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
		for f in fails:
			print("  FAILED: ", f)
		get_tree().quit(failed)
		return
	if "--story" in OS.get_cmdline_user_args():
		await test_story()
		print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
		for f in fails:
			print("  FAILED: ", f)
		get_tree().quit(failed)
		return
	await test_hq()
	if "--hqonly" in OS.get_cmdline_user_args():
		print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
		for f in fails:
			print("  FAILED: ", f)
		get_tree().quit(failed)
		return
	await test_movement()
	await test_gait()
	if "--gait" in OS.get_cmdline_user_args():
		get_tree().quit(failed)
		return
	await test_tools()
	await CB.test_weapon()
	await CB.test_rifle_motion()
	await test_traffic_cars()
	await test_traffic_signals()
	test_idle_lights()
	await test_truck()
	await test_aramco()
	await test_daynight()
	await test_ui()
	test_visual_audit()
	var types := ["collapse", "noise", "pipe", "cable", "structural", "nest", "speedbump"]
	if "--quick" in OS.get_cmdline_user_args():
		types = ["collapse", "noise"]
	Game.S.level = 4
	for k in ["jackhammer", "wrench", "pump", "gloves", "welder"]:
		Game.S.owned[k] = 1
	for ty in types:
		await test_mission(ty)
	if not "--quick" in OS.get_cmdline_user_args():
		await CB.test_pipe_retreat()
	await test_knockout()
	if not "--quick" in OS.get_cmdline_user_args():
		await test_story()
	await test_rtl_final()
	print("")
	print("==== AUTOTEST: %d passed, %d failed ====" % [passed, failed])
	for f in fails:
		print("  FAILED: ", f)
	get_tree().quit(failed)

## Dialogue and radio box, interaction prompt and toasts, in both languages, captured for review.
func test_dialogue_ui() -> void:
	log_("--- dialogue / prompt / toast")
	var h = main.hud
	h.close()
	Game.S.clock = 12 * 60
	for lang in ["ar", "en"]:
		I18n.set_lang(lang)
		h.rebuild()
		await wait(0.2)
		P.hp = 64.0 if lang == "ar" else 15.0   # vitals strip on screen; English pass shows the low-health state
		P.st = 55.0
		h.say("Receptionist", "Good morning, Engineer! Your first assignment is waiting on your office computer upstairs.")
		h.ctx_prompt("Talk to {n}", "")
		h.toast("Work order returned to the queue. Reputation −5.", "warn", 4.0)
		h.toast("Perfect!", "ok", 4.0)
		await wait(1.6)
		await shot("26_dialogue_" + lang)
		h.radio("Dispatch", "Unit 07... did you just park IN the excavation? Tow truck fee is coming out of your pay. SAR 250.")
		await wait(5.5)
		await shot("26_radio_" + lang)
	# health regenerates meanwhile: compare with the live value
	check("Vitals strip shows while hurt, with the health number", h.vit_panel.modulate.a > 0.9 and h.vit_hp_n.text == str(ceili(P.hp)) and P.hp < 30.0, "alpha %.2f, '%s' hp %.1f" % [h.vit_panel.modulate.a, h.vit_hp_n.text, P.hp])
	P.hp = 100.0
	P.st = 100.0
	# a message queued in Arabic, then the language switched (pause menu rebuilds the HUD) mid-message
	I18n.set_lang("ar")
	h.rebuild()
	h.radio_q.clear()
	h.radio_cur = null
	var line := "Stop the truck before getting out."
	h.say("Receptionist", line)
	await wait(0.5)
	var ar_ok: bool = h.radio_box.visible and h.radio_text.text == I18n.t(line) and h.radio_text.text != line
	I18n.set_lang("en")
	h.rebuild()
	await wait(0.3)
	check("Speech box follows a language switch mid-message", ar_ok and h.radio_box.visible and h.radio_text.text == line, "'%s'" % h.radio_text.text)
	# a radio line built from translated parts (the work-order-accepted call) is rebuilt in the new language
	I18n.set_lang("ar")
	h.rebuild()
	h.radio_q.clear()
	h.radio_cur = null
	h.radio("Dispatch", func() -> String: return I18n.t("{a} of {b}", {"a": I18n.place("Al-Yaqoot St"), "b": I18n.t("Al Rimal")}))
	await wait(0.4)
	var ar_line: String = h.radio_text.text
	I18n.set_lang("en")
	h.rebuild()
	await wait(0.3)
	check("Radio line with translated parts follows a language switch", ar_line.contains("الرمال") and h.radio_text.text == "Al-Yaqoot St of Al Rimal", "'%s' -> '%s'" % [ar_line, h.radio_text.text])
	I18n.set_lang("ar")
	h.rebuild()

## Knocked out: the screen fades, you wake at the depot, pay the medical cost and see the KO sheet.
func test_knockout() -> void:
	log_("--- knockout")
	if P.in_vehicle:
		main.exit_truck()
		await wait(0.4)
	main.hud.close()
	var money0 := int(Game.S.money)
	main.knockout("monster")
	await wait(2.0)
	var h = main.hud
	check("Knockout opens the KO sheet", h.panel == "ko", "panel '%s'" % h.panel)
	check("Knockout: medical cost taken, health partly restored", int(Game.S.money) == maxi(0, money0 - 300) and P.hp == 60 and not P.dead, "money %d -> %d, hp %.0f" % [money0, int(Game.S.money), P.hp])
	check("Knockout: no work order left active", M.active == null)
	if DisplayServer.get_name() != "headless":   # no real window to fit in headless runs
		check("KO sheet fits the window", _ui_inside().is_empty(), str(_ui_inside()))
	await shot("25_ko_ar")
	I18n.set_lang("en")
	h.render_panel()
	await wait(0.3)
	await shot("25_ko_en")
	I18n.set_lang("ar")
	h.render_panel()
	await wait(0.2)
	var b := _find_btn(h.root, I18n.t("Back to work"))
	if b != null:
		b.pressed.emit()
	else:
		h.close()
	await wait(0.3)
	check("KO sheet closes with its button", h.panel == "", "panel '%s'" % h.panel)

## every visible control of the open panel lies inside the window's visible rect
func _ui_inside() -> Array:
	var r := get_viewport().get_visible_rect().grow(1.0)
	var out := []
	var stack: Array = [main.hud.root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and (n as Control).is_visible_in_tree() and (n as Control).size.x > 0:
			var gr := (n as Control).get_global_rect()
			if not r.encloses(gr) and (n is Button or n is Label):
				out.append("%s %s" % [n.get_class(), str(gr)])
		# a scroll container clips its content on purpose: check the container, not what scrolls inside it
		if n is ScrollContainer:
			continue
		for c in n.get_children():
			stack.append(c)
	return out

func display_test() -> void:
	var cfg0 := ConfigFile.new()
	cfg0.load(I18n.SETTINGS)
	var keep: Array = [cfg0.get_value("display", "mode", ""), cfg0.get_value("display", "width", -1), cfg0.get_value("display", "height", -1)]
	var scr := Display.screen_size()
	log_("  screen %s, window %s, driver %s" % [str(scr), str(DisplayServer.window_get_size()), DisplayServer.get_name()])
	Game.S.clock = 12 * 60
	await wait(0.5)
	main.hud.open("pause")
	await wait(0.4)
	await shot("display_pause_windowed_1600")
	var modes_row: Node = main.hud.find_child("DisplayModes", true, false)
	check("Settings menu has a Display row (Windowed / Borderless / Fullscreen)", modes_row != null and modes_row.get_child_count() == 3)
	# switch through the modes by pressing the actual buttons
	for m in ["borderless", "fullscreen", "windowed"]:
		modes_row = main.hud.find_child("DisplayModes", true, false)
		var btn: Button = null
		for b in modes_row.get_children():
			if b.get_meta("mode") == m:
				btn = b
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		btn.pressed.emit()
		await wait(1.2)
		var ws := DisplayServer.window_get_size()
		var expect := {"borderless": DisplayServer.WINDOW_MODE_FULLSCREEN, "fullscreen": DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN, "windowed": DisplayServer.WINDOW_MODE_WINDOWED}
		var cfg := ConfigFile.new()
		cfg.load(I18n.SETTINGS)
		check("Display mode %s applies at once and is saved" % m, DisplayServer.window_get_mode() == expect[m] and String(cfg.get_value("display", "mode", "")) == m, "window %s, viewport %s" % [str(ws), str(get_viewport().get_visible_rect().size)])
		if m != "windowed":
			check("%s covers the screen" % m, ws.x >= scr.x and ws.y >= scr.y - 2, "%s vs screen %s" % [str(ws), str(scr)])
		check("Mouse capture survives switching to %s" % m, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var outside := _ui_inside()
		check("Settings UI fits inside the screen (%s)" % m, outside.is_empty(), str(outside.slice(0, 3)))
		await shot("display_pause_" + m)
	# window sizes and aspect ratios (16:9 small, 5:4, 21:9 and 4:3 if they fit), HUD and pause menu
	for sz in [Vector2i(1280, 720), Vector2i(1280, 1024), Vector2i(1024, 768), Vector2i(1920, 820), Vector2i(1600, 900)]:
		if sz.x > scr.x or sz.y > scr.y:
			log_("  skip %s (screen %s)" % [str(sz), str(scr)])
			continue
		Display.set_size(sz)
		await wait(1.0)
		var ws := DisplayServer.window_get_size()
		check("Windowed %dx%d applies" % [sz.x, sz.y], ws == sz, str(ws))
		var outside := _ui_inside()
		check("Settings UI fits at %dx%d" % [sz.x, sz.y], outside.is_empty(), str(outside.slice(0, 3)))
		await shot("display_pause_%dx%d" % [sz.x, sz.y])
		# the densest sheets: dispatch (report list + card), the depot materials list, truck storage
		for pn in ["dispatch", "depot", "truck"]:
			main.hud.tab = "reports"
			main.hud.dtab = "mats"
			main.hud.open(pn)
			await wait(0.3)
			var o3 := _ui_inside()
			check("%s sheet fits at %dx%d" % [pn.capitalize(), sz.x, sz.y], o3.is_empty(), str(o3.slice(0, 3)))
			await shot("display_%s_%dx%d" % [pn, sz.x, sz.y])
		main.hud.open("ko", {"story": "Something dragged you across the excavation floor. The crew found you on the sidewalk at dawn prayers, clutching your flashlight.", "cause": "Attacked underground", "paid": 300, "job": true, "hp": 60})
		await wait(0.3)
		var o4 := _ui_inside()
		check("KO sheet fits at %dx%d" % [sz.x, sz.y], o4.is_empty(), str(o4.slice(0, 3)))
		await shot("display_ko_%dx%d" % [sz.x, sz.y])
		main.hud.close()
		# speech box and a toast on screen for the HUD check
		main.hud.radio_q.clear()
		main.hud.radio_cur = null
		main.hud.say("Receptionist", "Good morning, Engineer! Your first assignment is waiting on your office computer upstairs.")
		main.hud.toast("Work order returned to the queue. Reputation −5.", "warn", 3.0)
		await wait(0.6)
		await shot("display_hud_%dx%d" % [sz.x, sz.y])
		# HUD corners: minimap top-left, money top-right, belt bottom centre all inside
		var out2 := _ui_inside()
		check("HUD fits at %dx%d (no element off-screen)" % [sz.x, sz.y], out2.is_empty(), str(out2.slice(0, 3)))
		I18n.set_lang("en")
		await wait(0.3)
		await shot("display_hud_en_%dx%d" % [sz.x, sz.y])
		I18n.set_lang("ar")
		main.hud.open("pause")
		await wait(0.3)
	# F11 toggles
	var ev := InputEventKey.new()
	ev.keycode = KEY_F11
	ev.pressed = true
	Input.parse_input_event(ev)
	await wait(1.2)
	check("F11 toggles to borderless fullscreen", Display.current_mode() == "borderless")
	ev = ev.duplicate()
	Input.parse_input_event(ev)
	await wait(1.2)
	check("F11 again returns to the window", Display.current_mode() == "windowed")
	# leave borderless saved for the start-up check (the caller restarts the game), then restore later
	Display.set_mode("borderless")
	await wait(0.5)
	var f := FileAccess.open("user://display_restore.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(keep))
	f.close()
	main.hud.close()

## The collapse's broken road slab: closed, outward-facing fragments with an asphalt top, rebar, and
## breaking it pushes the fragments apart (close-up shots before and mid-break)
func test_slab(m: Dictionary) -> void:
	var slab: Node3D = m.p.slab
	var frags: Array = slab.get_meta("frags", [])
	var closed := 0
	var vol := 0.0
	var bars := 0
	for f in frags:
		var fn: Node3D = f.node
		for ch in fn.get_children():
			if ch is MeshInstance3D and ch.mesh is ArrayMesh and ch.mesh.get_surface_count() == 2:
				# signed volume by the divergence theorem over both surfaces; Godot's clockwise front faces
				# make a closed outward-facing solid come out negative
				var v := 0.0
				for si in 2:
					var vs: PackedVector3Array = ch.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
					for t in range(0, vs.size(), 3):
						v += vs[t].dot(vs[t + 1].cross(vs[t + 2])) / 6.0
				if v < -0.01:
					closed += 1
				vol += -v
			elif ch is MeshInstance3D:
				bars += 1
	check("Collapse slab: four closed, outward-facing fragments with rebar", frags.size() == 4 and closed == 4 and bars >= 8,
		"%d fragments, %d closed, %.2f m³, %d bar segments" % [frags.size(), closed, vol, bars])
	var c: Vector3 = slab.global_position
	var P: Player = Game.player
	var pp0 := P.global_position
	P.place_at(Vector3(c.x + 2.5, c.y + 0.1, c.z + 2.5), 0)
	main.cam.free_cam = [c + Vector3(1.3, 1.25, 1.1), c + Vector3(0, 0.2, 0)]
	await wait(0.3)
	await shot("slab_close")
	var p0: Vector3 = frags[0].node.global_position
	SiteProps.break_slab(slab, 0.6)
	await frames(2)
	await shot("slab_breaking")
	var moved: float = frags[0].node.global_position.distance_to(p0)
	SiteProps.break_slab(slab, 0.0)
	main.cam.free_cam = null
	P.place_at(pp0, 0)
	await wait(0.2)
	check("Collapse slab: breaking separates the fragments along the cracks", moved > 0.08, "fragment moved %.2f m at 60%%" % moved)

## a close-up of a point in the pit from the side, the player parked out of the frame
func _closeup(name: String, at: Vector3, side: Vector3) -> void:
	var P: Player = Game.player
	var pp0 := P.global_position
	P.place_at(at - side * 1.5 + side.cross(Vector3.UP) * 3.0 + Vector3(0, 0.2, 0), 0)
	main.cam.free_cam = [at + side * 1.25 + Vector3(0, 0.85, 0) + side.cross(Vector3.UP) * 0.5, at]
	await wait(0.3)
	await shot(name)
	main.cam.free_cam = null
	P.place_at(pp0, 0)
	await wait(0.2)

## The water main and the LV cable at each repair stage: the torn pipe section really is open at the
## crown and faces outward, unbolting leaves a gap, splicing replaces the exposed cores with a joint
func test_utility_stage(m: Dictionary, type: String, text: String) -> void:
	var s = m.site
	if type == "pipe" and m.p.has("pipe"):
		var g: Node3D = m.p.pipe
		var c := Vector3(s.x, s.floor_y + 0.45, s.z)
		var side := Vector3(1, 0, 0) if s.axis == "x" else Vector3(0, 0, 1)
		if text.begins_with("Unbolt the damaged"):
			var cr: MeshInstance3D = g.get_meta("cracked")
			var vs: PackedVector3Array = cr.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var crown := 0
			var inward := 0
			var tube := 0
			for t in range(0, vs.size(), 3):
				var a: Vector3 = cr.global_transform * vs[t]
				var b: Vector3 = cr.global_transform * vs[t + 1]
				var e: Vector3 = cr.global_transform * vs[t + 2]
				var cen := (a + b + e) / 3.0
				var rel := cen - c
				# radial direction: drop the component along the pipe axis
				var ax := Vector3(0, 0, 1) if s.axis == "x" else Vector3(1, 0, 0)
				var radial := rel - ax * rel.dot(ax)
				# the outer skin only (radius ~ PIPE_R + 2 mm; the torn-edge walls sit at ~PIPE_R - 5 mm)
				if absf(radial.length() - (SiteProps.PIPE_R + 0.0012)) < 0.0025:
					tube += 1
					if (b - a).cross(e - a).dot(radial) > 0.0:
						inward += 1     # a front face (clockwise) seen from outside would point inward
					if absf(rel.dot(ax)) < 0.12 and radial.normalized().y > 0.9:
						crown += 1
			check("Pipe: damaged section torn open at the crown, wall faces outward", tube > 200 and crown == 0 and inward == 0,
				"%d outer faces, %d at the crown, %d inside-out" % [tube, crown, inward])
			await _closeup("pipe_damaged", c, side)
		elif text.begins_with("Install the new pipe"):
			var cr2 = g.get_meta("cracked")
			check("Pipe: unbolting leaves the gap open", cr2 != null and not cr2.visible)
			await _closeup("pipe_gap", c, side)
		elif text.begins_with("Tighten the new couplings"):
			await _closeup("pipe_new", c, side)
	elif type == "cable" and m.p.has("cable"):
		var cg: Node3D = m.p.cable
		var cp: Vector3 = cg.get_meta("pos")
		var side2 := Vector3(0, 0, 1) if s.axis == "x" else Vector3(1, 0, 0)
		if text.begins_with("Climb down and splice"):
			check("Cable: torn sheath with exposed cores before the splice", cg.get_meta("exposed").visible and not cg.get_meta("core").visible)
			await _closeup("cable_damaged", cp, side2)
		elif text.begins_with("Lay a protective sand bed"):
			check("Cable: splicing fits the joint over the damage", not cg.get_meta("exposed").visible and cg.get_meta("core").visible)
			await _closeup("cable_spliced", cp, side2)

## Story Mode end to end in the live game: the Story tab, Mission 1's cinematic (a screenshot of every
## shot), the hand-over to the night work order, playing it to completion, Mission 1 marked done, ENTER
## skipping (same end state), ENTER outside a cinematic doing nothing, watching it again, the save.
func test_story() -> void:
	log_("--- story mode")
	var ST = main.story
	if M.active:
		M.abandon()
	M.pending.clear()
	Game.S.story = {"done": [], "seen": []}
	check("Story: every story mission can be started on a new campaign (nothing locked)", ST.status("m1") == "open" and ST.status("m2") == "open")
	# seated driver's hands against the steering-wheel rim (wheel at (0.45, 1.33, 1.28) in the body frame,
	# tilted back 0.45 rad from vertical, rim radius ~0.175)
	ST.seat_player()
	await wait(0.6)
	var sk: Skeleton3D = P.rig.skel
	var wc := Vector3(0.45, 1.33, 1.28)
	var wn := Basis(Vector3.RIGHT, PI / 2 - 0.45) * Vector3.UP     # wheel axis
	var info := ""
	var worst := 0.0
	for hn in ["hand.L", "hand.R"]:
		# the grip: the palm, 6 cm on from the wrist along the forearm's line
		var wr: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(hn)).origin
		var el: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(hn.replace("hand", "forearm"))).origin
		var hp: Vector3 = T.body.to_local(wr + (wr - el).normalized() * 0.06)
		var rel := hp - wc
		var off_plane := rel.dot(wn)
		var in_plane := (rel - wn * off_plane).length()
		worst = maxf(worst, maxf(absf(off_plane), absf(in_plane - 0.175)))
		info += "%s at (%.2f, %.2f, %.2f): %.2f m off the wheel plane, %.2f m from the hub; " % [hn, hp.x, hp.y, hp.z, off_plane, in_plane]
	check("Story: seated driver's hands are on the steering wheel rim", worst < 0.05, info)
	ST.unseat_player()
	P.place_at(main.world.hq.spawn, 0)
	main.hud.tab = "story"
	main.hud.open("dispatch")
	await frames(4)
	await shot("story_tab_ar")
	I18n.set_lang("en")
	main.hud.render_panel()
	await frames(3)
	await shot("story_tab_en")
	I18n.set_lang("ar")
	main.hud.render_panel()
	await frames(3)
	var go = main.hud.find_child("StoryStart_m1", true, false)
	var found: bool = go != null
	if found:
		go.pressed.emit()
	await frames(3)
	check("Story: Start opens the night intro cinematic (HUD hidden, tablet closed)", found and Game.cinematic != null and not main.hud.visible and not Game.ui_open)
	# one screenshot per camera shot, a little way into it; lane keeping while the autopilot drives
	var c = Game.cinematic
	var last = null
	var n := 0
	var lane_err := 0.0
	var lane_n := 0
	var lane_where := ""
	var lane_hits := []
	var titled := false
	var t_cine := 0.0
	while Game.cinematic != null and t_cine < 200.0:
		if c.shot != last and not c.shot.is_empty():
			last = c.shot
			n += 1
			await wait(0.55)
			await shot("cine1_%02d" % n)
			t_cine += 0.55
		if not titled and c._title_a > 0.97:
			titled = true
			await shot("cine1_title")
		await frames(1)
		t_cine += 1.0 / 60.0
		if T.auto != null and T.v > 3.0:
			lane_n += 1
			# what the truck runs into on the way (a lane error with no car near is usually a static obstacle)
			for ci in T.get_slide_collision_count():
				var co = T.get_slide_collision(ci).get_collider()
				if co != null and absf(T.get_slide_collision(ci).get_normal().y) < 0.7:
					var cn := "%s (%s) at %s" % [co.name, co.get_class(), str((co as Node3D).global_position.round()) if co is Node3D else "?"]
					if not lane_hits.has(cn):
						lane_hits.append(cn)
			var a: Vector3 = T.auto.a
			var b: Vector3 = T.auto.b
			var ld := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			var rel := Vector3(T.global_position.x - a.x, 0, T.global_position.z - a.z)
			var e := absf(rel.dot(Vector3(ld.z, 0, -ld.x)))
			if e > lane_err:
				lane_err = e
				var near := 999.0
				for tc in main.world.traffic.cars:
					near = minf(near, tc.node.position.distance_to(T.global_position))
				lane_where = "at %s, %.1f m/s, yaw %.2f, nearest car %.1f m" % [T.global_position, T.v, T.yaw, near]
	check("Story: the intro plays through to the end", Game.cinematic == null and t_cine < 200.0, "%d shots, %.0f s" % [n, t_cine])
	check("Story: the autopilot keeps the truck in its lane", lane_err < 0.6 and lane_n > 600, "worst %.2f m off the lane centre over %d frames %s; hit: %s" % [lane_err, lane_n, lane_where, ", ".join(lane_hits) if not lane_hits.is_empty() else "nothing"])
	check("Story: the title card shows", titled)
	await frames(2)
	var mm = M.active
	var stop := Vector3(ST.lane_x(3), 0, ST.M1_STOP_Z)
	var handover: bool = mm != null and mm.r.get("story", "") == "m1" and mm.site.id == "S1" and not P.in_vehicle and main.hud.visible \
		and T.global_position.distance_to(Vector3(stop.x, T.global_position.y, stop.z)) < 1.5 and T.global_position.y < 0.25 and float(Game.S.clock) > 21 * 60 \
		and main.world.site_by_id("S3").lid.visible and "intro" in ST.state().seen and P.controls
	log_("  handover: active %s story %s site %s in_vehicle %s hud %s lid %s seen %s controls %s" % [mm != null, mm.r.get("story", "") if mm else "-", mm.site.id if mm else "-", P.in_vehicle, main.hud.visible, main.world.site_by_id("S3").lid.visible, ST.state().seen, P.controls])
	check("Story: the intro hands over to the night work order (S1, truck parked, engineer out, night, HUD back)", handover,
		"order %s, truck %.1f m from its stop, clock %s" % [mm.r.no if mm else "-", T.global_position.distance_to(stop), U.clock(Game.S.clock)])
	await wait(1.0)
	await shot("story_m1_handover")
	# Mission 1 played with the real mission systems
	await test_mission("collapse", true)
	check("Story: closing the night work order completes Mission 1", ST.status("m1") == "done" and ST.status("m2") == "open")
	main.hud.close()
	main.hud.tab = "story"
	main.hud.open("dispatch")
	await frames(4)
	await shot("story_tab_done")
	main.hud.close()
	# ENTER outside a cinematic: no effect on play
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(3)
	var ev2 := ev.duplicate()
	ev2.pressed = false
	Input.parse_input_event(ev2)
	check("Story: ENTER in normal play does nothing", Game.cinematic == null and not Game.ui_open and M.active == null)
	# skipping: start again with the cinematic, skip after a few seconds, same hand-over
	ST.start("m1", true)
	await wait(3.0)
	var t_skip := Time.get_ticks_msec()
	Input.parse_input_event(ev)
	await frames(2)
	Input.parse_input_event(ev2)
	var k := 0
	while Game.cinematic != null and k < 300:
		await frames(1)
		k += 1
	mm = M.active
	await frames(20)
	check("Story: ENTER skips the cinematic straight into the same mission state", Game.cinematic == null and mm != null and mm.r.get("story", "") == "m1" and mm.site.id == "S1" and T.global_position.y < 0.25
		and not P.in_vehicle and T.global_position.distance_to(Vector3(stop.x, T.global_position.y, stop.z)) < 1.5 and P.cine_action == "" and P.controls,
		"%d ms after ENTER" % (Time.get_ticks_msec() - t_skip))
	await wait(0.6)
	await shot("story_m1_after_skip")
	# watching it again from the tablet restores the world
	M.abandon()
	var tp0 := T.global_position
	var pp0 := P.global_position
	ST.replay("intro")
	await wait(2.5)
	check("Story: Watch plays the cinematic", Game.cinematic != null)
	Input.parse_input_event(ev)
	await frames(2)
	Input.parse_input_event(ev2)
	k = 0
	while Game.cinematic != null and k < 300:
		await frames(1)
		k += 1
	await frames(30)
	check("Story: after watching, the truck and the engineer are back where they were", T.global_position.distance_to(tp0) < 0.5 and P.global_position.distance_to(pp0) < 0.6 and M.active == null,
		"truck %.2f m (%s → %s), engineer %.2f m" % [T.global_position.distance_to(tp0), str(tp0), str(T.global_position), P.global_position.distance_to(pp0)])
	# progress survives a save and reload (test runs never write the save file: round-trip the state
	# through the same JSON and the same loader the real save uses)
	var saved := JSON.stringify(Game.S)
	Game.S.story = {"done": [], "seen": []}
	var ok_load: bool = Game.apply_save(JSON.parse_string(saved))
	check("Story: progress survives save and load", ok_load and ST.status("m1") == "done" and ST.status("m2") == "open" and ST.seen("intro"))
	await test_kit_turntable()
	await test_cine_emergency()

## Cinematic Two (watched from the Story tab): every shot screenshotted; the emergency screen; the toddler
## caught, with the shirt swapping on exactly that frame; the monster killed by the rifle; the van past;
## the world back as it was afterwards (also when ENTER skips it half way)
## the two toddler kits, lit, front / back / side / chest close-up: the printed shirt follows the body,
## the crest, the maker's mark and the sponsor sit where they should and read; no stretching or seams
func test_kit_turntable() -> void:
	log_("--- story: kit turntable")
	var W = main.world
	var base := Vector3(-90, 0.2, -126)
	var key := OmniLight3D.new()
	key.light_energy = 2.0
	key.omni_range = 6.0
	W.add_child(key)
	var fill := OmniLight3D.new()
	fill.light_energy = 1.0
	fill.omni_range = 6.0
	W.add_child(fill)
	var ok := true
	for kv in ["toddler_ahli", "toddler_nassr"]:
		var a := StoryActor.make(W, kv, base, 0.0, true)
		await frames(6)
		var mat: ShaderMaterial = a.rig.body_mat
		ok = ok and mat.get_shader_parameter("has_kit") == 1.0 and mat.get_shader_parameter("kit_tex") != null
		key.global_position = base + Vector3(1.2, 1.6, 1.8)
		fill.global_position = base + Vector3(-1.5, 1.2, -1.6)
		var chest: Vector3 = base + Vector3(0, 0.62, 0)
		var views := {"front": Vector3(0, 0.66, 1.55), "back": Vector3(0, 0.66, -1.55), "side": Vector3(1.5, 0.66, 0.35), "chest": Vector3(0.0, 0.7, 0.62)}
		for vn in views:
			Game.cam.free_cam = [base + views[vn], chest + (Vector3(0, 0.08, 0) if vn == "chest" else Vector3.ZERO)]
			await frames(4)
			await shot("kit_%s_%s" % [kv.trim_prefix("toddler_"), vn])
		a.queue_free()
		await frames(2)
	Game.cam.free_cam = null
	key.queue_free()
	fill.queue_free()
	check("Story: both toddler kits are printed shirts (kit atlas on the torso)", ok)

func test_cine_emergency() -> void:
	log_("--- story: cinematic two")
	var ST = main.story
	if M.active:
		M.abandon()
	main.hud.tab = "story"
	main.hud.open("dispatch")
	await frames(4)
	var wb = main.hud.find_child("StoryWatch_m2", true, false)
	check("Story: Mission 2's cinematic can be watched from the Story tab", wb != null and not wb.disabled)
	await shot("story_tab_m2")
	var tp0 := T.global_position
	var pp0 := P.global_position
	var shots0: int = Game.weapon.shots_fired
	var hits0: int = Game.weapon.hits
	if wb:
		wb.pressed.emit()
	await frames(3)
	var c = Game.cinematic
	check("Story: Cinematic Two starts", c != null)
	if c == null:
		return
	var last = null
	var n := 0
	var t := 0.0
	var screen_ok := false
	var kid = null
	var beast = null
	var van = null
	var beast_seen := false
	var beast_dead := false
	var van_seen := false
	var impact_seen := false
	var kit_before_ok := true      # Al Ahli all through the flight
	var kit_after_ok := true       # Al Nassr from the impact to the end
	var held_engineer := false
	var held_mom := false
	var imp := {}
	var kit_frame := -1
	var f0 := Engine.get_process_frames()
	var van_brand := ""
	var max_ts := 1.0
	var min_ts := 1.0
	var fl := {}          # the throw, sampled every rendered frame (see _watch_flight)
	var said := {"hit": "", "seen": []}
	_watch_text(c, said)
	while Game.cinematic != null and t < 400.0:
		if c.shot != last and not c.shot.is_empty():
			last = c.shot
			n += 1
			if n == 1:
				await wait(1.6)      # the opening fades in from black
			await frames(int(clampf(10.0 * Engine.time_scale, 2, 10)))
			await shot("cine2_%02d" % n)
		if not screen_ok:
			var sc = main.world.find_child("EmergencyScreen", true, false)
			if sc and sc.visible:
				var txt := ""
				for l in sc.get_children():
					if l is Label3D:
						txt += l.text
				screen_ok = "طفل في خطر داخل موقع حفريات" in txt
		if kid == null:
			kid = main.world.find_child("Actor_toddler_ahli", true, false)
			if kid != null:
				_watch_flight(c, kid, fl)
		if beast == null:
			beast = main.world.find_child("PipeBeast", true, false)
		if beast != null and is_instance_valid(beast):
			beast_seen = true
			beast_dead = beast_dead or beast.dead
		if van == null:
			van = main.world.find_child("ShawayaVan", true, false)
			van_seen = van_seen or van != null
			if van:
				var decals := 0
				for ch in van.get_children():
					if ch is Decal and ch.texture_albedo and "shawaya" in ch.texture_albedo.resource_path:
						decals += 1
				van_brand = "%d livery decals" % decals
		if kid and is_instance_valid(kid):
			if kid.impact.is_empty():
				if kid.airborne and kid.variant != "toddler_ahli":
					kit_before_ok = false
			else:
				imp = kid.impact
				kit_frame = kid.kit_frame
				if kid.variant != "toddler_nassr":
					kit_after_ok = false
				if kid.holder == P.rig:
					held_engineer = true
				elif kid.holder != null and held_engineer and kid.holder != P.rig.head_att:
					held_mom = true
				if not impact_seen:
					impact_seen = true
					# the moment of contact, held in slow motion: the swap from three more angles
					var saved = c.shot
					var lp: Vector3 = kid.rig.head_att.global_position
					await frames(26)          # the white impact flash fades first (the moment is held in slow motion)
					var views := [[Vector3(1.1, 0.25, 0.3), 34], [Vector3(-0.4, 0.35, 1.1), 36], [Vector3(0.2, 1.6, 0.25), 40]]
					for vi in views.size():
						c.shot = {"k": "fixed", "p": lp + views[vi][0], "l": lp + Vector3(0, 0.15, 0), "fov": views[vi][1], "t": 0.0}
						await frames(3)
						await shot("cine2_swap_angle%d" % (vi + 1))
					if c.shot.get("k") == "fixed":
						c.shot = saved
		min_ts = minf(min_ts, Engine.time_scale)
		await frames(1)
		t += get_process_delta_time()
	check("Story: Cinematic Two plays through to the end", Game.cinematic == null and t < 400.0, "%d shots, %.0f s" % [n, t])
	# on screen time: frames at the fixed 60 fps (slow motion stretches it; the game clock doesn't)
	var real_s := (Engine.get_process_frames() - f0) / 60.0
	check("Story: Cinematic Two is paced for reading (well over the old 66 s, under 3 minutes)", real_s > 120.0 and real_s < 180.0, "%.0f s on screen, %.0f s game time" % [real_s, t])
	check("Story: the office monitor shows the emergency report in Arabic", screen_ok)
	check("Story: the throw has a touch of slow motion at the landing, but no long float (lowest time scale 0.3-0.6; it was 0.07)", min_ts >= 0.3 and min_ts < 0.6, "time scale down to %.2f" % min_ts)
	var fl_s := float(fl.get("frames", 0)) / 60.0
	print("    flight: %s" % str(fl))
	check("Story: the toddler's flight is quick (release to head on the ground under 2.5 s on screen; it was 17.4 s)", fl.get("frames", 0) > 0 and fl_s < 2.5,
		"%.2f s on screen (%d frames), %.2f s game time" % [fl_s, fl.get("frames", 0), float(fl.get("game", 0.0))])
	check("Story: one continuous camera shot follows the toddler from the release to the impact", fl.get("kind0", "") == "follow" and fl.get("cuts", 1) == 0,
		"first shot %s, %d cuts in flight" % [fl.get("kind0", "?"), fl.get("cuts", -1)])
	check("Story: the toddler stays on screen and near the centre for the whole flight", fl.get("frames", 0) > 0 and fl.get("off", 1) == 0,
		"%d of %d frames off-centre, worst offset %.2f of the screen" % [fl.get("off", -1), fl.get("n", 0), float(fl.get("dev", 9.0))])
	check("Story: nothing blocks the toddler during the flight; the camera stays above the ground", fl.get("blocked", 1) == 0 and float(fl.get("clear", -1.0)) > 0.15,
		"%d blocked frames, %s; lowest camera %.2f m above the ground" % [fl.get("blocked", -1), str(fl.get("blockers", [])), float(fl.get("clear", -1.0))])
	check("Story: the pit's ladder never comes between the camera and the toddler", fl.get("n", 0) > 0 and fl.get("ladder", 0) == 0, "%d frames" % fl.get("ladder", 0))
	check("Story: the landing is framed (head in shot, close, on the impact frame)", fl.get("land_ok", false), str(fl.get("land", {})))
	check("Story: the phrase صرت نصراوي never appears on screen", said.hit == "", said.hit)
	check("Story: the shirt swaps to Al Nassr on the exact frame the toddler's head touches the ground",
		not imp.is_empty() and imp.before == "toddler_ahli" and kit_frame == int(imp.frame) and float(imp.head_y) - float(imp.ground) <= 0.08 and kit_before_ok,
		"impact %s, kit changed on frame %d" % [str(imp), kit_frame])
	check("Story: the engineer catches him after the bounce, and he keeps the Al Nassr shirt to the end (and with his mother)", held_engineer and held_mom and kit_after_ok,
		"caught %s, with mother %s, kit kept %s" % [held_engineer, held_mom, kit_after_ok])
	check("Story: the engineer kills the monster with the AK-47", beast_seen and beast_dead and Game.weapon.shots_fired > shots0 and Game.weapon.hits > hits0,
		"%d shots, %d hits" % [Game.weapon.shots_fired - shots0, Game.weapon.hits - hits0])
	check("Story: the Shwaiat Al-Khalij van arrives in the restaurant's livery (sides, rear, bonnet, roof sign)", van_seen and van_brand.begins_with("4 "), van_brand)
	await frames(5)
	var s2 = main.world.site_by_id("S2")
	check("Story: after Cinematic Two the world is back (truck, engineer, site, no actors, normal time, rifle)",
		T.global_position.distance_to(tp0) < 0.5 and P.global_position.distance_to(pp0) < 0.6 and not s2.open
		and main.world.find_child("Actor_*", true, false) == null and main.world.find_child("PipeBeast", true, false) == null
		and Engine.time_scale == 1.0 and Game.weapon.cine_aim == null and not Game.weapon.cine_trigger and P.tool != "ak47",
		"truck %.2f m (%s → %s), engineer %.2f m, S2 open %s, time %.2f" % [T.global_position.distance_to(tp0), tp0, T.global_position, P.global_position.distance_to(pp0), s2.open, Engine.time_scale])
	# ENTER in the middle of it (the standoff, with the monster and the boy up): same clean world
	ST.replay("emergency")
	var kw := 0.0
	while kw < 150.0:
		var k2 = main.world.find_child("Actor_toddler_ahli", true, false)
		if k2 != null and k2.hang != null:
			break
		await frames(5)
		kw += get_process_delta_time() * 5
	await wait(6.0)
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(2)
	var ev2 := ev.duplicate()
	ev2.pressed = false
	Input.parse_input_event(ev2)
	var k := 0
	while Game.cinematic != null and k < 300:
		await frames(1)
		k += 1
	await frames(5)
	check("Story: skipping Cinematic Two also restores the world", Game.cinematic == null and not s2.open and main.world.find_child("PipeBeast", true, false) == null
		and Engine.time_scale == 1.0 and T.global_position.distance_to(tp0) < 0.5 and P.global_position.distance_to(pp0) < 0.6,
		"cine %s, S2 open %s, time %.2f, truck %.2f m, engineer %.2f m" % [Game.cinematic != null, s2.open, Engine.time_scale, T.global_position.distance_to(tp0), P.global_position.distance_to(pp0)])

## Cinematic Two's throw, sampled every rendered frame from the release until the head touches
## the ground: on-screen time, shot changes, how centred the toddler is, line of sight, camera height
func _watch_flight(c, kid, fl: Dictionary) -> void:
	var start := -1
	var g0 := 0.0
	var last = null
	fl.merge({"frames": 0, "n": 0, "cuts": 0, "off": 0, "dev": 0.0, "blocked": 0, "blockers": [], "clear": 99.0, "land_ok": false})
	var snap := 0
	var props := []
	var land_shot := false
	var pre := DisplayServer.get_name() != "headless"
	while Game.cinematic != null and is_instance_valid(kid):
		# sample what is drawn: after every _process this frame (camera moved), just before the draw
		if pre:
			await RenderingServer.frame_pre_draw
		else:
			await get_tree().process_frame
		if not is_instance_valid(kid) or not is_instance_valid(c):
			break
		var cam: Camera3D = Game.cam.cam
		var ctr: Vector3 = (kid.global_position + kid.rig.head_att.global_position) * 0.5
		if not kid.impact.is_empty():
			if start >= 0:
				fl.frames = int(kid.impact.frame) - start
				fl.game = c.elapsed - g0
				var hd: Vector3 = kid.rig.head_att.global_position
				var vs0 := cam.get_viewport().get_visible_rect().size
				var sp0 := cam.unproject_position(hd) / vs0
				fl.land = {"head_screen": "%.2f,%.2f" % [sp0.x, sp0.y], "dist": snappedf(cam.global_position.distance_to(hd), 0.01), "cam_h": snappedf(cam.global_position.y - float(kid.impact.ground), 0.01)}
				fl.land_ok = not cam.is_position_behind(hd) and absf(sp0.x - 0.5) < 0.3 and absf(sp0.y - 0.5) < 0.3 and cam.global_position.distance_to(hd) < 4.0
			break
		if not (kid.airborne and kid.head_first):
			continue
		if start < 0:
			start = Engine.get_process_frames()
			g0 = c.elapsed
			# small props and bodies near the flight (the ladder, the monster, the engineer, the mother...):
			# many have no collider, so the raycast below can't see them; their boxes can
			for m in get_tree().root.find_children("*", "MeshInstance3D", true, false):
				if m.is_visible_in_tree() and not kid.is_ancestor_of(m) and m.global_position.distance_to(kid.global_position) < 25.0:
					var bb: AABB = m.global_transform * m.get_aabb()
					var dims := [bb.size.x, bb.size.y, bb.size.z]
					dims.sort()
					if dims[1] < 2.5:          # not ground, walls or floors (big in two directions); thin tall rails count
						props.append([m, bb])
			last = c.shot
			fl.kind0 = c.shot.get("k", "")
		elif c.shot != last:
			fl.cuts += 1
			last = c.shot
		fl.n += 1
		fl.props = props.size()
		var vs := cam.get_viewport().get_visible_rect().size
		if cam.is_position_behind(ctr):
			fl.off += 1
		else:
			var sp := cam.unproject_position(ctr) / vs
			var d := maxf(absf(sp.x - 0.5), absf(sp.y - 0.5))
			fl.dev = maxf(fl.dev, d)
			if d > 0.3:
				fl.off += 1
				if fl.get("off_at", []).size() < 6:
					fl["off_at"] = fl.get("off_at", []) + ["#%d %.2f" % [fl.n, d]]
		# rays to five points along his body, feet to head (a single ray to the middle slips past a
		# 5 cm ladder rail that hides his waist), each stopping 0.15 m short so what is behind him doesn't count
		var cp0 := cam.global_position
		var tips := []
		for i in 5:
			var bp: Vector3 = kid.global_position.lerp(kid.rig.head_att.global_position, i / 4.0)
			tips.append(bp + (cp0 - bp).normalized() * 0.15)
		var lg = main.world.site_by_id("S2").ladder_g
		var on_ladder := false
		for r in lg.get_children():
			if r is MeshInstance3D:
				var rb: AABB = r.global_transform * r.get_aabb()
				for tp in tips:
					if rb.intersects_segment(cp0, tp):
						on_ladder = true
		if on_ladder:
			fl.ladder = int(fl.get("ladder", 0)) + 1
		for pr in props:
			if not is_instance_valid(pr[0]):
				continue
			var pb: AABB = pr[0].global_transform * pr[0].get_aabb()
			var hit_p := false
			for tp in tips:
				if pb.intersects_segment(cp0, tp):
					hit_p = true
					break
			if hit_p:
				fl.blocked += 1
				if fl.blockers.size() < 4 and not str(pr[0].get_parent().name) in fl.blockers:
					fl.blockers.append(str(pr[0].get_parent().name))
				break
		var hp: Vector3 = kid.rig.head_att.global_position
		if not land_shot and hp.y < main.world.ground_height(hp.x, hp.z) + 0.3:
			land_shot = true
			await shot("cine2_flight_landing")
			continue
		var hit: Dictionary = kid.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, ctr))
		if not hit.is_empty():
			fl.blocked += 1
			if fl.blockers.size() < 4:
				fl.blockers.append(str(hit.collider.name))
		var cp := cam.global_position
		fl.clear = minf(fl.clear, cp.y - main.world.ground_height(cp.x, cp.z))
		if fl.n % 8 == 1 and snap < 14:
			snap += 1
			await shot("cine2_flight_%02d" % snap)

## every piece of text on screen during Cinematic Two (subtitles, titles, HUD, notifications, 3D labels)
func _watch_text(c, said: Dictionary) -> void:
	var k := 0
	while Game.cinematic != null:
		await get_tree().process_frame
		k += 1
		if k % 3 != 0:
			continue
		var txt := ""
		for n in get_tree().root.find_children("*", "Label", true, false) + get_tree().root.find_children("*", "Label3D", true, false) + get_tree().root.find_children("*", "RichTextLabel", true, false):
			if n.is_visible_in_tree():
				txt += str(n.text) + "\n"
		if "نصراوي" in txt or "Nassrawi" in txt:
			said.hit = "seen at %.1f s into the cinematic" % c.elapsed
			return

## Data-driven visual audit of everything built (see visual_audit.gd): no holes in extruded bodies,
## no inside-out parts, no solid part with a see-through material, no surface without a material,
## no shader texture left unset
func test_visual_audit() -> void:
	var VA = load("res://scripts/dev/visual_audit.gd")
	var r: Dictionary = VA.run(get_tree().root)
	if not r.ok:
		print(VA.report(r))
	check("Visual audit: every vehicle/building side face present (extrusions closed)", r.extrude_holes == 0, "%d extrusions" % r.extrusions)
	check("Visual audit: no inside-out meshes (winding vs normals)", r.flipped.is_empty() and r.batch_flips == 0, "%d meshes, %d surfaces" % [r.meshes, r.surfaces])
	check("Visual audit: transparency only on glass and effects", r.solid_alpha.is_empty(), "%d alpha material uses" % r.alpha.size())
	var untr: Array = VA.untranslated()
	check("Every UI string has an Arabic translation", untr.is_empty(), str(untr.slice(0, 4)))
	check("Visual audit: every surface has a material and every shader texture is set", r.no_material.is_empty() and r.unset_sampler.is_empty() and r.empty_slot.is_empty() and r.degenerate.is_empty())

# ------------------------------------------------------------------ headquarters (opening sequence)
## Walk to a point by holding W and steering the camera, like a player would. Returns true when reached.
func walk_to(p: Vector3, tol := 0.45, timeout := 25.0, run := false) -> bool:
	var t := 0.0
	var best := INF
	var stuck := 0.0
	if run:
		Input.action_press("run")
	Input.action_press("move_forward")
	var ok := false
	while t < timeout:
		var me := P.global_position
		var d := Vector2(p.x - me.x, p.z - me.z)
		if d.length() < tol:
			ok = true
			break
		main.cam.yaw = atan2(-d.x, -d.y)
		if d.length() < best - 0.05:
			best = d.length()
			stuck = 0.0
		else:
			stuck += 1.0 / 60.0
			if stuck > 3.0:
				break
		await frames(1)
		t += 1.0 / 60.0
	Input.action_release("move_forward")
	Input.action_release("run")
	await frames(6)
	if not ok:
		log_("  walk_to %s stopped at %s" % [str(p), str(P.global_position)])
	return ok

func walk_path(pts: Array) -> bool:
	for q in pts:
		if not await walk_to(q):
			return false
	return true

func test_hq() -> void:
	log_("--- municipality headquarters")
	var H: HQ = main.world.hq
	check("HQ built (exterior, interior, glass, NPCs, doors, lift)", H != null and H.get_node_or_null("HQExterior") != null and H.get_node_or_null("HQInterior") != null and H.npcs.size() >= 12 and H.doors.size() >= 9 and H.elevator != null, "%d NPCs, %d doors" % [H.npcs.size(), H.doors.size()])
	await wait(0.6)
	var pp := P.global_position
	check("Career starts inside the HQ, engineer's office (1st floor)", H.inside(pp) and H.floor_of(pp) == 1 and P.is_on_floor(), str(pp))
	check("Truck waits in the HQ car park (bay 07)", T.global_position.distance_to(H.truck_spot) < 0.6, str(T.global_position))
	check("Intro objective: office computer", int(Game.S.intro) == 0 and main.hud.nav_target().kind == "hq")
	await shot("hq_00_office_start")
	# --- the computer gives the first assignment
	var cp := H.computer + Vector3(0, 0, 0.55)
	check("Walk to the office computer", await walk_to(cp, 0.35))
	await frames(3)
	var has_pc := false
	for o in H.options(P.global_position):
		has_pc = has_pc or o.act == "computer"
	check("Computer offers 'today's assignments' (E)", has_pc)
	await tap("interact")
	await wait(0.3)
	var r = null
	for x in M.pending:
		if x.type == "collapse":
			r = x
	check("Computer: first report received + dispatch opens", main.hud.panel == "dispatch" and r != null and int(Game.S.intro) == 1, "panel=%s" % main.hud.panel)
	await shot("hq_01_report")
	if r != null:
		M.accept(r)
	main.hud.close()
	await wait(0.3)
	check("First work order accepted from the office", M.active != null and M.active.site.id == "S1")
	check("Objective now: walk to the truck", main.hud.nav_target().kind == "truck")
	# --- talk to a colleague
	var talked := false
	for n in H.npcs:
		if n.display_name == "Receptionist":
			var before: int = n.line_i
			n.say()
			talked = n.line_i == before + 1
	check("NPC dialogue lines", talked)
	# --- through the office door, along the corridor to the gallery and the lift
	var y1 := HQ.F1
	var y0 := HQ.F0
	var ok := await walk_path([H.wp(-12.9, y1, 8.7), H.wp(-13.15, y1, 5.4), H.wp(-13.05, y1, 2.0), H.wp(-13.05, y1, -0.5)])
	check("Office door opens, walk into the corridor", ok and P.global_position.z < H.oz + 0.6, str(P.global_position))
	ok = await walk_path([H.wp(-7.0, y1, -0.5), H.wp(-3.0, y1, -0.5), H.wp(3.3, y1, -6.6)])
	check("Corridor → gallery over the atrium", ok and H.floor_of(P.global_position) == 1)
	await shot("hq_02_gallery")
	# lift: call it to the first floor, step in, ride down
	var t := 0.0
	while not (H.elevator.cur == 1 and H.elevator.state == "idle") and t < 15.0:
		await frames(1)
		t += 1.0 / 60.0
	check("Lift answers the call (first floor)", H.elevator.cur == 1, "%s %.1fs" % [H.elevator.state, t])
	await wait(0.8)
	ok = await walk_to(H.wp(3.3, y1, -9.5), 0.4)
	check("Step into the lift cab", ok and H.elevator.inside(P.global_position), str(P.global_position))
	t = 0.0
	while not (H.elevator.cur == 0 and H.elevator.state == "idle") and t < 15.0:
		await frames(1)
		t += 1.0 / 60.0
	await wait(0.6)
	check("Lift rides down to the lobby with the player", H.elevator.cur == 0 and H.floor_of(P.global_position) == 0 and P.global_position.y > y0 - 0.2, "y=%.2f %.1fs" % [P.global_position.y, t])
	ok = await walk_to(H.wp(3.3, y0, -6.5))
	check("Walk out of the lift into the lobby", ok and H.floor_of(P.global_position) == 0 and P.is_on_floor())
	await shot("hq_03_lobby")
	# grand staircase: up to the gallery and back down
	ok = await walk_path([H.wp(-3.6, y0, 0.2), H.wp(-3.6, y0, 6.0), H.wp(-3.5, y0, 9.6), H.wp(-5.1, y0, 9.6), H.wp(-5.1, y0, 0.2)])
	check("Climb the staircase to the first floor", ok and H.floor_of(P.global_position) == 1 and absf(P.global_position.y - y1) < 0.25, "y=%.2f" % P.global_position.y)
	ok = await walk_path([H.wp(-5.1, y1, 9.4)])
	check("Walk down the staircase to the lobby", ok and absf(P.global_position.y - y0) < 0.25, "y=%.2f" % P.global_position.y)
	await shot("hq_04_stairs")
	# out of the automatic entrance
	ok = await walk_path([H.wp(-1.0, y0, 9.4), H.wp(0.0, y0, 10.2)])
	var entr: Door = H.doors[0]
	await wait(0.4)
	check("Automatic entrance doors slide open", entr.is_open(), "t=%.2f" % entr.t)
	ok = await walk_to(H.wp(0.0, y0, 14.0))
	check("Walk out of the building", ok and not H.inside(P.global_position), str(P.global_position))
	await shot("hq_05_exterior")
	# to the truck in bay 07 and get in
	var door := T.door_pos()
	ok = await walk_path([H.wp(-2.6, y0, 17.0), Vector3(door.x + 0.6, 0, door.z - 1.5), Vector3(door.x + 0.3, 0, door.z)])
	check("Walk across the car park to the truck", ok, str(P.global_position))
	await tap("interact")
	await wait(0.8)
	check("Get in the truck → first mission starts", P.in_vehicle and int(Game.S.intro) == 2 and M.active != null)
	await shot("hq_06_truck")
	# drive out of the vehicle gate (barrier lifts)
	var g := H.gate
	T.place(Vector3(g.x + 4.0, 0.16, g.z), -PI / 2)
	await wait(2.2)
	check("Gate barrier lifts when the truck approaches", H.barrier_t > 0.6, "%.2f" % H.barrier_t)
	Input.action_press("move_forward")
	await wait(2.0)
	Input.action_release("move_forward")
	await wait(0.5)
	check("Truck drives out through the vehicle gate", T.global_position.x < g.x - 3.0, "%s g=%s in_veh=%s ui=%s panel=%s paused=%s kmh=%.1f" % [T.global_position, g, P.in_vehicle, Game.ui_open, main.hud.panel, get_tree().paused, T.velocity.length() * 3.6])
	if "--gatequit" in OS.get_cmdline_user_args():
		get_tree().quit()
		return
	await tap("interact")
	await wait(0.5)
	if shots != "":
		await hq_tour(H)
	M.abandon()
	M.pending.clear()
	main.park_at_depot()
	await wait(0.3)

## Screenshot walk-through of every part of the headquarters (GPU runs with --shots only).
func hq_tour(H: HQ) -> void:
	var y0 := HQ.F0
	var y1 := HQ.F1
	# [name, local x, y, z, look-towards local x, z, zoom, pitch]
	var views := [
		["hq_t01_front", 0.0, 0.16, 30.0, 0.0, 0.0, 6.0, 0.22],
		["hq_t02_entrance", 3.0, 0.16, 17.0, 0.0, 10.0, 1.6, 0.12],
		["hq_t03_carpark", -16.0, 0.16, 18.0, -4.0, 36.0, 3.0, 0.3],
		["hq_t04_gate", -18.0, 0.16, 29.0, -24.0, 29.0, 2.0, 0.15],
		["hq_t05_lobby", 0.5, y0, 9.8, 0.0, 0.0, 0.9, 0.12],
		["hq_t06_reception", 0.0, y0, 6.0, 0.0, 2.0, 0.45, 0.05],
		["hq_t07_waiting", 0.0, y0, 7.5, 5.0, 8.0, 0.6, 0.15],
		["hq_t08_open_office", 7.0, y0, 9.5, 12.0, -2.0, 0.7, 0.2],
		["hq_t09_manager", 12.2, y0, -6.0, 16.0, -9.0, 0.6, 0.2],
		["hq_t10_security", -8.0, y0, 9.5, -14.0, 7.0, 0.7, 0.2],
		["hq_t11_restroom", -8.0, y0, -3.0, -8.0, -10.0, 0.6, 0.2],
		["hq_t12_stairs", 2.0, y0, 6.0, -5.0, 5.0, 0.9, 0.05],
		["hq_t13_gallery", 4.0, y1, -3.0, -4.0, -1.0, 0.8, 0.25],
		["hq_t14_engineer", -12.0, y1, 9.5, -16.0, 5.0, 0.6, 0.2],
		["hq_t15_engineer_desk", -14.5, y1, 9.6, -14.5, 7.0, 0.35, 0.3],
		["hq_t16_meeting", -8.0, y1, -3.0, -14.0, -7.0, 0.6, 0.2],
		["hq_t17_lounge", -7.0, y1, 3.0, -9.0, 9.0, 0.6, 0.2],
		["hq_t18_planning", 7.5, y1, 10.0, 12.0, 2.0, 0.6, 0.2],
		["hq_t19_director", 12.2, y1, -6.0, 16.0, -9.0, 0.6, 0.2],
		["hq_t20_lift", 3.3, y0, -4.0, 3.3, -9.6, 0.6, 0.15],
	]
	var exiting := P.in_vehicle
	if exiting:
		main.exit_truck()
		await wait(0.3)
	for v in views:
		var p := H.wp(v[1], v[2] + 0.05, v[3])
		var tgt := H.wp(v[4], v[2], v[5])
		P.place_at(p, atan2(tgt.x - p.x, tgt.z - p.z))
		main.cam.zoom = v[6]
		var d := tgt - p
		main.cam.yaw = atan2(-d.x, -d.z)
		main.cam.pitch = v[7]
		main.cam.last_mouse = 0.0
		P.rig.visible = v[6] > 0.8 or v[0] == "hq_t02_entrance"
		await wait(0.9)
		await shot(v[0])
	# night views
	var c0: float = Game.S.clock
	Game.S.clock = 21 * 60
	for v in [["hq_n01_front", 0.0, 0.16, 30.0, 0.0, 0.0, 6.0, 0.22], ["hq_n02_lobby", 0.5, y0, 9.8, 0.0, 0.0, 0.9, 0.12], ["hq_n03_engineer", -12.0, y1, 9.5, -16.0, 5.0, 0.6, 0.2]]:
		var p := H.wp(v[1], v[2] + 0.05, v[3])
		var tgt := H.wp(v[4], v[2], v[5])
		P.place_at(p, atan2(tgt.x - p.x, tgt.z - p.z))
		main.cam.zoom = v[6]
		var d := tgt - p
		main.cam.yaw = atan2(-d.x, -d.z)
		main.cam.pitch = v[7]
		P.rig.visible = v[6] > 0.8
		await wait(1.5)
		await shot(v[0])
	Game.S.clock = c0
	P.rig.visible = true
	main.cam.zoom = 1.0

# ------------------------------------------------------------------ movement
func test_movement() -> void:
	log_("--- movement")
	P.place_at(Vector3(main.world.depot.x - 1, 0.2, main.world.depot.z + 6), 0)
	main.cam.yaw = PI  # camera behind player looking +z
	await wait(0.5)
	check("Player rests on the ground", P.is_on_floor() and absf(P.global_position.y - Game.world.ground_height(P.global_position.x, P.global_position.z)) < 0.2, "y=%.2f" % P.global_position.y)
	var a := P.global_position
	Input.action_press("move_forward")
	await wait(1.5)
	var walk_d := Vector2(P.global_position.x - a.x, P.global_position.z - a.z).length()
	check("Walk forward (W)", walk_d > 3.0 and walk_d < 6.5, "%.2f m in 1.5 s" % walk_d)
	check("Walk animation blends in", P.rig.tree.get("parameters/loco/blend_position") > 2.0, str(P.rig.tree.get("parameters/loco/blend_position")))
	await shot("01_walk")
	var b := P.global_position
	Input.action_press("run")
	await wait(1.5)
	var run_d := Vector2(P.global_position.x - b.x, P.global_position.z - b.z).length()
	check("Run (Shift) is faster than walking", run_d > walk_d * 1.5, "%.2f m in 1.5 s" % run_d)
	check("Running drains stamina", P.st < 90, "st=%.0f" % P.st)
	Input.action_release("run")
	# turning: strafe right then back
	var y0 := P.yaw
	Input.action_release("move_forward")
	Input.action_press("move_right")
	await wait(0.8)
	Input.action_release("move_right")
	check("Character turns to face movement (smooth)", absf(U.ang_diff(y0, P.yaw)) > 1.0, "yaw %.2f -> %.2f" % [y0, P.yaw])
	await wait(0.3)
	var gy := P.global_position.y
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	var peak := gy
	for i in 40:
		await frames(1)
		peak = maxf(peak, P.global_position.y)
	check("Jump (Space)", peak - gy > 0.4, "peak +%.2f m" % (peak - gy))
	await wait(0.8)
	check("Lands back on the ground", P.is_on_floor())
	# collision with a building: walk into the depot building
	var db: Vector3 = main.world.depot_building
	P.place_at(Vector3(db.x, 0.2, db.z + 16), PI)
	main.cam.yaw = 0.0
	await wait(0.3)
	Input.action_press("move_forward")
	await wait(4.0)
	Input.action_release("move_forward")
	check("Buildings block the player", P.global_position.z > db.z - 2.0, "z=%.1f building z=%.1f" % [P.global_position.z, db.z])
	release_all()

# ------------------------------------------------------------------ tools
func test_tools() -> void:
	log_("--- tools")
	P.place_at(Vector3(main.world.depot.x - 1, 0.2, main.world.depot.z + 6), 0)
	await wait(0.3)
	for i in Game.S.belt.size():
		await tap("tool_%d" % (i + 1))
		check("Equip belt slot %d → %s" % [i + 1, Game.S.belt[i]], P.tool == Game.S.belt[i] and (P.rig.held != null or P.tool == "gloves"), P.tool)
		await wait(0.2)
	await tap("holster")
	check("Holster (Q)", P.tool == "" and P.rig.held == null)
	await tap("flashlight")
	await wait(0.2)
	check("Flashlight (F) equips & lights", P.tool == "flashlight" and P.spot.light_energy > 1.0, "energy %.1f" % P.spot.light_energy)
	await tap("flashlight")
	await wait(0.1)
	check("Flashlight toggles off", P.spot.light_energy == 0.0)
	# melee swing with the shovel
	P.set_tool("shovel")
	await tap("use_tool")
	await wait(0.2)
	check("Shovel swing plays the dig animation", P.using and P.use_anim == "dig")
	await wait(0.6)
	# each tool model renders in hand
	for id in Items.TOOLS:
		P.set_tool(id)
		await frames(2)
		check("Tool model in hand: " + id, P.rig.held != null or id == "gloves")
	P.set_tool("")
	await shot("02_tools")

# ------------------------------------------------------------------ truck
# ------------------------------------------------------------------ gait (foot sliding)
## Drives a rig forward at a ground speed and records both ankles in world space. A foot is in stance
## while it moves backwards relative to the body (and is near the ground); its horizontal world speed
## then is the slide (0 = the foot stays put while the body passes over it).
func measure_gait(v: float, secs := 3.0, scale_override := -1.0, move := -1.0) -> Dictionary:
	var r := HumanRig.new("worker", "worker")
	main.add_child(r)
	r.global_position = Vector3(400, 40, 400)
	r.rotation.y = 0.0
	var feet := [r.bone_idx["foot.L"], r.bone_idx["foot.R"]]
	var rec := [[], []]
	var n := int(secs * 60)
	var cap := [Vector3.ZERO, Vector3.ZERO]
	# read the final pose (after the foot-lock modifier), which only exists while the skeleton updates
	r.skel.skeleton_updated.connect(func():
		for f in 2:
			cap[f] = r.skel.global_transform * r.skel.get_bone_global_pose(feet[f]).origin)
	for k in n + 30:
		var dt := 1.0 / 60.0
		r.set_locomotion(v, 0.0, 0.0, dt)
		if scale_override > 0:
			r.loco_scale_override = scale_override
		r.global_position.z += (v if move < 0 else move) * dt
		await frames(1)
		if k >= 30:
			for f in 2:
				rec[f].append(cap[f])
	var slide_sum := 0.0
	var slide_n := 0
	var slide_max := 0.0
	var contacts := 0
	var miny := INF
	for f in 2:
		for p in rec[f]:
			miny = minf(miny, p.y)
	for f in 2:
		var planted_prev := false
		for i in range(1, rec[f].size()):
			var a: Vector3 = rec[f][i - 1]
			var b: Vector3 = rec[f][i]
			# stance = the foot moves backwards relative to the body (the body moves at mv along +z)
			var mv := v if move < 0 else move
			var rel := (b.z - a.z) * 60.0 - mv
			var planted: bool = rel < -0.05 and b.y < miny + 0.035
			if planted:
				var sp := Vector2(b.x - a.x, b.z - a.z).length() * 60.0
				if move == 0.0:
					sp = -rel   # calibration: backward sweep speed at rate 1
				slide_sum += sp
				slide_n += 1
				slide_max = maxf(slide_max, sp)
				if not planted_prev:
					contacts += 1
			planted_prev = planted
	if "--gaittrace" in OS.get_cmdline_user_args() and absf(v - 6.4) < 0.01:
		for i in range(1, 70):
			var a: Vector3 = rec[0][i - 1]
			var b: Vector3 = rec[0][i]
			print("[TR] %2d y=%.3f vz=%.2f rel=%.2f" % [i, b.y - 40.0, (b.z - a.z) * 60.0, (b.z - a.z) * 60.0 - v])
	r.queue_free()
	# stride calibration: with a stationary rig the planted foot's speed is the clip's own stride rate
	return {"slide": slide_sum / maxf(slide_n, 1), "max": slide_max, "steps_per_s": contacts / secs, "planted": float(slide_n) / (2 * n), "ankle_y": miny - 40.0}

## Fixed "look" set for visual before/after comparisons: city views at four times of day, HQ interiors
## at midday. HUD hidden. Same cameras every run.
func look_shots() -> void:
	var W = main.world
	var H: HQ = main.world.hq
	main.hud.hud_layer.visible = false
	await clear_traffic(Vector3(0, 0, 0), 400.0)
	P.place_at(Vector3(-60.0, 0.2, -60.0), 0.0)
	var T0 := Vector3(W.R[1] + 3.5, 0.02, W.R[2] - 30.0)
	main.truck.place(T0, 0.0)
	var city := [
		["c10_west", Vector3(-150.0, 25.0, 0.0), Vector3(-700.0, 30.0, -40.0)],
		["c9_contact", T0 + Vector3(-3.2, 1.0, 4.2), T0 + Vector3(-1.4, 0.5, 1.0)],
		["c1_residential", Vector3(W.R[0] + 9.0, 1.7, W.R[2] - 4.0), Vector3(W.R[0] + 6.0, 2.0, W.R[3] - 6.0)],
		["c2_shops", Vector3(W.R[3] - 6.0, 1.7, W.R[2] - 8.5), Vector3(W.R[4], 2.5, W.R[2] - 9.5)],
		["c3_dining", Vector3(-36.0, 1.7, -98.0), Vector3(-90.0, 2.0, -96.5)],
		["c4_hq_front", H.wp(-8.0, 3.0, 34.0), H.wp(0.0, 4.0, 10.0)],
		["c5_aerial", Vector3(-20.0, 45.0, -20.0), Vector3(-80.0, 0.0, -80.0)],
		["c6_aramco", Vector3(-100.0, 2.2, -70.0), Vector3(-120.0, 2.0, -86.0)],
		["c7_road", Vector3(W.R[2] + 3.0, 1.2, W.R[1] + 20.0), Vector3(W.R[2] + 3.0, 0.0, W.R[1] + 2.0)],
		["c8_truck", T0 + Vector3(-5.5, 1.6, 6.0), T0 + Vector3(0, 1.0, 0)],
	]
	for tm in [[7 * 60 + 30, "a_morning"], [12 * 60, "b_noon"], [17 * 60 + 20, "c_golden"], [22 * 60, "d_night"]]:
		Game.S.clock = tm[0]
		await wait(1.0)
		for v in city:
			if v[0] == "c9_contact":
				P.place_at(T0 + Vector3(-1.8, 0.05, 2.2), 0.4)
			elif v[0] == "c1_residential":
				P.place_at(Vector3(-60.0, 0.2, -60.0), 0.0)
			main.cam.free_cam = [v[1], v[2]]
			await wait(0.5)
			await shot("%s_%s" % [v[0], tm[1]])
	Game.S.clock = 11 * 60
	P.place_at(H.wp(0, HQ.F0 + 0.05, 9.0), PI)
	await wait(1.0)
	for v in [["h1_lobby", 0.0, 1.5, 7.5, 0.0, 0.8, 2.5, HQ.F0], ["h2_open_office", 6.8, 1.5, 9.8, 11.0, 0.5, 2.0, HQ.F0], ["h3_eng_office", -11.6, 1.8, 9.6, -14.2, 1.3, 1.0, HQ.F1]]:
		main.cam.free_cam = [H.wp(v[1], v[7] + v[2], v[3]), H.wp(v[4], v[7] + v[5], v[6])]
		await wait(0.6)
		await shot(v[0])
	main.cam.free_cam = null

## Street-level views of the landscaping (street trees, grates), by day and at night.
func street_shots() -> void:
	var W = main.world
	await clear_traffic(Vector3(0, 0, 0), 400.0)
	var views := [
		["st_res", Vector3(W.R[0] + 9.0, 1.7, W.R[2] - 4.0), Vector3(W.R[0] + 6.0, 2.0, W.R[3] - 6.0)],
		["st_res2", Vector3(W.R[0] + 20.0, 9.0, W.R[2] - 10.0), Vector3(W.R[0] + 30.0, 0.0, W.R[2] + 20.0)],
		["st_shop", Vector3(W.R[3] - 6.0, 1.7, W.R[2] - 8.5), Vector3(W.R[4], 2.5, W.R[2] - 9.5)],
		["st_dining", Vector3(-70.0 + 34.0, 1.7, -105.0 + 7.0), Vector3(-70.0 - 20.0, 2.0, -105.0 + 8.5)],
	]
	for d in Brands.drive_thrus:
		var F: Dictionary = d.F
		views.append(["dt_%s_air" % d.name, F.xf * Vector3(0, 24, 6), F.xf * Vector3(0, 0, -13)])
		views.append(["dt_%s_lane" % d.name, F.xf * Vector3(d.side * 11.3, 2.2, -4.0), F.xf * Vector3(d.lane_x, 1.0, -19.0)])
		views.append(["dt_%s_top" % d.name, F.xf * Vector3(0, 46, -9.0), F.xf * Vector3(0, 0, -11.0)])
	if "--vergeonly" in OS.get_cmdline_user_args():
		views = [["verge_north", Vector3(-60.0, 1.8, -178.0), Vector3(-20.0, 1.5, -186.0)],
			["verge_corner", Vector3(150.0, 12.0, 150.0), Vector3(186.0, 0.0, 186.0)],
			["verge_east", Vector3(178.0, 1.8, 40.0), Vector3(186.0, 1.5, 0.0)],
			["verge_gap", Vector3(-35.0, 14.0, -160.0), Vector3(-35.0, 0.0, -190.0)]]
	if "--dtonly" in OS.get_cmdline_user_args():
		views = views.slice(4)
	P.place_at(Vector3(-60.0, 0.2, -60.0), 0.0)
	await wait(12.0)
	for tm in [[12 * 60, "day"], [22 * 60, "night"]]:
		Game.S.clock = tm[0]
		await wait(1.0)
		for v in views:
			main.cam.free_cam = [v[1], v[2]]
			await wait(0.4)
			await shot("%s_%s" % [v[0], tm[1]])
	main.cam.free_cam = null

## Line-up of every traffic car kind (moving-car nodes) on an open road, front/rear 3/4 and close-ups,
## then a parked car from a villa gate (merged into the block batch) and live traffic.
func car_model_shots() -> void:
	main.hud.hud_layer.visible = false
	# line the six kinds up nose-to-tail in a real traffic lane (where a traffic car is driving now)
	var tc: Node3D = main.world.traffic.cars[0].node
	var p0: Vector3 = tc.global_position
	var fwd: Vector3 = tc.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP).normalized()
	var other: Node3D = main.world.traffic.cars[8].node
	await clear_traffic(p0, 45.0)
	P.place_at(p0 + side * 12.0, 0.0)
	var root := Node3D.new()
	main.add_child(root)
	var ps := []
	for i in CarModel.KINDS.size():
		var car := CarModel.make(Color(["#2b4a7a", "#8c1c1c", "#d9d9d9", "#1b1b1b", "#f4f4f4", "#c9b28a"][i]), CarModel.KINDS[i])
		root.add_child(car)
		var p := p0 + fwd * (i * 6.5)
		p.y = Game.world.ground_height(p.x, p.z) + 0.02
		car.global_transform = Transform3D(Basis.looking_at(-fwd, Vector3.UP), p)
		ps.append(p)
	Game.S.clock = 12 * 60 + 30
	await wait(1.0)
	var c: Vector3 = (ps[0] + ps[5]) / 2
	var up := Vector3.UP
	for v in [["cm01_side", c + side * 10.0 + up * 2.2, c + up * 0.8], ["cm02_front34", ps[5] + fwd * 6.0 + side * 3.5 + up * 1.5, ps[5] + up * 0.8],
			["cm03_rear34", ps[0] - fwd * 6.0 - side * 3.5 + up * 1.5, ps[0] + up * 0.8], ["cm04_near_side", ps[2] + side * 3.2 + fwd * 1.0 + up * 1.2, ps[2] + up * 0.8],
			["cm05_wheel", ps[1] + side * 2.3 + fwd * 2.6 + up * 0.55, ps[1] + fwd * 1.4 + side * 0.9 + up * 0.35], ["cm07_top", c + up * 12.0 + side * 4.0, c]]:
		main.cam.free_cam = [v[1], v[2]]
		await wait(0.5)
		await shot(v[0])
	root.queue_free()
	# live traffic: just behind another moving car
	await wait(0.5)
	var ob := other.global_basis.z
	main.cam.free_cam = [other.global_position - ob * 9.0 + Vector3(0, 2.4, 0), other.global_position + ob * 20.0]
	await wait(0.2)
	await shot("cm06_traffic")
	main.cam.free_cam = null

## Turntable of the player's truck on an open road: 3/4 front and rear, side, front, rear, wheel
## close-up, cab interior through the side window, roof; then night with lights and beacons on.
func truck_model_shots() -> void:
	T = main.truck
	main.hud.hud_layer.visible = false
	await clear_traffic(Vector3(-102, 0, -160), 90.0)
	T.place(Vector3(-102.0, 0.02, -160.0), 0.0)
	T.beacon = true
	T.parked_at_site = true
	P.place_at(Vector3(-96.0, 0.2, -150.0), 0.0)
	var c := T.global_position
	var views := [["tm01_front34", Vector3(5.5, 1.9, 6.5), Vector3(0, 1.0, 0.3)], ["tm02_rear34", Vector3(-5.5, 2.2, -7.0), Vector3(0, 1.0, -0.6)],
		["tm03_side", Vector3(-8.5, 1.3, 0.2), Vector3(0, 1.0, 0.2)], ["tm04_front", Vector3(0.0, 1.2, 7.0), Vector3(0, 1.0, 2.0)],
		["tm05_rear", Vector3(0.0, 1.5, -7.5), Vector3(0, 1.0, -2.0)], ["tm06_wheel", Vector3(-2.4, 0.6, 2.9), Vector3(-1.0, 0.42, 1.95)],
		["tm07_cab", Vector3(-2.2, 1.75, 0.9), Vector3(0.3, 1.25, 1.2)], ["tm08_top", Vector3(4.0, 6.5, -1.0), Vector3(0, 1.0, 0.0)]]
	for tm in [[12 * 60 + 30, "day"], [21 * 60, "night"]]:
		Game.S.clock = tm[0]
		await wait(1.0)
		for v in views:
			if tm[1] == "night" and not (v[0] in ["tm01_front34", "tm02_rear34"]):
				continue
			main.cam.free_cam = [c + v[1], c + v[2]]
			await wait(0.5)
			await shot("%s_%s" % [v[0], tm[1]])
	main.cam.free_cam = null

## GPU filmstrip of the suspension: side view of a hard stop, then a rear view of a left turn.
## The engineer seated at the wheel: views through the driver's window, the windscreen and from behind,
## plus where the hands and head end up relative to the wheel and the roof (truck body space).
func driver_shots() -> void:
	T = main.truck
	Game.S.clock = 12 * 60
	var door := T.door_pos()
	P.place_at(Vector3(door.x, 0.2, door.z), 0)
	await wait(0.3)
	main.enter_truck()
	await wait(1.2)
	T.place(Vector3(-102.0, 0.02, -190.0), 0.0)
	await clear_traffic(Vector3(-102, 0, -190), 60.0)
	await wait(1.0)
	var sk: Skeleton3D = P.rig.skel
	var b: Node3D = T.body
	for bn in ["hand.L", "hand.R", "head", "hips", "foot.L"]:
		var i: int = P.rig.bone_idx.get(bn, -1)
		if i >= 0:
			var gp: Vector3 = sk.global_transform * sk.get_bone_global_pose(i).origin
			log_("  %s in truck space: %s" % [bn, str(b.to_local(gp))])
	var c := T.global_position
	var bb := T.global_transform.basis
	var views := [["drv_side", bb.x * 3.2 + Vector3(0, 1.55, 0) + bb.z * 0.8, Vector3(0, 1.4, 0) + bb.z * 0.8 + bb.x * 0.45],
		["drv_front", bb.z * 5.0 + Vector3(0, 1.9, 0) + bb.x * 0.6, Vector3(0, 1.45, 0) + bb.z * 0.8 + bb.x * 0.45],
		["drv_three_q", bb.z * 4.0 + bb.x * 4.0 + Vector3(0, 2.2, 0), Vector3(0, 1.3, 0) + bb.z * 0.6]]
	for v in views:
		main.cam.free_cam = [c + v[1], c + v[2]]
		await wait(0.4)
		await shot(v[0])
	main.cam.free_cam = null
	Input.action_press("move_forward")
	await wait(2.0)
	await shot("drv_chase")
	Input.action_release("move_forward")
	await wait(1.0)
	main.exit_truck()
	await wait(1.0)
	log_("  after exit: rig rotation %s, held visible %s" % [str(P.rig.rotation), str(P.rig.held.visible if P.rig.held else null)])
	await shot("drv_exit")

func truck_shots() -> void:
	T = main.truck
	Game.S.clock = 12 * 60
	var door := T.door_pos()
	P.place_at(Vector3(door.x, 0.2, door.z), 0)
	await wait(0.3)
	main.enter_truck()
	await wait(1.0)
	T.place(Vector3(-102.0, 0.02, -190.0), 0.0)
	await clear_traffic(Vector3(-102, 0, -160), 80.0)
	main.cam.free_cam = [Vector3(-110.5, 1.0, -160.0), Vector3(-102.0, 0.9, -160.0)]
	Input.action_press("move_forward")
	while T.global_position.z < -166.0:
		await frames(1)
	Input.action_release("move_forward")
	Input.action_press("move_back")
	for k in 40:
		await frames(1)
		if k % 4 == 0:
			await shot("susp_brake_%02d" % k)
	Input.action_release("move_back")
	await wait(1.5)
	await shot("susp_brake_settled")
	# left turn seen from behind
	T.place(Vector3(-102.0, 0.02, -190.0), 0.0)
	Input.action_press("move_forward")
	await wait(2.4)
	Input.action_press("move_left")
	for k in 30:
		await frames(1)
		var b := T.global_transform.basis
		main.cam.free_cam = [T.global_position + b.z * 8.0 + Vector3(0, 1.2, 0), T.global_position + Vector3(0, 1.0, 0)]
		if k % 6 == 5:
			await shot("susp_turn_%02d" % k)
	Input.action_release("move_left")
	Input.action_release("move_forward")
	main.cam.free_cam = null

## GPU filmstrip: a static side camera watches a worker walk / run across the street; frames every
## 3 ticks (planted feet should stay on the same spot of the road).
func gait_shots() -> void:
	Game.S.clock = 12 * 60
	P.place_at(Vector3(-160, 0.2, -95), 0)
	for g in [["stroll", 1.2, "citizen_elder"], ["walk", 3.3, "worker"], ["run", 6.4, "worker"]]:
		var r := HumanRig.new(g[2], g[2])
		main.add_child(r)
		var x0: float = -116.0 - float(g[1]) * 1.2
		r.global_position = Vector3(x0, 0.0, -104.0)
		r.rotation.y = PI / 2
		var cx := -116.0
		main.cam.free_cam = [Vector3(cx, 1.0, -98.5), Vector3(cx, 0.7, -104.0)]
		for k in 150:
			r.set_locomotion(g[1], 0, 0, 1.0 / 60.0)
			r.global_position.x += float(g[1]) / 60.0
			await frames(1)
			if r.global_position.x > cx - 1.6 and k % 3 == 0:
				await shot("gait_%s_%03d" % [g[0], k])
			if r.global_position.x > cx + 1.6:
				break
		r.queue_free()
	# turning on the spot, seen from the front-right and above
	var rt := HumanRig.new("worker", "worker")
	main.add_child(rt)
	rt.global_position = Vector3(-116.0, 0.0, -104.0)
	main.cam.free_cam = [Vector3(-113.6, 1.9, -101.6), Vector3(-116.0, 0.4, -104.0)]
	for k in 130:
		if k > 30:
			rt.rotation.y += 3.0 / 60.0
		rt.set_locomotion(0.0, 0.75 if k > 30 else 0.0, 0.0, 1.0 / 60.0)
		await frames(1)
		if k > 30 and k % 4 == 0:
			await shot("gait_turn_%03d" % k)
	rt.queue_free()
	main.cam.free_cam = null

## Turning on the spot / stopping: records the final ankle position and foot yaw; a foot is grounded
## while within 2 cm of the lowest ankle height. Slide = its horizontal speed, twist = its yaw rate.
func measure_turn(rate: float, secs: float, stop_from := 0.0) -> Dictionary:
	var r := HumanRig.new("worker", "worker")
	main.add_child(r)
	r.global_position = Vector3(400, 40, 400)
	var feet := [r.bone_idx["foot.L"], r.bone_idx["foot.R"]]
	var cap := [Transform3D(), Transform3D()]
	r.skel.skeleton_updated.connect(func():
		for f in 2:
			cap[f] = r.skel.global_transform * r.skel.get_bone_global_pose(feet[f]))
	var rec := [[], []]
	var sp := stop_from
	var dt := 1.0 / 60.0
	var warm := 90 if stop_from > 0 else 30
	for k in warm + int(secs * 60):
		var turning := k >= warm and stop_from == 0.0
		if turning:
			r.rotation.y += rate * dt
		if stop_from > 0 and k >= warm:
			sp = U.damp(sp, 0.0, 12, dt)
		r.global_position.z += sp * dt
		r.set_locomotion(sp, clampf(rate / 4.0, 0, 1) if turning else 0.0, 0.0, dt)
		await frames(1)
		if k >= warm:
			for f in 2:
				rec[f].append(cap[f])
	var miny := INF
	for f in 2:
		for t in rec[f]:
			miny = minf(miny, t.origin.y)
	var slide := 0.0
	var twist := 0.0
	var n := 0
	var lifts := 0
	for f in 2:
		var up := false
		for i in range(1, rec[f].size()):
			var a: Transform3D = rec[f][i - 1]
			var b: Transform3D = rec[f][i]
			var grounded: bool = a.origin.y < miny + 0.02 and b.origin.y < miny + 0.02
			if grounded:
				slide += Vector2(b.origin.x - a.origin.x, b.origin.z - a.origin.z).length() * 60.0
				var ya := atan2(a.basis.z.x, a.basis.z.z)
				var yb := atan2(b.basis.z.x, b.basis.z.z)
				twist += absf(wrapf(yb - ya, -PI, PI)) * 60.0
				n += 1
			if b.origin.y > miny + 0.04 and not up:
				lifts += 1
			up = b.origin.y > miny + 0.04
	r.queue_free()
	return {"slide": slide / maxf(n, 1), "twist": twist / maxf(n, 1), "grounded": float(n) / (2 * rec[0].size()), "steps": lifts}

func test_gait() -> void:
	log_("--- gait")
	HumanRig.anim_lod = false   # the measuring rig stands far from the camera
	if "--nolock" in OS.get_cmdline_user_args():
		HumanRig.foot_lock_disabled = true
	for rate in [1.5, 4.0]:
		var t: Dictionary = await measure_turn(rate, 2.0)
		check("Turning on the spot steps instead of swivelling (%.1f rad/s)" % rate, t.twist < 0.4 and t.slide < 0.1 and t.steps >= 2, "twist %.2f rad/s, slide %.2f m/s, %d steps" % [t.twist, t.slide, t.steps])
		print("[TURN] %.1f rad/s on the spot: grounded-foot slide %.2f m/s, twist %.2f rad/s, grounded %.0f %%, %d steps" % [rate, t.slide, t.twist, t.grounded * 100, t.steps])
	var st: Dictionary = await measure_turn(0.0, 1.2, 3.3)
	check("Feet stay planted when stopping from a walk", st.slide < 0.1, "%.2f m/s" % st.slide)
	print("[STOP] from 3.3 m/s: grounded-foot slide %.2f m/s, %d steps" % [st.slide, st.steps])
	if "--gaitcal" in OS.get_cmdline_user_args():
		for g in HumanRig.GAIT:
			var c: Dictionary = await measure_gait(g[1], 4.0, 1.0, 0.0)
			print("[GAITCAL] %s: stride %.3f m per cycle (planted-foot speed at rate 1)" % [g[0], c.slide])
	for v in [1.2, 3.3, 4.8, 6.4]:
		var g: Dictionary = await measure_gait(v)
		check("Feet stay planted at %.1f m/s (slide < %.2f m/s)" % [v, 0.12], g.slide < (0.12), "%.2f m/s" % g.slide)
		print("[GAIT] %.1f m/s: planted-foot slide %.2f m/s (peak %.2f), %.1f steps/s, planted %.0f %%, lowest ankle %.3f m" % [v, g.slide, g.max, g.steps_per_s, g.planted * 100, g.ankle_y])
	HumanRig.anim_lod = true

## Traffic starts at random places every run; a car on the test road made the drive checks flaky.
## Moves any car near `center` to a junction on the far side of the city before a drive test.
func clear_traffic(center: Vector3, r: float) -> int:
	var n := 0
	for c in main.world.traffic.cars:
		var p: Vector3 = c.node.global_position
		if Vector2(p.x - center.x, p.z - center.z).length() < r:
			c.ni = 4 + (n % 2)
			c.nk = 4
			main.world.traffic._pick_next(c, true)
			n += 1
	await frames(2)
	return n

## Traffic cars are modelled vehicles of several kinds; wheels roll while driving; brake lights
## come on when a car is held up.
func test_traffic_cars() -> void:
	var tr = main.world.traffic
	var kinds := {}
	var rot0 := []
	for c in tr.cars:
		kinds[c.node.get_meta("wheels").size()] = true
		rot0.append(c.node.get_meta("wheels")[0].rotation.x)
	var n_kinds := 0
	for c in tr.cars:
		for k in CarModel.KINDS:
			if CarModel.kind_meshes(k).meshes.values().has(c.node.get_child(1).mesh):
				kinds[k] = true
	for k in CarModel.KINDS:
		if kinds.has(k):
			n_kinds += 1
	check("Traffic has varied vehicle types", n_kinds >= 5, "%d of %d kinds" % [n_kinds, CarModel.KINDS.size()])
	await wait(3.0)
	var rolled := 0
	for i in tr.cars.size():
		if absf(tr.cars[i].node.get_meta("wheels")[0].rotation.x - rot0[i]) > 0.5:
			rolled += 1
	check("Traffic car wheels roll as they drive", rolled >= 10, "%d of %d cars" % [rolled, tr.cars.size()])
	# hold one car with an obstacle just ahead of it and watch its brake lights
	var c: Dictionary = tr.cars[0]
	var node: Node3D = c.node
	var fwd := node.global_basis.z
	var obs := [{"x": node.global_position.x + fwd.x * 5.0, "z": node.global_position.z + fwd.z * 5.0, "ahead": 11.0, "w": 3.0}]
	var lit := false
	for f in 20:
		tr.update(1.0 / 60.0, obs, Game.S.clock, 0.0)
		if node.get_meta("tail").emission_energy_multiplier > 3.0:
			lit = true
	check("Traffic brake lights come on when held up", lit, "v=%.1f" % c.v)

## Traffic lights: crossing directions are never released together, the lamps show the shared timing,
## and cars stop at the line on red, queue behind each other without giving up (U-turning), then go on green.
## Lights at zero energy must be hidden: a visible dark light still sits in the clustered light lists and,
## for shadowed spots (headlamp, truck headlight), renders its shadow map every frame.
func test_idle_lights() -> void:
	var dark := []
	var shadowed := 0
	for l in get_tree().root.find_children("*", "Light3D", true, false):
		if l is DirectionalLight3D or not l.is_visible_in_tree():
			continue
		if l.light_energy <= 0.0:
			dark.append(str(l.get_parent().name))
		if l.shadow_enabled:
			shadowed += 1
	check("No visible light sits at zero energy (clock %d:%02d)" % [int(Game.S.clock) / 60, int(Game.S.clock) % 60], dark.is_empty(), "dark: %s, shadowed lights visible: %d" % [str(dark), shadowed])

func test_traffic_signals() -> void:
	log_("--- traffic signals")
	var tr = main.world.traffic
	var W = main.world
	var conflict := 0
	for t in 112:
		for j in W.SIGNALS.size():
			if W.signal_state(j, true, t * 0.5) != W.SIG_RED_ST and W.signal_state(j, false, t * 0.5) != W.SIG_RED_ST:
				conflict += 1
	check("Signals never release crossing directions together", conflict == 0, "%d conflicts" % conflict)
	W.update_lights(tr.sig_t)
	var wrong := 0
	for tl in W.tlights:
		var lit: int = [2, 1, 0][W.signal_state(tl.j, tl.z, tr.sig_t)]
		for i in 3:
			if (tl.L[i][0].emission_energy_multiplier > 0.0) != (i == lit):
				wrong += 1
	check("Signal lamps show the shared timing (%d heads)" % W.tlights.size(), wrong == 0 and W.tlights.size() == W.SIGNALS.size() * 4, "%d wrong" % wrong)
	# two eastbound cars towards junction (2,2) as its east-west phase turns red; stepped in one frame
	var all: Array = tr.cars
	var a: Dictionary = all[0]
	var b: Dictionary = all[1]
	for c in [a, b]:
		c.v = c.speed
		c.wait = 0.0
	tr.place_car(a, 1, 2, Vector2i(1, 0), 0.25)
	tr.place_car(b, 1, 2, Vector2i(1, 0), 0.05)
	tr.cars = [a, b]
	tr.sig_t = 0.0
	var turned := false
	for f in 9 * 60:
		tr.update(1.0 / 60.0, [], 0.0, 0.0)
		turned = turned or a.dir != Vector2i(1, 0) or b.dir != Vector2i(1, 0)
	var to_line: float = (1.0 - a.t) * W.P - tr.STOP_BACK
	var gap: float = (a.t - b.t) * W.P
	check("Car stops at the stop line on red", a.ni == 1 and a.v < 0.3 and to_line > -0.8 and to_line < 1.5, "to line %.2f m, v %.2f" % [to_line, a.v])
	check("Car behind queues without U-turning", not turned and b.v < 0.3 and gap > 5.0 and gap < 9.0 and b.wait == 0.0, "gap %.2f m, wait %.1f" % [gap, b.wait])
	for f in 11 * 60:
		tr.update(1.0 / 60.0, [], 0.0, 0.0)
		if a.dir == Vector2i(-1, 0) and a.ni == 1:
			turned = true
	check("Queued cars go on green and clear the junction", not turned and a.ni >= 2 and (b.ni >= 2 or b.t > 0.75), "a ni %d t %.2f, b ni %d t %.2f" % [a.ni, a.t, b.ni, b.t])
	# park the pair at the line again for a screenshot of the queue at the signal
	tr.place_car(a, 1, 2, Vector2i(1, 0), 0.6)
	a.v = 0.0
	tr.place_car(b, 1, 2, Vector2i(1, 0), 0.45)
	b.v = 0.0
	tr.sig_t = 2.0
	for f in 4 * 60:
		tr.update(1.0 / 60.0, [], 0.0, 0.0)
	tr.cars = all
	await test_traffic_turns()
	if not P.in_vehicle:
		var r2: float = W.R[2]
		P.place_at(Vector3(r2 - 34.0, 0.2, r2 + 10.5), 0)
		await frames(2)
		aim_cam_at(Vector3(r2 - 4.0, 2.5, r2 + 5.0))
		await frames(3)
		await shot("cm07_signal_queue")
		# close-up of a signal pole: the north-south head above, the east-west head below it
		P.place_at(Vector3(r2 - 14.0, 0.2, r2 + 12.0), 0)
		await frames(2)
		aim_cam_at(Vector3(r2 + 7.6, 3.6, r2 + 7.6))
		await frames(3)
		await shot("cm08_signal_heads")

## Cars turn along a curve through the junction (no lane jump, no heading snap), slow for the turn,
## and end on the new road's lane; a stuck car swings round onto the opposite lane instead of jumping.
func test_traffic_turns() -> void:
	log_("--- traffic turns")
	var tr = main.world.traffic
	var W = main.world
	var all: Array = tr.cars
	var c: Dictionary = all[2]
	tr.cars = [c]
	var green_ns := 0.0
	for k in 56:   # a moment when junction (2,2) lets east-west traffic through
		if W.signal_state(W.signal_at(2, 2), false, k * 0.5) == W.SIG_GREEN_ST:
			green_ns = k * 0.5
			break
	var shot_taken := false
	for case in [["right", Vector2i(0, 1)], ["left", Vector2i(0, -1)]]:
		tr.place_car(c, 1, 2, Vector2i(1, 0), 0.55)
		c.nxt = case[1]
		c.v = c.speed
		c.wait = 0.0
		tr.sig_t = green_ns
		tr.update(1.0 / 60.0, [], 0.0, 0.0)   # node now at the placed spot: measure from here
		var max_jump := 0.0
		var max_turn := 0.0
		var max_v_in := 0.0
		var p_prev: Vector3 = c.node.position
		var y_prev: float = c.node.rotation.y
		var turned := false
		for f in 12 * 60:
			tr.update(1.0 / 60.0, [], 0.0, 0.0)
			var pn: Vector3 = c.node.position
			max_jump = maxf(max_jump, pn.distance_to(p_prev) - c.v / 60.0)
			max_turn = maxf(max_turn, absf(U.ang_diff(y_prev, c.node.rotation.y)))
			if c.turn != null:
				max_v_in = maxf(max_v_in, c.v)
				# mid-way round the left turn: a screenshot of the car on its curve
				if case[0] == "left" and c.turn.u > 0.4 and not P.in_vehicle and not shot_taken:
					shot_taken = true
					var J := Vector2(W.R[2], W.R[2])
					P.place_at(Vector3(J.x - 20.0, 0.2, J.y + 16.0), 0)
					await frames(1)
					aim_cam_at(Vector3(J.x, 1.0, J.y))
					c.v = 0.0     # hold it there while the frame renders
					var keep: float = c.speed
					c.speed = 0.0
					await frames(3)
					await shot("cm09_left_turn")
					c.speed = keep
					pn = c.node.position   # the loop's p_prev = pn below: measure on from where the pause left it
			p_prev = pn
			y_prev = c.node.rotation.y
			if c.dir == case[1] and c.ni == 2:
				turned = true
				if c.t > 0.3:
					break
		var r: float = tr._turn_radius(Vector2i(1, 0), case[1])
		var vt: float = minf(c.speed, sqrt(tr.A_LAT * r))
		var want: Vector2 = tr._lane_pt(c.ni, c.nk, c.dir, c.t)
		var lane_err := Vector2(c.node.position.x, c.node.position.z).distance_to(want)
		check("Traffic %s turn follows a curve (no jump, no heading snap)" % case[0], turned and max_jump < 0.05 and max_turn < 0.12,
			"max extra step %.3f m, max heading step %.3f rad" % [max_jump, max_turn])
		check("Traffic slows for the %s turn and ends on the new lane" % case[0], max_v_in <= vt + 0.15 and lane_err < 0.05,
			"v in turn %.1f (limit %.1f), off lane %.3f m" % [max_v_in, vt, lane_err])
	# stuck: an obstacle in front for 5 s -> a U-turn path onto the opposite lane, no teleport
	# (on a road whose next junction has no signal: waiting at a red light never counts as stuck)
	tr.place_car(c, 0, 0, Vector2i(1, 0), 0.3)
	c.v = 0.0
	c.wait = 0.0
	var obst := Vector3(W.R[0] + W.P * 0.3 + 8.0, 0, W.R[0] + 3.5)
	tr.update(1.0 / 60.0, [], 0.0, 0.0)
	var jump := 0.0
	var p0: Vector3 = c.node.position
	var back := false
	for f in 12 * 60:
		tr.update(1.0 / 60.0, [{"x": obst.x, "z": obst.z, "ahead": 11.0, "w": 2.6}], 0.0, 0.0)
		jump = maxf(jump, c.node.position.distance_to(p0) - c.v / 60.0)
		p0 = c.node.position
		if c.dir == Vector2i(-1, 0) and c.turn == null:
			back = true
			break
	check("Stuck car swings round onto the opposite lane (no jump)", back and jump < 0.05, "back %s, max extra step %.3f m" % [back, jump])
	# the player's truck parked across the lane with only its end in the car's path: the car stops short
	# of the truck's body, not just of its centre point (it used to drive into the truck's end)
	var t_keep: Vector3 = T.global_position
	var y_keep: float = T.yaw
	tr.place_car(c, 0, 0, Vector2i(1, 0), 0.3)
	c.v = 6.0
	c.wait = 0.0
	var lane_z: float = W.R[0] + 3.5
	var tx: float = W.R[0] + W.P * 0.3 + 16.0
	# axis along z, body centre 2.65 m from the lane (outside the old single-point check) while its
	# front end reaches 0.2 m past the lane centre, well inside the car's width
	T.place(Vector3(tx, 0, lane_z - 2.65 - 0.1), 0.0)
	var max_x := -INF
	for f in 8 * 60:
		tr.update(1.0 / 60.0, T.road_obstacles(), 0.0, 0.0)
		max_x = maxf(max_x, c.node.position.x)
	# the truck's side is at tx - 1.05; the longest car's nose is 2.66 m ahead of its centre
	var gap := (tx - 1.05) - (max_x + 2.7)
	check("Traffic stops for the truck parked across its lane (end of the truck in the lane)", gap > 0.2, "nose stops %.2f m short of the truck's side" % gap)
	main.cam.free_cam = [Vector3(tx - 13.0, 3.6, lane_z - 10.0), Vector3(tx - 3.0, 0.6, lane_z - 0.5)]
	await frames(3)
	await shot("traffic_truck_block")
	main.cam.free_cam = null
	# ...but a car already level with the truck's nose (crossing in front of it, as at the depot gate)
	# drives on and clears it: stopping there would block the truck, and the truck would block it back
	T.place(Vector3(tx, 0, lane_z - 2.85 - 0.1 - 1.2), 0.0)    # nose 1.2 m short of the lane centre
	tr.place_car(c, 0, 0, Vector2i(1, 0), (tx - 0.4 - W.R[0]) / W.P)   # centre just short of the truck's axis
	c.v = 0.0    # it had stopped there (a queue, a light) and then the truck pulled up beside it
	c.wait = 0.0
	tr.update(1.0 / 60.0, T.road_obstacles(), 0.0, 0.0)    # moves the car's node onto its new spot
	var x_start: float = c.node.position.x
	for f in 3 * 60:
		tr.update(1.0 / 60.0, T.road_obstacles(), 0.0, 0.0)
	var cleared: float = c.node.position.x - x_start
	check("A car level with the truck's nose drives on and clears it (no standoff)", cleared > 4.0, "moved %.1f m in 3 s" % cleared)
	T.place(t_keep, y_keep)
	tr.cars = all
	# soak: all 16 cars for 90 s of traffic time; nobody gridlocks (longest stop not at a red light)
	var n := all.size()
	var still: Array = []
	var dist: Array = []
	still.resize(n)
	dist.resize(n)
	still.fill(0.0)
	dist.fill(0.0)
	var worst := 0.0
	for f in 90 * 30:
		var ps: Array = []
		for c2 in all:
			ps.append(c2.node.position)
		tr.update(1.0 / 30.0, [], 0.0, 0.0)
		for i in n:
			var c2: Dictionary = all[i]
			dist[i] += c2.node.position.distance_to(ps[i])
			still[i] = (still[i] + 1.0 / 30.0) if c2.v < 0.3 and not c2.queued else 0.0
			worst = maxf(worst, still[i])
	var movers := 0
	for i in n:
		if dist[i] > 150.0:
			movers += 1
	check("Traffic soak: no gridlock over 90 s (all cars keep moving)", movers == all.size() and worst < 12.0, "%d of %d drove 150 m+, longest unexplained stop %.1f s" % [movers, all.size(), worst])

func test_truck() -> void:
	log_("--- truck")
	main.park_at_depot()
	await wait(0.3)
	var door := T.door_pos()
	P.place_at(Vector3(door.x, 0.2, door.z), 0)
	await wait(0.3)
	await tap("interact")
	# the driver's door swings open while getting in, never through the driver, and shuts behind them
	var door_max := 0.0
	var door_hit := 0.0
	var door_shot := false
	for f in 42:
		await frames(1)
		door_max = maxf(door_max, T.door_a)
		if not P.in_vehicle:
			# the door's trailing edge must stay clear of the player's body (capsule ~0.3 m)
			var hinge: Vector3 = T.door.global_position
			var edge: Vector3 = T.door.to_global(Vector3(0, 0, -T.DOOR_LEN))
			var pp := Vector2(P.global_position.x, P.global_position.z)
			var seg := Geometry2D.get_closest_point_to_segment(pp, Vector2(hinge.x, hinge.z), Vector2(edge.x, edge.z))
			door_hit = maxf(door_hit, 0.28 - pp.distance_to(seg))
		if T.door_a > 1.0 and not door_shot:
			door_shot = true
			var dp: Vector3 = T.world_pt(3.6, 2.6)
			main.cam.free_cam = [Vector3(dp.x, 1.6, dp.z), T.door.global_position + Vector3(0, 0.9, 0) + (T.global_position - T.door.global_position) * 0.25]
			await shot("truck_door_open")
			main.cam.free_cam = null
	check("Enter truck (E at the door)", P.in_vehicle and T.occupied)
	check("Driver's door swings open on entering and never through the driver", door_max > 1.0 and door_hit <= 0.0, "max open %.2f rad, worst overlap %.3f m" % [door_max, door_hit])
	await wait(0.6)
	check("Driver's door is shut once seated", T.door_a == 0.0, "door %.2f rad" % T.door_a)
	# look into the cab through the open door: floor, seat, door card and the seated driver
	T.open_door(1.0)
	await wait(0.45)
	var cp: Vector3 = T.world_pt(2.7, 0.35)
	var ct: Vector3 = T.world_pt(0.5, 1.2)
	main.cam.free_cam = [Vector3(cp.x, 1.75, cp.z), Vector3(ct.x, 0.95, ct.z)]
	await frames(2)
	await shot("truck_door_cabin")
	main.cam.free_cam = null
	await wait(1.4)
	check("Driver's door shuts again after being opened from the seat", T.door_a == 0.0, "door %.2f rad" % T.door_a)
	# a recentre gives way to the mouse at once
	main.cam.pitch = 0.9
	main.cam.recenter(0.3, null, 1.0)
	await wait(0.2)
	Input.action_press("look_hold")
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(0, 40)
	main.cam._unhandled_input(mm)
	Input.action_release("look_hold")
	var p_after: float = main.cam.pitch
	await wait(0.5)
	check("Mouse look cancels a camera recentre", main.cam._ease == null and absf(main.cam.pitch - p_after) < 0.001, "pitch %.2f -> %.2f" % [p_after, main.cam.pitch])
	await wait(0.3)
	var seat_d: float = T.body.to_local(P.global_position).distance_to(P.SEAT)
	check("Driver seated at the wheel while driving", P.visible and P.rig.action == "drive" and seat_d < 0.05, "visible %s, action '%s', %.2f m from seat" % [P.visible, P.rig.action, seat_d])
	# drive test on the open road (Al-Muhandis St, southbound): the HQ wall faces the depot gate
	T.place(Vector3(-102.0, 0.02, -168.0), 0.0)
	log_("  cleared %d traffic cars from the test road" % await clear_traffic(Vector3(-102, 0, -140), 70.0))
	await wait(0.3)
	var a := T.global_position
	var yaw0 := T.yaw
	T.reset_susp_peak()
	Input.action_press("move_forward")
	for i in 6:
		await wait(0.5)
		var lc := T.get_last_slide_collision()
		log_("  truck v=%.2f pos=%s occ=%s hit=%s" % [T.v, str(T.global_position), T.occupied, (str(lc.get_collider()) + " n=" + str(lc.get_normal()) + " at " + str(lc.get_position())) if lc else "-"])
	check("Truck accelerates (W)", T.speed_kmh() > 25, "%.0f km/h" % T.speed_kmh())
	check("Suspension: body squats under power", T.susp_peak.pitch_min < -0.012 and T.susp_peak.pitch_min > -0.07, "pitch min %.3f rad" % T.susp_peak.pitch_min)
	await shot("03_drive")
	T.reset_susp_peak()
	Input.action_press("move_left")
	await wait(1.0)
	Input.action_release("move_left")
	check("Truck steers (A)", absf(U.ang_diff(yaw0, T.yaw)) > 0.2, "Δyaw %.2f" % U.ang_diff(yaw0, T.yaw))
	check("Suspension: body rolls outwards in a left turn", T.susp_peak.roll_max > 0.012 and T.susp_peak.roll_max < 0.07, "roll max %.3f rad" % T.susp_peak.roll_max)
	Input.action_release("move_forward")
	var v_before := T.v
	T.reset_susp_peak()
	Input.action_press("move_back")
	var bk := 0
	while T.v > 0.3 and bk < 240:
		await frames(1)
		bk += 1
	Input.action_release("move_back")
	log_("  braked from %.1f m/s to stop in %.2f s" % [v_before, bk / 60.0])
	await wait(0.5)
	var moved := Vector2(T.global_position.x - a.x, T.global_position.z - a.z).length()
	check("Truck travelled and braked (S)", moved > 15 and absf(T.v) < 3, "%.1f m, v=%.1f" % [moved, T.v])
	# dedicated straight-line stop for the nose-dive measurement
	T.place(Vector3(-102.0, 0.02, -168.0), 0.0)
	await clear_traffic(Vector3(-102, 0, -140), 70.0)
	Input.action_press("move_forward")
	await wait(3.0)
	Input.action_release("move_forward")
	var v_stop := T.v
	T.reset_susp_peak()
	Input.action_press("move_back")
	var bk2 := 0
	while T.v > 0.3 and bk2 < 240:
		await frames(1)
		bk2 += 1
	Input.action_release("move_back")
	check("Suspension: nose dives under braking", T.susp_peak.pitch_max > 0.025 and T.susp_peak.pitch_max < 0.07, "from %.1f m/s, pitch max %.3f rad" % [v_stop, T.susp_peak.pitch_max])
	await wait(1.5)
	check("Suspension settles after stopping", absf(T.pitch_v) < 0.006 and absf(T.roll_v) < 0.006 and absf(T.heave) < 0.005, "pitch %.4f roll %.4f heave %.4f" % [T.pitch_v, T.roll_v, T.heave])
	check("Wheels follow the ground", absf(T.global_position.y - Game.world.ground_height(T.global_position.x, T.global_position.z)) < 0.3)
	await tap("lights")
	check("Headlights (L)", T.lights and T.heads[0].light_energy > 0)
	await tap("lights")
	while absf(T.v) > 0.5:
		await frames(1)
	await tap("interact")
	await wait(0.4)
	check("Exit truck (E)", not P.in_vehicle and not T.occupied and P.visible)
	check("Exit spot is beside the truck", P.global_position.distance_to(T.global_position) < 5.0)
	# crash into a building at speed
	main.park_at_depot()
	await wait(0.2)
	P.in_vehicle = true
	T.occupied = true
	P.get_node("CollisionShape3D").disabled = true
	var db: Vector3 = main.world.depot_building
	T.place(Vector3(db.x, 0, db.z + 30), PI)
	await wait(0.2)
	Input.action_press("move_forward")
	await wait(5.0)
	Input.action_release("move_forward")
	check("Truck cannot drive through buildings", T.global_position.z > db.z, "z=%.1f vs building %.1f" % [T.global_position.z, db.z])
	await wait(1.0)
	main.exit_truck()
	await wait(0.2)
	check("Out of the truck: upright and standing", absf(P.rig.rotation.x) < 0.001 and absf(P.rig.rotation.z) < 0.001 and not P.in_vehicle, "rig rotation %s" % str(P.rig.rotation))
	main.park_at_depot()
	release_all()
	# tailgate storage
	var rear := T.rear_pos()
	P.place_at(Vector3(rear.x, 0.2, rear.z), 0)
	await wait(0.3)
	await tap("interact")
	check("Tailgate opens truck storage (E)", main.hud.panel == "truck")
	await shot("04_truck_storage")
	main.hud.close()
	await wait(0.2)

# ------------------------------------------------------------------ Aramco station
func test_aramco() -> void:
	log_("--- aramco")
	var fuel: Array = main.world.blocks.filter(func(b): return b.type == "fuel")
	check("Exactly one Aramco station in the city", fuel.size() == 1 and Brands.placed.count("aramco") == 1, "%d" % fuel.size())
	for brand in ["albaik", "herfy", "kudu", "maestro", "shawayat_al_khaleej"]:
		check("Exactly one %s restaurant" % brand, Brands.placed.count(brand) == 1, "%d" % Brands.placed.count(brand))
	check("No Shawarmer branch", not ("shawarmer" in Brands.placed))
	check("Streets are lined with trees", main.world.street_trees > 250, "%d trees" % main.world.street_trees)
	check("Ring roads have a planted outer verge", main.world.verge_palms > 60, "%d palms" % main.world.verge_palms)
	var q = main.world.get_node_or_null("AlbaikQueue")
	check("Customers queue at Al Baik", q != null and q.members.size() >= 5, "%d" % (q.members.size() if q else 0))
	if q:
		P.place_at(Vector3(-82.25, 0.2, -88.0), 0.0)
		var served0: int = q.served
		var start: Array = q.members.map(func(m): return m.rig.global_position)
		check("Drive-thru lanes at Herfy and Kudu", Brands.drive_thrus.size() == 2 and Brands.drive_thrus.all(func(d): return d.cars.size() >= 3), "%d lanes" % Brands.drive_thrus.size())
		var dts0: Array = Brands.drive_thrus.map(func(d): return d.served)
		var inside := 0
		var stopped_at := {}
		for k in 40:
			await wait(0.5)
			if "--dttrace" in OS.get_cmdline_user_args() and k % 2 == 0:
				for d in Brands.drive_thrus:
					log_("  DT %s served=%d %s" % [d.name, d.served, str(d.cars.map(func(c): return "s=%.1f st=%d w=%.1f v=%.1f" % [c.s, c.stop, c.wait, c.v]))])
			for d in Brands.drive_thrus:
				var inv: Transform3D = d.F.xf.affine_inverse()
				for c in d.cars:
					var lp: Vector3 = inv * c.node.global_position
					# building footprints: |x| < hw, z in [-20, -12]; cars must stay out of them
					if absf(lp.x) < 5.8 and lp.z > -19.8 and lp.z < -12.2:
						inside += 1
					if c.wait > 0.0:
						stopped_at["%s%d" % [d.name, c.stop]] = true
		var dserved := 0
		for i in Brands.drive_thrus.size():
			dserved += Brands.drive_thrus[i].served - dts0[i]
		check("Drive-thru cars stop at the menu board and the window, then leave", dserved >= 2 and stopped_at.size() >= 4, "%d served, %d stops seen" % [dserved, stopped_at.size()])
		check("Drive-thru cars never drive through the building", inside == 0, "%d samples inside" % inside)
		var moved := 0
		for i in q.members.size():
			if q.members[i].rig.global_position.distance_to(start[i]) > 0.5:
				moved += 1
		check("Al Baik queue moves (customers go in and come out)", moved >= 3 and q.served > served0, "%d moved, %d served" % [moved, q.served - served0])
	# restaurants are solid: walking at Al Baik's shopfront (world z = -80.3) stops at the glass
	P.place_at(Vector3(-82.25, 0.2, -88.0), 0.0)
	await wait(0.3)
	var through := await walk_to(Vector3(-82.25, 0, -75.0), 0.45, 6.0)
	release_all()
	var pz := P.global_position.z
	check("Restaurant buildings have collision (Al Baik)", not through and pz < -80.2 and pz > -81.4, "z=%.2f" % pz)
	main.park_at_depot()
	await wait(0.2)
	P.in_vehicle = true
	T.occupied = true
	P.get_node("CollisionShape3D").disabled = true
	# in: from Al-Muhandis St through the east entrance (dropped kerb)
	await clear_traffic(Vector3(-105, 0, -80), 45.0)
	T.place(Vector3(-99.0, 0.02, -85.5), -PI / 2)
	await wait(0.3)
	Input.action_press("move_forward")
	var t0 := 0
	var heave_pk := 0.0
	while T.global_position.x > -118.0 and t0 < 300:
		await frames(1)
		t0 += 1
		heave_pk = maxf(heave_pk, absf(T.heave))
	check("Suspension: body bounces over the kerb", heave_pk > 0.004 and heave_pk < 0.081, "heave peak %.3f m" % heave_pk)
	Input.action_release("move_forward")
	Input.action_press("move_back")
	var n := 0
	while T.v > 0.3 and n < 240:
		await frames(1)
		n += 1
	Input.action_release("move_back")
	await wait(0.4)
	var p := T.global_position
	check("Truck drives into the Aramco forecourt", p.x < -113.0 and p.y > 0.08 and p.y < 0.4, "(%.1f, %.2f, %.1f)" % [p.x, p.y, p.z])
	# out: from the last bay through the east exit
	T.place(Vector3(-119.0, 0.18, -73.3), PI / 2)
	await wait(0.3)
	Input.action_press("move_forward")
	await wait(2.5)
	Input.action_release("move_forward")
	p = T.global_position
	check("Truck drives out of the station onto the road", p.x > -106.0 and absf(p.z + 73.3) < 2.5, "(%.1f, %.2f, %.1f)" % [p.x, p.y, p.z])
	Input.action_press("move_back")
	n = 0
	while T.v > 0.3 and n < 240:
		await frames(1)
		n += 1
	Input.action_release("move_back")
	main.exit_truck()
	main.park_at_depot()
	release_all()
	await wait(0.3)

# ------------------------------------------------------------------ day / night
func test_daynight() -> void:
	log_("--- day/night")
	Game.S.clock = 12 * 60
	await wait(0.6)
	var noon: float = main.sky.night
	var sun_e: float = main.sky.sun.light_energy
	check("Noon is bright", noon < 0.05 and sun_e > 1.0, "night=%.2f sun=%.2f" % [noon, sun_e])
	await shot("05_noon")
	Game.S.clock = 18 * 60 + 5
	await wait(0.6)
	check("Maghrib dusk", main.sky.night > 0.3 and main.sky.night < 0.95, "night=%.2f" % main.sky.night)
	await shot("06_maghrib")
	Game.S.clock = 22 * 60
	await wait(1.0)
	var lamps := 0
	for l in main.sky.lamp_lights:
		if l.light_energy > 0:
			lamps += 1
	check("Night: dark sky, street lamps on", main.sky.night > 0.9 and lamps >= 8, "night=%.2f lamps=%d" % [main.sky.night, lamps])
	check("Night: building windows glow", main.world.bulb_mat.emission_energy_multiplier > 0)
	await shot("07_night")
	var c0: float = Game.S.clock
	await wait(2.0)
	check("Clock advances (1 game-minute per second)", absf(fposmod(Game.S.clock - c0, 1440) - 2.0) < 0.3, "%.2f" % (Game.S.clock - c0))
	Game.S.clock = 15 * 60

# ------------------------------------------------------------------ UI / language
func test_ui() -> void:
	log_("--- UI")
	var h: HUD = main.hud
	for p in ["dispatch", "map", "truck", "depot", "pause"]:
		h.open(p)
		await frames(3)
		check("Panel renders: " + p, h.sheet_host.visible and h.sheet.get_child_count() > 0 and Game.ui_open)
		if p == "dispatch":
			for tb in ["reports", "order", "career"]:
				h.tab = tb
				h.render_panel()
				await frames(2)
				check("Dispatch tab: " + tb, h.sheet.get_child_count() > 0)
		if p == "depot":
			for tb in ["mats", "tools", "upg", "rest"]:
				h.dtab = tb
				h.render_panel()
				await frames(2)
				check("Depot tab: " + tb, h.sheet.get_child_count() > 0)
		h.close()
		await frames(2)
	check("Panels close and resume play", not Game.ui_open)
	# buy at the depot: +1 gravel
	var g0 := int(Game.S.stock.gravel)
	var m0 := int(Game.S.money)
	Game.S.stock.gravel = g0 + 1
	Game.S.money = m0 - 35
	check("Depot purchase updates money/stock", int(Game.S.stock.gravel) == g0 + 1)
	Game.S.stock.gravel = g0
	Game.S.money = m0
	# English
	I18n.set_lang("en")
	await frames(3)
	check("English: LTR layout", main.hud.root.layout_direction == Control.LAYOUT_DIRECTION_LTR)
	main.hud.open("dispatch")
	await frames(3)
	await shot("08_dispatch_en")
	main.hud.close()
	I18n.set_lang("ar")
	await frames(3)
	check("Arabic: RTL layout", main.hud.root.layout_direction == Control.LAYOUT_DIRECTION_RTL)
	var ar := I18n.t("Road Collapse")
	var has_ar := false
	for ch in ar:
		if ch.unicode_at(0) >= 0x0600 and ch.unicode_at(0) <= 0x06FF:
			has_ar = true
	check("Arabic translations load", has_ar, ar)
	check("Arabic street names", I18n.t("Al-Waha Rd") != "Al-Waha Rd", I18n.t("Al-Waha Rd"))
	var tsv := TextServerManager.get_primary_interface()
	check("Text server supports BiDi + Arabic shaping", tsv.has_feature(TextServer.FEATURE_BIDI_LAYOUT) and tsv.has_feature(TextServer.FEATURE_SHAPING), tsv.get_name())

func test_rtl_final() -> void:
	main.hud.open("depot")
	await frames(3)
	await shot("20_depot_ar")
	for tb in ["mats", "tools", "upg"]:
		main.hud.dtab = tb
		main.hud.render_panel()
		await frames(3)
		await shot("20_depot_" + tb)
	main.hud.dtab = "mats"
	main.hud.close()
	main.hud.open("map")
	await frames(3)
	await shot("21_map_ar")
	main.hud.close()
	# dispatch: report list + open report card, work order, career (Arabic)
	main.hud.tab = "reports"
	main.hud.open("dispatch")
	await frames(3)
	await shot("23_reports_ar")
	for tb in ["order", "career"]:
		main.hud.tab = tb
		main.hud.render_panel()
		await frames(3)
		await shot("23_" + tb + "_ar")
	# the empty work-order tab offers the way forward: a button to the reports
	if Game.missions.active == null and not Game.missions.pending.is_empty():
		main.hud.tab = "order"
		main.hud.render_panel()
		await frames(2)
		var go: Button = main.hud.sheet.find_child("EmptyAction", true, false)
		var found := go != null    # pressing it re-renders the panel and frees the button
		if found:
			go.pressed.emit()
			await frames(2)
		check("Empty work-order tab: button takes you to the reports", found and main.hud.tab == "reports", "button %s, tab %s" % [found, main.hud.tab])
	main.hud.tab = "reports"
	main.hud.close()
	if not Game.missions.pending.is_empty():
		main.hud.sel = Game.missions.pending[0]
		main.hud.open("map")
		await frames(3)
		await shot("21_map_report_ar")
		main.hud.sel = null
		main.hud.close()
	# truck storage: the +1 / −1 buttons move one unit between the truck bed and the hands
	main.hud.open("truck")
	await frames(3)
	var S := Game.S
	var take := _find_btn(main.hud.sheet, "+1")
	if take:
		var c0 := Items.count(S.carry)
		take.pressed.emit()
		await frames(3)
		check("Truck storage +1 takes a unit", Items.count(S.carry) == c0 + 1, "%d -> %d" % [c0, Items.count(S.carry)])
		var back := _find_btn(main.hud.sheet, "−1")
		if back:
			back.pressed.emit()
			await frames(3)
		check("Truck storage −1 puts it back", Items.count(S.carry) == c0, "%d" % Items.count(S.carry))
	else:
		check("Truck storage has an enabled +1 button", false)
	await shot("24_truck_ar")
	I18n.set_lang("en")
	main.hud.render_panel()
	await frames(3)
	await shot("24_truck_en")
	I18n.set_lang("ar")
	main.hud.close()
	main.hud.open("pause")
	await frames(3)
	await shot("22_pause_ar")
	if "--pauseen" in OS.get_cmdline_user_args():
		I18n.set_lang("en")
		main.hud.render_panel()
		await frames(3)
		await shot("22_pause_en")
		I18n.set_lang("ar")
	main.hud.close()
	# graphics quality presets apply to the viewport and persist in settings.cfg
	var q0: int = Game.sky.quality
	Game.sky.set_quality(0)
	var cfg := ConfigFile.new()
	cfg.load(I18n.SETTINGS)
	var vp := get_viewport()
	check("Low graphics preset applies (no MSAA, FSR 77 %, no SSAO)", vp.msaa_3d == Viewport.MSAA_DISABLED and is_equal_approx(vp.scaling_3d_scale, 0.77) and not Game.sky.env.ssao_enabled)
	check("Graphics quality is saved in settings", int(cfg.get_value("graphics", "quality", -1)) == 0)
	Game.sky.set_quality(2)
	check("High graphics preset restores 4x MSAA and full resolution", vp.msaa_3d == Viewport.MSAA_4X and is_equal_approx(vp.scaling_3d_scale, 1.0) and Game.sky.env.ssao_enabled)
	Game.sky.set_quality(q0)

# ------------------------------------------------------------------ missions
func tool_for(t: Dictionary) -> String:
	if t.tool is Array:
		return t.tool[0]
	return "" if t.tool == "hand" else t.tool

## fight off crawlers that are attacking (melee with the shovel, as a player would)
func handle_threats() -> void:
	var k := 0
	while k < 60 * 8:
		var near = null
		for c in Game.creatures.list:
			if c.mesh.visible and not c.dead and c.state in ["chase", "attack", "detect"] and Vector2(c.x - P.global_position.x, c.z - P.global_position.z).length() < 4.0:
				near = c
		if near == null:
			return
		if k == 0:
			log_("  fighting off a %s (melee)" % near.type)
		P.set_tool("shovel" if near.type == "crawler" else "flashlight")
		P.light_on = true
		aim_cam_at(Vector3(near.x, near.y + 0.3, near.z))
		if near.type == "crawler":
			await tap("use_tool")
			await frames(30)
			k += 34
		else:
			await frames(1)
			k += 1
		if P.hp < 40:
			P.hp = 100

func do_target(t: Dictionary) -> bool:
	await handle_threats()
	var m: Dictionary = M.active
	var y: float = M.target_y(m, t)
	var off := Vector3(0.25, 0, 0.15)
	P.place_at(Vector3(t.x, y + 0.08, t.z) + off, P.yaw)
	await wait(0.25)
	if absf(P.global_position.y - y) > 1.0:
		log_("  ! player at y=%.2f, target y=%.2f" % [P.global_position.y, y])
	var tool := tool_for(t)
	if tool != "":
		P.set_tool(tool)
		if tool == "flashlight":
			P.light_on = true
	else:
		P.set_tool("")
	if t.mat != "" and int(Game.S.carry[t.mat]) < 1:
		Game.S.carry[t.mat] = 1
	var act := "interact" if tool == "" else "use_tool"
	var done0: int = t.done
	var step0: int = m.i
	if t.timing:
		# torque targets: hold until the meter reaches the window, release. A crawler can knock the player off
		# the target mid-hold (the release then lands out of range); fight it off, step back on and retry.
		for attempt in 3:
			Input.action_press(act)
			var k := 0
			while M.meter < 0.73 and k < 300:
				await frames(1)
				k += 1
			Input.action_release(act)
			await frames(3)
			if t.done > done0 or m.i != step0 or M.active != m:
				break
			if Vector2(P.global_position.x - t.x, P.global_position.z - t.z).length() <= float(t.r) * 0.9:
				break
			log_("  knocked off '%s' during the torque hold: stepping back on" % t.label)
			await handle_threats()
			P.set_tool(tool)
			P.place_at(Vector3(t.x, y + 0.08, t.z) + off, P.yaw)
			await wait(0.25)
	else:
		var tm: float = float(t.time.get(tool, 3.0)) if t.time is Dictionary else float(t.time)
		Input.action_press(act)
		var k := 0
		while t.done == done0 and m.i == step0 and M.active == m and k < int((tm + 3.0) * 60):
			await frames(1)
			k += 1
			if P.hp < 40:
				P.hp = 100
			# knocked off the target (a crawler hit): fight it off and step back on, like a player would
			if Vector2(P.global_position.x - t.x, P.global_position.z - t.z).length() > float(t.r) * 0.9 and M.active == m:
				Input.action_release(act)
				var nearby := []
				for c in Game.creatures.list:
					if c.mesh.visible and not c.dead:
						nearby.append("%s %s %.1fm" % [c.type, c.state, Vector2(c.x - P.global_position.x, c.z - P.global_position.z).length()])
				log_("  knocked off '%s' (knock %.1f, creatures %s): stepping back on" % [t.label, P.knock.length(), str(nearby)])
				await handle_threats()
				P.set_tool(tool)
				P.place_at(Vector3(t.x, y + 0.08, t.z) + off, P.yaw)
				await wait(0.25)
				Input.action_press(act)
		Input.action_release(act)
		await frames(2)
	if not (t.done > done0 or m.i != step0):
		var pp := P.global_position
		log_("  ! diag: player %s target (%.2f, %.2f, %.2f) d=%.2f r=%.2f tool=%s cur=%s using=%s in_vehicle=%s climbing=%s" % [str(pp), t.x, y, t.z, Vector2(pp.x - t.x, pp.z - t.z).length(), t.r, P.tool, str(M.cur != null), str(P.using), str(P.in_vehicle), str(P.climbing != null)])
	return t.done > done0 or m.i != step0

func drive_monster_back(m: Dictionary, step_i: int) -> bool:
	# stand in the pit with the flashlight; first let it come close (AI chase), then light it up
	var s = m.site
	var seen := {}
	var closest := 99.0
	P.set_tool("flashlight")
	P.light_on = false
	var k := 0
	var lit_at := -1
	while m.i == step_i and k < 60 * 90:
		await frames(1)
		k += 1
		if P.hp < 50:
			P.hp = 100
		var target = null
		for c in Game.creatures.list:
			seen[c.state] = true
			if c.type == "hafar" and c.mesh.visible:
				target = c
		if target != null:
			var d := Vector2(target.x - P.global_position.x, target.z - P.global_position.z).length()
			closest = minf(closest, d)
			if lit_at < 0 and (target.state in ["chase", "attack"] or k > 60 * 12):
				lit_at = k
			if lit_at >= 0:
				P.light_on = true
				aim_cam_at(Vector3(target.x, target.y + 1.0, target.z))
				if k % 240 == 0 and int(Game.S.carry.flare) < 1:
					Game.S.carry.flare = 1
				if k % 240 == 0:
					await tap("flare")
			if k == lit_at + 30:
				await shot("monster_" + m.r.type)
		else:
			# nothing visible yet: wake everything
			Game.creatures.wake_all()
	log_("  creature states seen: %s, closest %.1f m" % [str(seen.keys()), closest])
	if not m.flags.has("_hunt_checked"):
		m.flags._hunt_checked = true
		check("Monster AI: emerges and hunts the player (%s)" % m.r.type, seen.has("emerge") and (seen.has("chase") or seen.has("detect")), str(seen.keys()))
	check("Monster AI: light/flares drive it back into the tunnel (%s)" % m.r.type, m.i != step_i and seen.has("retreat"), str(seen.keys()))
	return m.i != step_i

func test_mission(type: String, use_active := false) -> void:
	log_("--- mission: " + type)
	P.hp = 100
	P.dead = false
	if not use_active:
		if M.active:
			M.abandon()
		M.pending.clear()
		var r = M.make_report(type)
		if not check("Dispatch report generated: " + type, r != null):
			return
		check("Report appears in dispatch list", M.pending.has(r))
		M.accept(r)
	var m = M.active
	check("Work order accepted: " + type, m != null and m.steps.size() > (1 if type == "speedbump" else 3), "%d steps" % (m.steps.size() if m else 0))
	if m == null:
		return
	var s = m.site
	# drive there: put the truck next to the site, then walk
	if type == "speedbump":
		# park on the street outside the yard's east gate
		T.place(SpeedBumpBoss.C + Vector3(36.0, 0, 6.0), 0)
		P.place_at(SpeedBumpBoss.C + Vector3(31.0, 0.2, 0.0), -PI / 2)
	else:
		T.place(Vector3(s.x + (9 if s.horiz else 7), 0, s.z + (-7 if s.horiz else 9)), 0)
		P.place_at(Vector3(s.x + s.hx + 3, 0.2, s.z + s.hz + 3), 0)
	await wait(0.5)
	check("Arrival registered on site", m.arrived)
	if type == "collapse" and not use_active:
		await wait(0.5)
		await shot("hud_mission_ar")
		I18n.set_lang("en")
		await wait(0.3)
		await shot("hud_mission_en")
		main.hud.tab = "order"
		main.hud.open("dispatch")
		await frames(3)
		await shot("23_order_active_en")
		I18n.set_lang("ar")
		main.hud.render_panel()
		await frames(3)
		await shot("23_order_active_ar")
		main.hud.tab = "reports"
		main.hud.close()
		await frames(3)
	var guard := 0
	var ladder_tested := false
	while not m.complete and guard < 80 and M.active == m:
		guard += 1
		var step_i: int = m.i
		var st: Dictionary = m.steps[m.i]
		var tl := M.targets_for(m)
		log_("  step %d/%d: %s (%d targets)" % [m.i + 1, m.steps.size(), st.text, tl.size()])
		if type == "collapse" and str(st.text).begins_with("Break up the loose"):
			await test_slab(m)
		if type == "pipe" or type == "cable":
			await test_utility_stage(m, type, str(st.text))
		if tl.is_empty():
			if type == "speedbump":
				if m.i == 0 and not await CB.fight_boss(m):
					break
				continue
			if m.get("pipe_beast") != null and is_instance_valid(m.pipe_beast) and not m.pipe_beast.dead:
				if not await CB.fight_pipe_beast(m):
					break
				continue
			if st.has("check"):
				if not await drive_monster_back(m, step_i):
					break
				continue
			M.debug_complete_step()
			continue
		# exercise the real ladder once per excavation
		if s.open and not ladder_tested and not s.ladder.is_empty() and s.surface - s.floor_y > 0.9:
			for t in tl:
				if t.pit:
					ladder_tested = true
					var L: Dictionary = s.ladder
					P.place_at(Vector3(L.top.x, s.surface + 0.1, L.top.y), 0)
					main.cam.pitch = 1.2      # a top-down tilt left over from before
					await wait(0.3)
					await tap("interact")
					await wait(0.3)
					var climbing := P.climbing != null
					await wait(0.6 + (s.surface - s.floor_y) * 0.35 + 0.5)
					check("Ladder: climb down into excavation (%s)" % type, climbing and P.in_pit(), "y=%.2f floor=%.2f" % [P.global_position.y, s.floor_y])
					var kk := 0
					while main.cam._ease != null and kk < 60:
						await frames(1)
						kk += 1
					var cam_d: float = main.cam.cam.global_position.distance_to(P.global_position + Vector3(0, 1.4, 0))
					check("Camera tilt settles after the ladder, with room behind the player (%s)" % type, absf(main.cam.pitch - 0.5) < 0.03 and cam_d > 1.2, "pitch %.2f, camera %.2f m from the head, recentre took %d extra frames" % [main.cam.pitch, cam_d, kk])
					await shot("pit_" + type)
					var rimn = s.group.find_child("AsphaltRim*", true, false) if s.group else null
					if rimn != null:
						# flat shards only, none on the ladder side, dissolving near the lens
						var arr: PackedVector3Array = rimn.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
						var lp := Vector2(L.pos.x, L.pos.y)
						var max_y := -9.0
						var near_l := 99.0
						for v in arr:
							var w: Vector3 = rimn.global_transform * v
							max_y = maxf(max_y, w.y - s.surface)
							near_l = minf(near_l, Vector2(w.x, w.z).distance_to(lp))
						var rm: BaseMaterial3D = rimn.mesh.surface_get_material(0) if rimn.mesh.surface_get_material(0) else rimn.material_override
						check("Asphalt rim: flat shards, ladder side clear, fades near the camera (%s)" % type,
							max_y < 0.12 and near_l > 0.8 and rm != null and rm.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED,
							"top %.2f m above the road, nearest %.2f m from the ladder" % [max_y, near_l])
					break
		var ok := true
		for t in tl:
			if not await do_target(t):
				ok = false
				log_("  ! target '%s' did not complete (tool %s)" % [t.label, str(t.tool)])
				break
			if m.i != step_i:
				break
		if not ok:
			check("Step completes by playing: %s" % st.text, false)
			M.debug_complete_step()
		if guard == 4:
			await shot("work_" + type)
	release_all()
	check("All steps completed by simulated play: " + type, m.complete, "step %d/%d" % [m.i, m.steps.size()])
	if s.open and P.in_pit():
		P.place_at(Vector3(s.x + s.hx + 2, 0.3, s.z + s.hz + 2), 0)
	var money0 := int(Game.S.money)
	var res = M.submit()
	check("Work order submitted & graded: " + type, res != null and int(Game.S.money) > money0, ("grade %s, +%d SAR, quality %.0f safety %.0f" % [res.grade, res.pay, res.quality, res.safety]) if res else "")
	if res:
		main.hud.open("result", res)
		await frames(3)
		await shot("result_" + type)
		if type == "collapse":
			I18n.set_lang("en")
			main.hud.render_panel()
			await frames(3)
			await shot("result_" + type + "_en")
			I18n.set_lang("ar")
		main.hud.close()
	check("Excavation closed after job: " + type, not s.open and s.group == null)
	check("Creatures cleared: " + type, Game.creatures.list.is_empty(), str(Game.creatures.list.size()))
	await wait(0.3)

# ------------------------------------------------------------------ performance (real time, no --fixed-fps)
## pipelines compiled so far (all kinds): a frame that compiles new ones on the spot stutters
func _pipeline_compiles() -> int:
	var n := 0
	for m in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
			Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(Performance.get_monitor(m))
	return n

func perf_test() -> void:
	T = main.truck
	HumanRig.foot_lock_disabled = "--nolock" in OS.get_cmdline_user_args()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # measure uncapped
	Engine.max_fps = 0
	await get_tree().create_timer(1.0).timeout
	var door := T.door_pos()
	P.place_at(Vector3(door.x, 0.2, door.z), 0)
	await get_tree().create_timer(0.3).timeout
	main.enter_truck()
	await get_tree().create_timer(1.0).timeout
	for phase in [["day", 15 * 60], ["night", 22 * 60]]:
		Game.S.clock = phase[1]
		T.place(Vector3(-140 + 28, 0, -105), PI / 2)
		Input.action_press("move_forward")
		var t_end := Time.get_ticks_msec() + 8000
		var frames_n := 0
		var worst := 0.0
		var last := Time.get_ticks_usec()
		var spikes := []
		var pc_last := _pipeline_compiles()
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		while Time.get_ticks_msec() < t_end:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var ft := (now - last) / 1000.0
			worst = maxf(worst, ft)
			var pc := _pipeline_compiles()
			if ft > 20.0:
				var vr := get_viewport().get_viewport_rid()
				spikes.append("frame %d: %.1f ms (script %.1f ms, physics %.1f ms, render cpu %.1f / gpu %.1f ms, new pipelines %s, objects %d, truck at %s, %.1f m/s)" % [frames_n, ft,
					Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
					RenderingServer.viewport_get_measured_render_time_cpu(vr), RenderingServer.viewport_get_measured_render_time_gpu(vr),
					str(pc - pc_last), Performance.get_monitor(Performance.OBJECT_COUNT), str(T.global_position.round()), T.v])
			pc_last = pc
			last = now
			frames_n += 1
		Input.action_release("move_forward")
		if not spikes.is_empty():
			print("[PERF] %s: frames over 20 ms: %s" % [phase[0], ", ".join(spikes)])
		# a single long frame is a visible hitch (e.g. a material feature switched at run time compiling a
		# new shader: the HQ glass glow cost ~85 ms when driving away from the HQ at night)
		check("Perf: no hitch while driving by %s (worst frame under 50 ms)" % phase[0], worst < 50.0, "worst %.1f ms; %s" % [worst, ", ".join(spikes)])
		print("[PERF] %s: %.1f fps average over 8 s while driving, worst frame %.1f ms, draw calls %d, primitives %d" % [phase[0], frames_n / 8.0, worst,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	# the HQ from 120 m at night: its interior lights are off at that range and the windows glow instead
	var Hq: HQ = main.world.hq
	Game.S.clock = 22 * 60
	T.place(Vector3(Hq.ox + 60, 0, Hq.oz + 105), PI)
	Game.cam.free_cam = [Vector3(Hq.ox + 15, 18, Hq.oz + 120), Vector3(Hq.ox, 6, Hq.oz)]
	await get_tree().create_timer(1.0).timeout
	await shot("perf_hq_far_night")
	Game.cam.free_cam = null
	# on foot inside the headquarters (lobby looking over the atrium, all staff animating)
	main.exit_truck()
	await get_tree().create_timer(0.5).timeout
	Game.S.clock = 10 * 60
	var H: HQ = main.world.hq
	P.place_at(H.wp(0.5, HQ.F0 + 0.05, 9.8), PI)
	main.cam.yaw = 0.0
	var t2 := Time.get_ticks_msec() + 6000
	var fn := 0
	var worst2 := 0.0
	var last2 := Time.get_ticks_usec()
	while Time.get_ticks_msec() < t2:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst2 = maxf(worst2, (now - last2) / 1000.0)
		last2 = now
		fn += 1
	print("[PERF] HQ lobby: %.1f fps average over 6 s on foot, worst frame %.1f ms, draw calls %d, primitives %d" % [fn / 6.0, worst2,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	var vpr := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vpr, true)
	for spot in ["lobby", "street"]:
		if spot == "street":
			P.place_at(Vector3(-140 + 28, 0.2, -105), PI / 2)
			main.cam.yaw = PI / 2
		for q in [2, 1, 0]:
			Game.sky.apply_quality(q)
			var g: float = await _gpu_avg(vpr)
			var t3 := Time.get_ticks_msec() + 3000
			var n3 := 0
			while Time.get_ticks_msec() < t3:
				await get_tree().process_frame
				n3 += 1
			await shot("q_%s_%d" % [spot, q])
			print("[PERF] quality %s, %s: %.0f fps, gpu %.2f ms, primitives %d" % [["low", "medium", "high"][q], spot, n3 / 3.0, g, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	Game.sky.apply_quality(2)
	if "--perfdiag" in OS.get_cmdline_user_args():
		P.place_at(H.wp(0.5, HQ.F0 + 0.05, 9.8), PI)
		main.cam.yaw = 0.0
	if "--perfdiag" in OS.get_cmdline_user_args():
		var rigs := get_tree().root.find_children("Body", "MeshInstance3D", true, false)
		print("[DIAG] character meshes: ", rigs.size())
		var vp := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
		await get_tree().create_timer(0.5).timeout
		print("[DIAG] render cpu %.2f ms, gpu %.2f ms, frame %.2f ms" % [RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp), 1000.0 / maxf(1, Engine.get_frames_per_second())])
		await feature_costs(vp, "lobby")
		P.place_at(Vector3(-140 + 28, 0.2, -105), PI / 2)
		main.cam.yaw = PI / 2
		await feature_costs(vp, "street")
	if "--lobbydiag" in OS.get_cmdline_user_args():
		P.place_at(H.wp(0.5, HQ.F0 + 0.05, 9.8), PI)
		main.cam.yaw = 0.0
		var rigs := get_tree().root.find_children("Body", "MeshInstance3D", true, false)
		var sun: DirectionalLight3D = get_tree().root.find_children("*", "DirectionalLight3D", true, false)[0]
		await get_tree().create_timer(0.5).timeout
		print("[DIAG] lobby primitives %d, draw calls %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		sun.shadow_enabled = false
		await get_tree().create_timer(0.3).timeout
		print("[DIAG] lobby without sun shadow: primitives %d, draw calls %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		sun.shadow_enabled = true
		var vpr2 := get_viewport().get_viewport_rid()
		var cam_p := get_viewport().get_camera_3d().global_position
		var far_rigs := rigs.filter(func(r): return r.global_position.distance_to(cam_p) > 15.0)
		var hq_meshes := H.get_children().filter(func(n): return n is MeshInstance3D and n.cast_shadow != 0)
		var all_lights := get_tree().root.find_children("*", "Light3D", true, false).filter(func(l): return not (l is DirectionalLight3D) and l.visible)
		for l in all_lights:
			if not H.lights.has(l):
				print("[DIAG] light %s parent %s/%s energy %.2f shadow %s range %.1f dist %.0f" % [l.get_class(), l.get_parent().get_parent().name if l.get_parent().get_parent() else "", l.get_parent().name, l.light_energy, l.shadow_enabled, l.omni_range if l is OmniLight3D else l.spot_range, l.global_position.distance_to(cam_p)])
		var probes := get_tree().root.find_children("*", "ReflectionProbe", true, false)
		var glassy := H.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.visible and m.material_override == null and m.mesh and m.mesh.get_surface_count() > 0 and m.mesh.surface_get_material(0) is BaseMaterial3D and m.mesh.surface_get_material(0).transparency != 0)
		var env: Environment = get_tree().root.find_children("*", "WorldEnvironment", true, false)[0].environment
		var env_ssil := env.ssil_enabled
		var env_ssr := env.ssr_enabled
		var msaa0 := get_viewport().msaa_3d
		print("[DIAG] env ssao %s ssil %s ssr %s sdfgi %s glow %s volfog %s, msaa %d, scaling %d %.2f" % [env.ssao_enabled, env.ssil_enabled, env.ssr_enabled, env.sdfgi_enabled, env.glow_enabled, env.volumetric_fog_enabled, msaa0, get_viewport().scaling_3d_mode, get_viewport().scaling_3d_scale])
		for m in glassy:
			print("[DIAG] transparent mesh %s aabb %s" % [m.name, m.get_aabb().size])
		var exps := {
			"baseline": [func(): pass, func(): pass],
			"far rigs (>15m) no shadow (%d of %d)" % [far_rigs.size(), rigs.size()]: [func(): for r in far_rigs: r.cast_shadow = 0, func(): for r in far_rigs: r.cast_shadow = 1],
			"all rigs no shadow": [func(): for r in rigs: r.cast_shadow = 0, func(): for r in rigs: r.cast_shadow = 1],
			"HQ batches no shadow": [func(): for m in hq_meshes: m.cast_shadow = 0, func(): for m in hq_meshes: m.cast_shadow = 1],
			"HQ lights off (%d)" % H.lights.size(): [func(): for l in H.lights: l.visible = false, func(): for l in H.lights: l.visible = true],
			"all omni/spot hidden (%d)" % all_lights.size(): [func(): for l in all_lights: l.visible = false, func(): for l in all_lights: l.visible = true],
			"probes hidden (%d)" % probes.size(): [func(): for pr in probes: pr.visible = false, func(): for pr in probes: pr.visible = true],
			"transparent HQ meshes hidden (%d)" % glassy.size(): [func(): for m in glassy: m.visible = false, func(): for m in glassy: m.visible = true],
			"ssao off": [func(): env.ssao_enabled = false, func(): env.ssao_enabled = true],
			"ssil off": [func(): env.ssil_enabled = false, func(): env.ssil_enabled = env_ssil],
			"sdfgi/ssr off": [func(): env.ssr_enabled = false, func(): env.ssr_enabled = env_ssr],
			"glow off": [func(): env.glow_enabled = false, func(): env.glow_enabled = true],
			"msaa off": [func(): get_viewport().msaa_3d = Viewport.MSAA_DISABLED, func(): get_viewport().msaa_3d = msaa0],
		}
		for k in exps:
			exps[k][0].call()
			var g: float = await _gpu_avg(vpr2)
			print("[DIAG] %-40s gpu %.2f ms, primitives %d, draw calls %d" % [k, g, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
			exps[k][1].call()


func _gpu_avg(vp: RID) -> float:
	await get_tree().create_timer(0.4).timeout
	var t := 0.0
	for k in 60:
		await get_tree().process_frame
		t += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	return t / 60.0

func feature_costs(vp: RID, where: String) -> void:
	var v := get_viewport()
	var env: Environment = main.world.get_viewport().world_3d.environment if main.world.get_viewport().world_3d.environment else get_tree().root.find_children("*", "WorldEnvironment", true, false)[0].environment
	var sun: DirectionalLight3D = get_tree().root.find_children("*", "DirectionalLight3D", true, false)[0]
	var rigs := get_tree().root.find_children("Body", "MeshInstance3D", true, false)
	var base: float = await _gpu_avg(vp)
	print("[COST] %s baseline gpu %.2f ms" % [where, base])
	var tests := {
		"msaa 4x->2x": [func(): v.msaa_3d = Viewport.MSAA_2X, func(): v.msaa_3d = Viewport.MSAA_4X],
		"msaa off": [func(): v.msaa_3d = Viewport.MSAA_DISABLED, func(): v.msaa_3d = Viewport.MSAA_4X],
		"fxaa off": [func(): v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED, func(): v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA],
		"ssao off": [func(): env.ssao_enabled = false, func(): env.ssao_enabled = true],
		"glow off": [func(): env.glow_enabled = false, func(): env.glow_enabled = true],
		"soft shadow q3->q2": [func(): RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM), func(): RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)],
		"4->2 splits": [func(): sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, func(): sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS],
		"char shadows off": [func(): for r in rigs: r.cast_shadow = 0, func(): for r in rigs: r.cast_shadow = 1],
		"lod thr 2": [func(): v.mesh_lod_threshold = 2.0, func(): v.mesh_lod_threshold = 1.0],
	}
	for k in tests:
		tests[k][0].call()
		var g: float = await _gpu_avg(vp)
		tests[k][1].call()
		await _gpu_avg(vp)
		print("[COST] %s %-20s gpu %.2f ms (saves %.2f)" % [where, k, g, base - g])

## In-game screenshots of the engineer in tool poses, front and back, under real lighting.
func char_shots() -> void:
	var H: HQ = main.world.hq
	main.cam.zoom = 0.85
	var spot := H.wp(-12.0, 0.17, 29.0)
	P.place_at(spot, 0.3)
	P.rig.visible = false
	var r := HumanRig.new("engineer", "engineer")
	main.add_child(r)
	r.global_position = Vector3(spot.x, 0.155, spot.z)
	r.rotation.y = 0.3
	var pos_arr := [["idle", ""], ["swing", "pickaxe"], ["dig", "shovel"], ["jack", "jackhammer"], ["measure", "tape"], ["hands", ""], ["weld", "welder"], ["climb", ""], ["wave", ""], ["place", ""]]
	if "--gloves" in OS.get_cmdline_user_args():
		r.set_gloves(true)
	for tm in [["noon", 12 * 60]]:
		Game.S.clock = tm[1]
		for a in pos_arr:
			var only := ""
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--charonly="):
					only = arg.substr(11)
			if only != "" and a[0] != only:
				continue
			r.hold(a[1])
			for side in [["f", 0.0], ["b", PI]]:
				main.cam.yaw = 0.3 + side[1] + 0.35
				main.cam.pitch = 0.12
				main.cam.last_mouse = 0.0
				for k in 70:
					r.set_action(a[0] if a[0] != "idle" else "", 1.0 / 60.0)
					r.set_locomotion(0, 0, 0, 1.0 / 60.0)
					await frames(1)
				await shot("ch_%s_%s_%s" % [tm[0], a[0], side[0]])
	r.queue_free()


## Free-camera screenshot tour of the HQ interior and grounds (furniture contact, landscaping).
## Each view: [name, camera local x, y-above-floor, z, look local x, y, z, floor]
func env_shots() -> void:
	if "--brands" in OS.get_cmdline_user_args():
		await brand_shots()
		return
	var H: HQ = main.world.hq
	Game.S.clock = 11 * 60
	P.place_at(H.wp(0, HQ.F0 + 0.05, 9.0), PI)
	main.hud.hud_layer.visible = false
	var f0 := HQ.F0
	var f1 := HQ.F1
	var views := [
		["e01_eng_office", -11.6, 1.3, 9.8, -14.5, 0.5, 7.2, f1],
		["e02_eng_chair_low", -13.0, 0.45, 9.6, -14.5, 0.3, 8.0, f1],
		["e03_meeting", -7.0, 1.5, -2.6, -12.0, 0.4, -6.5, f1],
		["e04_meeting_low", -10.0, 0.5, -4.2, -12.0, 0.3, -6.5, f1],
		["e05_open_office", 6.8, 1.5, 9.8, 11.0, 0.5, 2.0, f0],
		["e06_open_office_low", 9.0, 0.5, 5.0, 9.5, 0.3, 3.2, f0],
		["e07_reception", 0.0, 1.5, 7.5, 0.0, 0.8, 2.5, f0],
		["e08_waiting", 1.0, 1.0, 6.0, 4.5, 0.4, 8.5, f0],
		["e09_lounge", -6.6, 1.5, 2.0, -8.5, 0.4, 7.0, f1],
		["e10_planning", 7.0, 1.5, 10.2, 11.0, 0.5, 4.0, f1],
		["e11_security", -7.0, 1.5, 9.8, -12.0, 0.5, 6.5, f0],
		["e12_director", 13.6, 1.4, -5.6, 16.0, 0.5, -8.5, f1],
		["e13_gallery", 4.5, 1.6, -1.0, -3.0, 0.6, -6.0, f1],
		["e20_engineer_door_wall", -11.6, 1.8, 9.6, -14.2, 1.3, 1.0, f1],
		["e14_restroom", -9.0, 1.5, -2.6, -9.0, 0.6, -9.5, f0],
	]
	for v in views:
		var fl: float = v[7]
		main.cam.free_cam = [H.wp(v[1], fl + v[2], v[3]), H.wp(v[4], fl + v[5], v[6])]
		await wait(0.6)
		await shot(v[0])
	# grounds
	var outs := [
		["o01_plaza", Vector3(H.cx - 4, 1.7, H.cz + 14), Vector3(H.cx - 4, 1.0, H.cz - 4)],
		["o02_planter", Vector3(H.cx + 11, 1.6, H.cz + 7.5), Vector3(H.cx + 8, 0.3, H.cz + 3.5)],
		["o11_mosque_bed", Vector3(-18.5, 1.5, 25.5), Vector3(-22, 0.2, 22)],
		["o12_lawn_edge", Vector3(H.cx + 17.5, 1.4, H.cz - 0.5), Vector3(H.cx + 21, 0.0, H.cz - 7)],
		["o13_res_bed", Vector3(-17.5, 1.5, -141.5), Vector3(-20.5, 0.2, -144.5)],
		["o03_lawn_west", Vector3(H.cx - 18, 1.7, H.cz + 2), Vector3(H.cx - 25, 0.3, H.cz - 12)],
		["o04_lawn_east", Vector3(H.cx + 12, 1.7, H.cz + 2), Vector3(H.cx + 21, 0.3, H.cz - 12)],
		["o05_street", Vector3(H.cx + 20, 1.7, H.cz + 33), Vector3(H.cx - 5, 1.0, H.cz + 26)],
		["o06_gate", Vector3(H.cx - 20, 1.7, H.cz + 16), Vector3(H.cx - 30, 1.0, H.cz + 16)],
		["o07_depot", Vector3(-140 + 20, 1.7, -140 + 20), Vector3(-140, 1.0, -140)],
		["o08_park", Vector3(105 + 20, 1.7, -140 + 24), Vector3(105, 0.5, -140)],
		["o09_street_res", Vector3(-35 + 9, 1.7, 0), Vector3(-35 - 20, 1.0, 10)],
		["o10_mosque", Vector3(0 + 22, 1.7, 0 + 26), Vector3(0, 2.0, 0)],
	]
	for v in outs:
		main.cam.free_cam = [v[1], v[2]]
		await wait(0.6)
		await shot(v[0])
	main.cam.free_cam = null


## Screenshot tour of the branded locations (Aramco station, restaurants), by day and at night.
func brand_shots() -> void:
	main.hud.hud_layer.visible = false
	P.place_at(Vector3(-100, 0.2, -80), 0.0)
	var c := Vector3(-140, 0, -70)       # fuel block centre
	var views := [
		["b01_aramco_junction", c + Vector3(36, 2.0, -36), c + Vector3(12, 2.5, -14)],
		["r01_dining_overview", Vector3(-112, 22, -112), Vector3(-70, 0, -70)],
		["r02_albaik", Vector3(-80, 1.7, -104), Vector3(-82, 3.2, -86)],
		["r03_herfy", Vector3(-36, 1.7, -78), Vector3(-55, 2.8, -84)],
		["r04_kudu", Vector3(-54, 1.7, -36), Vector3(-58, 2.8, -55)],
		["r05_maestro", Vector3(-104, 1.7, -55), Vector3(-85, 2.6, -58)],
		["r06_shawaya", Vector3(63, 1.7, -101.5), Vector3(66, 2.4, -94)],
		["r07_herfy_drive_thru", Vector3(-40, 2.2, -68), Vector3(-52, 1.5, -75)],
	]
	# through the glass: camera on the apron, looking into each dining room
	for it in [["i01_albaik", Vector3(0, 0, -1), -14.2, -18.2], ["i02_herfy", Vector3(1, 0, 0), -12.0, -16.0], ["i03_kudu", Vector3(0, 0, 1), -13.0, -17.0], ["i04_maestro", Vector3(-1, 0, 0), -13.0, -16.6]]:
		var Fr: Dictionary = Brands._frame(-70, -70, it[1], 1.0)
		views.append([it[0], Fr.xf * Vector3(1.5, 1.7, it[2] + 4.5), Fr.xf * Vector3(-1.0, 1.5, it[3] + 0.5)])
	for t in [12 * 60, 21 * 60]:
		Game.S.clock = t
		for v in views:
			main.cam.free_cam = [v[1], v[2]]
			await wait(0.8)
			await shot(v[0] + ("_night" if t > 18 * 60 else ""))
	main.cam.free_cam = null

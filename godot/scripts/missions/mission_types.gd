class_name MissionTypes
## The six work-order types: metadata (pay, XP, par time, tools, materials) plus setup() that dresses
## the site and steps() that returns the ordered engineering procedure. Each step has targets the
## engine resolves: {x, z, y | pit, tool, mat, time, n, timing, label, fx, on_done, on_progress}.

const ICONS := {"collapse": "collapse", "pipe": "pipe", "cable": "cable", "structural": "structure", "noise": "noise", "nest": "nest"}

static func W(): return Game.world
static func hud(): return Game.hud
static func toast(t: String, k := "info", d := 3.0) -> void:
	if Game.hud:
		Game.hud.toast(t, k, d)
static func radio(who: String, t: String) -> void:
	if Game.hud:
		Game.hud.radio(who, t)
static func later(sec: float, f: Callable) -> void:
	Game.get_tree().create_timer(sec).timeout.connect(f)

# ------------------------------------------------------------------ helpers
static func surf(x: float, z: float) -> Dictionary:
	return {"x": x, "z": z, "y": W().base_height(x, z)}

static func pit(s, fx: float, fz: float) -> Dictionary:
	return {"x": s.x + fx * s.hx, "z": s.z + fz * s.hz, "pit": true}

static func corners(s, pad := 1.1) -> Array:
	var out := []
	for ab in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		out.append({"x": s.x + ab[0] * (s.hx + pad), "z": s.z + ab[1] * (s.hz + pad)})
	return out

static func tgt(base: Dictionary, o: Dictionary = {}) -> Dictionary:
	var t := {"r": 1.5, "n": 1, "done": 0, "prog": 0.0, "time": 2.0, "y": 0.0, "pit": false, "tool": "hand", "mat": "",
		"label": "", "fx": "", "any_y": false, "timing": false, "q": 0}
	t.merge(base, true)
	t.merge(o, true)
	return t

static func hide_obj(o) -> void:
	if o != null and is_instance_valid(o):
		o.visible = false

static func perimeter_step(s, barrier := false, text := "") -> Dictionary:
	var targets := []
	for p in corners(s, 1.3):
		targets.append(tgt(surf(p.x, p.z), {"tool": "cones", "time": 0.8, "label": "Place barrier" if barrier else "Place cone",
			"on_done": func(m, t):
				var o: Node3D = ToolModels.barrier() if barrier else ToolModels.cone()
				s.surf.add_child(o)
				o.position = Vector3(t.x, t.y, t.z)
				o.rotation.y = atan2(t.x - s.x, t.z - s.z) + (PI / 2 if barrier else 0.0)
				m.objs.append(o)
				s.add_circle_col(t.x, t.z, 0.5 if barrier else 0.25, 1.0)
				Sfx.play("cone", Vector3(t.x, t.y, t.z), 0.6)}))
	return {"text": text if text != "" else "Set up a safety perimeter around the work zone",
		"hint": "Equip Cones & Barriers and hold Left Mouse at each marker.", "targets": targets,
		"exit": func(m): m.flags.perimeter = true}

static func fill_step(s, n: int, to_y: float, kind := "gravel", text := "") -> Dictionary:
	var st := {"start": 0.0}
	return {"text": text if text != "" else "Backfill with gravel base course ({n} bags)", "tp": {"n": n},
		"hint": "Shovel equipped, carry gravel bags from the truck. Hold Left Mouse in the pit.",
		"enter": func(_m): st.start = s.floor_y,
		"targets": [tgt(pit(s, 0, 0), {"r": maxf(s.hx, s.hz) + 0.6, "tool": "shovel", "mat": "gravel", "n": n, "time": 2.2, "label": "Spread gravel", "fx": "gravel", "any_y": true,
			"on_done": func(_m, t): s.set_floor(lerpf(st.start, to_y, float(t.done) / t.n), kind)})]}

static func compact_step(s, k := 2) -> Dictionary:
	var pts := [[0.0, 0.0]] if k == 1 else [[-0.45, 0.0], [0.45, 0.0]]
	var targets := []
	for ab in pts:
		targets.append(tgt(pit(s, ab[0], ab[1]), {"tool": "compactor", "time": 3.0, "label": "Compact layer", "fx": "dust", "any_y": true, "r": 1.8,
			"on_done": func(m, _t):
				var all := true
				for tt in m.steps[m.i].targets:
					if tt.done < tt.n:
						all = false
				if all:
					s.set_floor_kind("compact")}))
	return {"text": "Compact the backfill with the plate compactor", "hint": "Plate Compactor equipped. Hold Left Mouse; you can walk while compacting.", "targets": targets}

static func asphalt_step(s) -> Dictionary:
	return {"text": "Lay hot asphalt and rake it level", "hint": "Asphalt Rake equipped, carry 1 bag of asphalt mix.",
		"targets": [tgt(pit(s, 0, 0), {"r": maxf(s.hx, s.hz) + 0.6, "tool": "rake", "mat": "asphalt", "time": 3.5, "label": "Rake asphalt", "fx": "asphalt", "any_y": true,
			"on_done": func(m, _t):
				s.set_floor(s.surface, "asphalt")
				Sfx.play("pour", null, 0.6)
				m.flags.surfaced = true})],
		"exit": func(_m): s.resurface()}

static func spawn_at(m: Dictionary, tun: Node3D, type: String, hide_depth := 1.2) -> Dictionary:
	var s = m.site
	var mouth: Vector2 = tun.get_meta("mouth")
	var inward: Vector3 = tun.get_meta("inward")
	var tx: float = tun.get_meta("x")
	var tz: float = tun.get_meta("z")
	var c: Dictionary = Game.creatures.spawn(type, {"site": s, "home": Vector3(mouth.x, s.floor_y, mouth.y), "hide": Vector3(tx - inward.x * hide_depth, s.floor_y, tz - inward.z * hide_depth)})
	m.creatures.append(c)
	return c

static func debris_targets(m: Dictionary, arr: Array, label: String, time: float) -> Array:
	var out := []
	for d in arr:
		var dd: Node3D = d
		out.append(tgt({"x": dd.position.x, "z": dd.position.z, "pit": true}, {"tool": "shovel", "time": time, "label": label, "fx": "dust",
			"on_progress": func(_m, _t, k): dd.scale = Vector3.ONE * maxf(0.05, 1 - k),
			"on_done": func(_m, _t): hide_obj(dd)}))
	return out

static func mouth_of(tun: Node3D) -> Dictionary:
	var mo: Vector2 = tun.get_meta("mouth")
	return {"x": mo.x, "z": mo.y, "pit": true}

# ------------------------------------------------------------------ catalogue
static func all() -> Dictionary:
	return {
		"collapse": {"goal": "Repair the collapsed road and restore a level surface", "title": "Road Collapse", "level": 1, "kind": "road",
			"pay": 950, "xp": 190, "par": 480, "tools": ["cones", "tape", "flashlight", "shovel", "pickaxe", "compactor", "rake"], "mats": {"gravel": 3, "asphalt": 1},
			"desc": ["A large hole has appeared in the middle of a residential street.", "The road surface has caved in overnight. A delivery scooter is reportedly \"partially underground\".", "Sinkhole reported in the right lane. Caller says it was \"the size of a samosa yesterday, now the size of a majlis\"."],
			"info": ["Estimated depth: 2–3 m", "Probable cause: washout from an old storm drain", "Traffic: lane closure required", "Soil: sandy fill over caliche"],
			"setup": collapse_setup, "steps": collapse_steps},
		"pipe": {"goal": "Stop the leak, replace the broken pipe section and reinstate the road", "title": "Broken Water Pipe", "level": 2, "kind": "road",
			"pay": 1350, "xp": 250, "par": 600, "tools": ["cones", "wrench", "jackhammer", "pump", "shovel", "compactor", "rake"], "mats": {"pipe": 1, "gravel": 2, "asphalt": 1},
			"desc": ["A water pipe has ruptured beneath the road, causing flooding.", "Water is bubbling up through the asphalt. A resident is washing his car in it, which is not the point.", "Street flooding from an underground leak. Pressure dropped in three buildings."],
			"info": ["Main: DN150 PVC, 1998", "Isolation valve: on the nearest sidewalk", "Expected: flooded excavation, pump needed", "Tools: wrench, pump, jackhammer or pickaxe"],
			"setup": pipe_setup, "steps": pipe_steps},
		"cable": {"goal": "Make the live cable safe, splice it and restore power", "title": "Exposed Electrical Cable", "level": 2, "kind": "road",
			"pay": 1300, "xp": 240, "par": 540, "tools": ["cones", "flashlight", "gloves", "shovel", "compactor", "rake"], "mats": {"cable": 1, "gravel": 3, "asphalt": 1},
			"desc": ["A dangerous electrical cable has been exposed inside an excavation.", "A contractor left a trench open. There's a cable in it. It's sparking. Children keep \"checking on it\".", "Live 11kV feeder exposed after unauthorized digging. Sparks visible at night."],
			"info": ["Hazard: LIVE cable — keep your distance", "Isolation: distribution cabinet on the sidewalk", "PPE: Class 0 insulated gloves required", "Backfill: sand bed + warning tape"],
			"setup": cable_setup, "steps": cable_steps},
		"structural": {"goal": "Stabilise the excavation walls and pour a new footing", "title": "Unstable Excavation", "level": 3, "kind": "lot",
			"pay": 1750, "xp": 320, "par": 600, "tools": ["cones", "flashlight", "tape", "shovel", "welder"], "mats": {"timber": 4, "concrete": 3},
			"desc": ["A construction site has been abandoned, leaving an unstable excavation.", "Developer went bankrupt mid-dig. The hole is now slowly eating the sidewalk.", "Neighbours report the excavation walls \"breathing\". Probably soil movement. Probably."],
			"info": ["Depth: ~3.5 m, unsupported walls", "Hazard: wall collapse while unsupported", "Materials: timber shoring, concrete", "Tools: welding kit for steel walers"],
			"setup": structural_setup, "steps": structural_steps},
		"noise": {"goal": "Find the source of the noises and seal whatever is down there", "title": "Strange Noises Beneath the Road", "level": 1, "kind": "road", "monster": true,
			"pay": 1500, "xp": 280, "par": 600, "tools": ["cones", "pickaxe", "flashlight", "shovel", "compactor", "rake"], "mats": {"concrete": 2, "gravel": 2, "asphalt": 1, "flare": 1},
			"desc": ["Residents report strange noises coming from beneath a road.", "Knocking from under the asphalt, every night after Maghrib. Caller insists the road \"knocked back\".", "Multiple reports of scratching under the street. A cat refuses to cross it."],
			"info": ["Possible cause: void / old service tunnel", "Caller note: \"It knocks back.\"", "Previous crew report: [missing]", "Recommended: flashlight, flares"],
			"setup": noise_setup, "steps": noise_steps},
		"nest": {"goal": "Find the missing watchman and seal both tunnels", "title": "Missing Night Watchman", "level": 4, "kind": "lot", "monster": true, "boss": true,
			"pay": 3200, "xp": 520, "par": 720, "tools": ["cones", "flashlight", "shovel"], "mats": {"concrete": 4, "flare": 3, "medkit": 1},
			"desc": ["A night watchman at an abandoned excavation stopped answering his radio. Police asked for an engineer \"who knows holes\".", "Deep noises from an abandoned construction pit. The watchman's cabin door is open. His tea is still warm."],
			"info": ["PRIORITY: life safety", "Two old service tunnels intersect this pit", "Previous crew: refused to go back", "Bring: concrete (4), flares, first-aid"],
			"setup": nest_setup, "steps": nest_steps},
		"speedbump": {"goal": "Flatten the living speed bump that has taken over the Old Al-Waha yard", "title": "The Neighbourhood Speed Bump", "level": 2, "kind": "lot",
			"site": "L2", "monster": true, "boss": true, "combat": true,
			"pay": 2600, "xp": 450, "par": 600, "tools": [], "mats": {"medkit": 2},
			"desc": ["Residents of Al-Waha say the speed bump on the old works road \"moved to the yard\" and now attacks cars. Police want an engineer, armed.", "Eleven broken suspensions, two flying taxis and a missing roundabout sign. Witnesses agree: the speed bump did it."],
			"info": ["Location: Old Al-Waha Works yard (paved arena)", "Threat: hostile road surface, approx. 7 m long", "Weak point: unknown — watch for openings", "Bring: the AK-47 (key 7), first-aid kits."],
			"setup": speedbump_setup, "steps": speedbump_steps, "cleanup": speedbump_cleanup},
	}

# ------------------------------------------------------------------ collapse
static func collapse_setup(m: Dictionary) -> void:
	var s = m.site
	s.prepare()
	s.open_pit(randf_range(2.3, 2.8), "dirt")
	m.p.debris = []
	for p in [pit(s, -0.45, -0.3), pit(s, 0.35, 0.4), pit(s, 0.55, -0.45)]:
		m.p.debris.append(SiteProps.debris(s, p.x, p.z, 1.1))
	m.p.slab = SiteProps.slab(s, s.x - s.hx * 0.1, s.z + s.hz * 0.15)
	m.p.void = SiteProps.tunnel(s, "e" if s.axis == "x" else "s", 0, true)
	m.p.void.get_meta("holder").scale = Vector3.ONE * 0.75
	m.citizen = SiteProps.citizen(s, s.cabinet.x + 1.5, s.cabinet.y, s.x, s.z)
	m.cit_line = U.pick(["Finally! My cousin almost parked his Land Cruiser in there.", "It just went \"whoomp\" at Fajr. The whole street woke up.", "Is this the municipality? You look like the municipality."])

static func collapse_steps(m: Dictionary) -> Array:
	var s = m.site
	var depth: float = s.depth
	var c := corners(s, 0.3)
	var cav := pit(s, 0.75 if s.axis == "x" else 0.0, 0.0 if s.axis == "x" else 0.75)
	var slab: Node3D = m.p.slab
	var measure := []
	for p in [c[0], c[2]]:
		measure.append(tgt(surf(p.x, p.z), {"tool": "tape", "time": 1.3, "label": "Measure"}))
	return [
		perimeter_step(s),
		{"text": "Measure the collapse (length, width, depth)", "hint": "Equip the Measuring Tape and measure at both marked corners.", "targets": measure,
			"exit": func(mm):
				var vol: float = s.hx * 2 * s.hz * 2 * depth
				var fill_n := clampi(roundi(vol / 12.0), 2, 4)
				mm.ideal.gravel = fill_n
				toast(I18n.t("Measured {a} m × {b} m × {c} m deep ≈ {v} m³ → {n} gravel bags needed.", {"a": "%.1f" % (s.hx * 2), "b": "%.1f" % (s.hz * 2), "c": "%.1f" % depth, "v": "%.1f" % vol, "n": fill_n}), "info", 6)
				mm.steps[6] = fill_step(s, fill_n, s.surface - 0.12)},
		{"text": "Climb down and inspect the cavity with the flashlight", "hint": "Use the ladder (E). Equip the Flashlight and hold Left Mouse at the cavity.",
			"targets": [tgt(cav, {"tool": "flashlight", "time": 2.0, "label": "Inspect cavity"})],
			"exit": func(_mm): toast("Finding: soil washed out by a leaking storm drain joint. The base must be rebuilt.", "info", 5)},
		{"text": "Clear the debris out of the excavation", "hint": "Shovel equipped. Hold Left Mouse at each pile.", "targets": debris_targets(m, m.p.debris, "Dig out debris", 2.4)},
		{"text": "Break up the loose concrete slab", "hint": "Pickaxe works. A jackhammer is much faster (and louder).",
			"targets": [tgt({"x": slab.position.x, "z": slab.position.z, "pit": true}, {"tool": ["jackhammer", "pickaxe"], "time": {"jackhammer": 1.8, "pickaxe": 4.2}, "label": "Break slab", "fx": "concrete",
				"on_progress": func(_m, _t, k): SiteProps.break_slab(slab, k),
				"on_done": func(_m, _t): hide_obj(slab)})]},
		{"text": "Seal the cavity behind the wall", "hint": "Carry a gravel bag, Shovel equipped: pack the void.",
			"targets": [tgt(cav, {"tool": "shovel", "mat": "gravel", "time": 2.0, "label": "Pack the void", "fx": "gravel", "on_done": func(mm, _t): hide_obj(mm.p.void)})],
			"enter": func(mm): mm.ideal.gravel = int(mm.ideal.get("gravel", 3)) + 1},
		fill_step(s, 3, s.surface - 0.12),
		compact_step(s),
		asphalt_step(s),
		{"text": "Verify the repaired surface is level", "hint": "Measuring Tape at the patch.", "targets": [tgt(surf(s.x, s.z), {"tool": "tape", "time": 1.2, "label": "Check level"})]},
	]

# ------------------------------------------------------------------ speed-bump boss
static func speedbump_setup(m: Dictionary) -> void:
	m.bump = SpeedBumpBoss.create(Game.main, m)
	Game.boss = m.bump
	# Mission 3's work order: its boss ends the story, however the order was taken (from the Story tab,
	# or again from the reports list after a knockout or an abandon returned it there)
	if m.r.get("story", "") == "m3" and Game.main and Game.main.story:
		Game.main.story.flag_final(m.bump)

static func speedbump_cleanup(m: Dictionary) -> void:
	if m.get("bump") != null and is_instance_valid(m.bump):
		m.bump.cleanup()
	m.bump = null
	Game.boss = null

static func speedbump_steps(m: Dictionary) -> Array:
	return [
		{"text": "Enter the Old Al-Waha yard on foot", "hint": "Park outside the east gate and walk in. Equip the AK-47 with 7.",
			"targets": [], "check": func(mm): return mm.bump != null and mm.bump.state != "dormant"},
		{"text": "Defeat مطب الحارة", "hint": "Shoot the glowing core when its back plates open (after a slam or a car crash). Red ground = incoming hit.",
			"targets": [], "check": func(mm): return mm.bump != null and (mm.bump.state == "dead" or (mm.bump.state == "slain" and mm.bump.finale_done))},
	]

# ------------------------------------------------------------------ pipe
static func pipe_setup(m: Dictionary) -> void:
	var s = m.site
	s.prepare()
	m.p.crack = SiteProps.road_crack(s, s.x, s.z, 2.6)
	m.p.puddle = SiteProps.puddle(s, 2.0)
	m.p.valve = SiteProps.valve(s)
	m.citizen = SiteProps.citizen(s, s.valve.x - 1.5, s.valve.y, s.x, s.z)
	m.cit_line = U.pick(["The water bill is going to be someone's problem. Not mine, right?", "It sounds like a waterfall under my majlis.", "I put a bucket. The bucket gave up."])
	m.flags.flow = true
	m.flags.cq = [100, 100]
	m.flags.leak_at = -1

static func _cpl(s, o: float) -> Dictionary:
	return {"x": s.x + (0.0 if s.axis == "x" else o), "z": s.z + (o if s.axis == "x" else 0.0), "pit": true}

static func _valve_t(m: Dictionary, label: String, time: float, on_done: Callable) -> Dictionary:
	var s = m.site
	var wheel: Node3D = m.p.valve.get_meta("wheel")
	return tgt(surf(s.valve.x, s.valve.y), {"tool": "wrench", "time": time, "label": label, "r": 1.4,
		"on_progress": func(_m, _t, k): wheel.rotation.y = k * 6, "on_done": on_done})

static func _tighten(m: Dictionary, label: String, store: bool) -> Array:
	var s = m.site
	var out := []
	var i := 0
	for o in [-0.55, 0.55]:
		var idx := i
		out.append(tgt(_cpl(s, o), {"tool": "wrench", "timing": true, "time": 1.0, "label": label,
			"on_done": func(mm, t):
				if store:
					mm.flags.cq[idx] = t.q}))
		i += 1
	return out

static func _pressure_test(m: Dictionary) -> Dictionary:
	var s = m.site
	return {"text": "Re-open the valve and pressure-test the repair", "hint": "Back to the valve box with the Pipe Wrench.",
		"targets": [_valve_t(m, "Open valve", 2.0, func(mm, _t):
			mm.flags.flow = true
			var bad := -1
			for k in mm.flags.cq.size():
				if mm.flags.cq[k] < 80:
					bad = k
					break
			if bad >= 0:
				toast(I18n.t("Pressure test FAILED — coupling {n} is weeping. Shut the valve and re-tighten it.", {"n": bad + 1}), "warn", 6)
				Sfx.play("fail")
				mm.flags.leak_at = bad
				mm.ev.q.append(55)
				var retest := {"text": "Re-open the valve and pressure-test the repair", "hint": "Back to the valve box with the Pipe Wrench.",
					"targets": [_valve_t(mm, "Open valve", 2.0, func(m3, _t3):
						m3.flags.flow = true
						toast("Pressure holding at 4.2 bar. No leaks.", "ok"))]}
				mm.steps.insert(mm.i + 1, retest)
				mm.steps.insert(mm.i + 1, {"text": "Re-tighten the leaking coupling", "hint": "Release the torque meter inside the green band.",
					"targets": [tgt(_cpl(s, 0.55 if bad else -0.55), {"tool": "wrench", "timing": true, "label": "Re-tighten",
						"on_done": func(m3, t3):
							m3.flags.cq[bad] = maxi(80, t3.q)
							m3.flags.leak_at = -1})]})
				mm.steps.insert(mm.i + 1, {"text": "Shut the valve again", "targets": [_valve_t(mm, "Close valve", 1.5, func(m3, _t3): m3.flags.flow = false)]})
			else:
				toast("Pressure holding at 4.2 bar. No leaks. Nice work.", "ok"))]}

## Abu Mawasir: the drained excavation wakes the pipes. Guaranteed on the first broken-pipe job, otherwise
## likely when no crawlers came out. The step completes when it is destroyed (it sinks back if you leave).
static func pipe_beast_step(m: Dictionary) -> Dictionary:
	var s = m.site
	return {"text": "Abu Mawasir is loose — destroy it", "hint": "7 equips the AK-47 (RMB aim, LMB fire, R reload). Its gauge eyes are the weak spot. Red markings on the ground = incoming attack.",
		"targets": [],
		"enter": func(mm):
			var first: bool = int(Game.S.get("pipe_beast", 0)) == 0
			if Game.autotest and Game.S.has("force_pipe_beast"):
				first = bool(Game.S.force_pipe_beast)
			if first or (not mm.flags.get("crawlers", false) and randf() < 0.6):
				Game.S.pipe_beast = int(Game.S.get("pipe_beast", 0)) + 1
				mm.pipe_beast = Game.creatures.spawn_pipe(s, Vector3(s.x, s.floor_y, s.z))
				radio("Dispatch", "Unit 07, the pressure readings on that main just went insane. Something is moving IN the pipes. There's a rifle in your truck kit — key 7. Be careful."),
		"check": func(mm): return mm.get("pipe_beast") == null or not is_instance_valid(mm.pipe_beast) or mm.pipe_beast.dead}

static func pipe_steps(m: Dictionary) -> Array:
	var s = m.site
	var along := Vector2(1, 0) if s.axis == "x" else Vector2(0, 1)
	var brk := []
	for o in [-1.3, 1.3]:
		brk.append(tgt(surf(s.x + along.x * o, s.z + along.y * o), {"tool": ["jackhammer", "pickaxe"], "time": {"jackhammer": 2.0, "pickaxe": 5.0}, "label": "Break asphalt", "fx": "asphalt"}))
	var pump_at := surf(s.x + (0.0 if s.axis == "x" else s.hx + 0.9), s.z + (s.hz + 0.9 if s.axis == "x" else 0.0))
	return [
		perimeter_step(s),
		{"text": "Locate the source of the leak", "hint": "Walk to the bubbling crack and hold E to inspect.", "targets": [tgt(surf(s.x, s.z), {"tool": "hand", "time": 1.5, "label": "Inspect leak", "r": 2.2})],
			"exit": func(_mm): toast("Water is coming up under pressure: a burst main, not a drain. Isolate it first.", "info", 5)},
		{"text": "Shut off the water main at the valve box", "hint": "Equip the Pipe Wrench and hold Left Mouse at the valve.",
			"targets": [_valve_t(m, "Close valve", 2.5, func(mm, _t):
				mm.flags.flow = false
				toast("Supply isolated. Flow stopped.", "ok"))]},
		{"text": "Break open the asphalt over the leak", "hint": "Jackhammer (fast) or Pickaxe (slow).", "targets": brk,
			"exit": func(mm):
				s.open_pit(2.3, "mud")
				s.set_water(s.floor_y + 1.4)
				hide_obj(mm.p.crack)
				mm.p.puddle.scale *= 0.6
				mm.p.pipe = SiteProps.pipe(s, true)
				mm.p.mud = []
				for p in [pit(s, -0.5, 0.35), pit(s, 0.5, -0.35)]:
					mm.p.mud.append(SiteProps.debris(s, p.x, p.z, 0.9))
				Sfx.play("splash", Vector3(s.x, 0, s.z), 1.0)
				if int(Game.S.level) >= 2 and randf() < 0.55:
					var tun := SiteProps.tunnel(s, "n" if s.axis == "x" else "w", 0, false)
					tun.get_meta("holder").scale = Vector3.ONE * 0.45
					for i in 3:
						var c := spawn_at(mm, tun, "crawler", 0.6)
						c.aware = -i * 0.3
					mm.flags.crawlers = true},
		{"text": "Pump the water out of the excavation", "hint": "Equip the Water Pump and hold Left Mouse at the edge.",
			"targets": [tgt(pump_at, {"tool": "pump", "time": 6.0, "label": "Pump water", "fx": "water",
				"on_progress": func(_m, _t, k): s.set_water(lerpf(s.floor_y + 1.4, s.floor_y, k)),
				"on_done": func(_m, _t): s.set_water(null)})]},
		pipe_beast_step(m),
		{"text": "Climb down and dig the mud away from the pipe", "hint": "Shovel. Watch your back down there.",
			"targets": func(): return debris_targets(m, m.p.mud, "Dig mud", 2.2),
			"exit": func(_mm): s.set_floor_kind("dirt")},
		{"text": "Unbolt the damaged pipe section", "hint": "Pipe Wrench. Release the torque meter inside the green band.",
			"targets": func(): return _tighten(m, "Unbolt coupling", false),
			"exit": func(mm):
				hide_obj(mm.p.pipe.get_meta("cracked"))
				Game.fx.burst("water", Vector3(s.x, s.floor_y + 0.5, s.z), 20)},
		{"text": "Install the new pipe section", "hint": "Carry a Pipe Section from the truck and hold E at the gap.",
			"targets": func(): return [tgt(pit(s, 0, 0), {"tool": "hand", "mat": "pipe", "time": 3.0, "label": "Fit new section",
				"on_done": func(mm, _t): SiteProps.new_pipe_section(s, mm.p.pipe.get_meta("main"))})]},
		{"text": "Tighten the new couplings — watch the torque!", "hint": "Hold to build torque, release in the green band. Too much cracks the fitting.",
			"targets": func(): return _tighten(m, "Tighten coupling", true)},
		_pressure_test(m),
		fill_step(s, 2, s.surface - 0.12),
		compact_step(s, 1),
		asphalt_step(s),
	]

# ------------------------------------------------------------------ cable
static func cable_setup(m: Dictionary) -> void:
	var s = m.site
	s.prepare()
	s.open_pit(1.9, "sand")
	m.p.cable = SiteProps.cable(s)
	m.p.cable_pos = m.p.cable.get_meta("pos")
	m.p.cab = SiteProps.cabinet(s)
	m.citizen = SiteProps.citizen(s, s.cabinet.x + 1.2, s.cabinet.y + 1.2, s.x, s.z)
	m.cit_line = U.pick(["My phone charges faster when I stand here. Is that bad?", "The cat walked past and now the cat is very awake.", "Please be careful, habibi. It goes \"tzzt\"."])
	m.flags.live = true

static func _led(m: Dictionary, col: Color) -> void:
	var led: MeshInstance3D = m.p.cab.get_meta("led")
	var mat: StandardMaterial3D = led.material_override
	mat.albedo_color = col
	mat.emission = col

static func cable_steps(m: Dictionary) -> Array:
	var s = m.site
	var cp: Vector3 = m.p.cable.get_meta("pos")
	var edge := surf(cp.x, s.z - s.hz - 0.9) if s.axis == "x" else surf(s.x - s.hx - 0.9, cp.z)
	return [
		perimeter_step(s, true, "Establish a safety perimeter with barriers"),
		{"text": "Identify the hazard from a safe distance", "hint": "Flashlight on the cable from the edge. Do NOT climb down yet.",
			"targets": [tgt(edge, {"tool": "flashlight", "time": 1.5, "label": "Assess hazard"})],
			"exit": func(_mm): toast("Live LV feeder, outer sheath torn, conductor exposed. Isolate before touching.", "warn", 5)},
		{"text": "Isolate the supply at the distribution cabinet", "hint": "Equip Insulated Gloves and hold Left Mouse at the cabinet.",
			"targets": [tgt(surf(s.cabinet.x, s.cabinet.y), {"tool": "gloves", "time": 2.5, "label": "Isolate supply", "r": 1.6})],
			"exit": func(mm):
				mm.flags.live = false
				_led(mm, Color("#ff2a1a"))
				Sfx.play("click")
				toast("Supply isolated and locked out. Cable is dead.", "ok")},
		{"text": "Climb down and splice the damaged cable", "hint": "Insulated Gloves + a Cable Repair Kit.",
			"targets": [tgt({"x": cp.x, "z": cp.z, "pit": true}, {"tool": "gloves", "mat": "cable", "time": 4.0, "label": "Splice & sleeve",
				"on_done": func(mm, _t):
					var core: MeshInstance3D = mm.p.cable.get_meta("core")
					core.visible = true
					hide_obj(mm.p.cable.get_meta("exposed"))})]},
		fill_step(s, 1, s.floor_y + 0.45, "sand", "Lay a protective sand bed and warning tape (1 bag)"),
		{"text": "Restore power at the cabinet", "hint": "Gloves on. Make sure nobody is in the trench.",
			"targets": [tgt(surf(s.cabinet.x, s.cabinet.y), {"tool": "gloves", "time": 1.5, "label": "Re-energize", "r": 1.6})],
			"exit": func(mm):
				_led(mm, Color("#22ff44"))
				toast("Feeder re-energized. Splice holding.", "ok")},
		fill_step(s, 2, s.surface - 0.12),
		compact_step(s, 1),
		asphalt_step(s),
	]

# ------------------------------------------------------------------ structural
static func structural_setup(m: Dictionary) -> void:
	var s = m.site
	s.prepare()
	s.open_pit(3.6, "sand")
	m.p.cracks = []
	for c in [[s.x - s.hx * 0.4, s.z - s.hz + 0.02, 0.0], [s.x + s.hx - 0.02, s.z + s.hz * 0.2, -PI / 2], [s.x + s.hx * 0.3, s.z + s.hz - 0.02, PI]]:
		SiteProps.wall_crack(s, c[0], s.floor_y + 1.8, c[1], c[2])
		m.p.cracks.append({"x": c[0], "z": c[1], "ry": c[2]})
	m.p.debris = []
	for p in [pit(s, -0.4, 0.3), pit(s, 0.45, -0.25)]:
		m.p.debris.append(SiteProps.debris(s, p.x, p.z, 1.4))
	m.flags.supported = false
	m.haz_t = 9.0

static func structural_steps(m: Dictionary) -> Array:
	var s = m.site
	var inspect := []
	for c in m.p.cracks:
		inspect.append(tgt({"x": c.x + sin(c.ry) * 0.9, "z": c.z + cos(c.ry) * 0.9, "pit": true}, {"tool": "flashlight", "time": 1.5, "label": "Inspect crack"}))
	var probe := []
	for p in [pit(s, -0.5, 0), pit(s, 0.5, 0)]:
		probe.append(tgt(p, {"tool": "tape", "time": 1.5, "label": "Probe soil"}))
	var shores := []
	for a in [[-0.6, -1, 0.0], [0.6, -1, 0.0], [-0.6, 1, PI], [0.6, 1, PI]]:
		var px: float = s.x + a[0] * s.hx
		var pz: float = s.z + a[1] * (s.hz - 0.35)
		var ry: float = a[2]
		shores.append(tgt({"x": px, "z": pz, "pit": true}, {"tool": "hand", "mat": "timber", "time": 2.4, "label": "Install shoring",
			"on_done": func(_m, _t): SiteProps.timber(s, px, pz, ry)}))
	var welds := []
	for b in [-1.0, 1.0]:
		var bb: float = b
		welds.append(tgt(pit(s, 0, b * 0.75), {"tool": "welder", "time": 3.4, "label": "Weld waler", "fx": "weld",
			"on_done": func(_m, _t): SiteProps.steel(s, s.x, s.z + bb * (s.hz - 0.5), 0, s.hx * 2 - 0.3)}))
	return [
		perimeter_step(s, true, "Fence off the excavation with barriers"),
		{"text": "Climb down and inspect the damaged walls", "hint": "Flashlight at each crack. Be quick — the walls are not supported.", "targets": inspect},
		{"text": "Probe the soil to identify the unstable layer", "hint": "Measuring Tape (soil probe) at both markers.", "targets": probe,
			"exit": func(_mm): toast("Loose sandy fill (1.5 m) over soft clay. Shoring required before anything else.", "info", 5)},
		{"text": "Clear the collapsed soil", "hint": "Shovel.", "targets": debris_targets(m, m.p.debris, "Clear soil", 2.6)},
		{"text": "Install temporary timber shoring (4 supports)", "hint": "Carry Timber Supports; hold E at each wall marker.", "targets": shores,
			"exit": func(mm):
				mm.flags.supported = true
				toast("Walls shored. Collapse risk controlled.", "ok")},
		{"text": "Weld steel walers across the shoring", "hint": "Welding Kit. Hold Left Mouse at each joint.", "targets": welds},
		{"text": "Pour the concrete footing (3 bags)", "hint": "Carry concrete. Hold E to pour, release in the green band.",
			"targets": [tgt(pit(s, 0, 0), {"tool": "hand", "mat": "concrete", "n": 3, "timing": true, "label": "Pour concrete", "fx": "concrete", "any_y": true, "r": 2.4,
				"on_done": func(_m, t): SiteProps.footing(s, float(t.done) / t.n)})]},
		{"text": "Final stability check", "hint": "Measuring Tape at the edge.", "targets": [tgt(surf(s.x + s.hx + 0.9, s.z), {"tool": "tape", "time": 1.5, "label": "Check movement"})]},
	]

# ------------------------------------------------------------------ noise (monster)
static func noise_setup(m: Dictionary) -> void:
	var s = m.site
	s.prepare()
	m.p.crack = SiteProps.road_crack(s, s.x, s.z, 2.2)
	m.citizen = SiteProps.citizen(s, s.valve.x - 1, s.valve.y + 0.5, s.x, s.z)
	m.cit_line = U.pick(["Every night it knocks three times. I knock back. Now it knocks FOUR times.", "My grandmother says don't dig after Maghrib. I am just saying what she says.", "Yesterday a man from the water company came. Then his truck left. Without him."])
	m.dread = 0.8

static func noise_steps(m: Dictionary) -> Array:
	var s = m.site
	var along := Vector2(1, 0) if s.axis == "x" else Vector2(0, 1)
	var wall := "e" if s.axis == "x" else "s"
	var brk := []
	for o in [-1.2, 1.2]:
		brk.append(tgt(surf(s.x + along.x * o, s.z + along.y * o), {"tool": ["jackhammer", "pickaxe"], "time": {"jackhammer": 2.0, "pickaxe": 4.5}, "label": "Break asphalt", "fx": "asphalt"}))
	return [
		perimeter_step(s),
		{"text": "Listen at the crack", "hint": "Hold E at the crack.", "targets": [tgt(surf(s.x, s.z), {"tool": "hand", "time": 2.0, "label": "Listen", "r": 2.0})],
			"exit": func(_mm):
				Sfx.play("knock", Vector3(s.x, -1, s.z), 1.0)
				later(1.3, func():
					Sfx.play("rumble", null, 0.8)
					if Game.cam:
						Game.cam.shake(0.4))
				toast("...something knocked back.", "warn", 4)},
		{"text": "Break open the road surface", "hint": "Jackhammer or Pickaxe. Loud tools travel far underground.", "targets": brk,
			"exit": func(mm):
				s.open_pit(2.6, "dirt")
				hide_obj(mm.p.crack)
				mm.p.tunnel = SiteProps.tunnel(s, wall, 0)
				SiteProps.helmet(s, s.x - s.hx * 0.4, s.z + s.hz * 0.3)
				SiteProps.note(s, s.x - s.hx + 0.03, s.floor_y + 1.5, s.z - s.hz * 0.4, PI / 2)
				mm.hafar = spawn_at(mm, mm.p.tunnel, "hafar", 1.6)
				for i in 2:
					var c := spawn_at(mm, mm.p.tunnel, "crawler", 0.8)
					c.aware = -0.5 - i * 0.4
				Sfx.play("rumble", null, 0.6)},
		{"text": "Climb down and inspect the tunnel", "hint": "Flashlight. The note on the wall is worth reading (E).",
			"targets": func(): return [tgt(mouth_of(m.p.tunnel), {"tool": "flashlight", "time": 2.5, "label": "Inspect tunnel"})],
			"exit": func(mm):
				if mm.hafar and mm.hafar.state == "dormant":
					mm.hafar.wake = true
				Game.creatures.wake_all()
				radio("Dispatch", "Unit 07, your signal is... breaking... what is that sound?")},
		{"text": "Drive the creature back into its tunnel", "hint": "It hates light: keep the Flashlight on it. Throw a flare with G. Get out of the pit if you must.",
			"check": func(mm): return mm.hafar != null and mm.hafar.retreats >= 1 and mm.hafar.state == "hide", "targets": []},
		{"text": "Seal the tunnel with concrete (2 bags) — before it comes back", "hint": "Carry concrete. Hold E at the tunnel; release in the green band.",
			"targets": func(): return [tgt(mouth_of(m.p.tunnel), {"tool": "hand", "mat": "concrete", "n": 2, "timing": true, "label": "Pour concrete", "fx": "concrete",
				"on_done": func(mm, t): SiteProps.seal(mm.p.tunnel, float(t.done) / t.n)})],
			"exit": func(mm):
				for c in mm.creatures:
					c.sealed = true
					if c.state != "hide" and c.type == "hafar":
						c.state = "retreat"
				mm.dread = 0.0
				Sfx.play("rumble", null, 1.0)
				if Game.cam:
					Game.cam.shake(0.6)
				radio("Dispatch", "Unit 07, you're back. We lost you for a minute. Everything... fine down there?")},
		fill_step(s, 2, s.surface - 0.12),
		compact_step(s, 1),
		asphalt_step(s),
	]

# ------------------------------------------------------------------ nest (boss)
static func nest_setup(m: Dictionary) -> void:
	var s = m.site
	s.prepare()
	s.open_pit(3.6, "dirt")
	m.p.tA = SiteProps.tunnel(s, "n", -s.hx * 0.4)
	m.p.tB = SiteProps.tunnel(s, "e", 0)
	m.p.helmet = SiteProps.helmet(s, s.x + s.hx * 0.3, s.z + s.hz * 0.35)
	SiteProps.note(s, s.x - s.hx + 0.03, s.floor_y + 1.6, s.z + s.hz * 0.3, PI / 2)
	m.dread = 1.0

static func nest_steps(m: Dictionary) -> Array:
	var s = m.site
	var helmet: Node3D = m.p.helmet
	var tun_t := []
	for t in [m.p.tA, m.p.tB]:
		tun_t.append(tgt(mouth_of(t), {"tool": "flashlight", "time": 2.0, "label": "Inspect tunnel"}))
	return [
		perimeter_step(s, true, "Fence off the excavation with barriers"),
		{"text": "Find the watchman's last position", "hint": "Climb down. Hold E at the helmet.",
			"targets": [tgt({"x": helmet.position.x, "z": helmet.position.z, "pit": true}, {"tool": "hand", "time": 1.5, "label": "Examine helmet"})],
			"exit": func(mm):
				toast("Watchman Saeed's helmet. Scratches on it. His radio is still on — only static.", "warn", 6)
				mm.boss = spawn_at(mm, mm.p.tA, "boss", 1.8)
				for i in 3:
					var c := spawn_at(mm, mm.p.tB, "crawler", 0.8)
					c.aware = -0.3 * i},
		{"text": "Inspect both tunnels", "hint": "Flashlight at each tunnel mouth.", "targets": tun_t,
			"exit": func(_mm):
				Game.creatures.wake_all()
				Sfx.play("rumble", null, 1.2)
				if Game.cam:
					Game.cam.shake(0.8)
				radio("Dispatch", "Unit 07... the seismograph at the depot just moved. Get out of there.")},
		{"text": "Drive the Matriarch back into her tunnel", "hint": "Flashlight + flares (G). She is much tougher. Heal with H.",
			"check": func(mm): return mm.boss != null and mm.boss.retreats >= 1 and mm.boss.state == "hide", "targets": []},
		{"text": "Seal the first tunnel (2 bags) — quickly", "hint": "Hold E at the tunnel, release in the green band.",
			"targets": func(): return [tgt(mouth_of(m.p.tA), {"tool": "hand", "mat": "concrete", "n": 2, "timing": true, "label": "Pour concrete", "fx": "concrete",
				"on_done": func(mm, t): SiteProps.seal(mm.p.tA, float(t.done) / t.n)})],
			"exit": func(mm):
				var b: Dictionary = mm.boss
				var tB: Node3D = mm.p.tB
				var mo: Vector2 = tB.get_meta("mouth")
				var inw: Vector3 = tB.get_meta("inward")
				b.home = Vector3(mo.x, s.floor_y, mo.y)
				b.hide = Vector3(float(tB.get_meta("x")) - inw.x * 1.8, s.floor_y, float(tB.get_meta("z")) - inw.z * 1.8)
				if b.state == "hide":
					b.t = 0.0
					b.hide_t = 5.0
				Sfx.play("screech", Vector3(tB.get_meta("x"), s.floor_y, tB.get_meta("z")), 1.0, 0.5)
				toast("She's moving through the other tunnel!", "warn", 4)},
		{"text": "Drive her back again", "hint": "Light. Flares. Keep moving.",
			"check": func(mm): return mm.boss != null and mm.boss.retreats >= 2 and mm.boss.state == "hide", "targets": []},
		{"text": "Seal the second tunnel (2 bags)", "hint": "Hold E at the tunnel.",
			"targets": func(): return [tgt(mouth_of(m.p.tB), {"tool": "hand", "mat": "concrete", "n": 2, "timing": true, "label": "Pour concrete", "fx": "concrete",
				"on_done": func(mm, t): SiteProps.seal(mm.p.tB, float(t.done) / t.n)})],
			"exit": func(mm):
				for c in mm.creatures:
					c.sealed = true
					if c.state != "hide":
						c.state = "retreat"
				mm.dread = 0.0
				Sfx.play("rumble", null, 1.5)
				if Game.cam:
					Game.cam.shake(1.0)
				radio("Dispatch", "Seismograph is flat. Police found Saeed asleep in his cousin's car. He says he \"heard singing\". Come home, Unit 07.")},
	]

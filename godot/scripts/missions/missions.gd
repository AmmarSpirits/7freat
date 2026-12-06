class_name Missions
extends Node
## Mission engine: dispatch reports, accepting work orders, the step/target interaction loop
## (hold-to-work, timing meter, tool & material checks), per-site hazards, events and evaluation.

const PRI := [["Low", 1.0, "#5aa469"], ["Medium", 1.12, "#e0a526"], ["High", 1.28, "#e2672b"], ["Critical", 1.5, "#d23a2a"]]

var TYPES: Dictionary
var active = null
var pending: Array = []
var next_report := 35.0
var meter := 0.0
var metering := false
var cur = null
var use_cycle := 0.0
var attack_t := 0.0
var hit_done := false
var wrong_cd := 0.0
var shock_cd := 0.0
var work_light: SpotLight3D

func _ready() -> void:
	TYPES = MissionTypes.all()
	work_light = SpotLight3D.new()
	work_light.light_color = Color("#fff2d8")
	work_light.spot_range = 26
	work_light.spot_angle = 43
	U.light_e(work_light, 0)
	work_light.shadow_enabled = true
	add_child(work_light)

func hud():
	return Game.hud

func toast(t: String, k := "info", d := 3.0) -> void:
	if Game.hud:
		Game.hud.toast(t, k, d)

func radio(who: String, t) -> void:   # t: English text, or a Callable that builds the line (see hud.radio)
	if Game.hud:
		Game.hud.radio(who, t)

func refresh() -> void:
	Game.changed()

# ------------------------------------------------------------------ dispatch
func available() -> Array:
	var out := []
	for k in TYPES:
		if TYPES[k].level <= int(Game.S.level):
			out.append(k)
	return out

func make_report(force_type := ""):
	var busy := {}
	for r in pending:
		busy[r.site.id] = true
	if active:
		busy[active.site.id] = true
	var types := available()
	if int(Game.S.level) >= 4:
		var has_nest := false
		for r in pending:
			has_nest = has_nest or r.type == "nest"
		if active and active.r.type == "nest":
			has_nest = true
		if has_nest:
			types.erase("nest")
	var type := force_type
	if type == "":
		var bag := []
		for t in types:
			var seen := false
			for h in Game.S.history:
				if h.type == t:
					seen = true
			bag.append(t)
			if not seen:
				bag.append(t)
				bag.append(t)
		type = U.pick(bag)
	var T: Dictionary = TYPES[type]
	var sites := []
	for s in Game.world.sites:
		if s.kind == T.kind and not busy.has(s.id) and not s.open:
			sites.append(s)
	if sites.is_empty():
		return null
	if T.has("site"):
		sites = sites.filter(func(s): return s.id == T.site)
		if sites.is_empty():
			return null
	var site = U.pick(sites)
	if force_type == "collapse" and not busy.has("S1"):
		site = Game.world.site_by_id("S1")
	var pri: int = 3 if T.get("boss", false) else (U.pick([2, 3]) if type == "cable" else U.pick([0, 1, 1, 2]))
	Game.S.seq = int(Game.S.seq) + 1
	var r := {"no": "HF-%04d" % Game.S.seq, "type": type, "site": site, "pri": pri, "time": Game.S.clock, "title": T.title,
		"desc": U.pick(T.desc), "info": T.info, "pay": roundi(T.pay * PRI[pri][1] / 10.0) * 10, "xp": T.xp, "par": T.par,
		"tools": T.tools, "mats": T.mats, "is_new": true}
	pending.append(r)
	Sfx.play("notify", null, 0.6)
	toast(I18n.t("New report {no}: {title} — {pri} priority", {"no": r.no, "title": I18n.t(r.title), "pri": I18n.t(PRI[pri][0])}), "report", 5)
	refresh()
	return r

func accept(r: Dictionary) -> void:
	if active:
		toast("Finish or abandon your current work order first.", "warn")
		return
	pending.erase(r)
	var T: Dictionary = TYPES[r.type]
	var ideal: Dictionary = T.mats.duplicate()
	ideal.erase("flare")
	ideal.erase("medkit")
	var m := {"r": r, "T": T, "site": r.site, "steps": [], "i": 0, "flags": {}, "objs": [], "creatures": [], "p": {},
		"ev": {"q": [], "safety": 0, "dmg": 0, "used": 0, "notes": []}, "ideal": ideal, "t0": Game.real_time, "dread": 0.0,
		"complete": false, "arrived": false, "citizen": null, "cit_line": "", "cit_said": false, "haz_t": 9.0, "haz_warn": false, "hafar": null, "boss": null}
	active = m
	T.setup.call(m)
	m.steps = T.steps.call(m)
	enter_step(m)
	# built when shown, so the job title and street follow a language switch too
	radio("Dispatch", func() -> String:
		var title: String = I18n.t(r.title) if I18n.lang == "ar" else String(r.title).to_lower()
		return I18n.t("Unit 07, work order {no} is yours: {title} on {street}. Route is on your map.", {"no": r.no, "title": title, "street": I18n.place(r.site.street)}))
	refresh()

func enter_step(m: Dictionary) -> void:
	if m.i >= m.steps.size():
		return
	var st: Dictionary = m.steps[m.i]
	if st.get("targets") is Callable:
		st.targets = st.targets.call()
	if st.has("enter"):
		st.enter.call(m)

func abandon() -> void:
	var m = active
	if m == null:
		return
	_cleanup(m, false)
	active = null
	Game.S.rep = maxi(0, int(Game.S.rep) - 5)
	m.r.is_new = false
	pending.push_front(m.r)
	toast("Work order returned to the queue. Reputation −5.", "warn")
	refresh()

func _cleanup(m: Dictionary, patched: bool) -> void:
	var gone := []
	for c in m.creatures:
		if is_instance_valid(c.mesh):
			c.mesh.queue_free()
		c.gone = true
		gone.append(c)
	var keep := []
	for c in Game.creatures.list:
		if not gone.has(c):
			keep.append(c)
	Game.creatures.list = keep
	Game.creatures.clear_pipes()
	if m.T.has("cleanup"):
		m.T.cleanup.call(m)
	var s = m.site
	if m.T.kind == "lot" and patched:
		s.close(false)
	else:
		s.close(patched)
	Sfx.loop("site", "", false)
	Sfx.loop("tool", "", false)
	U.light_e(work_light, 0)
func event(type: String, d: Dictionary) -> void:
	var m = active
	if m == null:
		return
	var P: Player = Game.player
	var near := Vector2(P.global_position.x - m.site.x, P.global_position.z - m.site.z).length() < 40
	match type:
		"hurt":
			if near and not m.T.get("combat", false):
				m.ev.safety += {"fall": 12, "monster": 5, "shock": 25, "collapse": 10}.get(d.kind, 4)
				if d.kind == "fall":
					m.ev.notes.append("Fell into the excavation")
				if d.kind == "shock":
					m.ev.notes.append("Electric shock — worked near a live cable")
		"crash":
			m.ev.dmg += 1
			m.ev.notes.append(I18n.t("Vehicle collision at {v} km/h", {"v": roundi(d.speed * 3.6)}))
		"truckpit":
			m.ev.dmg += 3
			m.ev.notes.append("Drove the truck into the excavation")
		"emerge":
			if d.c.type == "hafar" and not m.flags.get("seen_monster", false):
				m.flags.seen_monster = true
				toast("THE MATRIARCH" if d.c.boss else "Something is coming out of the tunnel.", "danger", 4)
		"retreat":
			if d.c.type == "hafar":
				toast("She retreats into the dark... for now." if d.c.boss else "It crawled back into the tunnel. Seal it — now!", "ok", 4)

# ------------------------------------------------------------------ interaction engine
func req_tools(t: Dictionary) -> Array:
	if t.tool is Array:
		return t.tool
	return [] if t.tool == "hand" else [t.tool]

func or_list(a: Array) -> String:
	var names := []
	for x in a:
		names.append(Items.tool_name(x))
	return (" " + I18n.t("or") + " ").join(names)

func target_y(m: Dictionary, t: Dictionary) -> float:
	return m.site.floor_y if t.pit else t.y

func targets_for(m: Dictionary) -> Array:
	if m.i >= m.steps.size():
		return []
	var st: Dictionary = m.steps[m.i]
	var out := []
	if st.get("targets") is Array:
		for t in st.targets:
			if t.done < t.n:
				out.append(t)
	return out

func tool_ok(t: Dictionary) -> bool:
	return t.tool is String and t.tool == "hand" or req_tools(t).has(Game.player.tool)

func cur_hand() -> bool:
	return cur != null and cur.tool is String and cur.tool == "hand"

func current_step():
	if active == null or active.i >= active.steps.size():
		return null
	return active.steps[active.i]

func _melee_press() -> void:
	var P: Player = Game.player
	var tl: Dictionary = Items.TOOLS.get(P.tool, {})
	if Input.is_action_just_pressed("use_tool") and tl.has("melee") and attack_t <= 0 and not Game.ui_open:
		attack_t = 0.55
		hit_done = false

func _stop_tool_loop() -> void:
	Sfx.loop("tool", "", false)

func _prompt(label, sub := "", kind := "", prog := -1.0) -> void:
	if Game.hud:
		Game.hud.prompt(label, sub, kind, prog)

func update(dt: float) -> void:
	var m = active
	var P: Player = Game.player
	Game.markers.show_list([])
	P.using = false
	wrong_cd -= dt
	shock_cd -= dt
	# melee swing (shovel / pickaxe / wrench) — works with or without a mission
	if attack_t > 0:
		attack_t -= dt
		P.using = true
		P.use_anim = "dig" if P.tool == "shovel" else "swing"
		if not hit_done and attack_t < 0.22:
			hit_done = true
			var d: Vector3 = Game.cam.dir
			var f := Vector3(d.x, 0, d.z).normalized()
			var h: bool = Game.creatures.hit(P.global_position, f, Items.TOOLS[P.tool].get("melee", 1.0))
			if not h and Game.boss:
				h = Game.boss.melee(P.global_position, f, Items.TOOLS[P.tool].get("melee", 1.0))
			Sfx.play("hurt" if h else ("pick" if P.tool == "pickaxe" else "shovel"), null, 0.5)
	Game.creatures.update(dt)
	if m == null:
		cur = null
		_prompt(null)
		_stop_tool_loop()
		if not P.in_vehicle:
			_melee_press()
		return
	_site_behaviour(m, dt)
	if P.in_vehicle or P.dead or P.climbing != null:
		cur = null
		_prompt(null)
		_stop_tool_loop()
		metering = false
		return
	if m.i >= m.steps.size():
		_prompt(null)
		return
	var st: Dictionary = m.steps[m.i]
	if st.has("check") and st.check.call(m) and targets_for(m).is_empty():
		_next_step(m)
		return
	var list := targets_for(m)
	var mk := []
	for t in list.slice(0, 12):
		var ok := tool_ok(t)
		mk.append({"pos": Vector3(t.x, target_y(m, t), t.z), "ok": ok, "warn": not ok, "r": t.r})
	Game.markers.show_list(mk)
	var best = null
	var bd := 1e9
	var pp := P.global_position
	for t in list:
		var d := Vector2(pp.x - t.x, pp.z - t.z).length()
		var dy := absf(pp.y - target_y(m, t))
		if d < t.r and (dy < 3.0 if t.any_y else dy < 1.3) and d < bd:
			best = t
			bd = d
	if best != cur:
		if cur != null and cur.timing:
			cur.prog = 0.0
		cur = best
		metering = false
		meter = 0.0
	if cur == null:
		_prompt(null)
		_stop_tool_loop()
		_melee_press()
		return
	var t: Dictionary = cur
	var hand: bool = t.tool is String and t.tool == "hand"
	var ok := tool_ok(t)
	var mat_ok: bool = t.mat == "" or int(Game.S.carry[t.mat]) > 0
	var key := "E" if hand else I18n.t("LMB")
	var label: String = I18n.t(t.label) + (" (%d/%d)" % [t.done + 1, t.n] if t.n > 1 else "")
	if not ok:
		var need := req_tools(t)
		var owned := []
		var in_belt := []
		for x in need:
			if Game.S.owned.has(x):
				owned.append(x)
			if Game.S.belt.has(x):
				in_belt.append(x)
		var sub := ""
		if not in_belt.is_empty():
			var ks := []
			for x in in_belt:
				ks.append(str(Game.S.belt.find(x) + 1))
			sub = I18n.t("Equip {t} ({k})", {"t": or_list(need), "k": "/".join(ks)})
		elif not owned.is_empty():
			sub = I18n.t("Get the {t} from the truck", {"t": or_list(owned)})
		else:
			sub = I18n.t("Requires {t} — buy it at the depot", {"t": or_list(need)})
		_prompt(label, sub, "warn")
		if Input.is_action_just_pressed("use_tool") and wrong_cd < 0 and P.tool != "ak47":
			wrong_cd = 1.0
			Sfx.play("fail", null, 0.3)
		_stop_tool_loop()
		_melee_press()
		return
	if not mat_ok:
		_prompt(label, I18n.t("Need 1× {m} — take it from the truck (rear, E)", {"m": Items.mat_name(t.mat)}), "warn")
		_stop_tool_loop()
		return
	var holding: bool = (Input.is_action_pressed("interact") if hand else Input.is_action_pressed("use_tool")) and not Game.ui_open
	var tool: Dictionary = Items.TOOLS.get(P.tool, {})
	var ty := target_y(m, t)
	if t.timing:
		_prompt(label, I18n.t("Hold {k} to build flow, release in the green band" if t.mat == "concrete" else "Hold {k} to build torque, release in the green band", {"k": key}), "ok")
		if holding:
			metering = true
			meter += dt / 1.5
			P.using = true
			P.use_anim = "hands" if hand else tool.get("anim", "hands")
			if randf() < dt * 8:
				Sfx.play("pour" if t.mat == "concrete" else "ratchet", null, 0.3)
			if t.fx != "" and randf() < dt * 20:
				Game.fx.burst(t.fx, Vector3(t.x, ty + 0.3, t.z), 2)
			if meter > 1.12:
				_release(m, t)
		elif metering:
			_release(m, t)
		return
	var time: float = float(t.time.get(P.tool, 3.0)) if t.time is Dictionary else float(t.time)
	_prompt(label, I18n.t("Hold {k}", {"k": key}) + ("" if hand or tool.is_empty() else " — " + I18n.t(tool.name)), "ok", t.prog)
	if holding:
		P.using = true
		P.use_anim = "hands" if hand else tool.get("anim", "hands")
		t.prog += dt / time
		Game.creatures.tool_noise = maxf(Game.creatures.tool_noise, 0.05 if hand else float(tool.get("noise", 0.1)))
		if not hand and tool.has("loop"):
			Sfx.loop("tool", tool.loop, true, Vector3(t.x, ty, t.z), 0.55)
		use_cycle -= dt
		if use_cycle <= 0:
			var anim: String = "hands" if hand else tool.get("anim", "hands")
			use_cycle = {"dig": 0.9, "swing": 1.0, "rake": 1.0, "measure": 1.4, "place": 0.8, "twist": 0.7, "hands": 0.9, "aim": 2.0}.get(anim, 0.6)
			var snd: String = ("pour" if t.mat != "" else "shovel") if hand else String(tool.get("sound", ""))
			if snd != "":
				var at := Vector3(t.x, ty + 0.5, t.z)
				if anim == "swing":
					get_tree().create_timer(0.62).timeout.connect(func(): Sfx.play(snd, at, 0.7))
				else:
					Sfx.play(snd, at, 0.7)
			if t.fx != "":
				Game.fx.burst(t.fx, Vector3(t.x, ty + 0.25, t.z), 4 if t.fx == "weld" else 10)
		if t.fx == "weld" and randf() < 0.6:
			Game.fx.burst("weld", Vector3(t.x, ty + 1.4, t.z), 2)
		if P.tool == "jackhammer" and randf() < 0.5:
			Game.fx.burst(t.fx if t.fx != "" else "dust", Vector3(t.x, ty + 0.1, t.z), 2)
			Game.cam.shake(0.05)
		if t.has("on_progress"):
			t.on_progress.call(m, t, (t.done + t.prog) / t.n)
		if t.prog >= 1:
			_unit_done(m, t, 100)
	else:
		_stop_tool_loop()
		use_cycle = 0.0

func _release(m: Dictionary, t: Dictionary) -> void:
	var v := meter
	metering = false
	meter = 0.0
	var q := 0
	if v >= 0.62 and v <= 0.84:
		q = 100
	elif (v >= 0.5 and v < 0.62) or (v > 0.84 and v <= 0.93):
		q = 78
	if q > 0:
		toast("Perfect!" if q == 100 else "Acceptable.", "ok" if q == 100 else "info", 1.5)
		_unit_done(m, t, q)
		return
	if v < 0.5:
		toast("Too little — keep pouring." if t.mat == "concrete" else "Too loose — try again.", "info", 1.5)
		return
	Sfx.play("fail")
	if t.mat != "":
		Game.S.carry[t.mat] = int(Game.S.carry[t.mat]) - 1
		m.ev.used += 1
		toast("Spilled! A whole bag wasted.", "warn", 2.5)
		Game.fx.burst("concrete", Vector3(t.x, target_y(m, t) + 0.3, t.z), 30)
	else:
		m.ev.dmg += 1
		m.ev.notes.append("Over-torqued a fitting")
		toast("Over-torqued! The fitting cracked — redo it.", "warn", 2.5)
		Sfx.play("pick")
	m.ev.q.append(40)
	refresh()

func _unit_done(m: Dictionary, t: Dictionary, q: int) -> void:
	t.prog = 0.0
	t.done += 1
	t.q = q
	if t.mat != "":
		Game.S.carry[t.mat] = int(Game.S.carry[t.mat]) - 1
		m.ev.used += 1
	m.ev.q.append(q)
	if t.has("on_done"):
		t.on_done.call(m, t)
	Sfx.play("click", null, 0.6)
	_stop_tool_loop()
	if t.has("on_progress"):
		t.on_progress.call(m, t, float(t.done) / t.n)
	var st: Dictionary = m.steps[m.i]
	if targets_for(m).is_empty() and (not st.has("check") or st.check.call(m)):
		_next_step(m)
	refresh()

func _next_step(m: Dictionary) -> void:
	var st: Dictionary = m.steps[m.i]
	if st.has("exit"):
		st.exit.call(m)
	m.i += 1
	cur = null
	if m.i >= m.steps.size():
		m.complete = true
		Sfx.play("ok")
		radio("Dispatch", "Good work, Unit 07. Submit the work order from your tablet when ready (Tab).")
		toast("All repair steps complete — submit the work order (Tab).", "ok", 6)
	else:
		Sfx.play("ok", null, 0.4)
		enter_step(m)
		var ns: Dictionary = m.steps[m.i]
		toast(I18n.t("Next: {s}", {"s": I18n.t(ns.text, ns.get("tp", {}))}), "step", 4)
	refresh()

## debug/autotest: complete the current step instantly (runs every on_done/exit like a player would)
func debug_complete_step() -> void:
	var m = active
	if m == null or m.i >= m.steps.size():
		return
	var st: Dictionary = m.steps[m.i]
	if st.get("targets") is Array:
		for t in st.targets:
			while t.done < t.n:
				if t.mat != "":
					Game.S.carry[t.mat] = int(Game.S.carry[t.mat]) + 1
				_unit_done(m, t, 100)
				if m.i >= m.steps.size() or m.steps[m.i] != st:
					return
	if m.i < m.steps.size() and m.steps[m.i] == st:
		_next_step(m)

# ------------------------------------------------------------------ per-site behaviour
func _site_behaviour(m: Dictionary, dt: float) -> void:
	var s = m.site
	var P: Player = Game.player
	var T: Truck = Game.truck
	var me: Vector3 = T.global_position if P.in_vehicle else P.global_position
	var d := Vector2(me.x - s.x, me.z - s.z).length()
	if not m.arrived and d < 30:
		m.arrived = true
		radio("Dispatch", U.pick(["On site, Unit 07. Park safe, beacon on, and unload what you need.", "You're at the location. Remember: cones before anything else.", "Arrived. Take what you need from the back of the truck."]))
	T.parked_at_site = Vector2(T.global_position.x - s.x, T.global_position.z - s.z).length() < 30
	if m.citizen and is_instance_valid(m.citizen):
		var cz: HumanRig = m.citizen
		cz.set_locomotion(0, 0, 0, dt)
		cz.set_action("talk", dt)
		var cd := Vector2(P.global_position.x - cz.global_position.x, P.global_position.z - cz.global_position.z).length()
		if cd < 4 and not P.in_vehicle and not m.cit_said:
			m.cit_said = true
			radio("Resident", m.cit_line)
		if cd < 8:
			cz.rotation.y += U.ang_diff(cz.rotation.y, atan2(P.global_position.x - cz.global_position.x, P.global_position.z - cz.global_position.z)) * minf(1.0, dt * 3)
	# work light at night
	s.work_light_on = s.group != null
	var night: float = Game.sky.night
	if s.group != null and s.lamp != null and is_instance_valid(s.lamp):
		U.light_e(s.lamp, 2.4 * (1.0 - m.dread * 0.6 * (1.0 if randf() < 0.08 else 0.4)) if night > 0.3 else 0.0)
		if s.lamp_head:
			var lm = s.lamp_head.material_override
			if lm is StandardMaterial3D:
				lm.emission_energy_multiplier = 4.0 if s.lamp.light_energy > 0 else 0.0
	match m.r.type:
		"pipe":
			if m.flags.flow:
				if not s.open:
					if m.p.puddle.scale.x < 6:
						m.p.puddle.scale *= 1 + dt * 0.01
					if randf() < dt * 12:
						Game.fx.burst("water", Vector3(s.x, 0.1, s.z), 2)
				elif m.flags.leak_at >= 0 and randf() < dt * 20:
					var o := 0.55 if m.flags.leak_at else -0.55
					Game.fx.burst("water", Vector3(s.x + (o if s.axis == "z" else 0.0), s.floor_y + 0.5, s.z + (o if s.axis == "x" else 0.0)), 3)
				Sfx.loop("site", "water", d < 40 and not s.open, Vector3(s.x, 0, s.z), 0.5)
			else:
				Sfx.loop("site", "", false)
		"cable":
			var cp: Vector3 = m.p.cable_pos
			if m.flags.live:
				if randf() < dt * 3:
					Game.fx.burst("spark", cp + Vector3(0, 0.1, 0), 8)
					if d < 25:
						Sfx.play("click", cp, 0.5)
				Sfx.loop("site", "buzz", d < 30, cp, 0.4)
				var pp := P.global_position
				if not P.in_vehicle and Vector2(pp.x - cp.x, pp.z - cp.z).length() < 1.1 and absf(pp.y - cp.y) < 1.4 and shock_cd < 0:
					shock_cd = 2.5
					Sfx.play("shock", null, 1.0)
					Game.fx.burst("spark", pp + Vector3(0, 1, 0), 30)
					P.hurt(22, cp, "shock")
					toast("ELECTRIC SHOCK! Isolate the supply before touching the cable.", "danger", 4)
			else:
				Sfx.loop("site", "", false)
		"structural":
			if not m.flags.supported and s.open and P.in_pit():
				m.haz_t -= dt
				if m.haz_t < 2 and not m.haz_warn:
					m.haz_warn = true
					Sfx.play("rumble", null, 0.7)
					Game.cam.shake(0.25)
					toast("The wall is shifting! Move away from the edges!", "danger", 2)
				if m.haz_t < 0:
					m.haz_t = randf_range(8, 13)
					m.haz_warn = false
					var wx: float = s.x + randf_range(-s.hx, s.hx) * 0.8
					var wz: float = s.z + (-1.0 if randf() < 0.5 else 1.0) * (s.hz - 0.5)
					for i in 4:
						Game.fx.burst("dust", Vector3(wx + randf_range(-1, 1), s.surface, wz), 12)
					Sfx.play("crash", Vector3(wx, s.floor_y, wz), 0.5)
					if Vector2(P.global_position.x - wx, P.global_position.z - wz).length() < 2.2:
						P.hurt(10, Vector3(wx, 0, wz), "collapse")

func dread_at(x: float, z: float) -> float:
	var m = active
	if m == null or m.dread <= 0:
		return 0.0
	var d := Vector2(x - m.site.x, z - m.site.z).length()
	return m.dread * clampf(1 - (d - 12) / 55.0, 0, 1)

# ------------------------------------------------------------------ evaluation
func submit():
	var m = active
	if m == null or not m.complete:
		return null
	if Game.hud:
		Game.hud.clear_toasts()
	var secs: float = Game.real_time - m.t0
	var quality := 100.0
	if not m.ev.q.is_empty():
		var sum := 0.0
		for q in m.ev.q:
			sum += q
		quality = sum / m.ev.q.size()
	var par: float = m.r.par
	var time := clampf(100 - maxf(0, secs - par) / par * 100, 25, 100)
	var ideal := 0
	for k in m.ideal:
		ideal += int(m.ideal[k])
	var materials := clampf(float(ideal) / maxf(ideal, m.ev.used) * 100.0, 0, 100) if ideal > 0 else 100.0
	var safety := clampf(100 - m.ev.safety, 0, 100)
	var damage := clampf(100 - m.ev.dmg * 14, 0, 100)
	var overall := quality * 0.3 + time * 0.15 + materials * 0.15 + safety * 0.25 + damage * 0.15
	var grade := "S" if overall >= 92 else ("A" if overall >= 80 else ("B" if overall >= 65 else ("C" if overall >= 50 else "D")))
	var pay := roundi(m.r.pay * (0.55 + overall / 100.0 * 0.75) / 10.0) * 10
	var xp := roundi(m.r.xp * (0.5 + overall / 100.0))
	var rep := roundi(overall / 10.0)
	_cleanup(m, true)
	Game.S.money = int(Game.S.money) + pay
	Game.S.rep = int(Game.S.rep) + rep
	Game.S.done = int(Game.S.done) + 1
	var lvl_up := Game.add_xp(xp)
	Game.S.history.append({"no": m.r.no, "type": m.r.type, "grade": grade, "pay": pay})
	active = null
	if m.r.has("story") and Game.main and Game.main.story:
		Game.main.story.complete(m.r.story)
	Game.save()
	refresh()
	return {"r": m.r, "secs": secs, "quality": quality, "time": time, "materials": materials, "safety": safety, "damage": damage,
		"overall": overall, "grade": grade, "pay": pay, "xp": xp, "rep": rep, "lvl_up": lvl_up, "notes": m.ev.notes, "used": m.ev.used, "ideal": ideal}

func update_dispatch(dt: float) -> void:
	next_report -= dt
	if next_report < 0:
		next_report = randf_range(55, 95)
		if pending.size() < 4:
			make_report()

class_name Panels
## Full-screen sheets: dispatch tablet (reports / work order / career), city map, truck storage,
## depot (materials / tools / upgrades / crew room), work-order results, pause & settings, knock-out,
## and the title screen. Built from UIKit widgets; every action re-renders the sheet.

const CONTROLS := [["WASD", "Walk / drive"], ["Shift", "Run"], ["Mouse", "Look (click the game to capture; or hold right mouse)"],
	["E", "Interact: truck door, tailgate storage, ladder, depot, hand tasks"], ["Left mouse", "Use the equipped tool (hold)"],
	["1–6 / Q", "Switch tool / holster"], ["F", "Flashlight on/off"], ["G", "Throw a road flare"], ["H", "First-aid kit (on foot) · Horn (driving)"],
	["Tab", "Dispatch tablet: reports, work order, submit"], ["M", "City map & navigation"], ["L / B", "Headlights / beacon (driving)"],
	["Space", "Jump / handbrake"], ["Esc", "Pause & help"]]

static func build(h, name: String) -> Control:
	match name:
		"dispatch": return dispatch(h)
		"map": return map_panel(h)
		"truck": return truck(h)
		"depot": return depot(h)
		"result": return result(h)
		"pause": return pause(h)
		"ko": return ko(h)
	return Control.new()

static func _head(h, en: String, ar: String) -> Control:
	var t := UIKit.raw(ar if I18n.lang == "ar" else en, UIKit.TITLE, UIKit.INK, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var x := UIKit.btn("✕", func(): h.close(), "ghost")
	x.custom_minimum_size = Vector2(40, 40)
	x.tooltip_text = I18n.t("Close")
	var row := UIKit.hb([t, x])
	return row

static func _scroll(c: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(c)
	return s

## empty state for a tab: centred in the panel, a clear title, one line of help and (when there is an
## obvious next step) the button that takes you there. Replaces a lone card stuck in the top corner.
static func _empty(title: String, text: String, action := "", cb := Callable(), params := {}, kind := "") -> Control:
	var box := UIKit.vb([], 10)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var t := UIKit.lbl(title, UIKit.HEAD, UIKit.INK, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var p := UIKit.para(text, 14, UIKit.MUTED)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.custom_minimum_size.x = 380
	box.add_child(p)
	if action != "":
		var b := UIKit.btn(action, cb, kind, false, params)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.name = "EmptyAction"
		box.add_child(b)
	var c := CenterContainer.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_child(box)
	return c

static func _cols(a: Control, b: Control, ra := 1.0, rb := 1.0) -> HBoxContainer:
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.size_flags_stretch_ratio = ra
	b.size_flags_stretch_ratio = rb
	return UIKit.hb([a, b], 16)

static func _tabs(cur: String, list: Array, cb: Callable) -> HBoxContainer:
	var row := UIKit.hb([], 6)
	for t in list:
		var k: String = t[0]
		row.add_child(UIKit.btn(t[1], func(): cb.call(k), "tab_on" if cur == k else "tab"))
	return row

static func _kv(rows: Array) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 4)
	for r in rows:
		var k := UIKit.lbl(r[0], 13, UIKit.MUTED, true)
		var v := UIKit.para(str(r[1]), 14, r[2] if r.size() > 2 else UIKit.INK)
		v.custom_minimum_size = Vector2(220, 0)
		g.add_child(k)
		g.add_child(v)
	return g

## a card or block that should sit at the top of the sheet instead of stretching to its full height
static func _top(c: Control) -> Control:
	if c is ScrollContainer:
		return c
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var v := UIKit.vb([c])
	return v

static func _pill(text: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.sb(Color(col, 0.22), 20, 0, Color.TRANSPARENT, 10))
	p.add_child(UIKit.raw(text, 12, col.lightened(0.35), true))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p

# ------------------------------------------------------------------ list rows, tiles, steps
## distance from the player (or the truck) to a world point, formatted "350 m" / "1.2 km"
static func _dist_to(x: float, z: float) -> String:
	var P = Game.player
	var me: Vector3 = Game.truck.global_position if P.in_vehicle else P.global_position
	var d := Vector2(me.x, me.z).distance_to(Vector2(x, z))
	if d < 25:
		return I18n.t("Here")
	if d >= 1000:
		return I18n.t("{n} km", {"n": "%.1f" % (d / 1000.0)})
	return I18n.t("{n} m", {"n": roundi(d / 10.0) * 10})

## a selectable list row: a coloured accent strip at the reading-start edge, a bold first line with a
## right-aligned detail, and a quieter second line. The whole row is one button.
static func _list_row(title: String, detail: String, sub: String, sub2: String, accent: Color, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0, 62)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var base := Color(UIKit.GREEN, 0.18) if on else UIKit.RAISED
	var hov := Color(UIKit.GREEN, 0.24) if on else Color(1, 1, 1, 0.09)
	for st in [["normal", base], ["hover", hov], ["pressed", hov], ["focus", base]]:
		var s := UIKit.sb(st[1], UIKit.R, 0, Color.TRANSPARENT, 0)
		s.border_color = accent
		if UIKit.rtl():
			s.border_width_right = 3
		else:
			s.border_width_left = 3
		b.add_theme_stylebox_override(st[0], s)
	var t1 := UIKit.raw(title, UIKit.BODY, UIKit.INK, true)
	t1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t1.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var d1 := UIKit.raw(detail, UIKit.SMALL, UIKit.MUTED)
	var t2 := UIKit.raw(sub, UIKit.SMALL, UIKit.SAND)
	t2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t2.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var d2 := UIKit.raw(sub2, UIKit.SMALL, UIKit.MUTED)
	var box := UIKit.vb([UIKit.hb([t1, d1], 10), UIKit.hb([t2, d2], 10)], 2)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right"]:
		m.add_theme_constant_override("margin_" + k, 16)
	m.add_theme_constant_override("margin_top", 9)
	m.add_theme_constant_override("margin_bottom", 9)
	m.add_child(box)
	for c in [m, box, t1, d1, t2, d2, box.get_child(0), box.get_child(1)]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	b.pressed.connect(func():
		Sfx.play("click", null, 0.35)
		cb.call())
	return b

static func _report_row(h, r: Dictionary, on: bool) -> Button:
	return _list_row(I18n.t(r.title), U.clock(r.time), "%s · %s" % [r.no, I18n.place(r.site.street)], _dist_to(r.site.x, r.site.z),
		Color(Missions.PRI[r.pri][2]), on, func():
			h.sel = r
			h.render_panel())

## a small figure: quiet caption above a bold value
static func _tile(caption: String, value: String, col := UIKit.INK) -> Control:
	var v := UIKit.vb([UIKit.lbl(caption, UIKit.SMALL, UIKit.MUTED), UIKit.raw(value, UIKit.HEAD, col, true)], 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v

## one bullet line (a dot and wrapped text; mirrors for RTL)
static func _bullet(text: String, col := UIKit.INK, dot := UIKit.MUTED) -> Control:
	var d := UIKit.swatch(dot, 5)
	d.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 9)
	m.add_child(d)
	return UIKit.hb([m, UIKit.para(text, 14, col)], 10)

## a requirement chip: icon or colour swatch, name, and a state colour
static func _chip(icon: Control, text: String, ok: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.sb(Color(1, 1, 1, 0.06) if ok else Color(UIKit.RED, 0.14), 6, 0, Color.TRANSPARENT, 8))
	p.add_child(UIKit.hb([icon, UIKit.raw(text, UIKit.SMALL, UIKit.INK if ok else UIKit.RED)], 6))
	return p

static func _flow(children: Array) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	for c in children:
		f.add_child(c)
	return f

## numbered step: a round marker (done = green / current = white / upcoming = faint) and its text
static func _step(n: int, text: String, state: String) -> Control:
	var bg := UIKit.GREEN if state == "done" else (Color(1, 1, 1, 0.92) if state == "now" else Color(1, 1, 1, 0.07))
	var fg := Color.WHITE if state == "done" else (UIKit.PAPER if state == "now" else UIKit.MUTED)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.sb(bg, 12, 0, Color.TRANSPARENT, 0))
	p.custom_minimum_size = Vector2(24, 24)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var l := UIKit.raw(str(n), 12, fg, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	var t := UIKit.para(text, 15, UIKit.INK if state == "now" else (UIKit.MUTED if state == "done" else Color(1, 1, 1, 0.55)))
	if state == "now":
		t.add_theme_font_override("font", UIKit.font_bold)
	return UIKit.hb([p, t], 12)

# ------------------------------------------------------------------ dispatch
static func dispatch(h) -> Control:
	var M = Game.missions
	var m = M.active
	var tabs := _tabs(h.tab, [["reports", I18n.t("Reports ({n})", {"n": M.pending.size()})], ["order", I18n.t("Work order") + (" ✓" if m and m.complete else "")], ["story", I18n.t("Story")], ["career", "Career"]],
		func(k):
			h.tab = k
			h.render_panel())
	var body: Control
	if h.tab == "reports":
		if M.pending.is_empty():
			body = _empty("No reports right now", "New citizen reports arrive every minute or so.", "Open the city map", func(): h.open("map"), {}, "sand")
		else:
			# the selected report, or the first one, is always open: no empty half-screen
			var cur: Dictionary = h.sel if h.sel != null and M.pending.has(h.sel) else M.pending[0]
			var list := UIKit.vb([], 6)
			for r in M.pending:
				list.add_child(_report_row(h, r, r == cur))
			body = _cols(_scroll(list), _scroll(report_card(h, cur)), 0.85, 1.15)
	elif h.tab == "story":
		body = story_tab(h)
	elif h.tab == "order":
		if m == null:
			body = _empty("No active work order", "Accept a report from the Reports tab.",
				"Go to reports ({n})" if not M.pending.is_empty() else "", func():
					h.tab = "reports"
					h.render_panel(), {"n": M.pending.size()})
		else:
			var steps := UIKit.vb([], 10)
			steps.add_child(_step(1, I18n.t("Reach the report location"), "done" if m.arrived else "now"))
			for i in m.steps.size():
				var s: Dictionary = m.steps[i]
				var st := "done" if i < m.i or m.complete else ("now" if i == m.i and m.arrived else "next")
				steps.add_child(_step(i + 2, I18n.t(s.text, s.get("tp", {})), st))
			var note: Control
			if m.complete:
				note = UIKit.para(I18n.t("All repair steps complete.") + " " + I18n.t("Submit to close the work order and receive payment."), 14, UIKit.GREEN_L)
			elif m.i < m.steps.size() and str(m.steps[m.i].get("hint", "")) != "":
				note = UIKit.para(I18n.t(m.steps[m.i].hint), 14, UIKit.SAND)
			else:
				note = Control.new()
			var abandon := UIKit.btn("Click again to abandon (−5 rep)" if h.confirm_ab else "Abandon", func():
				if h.confirm_ab:
					h.confirm_ab = false
					M.abandon()
				else:
					h.confirm_ab = true
				h.render_panel(), "danger")
			var title := UIKit.lbl(m.r.title, UIKit.TITLE, UIKit.INK, true)
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var head := UIKit.vb([UIKit.hb([title, _pill(I18n.t(Missions.PRI[m.r.pri][0]), Color(Missions.PRI[m.r.pri][2]))], 10),
				UIKit.raw("%s · %s" % [m.r.no, I18n.place(m.site.site_name)], UIKit.SMALL, UIKit.SAND),
				UIKit.para(I18n.t(m.T.goal), 15, UIKit.INK)], 6)
			var left := UIKit.card([head, UIKit.section("Steps"), steps, note,
				UIKit.hb([UIKit.btn("Submit work order", func(): submit(h), "", not m.complete), UIKit.btn("Show on map", func(): h.open("map"), "sand"), UIKit.spacer(), abandon])])
			left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			body = _scroll(left)
	else:
		var S := Game.S
		var need := Game.xp_for(int(S.level) + 1)
		var prev := Game.xp_for(int(S.level))
		var k := clampf(float(int(S.xp) - prev) / maxf(1.0, need - prev), 0.0, 1.0)
		var xpb := UIKit.bar(k * 100.0, UIKit.GREEN_L, 200, 6)
		xpb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var left := UIKit.card([
			UIKit.lbl("Municipal Engineer, level {n}", UIKit.TITLE, UIKit.INK, true, {"n": int(S.level)}),
			UIKit.vb([xpb, UIKit.lbl("{xp} XP · {need} to level {n}", UIKit.SMALL, UIKit.MUTED, false, {"xp": int(S.xp), "need": need - int(S.xp), "n": int(S.level) + 1})], 6),
			UIKit.hb([_tile("Balance", U.money(int(S.money))), _tile("Reputation", str(int(S.rep))), _tile("Work orders closed", str(int(S.done)))], 16),
			UIKit.section("Unlocks"),
			_bullet(I18n.t("L1 road collapse & strange noises")), _bullet(I18n.t("L2 water pipes & electrical")),
			_bullet(I18n.t("L3 unstable excavations")), _bullet(I18n.t("L4 the night-watchman case"))])
		left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var hist := UIKit.vb([], 0)
		if S.history.is_empty():
			hist.add_child(UIKit.lbl("No closed work orders yet.", 14, UIKit.MUTED))
		var hs: Array = S.history.slice(-10)
		hs.reverse()
		for x in hs:
			var gcol: Color = UIKit.GREEN_L if x.grade in ["S", "A", "B"] else (UIKit.AMBER if x.grade == "C" else UIKit.RED)
			var g := UIKit.raw(str(x.grade), UIKit.HEAD, gcol, true)
			g.custom_minimum_size = Vector2(26, 0)
			var nm := UIKit.vb([UIKit.raw(I18n.t(M.TYPES[x.type].title), 14, UIKit.INK, true), UIKit.raw(str(x.no), 12, UIKit.MUTED)], 0)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var row := UIKit.hb([g, nm, UIKit.raw(U.money(int(x.pay)), 14, UIKit.GREEN_L, true)], 12)
			var rm := MarginContainer.new()
			rm.add_theme_constant_override("margin_top", 6)
			rm.add_theme_constant_override("margin_bottom", 6)
			rm.add_child(row)
			hist.add_child(rm)
		var right := UIKit.card([UIKit.lbl("History", UIKit.HEAD, UIKit.INK, true), hist])
		right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		body = _cols(_top(left), _scroll(right))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return UIKit.vb([_head(h, "Balady Field · Dispatch", "بلدي ميداني · البلاغات"), tabs, body], 14)

## Story Mode: one card per story mission, in order: number, title, one line, status and its actions
## (start / play again, watch the cinematic). Every mission can be started at any time.
static func story_tab(h) -> Control:
	var ST = Game.main.story
	var M = Game.missions
	var list := UIKit.vb([], 12)
	list.add_child(UIKit.lbl("Your story so far", UIKit.HEAD, UIKit.INK, true))
	var n := 0
	for sm in Story.MISSIONS:
		n += 1
		var id: String = sm.id
		var st: String = ST.status(id)
		var pill: Control
		match st:
			"done": pill = _pill(I18n.t("Completed"), UIKit.GREEN_L)
			_: pill = _pill(I18n.t("Available"), UIKit.AMBER) if ST.playable(id) else _pill(I18n.t("Coming soon"), UIKit.MUTED)
		var title := UIKit.lbl(sm.title, UIKit.TITLE, UIKit.INK, true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rows: Array = [UIKit.lbl("Mission {n}", UIKit.SMALL, UIKit.SAND, true, {"n": n}), UIKit.hb([title, pill], 10),
			UIKit.para(I18n.t(sm.desc), 15, UIKit.INK)]
		if not ST.playable(id) and Story.CINES.has(sm.cine):
			# the cinematic is in, the gameplay after it isn't yet: it can be watched
			rows.append(UIKit.para(I18n.t("Gameplay arrives in the next update. You can already watch the cinematic."), 14, UIKit.SAND))
			var w0 := UIKit.btn("Watch the cinematic", func(): ST.replay(sm.cine), "sand", M.active != null)
			w0.name = "StoryWatch_" + id
			rows.append(UIKit.hb([w0], 10))
		elif not ST.playable(id):
			rows.append(UIKit.para(I18n.t("Being built — arrives in the next update."), 14, UIKit.SAND))
		else:
			var acts := UIKit.hb([], 10)
			var go := UIKit.btn("Play again" if st == "done" else "Start", func(): ST.start(id, not ST.seen(sm.cine)))
			go.name = "StoryStart_" + id
			acts.add_child(go)
			var w := UIKit.btn("Watch the cinematic", func(): ST.replay(sm.cine), "sand", M.active != null)
			w.name = "StoryWatch_" + id
			acts.add_child(w)
			if sm.has("ending") and st == "done":
				# the game's ending (Cinematic Three and the end screen), once it has been reached
				var we := UIKit.btn("Watch the ending", func(): ST.replay(sm.ending), "sand", M.active != null)
				we.name = "StoryEnding_" + id
				acts.add_child(we)
			rows.append(acts)
			if M.active != null:
				rows.append(UIKit.para(I18n.t("Starting a story mission abandons your current work order."), 13, UIKit.MUTED))
		list.add_child(UIKit.card(rows))
	return _scroll(list)

static func submit(h) -> void:
	var r = Game.missions.submit()
	if r != null:
		Sfx.play("level" if r.lvl_up else "ok")
		h.open("result", r)

static func report_card(h, r: Dictionary) -> Control:
	var M = Game.missions
	var S := Game.S
	var T: Dictionary = M.TYPES[r.type]
	var title := UIKit.lbl(r.title, UIKit.TITLE, UIKit.INK, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pc := Color(Missions.PRI[r.pri][2])
	var items: Array = [
		UIKit.hb([title, _pill(I18n.t("{p} priority", {"p": I18n.t(Missions.PRI[r.pri][0])}), pc)], 10),
		UIKit.raw("%s · %s" % [r.no, I18n.place(r.site.site_name)], UIKit.SMALL, UIKit.SAND),
		UIKit.para("«%s»" % I18n.t(r.desc), 15, UIKit.INK),
		UIKit.hb([_tile("Max payment", U.money(roundi(r.pay * 1.3)), UIKit.GREEN_L), _tile("Experience", I18n.t("{n} XP", {"n": r.xp})),
			_tile("Distance", _dist_to(r.site.x, r.site.z)), _tile("Reported", U.clock(r.time))], 12),
		UIKit.section("Objective"), UIKit.para(I18n.t(T.goal), 14, UIKit.INK),
	]
	if T.get("monster", false):
		items.append(_bullet(I18n.t("Previous crew report missing"), UIKit.RED, UIKit.RED))
	if not r.info.is_empty():
		items.append(UIKit.section("Available information"))
		for i in r.info:
			items.append(_bullet(I18n.t(i)))
	var need := []
	for t in r.tools:
		var own: bool = S.owned.has(t)
		need.append(_chip(UIKit.icon_rect(t, 20), Items.tool_name(t) + ("" if own else " · " + I18n.t("not owned")), own))
	for k in r.mats:
		var have: int = int(S.stock[k]) + int(S.carry[k])
		var n: int = r.mats[k]
		need.append(_chip(UIKit.swatch(Items.MATS[k].color, 12), "%d× %s · %s" % [n, Items.mat_name(k), I18n.t("have {n}", {"n": have})], have >= n))
	if not need.is_empty():
		items.append(UIKit.section("Tools & materials"))
		items.append(_flow(need))
	var accept := UIKit.btn("Finish current order first" if M.active else "Accept work order", func():
		M.accept(r)
		h.sel = null
		h.tab = "order"
		h.close(), "", M.active != null)
	items.append(UIKit.hb([accept, UIKit.btn("Show on map", func():
		h.sel = r
		h.open("map"), "ghost")]))
	var c := UIKit.card(items)
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return c

# ------------------------------------------------------------------ map
static func map_panel(h) -> Control:
	var M = Game.missions
	var mv := MapView.new()
	mv.mode = "big"
	mv.custom_minimum_size = Vector2(560, 560)
	mv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.clicked.connect(func(w: Vector2):
		for r in M.pending:
			if Vector2(r.site.x, r.site.z).distance_to(w) < 14:
				h.sel = r
				h.render_panel()
				return
		h.sel = null
		h.waypoint = {"x": w.x, "z": w.y, "name": Game.world.describe(w.x, w.y), "kind": "wp"}
		h.toast(I18n.t("Waypoint set: {n}", {"n": I18n.place(h.waypoint.name)}), "info")
		h.render_panel())
	var key := func(col: Color, text: String) -> Control:
		return UIKit.hb([UIKit.swatch(col, 8), UIKit.raw(I18n.t(text), 12, UIKit.MUTED)], 6)
	var legend := _flow([key.call(Color("#2fbf7a"), "Active job"), key.call(Color("#e2672b"), "Reports (by priority)"),
		key.call(Color("#3fd68f"), "Depot (restock, upgrades)"), key.call(Color("#ff7a1a"), "You"), key.call(Color("#1e7bff"), "Waypoint")])
	legend.add_theme_constant_override("h_separation", 18)
	var side: Control
	if h.sel != null and M.pending.has(h.sel):
		var back := UIKit.btn(("›  " if UIKit.rtl() else "‹  ") + I18n.t("All places"), func():
			h.sel = null
			h.render_panel(), "ghost")
		back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		side = _scroll(UIKit.vb([back, report_card(h, h.sel)], 8))
	else:
		var v := UIKit.vb([], 8)
		# the current GPS route: the active job always wins over a waypoint (see HUD.nav_target)
		v.add_child(UIKit.section("Route"))
		var job = M.active if M.active != null and not M.active.complete else null
		if job != null:
			v.add_child(_list_row(I18n.t(job.r.title), _dist_to(job.site.x, job.site.z), I18n.place(job.site.site_name), I18n.t("Active job"), Color("#2fbf7a"), true, func(): pass))
		elif h.waypoint != null:
			v.add_child(_list_row(I18n.place(str(h.waypoint.name)), _dist_to(h.waypoint.x, h.waypoint.z), I18n.t("Waypoint"), "", Color("#1e7bff"), true, func(): pass))
			v.add_child(UIKit.hb([UIKit.btn("Clear waypoint", func():
				h.waypoint = null
				h.render_panel(), "ghost")]))
		else:
			v.add_child(UIKit.para("Click a report marker to read it, or click any road to set a GPS waypoint.", 14, UIKit.MUTED))
		v.add_child(UIKit.section("Places"))
		var dp: Vector3 = Game.world.depot
		v.add_child(_list_row(I18n.t("Maintenance depot"), _dist_to(dp.x, dp.z), I18n.t("Restock, tools and upgrades"), "", UIKit.GREEN_L, false, func():
			h.waypoint = {"x": dp.x, "z": dp.z, "name": "Maintenance depot", "kind": "wp"}
			h.toast("Route set to the depot.", "info")
			h.render_panel()))
		for r in M.pending:
			v.add_child(_report_row(h, r, false))
		side = _scroll(v)
	var cols := _cols(UIKit.vb([mv, legend], 10), side, 1.55, 1.0)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return UIKit.vb([_head(h, "City map · Al Rimal", "خريطة الرمال"), cols], 14)

# ------------------------------------------------------------------ truck storage
static func load_kit(h) -> void:
	var S := Game.S
	var m = Game.missions.active
	if m == null:
		return
	var tools := ["flashlight"]
	var mats := {}
	for i in range(m.i, m.steps.size()):
		var st: Dictionary = m.steps[i]
		var ts: Array = st.targets if st.get("targets") is Array else []
		for t in ts:
			if t.done >= t.n:
				continue
			if not (t.tool is String and t.tool == "hand"):
				for x in (t.tool if t.tool is Array else [t.tool]):
					if S.owned.has(x):
						if not tools.has(x):
							tools.append(x)
						break
			if t.mat != "":
				mats[t.mat] = int(mats.get(t.mat, 0)) + t.n - t.done
	for k in m.T.mats:
		if not mats.has(k) and (k == "flare" or k == "medkit"):
			mats[k] = m.T.mats[k]
	var cap: int = Items.belt_cap()
	var want := []
	for t in tools:
		if S.owned.has(t) and want.size() < cap:
			want.append(t)
	var belt := want.duplicate()
	for t in S.belt:
		if not belt.has(t) and belt.size() < cap:
			belt.append(t)
	S.belt = belt
	for k in mats:
		while int(S.carry[k]) < mats[k] and int(S.stock[k]) > 0 and Items.count(S.carry) < Items.pack_cap():
			S.stock[k] = int(S.stock[k]) - 1
			S.carry[k] = int(S.carry[k]) + 1
	Game.truck.refresh_cargo()
	Sfx.play("shovel", null, 0.4)
	var missing := []
	for k in mats:
		if int(S.carry[k]) < mats[k]:
			missing.append("%d× %s" % [mats[k] - int(S.carry[k]), Items.mat_name(k)])
	if missing.is_empty():
		h.toast("Kit loaded for the next steps.", "ok", 5)
	else:
		h.toast(I18n.t("Kit loaded, but short on: {list}", {"list": I18n.t(", ").join(missing)}) + " " + I18n.t("(hands full — make another trip)" if Items.count(S.carry) >= Items.pack_cap() else "(restock at the depot)"), "warn", 5)
	Game.changed()

static func truck(h) -> Control:
	var S := Game.S
	var cap: int = Items.belt_cap()
	var re := func(): Game.changed()
	var move := func(k: String, n: int) -> void:
		# n > 0 takes from the truck into the hands, n < 0 puts back
		if n > 0 and int(S.stock[k]) > 0 and Items.count(S.carry) < Items.pack_cap():
			S.stock[k] = int(S.stock[k]) - 1
			S.carry[k] = int(S.carry[k]) + 1
			Sfx.play("shovel", null, 0.3)
		elif n < 0 and int(S.carry[k]) > 0:
			S.carry[k] = int(S.carry[k]) - 1
			S.stock[k] = int(S.stock[k]) + 1
		Game.truck.refresh_cargo()
		re.call()
	# ---- tools: the belt in hotbar order (with its keys), then what stays in the truck
	var full: bool = S.belt.size() >= cap
	var tools := UIKit.vb([UIKit.hb([UIKit.section("Tool belt"), UIKit.spacer(), UIKit.raw("%d/%d" % [S.belt.size(), cap], UIKit.SMALL, UIKit.AMBER if full else UIKit.MUTED, true)])], 6)
	for i in S.belt.size():
		var id: String = S.belt[i]
		var stow := UIKit.btn("Stow", func():
			S.belt.erase(id)
			if Game.player.tool == id:
				Game.player.set_tool("")
			re.call(), "ghost")
		stow.custom_minimum_size = Vector2(110, 0)
		tools.add_child(_shop_row(UIKit.hb([_key(str(i + 1)), UIKit.icon_rect(id, 32)], 10), Items.tool_name(id), Items.TOOLS[id].desc, [stow]))
	var spare := []
	for id in Items.TOOLS:
		if S.owned.has(id) and not S.belt.has(id):
			spare.append(id)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	tools.add_child(gap)
	tools.add_child(UIKit.hb([UIKit.section("In the truck"), UIKit.spacer(),
		UIKit.lbl("Belt full: stow a tool first." if full and not spare.is_empty() else "", UIKit.SMALL, UIKit.AMBER)]))
	for id in spare:
		var tid: String = id
		var put := UIKit.btn("Put on belt", func():
			if S.belt.size() < cap and not S.belt.has(tid):
				S.belt.append(tid)
			re.call(), "sand", full)
		put.custom_minimum_size = Vector2(110, 0)
		tools.add_child(_shop_row(UIKit.icon_rect(tid, 32), Items.tool_name(tid), Items.TOOLS[tid].desc, [put]))
	if spare.is_empty():
		tools.add_child(UIKit.lbl("Every owned tool is on your belt.", UIKit.SMALL, UIKit.MUTED))
	# ---- materials: two capacity meters, then one row per material with what is in the truck and in hand
	var mats := UIKit.vb([UIKit.section("Materials"),
		_meter("Carrying", Items.count(S.carry), Items.pack_cap()), _meter("Truck bed", Items.count(S.stock), Items.truck_cap())], 5)
	# one caption line over the figure columns, then compact single-line rows
	var cap_in := UIKit.lbl("In truck", UIKit.TINY, UIKit.MUTED)
	var cap_ca := UIKit.lbl("Carried", UIKit.TINY, UIKit.MUTED)
	var cap_act := Control.new()
	cap_act.custom_minimum_size = Vector2(52 * 2 + 6, 0)
	var caps := UIKit.hb([UIKit.spacer(), _ncol(cap_in), _ncol(cap_ca), cap_act], 6)
	var capm := MarginContainer.new()
	for side in ["left", "right"]:
		capm.add_theme_constant_override("margin_" + side, 12)
	capm.add_child(caps)
	mats.add_child(capm)
	for k in Items.MATS:
		var mk: String = k
		var sw := UIKit.swatch(Items.MATS[k].color, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nm := UIKit.lbl(Items.mat_name(k), UIKit.BODY, UIKit.INK, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var minus := UIKit.btn("−1", func(): move.call(mk, -1), "ghost", int(S.carry[k]) <= 0)
		var plus := UIKit.btn("+1", func(): move.call(mk, 1), "sand", not (int(S.stock[k]) > 0 and Items.count(S.carry) < Items.pack_cap()))
		for b in [minus, plus]:
			b.custom_minimum_size = Vector2(52, 30)
			b.text_direction = Control.TEXT_DIRECTION_LTR
		var carried := int(S.carry[k])
		var row := UIKit.hb([sw, nm, _ncol(UIKit.raw(str(int(S.stock[k])), UIKit.BODY, UIKit.INK, true)),
			_ncol(UIKit.raw(str(carried), UIKit.BODY, UIKit.GREEN_L if carried > 0 else UIKit.INK, true)), minus, plus], 6)
		var p := PanelContainer.new()
		var st := UIKit.sb(UIKit.RAISED, UIKit.R, 0, Color.TRANSPARENT, 12)
		st.content_margin_top = 5
		st.content_margin_bottom = 5
		p.add_theme_stylebox_override("panel", st)
		p.add_child(row)
		if int(S.stock[k]) == 0 and carried == 0:
			p.modulate.a = 0.5
		mats.add_child(p)
	var kit := UIKit.btn("Load kit for current job", func(): load_kit(h), "", Game.missions.active == null)
	var ret := UIKit.btn("Return all materials", func():
		for k in S.carry:
			S.stock[k] = int(S.stock[k]) + int(S.carry[k])
			S.carry[k] = 0
		Game.truck.refresh_cargo()
		re.call(), "ghost", Items.count(S.carry) == 0)
	var hint := UIKit.lbl("Keys 1–{b} switch tools on the belt." , UIKit.SMALL, UIKit.MUTED, false, {"b": cap})
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var top := UIKit.hb([kit, ret, UIKit.spacer(), hint], 10)
	var cols := _cols(_scroll(tools), _scroll(mats), 1.0, 1.1)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return UIKit.vb([_head(h, "Unit 07 · Truck storage", "مخزن المركبة · الوحدة 07"), top, cols], 14)

## a fixed-width centred figure column (truck storage rows and their caption line)
static func _ncol(l: Label) -> Label:
	l.custom_minimum_size = Vector2(72, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

## a keyboard key cap with its label (used for the belt slot numbers)
static func _key(k: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.sb(Color(1, 1, 1, 0.1), 5, 0, Color.TRANSPARENT, 0))
	p.custom_minimum_size = Vector2(24, 24)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := UIKit.raw(k, 12, UIKit.INK, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p

## a labelled capacity meter: caption, a thin bar that turns amber when nearly full, and a/b
static func _meter(label: String, a: int, b: int) -> Control:
	var k := float(a) / maxf(1.0, b)
	var l := UIKit.lbl(label, UIKit.SMALL, UIKit.MUTED)
	l.custom_minimum_size = Vector2(90, 0)
	var br := UIKit.bar(k * 100.0, UIKit.AMBER if k > 0.85 else UIKit.GREEN_L, 120, 6)
	br.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var n := UIKit.raw("%d/%d" % [a, b], UIKit.SMALL, UIKit.INK, true)
	n.custom_minimum_size = Vector2(48, 0)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if UIKit.rtl() else HORIZONTAL_ALIGNMENT_LEFT
	return UIKit.hb([l, br, n], 10)

# ------------------------------------------------------------------ depot
## one shop row: a lead visual, the name with a quiet description, then figures and actions at the end
static func _shop_row(lead: Control, title: String, desc: String, tail: Array) -> PanelContainer:
	var t := UIKit.vb([UIKit.lbl(title, UIKit.BODY, UIKit.INK, true)], 2)
	if desc != "":
		t.add_child(UIKit.para(desc, 12, UIKit.MUTED))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := UIKit.hb([lead, t], 14)
	for c in tail:
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(c)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.sb(UIKit.RAISED, UIKit.R, 0, Color.TRANSPARENT, 14))
	p.add_child(row)
	return p

## a figure column of fixed width so rows line up: caption above value
static func _fig(caption: String, value: String, w := 88.0, col := UIKit.INK) -> Control:
	var v := UIKit.vb([UIKit.lbl(caption, UIKit.TINY, UIKit.MUTED), UIKit.raw(value, UIKit.BODY, col, true)], 0)
	v.custom_minimum_size = Vector2(w, 0)
	return v

## upgrade level as filled pips
static func _pips(lv: int, mx: int) -> Control:
	var row := UIKit.hb([], 4)
	for i in mx:
		var r := ColorRect.new()
		r.color = UIKit.GREEN_L if i < lv else Color(1, 1, 1, 0.14)
		r.custom_minimum_size = Vector2(18, 6)
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(r)
	row.custom_minimum_size = Vector2(66, 0)
	return row

## capacity line under the tabs: a label, a thin meter and the balance
static func _capacity(label: String, a: int, b: int) -> Control:
	var k := float(a) / maxf(1.0, b)
	var br := UIKit.bar(k * 100.0, UIKit.AMBER if k > 0.85 else UIKit.GREEN_L, 180, 6)
	br.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bal := UIKit.raw(U.money(int(Game.S.money)), UIKit.HEAD, UIKit.INK, true)
	return UIKit.hb([UIKit.lbl(label, UIKit.SMALL, UIKit.MUTED), br, UIKit.raw("%d/%d" % [a, b], UIKit.SMALL, UIKit.INK, true), UIKit.spacer(),
		UIKit.lbl("Balance", UIKit.SMALL, UIKit.MUTED), bal], 10)

static func depot(h) -> Control:
	var S := Game.S
	var re := func(): Game.changed()
	var tabs := _tabs(h.dtab, [["mats", "Materials"], ["tools", "Tools"], ["upg", "Truck & gear upgrades"], ["rest", "Crew room"]], func(k):
		h.dtab = k
		h.render_panel())
	var body: Control
	var used: int = Items.count(S.stock)
	var cap: int = Items.truck_cap()
	match h.dtab:
		"mats":
			var list := UIKit.vb([], 6)
			for k in Items.MATS:
				var mk: String = k
				var price: int = Items.MATS[k].price
				var tail := [_fig("Price", U.money(price), 96), _fig("In truck", str(int(S.stock[k])), 64)]
				for n in [1, 5]:
					var nn: int = n
					var b := UIKit.btn("+%d" % n, func():
						if int(S.money) >= price * nn and Items.count(S.stock) + nn <= Items.truck_cap():
							S.money = int(S.money) - price * nn
							S.stock[mk] = int(S.stock[mk]) + nn
							Game.truck.refresh_cargo()
							Sfx.play("cone")
							Game.save()
						re.call(), "sand", not (int(S.money) >= price * n and used + n <= cap))
					b.custom_minimum_size.x = 56
					b.text_direction = Control.TEXT_DIRECTION_LTR   # "+5" must not become "5+" in Arabic
					tail.append(b)
				list.add_child(_shop_row(UIKit.swatch(Items.MATS[k].color, 16), Items.mat_name(k), I18n.t(Items.MATS[k].desc), tail))
			body = UIKit.vb([_capacity(I18n.t("Truck storage"), used, cap), _scroll(list)], 12)
		"tools":
			var g := GridContainer.new()
			g.columns = 3
			g.add_theme_constant_override("h_separation", 8)
			g.add_theme_constant_override("v_separation", 8)
			for k in Items.TOOLS:
				var tid: String = k
				var t: Dictionary = Items.TOOLS[k]
				var own: bool = S.owned.has(k)
				var lock: bool = t.level > int(S.level)
				var state: Control
				if own:
					state = _pill(I18n.t("Owned"), UIKit.GREEN)
				elif lock:
					state = UIKit.lbl("Unlocks at level {n}", UIKit.SMALL, UIKit.MUTED, false, {"n": t.level})
				else:
					state = UIKit.btn(I18n.t("Buy") + " · " + U.money(t.price), func():
						if not S.owned.has(tid) and int(S.money) >= t.price and t.level <= int(S.level):
							S.money = int(S.money) - t.price
							S.owned[tid] = 1
							if S.belt.size() < Items.belt_cap():
								S.belt.append(tid)
							Sfx.play("ok")
							h.toast(I18n.t("{t} purchased and stored in the truck.", {"t": Items.tool_name(tid)}), "ok")
							Game.truck.refresh_cargo()
							Game.save()
						re.call(), "sand", int(S.money) < t.price)
				state.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				var ic := UIKit.icon_rect(k, 40)
				ic.modulate.a = 0.45 if lock else 1.0
				var nm := UIKit.vb([UIKit.lbl(Items.tool_name(k), UIKit.BODY, UIKit.INK if not lock else UIKit.MUTED, true), UIKit.para(t.desc, 12, UIKit.MUTED), state], 6)
				nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var p := PanelContainer.new()
				p.add_theme_stylebox_override("panel", UIKit.sb(UIKit.RAISED, UIKit.R, 0, Color.TRANSPARENT, 14))
				p.add_child(UIKit.hb([ic, nm], 12))
				p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				g.add_child(p)
			body = _scroll(g)
		"upg":
			var list := UIKit.vb([], 6)
			for k in Items.UPGRADES:
				var uk: String = k
				var u: Dictionary = Items.UPGRADES[k]
				var lv := int(S.upg[k])
				var mx: bool = lv >= u.max
				var c: int = 0 if mx else u.cost[lv]
				var b := UIKit.btn(I18n.t("Maxed") if mx else I18n.t("Buy") + " · " + U.money(c), func():
					var l2 := int(S.upg[uk])
					if l2 < u.max and int(S.money) >= u.cost[l2]:
						S.money = int(S.money) - u.cost[l2]
						S.upg[uk] = l2 + 1
						Sfx.play("ok")
						h.toast(I18n.t("{u} installed.", {"u": I18n.t(u.name)}), "ok")
						Game.save()
					re.call(), "ghost" if mx else "sand", mx or int(S.money) < c)
				b.custom_minimum_size.x = 150
				list.add_child(_shop_row(Control.new(), I18n.t(u.name), I18n.t(u.desc), [_pips(lv, u.max), b]))
			body = UIKit.vb([_capacity(I18n.t("Truck storage"), used, cap), _scroll(list)], 12)
		_:
			body = UIKit.card([UIKit.lbl("Crew room", UIKit.HEAD, UIKit.INK, true),
				UIKit.para("Tea, dates and a working air conditioner. Rest to restore full health and stamina. The crew also re-parks your truck in the bay.", 15),
				UIKit.hb([UIKit.btn("Rest (free)", func():
					Game.player.hp = 100
					Game.player.st = 100
					Game.main.park_at_depot()
					h.toast("Rested. Health restored.", "ok")
					Game.save()
					re.call())]),
				UIKit.para("Your progress is saved automatically after every work order and purchase.", 13, UIKit.MUTED)])
			body = _top(body)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return UIKit.vb([_head(h, "Maintenance depot", "مستودع الصيانة"), tabs, body], 14)

# ------------------------------------------------------------------ results
static func result(h) -> Control:
	var r: Dictionary = h.data
	var gcol: Color = UIKit.GREEN_L if r.grade in ["S", "A", "B"] else (UIKit.AMBER if r.grade == "C" else UIKit.RED)
	# ---- the verdict: grade, job, pay and what it earned
	var grade := UIKit.raw(r.grade, 96, gcol, true)
	var grade_cap := UIKit.lbl("Grade", UIKit.SMALL, UIKit.MUTED)
	var pay := UIKit.raw("+" + U.money(r.pay), 30, UIKit.GREEN_L, true)
	pay.text_direction = Control.TEXT_DIRECTION_LTR
	var earned := UIKit.lbl("+{xp} XP · +{rep} reputation", UIKit.BODY, UIKit.INK, false, {"xp": r.xp, "rep": r.rep})
	var left_items: Array = [grade_cap, grade, UIKit.lbl(r.r.title, UIKit.HEAD, UIKit.INK, true), UIKit.raw(I18n.place(r.r.site.site_name), UIKit.SMALL, UIKit.SAND)]
	var rule := ColorRect.new()
	rule.color = UIKit.LINE
	rule.custom_minimum_size = Vector2(0, 1)
	left_items.append_array([rule, pay, earned])
	for c in left_items:
		if c is Label:
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if r.lvl_up:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.sb(Color(UIKit.GREEN, 0.3), UIKit.R, 0, Color.TRANSPARENT, 12))
		var pl := UIKit.para("Promoted to level {n}! New report types and tools unlocked.", 14, Color.WHITE, {"n": int(Game.S.level)})
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.add_child(pl)
		left_items.append(p)
	var verdict := UIKit.card(left_items)
	verdict.custom_minimum_size = Vector2(300, 0)
	# ---- the inspection: five scores, three figures, the inspector's notes
	var scores := UIKit.vb([UIKit.section("Inspection")], 8)
	for c in [["Quality", r.quality], ["Time", r.time], ["Materials", r.materials], ["Safety", r.safety], ["No damage", r.damage]]:
		var v: float = c[1]
		var col := UIKit.GREEN_L if v >= 70 else (UIKit.AMBER if v >= 45 else UIKit.RED)
		var l := UIKit.lbl(c[0], UIKit.BODY, UIKit.INK)
		l.custom_minimum_size = Vector2(110, 0)
		var br := UIKit.bar(v, col, 120, 6)
		br.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		br.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var num := UIKit.raw(str(roundi(v)), UIKit.BODY, col, true)
		num.custom_minimum_size = Vector2(36, 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if UIKit.rtl() else HORIZONTAL_ALIGNMENT_RIGHT
		scores.add_child(UIKit.hb([l, br, num], 14))
	var on_time: bool = r.secs <= r.r.par
	var tiles := UIKit.hb([
		_tile("Time on job", U.mmss(r.secs), UIKit.INK if on_time else UIKit.AMBER),
		_tile("Par time", U.mmss(r.r.par)),
		_tile("Materials used", I18n.t("{a} of {b}", {"a": r.used, "b": r.ideal}), UIKit.INK if r.used <= r.ideal else UIKit.AMBER),
		_tile("Overall", "%d/100" % roundi(r.overall), gcol)], 12)
	var notes := UIKit.vb([UIKit.section("Inspector notes")], 4)
	if r.notes.is_empty():
		notes.add_child(_bullet(I18n.t("Clean job. No incidents."), UIKit.INK, UIKit.GREEN_L))
	for n in r.notes:
		notes.add_child(_bullet(I18n.t(n), UIKit.INK, UIKit.AMBER))
	var back := UIKit.btn("Back to work", func(): h.close())
	back.custom_minimum_size = Vector2(200, 0)
	var right := UIKit.vb([scores, _divider(), tiles, _divider(), notes, Control.new(), UIKit.hb([back])], 12)
	right.get_child(5).size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := UIKit.hb([verdict, right], 28)
	var head_en := "Work order closed · %s" % r.r.no
	var head_ar := "تم إغلاق البلاغ · %s" % r.r.no
	return UIKit.vb([_head(h, head_en, head_ar), body], 16)

static func _divider() -> ColorRect:
	var d := ColorRect.new()
	d.color = UIKit.LINE
	d.custom_minimum_size = Vector2(0, 1)
	return d

# ------------------------------------------------------------------ pause / settings
## one settings row: label at the reading start, control(s) at the end
static func _row(label: String, ctl: Control) -> Control:
	var l := UIKit.lbl(label, UIKit.BODY, UIKit.MUTED)
	l.custom_minimum_size = Vector2(170, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return UIKit.hb([l, ctl], 16)

static func _seg(items: Array, cur, cb: Callable) -> HBoxContainer:
	var row := UIKit.hb([], 4)
	for it in items:
		var v = it[0]
		var b := UIKit.btn(it[1], func(): cb.call(v), "tab_on" if cur == v else "tab")
		row.add_child(b)
	return row

static func _slider(v: float, lo: float, hi: float, cb: Callable) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05
	sl.value = v
	sl.custom_minimum_size = Vector2(280, 28)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(cb)
	return sl

static func pause(h) -> Control:
	# side menu: actions first, then the two pages
	var nav := UIKit.vb([], 6)
	nav.custom_minimum_size = Vector2(230, 0)
	var resume := UIKit.btn("Resume", func(): h.close())
	nav.add_child(resume)
	nav.add_child(UIKit.btn("Settings", func():
		h.ptab = "settings"
		h.render_panel(), "sand" if h.ptab == "settings" else "ghost"))
	nav.add_child(UIKit.btn("Controls", func():
		h.ptab = "controls"
		h.render_panel(), "sand" if h.ptab == "controls" else "ghost"))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav.add_child(sp)
	nav.add_child(UIKit.btn("Click again: erase career" if h.confirm_reset else "Start a new career", func():
		if h.confirm_reset:
			Game.main.new_career()
		else:
			h.confirm_reset = true
			h.render_panel(), "danger"))
	nav.add_child(UIKit.btn("Quit", func(): Game.main.quit_game(), "ghost"))
	for b in nav.get_children():
		if b is Button:
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER if b == resume else (HORIZONTAL_ALIGNMENT_RIGHT if UIKit.rtl() else HORIZONTAL_ALIGNMENT_LEFT)
	var page: Control
	if h.ptab == "controls":
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 20)
		g.add_theme_constant_override("v_separation", 10)
		for c in CONTROLS:
			var k := UIKit.raw(c[0], UIKit.SMALL, UIKit.INK, true)
			var kp := PanelContainer.new()
			kp.add_theme_stylebox_override("panel", UIKit.sb(Color(1, 1, 1, 0.08), 6, 0, Color.TRANSPARENT, 8))
			kp.add_child(k)
			kp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			var kc := Control.new()
			kc.custom_minimum_size = Vector2(110, 0)
			var kh := UIKit.hb([kp])
			kh.custom_minimum_size = Vector2(110, 0)
			g.add_child(kh)
			var v := UIKit.para(c[1], UIKit.BODY, UIKit.INK)
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			g.add_child(v)
		page = UIKit.vb([UIKit.lbl("Controls", UIKit.HEAD, UIKit.INK, true), _scroll(g)], 14)
	else:
		var gq: int = Game.sky.quality if Game.sky else 2
		var cur_mode := Display.current_mode()
		var disp := UIKit.hb([], 4)
		disp.name = "DisplayModes"
		for m in Display.MODES:
			var b := UIKit.btn(Display.MODE_NAMES[m], func():
				Display.set_mode(m)
				h.render_panel.call_deferred(), "tab_on" if cur_mode == m else "tab")
			b.set_meta("mode", m)
			disp.add_child(b)
		var sizes := UIKit.hb([], 4)
		sizes.name = "WindowSizes"
		var win := DisplayServer.window_get_size()
		for sz in Display.sizes():
			sizes.add_child(UIKit.btn("%d × %d" % [sz.x, sz.y], func():
				Display.set_size(sz)
				h.render_panel.call_deferred(), "tab_on" if win == sz else "tab"))
		var size_row := _row("Window size", sizes)
		size_row.visible = cur_mode == "windowed"
		var rows := UIKit.vb([
			_row("Language", _seg([["ar", "العربية"], ["en", "English"]], I18n.lang, func(v): I18n.set_lang(v))),
			_row("Display", disp), size_row,
			_row("Graphics quality", _seg([[2, "High"], [1, "Medium"], [0, "Low"]], gq, func(v):
				Game.sky.set_quality(v)
				h.render_panel())),
			_row("Volume", _slider(Sfx.master, 0, 1, func(v):
				Sfx.set_master(v)
				Sfx.save_master())),
			_row("Mouse sensitivity", _slider(Game.cam.sensitivity if Game.cam else 1.0, 0.3, 2.5, func(v):
				Game.cam.sensitivity = v
				var cfg := ConfigFile.new()
				cfg.load(I18n.SETTINGS)
				cfg.set_value("input", "sensitivity", v)
				cfg.save(I18n.SETTINGS))),
		], 16)
		page = UIKit.vb([UIKit.lbl("Settings", UIKit.HEAD, UIKit.INK, true), rows], 18)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var divider := ColorRect.new()
	divider.color = UIKit.LINE
	divider.custom_minimum_size = Vector2(1, 0)
	var body := UIKit.hb([nav, divider, page], 28)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return UIKit.vb([_head(h, "Paused", "استراحة"), body], 20)

## Knocked out: the cause, what happened, then the consequences as plain facts (no paragraph to dig through)
static func ko(h) -> Control:
	var d: Dictionary = h.data if h.data is Dictionary else {"story": str(h.data), "cause": "", "paid": 0, "job": false, "hp": 60}
	var stripe := ColorRect.new()
	stripe.color = UIKit.RED
	stripe.custom_minimum_size = Vector2(4, 0)
	var cause := UIKit.lbl(d.cause, UIKit.SMALL, UIKit.RED, true)
	var story := UIKit.para(d.story, UIKit.BODY, UIKit.INK)
	story.custom_minimum_size = Vector2(440, 0)
	var top := UIKit.vb([cause, story], 6)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var facts := UIKit.vb([], 8)
	var cost := UIKit.raw("−" + U.money(int(d.paid)), UIKit.BODY, UIKit.RED, true)
	cost.text_direction = Control.TEXT_DIRECTION_LTR
	facts.add_child(_fact("Medical cost", cost))
	if d.job:
		facts.add_child(_fact("Work order", UIKit.lbl("Returned to the queue · reputation −5", UIKit.BODY, UIKit.AMBER)))
	facts.add_child(_fact("You woke up at", UIKit.lbl("Maintenance depot", UIKit.BODY, UIKit.INK)))
	var hp := UIKit.hb([UIKit.bar(float(d.hp), UIKit.AMBER, 120, 6), UIKit.raw("%d/100" % int(d.hp), UIKit.BODY, UIKit.INK)], 10)
	hp.get_child(0).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp.get_child(1).text_direction = Control.TEXT_DIRECTION_LTR
	facts.add_child(_fact("Health", hp))
	var back := UIKit.btn("Back to work", func(): h.close())
	back.custom_minimum_size = Vector2(200, 0)
	var body := UIKit.vb([top, _divider(), facts, UIKit.hb([back])], 16)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return UIKit.vb([_head(h, "Knocked out", "فقدت الوعي"), UIKit.hb([stripe, body], 18)], 16)

## label at the reading start, value after it (KO sheet)
static func _fact(label: String, value: Control) -> Control:
	var l := UIKit.lbl(label, UIKit.BODY, UIKit.MUTED)
	l.custom_minimum_size = Vector2(150, 0)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return UIKit.hb([l, value], 14)

# ------------------------------------------------------------------ title
static func title(h) -> Control:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; void fragment(){ float k = UV.x; COLOR = vec4(0.02, 0.035, 0.03, mix(0.9, 0.0, smoothstep(0.2, 0.62, %s))); }" % ("1.0 - k" if UIKit.rtl() else "k")
	sm.shader = sh
	bg.material = sm
	layer.add_child(bg)
	var logo := UIKit.raw("حفريات", 104, Color.WHITE, true)
	logo.add_theme_font_override("font", load("res://assets/fonts/ReemKufi.ttf"))
	var sub := UIKit.raw("H A F R I Y A T", UIKit.SMALL, UIKit.SAND, true)
	var tag := UIKit.para("Municipal engineering in Al Rimal. Fix the city. Don't dig after Maghrib.", 17, Color(1, 1, 1, 0.78))
	tag.custom_minimum_size = Vector2(440, 0)
	var btns := UIKit.vb([], 8)
	var has_save: bool = Game.main.saved_career
	if has_save:
		var c := UIKit.btn("Continue career · Level {n} · {m}", func(): Game.main.start_game(false), "", false, {"n": int(Game.S.level), "m": U.money(int(Game.S.money))})
		c.custom_minimum_size = Vector2(380, 52)
		btns.add_child(c)
		var n := UIKit.btn("Start a new career", func(): Game.main.start_game(true), "sand")
		n.custom_minimum_size = Vector2(380, 46)
		btns.add_child(n)
	else:
		var n := UIKit.btn("Start your first shift", func(): Game.main.start_game(true))
		n.custom_minimum_size = Vector2(380, 52)
		btns.add_child(n)
	var quit := UIKit.btn("Quit", func(): Game.main.quit_game(), "ghost")
	quit.custom_minimum_size = Vector2(380, 44)
	btns.add_child(quit)
	var lang := _seg([["ar", "العربية"], ["en", "English"]], I18n.lang, func(v): I18n.set_lang(v))
	var hint := UIKit.para("Best with headphones. Progress saves automatically.", UIKit.SMALL, Color(1, 1, 1, 0.45))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	var col := UIKit.vb([logo, sub, tag, gap, btns, Control.new(), lang, hint], 12)
	col.custom_minimum_size = Vector2(440, 0)
	btns.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lang.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	layer.add_child(col)
	UIKit.place(col, "start", "center", 96, 0)
	return layer

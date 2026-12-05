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
	var t := UIKit.raw(ar if I18n.lang == "ar" else en, 24, UIKit.INK, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var x := UIKit.btn("✕", func(): h.close(), "ghost")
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

static func _pill(text: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.sb(col, 20, 0, Color.TRANSPARENT, 8))
	p.add_child(UIKit.raw(text, 12, Color.WHITE, true))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return p

# ------------------------------------------------------------------ dispatch
static func dispatch(h) -> Control:
	var M = Game.missions
	var m = M.active
	var tabs := _tabs(h.tab, [["reports", I18n.t("Reports ({n})", {"n": M.pending.size()})], ["order", I18n.t("Work order") + (" ✓" if m and m.complete else "")], ["career", "Career"]],
		func(k):
			h.tab = k
			h.render_panel())
	var body: Control
	if h.tab == "reports":
		var list := UIKit.vb([], 6)
		if M.pending.is_empty():
			list.add_child(UIKit.para("No reports right now. New citizen reports arrive every minute or so.", 15, UIKit.MUTED))
		for r in M.pending:
			var rr: Dictionary = r
			var b := UIKit.btn("", func():
				h.sel = rr
				h.render_panel(), "sand" if h.sel != rr else "")
			b.text = "●  %s   ·   %s\n%s · %s" % [I18n.t(rr.title), U.clock(rr.time), rr.no, I18n.place(rr.site.street)]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_color_override("icon_normal_color", Color(Missions.PRI[rr.pri][2]))
			var dot := UIKit.swatch(Color(Missions.PRI[rr.pri][2]), 12)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			list.add_child(UIKit.hb([dot, b]))
		var right: Control = report_card(h, h.sel) if h.sel != null and M.pending.has(h.sel) else UIKit.para("Select a report to read it.", 15, UIKit.MUTED)
		body = _cols(_scroll(list), _scroll(right))
	elif h.tab == "order":
		if m == null:
			body = UIKit.para("No active work order. Accept a report from the Reports tab.", 15, UIKit.MUTED)
		else:
			var steps := "[ol]"
			steps += "[color=%s]%s[/color]\n" % ["#1f8f5a" if m.arrived else "#14201b", I18n.t("Reach the report location")]
			for i in m.steps.size():
				var s: Dictionary = m.steps[i]
				var col := "#1f8f5a" if i < m.i or m.complete else ("#0f4a8a" if i == m.i else "#6b736e")
				steps += "[color=%s]%s%s[/color]\n" % [col, "[b]" if i == m.i and not m.complete else "", I18n.t(s.text, s.get("tp", {})) + ("[/b]" if i == m.i and not m.complete else "")]
			steps += "[/ol]"
			var hint := ""
			if not m.complete and m.i < m.steps.size():
				hint = I18n.t("Current step hint:") + " " + I18n.t(m.steps[m.i].get("hint", ""))
			var abandon := UIKit.btn("Click again to abandon (−5 rep)" if h.confirm_ab else "Abandon", func():
				if h.confirm_ab:
					h.confirm_ab = false
					M.abandon()
				else:
					h.confirm_ab = true
				h.render_panel(), "danger")
			body = UIKit.card([
				UIKit.hb([UIKit.lbl(m.r.title, 20, UIKit.INK, true), _pill(I18n.t(Missions.PRI[m.r.pri][0]), Color(Missions.PRI[m.r.pri][2]))]),
				UIKit.raw("%s · %s" % [m.r.no, I18n.place(m.site.site_name)], 13, UIKit.MUTED),
				UIKit.rich("[b]%s:[/b] %s" % [I18n.t("Main objective"), I18n.t(m.T.goal)]),
				UIKit.rich(steps, 14),
				UIKit.rich(("[b]%s[/b] %s" % [I18n.t("All repair steps complete."), I18n.t("Submit to close the work order and receive payment.")]) if m.complete else "[color=#5b6560]%s[/color]" % hint, 14),
				UIKit.hb([UIKit.btn("Submit work order", func(): submit(h), "", not m.complete), UIKit.btn("Show on map", func(): h.open("map"), "sand"), abandon]),
			])
			body = _scroll(body)
	else:
		var S := Game.S
		var b := Game.xp_for(int(S.level) + 1)
		var hist := UIKit.vb([], 4)
		if S.history.is_empty():
			hist.add_child(UIKit.lbl("No closed work orders yet.", 14, UIKit.MUTED))
		var hs: Array = S.history.slice(-10)
		hs.reverse()
		for x in hs:
			hist.add_child(UIKit.raw("%s   %s   [%s]   %s" % [x.no, I18n.t(M.TYPES[x.type].title), x.grade, U.money(int(x.pay))], 14))
		var left := UIKit.card([_kv([
			[I18n.t("Rank"), I18n.t("Municipal Engineer, level {n}", {"n": int(S.level)})],
			[I18n.t("Experience"), I18n.t("{xp} XP · {need} to level {n}", {"xp": int(S.xp), "need": b - int(S.xp), "n": int(S.level) + 1})],
			[I18n.t("Balance"), U.money(int(S.money))], [I18n.t("Reputation"), int(S.rep)], [I18n.t("Work orders closed"), int(S.done)]]),
			UIKit.para("Unlocks: L1 road collapse & strange noises · L2 water pipes & electrical · L3 unstable excavations · L4 the night-watchman case.", 13, UIKit.MUTED)])
		body = _cols(left, UIKit.card([UIKit.lbl("History", 17, UIKit.INK, true), hist]))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return UIKit.vb([_head(h, "Balady Field · Dispatch", "بلدي ميداني · البلاغات"), tabs, body], 12)

static func submit(h) -> void:
	var r = Game.missions.submit()
	if r != null:
		Sfx.play("level" if r.lvl_up else "ok")
		h.open("result", r)

static func report_card(h, r: Dictionary) -> Control:
	var M = Game.missions
	var S := Game.S
	var T: Dictionary = M.TYPES[r.type]
	var tools := UIKit.vb([], 2)
	for t in r.tools:
		var own: bool = S.owned.has(t)
		tools.add_child(UIKit.hb([UIKit.icon_rect(t, 22), UIKit.raw(Items.tool_name(t) + ("" if own else " — " + I18n.t("not owned")), 14, UIKit.INK if own else UIKit.RED)]))
	var mats := UIKit.vb([], 2)
	for k in r.mats:
		var have: int = int(S.stock[k]) + int(S.carry[k])
		var n: int = r.mats[k]
		mats.add_child(UIKit.hb([UIKit.swatch(Items.MATS[k].color), UIKit.raw("%d× %s (%s)" % [n, Items.mat_name(k), I18n.t("have {n}", {"n": have})], 14, UIKit.INK if have >= n else UIKit.RED)]))
	var info := ""
	for i in r.info:
		info += "• %s\n" % I18n.t(i)
	var rows := [[I18n.t("Report no."), r.no], [I18n.t("Location"), I18n.place(r.site.site_name)], [I18n.t("Reported"), U.clock(r.time)],
		[I18n.t("Payment"), I18n.t("up to {v}", {"v": U.money(roundi(r.pay * 1.3))})], [I18n.t("Experience"), I18n.t("{n} XP base", {"n": r.xp})], [I18n.t("Objective"), I18n.t(T.goal)]]
	if T.get("monster", false):
		rows.append([I18n.t("Note"), I18n.t("Previous crew report missing"), UIKit.RED])
	var accept := UIKit.btn("Finish current order first" if M.active else "Accept work order", func():
		M.accept(r)
		h.sel = null
		h.tab = "order"
		h.close(), "", M.active != null)
	return UIKit.card([
		UIKit.lbl(r.title, 20, UIKit.INK, true),
		_pill(I18n.t("{p} priority", {"p": I18n.t(Missions.PRI[r.pri][0])}), Color(Missions.PRI[r.pri][2])),
		UIKit.para("«%s»" % I18n.t(r.desc), 15, UIKit.INK),
		_kv(rows),
		UIKit.lbl("Available information", 13, UIKit.INK, true), UIKit.para(info.strip_edges(), 14),
		UIKit.lbl("Tools", 13, UIKit.INK, true), tools,
		UIKit.lbl("Materials", 13, UIKit.INK, true), mats,
		UIKit.hb([accept, UIKit.btn("Show on map", func(): h.open("map"), "sand")]),
	])

# ------------------------------------------------------------------ map
static func map_panel(h) -> Control:
	var mv := MapView.new()
	mv.mode = "big"
	mv.custom_minimum_size = Vector2(620, 620)
	mv.clicked.connect(func(w: Vector2):
		for r in Game.missions.pending:
			if Vector2(r.site.x, r.site.z).distance_to(w) < 14:
				h.sel = r
				h.render_panel()
				return
		h.sel = null
		h.waypoint = {"x": w.x, "z": w.y, "name": Game.world.describe(w.x, w.y), "kind": "wp"}
		h.toast(I18n.t("Waypoint set: {n}", {"n": I18n.place(h.waypoint.name)}), "info")
		h.render_panel())
	var legend := UIKit.rich("[color=#2fbf7a]●[/color] %s   [color=#e2672b]●[/color] %s   [color=#0f7a4a]■[/color] %s   [color=#ff7a1a]▲[/color] %s   [color=#1e7bff]●[/color] %s" % [
		I18n.t("Active job"), I18n.t("Reports (by priority)"), I18n.t("Depot (restock, upgrades)"), I18n.t("You"), I18n.t("Waypoint")], 13)
	var right: Control
	if h.sel != null and Game.missions.pending.has(h.sel):
		right = _scroll(report_card(h, h.sel))
	else:
		right = UIKit.card([UIKit.rich(I18n.t("<b>Click a report marker</b> to read it, or <b>click any road</b> to set a GPS waypoint.").replace("<b>", "[b]").replace("</b>", "[/b]")),
			UIKit.hb([UIKit.btn("Route to depot", func():
				h.waypoint = {"x": Game.world.depot.x, "z": Game.world.depot.z, "name": "Maintenance depot", "kind": "wp"}
				h.toast("Route set to the depot.", "info")
				h.render_panel(), "sand"),
				UIKit.btn("Clear waypoint", func():
					h.waypoint = null
					h.render_panel(), "ghost")])])
	return UIKit.vb([_head(h, "City map · Al Rimal", "خريطة الرمال"), _cols(UIKit.vb([mv, legend]), right, 1.6, 1.0)], 10)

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
	var belt := UIKit.vb([], 4)
	for t in S.belt:
		var id: String = t
		var b := UIKit.btn("", func():
			S.belt.erase(id)
			if Game.player.tool == id:
				Game.player.set_tool("")
			re.call())
		b.text = "%s   —   %s" % [Items.tool_name(id), I18n.t("On belt — click to stow")]
		b.icon = Items.icon(id)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 26)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		belt.add_child(b)
	var in_truck := UIKit.vb([], 4)
	for id in Items.TOOLS:
		if S.owned.has(id) and not S.belt.has(id):
			var tid: String = id
			var b := UIKit.btn("", func():
				if S.belt.size() < cap and not S.belt.has(tid):
					S.belt.append(tid)
				re.call(), "sand", S.belt.size() >= cap)
			b.text = Items.tool_name(tid)
			b.icon = Items.icon(tid)
			b.add_theme_constant_override("icon_max_width", 26)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.tooltip_text = I18n.t(Items.TOOLS[tid].desc)
			in_truck.add_child(b)
	if in_truck.get_child_count() == 0:
		in_truck.add_child(UIKit.lbl("Every owned tool is on your belt.", 14, UIKit.MUTED))
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 6)
	for hdr in ["Material", "Truck", "Carried", "", ""]:
		g.add_child(UIKit.lbl(hdr, 13, UIKit.MUTED, true))
	for k in Items.MATS:
		var mk: String = k
		g.add_child(UIKit.hb([UIKit.swatch(Items.MATS[k].color), UIKit.raw(Items.mat_name(k), 14)]))
		g.add_child(UIKit.raw(str(int(S.stock[k])), 15, UIKit.INK, true))
		g.add_child(UIKit.raw(str(int(S.carry[k])), 15, UIKit.INK, true))
		g.add_child(UIKit.btn("Take 1", func():
			if int(S.stock[mk]) > 0 and Items.count(S.carry) < Items.pack_cap():
				S.stock[mk] = int(S.stock[mk]) - 1
				S.carry[mk] = int(S.carry[mk]) + 1
				Game.truck.refresh_cargo()
				Sfx.play("shovel", null, 0.3)
			re.call(), "", not (int(S.stock[k]) > 0 and Items.count(S.carry) < Items.pack_cap())))
		g.add_child(UIKit.btn("Return", func():
			if int(S.carry[mk]) > 0:
				S.carry[mk] = int(S.carry[mk]) - 1
				S.stock[mk] = int(S.stock[mk]) + 1
				Game.truck.refresh_cargo()
			re.call(), "ghost", int(S.carry[k]) <= 0))
	var top := UIKit.hb([UIKit.btn("Load kit for current job", func():
		load_kit(h), "", Game.missions.active == null),
		UIKit.btn("Return all materials", func():
			for k in S.carry:
				S.stock[k] = int(S.stock[k]) + int(S.carry[k])
				S.carry[k] = 0
			Game.truck.refresh_cargo()
			re.call(), "ghost")])
	var left := UIKit.vb([UIKit.lbl("Tools", 18, UIKit.INK, true),
		UIKit.rich(I18n.t("Tool belt <b>{a}/{b}</b>. Keys 1–{b} switch tools.", {"a": S.belt.size(), "b": cap}).replace("<b>", "[b]").replace("</b>", "[/b]"), 14),
		belt, UIKit.lbl("In the truck", 14, UIKit.MUTED, true), in_truck])
	var right := UIKit.vb([UIKit.lbl("Materials", 18, UIKit.INK, true),
		UIKit.rich(I18n.t("Carrying <b>{a}/{b}</b> · truck holds <b>{c}/{d}</b>", {"a": Items.count(S.carry), "b": Items.pack_cap(), "c": Items.count(S.stock), "d": Items.truck_cap()}).replace("<b>", "[b]").replace("</b>", "[/b]"), 14), g])
	var cols := _cols(_scroll(left), _scroll(right))
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return UIKit.vb([_head(h, "Unit 07 · Truck storage", "مخزن المركبة · الوحدة 07"), top, cols], 12)

# ------------------------------------------------------------------ depot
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
			var g := GridContainer.new()
			g.columns = 5
			g.add_theme_constant_override("h_separation", 12)
			g.add_theme_constant_override("v_separation", 6)
			for hdr in ["Material", "Price", "In truck", "", ""]:
				g.add_child(UIKit.lbl(hdr, 13, UIKit.MUTED, true))
			for k in Items.MATS:
				var mk: String = k
				var price: int = Items.MATS[k].price
				var nm := UIKit.vb([UIKit.hb([UIKit.swatch(Items.MATS[k].color), UIKit.raw(Items.mat_name(k), 15, UIKit.INK, true)]), UIKit.para(Items.MATS[k].desc, 12, UIKit.MUTED)], 0)
				nm.custom_minimum_size = Vector2(380, 0)
				g.add_child(nm)
				g.add_child(UIKit.raw(U.money(price), 14))
				g.add_child(UIKit.raw(str(int(S.stock[k])), 15, UIKit.INK, true))
				for n in [1, 5]:
					var nn: int = n
					g.add_child(UIKit.btn("+%d" % n, func():
						if int(S.money) >= price * nn and Items.count(S.stock) + nn <= Items.truck_cap():
							S.money = int(S.money) - price * nn
							S.stock[mk] = int(S.stock[mk]) + nn
							Game.truck.refresh_cargo()
							Sfx.play("cone")
							Game.save()
						re.call(), "", not (int(S.money) >= price * n and used + n <= cap)))
			body = UIKit.vb([UIKit.rich(I18n.t("Truck storage <b>{a}/{b}</b> · Balance <b>{m}</b>", {"a": used, "b": cap, "m": U.money(int(S.money))}).replace("<b>", "[b]").replace("</b>", "[/b]")), _scroll(g)])
		"tools":
			var g := GridContainer.new()
			g.columns = 3
			g.add_theme_constant_override("h_separation", 10)
			g.add_theme_constant_override("v_separation", 10)
			for k in Items.TOOLS:
				var tid: String = k
				var t: Dictionary = Items.TOOLS[k]
				var own: bool = S.owned.has(k)
				var lock: bool = t.level > int(S.level)
				var status := I18n.t("Owned") if own else (I18n.t("Unlocks at level {n}", {"n": t.level}) if lock else U.money(t.price))
				var b := UIKit.btn("", func():
					if not S.owned.has(tid) and int(S.money) >= t.price and t.level <= int(S.level):
						S.money = int(S.money) - t.price
						S.owned[tid] = 1
						if S.belt.size() < Items.belt_cap():
							S.belt.append(tid)
						Sfx.play("ok")
						h.toast(I18n.t("{t} purchased and stored in the truck.", {"t": Items.tool_name(tid)}), "ok")
						Game.truck.refresh_cargo()
						Game.save()
					re.call(), "sand" if own else "", own or lock or int(S.money) < t.price)
				b.text = "%s\n%s" % [Items.tool_name(k), status]
				b.icon = Items.icon(k)
				b.add_theme_constant_override("icon_max_width", 36)
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.tooltip_text = I18n.t(t.desc)
				b.custom_minimum_size = Vector2(330, 64)
				g.add_child(b)
			body = _scroll(g)
		"upg":
			var g := GridContainer.new()
			g.columns = 4
			g.add_theme_constant_override("h_separation", 14)
			g.add_theme_constant_override("v_separation", 8)
			for hdr in ["Upgrade", "Level", "Cost", ""]:
				g.add_child(UIKit.lbl(hdr, 13, UIKit.MUTED, true))
			for k in Items.UPGRADES:
				var uk: String = k
				var u: Dictionary = Items.UPGRADES[k]
				var lv := int(S.upg[k])
				var mx: bool = lv >= u.max
				var c: int = 0 if mx else u.cost[lv]
				var nm := UIKit.vb([UIKit.lbl(u.name, 15, UIKit.INK, true), UIKit.para(u.desc, 12, UIKit.MUTED)], 0)
				nm.custom_minimum_size = Vector2(520, 0)
				g.add_child(nm)
				g.add_child(UIKit.raw("%d/%d" % [lv, u.max], 15))
				g.add_child(UIKit.raw("—" if mx else U.money(c), 14))
				g.add_child(UIKit.btn("Maxed" if mx else "Buy", func():
					var l2 := int(S.upg[uk])
					if l2 < u.max and int(S.money) >= u.cost[l2]:
						S.money = int(S.money) - u.cost[l2]
						S.upg[uk] = l2 + 1
						Sfx.play("ok")
						h.toast(I18n.t("{u} installed.", {"u": I18n.t(u.name)}), "ok")
						Game.save()
					re.call(), "", mx or int(S.money) < c))
			body = _scroll(g)
		_:
			body = UIKit.card([UIKit.para("Tea, dates and a working air conditioner. Rest to restore full health and stamina. The crew also re-parks your truck in the bay.", 15),
				UIKit.hb([UIKit.btn("Rest (free)", func():
					Game.player.hp = 100
					Game.player.st = 100
					Game.main.park_at_depot()
					h.toast("Rested. Health restored.", "ok")
					Game.save()
					re.call())]),
				UIKit.para("Your progress is saved automatically after every work order and purchase.", 13, UIKit.MUTED)])
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return UIKit.vb([_head(h, "Maintenance depot", "مستودع الصيانة"), tabs, body], 12)

# ------------------------------------------------------------------ results
static func result(h) -> Control:
	var r: Dictionary = h.data
	var grade := UIKit.raw(r.grade, 96, UIKit.GREEN, true)
	grade.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var left_items := [grade, UIKit.lbl(r.r.title, 18, UIKit.INK, true), UIKit.raw(I18n.place(r.r.site.site_name), 13, UIKit.MUTED),
		UIKit.raw("+" + U.money(r.pay), 30, UIKit.GREEN, true), UIKit.lbl("+{xp} XP · +{rep} reputation", 15, UIKit.INK, false, {"xp": r.xp, "rep": r.rep})]
	if r.lvl_up:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.sb(UIKit.GREEN, 10, 0, Color.TRANSPARENT, 10))
		p.add_child(UIKit.para("Promoted to level {n}! New report types and tools unlocked.", 15, Color.WHITE, {"n": int(Game.S.level)}))
		left_items.append(p)
	for c in left_items:
		if c is Label:
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bars := UIKit.vb([], 6)
	for c in [["Quality", r.quality], ["Time", r.time], ["Materials", r.materials], ["Safety", r.safety], ["No damage", r.damage]]:
		var l := UIKit.lbl(c[0], 14, UIKit.INK, true)
		l.custom_minimum_size = Vector2(120, 0)
		bars.add_child(UIKit.hb([l, UIKit.bar(c[1], UIKit.GREEN_L if c[1] >= 70 else (UIKit.AMBER if c[1] >= 45 else UIKit.RED), 260, 12), UIKit.raw(str(roundi(c[1])), 14, UIKit.INK, true)]))
	var notes := ""
	for n in r.notes:
		notes += "• %s\n" % I18n.t(n)
	var right := UIKit.vb([bars, _kv([
		[I18n.t("Time on job"), I18n.t("{m}m {s}s (par {p}m)", {"m": int(r.secs / 60), "s": roundi(fmod(r.secs, 60)), "p": roundi(r.r.par / 60.0)})],
		[I18n.t("Materials used"), I18n.t("{a} units (ideal {b})", {"a": r.used, "b": r.ideal})],
		[I18n.t("Overall"), "%d/100" % roundi(r.overall)]]),
		UIKit.lbl("Inspector notes", 14, UIKit.INK, true) if notes != "" else UIKit.lbl("Inspector notes: clean job. No incidents.", 14),
		UIKit.para(notes.strip_edges(), 14), UIKit.hb([UIKit.btn("Back to work", func(): h.close())])], 10)
	var head_en := "Work order closed · %s" % r.r.no
	var head_ar := "تم إغلاق البلاغ · %s" % r.r.no
	return UIKit.vb([_head(h, head_en, head_ar), _cols(UIKit.card(left_items), right, 0.8, 1.2)], 12)

# ------------------------------------------------------------------ pause / settings
static func pause(h) -> Control:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 5)
	for c in CONTROLS:
		var k := UIKit.lbl(c[0], 14, UIKit.GREEN, true)
		k.custom_minimum_size = Vector2(90, 0)
		g.add_child(k)
		var v := UIKit.para(c[1], 14)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(v)
	var vol := HSlider.new()
	vol.min_value = 0
	vol.max_value = 1
	vol.step = 0.05
	vol.value = Sfx.master
	vol.custom_minimum_size = Vector2(300, 32)
	vol.value_changed.connect(func(v):
		Sfx.set_master(v)
		Sfx.save_master())
	var sens := HSlider.new()
	sens.min_value = 0.3
	sens.max_value = 2.5
	sens.step = 0.05
	sens.value = Game.cam.sensitivity if Game.cam else 1.0
	sens.custom_minimum_size = Vector2(300, 32)
	sens.value_changed.connect(func(v):
		Game.cam.sensitivity = v
		var cfg := ConfigFile.new()
		cfg.load(I18n.SETTINGS)
		cfg.set_value("input", "sensitivity", v)
		cfg.save(I18n.SETTINGS))
	var gq: int = Game.sky.quality if Game.sky else 2
	var gfx := UIKit.hb([])
	for q in [[2, "High"], [1, "Medium"], [0, "Low"]]:
		gfx.add_child(UIKit.btn(q[1], func():
			Game.sky.set_quality(q[0])
			h.render_panel(), "tab_on" if gq == q[0] else "tab"))
	var lang := UIKit.hb([UIKit.btn("العربية", func(): I18n.set_lang("ar"), "tab_on" if I18n.lang == "ar" else "tab"), UIKit.btn("English", func(): I18n.set_lang("en"), "tab_on" if I18n.lang == "en" else "tab")])
	# display mode: applied at once and saved; window sizes only matter (and only show) in windowed mode
	var cur_mode := Display.current_mode()
	var disp := UIKit.hb([])
	disp.name = "DisplayModes"
	for m in Display.MODES:
		var b := UIKit.btn(Display.MODE_NAMES[m], func():
			Display.set_mode(m)
			h.render_panel.call_deferred(), "tab_on" if cur_mode == m else "tab")
		b.set_meta("mode", m)
		disp.add_child(b)
	var sizes := UIKit.hb([])
	sizes.name = "WindowSizes"
	sizes.visible = cur_mode == "windowed"
	var win := DisplayServer.window_get_size()
	for sz in Display.sizes():
		var b := UIKit.btn("%d × %d" % [sz.x, sz.y], func():
			Display.set_size(sz)
			h.render_panel.call_deferred(), "tab_on" if win == sz else "tab")
		sizes.add_child(b)
	var reset := UIKit.btn("Click again: erase career" if h.confirm_reset else "Start a new career", func():
		if h.confirm_reset:
			Game.main.new_career()
		else:
			h.confirm_reset = true
			h.render_panel(), "danger")
	var settings := UIKit.card([UIKit.lbl("Settings", 18, UIKit.INK, true), UIKit.lbl("Language", 14, UIKit.INK, true), lang,
		UIKit.lbl("Volume", 14, UIKit.INK, true), vol, UIKit.lbl("Mouse sensitivity", 14, UIKit.INK, true), sens,
		UIKit.lbl("Graphics quality", 14, UIKit.INK, true), gfx,
		UIKit.lbl("Display", 14, UIKit.INK, true), disp, sizes,
		UIKit.para("Tip: missing a tool? Walk to the back of the truck and press E. Missing a material? The depot (green D on the map) sells everything.", 13, UIKit.MUTED),
		UIKit.hb([UIKit.btn("Resume", func(): h.close()), reset, UIKit.btn("Quit", func(): Game.main.quit_game(), "ghost")])])
	return UIKit.vb([_head(h, "Paused", "استراحة"), _cols(UIKit.card([UIKit.lbl("Controls", 18, UIKit.INK, true), g]), settings)], 12)

static func ko(h) -> Control:
	return UIKit.vb([_head(h, "You were knocked out", "إصابة"), UIKit.card([UIKit.para(str(h.data), 16), UIKit.hb([UIKit.btn("Continue", func(): h.close())])])], 12)

# ------------------------------------------------------------------ title
static func title(h) -> Control:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; void fragment(){ float k = UV.x; COLOR = vec4(0.03, 0.06, 0.05, mix(0.88, 0.0, smoothstep(0.25, 0.75, %s))); }" % ("1.0 - k" if UIKit.rtl() else "k")
	sm.shader = sh
	bg.material = sm
	layer.add_child(bg)
	var logo := UIKit.raw("حفريات", 96, Color.WHITE, true)
	logo.add_theme_font_override("font", load("res://assets/fonts/ReemKufi.ttf"))
	var sub := UIKit.raw("HAFRIYAT", 34, UIKit.SAND, true)
	var tag := UIKit.para("Municipal engineering in Al Rimal. Fix the city. Don't dig after Maghrib.", 18, Color(1, 1, 1, 0.85))
	tag.custom_minimum_size = Vector2(520, 0)
	var btns := UIKit.vb([], 10)
	var has_save: bool = Game.main.saved_career
	if has_save:
		var c := UIKit.btn("Continue career · Level {n} · {m}", func(): Game.main.start_game(false), "", false, {"n": int(Game.S.level), "m": U.money(int(Game.S.money))})
		c.custom_minimum_size = Vector2(420, 52)
		btns.add_child(c)
		var n := UIKit.btn("Start a new career", func(): Game.main.start_game(true), "sand")
		n.custom_minimum_size = Vector2(420, 46)
		btns.add_child(n)
	else:
		var n := UIKit.btn("Start your first shift", func(): Game.main.start_game(true))
		n.custom_minimum_size = Vector2(420, 52)
		btns.add_child(n)
	var gq: int = Game.sky.quality if Game.sky else 2
	var gfx := UIKit.hb([])
	for q in [[2, "High"], [1, "Medium"], [0, "Low"]]:
		gfx.add_child(UIKit.btn(q[1], func():
			Game.sky.set_quality(q[0])
			h.render_panel(), "tab_on" if gq == q[0] else "tab"))
	var lang := UIKit.hb([UIKit.btn("العربية", func(): I18n.set_lang("ar"), "sand" if I18n.lang == "ar" else "ghost"), UIKit.btn("English", func(): I18n.set_lang("en"), "sand" if I18n.lang == "en" else "ghost")])
	for b in lang.get_children():
		if b.text != ("العربية" if I18n.lang == "ar" else "English"):
			b.add_theme_color_override("font_color", Color.WHITE)
			b.add_theme_color_override("font_hover_color", Color.WHITE)
	var quit := UIKit.btn("Quit", func(): Game.main.quit_game(), "ghost")
	quit.add_theme_color_override("font_color", Color.WHITE)
	var hint := UIKit.para("Best with headphones. Progress saves automatically.", 13, Color(1, 1, 1, 0.6))
	var col := UIKit.vb([logo, sub, tag, Control.new(), btns, lang, quit, hint], 12)
	col.custom_minimum_size = Vector2(540, 0)
	layer.add_child(col)
	UIKit.place(col, "start", "center", 90, 0)
	return layer

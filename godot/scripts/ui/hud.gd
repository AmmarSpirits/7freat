class_name HUD
extends CanvasLayer
## In-game interface: stats strip, mission objective tracker, minimap + GPS, tool belt, vitals,
## interaction prompt + progress, timing meter, toasts, radio chatter, speedometer, hurt/fade overlays,
## and the host for full-screen panels (dispatch tablet, map, truck storage, depot, results, pause).
## The whole tree is rebuilt on language change so Arabic gets a mirrored right-to-left layout.

var root: Control
var hud_layer: Control
var hurt_rect: ColorRect
var fade_rect: ColorRect
var stats_l: RichTextLabel
var xp_bar: ProgressBar
var tracker: RichTextLabel
var mini: MapView
var nav_l: RichTextLabel
var toasts: VBoxContainer
var prompt_box: PanelContainer
var prompt_t: Label
var prompt_s: Label
var prompt_bar: ProgressBar
var meter_box: Control
var belt_box: PanelContainer
var vit_hp: ProgressBar
var vit_st: ProgressBar
var carry_l: RichTextLabel
var radio_box: PanelContainer
var radio_from: Label
var radio_text: Label
var speedo: PanelContainer
var speedo_n: Label
var speedo_f: RichTextLabel
var keys_l: RichTextLabel
var cross: Control
var sheet_host: Control
var sheet: PanelContainer
var title_layer: Control

var panel := ""
var data = null
var tab := "reports"
var dtab := "mats"
var sel = null
var confirm_ab := false
var confirm_reset := false
var waypoint = null

var _p = null
var _ctx = null
var _belt_key := ""
var _track_t := 0.0
var hurt_v := 0.0
var fade_v := 0.0
var _fade_target := 0.0
var radio_q: Array = []
var radio_cur = null
var radio_t := 0.0
var radio_chars := 0.0
var _route_cache := []
var _route_t := 0.0
var _route_len := 0.0

func _ready() -> void:
	layer = 5
	I18n.language_changed.connect(rebuild)
	Game.state_changed.connect(_on_state)
	rebuild()

func _on_state() -> void:
	_belt_key = ""
	_render_tracker()
	if panel != "" and panel not in ["result", "ko"]:
		render_panel()

func rebuild() -> void:
	if root:
		root.queue_free()
	_belt_key = ""
	root = Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.theme()
	root.layout_direction = Control.LAYOUT_DIRECTION_RTL if UIKit.rtl() else Control.LAYOUT_DIRECTION_LTR
	add_child(root)
	_build()
	if panel != "":
		render_panel()
	if Game.main and not Game.started:
		show_title()

func _ignore(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in c.get_children():
		if ch is Control:
			_ignore(ch)

func _build() -> void:
	hud_layer = Control.new()
	hud_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_layer)
	# hurt vignette
	hurt_rect = ColorRect.new()
	hurt_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform float a = 0.0; void fragment(){ vec2 d = UV - 0.5; float v = smoothstep(0.3, 0.8, length(d) * 1.3); COLOR = vec4(0.6, 0.02, 0.0, v * min(a, 0.8)); }"
	sm.shader = sh
	hurt_rect.material = sm
	hud_layer.add_child(hurt_rect)
	# stats strip
	stats_l = UIKit.rich("", 16, Color.WHITE)
	stats_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	xp_bar = UIKit.bar(0, UIKit.AMBER, 120, 6)
	var stats := UIKit.glass(UIKit.vb([stats_l, xp_bar], 4), 12, 12)
	stats.custom_minimum_size = Vector2(380, 0)
	hud_layer.add_child(stats)
	UIKit.place(stats, "start", "top", 16, 14)
	# tracker
	tracker = UIKit.rich("", 15, Color.WHITE)
	tracker.custom_minimum_size = Vector2(360, 0)
	var tr_box := UIKit.glass(tracker, 12, 14)
	tr_box.custom_minimum_size = Vector2(380, 0)
	hud_layer.add_child(tr_box)
	UIKit.place(tr_box, "start", "top", 16, 92)
	# minimap
	mini = MapView.new()
	mini.mode = "mini"
	mini.custom_minimum_size = Vector2(236, 236)
	nav_l = UIKit.rich("", 15, Color.WHITE)
	nav_l.custom_minimum_size = Vector2(236, 0)
	var mm := UIKit.glass(UIKit.vb([mini, nav_l], 6), 14, 8)
	hud_layer.add_child(mm)
	UIKit.place(mm, "end", "top", 16, 14)
	# toasts
	toasts = UIKit.vb([], 6)
	toasts.custom_minimum_size = Vector2(560, 0)
	hud_layer.add_child(toasts)
	UIKit.place(toasts, "center", "top", 0, 16)
	toasts.offset_left = -280
	toasts.offset_right = 280
	# prompt
	prompt_t = UIKit.lbl("", 19, Color.WHITE, true)
	prompt_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_s = UIKit.lbl("", 15, UIKit.SAND, false, {}, true)
	prompt_s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_bar = UIKit.bar(0, UIKit.GREEN_L, 320, 8)
	prompt_box = UIKit.glass(UIKit.vb([prompt_t, prompt_s, prompt_bar], 4), 12, 12)
	prompt_box.custom_minimum_size = Vector2(440, 0)
	hud_layer.add_child(prompt_box)
	UIKit.place(prompt_box, "center", "bottom", 0, 190)
	prompt_box.offset_left = -220
	prompt_box.offset_right = 220
	prompt_box.visible = false
	# timing meter
	meter_box = Control.new()
	meter_box.custom_minimum_size = Vector2(420, 26)
	meter_box.draw.connect(_draw_meter)
	hud_layer.add_child(meter_box)
	UIKit.place(meter_box, "center", "bottom", 0, 300)
	meter_box.offset_left = -210
	meter_box.offset_right = 210
	meter_box.offset_top = -300
	meter_box.offset_bottom = -274
	meter_box.visible = false
	# belt
	belt_box = PanelContainer.new()
	belt_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	hud_layer.add_child(belt_box)
	UIKit.place(belt_box, "center", "bottom", 0, 40)
	# key hints
	keys_l = UIKit.rich("", 13, Color(1, 1, 1, 0.85))
	keys_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	keys_l.custom_minimum_size = Vector2(900, 0)
	keys_l.add_theme_constant_override("outline_size", 5)
	keys_l.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.04, 0.85))
	keys_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_layer.add_child(keys_l)
	UIKit.place(keys_l, "center", "bottom", 0, 10)
	keys_l.offset_left = -450
	keys_l.offset_right = 450
	# vitals
	vit_hp = UIKit.bar(100, Color("#e2504a"), 200, 12)
	vit_st = UIKit.bar(100, Color("#e8c25a"), 200, 8)
	carry_l = UIKit.rich("", 13, Color.WHITE)
	carry_l.custom_minimum_size = Vector2(320, 0)
	var hp_row := UIKit.hb([UIKit.lbl("Health", 12, UIKit.SAND), UIKit.spacer(), vit_hp])
	var st_row := UIKit.hb([UIKit.lbl("Stamina", 12, UIKit.SAND), UIKit.spacer(), vit_st])
	var vit := UIKit.glass(UIKit.vb([hp_row, st_row, carry_l], 4), 12, 10)
	vit.custom_minimum_size = Vector2(340, 0)
	hud_layer.add_child(vit)
	UIKit.place(vit, "start", "bottom", 16, 16)
	# radio
	radio_from = UIKit.lbl("", 12, UIKit.GREEN_L, true)
	radio_text = UIKit.lbl("", 15, Color.WHITE, false, {}, true)
	radio_text.custom_minimum_size = Vector2(380, 0)
	radio_box = UIKit.glass(UIKit.vb([radio_from, radio_text], 2), 12, 12, Color(0.04, 0.12, 0.08, 0.86))
	hud_layer.add_child(radio_box)
	UIKit.place(radio_box, "start", "bottom", 16, 150)
	radio_box.visible = false
	# speedo
	speedo_n = UIKit.raw("0", 46, Color.WHITE, true)
	speedo_n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speedo_f = UIKit.rich("", 12, Color.WHITE)
	speedo_f.custom_minimum_size = Vector2(230, 0)
	var kmh := UIKit.lbl("km/h", 12, UIKit.SAND)
	kmh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speedo = UIKit.glass(UIKit.vb([speedo_n, kmh, speedo_f], 0), 14, 12)
	hud_layer.add_child(speedo)
	UIKit.place(speedo, "end", "bottom", 16, 16)
	speedo.visible = false
	# crosshair
	cross = Control.new()
	cross.draw.connect(func():
		cross.draw_circle(Vector2.ZERO, 3.0, Color(1, 1, 1, 0.85))
		cross.draw_arc(Vector2.ZERO, 3.5, 0, TAU, 16, Color(0, 0, 0, 0.5), 1.0))
	hud_layer.add_child(cross)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	# panel host
	sheet_host = Control.new()
	sheet_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet_host.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.03, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet_host.add_child(dim)
	sheet = PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", UIKit.sb(UIKit.PAPER, 18, 0, Color.TRANSPARENT, 22))
	sheet.set_anchors_preset(Control.PRESET_CENTER)
	sheet.anchor_left = 0.5
	sheet.anchor_right = 0.5
	sheet.anchor_top = 0.5
	sheet.anchor_bottom = 0.5
	sheet.offset_left = -560
	sheet.offset_right = 560
	sheet.offset_top = -380
	sheet.offset_bottom = 380
	sheet_host.add_child(sheet)
	root.add_child(sheet_host)
	# fade
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, fade_v)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)
	for c in [hurt_rect, stats, tr_box, mm, toasts, prompt_box, meter_box, belt_box, keys_l, vit, radio_box, speedo, cross]:
		_ignore(c)

# ------------------------------------------------------------------ API used by gameplay
func toast(text: String, kind := "info", dur := 3.0, params := {}) -> void:
	if toasts == null:
		return
	var col: Color = {"ok": Color("#1f8f5a"), "warn": Color("#b9791a"), "danger": Color("#b3261e"), "report": Color("#1a5fa0"), "step": Color("#0f6a42")}.get(kind, Color(0.08, 0.12, 0.1))
	col.a = 0.92
	var l := UIKit.lbl(text, 16, Color.WHITE, kind in ["danger", "report", "step"], params, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var p := UIKit.glass(l, 10, 10, col)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_child(p)
	while toasts.get_child_count() > 4:
		var o := toasts.get_child(0)
		toasts.remove_child(o)
		o.queue_free()
	p.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.18)
	tw.tween_interval(dur)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)

func radio(from: String, text: String) -> void:
	radio_q.append({"from": from, "text": I18n.t(text)})

## Someone in front of you speaks: shown at once (interrupts the radio), with a speech icon.
func say(from: String, text: String) -> void:
	if radio_cur != null and not radio_cur.get("talk", false):
		radio_q.push_front(radio_cur)
	radio_q.push_front({"from": from, "text": I18n.t(text), "talk": true})
	radio_cur = null

func prompt(title, sub := "", kind := "", prog := -1.0) -> void:
	if title == null:
		_p = null
		return
	_p = {"title": title, "sub": sub, "kind": kind, "prog": prog}

func ctx_prompt(title: String, sub: String) -> void:
	_ctx = {"title": I18n.t(title), "sub": I18n.t(sub)}

func flash_hurt(v: float) -> void:
	hurt_v = maxf(hurt_v, 0.45 + v * 0.55)

func set_fade(v: float) -> void:
	_fade_target = v

# ------------------------------------------------------------------ navigation
func nav_target():
	var st := int(Game.S.get("intro", 2))
	var H = Game.world.hq if Game.world else null
	if H != null and st < 2 and Game.player and not Game.player.in_vehicle:
		if st == 0:
			return {"x": H.computer.x, "z": H.computer.z, "name": I18n.t("Your office computer"), "kind": "hq", "direct": true}
		var tp: Vector3 = Game.truck.global_position
		return {"x": tp.x, "z": tp.z, "name": I18n.t("Your truck · bay 07"), "kind": "truck", "direct": true}
	var m = Game.missions.active if Game.missions else null
	if m != null and not m.complete:
		return {"x": m.site.x, "z": m.site.z, "name": m.site.street, "kind": "site"}
	return waypoint

func route(from: Vector3, to: Dictionary) -> Array:
	var W = Game.world
	var R: Array = W.R
	var N: int = W.N
	var ai := clampi(roundi((from.x + W.HALF) / W.P), 0, N)
	var ak := clampi(roundi((from.z + W.HALF) / W.P), 0, N)
	var bi := clampi(roundi((to.x + W.HALF) / W.P), 0, N)
	var bk := clampi(roundi((to.z + W.HALF) / W.P), 0, N)
	var f := Vector2(from.x, from.z)
	var t := Vector2(to.x, to.z)
	if to.get("direct", false):
		return [f, t]
	if ak == bk and absf(from.z - R[ak]) < W.RW and absf(to.z - R[ak]) < W.RW:
		return [f, t]
	if ai == bi and absf(from.x - R[ai]) < W.RW and absf(to.x - R[ai]) < W.RW:
		return [f, t]
	var pts := [f, Vector2(R[ai], R[ak]), Vector2(R[bi], R[ak]), Vector2(R[bi], R[bk]), t]
	var out := [pts[0]]
	for i in range(1, pts.size()):
		if pts[i].distance_to(out[-1]) > 1:
			out.append(pts[i])
	return out

func fmt_dist(d: float) -> String:
	if d >= 1000:
		return I18n.t("{n} km", {"n": "%.1f" % (d / 1000.0)})
	return I18n.t("{n} m", {"n": roundi(d / 10.0) * 10})

func _me() -> Vector3:
	var P = Game.player
	return Game.truck.global_position if P.in_vehicle else P.global_position

func _update_nav(dt: float) -> void:
	var t = nav_target()
	if t == null:
		nav_l.text = "[center][color=#e9d8b4]%s[/color][/center]" % I18n.place(Game.world.describe(_me().x, _me().z))
		Game.main.set_beacon(null)
		return
	var me := _me()
	_route_t -= dt
	if _route_t < 0:
		_route_t = 0.5
		_route_cache = route(me, t)
		_route_len = 0.0
		for i in range(1, _route_cache.size()):
			_route_len += _route_cache[i].distance_to(_route_cache[i - 1])
	var d := Vector2(t.x - me.x, t.z - me.z).length()
	if waypoint != null and t == waypoint and d < 12:
		waypoint = null
		toast("Waypoint reached.", "ok")
	var next: Vector2 = _route_cache[-1] if not _route_cache.is_empty() else Vector2(t.x, t.z)
	for i in range(1, _route_cache.size()):
		if _route_cache[i].distance_to(Vector2(me.x, me.z)) > 14:
			next = _route_cache[i]
			break
	if d < 40:
		next = Vector2(t.x, t.z)
	var bearing := atan2(next.x - me.x, next.y - me.z)
	var hc: float = Game.cam.yaw + PI
	var rel := U.ang_diff(hc, bearing)
	var arrow := "⬆"
	if absf(rel) > 2.4:
		arrow = "⬇"
	elif rel > 0.35:
		arrow = "⬅" if rel < 1.2 else "↙"
	elif rel < -0.35:
		arrow = "➡" if rel > -1.2 else "↘"
	if absf(rel) <= 1.2 and absf(rel) > 0.35:
		arrow = "↖" if rel > 0 else "↗"
	var dist := I18n.t("Here") if d < 25 else fmt_dist(maxf(d, _route_len))
	var name: String = I18n.place(t.name) if t.has("name") else ""
	nav_l.text = "[center][font_size=22]%s[/font_size]  [b]%s[/b]\n[color=#e9d8b4][font_size=12]%s[/font_size][/color][/center]" % [arrow, dist, name]
	Game.main.set_beacon(t)

# ------------------------------------------------------------------ tracker & belt
func _step_count(s: Dictionary) -> String:
	var tg: Array = s.targets if s.get("targets") is Array else []
	if tg.size() > 1 or (tg.size() == 1 and tg[0].n > 1):
		var a := 0
		var b := 0
		for t in tg:
			a += t.done
			b += t.n
		return " (%d/%d)" % [a, b]
	return ""

func _needs(m: Dictionary) -> String:
	if m.i >= m.steps.size():
		return ""
	var st: Dictionary = m.steps[m.i]
	if not (st.get("targets") is Array):
		return ""
	var tools := []
	var mats := []
	var hand := false
	for t in st.targets:
		if t.done >= t.n:
			continue
		if t.tool is String and t.tool == "hand":
			hand = true
		else:
			for x in (t.tool if t.tool is Array else [t.tool]):
				if not tools.has(x):
					tools.append(x)
		if t.mat != "" and not mats.has(t.mat):
			mats.append(t.mat)
	var parts := []
	var P = Game.player
	var S := Game.S
	var tparts := []
	for id in tools:
		var col := "#5ef0a0" if P.tool == id else ("#ffffff" if S.owned.has(id) else "#ff8a7a")
		tparts.append("[img=18]res://assets/icons/%s.svg[/img] [color=%s]%s[/color]" % [id, col, Items.tool_name(id)])
	if not tparts.is_empty():
		parts.append((" [color=#9aa]%s[/color] " % I18n.t("or")).join(tparts))
	if hand:
		parts.append("[color=%s][b]E[/b] %s[/color]" % ["#ffffff" if tools.size() else "#5ef0a0", I18n.t("By hand")])
	for k in mats:
		var n := int(S.carry[k])
		parts.append("[color=#%s]■[/color] [color=%s]%s ×%d[/color]" % [Items.MATS[k].color.to_html(false), "#5ef0a0" if n > 0 else "#ff8a7a", Items.mat_name(k), n])
	return "   ".join(parts)

func _render_tracker() -> void:
	if tracker == null or Game.missions == null:
		return
	var M = Game.missions
	var m = M.active
	var bb := "[color=#9ad9b8][font_size=12]%s[/font_size][/color]\n" % I18n.t("Current mission").to_upper()
	if m == null:
		var n: int = M.pending.size()
		var st := int(Game.S.get("intro", 2))
		if st == 0:
			bb += "[font_size=19][b]%s[/b][/font_size]\n" % I18n.t("First day at the Municipality")
			bb += I18n.t("Go to your office computer (first floor, Engineer's office) and press {k}.", {"k": "[b]E[/b]"})
			tracker.text = bb
			return
		bb += "[font_size=19][b]%s[/b][/font_size]\n" % I18n.t("No active work order")
		if n > 0:
			bb += I18n.t("{n} reports waiting." if n > 1 else "{n} report waiting.", {"n": n}) + " " + I18n.t("Press {k} to open dispatch.", {"k": "[b]Tab[/b]"})
		else:
			bb += I18n.t("Waiting for citizen reports… Drive around, restock at the depot.")
		tracker.text = bb
		return
	var pri: Array = Missions.PRI[m.r.pri]
	var items := [{"text": I18n.t("Reach the report location"), "st": "done" if m.arrived else "cur", "s": null}]
	for i in m.steps.size():
		var s: Dictionary = m.steps[i]
		var stt := "done" if m.complete or i < m.i else ("cur" if i == m.i and m.arrived else "todo")
		items.append({"text": I18n.t(s.text, s.get("tp", {})), "st": stt, "s": s})
	items.append({"text": I18n.t("Submit the work order (Tab)"), "st": "cur" if m.complete else "todo", "s": null})
	var ci := 0
	for i in items.size():
		if items[i].st == "cur":
			ci = i
			break
	var WIN := 5
	var from := maxi(0, ci - 1)
	var to := mini(items.size(), from + WIN)
	from = maxi(0, to - WIN)
	var done_n := 0
	for x in items:
		if x.st == "done":
			done_n += 1
	var me := _me()
	var d := Vector2(m.site.x - me.x, m.site.z - me.z).length()
	bb = "[color=#9ad9b8][font_size=12]%s[/font_size][/color]  [bgcolor=%s] [b][font_size=12]%s[/font_size][/b] [/bgcolor]\n" % [I18n.t("Current mission").to_upper(), pri[2], I18n.t(pri[0])]
	bb += "[font_size=19][b]%s[/b][/font_size]\n" % I18n.t(m.r.title)
	bb += "[color=#c9d1cc][font_size=13]%s · %s[/font_size][/color]\n" % [m.r.no, I18n.place(m.site.street)]
	if m.complete:
		bb += "[color=#5ef0a0]● %s[/color]\n" % I18n.t("Repair complete")
	elif d < 30:
		bb += "[color=#5ef0a0]● %s[/color]\n" % I18n.t("On site")
	else:
		bb += "[color=#e9d8b4]● %s [b]%s[/b][/color]\n" % [I18n.t("Distance to site"), fmt_dist(maxf(d, _route_len))]
	bb += "[font_size=13][color=#e9d8b4][b]%s:[/b][/color] %s[/font_size]\n" % [I18n.t("Main objective"), I18n.t(m.T.goal)]
	bb += "[font_size=12][color=#9aa]%s[/color][/font_size]\n" % I18n.t("{a} of {b} tasks complete", {"a": done_n, "b": items.size()})
	if from > 0:
		bb += "[color=#7f8a85][font_size=12]%s[/font_size][/color]\n" % I18n.t("+{n} completed", {"n": from})
	for i in range(from, to):
		var x: Dictionary = items[i]
		match x.st:
			"done":
				bb += "[color=#7fcfa6]✓ [s]%s[/s][/color]\n" % x.text
			"cur":
				bb += "[color=#ffffff][b]▶ %s%s[/b][/color]\n" % [x.text, _step_count(x.s) if x.s else ""]
				if x.s:
					if x.s.has("hint"):
						bb += "[font_size=13][color=#e9d8b4]   %s[/color][/font_size]\n" % I18n.t(x.s.hint)
					var nd := _needs(m)
					if nd != "":
						bb += "[font_size=13]   %s[/font_size]\n" % nd
			_:
				bb += "[color=#8f9a95]○ %s[/color]\n" % x.text
	if to < items.size():
		bb += "[color=#7f8a85][font_size=12]%s[/font_size][/color]\n" % I18n.t("+{n} more", {"n": items.size() - to})
	if m.complete:
		bb += "[bgcolor=#0f7a4a][b] %s [/b][/bgcolor]\n" % I18n.t("Repair complete — press Tab to submit the work order")
	var el: float = Game.real_time - m.t0
	var par: float = m.r.par
	bb += "[font_size=12][color=#9ad9b8]%s[/color][/font_size]\n" % I18n.t("Secondary objectives").to_upper()
	var sec := [[m.ev.safety == 0, I18n.t("No injuries on site")], [m.ev.dmg == 0, I18n.t("No vehicle damage")],
		[el <= par, I18n.t("Finish within {t}", {"t": U.mmss(par)}) + "  [b]%s[/b]" % U.mmss(el)]]
	for s in sec:
		bb += "[font_size=13][color=%s]%s %s[/color][/font_size]\n" % ["#7fcfa6" if s[0] else "#ff8a7a", "✓" if s[0] else "✗", s[1]]
	tracker.text = bb.strip_edges()

## The rifle's hotbar slot: a wider slot (the silhouette is long) with the key, the AK-47 icon at its native
## aspect and, when equipped, the same green border as a selected tool plus an amber "weapon" underline.
var weapon_slot: Control = null
func _weapon_slot(on: bool) -> Control:
	var inner := Control.new()
	inner.custom_minimum_size = Vector2(64, 56)
	var ic := UIKit.icon_rect("ak47", 48)
	ic.name = "AKIcon"
	ic.position = Vector2(8, 5)
	ic.modulate = Color.WHITE if on else Color(1, 1, 1, 0.8)
	inner.add_child(ic)
	var k := UIKit.raw("7", 11, UIKit.SAND, true)
	k.position = Vector2(4, -2)
	inner.add_child(k)
	if on:
		var bar := ColorRect.new()
		bar.color = Color("#d8a21a")
		bar.position = Vector2(14, 52)
		bar.size = Vector2(36, 3)
		inner.add_child(bar)
	var slot := UIKit.glass(inner, 10, 2, Color(0.06, 0.32, 0.2, 0.92) if on else Color(0.05, 0.09, 0.08, 0.72))
	if on:
		slot.add_theme_stylebox_override("panel", UIKit.sb(Color(0.06, 0.32, 0.2, 0.92), 10, 2, UIKit.GREEN_L, 2))
	slot.name = "WeaponSlot"
	slot.set_meta("selected", on)
	weapon_slot = slot
	return slot

func _render_belt() -> void:
	var S := Game.S
	var P = Game.player
	var cap: int = Items.belt_cap()
	var gun_owned: bool = Game.weapon != null and Game.weapon.owned()
	var key := "%s|%d|%s|%d|%d|%s|%s|%s" % [",".join(S.belt), cap, P.tool, S.carry.flare, S.carry.medkit, I18n.lang, P.in_vehicle, gun_owned]
	if key == _belt_key:
		return
	_belt_key = key
	for c in belt_box.get_children():
		c.queue_free()
	belt_box.visible = not P.in_vehicle
	var slots := UIKit.hb([], 6)
	for i in cap:
		var id: String = S.belt[i] if i < S.belt.size() else ""
		var on: bool = id != "" and P.tool == id
		var inner := Control.new()
		inner.custom_minimum_size = Vector2(56, 56)
		if id != "":
			var ic := UIKit.icon_rect(id, 40)
			ic.position = Vector2(8, 10)
			inner.add_child(ic)
		var k := UIKit.raw(str(i + 1), 11, UIKit.SAND, true)
		k.position = Vector2(4, -2)
		inner.add_child(k)
		var slot := UIKit.glass(inner, 10, 2, Color(0.06, 0.32, 0.2, 0.92) if on else Color(0.05, 0.09, 0.08, 0.72))
		if on:
			slot.add_theme_stylebox_override("panel", UIKit.sb(Color(0.06, 0.32, 0.2, 0.92), 10, 2, UIKit.GREEN_L, 2))
		slots.add_child(slot)
	slots.add_child(UIKit.swatch(Color(1, 1, 1, 0.25), 2))
	# weapon slot (key 7): the AK-47, highlighted like an equipped tool when it is in the hands
	if gun_owned:
		slots.add_child(_weapon_slot(P.tool == "ak47"))
		slots.add_child(UIKit.swatch(Color(1, 1, 1, 0.25), 2))
	for c in [["flare", "G"], ["medkit", "H"]]:
		var inner := Control.new()
		inner.custom_minimum_size = Vector2(56, 56)
		var ic := UIKit.icon_rect(c[0], 34)
		ic.position = Vector2(11, 8)
		ic.modulate.a = 1.0 if int(S.carry[c[0]]) > 0 else 0.35
		inner.add_child(ic)
		var k := UIKit.raw(c[1], 11, UIKit.SAND, true)
		k.position = Vector2(4, -2)
		inner.add_child(k)
		var q := UIKit.raw("×%d" % int(S.carry[c[0]]), 12, Color.WHITE, true)
		q.position = Vector2(30, 34)
		inner.add_child(q)
		slots.add_child(UIKit.glass(inner, 10, 2))
	var name_l: Control
	if P.tool != "":
		name_l = UIKit.rich("[center][b]%s[/b]  [color=#c9d1cc][font_size=13]%s[/font_size][/color][/center]" % [Items.tool_name(P.tool), I18n.t(Items.TOOLS[P.tool].desc if Items.TOOLS.has(P.tool) else "Assault rifle · 7.62×39 · LMB fire · RMB aim · R reload · V fire mode")], 15, Color.WHITE)
	else:
		name_l = UIKit.rich("[center][color=#c9d1cc]%s[/color][/center]" % I18n.t("Hands free — press 1–{n} to equip a tool", {"n": mini(cap, maxi(1, S.belt.size()))}), 14, Color.WHITE)
	name_l.custom_minimum_size = Vector2(560, 0)
	name_l.add_theme_constant_override("outline_size", 5)
	name_l.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.04, 0.85))
	var v := UIKit.vb([name_l, slots], 4)
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	belt_box.add_child(v)
	_ignore(belt_box)
	belt_box.reset_size()
	var bs := belt_box.get_combined_minimum_size()
	belt_box.offset_left = -bs.x / 2
	belt_box.offset_right = bs.x / 2
	belt_box.offset_top = -34 - bs.y
	belt_box.offset_bottom = -34

func _key_hints() -> String:
	var P = Game.player
	if P.in_vehicle:
		return ""
	var k := func(x: String) -> String: return "[bgcolor=#ffffff22][b] %s [/b][/bgcolor]" % x
	var s: String = "%s %s   %s %s   %s %s" % [k.call("Tab"), I18n.t("dispatch"), k.call("M"), I18n.t("map"), k.call("Esc"), I18n.t("help")]
	if P.tool == "flashlight":
		s += "   %s %s" % [k.call("F"), I18n.t("light")]
	if int(Game.S.carry.flare) > 0:
		s += "   %s %s ×%d" % [k.call("G"), I18n.t("flare"), int(Game.S.carry.flare)]
	if int(Game.S.carry.medkit) > 0 and P.hp < 100:
		s += "   %s %s" % [k.call("H"), I18n.t("first aid")]
	return "[center]%s[/center]" % s

func _draw_meter() -> void:
	var w := meter_box.size.x
	var h := meter_box.size.y
	var sc := func(v: float) -> float: return clampf(v / 1.12, 0, 1) * w
	meter_box.draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.09, 0.08, 0.85))
	meter_box.draw_rect(Rect2(sc.call(0.5), 0, sc.call(0.62) - sc.call(0.5), h), Color(0.9, 0.7, 0.15, 0.8))
	meter_box.draw_rect(Rect2(sc.call(0.84), 0, sc.call(0.93) - sc.call(0.84), h), Color(0.9, 0.7, 0.15, 0.8))
	meter_box.draw_rect(Rect2(sc.call(0.62), 0, sc.call(0.84) - sc.call(0.62), h), Color(0.18, 0.75, 0.48, 0.95))
	meter_box.draw_rect(Rect2(sc.call(0.93), 0, w - sc.call(0.93), h), Color(0.82, 0.23, 0.16, 0.85))
	var x: float = sc.call(Game.missions.meter)
	if UIKit.rtl():
		pass
	meter_box.draw_rect(Rect2(x - 2, -4, 4, h + 8), Color.WHITE)

# ------------------------------------------------------------------ per-frame
func update(dt: float) -> void:
	var S := Game.S
	var P = Game.player
	var T = Game.truck
	var a := Game.xp_for(int(S.level))
	var b := Game.xp_for(int(S.level) + 1)
	stats_l.text = "[b]%s[/b]    🕒 %s    [color=#e9d8b4]%s[/color]    [color=#9ad9b8]%s[/color]" % [U.money(int(S.money)), U.clock(S.clock),
		I18n.t("Engineer Lv {n}", {"n": int(S.level)}), I18n.t("Rep {n}", {"n": int(S.rep)})]
	xp_bar.value = clampf(float(int(S.xp) - a) / maxf(1, b - a) * 100.0, 0, 100)
	vit_hp.value = P.hp
	vit_st.value = P.st
	hurt_v = maxf(0, hurt_v - dt * 1.4)
	var low: float = 0.25 + sin(Game.time * 5) * 0.1 if P.hp < 30 else 0.0
	var danger: float = Game.creatures.danger if Game.creatures else 0.0
	(hurt_rect.material as ShaderMaterial).set_shader_parameter("a", maxf(maxf(hurt_v, low), danger * 0.3))
	fade_v = move_toward(fade_v, _fade_target, dt * 2.5)
	fade_rect.color.a = fade_v
	_track_t -= dt
	if _track_t < 0:
		_track_t = 0.25
		_render_tracker()
		var parts := []
		for k in S.carry:
			if int(S.carry[k]) > 0:
				parts.append("[color=#%s]■[/color] %s ×%d" % [Items.MATS[k].color.to_html(false), Items.mat_name(k), int(S.carry[k])])
		if parts.is_empty():
			carry_l.text = "[color=#c9d1cc]%s[/color]" % I18n.t("Hands free — materials are in the truck")
		else:
			carry_l.text = "  ".join(parts) + "  [color=#9aa](%d/%d)[/color]" % [Items.count(S.carry), Items.pack_cap()]
	_render_belt()
	speedo.visible = P.in_vehicle
	if P.in_vehicle:
		speedo_n.text = str(roundi(T.speed_kmh()))
		var night: float = Game.sky.night
		var f := func(on: bool, k: String, t: String) -> String: return "[color=%s][b]%s[/b] %s[/color]" % ["#5ef0a0" if on else "#c9d1cc", k, I18n.t(t)]
		speedo_f.text = "[center]%s  %s  %s  %s[/center]" % [f.call(T.lights or night > 0.4, "L", "lights"), f.call(T.beacon, "B", "beacon"), f.call(false, "H", "horn"), f.call(false, "E", "exit")]
	cross.visible = not P.in_vehicle and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and panel == "" and P.tool != "ak47"
	# prompt (mission prompt, plus "E: …" context action)
	var p = _p
	var c = _ctx
	if panel == "" and (p != null or c != null):
		prompt_box.visible = true
		var kind := "ok"
		if p != null:
			prompt_t.text = I18n.t(p.title)
			var sub: String = p.sub
			if c != null and not Game.missions.cur_hand():
				sub = (sub + "  ·  " if sub != "" else "") + "E: " + c.title
			prompt_s.text = sub
			kind = p.kind
			prompt_bar.visible = p.prog >= 0
			prompt_bar.value = clampf(p.prog * 100, 0, 100)
		else:
			prompt_t.text = c.title
			prompt_s.text = c.sub
			prompt_bar.visible = false
		var bc: Color = {"warn": Color(0.45, 0.28, 0.04, 0.9), "ok": Color(0.04, 0.2, 0.13, 0.88)}.get(kind, UIKit.GLASS)
		prompt_box.add_theme_stylebox_override("panel", UIKit.sb(bc, 12, 1, Color(1, 1, 1, 0.1), 12))
	else:
		prompt_box.visible = false
	meter_box.visible = Game.missions.metering and panel == ""
	if meter_box.visible:
		meter_box.queue_redraw()
	keys_l.text = _key_hints()
	# radio
	if radio_cur == null and not radio_q.is_empty():
		radio_cur = radio_q.pop_front()
		radio_t = 0.0
		radio_chars = 0.0
		if not radio_cur.get("talk", false):
			Sfx.play("radio", null, 0.5)
		radio_box.visible = true
		radio_from.text = ("💬 " if radio_cur.get("talk", false) else "📻 ") + I18n.t(radio_cur.from) + (" · " + I18n.t("CH 7") if radio_cur.from == "Dispatch" else "")
	if radio_cur != null:
		radio_t += dt
		radio_chars = minf(radio_cur.text.length(), radio_chars + dt * 55)
		radio_text.text = radio_cur.text
		radio_text.visible_characters = int(radio_chars)
		if radio_t > 2.5 + radio_cur.text.length() / 22.0:
			radio_cur = null
			radio_box.visible = false
	_update_nav(dt)

# ------------------------------------------------------------------ panels
func open(name: String, d = null) -> void:
	panel = name
	data = d
	confirm_ab = false
	confirm_reset = false
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("swoosh", null, 0.3)
	render_panel()

func close() -> void:
	var was := panel
	panel = ""
	sel = null if was != "map" else sel
	Game.ui_open = false
	sheet_host.visible = false
	if Game.started:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func render_panel() -> void:
	for c in sheet.get_children():
		sheet.remove_child(c)
		c.queue_free()
	if panel == "":
		sheet_host.visible = false
		return
	sheet_host.visible = true
	sheet.add_child(Panels.build(self, panel))

func show_title() -> void:
	if title_layer and is_instance_valid(title_layer):
		title_layer.queue_free()
	title_layer = Panels.title(self)
	root.add_child(title_layer)
	root.move_child(title_layer, sheet_host.get_index())
	hud_layer.visible = false

func hide_title() -> void:
	if title_layer and is_instance_valid(title_layer):
		title_layer.queue_free()
	title_layer = null
	hud_layer.visible = true

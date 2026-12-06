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
var tool_name_l: Label
var vit_box: VBoxContainer
var tr_box: PanelContainer
var track_bar: ProgressBar
var vit_hp: ProgressBar
var vit_st: ProgressBar
var vit_panel: PanelContainer
var vit_hp_n: Label
var vit_hp_l: Label
const HP_COL := Color("#ff5a4f")
var carry_l: RichTextLabel
var carry_pill: PanelContainer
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
var ptab := "settings"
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
var _last_tool := "-"
var _tool_name_t := 0.0
var _vit_a := 0.0
var _vit_hold := 0.0
var _hint_t := 0.0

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
	_render_tracker()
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
	# mission card (top, reading-start side): what to do right now, nothing else
	tracker = UIKit.rich("", UIKit.BODY, UIKit.INK)
	tracker.custom_minimum_size = Vector2(320, 0)
	track_bar = UIKit.bar(0, UIKit.GREEN_L, 320, 3)
	track_bar.visible = false
	tr_box = UIKit.glass(UIKit.vb([tracker, track_bar], 8), UIKit.R, 14)
	tr_box.custom_minimum_size = Vector2(348, 0)
	hud_layer.add_child(tr_box)
	UIKit.place(tr_box, "start", "top", 20, 20)
	# minimap + navigation + clock/money (top, reading-end side)
	mini = MapView.new()
	mini.mode = "mini"
	mini.custom_minimum_size = Vector2(208, 208)
	nav_l = UIKit.rich("", UIKit.BODY, UIKit.INK)
	nav_l.custom_minimum_size = Vector2(208, 0)
	stats_l = UIKit.rich("", UIKit.SMALL, UIKit.MUTED)
	stats_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	stats_l.custom_minimum_size = Vector2(208, 0)
	xp_bar = UIKit.bar(0, UIKit.AMBER, 208, 2)
	xp_bar.visible = false
	var mm := UIKit.glass(UIKit.vb([mini, nav_l, stats_l], 4), UIKit.R, 8)
	hud_layer.add_child(mm)
	UIKit.place(mm, "end", "top", 20, 20)
	# toasts (top centre)
	toasts = UIKit.vb([], 6)
	toasts.custom_minimum_size = Vector2(520, 0)
	hud_layer.add_child(toasts)
	UIKit.place(toasts, "center", "top", 0, 20)
	toasts.offset_left = -260
	toasts.offset_right = 260
	# interaction prompt (above the belt)
	prompt_t = UIKit.lbl("", UIKit.HEAD, Color.WHITE, true)
	prompt_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_s = UIKit.lbl("", UIKit.SMALL, UIKit.SAND, false, {}, true)
	prompt_s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_bar = UIKit.bar(0, UIKit.GREEN_L, 300, 4)
	prompt_box = UIKit.glass(UIKit.vb([prompt_t, prompt_s, prompt_bar], 4), UIKit.R, 14)
	prompt_box.custom_minimum_size = Vector2(400, 0)
	hud_layer.add_child(prompt_box)
	UIKit.place(prompt_box, "center", "bottom", 0, 150)
	prompt_box.offset_left = -200
	prompt_box.offset_right = 200
	prompt_box.visible = false
	# timing meter
	meter_box = Control.new()
	meter_box.custom_minimum_size = Vector2(420, 18)
	meter_box.draw.connect(_draw_meter)
	hud_layer.add_child(meter_box)
	UIKit.place(meter_box, "center", "bottom", 0, 290)
	meter_box.offset_left = -210
	meter_box.offset_right = 210
	meter_box.offset_top = -290
	meter_box.offset_bottom = -272
	meter_box.visible = false
	# tool belt (bottom centre) and the tool name that appears briefly when switching
	belt_box = PanelContainer.new()
	belt_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	hud_layer.add_child(belt_box)
	UIKit.place(belt_box, "center", "bottom", 0, 20)
	tool_name_l = UIKit.lbl("", UIKit.BODY, Color.WHITE, true)
	tool_name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tool_name_l.add_theme_constant_override("outline_size", 6)
	tool_name_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	tool_name_l.custom_minimum_size = Vector2(600, 0)
	hud_layer.add_child(tool_name_l)
	UIKit.place(tool_name_l, "center", "bottom", 0, 84)
	tool_name_l.offset_left = -300
	tool_name_l.offset_right = 300
	tool_name_l.modulate.a = 0.0
	# key hints: only what matters now (shown for the first moments of a shift, then contextual only)
	keys_l = UIKit.rich("", UIKit.SMALL, Color(1, 1, 1, 0.85))
	keys_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	keys_l.custom_minimum_size = Vector2(900, 0)
	keys_l.add_theme_constant_override("outline_size", 5)
	keys_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	hud_layer.add_child(keys_l)
	UIKit.place(keys_l, "center", "bottom", 0, 116)
	keys_l.offset_left = -450
	keys_l.offset_right = 450
	# vitals (bottom, reading-start side): two thin bars, visible only when not full
	# each bar is labelled and health carries its number, on a glass strip so the bars read over sand and sky
	vit_hp = UIKit.bar(100, HP_COL, 170, 6)
	vit_st = UIKit.bar(100, Color("#f0c44c"), 170, 4)
	vit_hp_n = UIKit.raw("100", UIKit.TINY, UIKit.INK, true)
	vit_hp_n.text_direction = Control.TEXT_DIRECTION_LTR
	vit_hp_n.custom_minimum_size = Vector2(26, 0)
	vit_hp_l = UIKit.lbl("Health", UIKit.TINY, UIKit.MUTED)
	var rows := []
	for r in [[vit_hp_l, vit_hp, vit_hp_n], [UIKit.lbl("Stamina", UIKit.TINY, UIKit.MUTED), vit_st, Control.new()]]:
		r[0].custom_minimum_size = Vector2(58, 0)
		r[1].size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r[1].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r[2].custom_minimum_size = Vector2(26, 0)
		rows.append(UIKit.hb(r, 10))
	vit_panel = UIKit.glass(UIKit.vb(rows, 4), UIKit.R, 10)
	vit_panel.custom_minimum_size = Vector2(290, 0)
	vit_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	# what you carry: a glass pill that hugs its text, flush with the strip below (was a loose 320 px line)
	carry_l = UIKit.rich("", UIKit.SMALL, UIKit.INK)
	carry_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	carry_pill = UIKit.glass(carry_l, UIKit.R, 8)
	carry_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	vit_box = UIKit.vb([carry_pill, vit_panel], 6)
	hud_layer.add_child(vit_box)
	UIKit.place(vit_box, "start", "bottom", 24, 24)
	# radio / speech (bottom, reading-start side, above the vitals)
	radio_from = UIKit.lbl("", UIKit.TINY, UIKit.GREEN_L, true)
	radio_text = UIKit.lbl("", UIKit.BODY, Color.WHITE, false, {}, true)
	radio_text.custom_minimum_size = Vector2(380, 0)
	radio_box = UIKit.glass(UIKit.vb([radio_from, radio_text], 2), UIKit.R, 14)
	hud_layer.add_child(radio_box)
	UIKit.place(radio_box, "start", "bottom", 20, 96)
	radio_box.visible = false
	# speedometer (bottom, reading-end side)
	speedo_n = UIKit.raw("0", UIKit.DISPLAY, Color.WHITE, true)
	speedo_n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speedo_f = UIKit.rich("", UIKit.TINY, UIKit.MUTED)
	speedo_f.custom_minimum_size = Vector2(150, 0)
	var kmh := UIKit.lbl("km/h", UIKit.TINY, UIKit.MUTED)
	kmh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speedo = UIKit.glass(UIKit.vb([speedo_n, kmh, speedo_f], 0), UIKit.R, 12)
	hud_layer.add_child(speedo)
	UIKit.place(speedo, "end", "bottom", 20, 20)
	speedo.visible = false
	# crosshair
	cross = Control.new()
	cross.draw.connect(func():
		cross.draw_circle(Vector2.ZERO, 2.5, Color(1, 1, 1, 0.85))
		cross.draw_arc(Vector2.ZERO, 3.0, 0, TAU, 16, Color(0, 0, 0, 0.45), 1.0))
	hud_layer.add_child(cross)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	# panel host: dimmed backdrop and one centred sheet, sized to the window (max 1180×780)
	sheet_host = Control.new()
	sheet_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet_host.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.02, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet_host.add_child(dim)
	sheet = PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", UIKit.sb(Color(UIKit.PAPER, 0.97), 12, 0, Color.TRANSPARENT, 28))
	sheet.anchor_left = 0.5
	sheet.anchor_right = 0.5
	sheet.anchor_top = 0.5
	sheet.anchor_bottom = 0.5
	sheet.grow_horizontal = Control.GROW_DIRECTION_BOTH
	sheet.grow_vertical = Control.GROW_DIRECTION_BOTH
	sheet_host.add_child(sheet)
	sheet_host.resized.connect(_fit_sheet)
	_fit_sheet()
	root.add_child(sheet_host)
	# fade
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, fade_v)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)
	for c in [hurt_rect, tr_box, mm, toasts, prompt_box, meter_box, belt_box, tool_name_l, keys_l, vit_box, radio_box, speedo, cross]:
		_ignore(c)

const COMPACT := {"result": Vector2(940, 0), "ko": Vector2(560, 0), "pause": Vector2(1060, 620)}

## the sheet keeps a 32 px margin on small windows and never exceeds 1180×780
func _fit_sheet() -> void:
	if sheet == null:
		return
	var vs: Vector2 = sheet_host.size if sheet_host.size.x > 0 else get_viewport().get_visible_rect().size
	var w := minf(1180.0, vs.x - 64.0) / 2.0
	var h := minf(780.0, vs.y - 64.0) / 2.0
	# short sheets (work-order result, knock-out) hug their content instead of filling the window
	if panel in COMPACT:
		var want: Vector2 = COMPACT[panel]
		var ms := sheet.get_combined_minimum_size()
		w = minf(w, maxf(want.x, ms.x) / 2.0)
		h = minf(h, maxf(want.y, ms.y) / 2.0)
	sheet.offset_left = -w
	sheet.offset_right = w
	sheet.offset_top = -h
	sheet.offset_bottom = h

# ------------------------------------------------------------------ API used by gameplay
func toast(text: String, kind := "info", dur := 3.0, params := {}) -> void:
	if toasts == null:
		return
	var accent: Color = {"ok": UIKit.GREEN_L, "warn": UIKit.AMBER, "danger": UIKit.RED, "report": Color("#6cb4ff"), "step": UIKit.GREEN_L}.get(kind, Color(1, 1, 1, 0.5))
	var l := UIKit.lbl(text, UIKit.BODY, Color.WHITE, kind in ["danger", "report", "step"], params, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var st := UIKit.sb(Color(0.035, 0.05, 0.045, 0.82), UIKit.R, 0, Color.TRANSPARENT, 14)
	st.border_width_bottom = 2
	st.border_color = accent
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", st)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# hug the text: a two-word toast shouldn't be a 520 px bar; long ones wrap at the column width
	var f: Font = l.get_theme_font("font")
	var text_w: float = f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x if f else 520.0
	p.custom_minimum_size.x = clampf(text_w + 28.0 + 6.0, 180.0, 520.0)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	toasts.add_child(p)
	while toasts.get_child_count() > 3:
		var o := toasts.get_child(0)
		toasts.remove_child(o)
		o.queue_free()
	p.modulate.a = 0.0
	var tw := p.create_tween()   # owned by the toast, so clearing toasts early also ends their fades
	tw.tween_property(p, "modulate:a", 1.0, 0.18)
	tw.tween_interval(dur)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)

## drop every toast still on screen (a submitted work order makes its step hints stale)
func clear_toasts() -> void:
	if toasts == null:
		return
	for c in toasts.get_children():
		toasts.remove_child(c)
		c.queue_free()

## text: English (translated when shown, so a language switch applies to the queue), or a Callable that
## returns the finished line, for lines with parameters that are themselves translated
func radio(from: String, text) -> void:
	radio_q.append({"from": from, "text": text})

## Someone in front of you speaks: shown at once (interrupts the radio), with a speech icon.
func say(from: String, text: String) -> void:
	if radio_cur != null and not radio_cur.get("talk", false):
		radio_q.push_front(radio_cur)
	radio_q.push_front({"from": from, "text": text, "talk": true})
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
		nav_l.text = "[center][color=%s][font_size=13]%s[/font_size][/color][/center]" % [UIKit.hx(UIKit.SAND), I18n.place(Game.world.describe(_me().x, _me().z))]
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
	nav_l.text = "[center][font_size=20]%s[/font_size]  [b][font_size=17]%s[/font_size][/b]\n[color=%s][font_size=12]%s[/font_size][/color][/center]" % [arrow, dist, UIKit.hx(UIKit.SAND), name]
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

## The mission card answers one question: what do I do now? Title, the current step (with its hint and
## what it needs), a thin progress bar and, only when it matters, a broken secondary objective.
func _render_tracker() -> void:
	if tracker == null or Game.missions == null:
		return
	var M = Game.missions
	var m = M.active
	var muted := UIKit.hx(UIKit.MUTED)
	var sand := UIKit.hx(UIKit.SAND)
	var bb := ""
	if m == null:
		track_bar.visible = false
		var n: int = M.pending.size()
		var st := int(Game.S.get("intro", 2))
		if st == 0:
			bb += "[font_size=17][b]%s[/b][/font_size]\n" % I18n.t("First day at the Municipality")
			bb += "[color=%s]%s[/color]" % [sand, I18n.t("Go to your office computer (first floor, Engineer's office) and press {k}.", {"k": "[b]E[/b]"})]
			tracker.text = bb
			return
		bb += "[font_size=17][b]%s[/b][/font_size]\n" % I18n.t("No active work order")
		if n > 0:
			bb += "[color=%s]%s %s[/color]" % [sand, I18n.t("{n} reports waiting." if n > 1 else "{n} report waiting.", {"n": n}), I18n.t("Press {k} to open dispatch.", {"k": "[b]Tab[/b]"})]
		else:
			bb += "[color=%s]%s[/color]" % [sand, I18n.t("Waiting for citizen reports… Drive around, restock at the depot.")]
		tracker.text = bb
		return
	var pri: Array = Missions.PRI[m.r.pri]
	var total: int = m.steps.size() + 2
	var cur_i := 0
	var cur_text := ""
	var cur_s = null
	if not m.arrived:
		cur_text = I18n.t("Reach the report location")
	elif m.complete:
		cur_i = total - 1
	else:
		cur_i = 1 + m.i
		cur_s = m.steps[m.i]
		cur_text = I18n.t(cur_s.text, cur_s.get("tp", {}))
	bb += "[color=%s]●[/color] [font_size=17][b]%s[/b][/font_size]\n" % [pri[2], I18n.t(m.r.title)]
	bb += "[color=%s][font_size=12]%s · %s[/font_size][/color]\n" % [muted, I18n.place(m.site.street), m.r.no]
	if m.complete:
		bb += "[color=%s][b]%s[/b][/color]" % [UIKit.hx(UIKit.GREEN_L), I18n.t("Repair complete — press Tab to submit the work order")]
	else:
		bb += "[b]%s%s[/b]" % [cur_text, _step_count(cur_s) if cur_s else ""]
		if cur_s != null and cur_s.has("hint"):
			bb += "\n[font_size=13][color=%s]%s[/color][/font_size]" % [sand, I18n.t(cur_s.hint)]
		if cur_s != null:
			var nd := _needs(m)
			if nd != "":
				bb += "\n[font_size=13]%s[/font_size]" % nd
	# step progress + clock against par; broken secondary objectives only
	var el: float = Game.real_time - m.t0
	var par: float = m.r.par
	bb += "\n[font_size=12][color=%s]%s   [color=%s]%s / %s[/color][/color][/font_size]" % [muted,
		I18n.t("{a} of {b} tasks complete", {"a": cur_i, "b": total}), UIKit.hx(UIKit.RED) if el > par else muted, U.mmss(el), U.mmss(par)]
	var broken := []
	if m.ev.safety != 0:
		broken.append(I18n.t("No injuries on site"))
	if m.ev.dmg != 0:
		broken.append(I18n.t("No vehicle damage"))
	for x in broken:
		bb += "\n[font_size=12][color=%s]✗ [s]%s[/s][/color][/font_size]" % [UIKit.hx(UIKit.RED), x]
	track_bar.visible = true
	track_bar.value = float(cur_i) / float(total - 1) * 100.0
	tracker.text = bb

## The rifle's hotbar slot: wider (the silhouette is long), the key in the corner, and the same selected
## state as a tool when the rifle is in the hands.
var weapon_slot: Control = null
func _slot(inner: Control, on: bool) -> PanelContainer:
	var bg := Color(0.035, 0.05, 0.045, 0.72)
	var st := UIKit.sb(Color(0.1, 0.42, 0.27, 0.9) if on else bg, UIKit.R, 0, Color.TRANSPARENT, 2)
	if on:
		st.border_width_bottom = 3
		st.border_color = UIKit.GREEN_L
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", st)
	p.add_child(inner)
	return p

func _key_lbl(k: String, inner: Control) -> void:
	var l := UIKit.raw(k, UIKit.TINY, Color(1, 1, 1, 0.6), true)
	l.position = Vector2(5, 0)
	inner.add_child(l)

func _weapon_slot(on: bool) -> Control:
	var inner := Control.new()
	inner.custom_minimum_size = Vector2(68, 50)
	var ic := UIKit.icon_rect("ak47", 46)
	ic.name = "AKIcon"
	ic.position = Vector2(11, 3)
	ic.modulate = Color.WHITE if on else Color(1, 1, 1, 0.75)
	inner.add_child(ic)
	_key_lbl("7", inner)
	var slot := _slot(inner, on)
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
	var slots := UIKit.hb([], 4)
	for i in cap:
		var id: String = S.belt[i] if i < S.belt.size() else ""
		var on: bool = id != "" and P.tool == id
		var inner := Control.new()
		inner.custom_minimum_size = Vector2(50, 50)
		if id != "":
			var ic := UIKit.icon_rect(id, 34)
			ic.position = Vector2(8, 9)
			ic.modulate = Color.WHITE if on else Color(1, 1, 1, 0.8)
			inner.add_child(ic)
		_key_lbl(str(i + 1), inner)
		var slot := _slot(inner, on)
		if id == "":
			slot.modulate.a = 0.5
		slots.add_child(slot)
	if gun_owned:
		slots.add_child(_gap())
		slots.add_child(_weapon_slot(P.tool == "ak47"))
	var cons := []
	for c in [["flare", "G"], ["medkit", "H"]]:
		if int(S.carry[c[0]]) > 0:
			cons.append(c)
	if not cons.is_empty():
		slots.add_child(_gap())
	for c in cons:
		var inner := Control.new()
		inner.custom_minimum_size = Vector2(50, 50)
		var ic := UIKit.icon_rect(c[0], 30)
		ic.position = Vector2(10, 8)
		inner.add_child(ic)
		_key_lbl(c[1], inner)
		var q := UIKit.raw("%d" % int(S.carry[c[0]]), UIKit.TINY, Color.WHITE, true)
		q.position = Vector2(36, 32)
		inner.add_child(q)
		slots.add_child(_slot(inner, false))
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	belt_box.add_child(slots)
	_ignore(belt_box)
	belt_box.reset_size()
	var bs := belt_box.get_combined_minimum_size()
	belt_box.offset_left = -bs.x / 2
	belt_box.offset_right = bs.x / 2
	belt_box.offset_top = -20 - bs.y
	belt_box.offset_bottom = -20
	# the tool's name appears for a moment when it changes
	if P.tool != _last_tool:
		var first := _last_tool == "-"
		_last_tool = P.tool
		if P.tool != "" and not first:
			tool_name_l.text = Items.tool_name(P.tool)
			_tool_name_t = 1.8

func _gap() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(10, 0)
	return c

func _key_hints() -> String:
	var P = Game.player
	if P.in_vehicle:
		return ""
	var k := func(x: String) -> String: return UIKit.key_bb(x)
	var parts := []
	if _hint_t < 40.0:
		parts.append_array(["%s %s" % [k.call("Tab"), I18n.t("dispatch")], "%s %s" % [k.call("M"), I18n.t("map")], "%s %s" % [k.call("Esc"), I18n.t("help")]])
	if P.tool == "flashlight":
		parts.append("%s %s" % [k.call("F"), I18n.t("light")])
	if int(Game.S.carry.medkit) > 0 and P.hp < 60:
		parts.append("%s %s" % [k.call("H"), I18n.t("first aid")])
	if parts.is_empty():
		return ""
	return "[center]%s[/center]" % "     ".join(parts)

func _draw_meter() -> void:
	var w := meter_box.size.x
	var h := meter_box.size.y
	var sc := func(v: float) -> float: return clampf(v / 1.12, 0, 1) * w
	meter_box.draw_rect(Rect2(0, 0, w, h), Color(0.035, 0.05, 0.045, 0.8))
	meter_box.draw_rect(Rect2(sc.call(0.5), 0, sc.call(0.62) - sc.call(0.5), h), Color(UIKit.AMBER, 0.75))
	meter_box.draw_rect(Rect2(sc.call(0.84), 0, sc.call(0.93) - sc.call(0.84), h), Color(UIKit.AMBER, 0.75))
	meter_box.draw_rect(Rect2(sc.call(0.62), 0, sc.call(0.84) - sc.call(0.62), h), Color(UIKit.GREEN_L, 0.9))
	meter_box.draw_rect(Rect2(sc.call(0.93), 0, w - sc.call(0.93), h), Color(UIKit.RED, 0.8))
	var x: float = sc.call(Game.missions.meter)
	meter_box.draw_rect(Rect2(x - 1.5, -5, 3, h + 10), Color.WHITE)

# ------------------------------------------------------------------ per-frame
func update(dt: float) -> void:
	var S := Game.S
	var P = Game.player
	var T = Game.truck
	stats_l.text = "[center]%s   [color=%s]·[/color]   [b][color=#ffffff]%s[/color][/b][/center]" % [U.clock(S.clock), UIKit.hx(UIKit.FAINT), U.money(int(S.money))]
	if hud_layer.visible and panel == "":
		_hint_t += dt
	# vitals: shown while not full (or in danger), then fade away after a moment
	var danger: float = Game.creatures.danger if Game.creatures else 0.0
	var need: bool = P.hp < 99.5 or P.st < 99.0 or danger > 0.05
	_vit_hold = 2.5 if need else maxf(0.0, _vit_hold - dt)
	_vit_a = move_toward(_vit_a, 1.0 if _vit_hold > 0.0 else 0.0, dt * 3.0)
	vit_hp.value = P.hp
	vit_st.value = P.st
	vit_hp_n.text = str(ceili(P.hp))
	# low health: number and label turn red and the bar pulses
	var hp_low: bool = P.hp < 30.0
	var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() / 160.0) if hp_low else 1.0
	vit_hp.modulate.a = pulse
	vit_hp_n.add_theme_color_override("font_color", HP_COL if hp_low else UIKit.INK)
	vit_hp_l.add_theme_color_override("font_color", HP_COL if hp_low else UIKit.MUTED)
	vit_panel.modulate.a = _vit_a
	_tool_name_t = maxf(0.0, _tool_name_t - dt)
	tool_name_l.modulate.a = clampf(_tool_name_t / 0.4, 0.0, 1.0)
	hurt_v = maxf(0, hurt_v - dt * 1.4)
	var low: float = 0.25 + sin(Game.time * 5) * 0.1 if P.hp < 30 else 0.0
	(hurt_rect.material as ShaderMaterial).set_shader_parameter("a", maxf(maxf(hurt_v, low), danger * 0.3))
	fade_v = move_toward(fade_v, _fade_target, dt * 2.5)
	fade_rect.color.a = fade_v
	_track_t -= dt
	if _track_t < 0:
		_track_t = 0.25
		_render_tracker()
		var parts := []
		for k in S.carry:
			if k in ["flare", "medkit"]:
				continue
			if int(S.carry[k]) > 0:
				parts.append("[color=#%s]■[/color] %s %d" % [Items.MATS[k].color.to_html(false), Items.mat_name(k), int(S.carry[k])])
		carry_l.text = "" if parts.is_empty() else "   ".join(parts) + "   [color=%s]%d/%d[/color]" % [UIKit.hx(UIKit.MUTED), Items.count(S.carry), Items.pack_cap()]
		carry_l.visible = not parts.is_empty() and not P.in_vehicle
		carry_pill.visible = carry_l.visible
	_render_belt()
	speedo.visible = P.in_vehicle
	if P.in_vehicle:
		speedo_n.text = str(roundi(T.speed_kmh()))
		var night: float = Game.sky.night
		var f := func(on: bool, k: String, t: String) -> String: return "[color=%s][b]%s[/b] %s[/color]" % [UIKit.hx(UIKit.GREEN_L) if on else UIKit.hx(UIKit.FAINT), k, I18n.t(t)]
		speedo_f.text = "[center]%s   %s[/center]" % [f.call(T.lights or night > 0.4, "L", "lights"), f.call(T.beacon, "B", "beacon")]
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
		prompt_t.add_theme_color_override("font_color", UIKit.AMBER if kind == "warn" else Color.WHITE)
		prompt_s.visible = prompt_s.text != ""
	else:
		prompt_box.visible = false
	meter_box.visible = Game.missions.metering and panel == ""
	if meter_box.visible:
		meter_box.queue_redraw()
	keys_l.text = _key_hints()
	keys_l.visible = keys_l.text != "" and not prompt_box.visible
	# radio
	if radio_cur == null and not radio_q.is_empty():
		radio_cur = radio_q.pop_front()
		radio_t = 0.0
		radio_chars = 0.0
		if not radio_cur.get("talk", false):
			Sfx.play("radio", null, 0.5)
	if radio_cur != null:
		# set every frame: a HUD rebuild (language switch) makes a new, hidden box mid-message
		radio_box.visible = true
		radio_from.add_theme_color_override("font_color", UIKit.SAND if radio_cur.get("talk", false) else UIKit.GREEN_L)
		radio_t += dt
		var shown: String = radio_cur.text.call() if radio_cur.text is Callable else I18n.t(radio_cur.text)
		radio_from.text = I18n.t(radio_cur.from) + (" · " + I18n.t("CH 7") if radio_cur.from == "Dispatch" else "")
		radio_chars = minf(shown.length(), radio_chars + dt * 55)
		radio_text.text = shown
		radio_text.visible_characters = int(radio_chars)
		if radio_t > 2.5 + shown.length() / 22.0:
			radio_cur = null
			radio_box.visible = false
	# toasts drop below the boss bar while one is up (they used to cover the boss's name)
	var ch = Game.combat_hud
	var top_res: float = ch.top_reserved() if ch and ch.has_method("top_reserved") else 0.0
	toasts.offset_top = maxf(20.0, top_res + 10.0)
	toasts.offset_bottom = toasts.offset_top
	# the radio sits just above the vitals cluster (strip + carry pill), whatever its height
	radio_box.offset_top = -(24.0 + vit_box.get_combined_minimum_size().y + 10.0)
	radio_box.offset_bottom = radio_box.offset_top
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
	_fit_sheet()
	_fit_sheet.call_deferred()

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

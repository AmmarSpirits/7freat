class_name CombatHUD
extends Control
## Combat overlay, drawn on top of the normal HUD:
## - rifle crosshair that opens with the current spread, hit marker (white body / amber weak spot / red kill)
## - ammo panel: magazine / unlimited reserve (30 / ∞), fire mode, reload progress, "empty" warning
## - weapon slot hint (key 7) when the rifle is holstered
## - boss bar: Arabic + English name, health with damage trail, three phase pips and the phase title
## - cinematic letterbox and title card for the boss intro

var font: Font
var boss_name_ar := ""
var boss_name_en := ""
var boss_frac := -1.0          # < 0: hidden
var _trail := 1.0
var boss_phase := 1
var boss_phase_name := ""
var letterbox := 0.0           # 0..1
var card_t := -1.0             # title card timer (< 0 hidden)
var card_ar := ""
var card_en := ""
var card_sub := ""
var _bar_a := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")

func show_boss(ar: String, en: String) -> void:
	boss_name_ar = ar
	boss_name_en = en
	boss_frac = 1.0
	_trail = 1.0

func hide_boss() -> void:
	boss_frac = -1.0

func title_card(ar: String, en: String, sub: String, dur := 3.6) -> void:
	card_ar = ar
	card_en = en
	card_sub = sub
	card_t = dur

func _process(dt: float) -> void:
	if card_t >= 0.0:
		card_t -= dt
	if boss_frac >= 0.0:
		_trail = maxf(boss_frac, _trail - dt * 0.35) if _trail > boss_frac else boss_frac
		_bar_a = minf(1.0, _bar_a + dt * 2.0)
	else:
		_bar_a = maxf(0.0, _bar_a - dt * 2.0)
	queue_redraw()

## the ammo counter as shown: magazine / unlimited reserve
func ammo_label() -> String:
	return "%d / ∞" % int(Game.S.ak.mag)

func _txt(s: String, at: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER, width := -1.0, outline := 6) -> void:
	if outline > 0:
		draw_string_outline(font, at, s, align, width, size, outline, Color(0, 0, 0, 0.75 * col.a))
	draw_string(font, at, s, align, width, size, col)

func _draw() -> void:
	var vs := get_viewport_rect().size
	var P: Player = Game.player
	var W = Game.weapon
	if not Game.started or P == null:
		return
	var hud_on: bool = Game.hud and Game.hud.hud_layer.visible and Game.hud.panel == ""
	# ---- letterbox + title card
	if letterbox > 0.001:
		var h := vs.y * 0.12 * letterbox
		draw_rect(Rect2(0, 0, vs.x, h), Color(0, 0, 0, 0.96))
		draw_rect(Rect2(0, vs.y - h, vs.x, h), Color(0, 0, 0, 0.96))
	if card_t >= 0.0:
		var a := clampf(minf(card_t, 3.6 - card_t) / 0.5, 0.0, 1.0)
		var c := vs * Vector2(0.5, 0.42)
		draw_rect(Rect2(c.x - vs.x * 0.32, c.y - 70, vs.x * 0.64, 150), Color(0.05, 0.04, 0.03, 0.55 * a))
		draw_rect(Rect2(c.x - vs.x * 0.3, c.y + 52, vs.x * 0.6, 3), Color(0.95, 0.72, 0.1, a))
		_txt(card_ar, Vector2(0, c.y + 8), 64, Color(1.0, 0.86, 0.25, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 10)
		_txt(card_en.to_upper(), Vector2(0, c.y + 44), 22, Color(1, 1, 1, 0.9 * a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 5)
		_txt(card_sub, Vector2(0, c.y + 82), 18, Color(0.9, 0.85, 0.78, 0.85 * a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 4)
	if not hud_on:
		return
	# ---- boss bar
	if _bar_a > 0.0:
		var bw := minf(760.0, vs.x * 0.5)
		var x0 := (vs.x - bw) / 2.0
		var y0 := 58.0 + letterbox * vs.y * 0.12
		var a := _bar_a
		var f := maxf(0.0, boss_frac)
		_txt(boss_name_ar + "   ·   " + boss_name_en, Vector2(0, y0 - 10), 24, Color(1.0, 0.88, 0.35, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 6)
		draw_rect(Rect2(x0 - 3, y0 - 3, bw + 6, 20), Color(0, 0, 0, 0.7 * a))
		draw_rect(Rect2(x0, y0, bw * _trail, 14), Color(1.0, 0.95, 0.85, 0.75 * a))
		var col := Color("#d8a21a").lerp(Color("#d2301e"), clampf((boss_phase - 1) / 2.0, 0, 1))
		draw_rect(Rect2(x0, y0, bw * f, 14), Color(col, a))
		# hazard stripes on the fill, like the bump's paint
		var sx := 0.0
		while sx < bw * f:
			var p0 := Vector2(x0 + sx, y0 + 14)
			var xe := x0 + bw * f
			var poly := PackedVector2Array()
			for v in [p0, p0 + Vector2(8, 0), p0 + Vector2(22, -14), p0 + Vector2(14, -14)]:
				poly.append(Vector2(minf(v.x, xe), v.y))
			draw_colored_polygon(poly, Color(0, 0, 0, 0.22 * a))
			sx += 28.0
		for k in [1.0 / 3.0, 2.0 / 3.0]:
			draw_rect(Rect2(x0 + bw * k - 1, y0 - 4, 2, 22), Color(1, 1, 1, 0.8 * a))
		for i in 3:
			var on := i < boss_phase
			var pc := Vector2(vs.x / 2.0 + (i - 1) * 26.0, y0 + 32)
			draw_circle(pc, 7.0, Color(0, 0, 0, 0.7 * a))
			draw_circle(pc, 5.0, Color(col, a) if on else Color(0.4, 0.4, 0.4, 0.8 * a))
		if boss_phase_name != "":
			_txt(boss_phase_name, Vector2(0, y0 + 62), 17, Color(1, 1, 1, 0.9 * a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 5)
	if P.in_vehicle or W == null or not W.owned():
		return
	var S: Dictionary = Game.S.ak
	var equipped: bool = P.tool == "ak47"
	# ---- ammo panel (bottom right; mirrored for Arabic)
	var rtl := I18n.is_rtl()
	var pw := 230.0
	var px: float = 24.0 if rtl else vs.x - pw - 24.0
	var py := vs.y - 210.0
	if equipped:
		draw_rect(Rect2(px, py, pw, 86), Color(0.03, 0.05, 0.05, 0.72))
		draw_rect(Rect2(px, py, 4, 86), Color("#d8a21a"))
		var mag := int(S.mag)
		var mcol := Color.WHITE if mag > 8 else (Color("#ffb020") if mag > 0 else Color("#ff4a3a"))
		_txt(str(mag), Vector2(px + 16, py + 54), 46, mcol, HORIZONTAL_ALIGNMENT_LEFT, -1, 5)
		var mw := font.get_string_size(str(mag), HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x
		_txt("/ ∞", Vector2(px + 22 + mw, py + 54), 26, Color(0.85, 0.85, 0.85), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		var mode_s := I18n.t("AUTO") if S.get("mode", "auto") == "auto" else I18n.t("SEMI")
		_txt("AK-47", Vector2(px + pw - 14, py + 24), 15, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_RIGHT, 0, 3)
		_txt(mode_s + "  [V]", Vector2(px + pw - 14, py + 46), 15, Color("#d8a21a"), HORIZONTAL_ALIGNMENT_RIGHT, 0, 3)
		# round pips for the magazine
		for i in 30:
			var on := i < mag
			draw_rect(Rect2(px + 16 + i * 6.6, py + 66, 4.2, 10), Color(1, 0.85, 0.4, 0.95) if on else Color(1, 1, 1, 0.14))
		if W.reload_t >= 0.0:
			var k: float = clampf(W.reload_t / W.reload_len, 0, 1)
			draw_rect(Rect2(px, py - 10, pw * k, 4), Color("#2fbf7a"))
			_txt(I18n.t("Reloading…"), Vector2(px, py - 16), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, pw, 4)
		elif mag == 0:
			_txt(I18n.t("EMPTY — R to reload"), Vector2(px, py - 12), 15, Color("#ff5a4a"), HORIZONTAL_ALIGNMENT_CENTER, pw, 4)
		elif mag <= 8:
			_txt(I18n.t("Low — R to reload"), Vector2(px, py - 12), 14, Color("#ffb020"), HORIZONTAL_ALIGNMENT_CENTER, pw, 4)
	else:
		draw_rect(Rect2(px + pw - 150, py + 48, 150, 38), Color(0.03, 0.05, 0.05, 0.55))
		_txt("[7]  AK-47  " + ammo_label(), Vector2(px + pw - 150, py + 73), 15, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 150, 3)
	# ---- crosshair
	if equipped and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var c := vs / 2.0
		var gap: float = 6.0 + (W.spread * 900.0) + (0.0 if W.aiming else 7.0) + clampf(P.speed_now / 3.3, 0, 1) * 8.0
		var ca := 0.9 if W.equip > 0.9 else 0.3
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(c + d * gap, c + d * (gap + 9.0), Color(0, 0, 0, 0.6 * ca), 4.0)
			draw_line(c + d * gap, c + d * (gap + 9.0), Color(1, 1, 1, ca), 2.0)
		draw_circle(c, 1.6, Color(1, 1, 1, ca))
		if W.hit_marker > 0.0:
			var hc := Color.WHITE if W.hit_kind == "" else (Color("#ffb020") if W.hit_kind == "weak" else Color("#ff3a2a"))
			var s := 7.0 + (4.0 if W.hit_kind == "kill" else 0.0)
			for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(c + d * 5.0, c + d * (5.0 + s), Color(0, 0, 0, 0.6), 4.0)
				draw_line(c + d * 5.0, c + d * (5.0 + s), hc, 2.2)

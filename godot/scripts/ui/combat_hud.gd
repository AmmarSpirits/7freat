class_name CombatHUD
extends Control
## Combat overlay, drawn on top of the normal HUD:
## - rifle crosshair that opens with the current spread, hit marker (white body / amber weak spot / red kill)
## - ammo panel: magazine / unlimited reserve (30 / ∞), fire mode, reload progress, "empty" warning
## - weapon slot hint (key 7) when the rifle is holstered
## - boss bar: name in the current language, health with damage trail, phase ticks and the phase title
## - cinematic letterbox and title card (boss intro, phase changes, victory)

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
var card_len := 3.6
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

## bottom edge of the boss bar block (name, bar, phase title) in this control's coordinates, 0 when
## no bar is up; the HUD moves its top-centre toasts below it so they never cover the boss name
func top_reserved() -> float:
	if _bar_a <= 0.0:
		return 0.0
	var y0 := 64.0 + letterbox * size.y * 0.12
	return y0 + (48.0 if boss_phase_name != "" else 16.0)

func hide_boss() -> void:
	boss_frac = -1.0

func title_card(ar: String, en: String, sub: String, dur := 3.6) -> void:
	card_ar = ar
	card_en = en
	card_sub = sub
	card_t = dur
	card_len = dur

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
		# title card: the name in the current language, a thin amber rule that draws out, the other
		# language and a subtitle underneath. A soft dark band (stacked, fading rows) keeps it readable.
		var a := clampf(minf(card_t, card_len - card_t) / 0.45, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - a, 3.0)
		var c := vs * Vector2(0.5, 0.42) + Vector2(0, (1.0 - e) * 14.0)
		for i in 8:
			var hh := 120.0 + i * 16.0
			draw_rect(Rect2(0, c.y - hh * 0.5, vs.x, hh), Color(0, 0, 0, 0.09 * a))
		var main_s := card_ar if I18n.lang == "ar" else card_en
		var other := card_en.to_upper() if I18n.lang == "ar" else card_ar
		_txt(main_s, Vector2(0, c.y - 4), 58, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 6)
		var lw := 260.0 * e
		draw_rect(Rect2(c.x - lw / 2.0, c.y + 18, lw, 2), Color(UIKit.AMBER, a))
		_txt(other, Vector2(0, c.y + 50), 16, Color(1, 1, 1, 0.6 * a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 4)
		if card_sub != "":
			_txt(card_sub, Vector2(0, c.y + 80), 17, Color(UIKit.SAND, 0.95 * a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 4)
	if not hud_on:
		return
	# ---- boss bar: the name in the current language, one slim bar with a damage trail, phase ticks
	if _bar_a > 0.0:
		var bw := minf(640.0, vs.x * 0.44)
		var x0 := (vs.x - bw) / 2.0
		var y0 := 64.0 + letterbox * vs.y * 0.12
		var a := _bar_a
		var f := maxf(0.0, boss_frac)
		var nm := boss_name_ar if I18n.lang == "ar" else boss_name_en
		_txt(nm, Vector2(0, y0 - 12), 20, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 5)
		draw_rect(Rect2(x0, y0, bw, 8), Color(0, 0, 0, 0.55 * a))
		draw_rect(Rect2(x0, y0, bw * _trail, 8), Color(1.0, 0.95, 0.85, 0.6 * a))
		var col := Color("#f5b83d").lerp(Color("#ff5a4f"), clampf((boss_phase - 1) / 2.0, 0, 1))
		draw_rect(Rect2(x0, y0, bw * f, 8), Color(col, a))
		for k in [1.0 / 3.0, 2.0 / 3.0]:
			draw_rect(Rect2(x0 + bw * k - 1, y0, 2, 8), Color(0, 0, 0, 0.6 * a))
		if boss_phase_name != "":
			_txt(boss_phase_name, Vector2(0, y0 + 30), 14, Color(1, 1, 1, 0.75 * a), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 4)
	if P.in_vehicle or W == null or not W.owned():
		return
	var S: Dictionary = Game.S.ak
	var equipped: bool = P.tool == "ak47"
	# ---- ammo (bottom, reading-end side): big magazine count, "/ ∞", fire mode, a thin magazine bar.
	# Holstered, the hotbar's weapon slot already says everything, so nothing is drawn here.
	var rtl := I18n.is_rtl()
	var pw := 176.0
	var px: float = 20.0 if rtl else vs.x - pw - 20.0
	var py := vs.y - 20.0 - 70.0
	if equipped:
		draw_style_box(UIKit.sb(UIKit.GLASS, UIKit.R, 0, Color.TRANSPARENT, 0), Rect2(px, py, pw, 70))
		var mag := int(S.mag)
		var mcol := Color.WHITE if mag > 8 else (UIKit.AMBER if mag > 0 else UIKit.RED)
		_txt(str(mag), Vector2(px + 16, py + 48), 40, mcol, HORIZONTAL_ALIGNMENT_LEFT, -1, 0)
		var mw := font.get_string_size(str(mag), HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		_txt("/ ∞", Vector2(px + 22 + mw, py + 48), 18, UIKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, -1, 0)
		var mode_s := I18n.t("AUTO") if S.get("mode", "auto") == "auto" else I18n.t("SEMI")
		_txt(mode_s, Vector2(px + pw - 14, py + 26), 12, UIKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 0, 0)
		_txt("V", Vector2(px + pw - 14, py + 44), 11, Color(1, 1, 1, 0.4), HORIZONTAL_ALIGNMENT_RIGHT, 0, 0)
		draw_rect(Rect2(px + 16, py + 58, pw - 32, 3), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(px + 16, py + 58, (pw - 32) * mag / 30.0, 3), mcol)
		if W.reload_t >= 0.0:
			var k: float = clampf(W.reload_t / W.reload_len, 0, 1)
			draw_rect(Rect2(px, py - 8, pw, 3), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(px, py - 8, pw * k, 3), UIKit.GREEN_L)
			_txt(I18n.t("Reloading…"), Vector2(px, py - 16), 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, pw, 4)
		elif mag == 0:
			_txt(I18n.t("EMPTY — R to reload"), Vector2(px, py - 12), 14, UIKit.RED, HORIZONTAL_ALIGNMENT_CENTER, pw, 4)
		elif mag <= 8:
			_txt(I18n.t("Low — R to reload"), Vector2(px, py - 12), 13, UIKit.AMBER, HORIZONTAL_ALIGNMENT_CENTER, pw, 4)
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

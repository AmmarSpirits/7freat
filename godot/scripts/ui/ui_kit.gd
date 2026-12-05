class_name UIKit
## HAFRIYAT design system. One dark, quiet surface language for the HUD and every full-screen sheet:
## near-black green-tinted glass, white text in three weights of emphasis, one accent (municipal green)
## and two status colours (amber, red). No borders except focus/selection; radius 8 everywhere.
## Fonts: IBM Plex Sans Arabic (UI), Reem Kufi (logo only). All text goes through I18n.t().
##
## Type scale (px at the 1600×900 reference): DISPLAY 40 · TITLE 22 · HEAD 17 · BODY 15 · SMALL 13 · TINY 11

# --- palette (names kept from the first UI so the panels keep compiling; values are the new system)
const GREEN := Color("#16a36a")        # primary action fill
const GREEN_L := Color("#3fd68f")      # accent: progress, selected, "good" text on dark
const SAND := Color("#d9c79f")         # warm secondary text (place names, hints)
const INK := Color("#eef2f0")          # primary text (on dark surfaces)
const PAPER := Color("#111816")        # sheet background
const MUTED := Color("#93a09a")        # secondary text
const FAINT := Color(1, 1, 1, 0.38)    # tertiary text / disabled
const RED := Color("#ff6b5b")
const AMBER := Color("#f5b83d")
const GLASS := Color(0.035, 0.05, 0.045, 0.72)   # HUD surface
const LINE := Color(1, 1, 1, 0.08)
const RAISED := Color(1, 1, 1, 0.045)  # cards inside a sheet

const DISPLAY := 40
const TITLE := 22
const HEAD := 17
const BODY := 15
const SMALL := 13
const TINY := 11
const R := 8                           # corner radius

static var _theme: Theme
static var font_bold: Font
static var font_reg: Font
static var font_semi: Font

static func rtl() -> bool:
	return I18n.lang == "ar"

static func sb(bg: Color, radius := R, border := 0, bc := Color.TRANSPARENT, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = bc
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.7
	s.content_margin_bottom = pad * 0.7
	s.anti_aliasing = true
	return s

## text colour helpers for BBCode
static func hx(c: Color) -> String:
	return "#" + c.to_html(c.a < 1.0)

static func theme() -> Theme:
	if _theme:
		return _theme
	font_bold = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	font_reg = load("res://assets/fonts/IBMPlexSansArabic-Regular.ttf")
	font_semi = load("res://assets/fonts/IBMPlexSansArabic-SemiBold.ttf")
	var t := Theme.new()
	t.default_font = font_semi
	t.default_font_size = BODY
	t.set_color("font_color", "Label", INK)
	_button_styles(t, "Button", GREEN, Color.WHITE)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font("font", "Button", font_semi)
	t.set_font_size("font_size", "Button", BODY)
	t.set_stylebox("panel", "PanelContainer", sb(PAPER, R, 0, Color.TRANSPARENT, 16))
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_font("normal_font", "RichTextLabel", font_reg)
	t.set_font("bold_font", "RichTextLabel", font_bold)
	t.set_font_size("normal_font_size", "RichTextLabel", BODY)
	t.set_font_size("bold_font_size", "RichTextLabel", BODY)
	t.set_color("default_color", "RichTextLabel", INK)
	var sbb := StyleBoxFlat.new()
	sbb.bg_color = Color(1, 1, 1, 0.10)
	sbb.set_corner_radius_all(4)
	t.set_stylebox("background", "ProgressBar", sbb)
	var fill := StyleBoxFlat.new()
	fill.bg_color = GREEN_L
	fill.set_corner_radius_all(4)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_constant("separation", "HBoxContainer", 8)
	t.set_constant("separation", "VBoxContainer", 6)
	# sliders: thin track, accent fill, round grabber
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	var area := track.duplicate()
	area.bg_color = GREEN_L
	t.set_stylebox("grabber_area", "HSlider", area)
	t.set_stylebox("grabber_area_highlight", "HSlider", area)
	for k in [["grabber", Color.WHITE], ["grabber_highlight", Color.WHITE], ["grabber_disabled", MUTED]]:
		t.set_icon(k[0], "HSlider", _dot(16, k[1]))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	# thin, unobtrusive scrollbars
	var grab := sb(Color(1, 1, 1, 0.16), 3, 0, Color.TRANSPARENT, 0)
	var grab_h := sb(Color(1, 1, 1, 0.3), 3, 0, Color.TRANSPARENT, 0)
	var sc_bg := StyleBoxFlat.new()
	sc_bg.bg_color = Color.TRANSPARENT
	sc_bg.content_margin_left = 3
	sc_bg.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", sc_bg)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab_h)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab_h)
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_stylebox("panel", "TooltipPanel", sb(Color("#1c2421"), 6, 0, Color.TRANSPARENT, 8))
	_theme = t
	return t

static func _button_styles(t, type: String, bg: Color, fg: Color) -> void:
	t.set_stylebox("normal", type, sb(bg, R, 0, Color.TRANSPARENT, 16))
	t.set_stylebox("hover", type, sb(bg.lightened(0.12), R, 0, Color.TRANSPARENT, 16))
	t.set_stylebox("pressed", type, sb(bg.darkened(0.15), R, 0, Color.TRANSPARENT, 16))
	t.set_stylebox("disabled", type, sb(Color(1, 1, 1, 0.06), R, 0, Color.TRANSPARENT, 16))
	t.set_color("font_color", type, fg)
	t.set_color("font_hover_color", type, fg)
	t.set_color("font_pressed_color", type, fg)
	t.set_color("font_disabled_color", type, FAINT)

static func _dot(d: int, col: Color) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d / 2.0
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - dist, 0.0, 1.0)
			var c := Color.WHITE if dist < r - 2.5 else col
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	return ImageTexture.create_from_image(img)

static func lbl(text: String, size := 16, col := INK, bold := false, params := {}, wrap := false) -> Label:
	var l := Label.new()
	l.text = I18n.t(text, params)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if bold:
		l.add_theme_font_override("font", font_bold if font_bold else theme().default_font)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return l

## wrapping paragraph (give it a width: inside a VBox, or set custom_minimum_size)
static func para(text: String, size := 15, col := INK, params := {}) -> Label:
	var l := lbl(text, size, col, false, params, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func raw(text: String, size := 16, col := INK, bold := false) -> Label:
	var l := lbl("", size, col, bold)
	l.text = text
	return l

static func rich(bb: String, size := 15, col := INK) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", col)
	r.text = bb
	return r

## kinds: "" primary (green) · "sand" secondary (neutral fill) · "ghost" quiet (text only, fill on hover)
## · "danger" (red text) · "tab" / "tab_on" segmented choices
static func btn(text: String, cb: Callable, kind := "", disabled := false, params := {}) -> Button:
	var b := Button.new()
	b.text = I18n.t(text, params)
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size.y = 40
	var flat := func(bg: Color, hover: Color, fg: Color, pad := 16):
		b.add_theme_stylebox_override("normal", sb(bg, R, 0, Color.TRANSPARENT, pad))
		b.add_theme_stylebox_override("hover", sb(hover, R, 0, Color.TRANSPARENT, pad))
		b.add_theme_stylebox_override("pressed", sb(hover.darkened(0.1), R, 0, Color.TRANSPARENT, pad))
		b.add_theme_stylebox_override("disabled", sb(Color(bg, bg.a * 0.5), R, 0, Color.TRANSPARENT, pad))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, fg)
	match kind:
		"sand":
			flat.call(Color(1, 1, 1, 0.09), Color(1, 1, 1, 0.15), INK)
		"ghost":
			flat.call(Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.08), MUTED)
			b.add_theme_color_override("font_hover_color", INK)
		"danger":
			flat.call(Color(1, 0.42, 0.36, 0.0), Color(1, 0.42, 0.36, 0.12), RED)
		"tab":
			flat.call(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.1), MUTED, 14)
			b.add_theme_color_override("font_hover_color", INK)
			b.custom_minimum_size.y = 36
		"tab_on":
			flat.call(Color(1, 1, 1, 0.92), Color(1, 1, 1, 0.92), Color("#101614"), 14)
			b.custom_minimum_size.y = 36
	b.pressed.connect(func():
		Sfx.play("click", null, 0.35)
		cb.call())
	return b

static func hb(children: Array = [], sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	for c in children:
		h.add_child(c)
	return h

static func vb(children: Array = [], sep := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	for c in children:
		v.add_child(c)
	return v

static func card(children: Array = [], bg := RAISED) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(bg, R, 0, Color.TRANSPARENT, 16))
	p.add_child(vb(children, 10))
	return p

static func glass(child: Control, radius := R, pad := 12, bg := GLASS) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(bg, radius, 0, Color.TRANSPARENT, pad))
	p.add_child(child)
	return p

## small all-caps section label used above groups in sheets
static func section(text: String) -> Label:
	var l := lbl(text, SMALL, MUTED, true)
	return l

## keycap: the key name in a small rounded box (for prompts and hints)
static func key_bb(k: String) -> String:
	return "[bgcolor=#ffffff26][color=#ffffff][b] %s [/b][/color][/bgcolor]" % k

static func icon_rect(id: String, size := 28) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Items.icon(id)
	t.custom_minimum_size = Vector2(size, size)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return t

static func swatch(c: Color, size := 14) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.custom_minimum_size = Vector2(size, size)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r

static func bar(v: float, col: Color, w := 160.0, h := 10.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.min_value = 0
	p.max_value = 100
	p.value = v
	p.custom_minimum_size = Vector2(w, h)
	var f := StyleBoxFlat.new()
	f.bg_color = col
	f.set_corner_radius_all(int(h / 2))
	p.add_theme_stylebox_override("fill", f)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.12)
	bg.set_corner_radius_all(int(h / 2))
	p.add_theme_stylebox_override("background", bg)
	return p

static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

## anchor a control to a screen corner/edge. h: "start" | "end" | "center"; v: "top" | "bottom" | "center".
## "start" is the reading-start side: left in English, right in Arabic (RTL).
static func place(c: Control, h: String, v: String, mx := 16.0, my := 16.0) -> void:
	# Godot mirrors horizontal anchors of RTL controls itself, so "start" is simply the left anchor here
	var left := h == "start"
	if h == "center":
		c.anchor_left = 0.5
		c.anchor_right = 0.5
		c.grow_horizontal = Control.GROW_DIRECTION_BOTH
		c.offset_left = 0
		c.offset_right = 0
	elif left:
		c.anchor_left = 0
		c.anchor_right = 0
		c.grow_horizontal = Control.GROW_DIRECTION_END
		c.offset_left = mx
		c.offset_right = mx
	else:
		c.anchor_left = 1
		c.anchor_right = 1
		c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		c.offset_left = -mx
		c.offset_right = -mx
	match v:
		"top":
			c.anchor_top = 0
			c.anchor_bottom = 0
			c.grow_vertical = Control.GROW_DIRECTION_END
			c.offset_top = my
			c.offset_bottom = my
		"bottom":
			c.anchor_top = 1
			c.anchor_bottom = 1
			c.grow_vertical = Control.GROW_DIRECTION_BEGIN
			c.offset_top = -my
			c.offset_bottom = -my
		_:
			c.anchor_top = 0.5
			c.anchor_bottom = 0.5
			c.grow_vertical = Control.GROW_DIRECTION_BOTH
			c.offset_top = my
			c.offset_bottom = my

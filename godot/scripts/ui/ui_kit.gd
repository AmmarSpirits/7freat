class_name UIKit
## Shared look for HAFRIYAT's interface (municipal green + sand palette, IBM Plex Sans Arabic) and
## small factory helpers so panels can be built in code. All text goes through I18n.t().

const GREEN := Color("#0f7a4a")
const GREEN_L := Color("#2fbf7a")
const SAND := Color("#e9d8b4")
const INK := Color("#14201b")
const PAPER := Color("#f7f3ea")
const MUTED := Color("#6b736e")
const RED := Color("#d23a2a")
const AMBER := Color("#f2b01e")
const GLASS := Color(0.05, 0.09, 0.08, 0.78)

static var _theme: Theme
static var font_bold: Font
static var font_reg: Font
static var font_semi: Font

static func rtl() -> bool:
	return I18n.lang == "ar"

static func sb(bg: Color, radius := 10, border := 0, bc := Color.TRANSPARENT, pad := 10) -> StyleBoxFlat:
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

static func theme() -> Theme:
	if _theme:
		return _theme
	font_bold = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	font_reg = load("res://assets/fonts/IBMPlexSansArabic-Regular.ttf")
	font_semi = load("res://assets/fonts/IBMPlexSansArabic-SemiBold.ttf")
	var t := Theme.new()
	t.default_font = font_semi
	t.default_font_size = 16
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_stylebox("normal", "Button", sb(GREEN, 9, 0, Color.TRANSPARENT, 14))
	t.set_stylebox("hover", "Button", sb(GREEN.lightened(0.15), 9, 0, Color.TRANSPARENT, 14))
	t.set_stylebox("pressed", "Button", sb(GREEN.darkened(0.2), 9, 0, Color.TRANSPARENT, 14))
	t.set_stylebox("disabled", "Button", sb(Color("#b9bdb9"), 9, 0, Color.TRANSPARENT, 14))
	t.set_stylebox("focus", "Button", sb(Color.TRANSPARENT, 9, 2, GREEN_L, 14))
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color("#eef0ee"))
	t.set_font("font", "Button", font_bold)
	t.set_font_size("font_size", "Button", 15)
	t.set_stylebox("panel", "PanelContainer", sb(PAPER, 14, 0, Color.TRANSPARENT, 16))
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_font("normal_font", "RichTextLabel", font_reg)
	t.set_font("bold_font", "RichTextLabel", font_bold)
	t.set_font_size("normal_font_size", "RichTextLabel", 15)
	t.set_font_size("bold_font_size", "RichTextLabel", 15)
	t.set_color("default_color", "RichTextLabel", INK)
	var sbb := StyleBoxFlat.new()
	sbb.bg_color = Color(0, 0, 0, 0.18)
	sbb.set_corner_radius_all(5)
	t.set_stylebox("background", "ProgressBar", sbb)
	var fill := StyleBoxFlat.new()
	fill.bg_color = GREEN_L
	fill.set_corner_radius_all(5)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_constant("separation", "HBoxContainer", 8)
	t.set_constant("separation", "VBoxContainer", 6)
	# sliders: a visible track, green filled part and a round grabber (the track had no height before)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.16)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	var area := track.duplicate()
	area.bg_color = GREEN_L
	t.set_stylebox("grabber_area", "HSlider", area)
	t.set_stylebox("grabber_area_highlight", "HSlider", area)
	for k in [["grabber", GREEN], ["grabber_highlight", GREEN_L], ["grabber_disabled", MUTED]]:
		t.set_icon(k[0], "HSlider", _dot(18, k[1]))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	_theme = t
	return t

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

static func btn(text: String, cb: Callable, kind := "", disabled := false, params := {}) -> Button:
	var b := Button.new()
	b.text = I18n.t(text, params)
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	match kind:
		"sand":
			b.add_theme_stylebox_override("normal", sb(SAND, 9, 0, Color.TRANSPARENT, 14))
			b.add_theme_stylebox_override("hover", sb(SAND.lightened(0.2), 9, 0, Color.TRANSPARENT, 14))
			b.add_theme_color_override("font_color", INK)
			b.add_theme_color_override("font_hover_color", INK)
		"ghost":
			b.add_theme_stylebox_override("normal", sb(Color.TRANSPARENT, 9, 2, Color("#c9cec9"), 14))
			b.add_theme_stylebox_override("hover", sb(Color(0, 0, 0, 0.05), 9, 2, Color("#9aa39d"), 14))
			b.add_theme_color_override("font_color", INK)
			b.add_theme_color_override("font_hover_color", INK)
		"danger":
			b.add_theme_stylebox_override("normal", sb(Color.TRANSPARENT, 9, 2, RED, 14))
			b.add_theme_stylebox_override("hover", sb(Color(0.8, 0.2, 0.1, 0.08), 9, 2, RED, 14))
			b.add_theme_color_override("font_color", RED)
			b.add_theme_color_override("font_hover_color", RED)
		"tab":
			b.add_theme_stylebox_override("normal", sb(Color(0, 0, 0, 0.06), 20, 0, Color.TRANSPARENT, 14))
			b.add_theme_color_override("font_color", INK)
			b.add_theme_color_override("font_hover_color", GREEN)
		"tab_on":
			b.add_theme_stylebox_override("normal", sb(INK, 20, 0, Color.TRANSPARENT, 14))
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

static func card(children: Array = [], bg := Color.WHITE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(bg, 12, 1, Color("#e4e0d6"), 14))
	p.add_child(vb(children, 8))
	return p

static func glass(child: Control, radius := 12, pad := 12, bg := GLASS) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(bg, radius, 1, Color(1, 1, 1, 0.08), pad))
	p.add_child(child)
	return p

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

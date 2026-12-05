extends CanvasLayer
## Boot loading screen. main.gd shows it before building Al Rimal and calls progress() between build
## stages (the city build yields a frame after each one so this can draw); finish() fades it out once the
## title screen is ready underneath. Same backdrop colour as the engine boot splash, so the hand-over from
## the splash is seamless: the wordmark simply appears, then a thin bar fills.

const BG := Color(0.055, 0.086, 0.078)

var root: Control
var bar: ProgressBar
var stage: Label
var _shot := false

func _ready() -> void:
	layer = 120
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UIKit.theme()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.layout_direction = Control.LAYOUT_DIRECTION_RTL if UIKit.rtl() else Control.LAYOUT_DIRECTION_LTR
	add_child(root)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = BG
	root.add_child(bg)
	var logo := UIKit.raw("حفريات", 84, Color.WHITE, true)
	logo.add_theme_font_override("font", load("res://assets/fonts/ReemKufi.ttf"))
	var sub := UIKit.raw("H A F R I Y A T", UIKit.SMALL, UIKit.SAND, true)
	bar = UIKit.bar(0, UIKit.GREEN_L, 300, 4)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 28)
	stage = UIKit.lbl("Loading Al Rimal…", UIKit.SMALL, UIKit.MUTED)
	var col := UIKit.vb([logo, sub, gap, bar, stage], 10)
	for c in col.get_children():
		c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if c is Label:
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(col)
	UIKit.place(col, "center", "center", 0, 0)

## k in 0..1; text is an English key (translated here)
func progress(k: float, text := "") -> void:
	bar.value = clampf(k, 0.0, 1.0) * 100.0
	if text != "":
		stage.text = I18n.t(text)
	# test runs with --shots capture the screen once, mid-build
	if Game.autotest and k >= 0.5 and not _shot:
		_shot = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shots=") and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(a.substr(8).path_join("00_loading.png"))

func finish(instant := false) -> void:
	bar.value = 100.0
	if instant:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_interval(0.12)
	tw.tween_property(root, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(queue_free)

class_name EndingScreen
extends RefCounted
## The end of Story Mode (after Cinematic Three): a full-screen card over the darkened scene. The story is
## complete; return to the main menu, or keep playing the open career. Story missions can be replayed from
## the Story tab. Buttons: EndingMenu, EndingContinue (autotest presses them).

static func build(story) -> Control:
	var layer := Control.new()
	layer.name = "EndingScreen"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.012, 0.02, 0.018, 0.96)
	layer.add_child(bg)
	# a thin warm horizon line, like dawn over the city
	var glow := ColorRect.new()
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; void fragment(){ float d = abs(UV.y - 0.78); COLOR = vec4(0.95, 0.62, 0.22, 0.16 * exp(-d * 28.0) + 0.05 * exp(-d * 4.0)); }"
	sm.shader = sh
	glow.material = sm
	layer.add_child(glow)
	var logo := UIKit.raw("حفريات", 96, Color.WHITE, true)
	logo.add_theme_font_override("font", load("res://assets/fonts/ReemKufi.ttf"))
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := UIKit.raw("H A F R I Y A T", UIKit.SMALL, UIKit.SAND, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var head := UIKit.lbl("The main story is complete", 34, Color.WHITE, true)
	head.name = "EndingTitle"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var l1 := UIKit.lbl("The engineer of Unit 07 saved the city — and twelve schoolchildren.", 18, Color(1, 1, 1, 0.85), false, {}, true)
	var l2 := UIKit.lbl("Thank you for playing the story of Hafriyat.", 18, UIKit.SAND, false, {}, true)
	var l3 := UIKit.lbl("Replay any story mission from the Story tab.", UIKit.SMALL, Color(1, 1, 1, 0.5), false, {}, true)
	for l in [l1, l2, l3]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(620, 0)
	var menu := UIKit.btn("Return to main menu", func(): story.ending_to_menu())
	menu.name = "EndingMenu"
	menu.custom_minimum_size = Vector2(300, 52)
	var cont := UIKit.btn("Keep playing", func(): story.ending_keep_playing(), "sand")
	cont.name = "EndingContinue"
	cont.custom_minimum_size = Vector2(300, 52)
	var btns := UIKit.hb([menu, cont], 14)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 30)
	var col := UIKit.vb([logo, sub, gap, head, l1, l2, gap2, btns, l3], 12)
	col.custom_minimum_size = Vector2(660, 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	layer.add_child(col)
	UIKit.place(col, "center", "center", 0, 0)
	# fades in
	layer.modulate.a = 0.0
	layer.create_tween().tween_property(layer, "modulate:a", 1.0, 1.6)
	return layer

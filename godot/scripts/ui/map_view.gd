class_name MapView
extends Control
## Draws the city map: "mini" = heading-up minimap following the player, "big" = north-up city map
## (click a report pin to read it, click anywhere else to set a GPS waypoint).

signal clicked(world: Vector2)

const EXT := 240.0
const BLOCK_COL := {"residential": Color("#e7d6b5"), "commercial": Color("#c9d3dc"), "landmark": Color("#b8c6d4"), "shops": Color("#ecc9a0"), "fuel": Color("#cfe3d2"), "dining": Color("#f0d2c0"),
	"mosque": Color("#e8e0c8"), "park": Color("#9cc58f"), "depot": Color("#8fc4a6"), "hq": Color("#a6d4bb"), "construction": Color("#d8b98a"), "lotA": Color("#d8b98a"), "lotB": Color("#d8b98a")}
const CARD := {"N": ["N", "ش"], "E": ["E", "ق"], "S": ["S", "ج"], "W": ["W", "غ"]}

var mode := "mini"
var font: Font
var _center := Vector2.ZERO
var _scale := 1.0
var _rot := 0.0

func _ready() -> void:
	font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP if mode == "big" else Control.MOUSE_FILTER_IGNORE

func _process(_dt: float) -> void:
	if is_visible_in_tree():
		queue_redraw()

func me() -> Vector3:
	var P = Game.player
	return Game.truck.global_position if P.in_vehicle else P.global_position

func w2m(x: float, z: float) -> Vector2:
	var d := Vector2(x, z) - _center
	return size / 2 + d.rotated(_rot) * _scale

func m2w(p: Vector2) -> Vector2:
	return _center + ((p - size / 2) / _scale).rotated(-_rot)

func _rect(x0: float, z0: float, x1: float, z1: float, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array([w2m(x0, z0), w2m(x1, z0), w2m(x1, z1), w2m(x0, z1)]), c)

func _text(t: String, p: Vector2, sz: int, col := Color.WHITE, outline := Color(0.08, 0.1, 0.1, 0.95)) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var at := p + Vector2(-w / 2, sz * 0.35)
	draw_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 4, outline)
	draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

func _pin(p: Vector2, col: Color, s := 1.0) -> void:
	draw_circle(p + Vector2(0, -10 * s), 7 * s, Color.WHITE)
	draw_circle(p + Vector2(0, -10 * s), 5.5 * s, col)
	draw_colored_polygon(PackedVector2Array([p, p + Vector2(-5, -8) * s, p + Vector2(5, -8) * s]), col)

func _draw() -> void:
	var W = Game.world
	if W == null or Game.player == null:
		return
	var P = Game.player
	var T = Game.truck
	var m3 := me()
	if mode == "mini":
		_center = Vector2(m3.x, m3.z)
		_scale = 1.0 if P.in_vehicle else 1.6
		var cy: float = Game.cam.yaw
		# heading-up: the camera's forward (-sin yaw, -cos yaw) points up on the map
		_rot = -PI / 2 - atan2(-cos(cy), -sin(cy))
	else:
		_center = Vector2.ZERO
		_scale = minf(size.x, size.y) / (EXT * 2)
		_rot = 0.0
	var r := 10.0 if mode == "mini" else 12.0
	draw_rect(Rect2(Vector2.ZERO, size), Color("#d9c49a"))
	# outskirts / dunes
	_rect(-W.HALF - 30, -W.HALF - 30, W.HALF + 30, W.HALF + 30, Color("#e3cfa3"))
	for b in W.blocks:
		_rect(b.cx - 28, b.cz - 28, b.cx + 28, b.cz + 28, BLOCK_COL.get(b.type, Color("#e7d6b5")))
	var half: float = W.RW / 2
	for k in W.N + 1:
		var ring: bool = k == 0 or k == W.N
		var rc := Color("#4a4f55") if ring else Color("#6c7177")
		_rect(-W.HALF - 30, W.R[k] - half, W.HALF + 30, W.R[k] + half, rc)
		_rect(W.R[k] - half, -W.HALF - 30, W.R[k] + half, W.HALF + 30, rc)
	# sites
	for s in W.sites:
		if s.open:
			_rect(s.x - s.hx, s.z - s.hz, s.x + s.hx, s.z + s.hz, Color("#5b3a22"))
	# depot
	var dp: Vector3 = W.depot
	var dpm := w2m(dp.x, dp.z)
	draw_rect(Rect2(dpm - Vector2(9, 9), Vector2(18, 18)), UIKit.GREEN)
	_text("م" if I18n.lang == "ar" else "D", dpm, 13)
	# route
	var hud = Game.hud
	var tgt = hud.nav_target() if hud else null
	if tgt != null:
		var route: Array = hud.route(m3, tgt)
		var pts := PackedVector2Array()
		for p in route:
			pts.append(w2m(p.x, p.y))
		if pts.size() > 1:
			draw_polyline(pts, Color.WHITE, 7.0 if mode == "big" else 6.0, true)
			draw_polyline(pts, Color("#1e7bff"), 4.0 if mode == "big" else 3.5, true)
	# pending reports
	if Game.missions:
		for rp in Game.missions.pending:
			var col := Color(Missions.PRI[rp.pri][2])
			_pin(w2m(rp.site.x, rp.site.z), col, 1.2 if mode == "big" else 0.9)
		var a = Game.missions.active
		if a != null:
			var p := w2m(a.site.x, a.site.z)
			var k := fmod(Game.time * 1.2, 1.0)
			draw_arc(p, 8 + k * 16, 0, TAU, 32, Color(0.18, 0.75, 0.48, 1 - k), 3)
			_pin(p, UIKit.GREEN_L, 1.3)
	if tgt != null and tgt.get("kind", "") == "wp":
		_pin(w2m(tgt.x, tgt.z), Color("#1e7bff"), 1.2)
	# street names (big map)
	if mode == "big":
		for i in W.N + 1:
			var hp := w2m(W.R[1 + (i % 3)] + W.P / 2, W.R[i])
			_text(I18n.t(W.H_NAMES[i]), hp, 14)
		for i in W.N + 1:
			var vp := w2m(W.R[i], W.R[1 + ((i + 1) % 3)] + W.P / 2)
			draw_set_transform(vp, -PI / 2)
			_text(I18n.t(W.V_NAMES[i]), Vector2.ZERO, 14)
			draw_set_transform(Vector2.ZERO)
	# truck
	var tp: Vector3 = T.global_position
	var tm := w2m(tp.x, tp.z)
	var tfw := Vector2(sin(T.yaw), cos(T.yaw)).rotated(_rot)
	draw_set_transform(tm, tfw.angle() + PI / 2)
	var ts := 1.6 if mode == "big" else 1.0
	draw_rect(Rect2(Vector2(-4, -8) * ts, Vector2(8, 16) * ts), Color.WHITE)
	draw_rect(Rect2(Vector2(-4, -8) * ts, Vector2(8, 16) * ts), UIKit.GREEN, false, 2)
	draw_rect(Rect2(Vector2(-4, -8) * ts, Vector2(8, 5) * ts), UIKit.GREEN)
	draw_set_transform(Vector2.ZERO)
	# player
	if not P.in_vehicle:
		var pm := w2m(P.global_position.x, P.global_position.z)
		var hy: float = P.yaw
		var fw := Vector2(sin(hy), cos(hy)).rotated(_rot)
		var a0 := fw.angle()
		var cone := PackedVector2Array([pm])
		for i in 9:
			cone.append(pm + Vector2.from_angle(a0 - 0.5 + i * 0.125) * 40)
		draw_colored_polygon(cone, Color(1, 1, 1, 0.18))
		var rt := fw.orthogonal()
		draw_colored_polygon(PackedVector2Array([pm + fw * 10, pm - fw * 6 + rt * 7, pm - fw * 3, pm - fw * 6 - rt * 7]), Color("#ff7a1a"))
		draw_polyline(PackedVector2Array([pm + fw * 10, pm - fw * 6 + rt * 7, pm - fw * 3, pm - fw * 6 - rt * 7, pm + fw * 10]), Color.WHITE, 1.5, true)
	# compass letters
	var ar := 1 if I18n.lang == "ar" else 0
	if mode == "mini":
		var rad := minf(size.x, size.y) / 2 - r
		for key in CARD:
			var dir: Vector2 = {"N": Vector2(0, -1), "S": Vector2(0, 1), "E": Vector2(1, 0), "W": Vector2(-1, 0)}[key]
			var p := size / 2 + dir.rotated(_rot) * rad
			draw_circle(p, 9, Color(0.05, 0.09, 0.08, 0.85))
			_text(CARD[key][ar], p, 12 if key == "N" else 10, Color("#ff5a46") if key == "N" else UIKit.SAND)
	else:
		var np := Vector2(size.x - 34, 34)
		draw_circle(np, 20, Color(0.05, 0.09, 0.08, 0.8))
		draw_colored_polygon(PackedVector2Array([np + Vector2(0, -16), np + Vector2(8, 0), np + Vector2(-8, 0)]), Color("#ff5a46"))
		_text(CARD.N[ar], np + Vector2(0, 9), 13)

func _gui_input(e: InputEvent) -> void:
	if mode == "big" and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(m2w(e.position))
		accept_event()

class_name DeliveryVan
extends Node3D
## Shawayat Al Khaleej's delivery van (the grill on the high street, see Brands.shawaya): the game's van
## body in the shop's livery: white, a charcoal skirt with the flame-orange stripe, the Kufi wordmark
## on both sides and the back, a roof sign, working headlights and tail lights.
## Driven along a polyline by the cinematic / chase: drive(path, speed); `v` eases to `speed`.

const CHAR := Color("#2b2522")
const FLAME := Color("#f07a14")
const CREAM := Color("#ffd9a0")

var body: AnimatableBody3D
var path: Array = []        # Array[Vector3]
var seg := 0
var v := 0.0
var speed := 0.0
var accel := 6.0
var yaw := 0.0
var lights: Array = []

static func make(parent: Node, at: Vector3, face: float) -> DeliveryVan:
	var d := DeliveryVan.new()
	d.name = "ShawayaVan"
	parent.add_child(d)
	d.global_position = at
	d.yaw = face
	d.rotation.y = face
	return d

func _ready() -> void:
	body = CarModel.make(Color("#f6f5f1"), "van")
	add_child(body)
	var S: Dictionary = CarModel.SPEC.van
	var hw: float = S.hw + 0.012
	var M := StandardMaterial3D.new()
	M.albedo_color = CHAR
	M.roughness = 0.45
	var O := StandardMaterial3D.new()
	O.albedo_color = FLAME
	O.emission_enabled = true
	O.emission = FLAME
	O.emission_energy_multiplier = 0.25
	O.roughness = 0.4
	for side in [-1.0, 1.0]:
		# charcoal skirt and the flame stripe along the load box
		var sk := MeshInstance3D.new()
		sk.mesh = U.box(0.012, 0.34, 3.6)
		sk.material_override = M
		sk.position = Vector3(side * hw, 0.72, -0.55)
		add_child(sk)
		var st := MeshInstance3D.new()
		st.mesh = U.box(0.014, 0.06, 3.6)
		st.material_override = O
		st.position = Vector3(side * (hw + 0.002), 0.92, -0.55)
		add_child(st)
		var ry: float = PI / 2 * side
		_text("شواية الخليج", Vector3(side * (hw + 0.006), 1.52, -0.6), ry, 0.42, CHAR, "kufi")
		_text("SHAWAYAT AL KHALEEJ", Vector3(side * (hw + 0.006), 1.18, -0.6), ry, 0.13, FLAME, "ar")
		_text("توصيل سريع · FAST DELIVERY", Vector3(side * (hw + 0.006), 1.04, -0.6), ry, 0.085, CHAR, "ar")
	# back doors
	_text("شواية الخليج", Vector3(0, 1.62, -2.515), PI, 0.3, CHAR, "kufi")
	_text("SHAWAYAT AL KHALEEJ", Vector3(0, 1.38, -2.515), PI, 0.1, FLAME, "ar")
	# roof sign: a lit box with the name both ways
	var roof := MeshInstance3D.new()
	roof.mesh = U.box(0.22, 0.34, 1.5)
	roof.material_override = M
	roof.position = Vector3(0, 2.27, -0.7)
	add_child(roof)
	for side in [-1.0, 1.0]:
		_text("شواية الخليج", Vector3(side * 0.115, 2.28, -0.7), PI / 2 * side, 0.22, CREAM, "kufi", true)
	# headlights (the van's lamps are shared emissive materials; these light the road)
	for x in [-0.6, 0.6]:
		var l := SpotLight3D.new()
		l.light_color = Color("#fff4dc")
		l.light_energy = 2.2
		l.spot_range = 26.0
		l.spot_angle = 32.0
		l.shadow_enabled = false
		l.position = Vector3(x, 0.8, 2.45)
		l.rotation.x = -0.08
		add_child(l)
		l.rotation.y = PI       # SpotLight3D shines down -z; the van's front is +z
		lights.append(l)
	var tail: StandardMaterial3D = body.get_meta("tail")
	tail.emission_energy_multiplier = 2.0

func _text(t: String, p: Vector3, ry: float, h: float, col: Color, font: String, glow := false) -> void:
	var l := Label3D.new()
	l.text = t
	l.font = load("res://assets/fonts/ReemKufi.ttf") if font == "kufi" else load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	l.font_size = 96
	l.pixel_size = h / 96.0
	l.modulate = col
	l.outline_size = 0
	l.double_sided = false
	l.shaded = not glow
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.position = p
	l.rotation.y = ry
	add_child(l)

func drive(pts: Array, spd: float) -> void:
	path = pts
	seg = 0
	speed = spd

func at_end() -> bool:
	return path.is_empty() or seg >= path.size()

func _process(dt: float) -> void:
	if path.is_empty() or seg >= path.size():
		v = move_toward(v, 0.0, dt * 8.0)
		return
	v = move_toward(v, speed, dt * accel)
	var p: Vector3 = path[seg]
	var to := Vector3(p.x - global_position.x, 0, p.z - global_position.z)
	var d := to.length()
	var step := v * dt
	if d <= step or d < 0.05:
		global_position = Vector3(p.x, global_position.y, p.z)
		seg += 1
	else:
		var want := atan2(to.x, to.z)
		yaw += clampf(U.ang_diff(yaw, want), -dt * 2.5, dt * 2.5)
		global_position += Vector3(sin(yaw), 0, cos(yaw)) * step
	rotation.y = yaw
	CarModel.spin_wheels(body, step)
	var tail: StandardMaterial3D = body.get_meta("tail")
	tail.emission_energy_multiplier = 4.0 if v < speed - 0.5 else 1.6

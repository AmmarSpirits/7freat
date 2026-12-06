class_name DeliveryVan
extends Node3D
## Shwaiat Al-Khalij's (شواية الخليج) delivery van, in the restaurant's real identity: a white van with the
## round badge (the indigo ring, the Gulf over a charcoal kettle grill, "since 1990"), the indigo Arabic
## name in Kufi lettering, the Latin "Shwaiat Al-Khalij" serif name and an indigo sill band, wrapped on both
## sides, the rear doors and the bonnet as decals (projected onto the body like a printed vinyl wrap), and
## a lit roof sign. Artwork: tools/gen_story_art.py (assets/story/shawaya_*.png).
## Driven along a polyline by the cinematic / chase: drive(path, speed); `v` eases to `speed`.

const INDIGO := Color("#2c2385")

var body: AnimatableBody3D
var path: Array = []        # Array[Vector3]
var seg := 0
var v := 0.0
var speed := 0.0
var accel := 6.0
var yaw := 0.0
var lights: Array = []
var stop_at = null          # Vector3: brake to a halt here (the cinematic's pause), then wait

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
	var hw: float = S.hw
	var side_tex: Texture2D = load("res://assets/story/shawaya_side.png")
	var rear_tex: Texture2D = load("res://assets/story/shawaya_rear.png")
	var logo: Texture2D = load("res://assets/story/shawaya_logo.png")
	# the side wraps: above the wheel arches, from the cab door back to the tail (3.2 m x 1.0 m).
	# Decals project along their -Y; X runs left to right as the reader sees it, Z down the image.
	var wrap_w := 3.2
	var wrap_h := wrap_w * float(side_tex.get_height()) / float(side_tex.get_width())
	var wrap_c := Vector3(0, 0.86 + wrap_h / 2, -0.73)
	_decal(side_tex, Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0)), Vector3(hw, wrap_c.y, wrap_c.z), Vector2(wrap_w, wrap_h))
	_decal(side_tex, Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0)), Vector3(-hw, wrap_c.y, wrap_c.z), Vector2(wrap_w, wrap_h))
	# rear doors, and the badge on the bonnet (read from in front)
	_decal(rear_tex, Basis(Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0)), Vector3(0, 1.3, -2.5), Vector2(1.3, 1.3))
	_decal(logo, Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)), Vector3(0, 1.1, 2.13), Vector2(0.5, 0.5), 0.4)
	# the roof sign: a lit box with the shopfront panel on both sides
	var roof := MeshInstance3D.new()
	roof.mesh = U.box(0.16, 0.3, 1.66)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = INDIGO
	rm.roughness = 0.4
	roof.material_override = rm
	roof.position = Vector3(0, 2.25, -0.7)
	add_child(roof)
	var face_tex: Texture2D = load("res://assets/story/shawaya_fascia.png")
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = face_tex
	fm.emission_enabled = true
	fm.emission_texture = face_tex
	fm.emission_energy_multiplier = 0.55
	fm.roughness = 0.3
	for sd in [-1.0, 1.0]:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.6, 1.6 * float(face_tex.get_height()) / float(face_tex.get_width()))
		q.mesh = qm
		q.material_override = fm
		q.position = Vector3(sd * 0.083, 2.25, -0.7)
		q.rotation.y = sd * PI / 2
		add_child(q)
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

func _decal(tex: Texture2D, b: Basis, at: Vector3, size: Vector2, depth := 0.3) -> Decal:
	var d := Decal.new()
	d.texture_albedo = tex
	d.size = Vector3(size.x, depth, size.y)
	d.upper_fade = 0.0
	d.lower_fade = 0.0
	d.normal_fade = 0.35        # only the faces looking out of the panel take the print
	d.transform = Transform3D(b, at)
	d.cull_mask = 1
	add_child(d)
	return d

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
	var want := speed
	if stop_at != null:
		var rem := Vector2(stop_at.x - global_position.x, stop_at.z - global_position.z).length()
		want = minf(speed, sqrt(maxf(0.0, 2.0 * 9.0 * rem)))
		if rem < 0.3:
			want = 0.0
	v = move_toward(v, want, dt * (accel if want > v else 14.0))
	if v < 0.01 and stop_at != null:
		CarModel.spin_wheels(body, 0.0)
		return
	var p: Vector3 = path[seg]
	var to := Vector3(p.x - global_position.x, 0, p.z - global_position.z)
	var d := to.length()
	var step := v * dt
	if d <= step or d < 0.05:
		global_position = Vector3(p.x, global_position.y, p.z)
		seg += 1
	else:
		var want_yaw := atan2(to.x, to.z)
		yaw += clampf(U.ang_diff(yaw, want_yaw), -dt * 2.5, dt * 2.5)
		global_position += Vector3(sin(yaw), 0, cos(yaw)) * step
	rotation.y = yaw
	CarModel.spin_wheels(body, step)
	var tail: StandardMaterial3D = body.get_meta("tail")
	tail.emission_energy_multiplier = 4.0 if v < want - 0.5 else 1.6

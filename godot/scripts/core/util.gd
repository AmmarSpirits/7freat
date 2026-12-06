class_name U
## Small math / formatting helpers shared by every system (port of G.U from the web version).

## Set a light's brightness and hide it at zero. Godot keeps a visible light in the clustered light lists,
## and renders its shadow map every frame, even when its energy is 0: dark headlamps, work lights and
## street-lamp pools by day were costing shadow passes for nothing.
static func light_e(l: Light3D, e: float) -> void:
	l.light_energy = e
	l.visible = e > 0.0

static func clampf2(v: float, a: float, b: float) -> float:
	return a if v < a else (b if v > b else v)

static func rand(a: float, b: float) -> float:
	return a + randf() * (b - a)

static func randi_range2(a: int, b: int) -> int:
	return a + randi() % (b - a + 1)

static func pick(arr: Array):
	return arr[randi() % arr.size()]

## frame-rate independent exponential approach
static func damp(a: float, b: float, l: float, dt: float) -> float:
	return a + (b - a) * (1.0 - exp(-l * dt))

static func ang_diff(a: float, b: float) -> float:
	var d := fmod(b - a, TAU)
	if d > PI:
		d -= TAU
	if d < -PI:
		d += TAU
	return d

static func dist2(ax: float, az: float, bx: float, bz: float) -> float:
	return Vector2(ax - bx, az - bz).length()

static func clock(minutes: float) -> String:
	var m := posmod(int(floor(minutes)), 1440)
	return "%02d:%02d" % [m / 60, m % 60]

static func thousands(v: float) -> String:
	var n := str(int(round(abs(v))))
	var out := ""
	var c := 0
	for i in range(n.length() - 1, -1, -1):
		out = n[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if v < 0 else "") + out

static func money(v: float) -> String:
	if I18n.lang == "ar":
		return thousands(v) + " ر.س"
	return "SAR " + thousands(v)

static func mmss(s: float) -> String:
	var t := int(max(0, round(s)))
	return "%d:%02d" % [t / 60, t % 60]

## Seeded LCG so the city layout is identical on every run (same as the web version's U.seeded).
class Seeded:
	var s: int
	func _init(seed_v: int) -> void:
		s = seed_v % 2147483647
		if s <= 0:
			s = 1
	func next() -> float:
		s = (s * 16807) % 2147483647
		return float(s - 1) / 2147483646.0
	func rr(a: float, b: float) -> float:
		return a + next() * (b - a)

## Standard material shortcut
static func mat(col: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

static func unlit(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

static func emissive(col: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

static func mesh_node(mesh: Mesh, material: Material, pos := Vector3.ZERO, parent: Node = null, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if material:
		mi.material_override = material
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent:
		parent.add_child(mi)
	return mi

static func box(w: float, h: float, d: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(w, h, d)
	return b

static func cyl(rt: float, rb: float, h: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func sphere(r: float, seg := 16, rings := 10, hemi := false) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * (1.0 if hemi else 2.0)
	s.is_hemisphere = hemi
	s.radial_segments = seg
	s.rings = rings
	return s

static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 14
	c.rings = 6
	return c

static func tex(name: String) -> Texture2D:
	return load("res://assets/textures/%s.png" % name)

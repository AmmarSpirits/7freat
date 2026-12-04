class_name ToolModels
## 3D models for hand tools (grip at the origin, hanging along -Y like a tool held in a lowered hand)
## and small world props (cone, barrier, material bag).

static var _mats := {}

static func m(key: String, col: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	if not _mats.has(key):
		_mats[key] = U.mat(col, rough, metal)
	return _mats[key]

static func wood() -> StandardMaterial3D: return m("wood", Color("#9a6b3c"), 0.8)
static func steel() -> StandardMaterial3D: return m("steel", Color("#9aa1a8"), 0.3, 0.85)
static func dark() -> StandardMaterial3D: return m("dark", Color("#26282b"), 0.6)
static func yellow() -> StandardMaterial3D: return m("yellow", Color("#f2b01e"), 0.45)
static func orange() -> StandardMaterial3D: return m("orange", Color("#ff6a13"), 0.5)
static func red() -> StandardMaterial3D: return m("red", Color("#c8261d"), 0.45)
static func blue() -> StandardMaterial3D: return m("blue", Color("#1f63b5"), 0.45)

static func _p(g: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := U.mesh_node(mesh, mat, pos, g)
	mi.rotation = rot
	return mi

static func model(id: String) -> Node3D:
	var g := Node3D.new()
	g.name = "Tool_" + id
	match id:
		"shovel":
			_p(g, U.cyl(0.022, 0.022, 1.2, 8), wood(), Vector3(0, -0.35, 0))
			_p(g, U.box(0.16, 0.05, 0.05), dark(), Vector3(0, 0.25, 0))
			_p(g, U.cyl(0.03, 0.03, 0.14, 8), dark(), Vector3(0, -0.92, 0))
			var blade := _p(g, U.box(0.26, 0.34, 0.025), steel(), Vector3(0, -1.08, 0.02), Vector3(0.2, 0, 0))
			blade.name = "Blade"
		"pickaxe":
			_p(g, U.cyl(0.026, 0.03, 0.9, 8), wood(), Vector3(0, -0.25, 0))
			_p(g, U.box(0.62, 0.07, 0.07), steel(), Vector3(0, -0.68, 0))
			_p(g, U.cyl(0.001, 0.04, 0.22, 6), steel(), Vector3(0.41, -0.68, 0), Vector3(0, 0, -PI / 2))
			_p(g, U.cyl(0.001, 0.04, 0.22, 6), steel(), Vector3(-0.41, -0.68, 0), Vector3(0, 0, PI / 2))
		"flashlight":
			_p(g, U.cyl(0.038, 0.038, 0.24, 10), dark(), Vector3(0, -0.06, 0))
			_p(g, U.cyl(0.058, 0.042, 0.08, 12), yellow(), Vector3(0, -0.21, 0))
			var lens := _p(g, U.cyl(0.052, 0.052, 0.01, 12), U.emissive(Color("#fff6d8"), 3.0), Vector3(0, -0.255, 0))
			lens.name = "Lens"
		"tape":
			_p(g, U.box(0.14, 0.14, 0.06), yellow(), Vector3(0, -0.08, 0.02))
			_p(g, U.box(0.03, 0.012, 0.3), m("tapeband", Color("#f7e34a"), 0.5), Vector3(0, -0.14, 0.18))
		"cones":
			_p(g, U.cyl(0.001, 0.16, 0.5, 12), orange(), Vector3(0, -0.28, 0.12))
			_p(g, U.cyl(0.115, 0.13, 0.08, 12), m("white", Color.WHITE, 0.4), Vector3(0, -0.28, 0.12))
		"compactor":
			_p(g, U.cyl(0.02, 0.02, 0.95, 6), dark(), Vector3(0, -0.4, 0.3), Vector3(0.9, 0, 0))
			_p(g, U.box(0.35, 0.25, 0.3), dark(), Vector3(0, -0.72, 0.6))
			_p(g, U.box(0.5, 0.12, 0.6), yellow(), Vector3(0, -0.9, 0.6))
		"rake":
			_p(g, U.cyl(0.02, 0.02, 1.5, 8), wood(), Vector3(0, -0.5, 0))
			_p(g, U.box(0.55, 0.06, 0.08), steel(), Vector3(0, -1.25, 0))
		"jackhammer":
			_p(g, U.box(0.5, 0.05, 0.05), dark(), Vector3(0, 0, 0.1))
			_p(g, U.cyl(0.09, 0.09, 0.55, 12), red(), Vector3(0, -0.3, 0.1))
			_p(g, U.cyl(0.02, 0.02, 0.4, 6), steel(), Vector3(0, -0.75, 0.1))
		"wrench":
			_p(g, U.box(0.05, 0.45, 0.04), red(), Vector3(0, -0.2, 0))
			_p(g, U.box(0.14, 0.06, 0.05), steel(), Vector3(0.03, -0.45, 0))
			_p(g, U.box(0.04, 0.12, 0.05), steel(), Vector3(0.08, -0.5, 0))
		"pump":
			_p(g, U.box(0.4, 0.3, 0.3), blue(), Vector3(0, -0.3, 0.15))
			_p(g, U.cyl(0.03, 0.03, 0.4, 8), dark(), Vector3(0.25, -0.3, 0.15), Vector3(0, 0, PI / 2))
		"gloves":
			pass
		"welder":
			_p(g, U.cyl(0.03, 0.03, 0.25, 8), dark(), Vector3(0, -0.1, 0.02))
			_p(g, U.cyl(0.01, 0.01, 0.12, 6), steel(), Vector3(0, -0.25, 0.06), Vector3(0.6, 0, 0))
			var tip := _p(g, U.sphere(0.02, 6, 4), U.emissive(Color("#99ddff"), 6.0), Vector3(0, -0.3, 0.1))
			tip.name = "Tip"
	return g

static func cone() -> Node3D:
	var g := Node3D.new()
	_p(g, U.box(0.42, 0.04, 0.42), dark(), Vector3(0, 0.02, 0))
	_p(g, U.cyl(0.001, 0.17, 0.66, 14), orange(), Vector3(0, 0.36, 0))
	var band := U.emissive(Color("#f4f4f4"), 0.4)
	_p(g, U.cyl(0.1, 0.13, 0.09, 14), band, Vector3(0, 0.33, 0))
	return g

static func barrier() -> Node3D:
	var g := Node3D.new()
	var tm := StandardMaterial3D.new()
	tm.albedo_texture = U.tex("barrier")
	tm.emission_enabled = true
	tm.emission = Color(0.3, 0.06, 0.06)
	tm.roughness = 0.5
	_p(g, U.box(1.6, 0.28, 0.06), tm, Vector3(0, 0.85, 0))
	for x in [-0.7, 0.7]:
		_p(g, U.box(0.06, 1.0, 0.06), m("white", Color.WHITE, 0.4), Vector3(x, 0.5, 0))
		_p(g, U.box(0.06, 0.04, 0.5), m("white", Color.WHITE, 0.4), Vector3(x, 0.02, 0))
	var blink := _p(g, U.sphere(0.06, 8, 6), U.emissive(Color("#ffa500"), 3.0), Vector3(0.7, 1.05, 0))
	blink.name = "Blink"
	return g

static func bag(color: Color) -> Node3D:
	var g := Node3D.new()
	var b := _p(g, U.box(0.55, 0.22, 0.38), U.mat(color, 0.9), Vector3(0, 0.11, 0))
	b.scale = Vector3(1, 1, 1)
	return g

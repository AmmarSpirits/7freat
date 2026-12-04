class_name SiteProps
## Props spawned inside / around excavations by the mission types.

static func _g(parent: Node3D, pos: Vector3, ry := 0.0) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = ry
	parent.add_child(g)
	return g

static func debris(s, x: float, z: float, size: float) -> Node3D:
	var g := _g(s.group, Vector3(x, s.floor_y, z))
	var mats := [U.mat(Color("#5e4733"), 0.95), U.mat(Color("#3c3d41"), 0.9), U.mat(Color("#8a8478"), 0.9)]
	for i in 9:
		var r := randf_range(0.18, 0.42) * size
		var rock := SphereMesh.new()
		rock.radius = r
		rock.height = r * 1.4
		rock.radial_segments = 6
		rock.rings = 3
		var mi := U.mesh_node(rock, mats[i % 3], Vector3(randf_range(-0.5, 0.5) * size, r * 0.6, randf_range(-0.5, 0.5) * size), g)
		mi.rotation = Vector3(randf_range(0, 3), randf_range(0, 3), 0)
	var dm: StandardMaterial3D = s.world.M.dirt.duplicate()
	dm.vertex_color_use_as_albedo = false
	U.mesh_node(U.cyl(0.05, 0.75 * size, 0.6 * size, 10), dm, Vector3(0, 0.3 * size, 0), g)
	return g

static func slab(s, x: float, z: float) -> Node3D:
	var g := _g(s.group, Vector3(x, s.floor_y, z))
	var cm: StandardMaterial3D = s.world.M.concrete.duplicate()
	cm.vertex_color_use_as_albedo = false
	var m := U.mesh_node(U.box(1.2, 0.35, 0.9), cm, Vector3(0, 0.2, 0), g)
	m.rotation = Vector3(0.15, 0.4, 0.1)
	return g

static func pipe(s, broken: bool) -> Node3D:
	var g := _g(s.group, Vector3.ZERO)
	var ln: float = (s.hz if s.axis == "x" else s.hx) * 2 + 0.2
	var y: float = s.floor_y + 0.45
	var rot := Vector3(PI / 2, 0, 0) if s.axis == "x" else Vector3(0, 0, PI / 2)
	var pm := U.mesh_node(U.cyl(0.17, 0.17, ln, 18), U.mat(Color("#3a6d9a"), 0.4), Vector3(s.x, y, s.z), g)
	pm.rotation = rot
	g.set_meta("main", pm)
	if broken:
		var cr := U.mesh_node(U.cyl(0.19, 0.19, 0.9, 18), U.mat(Color("#7a2a1a"), 0.8), Vector3(s.x, y, s.z), g)
		cr.rotation = rot
		g.set_meta("cracked", cr)
	var along := Vector2(0, 1) if s.axis == "x" else Vector2(1, 0)
	var cpl := []
	for o in [-0.55, 0.55]:
		var c := U.mesh_node(U.cyl(0.22, 0.22, 0.14, 18), U.mat(Color("#777b80"), 0.3, 0.8), Vector3(s.x + along.x * o, y, s.z + along.y * o), g)
		c.rotation = rot
		cpl.append(c)
	g.set_meta("cpl", cpl)
	return g

static func new_pipe_section(s, main: MeshInstance3D) -> void:
	var n := U.mesh_node(U.cyl(0.175, 0.175, 0.95, 18), U.mat(Color("#2a6fb5"), 0.35), Vector3(s.x, s.floor_y + 0.45, s.z), s.group)
	n.rotation = main.rotation

static func cable(s) -> Node3D:
	var g := _g(s.group, Vector3.ZERO)
	var ln: float = (s.hx if s.axis == "x" else s.hz) * 2 + 0.2
	var y: float = s.floor_y + 0.35
	var pos := Vector3(s.x, y, s.z - 0.8) if s.axis == "x" else Vector3(s.x - 0.8, y, s.z)
	var rot := Vector3(0, 0, PI / 2) if s.axis == "x" else Vector3(PI / 2, 0, 0)
	var c := U.mesh_node(U.cyl(0.07, 0.07, ln, 10), U.mat(Color("#111111"), 0.5), pos, g)
	c.rotation = rot
	var core_m := U.emissive(Color("#c47a2a"), 0.4)
	var core := U.mesh_node(U.cyl(0.075, 0.075, 0.5, 10), core_m, pos, g)
	core.rotation = rot
	g.set_meta("core", core)
	g.set_meta("pos", pos)
	return g

static func tunnel(s, side: String, off := 0.0, clean := false) -> Node3D:
	var g := _g(s.group, Vector3.ZERO)
	var y: float = s.floor_y + 0.85
	var x: float = s.x + off
	var z: float = s.z
	var ry := 0.0
	match side:
		"n": z = s.z - s.hz + 0.02; ry = 0.0
		"s": z = s.z + s.hz - 0.02; ry = PI
		"w": x = s.x - s.hx + 0.02; z = s.z + off; ry = PI / 2
		_: x = s.x + s.hx - 0.02; z = s.z + off; ry = -PI / 2
	var inward := Vector3(sin(ry), 0, cos(ry))
	var holder := _g(g, Vector3(x, y, z), ry)
	var hole := U.mesh_node(_disc(0.85, 24), U.unlit(Color("#050302")), Vector3(0, 0, 0.004), holder, false)
	hole.scale = Vector3(1, 1.15, 1)
	var rim := U.mesh_node(_ring(0.82, 1.05, 24), U.mat(Color("#3b2a1c"), 1.0), Vector3(0, 0, 0.008), holder, false)
	rim.scale = Vector3(1, 1.15, 1)
	if not clean:
		var cm := U.unlit(Color("#1a120b"))
		for i in 4:
			var q := QuadMesh.new()
			q.size = Vector2(0.05, 0.7)
			var mi := U.mesh_node(q, cm, Vector3(1.2 + i * 0.12, 0.1, 0.012), holder, false)
			mi.rotation.z = 0.3
	g.set_meta("x", x)
	g.set_meta("y", y)
	g.set_meta("z", z)
	g.set_meta("ry", ry)
	g.set_meta("inward", inward)
	g.set_meta("mouth", Vector2(x + inward.x * 0.8, z + inward.z * 0.8))
	g.set_meta("holder", holder)
	return g

static func _disc(r: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := float(i) / seg * TAU
		var a1 := float(i + 1) / seg * TAU
		for p in [Vector3.ZERO, Vector3(cos(a1) * r, sin(a1) * r, 0), Vector3(cos(a0) * r, sin(a0) * r, 0)]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(p)
	return st.commit()

static func _ring(r0: float, r1: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := float(i) / seg * TAU
		var a1 := float(i + 1) / seg * TAU
		var p := [Vector3(cos(a0) * r0, sin(a0) * r0, 0), Vector3(cos(a0) * r1, sin(a0) * r1, 0), Vector3(cos(a1) * r1, sin(a1) * r1, 0), Vector3(cos(a1) * r0, sin(a1) * r0, 0)]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(p[k])
	return st.commit()

## concrete plug that grows as it is poured (k = 0..1)
static func seal(tun: Node3D, k: float) -> void:
	var holder: Node3D = tun.get_meta("holder")
	var plug: MeshInstance3D
	if not tun.has_meta("plug"):
		var cm := U.mat(Color("#b9b6ae"), 0.9)
		cm.albedo_texture = U.tex("concrete")
		plug = U.mesh_node(_disc(1.0, 24), cm, Vector3(0, 0, 0.02), holder, false)
		tun.set_meta("plug", plug)
	plug = tun.get_meta("plug")
	plug.scale = Vector3(maxf(0.01, k), maxf(0.01, k) * 1.15, 1)

static func wall_crack(s, x: float, y: float, z: float, ry: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	var m := StandardMaterial3D.new()
	m.albedo_texture = U.tex("wallcrack")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := U.mesh_node(q, m, Vector3(x, y, z) + Vector3(sin(ry), 0, cos(ry)) * 0.02, s.group, false)
	mi.rotation.y = ry
	return mi

static func road_crack(s, x: float, z: float, size: float) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.albedo_texture = U.tex("crack")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	m.render_priority = 2
	return U.mesh_node(pm, m, Vector3(x, 0.035, z), s.surf, false)

static func puddle(s, r: float) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.33, 0.4, 0.38, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.03
	m.metallic = 0.3
	m.render_priority = 3
	var mi := U.mesh_node(U.cyl(1, 1, 0.005, 28), m, Vector3(s.x, 0.04, s.z), s.surf, false)
	mi.scale = Vector3(r, 1, r * 0.8)
	return mi

static func valve(s) -> Node3D:
	var gy: float = s.world.ground_height(s.valve.x, s.valve.y)
	var g := _g(s.surf, Vector3(s.valve.x, gy, s.valve.y))
	U.mesh_node(U.box(0.7, 0.12, 0.7), U.mat(Color("#3a3c40"), 0.6, 0.4), Vector3(0, 0.06, 0), g)
	U.mesh_node(U.cyl(0.05, 0.05, 0.5, 8), U.mat(Color("#777777"), 0.3, 0.8), Vector3(0, 0.3, 0), g)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.19
	tm.outer_radius = 0.25
	var w := U.mesh_node(tm, U.mat(Color("#2a6fb5"), 0.4, 0.5), Vector3(0, 0.55, 0), g)
	g.set_meta("wheel", w)
	s.add_circle_col(s.valve.x, s.valve.y, 0.3, 0.7)
	return g

static func cabinet(s) -> Node3D:
	var gy: float = s.world.ground_height(s.cabinet.x, s.cabinet.y)
	var g := _g(s.surf, Vector3(s.cabinet.x, gy, s.cabinet.y))
	U.mesh_node(U.box(1.0, 1.5, 0.5), U.mat(Color("#7d8a7a"), 0.6, 0.3), Vector3(0, 0.75, 0), g)
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	for zz in [0.26, -0.26]:
		var tri := U.mesh_node(U.cyl(0.001, 0.2, 0.02, 3), U.mat(Color("#f2c200"), 0.5), Vector3(0, 1.05, zz), g, false)
		tri.rotation = Vector3(PI / 2, 0, 0)
		var l := Label3D.new()
		l.font = font
		l.text = "⚡ خطر"
		l.font_size = 40
		l.pixel_size = 0.004
		l.modulate = Color("#111111")
		l.position = Vector3(0, 0.78, zz * 1.04)
		l.rotation.y = 0.0 if zz > 0 else PI
		g.add_child(l)
	var led := U.mesh_node(U.sphere(0.04, 8, 6), U.emissive(Color("#22ff44"), 4.0), Vector3(0.35, 1.35, 0.26), g, false)
	g.set_meta("led", led)
	s.add_circle_col(s.cabinet.x, s.cabinet.y, 0.6, 1.6)
	return g

static func timber(s, x: float, z: float, ry: float) -> Node3D:
	var g := _g(s.group, Vector3(x, s.floor_y, z), ry)
	var wm := U.mat(Color("#a87a4a"), 0.85)
	U.mesh_node(U.box(0.12, 2.6, 0.2), wm, Vector3(0, 1.3, 0), g)
	U.mesh_node(U.box(1.4, 0.15, 0.2), wm, Vector3(0, 2.3, 0), g)
	var st := U.mesh_node(U.box(0.1, 0.1, 1.8), wm, Vector3(0, 1.2, 0.75), g)
	st.rotation.x = 0.7
	return g

static func steel(s, x: float, z: float, ry: float, ln: float) -> Node3D:
	var g := _g(s.group, Vector3(x, s.floor_y + 1.5, z), ry)
	U.mesh_node(U.box(ln, 0.22, 0.12), U.mat(Color("#5a6066"), 0.35, 0.8), Vector3.ZERO, g)
	return g

static func footing(s, k: float) -> void:
	if not s.props.has("footing"):
		var cm := U.mat(Color("#b9b6ae"), 0.9)
		cm.albedo_texture = U.tex("concrete")
		s.props.footing = U.mesh_node(U.box(s.hx * 2 - 0.4, 1, s.hz * 2 - 0.4), cm, Vector3(s.x, s.floor_y, s.z), s.group)
	var f: MeshInstance3D = s.props.footing
	f.scale.y = maxf(0.01, k * 0.5)
	f.position.y = s.floor_y + f.scale.y * 0.5

static func helmet(s, x: float, z: float) -> Node3D:
	var g := _g(s.group, Vector3(x, s.floor_y + 0.12, z))
	g.rotation = Vector3(0.4, 1, 1.4)
	var m := U.mat(Color("#f2b01e"), 0.35)
	U.mesh_node(U.sphere(0.16, 14, 8, true), m, Vector3.ZERO, g)
	U.mesh_node(U.cyl(0.2, 0.2, 0.02, 14), m, Vector3(0, 0, 0.03), g)
	return g

static func note(s, x: float, y: float, z: float, ry: float) -> Node3D:
	var g := _g(s.group, Vector3(x, y, z), ry)
	U.mesh_node(U.box(0.5, 0.38, 0.01), U.mat(Color("#efe7cf"), 0.9), Vector3.ZERO, g, false)
	var l := Label3D.new()
	l.font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	l.text = "لا تحفروا\nبعد المغرب.\nإنه يطرق ردّاً" if I18n.lang == "ar" else "DO NOT DIG\nAFTER MAGHRIB.\nit knocks back"
	l.font_size = 26
	l.pixel_size = 0.0036
	l.modulate = Color("#1a1a1a")
	l.position = Vector3(0, 0, 0.008)
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	g.add_child(l)
	s.readables.append({"x": x + sin(ry) * 0.6, "z": z + cos(ry) * 0.6, "y": s.floor_y,
		"text": "A municipal memo from 1987, nailed to the wall: \"DO NOT DIG AFTER MAGHRIB.\" Someone added in pen: \"it knocks back\". The rest of the page is clawed away."})
	return g

## the resident who made the report (thobe + shemagh), gesturing at the problem
static func citizen(s, x: float, z: float, face_x: float, face_z: float) -> HumanRig:
	var r := HumanRig.new("citizen")
	s.surf.add_child(r)
	r.position = Vector3(x, s.world.ground_height(x, z), z)
	r.rotation.y = atan2(face_x - x, face_z - z)
	r.set_meta("anim_t", 0.0)
	return r

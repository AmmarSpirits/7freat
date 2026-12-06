extends RefCounted
## One excavation slot in the city (road dig or abandoned lot). When opened it becomes a real pit:
## dirt walls, a floor that can be raised by backfill, a ladder, optional flood water, a work lamp,
## and matching physics (lid collider off, floor + wall colliders on).

var world: Node3D
var id := ""
var kind := "road"
var x := 0.0
var z := 0.0
var hx := 3.0
var hz := 2.0
var axis := "x"
var horiz := false
var open := false
var surface := 0.0
var floor_y := 0.0
var depth := 2.6
var valve := Vector2.ZERO
var cabinet := Vector2.ZERO
var street := ""
var site_name := ""

var lid: MeshInstance3D
var lid_col: CollisionShape3D
var group: Node3D          # pit visuals (removed on close)
var surf: Node3D           # surface props (cones, citizen, valve...)
var props := {}
var readables: Array = []
var floor_mesh: MeshInstance3D
var floor_mat: StandardMaterial3D
var floor_kind := "dirt"
var water: MeshInstance3D
var water_y = null
var ladder := {}
var ladder_g: Node3D
var lamp: SpotLight3D
var lamp_head: MeshInstance3D
var work_light_on := false
var body: StaticBody3D
var floor_col: CollisionShape3D
var wall_cols: Array = []
var extra_cols: Array = []

const FLOOR := {"dirt": ["dirt", Color("#c9a888")], "mud": ["dirt", Color("#6e5a48")], "gravel": ["gravel", Color.WHITE],
	"compact": ["gravel", Color("#b8b4ac")], "sand": ["sand", Color.WHITE], "asphalt": ["patch", Color.WHITE]}

func build_lid(parent: Node3D) -> void:
	lid = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(hx * 2 + 0.02, hz * 2 + 0.02)
	lid.mesh = pm
	if kind == "road":
		lid.material_override = world.M.asphalt   # world-space road shader: no per-lid scaling
	else:
		var m: StandardMaterial3D = world.M.sand.duplicate()
		m.uv1_scale = Vector3(hx * 2 / 8.0, hz * 2 / 8.0, 1)
		lid.material_override = m
	lid.position = Vector3(x, 0.021 if kind == "road" else 0.001, z)
	lid.name = "Lid_" + id
	parent.add_child(lid)
	body = StaticBody3D.new()
	body.name = "Site_" + id
	parent.add_child(body)
	lid_col = _box_col(Vector3(x, surface - 0.5, z), Vector3(hx * 2, 1.0, hz * 2))
	floor_col = _box_col(Vector3(x, -10, z), Vector3(hx * 2, 1.0, hz * 2))
	floor_col.disabled = true
	for w in [[x, z - hz - 0.5, hx * 2 + 2, 1.0], [x, z + hz + 0.5, hx * 2 + 2, 1.0], [x - hx - 0.5, z, 1.0, hz * 2], [x + hx + 0.5, z, 1.0, hz * 2]]:
		var c := _box_col(Vector3(w[0], -3.0, w[1]), Vector3(w[2], 6.0, w[3]))
		wall_cols.append(c)

func _box_col(pos: Vector3, size: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)
	return cs

func add_circle_col(px: float, pz: float, r: float, h := 2.0) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = Vector3(px, world.base_height(px, pz) + h * 0.5, pz)
	body.add_child(cs)
	extra_cols.append(cs)
	return cs

func prepare() -> void:
	if surf == null:
		surf = Node3D.new()
		surf.name = "SiteSurface_" + id
		world.add_child(surf)
		props = {}

func open_pit(d := -1.0, floor_k := "dirt") -> void:
	prepare()
	if group:
		group.queue_free()
	group = Node3D.new()
	group.name = "Pit_" + id
	world.add_child(group)
	if d > 0:
		depth = d
	open = true
	floor_y = surface - depth
	lid.visible = false
	lid_col.disabled = true
	floor_col.disabled = false
	floor_col.position.y = floor_y - 0.5
	var top := surface + 0.005
	var dd := depth + 0.2
	# inward-facing dirt walls (UV v follows depth so the soil strata line up)
	var wm: StandardMaterial3D = world.M.dirt.duplicate()
	wm.vertex_color_use_as_albedo = false
	var walls := [[hx * 2, Vector3(x, top - dd / 2, z - hz), 0.0], [hx * 2, Vector3(x, top - dd / 2, z + hz), PI],
		[hz * 2, Vector3(x - hx, top - dd / 2, z), PI / 2], [hz * 2, Vector3(x + hx, top - dd / 2, z), -PI / 2]]
	for w in walls:
		var q := QuadMesh.new()
		q.size = Vector2(w[0], dd)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		var m2: StandardMaterial3D = wm.duplicate()
		m2.uv1_scale = Vector3(w[0] / 4.0, dd / 4.0, 1)
		mi.material_override = m2
		mi.position = w[1]
		mi.rotation.y = w[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(mi)
	floor_mesh = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(hx * 2, hz * 2)
	floor_mesh.mesh = pm
	floor_mat = StandardMaterial3D.new()
	floor_mat.roughness = 0.95
	floor_mat.uv1_scale = Vector3(hx * 2 / 3.0, hz * 2 / 3.0, 1)
	floor_mesh.material_override = floor_mat
	floor_mesh.position = Vector3(x, floor_y + 0.002, z)
	group.add_child(floor_mesh)
	set_floor_kind(floor_k)
	# broken asphalt rim / spoil heaps
	if kind == "road":
		var rim := U.mat(Color.WHITE, 0.9)
		rim.vertex_color_use_as_albedo = true      # each shard its own tone of weathered asphalt
		rim.vertex_color_is_srgb = true
		# the pieces lie on the road right at the pit edge, where the camera rises over the rim to look
		# into small excavations from ~2 m up: dissolve them (dithered, stays opaque) when they come within ~2 m
		# of the lens instead of letting a shard fill the bottom of the screen
		rim.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		rim.distance_fade_min_distance = 1.2
		rim.distance_fade_max_distance = 2.6
		# broken asphalt from the saw cut: small, thin shards lying flat on the road (they used to be up
		# to 0.8 m slabs tilted on edge, which from above read as plates standing up); the ladder side
		# is kept clear where you step in and out
		var lpos := Vector2(x - hx, z) if axis == "x" else Vector2(x, z - hz)
		var RB := MeshBatch.new()     # one draw call for the whole rim
		var tones := [Color("#3c3d41"), Color("#45464a"), Color("#323336"), Color("#4d4b47")]
		for i in 40:
			var side := i % 4
			var t := randf() * 2 - 1
			var off := randf_range(0.08, 0.35)
			var px := x + t * hx if side < 2 else x + (-1 if side == 2 else 1) * (hx + off)
			var pz := z + (-1 if side == 0 else 1) * (hz + off) if side < 2 else z + t * hz
			if Vector2(px, pz).distance_to(lpos) < 1.3:
				continue
			var b := Basis.from_euler(Vector3(randf_range(-0.05, 0.05), randf_range(0, TAU), randf_range(-0.05, 0.05)))
			RB.add_mesh(U.box(randf_range(0.18, 0.45), 0.06, randf_range(0.15, 0.35)), rim, Transform3D(b, Vector3(px, 0.035, pz)), tones[i % tones.size()])
		RB.build(group, false, "AsphaltRim")
	else:
		var spoil: StandardMaterial3D = world.M.dirt.duplicate()
		spoil.vertex_color_use_as_albedo = false
		for i in 3:
			U.mesh_node(U.cyl(0.05, randf_range(1.4, 2.2), randf_range(0.9, 1.5), 10), spoil, Vector3(x + hx + 2.5, 0.5, z - hz + i * 3), group)
	# ladder
	var lx := x - hx + 0.28 if axis == "x" else x
	var lz := z if axis == "x" else z - hz + 0.28
	ladder = {
		"bottom": Vector2(x - hx + 0.9, z) if axis == "x" else Vector2(x, z - hz + 0.9),
		"top": Vector2(x - hx - 0.75, z) if axis == "x" else Vector2(x, z - hz - 0.75),
		"pos": Vector2(lx, lz),
	}
	ladder_g = Node3D.new()
	ladder_g.position = Vector3(lx, 0, lz)
	if axis == "z":
		ladder_g.rotation.y = PI / 2
	group.add_child(ladder_g)
	build_ladder()
	# flood water (hidden unless used)
	water = MeshInstance3D.new()
	var wp := PlaneMesh.new()
	wp.size = Vector2(hx * 2, hz * 2)
	water.mesh = wp
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.3, 0.38, 0.34, 0.86)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.roughness = 0.04
	wmat.metallic = 0.2
	wmat.normal_enabled = true
	wmat.normal_texture = U.tex("sand_n")
	wmat.normal_scale = 0.25
	water.material_override = wmat
	water.visible = false
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(water)
	water_y = null
	# work lamp on a tripod at the pit edge
	var lp := Vector2(x + hx + 1.0, z - hz - 1.0) if axis == "x" else Vector2(x + hx + 1.0, z + hz + 1.0)
	var tri := Node3D.new()
	tri.position = Vector3(lp.x, surface, lp.y)
	group.add_child(tri)
	var legm := U.mat(Color("#333333"), 0.5, 0.6)
	for i in 3:
		var leg := U.mesh_node(U.cyl(0.025, 0.025, 2.3, 5), legm, Vector3(cos(i * 2.1) * 0.35, 1.05, sin(i * 2.1) * 0.35), tri)
		leg.rotation = Vector3(sin(i * 2.1) * 0.3, 0, -cos(i * 2.1) * 0.3)
	lamp_head = U.mesh_node(U.box(0.45, 0.32, 0.16), U.emissive(Color("#fff6dd"), 0.0), Vector3(0, 2.2, 0), tri)
	lamp = SpotLight3D.new()
	lamp.light_color = Color("#fff2d8")
	lamp.spot_range = 22
	lamp.spot_angle = 50
	lamp.spot_attenuation = 0.8
	U.light_e(lamp, 0)
	lamp.shadow_enabled = true
	lamp.position = Vector3(0, 2.25, 0)
	tri.add_child(lamp)
	_aim_lamp()
	extra_cols.append(add_circle_col(lp.x, lp.y, 0.45, 2.5))

func _aim_lamp() -> void:
	if lamp and lamp.is_inside_tree():
		lamp.look_at(Vector3(x, floor_y, z), Vector3.UP)
		lamp_head.look_at(Vector3(x, floor_y, z), Vector3.UP)
	elif lamp:
		lamp.call_deferred("look_at", Vector3(x, floor_y, z), Vector3.UP)
		lamp_head.call_deferred("look_at", Vector3(x, floor_y, z), Vector3.UP)

func build_ladder() -> void:
	for c in ladder_g.get_children():
		c.queue_free()
	var h := surface + 0.9 - floor_y
	if h < 0.4:
		return
	var mt := U.mat(Color("#c9c9c9"), 0.35, 0.8)
	for zz in [-0.25, 0.25]:
		U.mesh_node(U.box(0.05, h, 0.05), mt, Vector3(0, floor_y + h / 2, zz), ladder_g)
	var y := floor_y + 0.3
	while y < surface + 0.8:
		U.mesh_node(U.box(0.04, 0.04, 0.5), mt, Vector3(0, y, 0), ladder_g)
		y += 0.32

func set_floor(y: float, k := "") -> void:
	floor_y = minf(surface, y)
	if floor_mesh:
		floor_mesh.position.y = floor_y + 0.002
	floor_col.position.y = floor_y - 0.5
	if k != "":
		set_floor_kind(k)
	build_ladder()
	if water and water.visible and water_y != null and water_y < floor_y:
		water.visible = false
	_aim_lamp()

func set_floor_kind(k: String) -> void:
	if not FLOOR.has(k) or floor_mat == null:
		return
	floor_mat.albedo_texture = U.tex(FLOOR[k][0])
	floor_mat.albedo_color = FLOOR[k][1]
	floor_mat.normal_enabled = true
	floor_mat.normal_texture = U.tex(FLOOR[k][0] + "_n")
	floor_kind = k

func set_water(y) -> void:
	if y == null or y <= floor_y + 0.02:
		water.visible = false
		water_y = null
		return
	water.visible = true
	water_y = y
	water.position = Vector3(x, y, z)

## Close the pit. patched = repaved (dark asphalt patch on roads).
func close(patched: bool) -> void:
	for n in [group, surf]:
		if n:
			n.queue_free()
	for c in extra_cols:
		if is_instance_valid(c):
			c.queue_free()
	extra_cols.clear()
	group = null
	surf = null
	lamp = null
	work_light_on = false
	readables = []
	open = false
	floor_y = surface
	props = {}
	water_y = null
	floor_mesh = null
	lid.visible = true
	lid_col.disabled = false
	floor_col.disabled = true
	if patched:
		var m: StandardMaterial3D = (world.M.patch if kind == "road" else world.M.sand).duplicate()
		m.uv1_scale = Vector3(hx * 2 / 8.0, hz * 2 / 8.0, 1)
		lid.material_override = m

## asphalt step finished: the hole is filled flush, the lid comes back as a fresh patch
func resurface() -> void:
	if group:
		group.queue_free()
		group = null
	open = false
	floor_y = surface
	lid.visible = true
	lid_col.disabled = false
	floor_col.disabled = true
	var m: StandardMaterial3D = world.M.patch.duplicate()
	m.uv1_scale = Vector3(hx * 2 / 8.0, hz * 2 / 8.0, 1)
	lid.material_override = m

func in_rect(px: float, pz: float, pad := 0.0) -> bool:
	return absf(px - x) < hx + pad and absf(pz - z) < hz + pad

func center() -> Vector3:
	return Vector3(x, floor_y, z)

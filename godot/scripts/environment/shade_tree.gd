class_name ShadeTree
## Round-crowned street tree (neem / conocarpus look): a tapered trunk splitting into three limbs, and
## a crown of ~26 crossed leaf-cluster cards with an alpha-cut leaf texture. Card normals point out
## from the crown centre, so the crown lights like a leafy volume rather than flat cards. Three
## shared crown variants; ~60 triangles per tree.

static var _crowns: Array = []
static var _limb: CylinderMesh

static func crown_mesh(v: int) -> ArrayMesh:
	while _crowns.size() <= v:
		var rng := RandomNumberGenerator.new()
		rng.seed = 101 + _crowns.size() * 17
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 0
		for i in 26:
			# position inside a flattened ellipsoid, biased to the surface
			var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.7, 1), rng.randf_range(-1, 1)).normalized()
			var p := dir * rng.randf_range(0.45, 0.85) * Vector3(1.0, 0.72, 1.0)
			var size := rng.randf_range(0.55, 0.8)
			var b := Basis(Vector3.UP, rng.randf_range(0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.9, 0.9))
			var ax := b.x * size
			var ay := b.y * size
			var nrm := (dir + Vector3(0, 0.35, 0)).normalized()
			var corners := [p - ax - ay, p + ax - ay, p + ax + ay, p - ax + ay]
			var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
			for k in 4:
				st.set_normal(nrm)
				st.set_uv(uvs[k])
				st.add_vertex(corners[k])
			st.add_index(n); st.add_index(n + 1); st.add_index(n + 2)
			st.add_index(n); st.add_index(n + 2); st.add_index(n + 3)
			n += 4
		_crowns.append(st.commit())
	return _crowns[v]

## Leaf-cluster texture: ~150 small elliptic leaves in several greens on a transparent card.
static func leaf_material() -> StandardMaterial3D:
	var S := 256
	var img := Image.create(S, S, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var greens := [Color("#3f6e2b"), Color("#4d7f33"), Color("#365f25"), Color("#5c8c3c"), Color("#2e5420")]
	for i in 170:
		var c := Vector2(rng.randf_range(20, S - 20), rng.randf_range(20, S - 20))
		# keep the card's corners empty so it reads as a round cluster
		if c.distance_to(Vector2(S / 2.0, S / 2.0)) > S * 0.47:
			continue
		var a := rng.randf_range(0, TAU)
		var L := rng.randf_range(9, 15)
		var Wd := L * 0.42
		var col: Color = greens[rng.randi() % greens.size()] * rng.randf_range(0.9, 1.15)
		col.a = 1.0
		var dx := Vector2(cos(a), sin(a))
		var dy := Vector2(-dx.y, dx.x)
		for yy in range(int(c.y - L), int(c.y + L) + 1):
			for xx in range(int(c.x - L), int(c.x + L) + 1):
				if xx < 0 or yy < 0 or xx >= S or yy >= S:
					continue
				var q := Vector2(xx, yy) - c
				var u := q.dot(dx) / L
				var w := q.dot(dy) / Wd
				if u * u + w * w <= 1.0:
					# a lighter midrib and a darker edge
					var shade := 1.0 - 0.18 * absf(w) + (0.08 if absf(w) < 0.12 else 0.0)
					img.set_pixel(xx, yy, Color(col.r * shade, col.g * shade, col.b * shade, 1.0))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.8
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

static func build(B: MeshBatch, M: Dictionary, rnd: U.Seeded, base: Vector3) -> void:
	if _limb == null:
		_limb = U.cyl(0.6, 1.0, 1.0, 7)
	var h := rnd.rr(2.2, 2.8)
	var bark := Color("#6e5c48") * rnd.rr(0.9, 1.1)
	bark.a = 1.0
	# trunk (radius 0.15 at the base)
	B.add_mesh(_limb, M.plain, Transform3D(Basis.IDENTITY.scaled(Vector3(0.15, h, 0.15)), base + Vector3(0, h / 2, 0)), bark)
	var fork := base + Vector3(0, h, 0)
	var spin := rnd.rr(0, TAU)
	for i in 3:
		var ang := spin + i * TAU / 3.0
		var tilt := rnd.rr(0.45, 0.7)
		var b := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, tilt)
		var L := rnd.rr(1.1, 1.5)
		B.add_mesh(_limb, M.plain, Transform3D(b * Basis.from_scale(Vector3(0.08, L, 0.08)), fork + b.y * (L / 2)), bark)
	var r := rnd.rr(1.7, 2.1)
	var tint := Color(rnd.rr(0.9, 1.05), rnd.rr(0.95, 1.1), rnd.rr(0.9, 1.0))
	var cb := Basis(Vector3.UP, rnd.rr(0, TAU)).scaled(Vector3(r, r, r))
	B.add_mesh(crown_mesh(int(rnd.next() * 3) % 3), M.tree_leaf, Transform3D(cb, fork + Vector3(0, r * 0.55, 0)), tint)

class_name Palm
## Date palm (Phoenix dactylifera) for the city: a tapered trunk with a leaf-scar bark texture, a
## "boot" of old frond bases under the crown, a few dry fronds hanging down, and two tiers of arching,
## V-folded green fronds. Each frond is a 32-triangle strip; the leaflets come from an alpha-cut
## texture (alpha-to-coverage under MSAA), so the crown reads as hundreds of leaflets at the cost of
## a few hundred triangles. All meshes are shared and merged by MeshBatch.

const SEG := 8
static var _frond: ArrayMesh
static var _trunk: CylinderMesh
static var _boot: CylinderMesh
static var _date: SphereMesh

## Unit frond along +z (length 1): rises, then arches down; half-width peaks mid-length; the two
## halves fold up into a shallow V along the midrib.
static func frond_mesh() -> ArrayMesh:
	if _frond:
		return _frond
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	for i in SEG + 1:
		var t := float(i) / SEG
		var y := 0.42 * t - 0.78 * t * t
		var w := 0.2 * pow(sin(PI * minf(t * 1.08, 1.0)), 0.6) + 0.012
		var fold := 0.45 * w
		rows.append([Vector3(-w, y + fold, t), Vector3(0, y, t), Vector3(w, y + fold, t)])
	for i in SEG + 1:
		var t := float(i) / SEG
		for k in 3:
			st.set_uv(Vector2(k * 0.5, 1.0 - t))
			st.add_vertex(rows[i][k])
	for i in SEG:
		for k in 2:
			var a := i * 3 + k
			var b := a + 1
			var c := a + 3
			var d := a + 4
			st.add_index(a); st.add_index(c); st.add_index(b)
			st.add_index(b); st.add_index(c); st.add_index(d)
	st.generate_normals()
	_frond = st.commit()
	return _frond

## Leaflet texture: a midrib with stiff leaflets angled towards the tip, slightly yellower at the ends.
static func frond_material() -> StandardMaterial3D:
	var W := 128
	var H := 512
	var img := Image.create(W, H, true, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var jit := PackedFloat32Array()
	for i in 200:
		jit.append(rng.randf_range(-0.12, 0.12))
	for py in H:
		var v := float(py) / H          # 0 = tip, 1 = base
		for px in W:
			var u := float(px) / (W - 1)
			var d := absf(u - 0.5) * 2.0  # 0 at the midrib, 1 at the edge
			var col := Color(0, 0, 0, 0)
			if d < 0.05:
				col = Color("#6f7a3a")
			else:
				# leaflets: diagonal bands running from the midrib towards the tip
				var s := v * 46.0 + d * 3.2
				var n := int(floor(s))
				var f := s - n + jit[n % 200]
				var width := 0.5 * (1.0 - d * 0.35)
				if f > 0.0 and f < width and d < 0.97 - absf(jit[(n * 7) % 200]) * 0.6:
					var g := 0.78 + 0.22 * (1.0 - d) + jit[(n * 3) % 200]
					var tipmix := clampf((d - 0.6) * 1.2, 0.0, 0.4)
					col = Color("#4f7d2c").lerp(Color("#9aa450"), tipmix) * g
					col.a = 1.0
			img.set_pixel(px, py, col)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.75
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

## Bark: stacked rings of diamond-shaped leaf scars.
static func bark_material() -> StandardMaterial3D:
	var S := 64
	var img := Image.create(S, S, true, Image.FORMAT_RGB8)
	for py in S:
		for px in S:
			var u := float(px) / S
			var v := float(py) / S
			# two offset rows of scars per tile
			var row := int(v * 2.0)
			var ou := fposmod(u * 4.0 + row * 0.5, 1.0)
			var ov := fposmod(v * 2.0, 1.0)
			var dd := absf(ou - 0.5) * 1.3 + absf(ov - 0.55) * 1.0
			var edge := clampf((dd - 0.42) * 6.0, 0.0, 1.0)
			var c := Color("#8a6a48").lerp(Color("#4e3a28"), edge)
			if ov < 0.1:
				c = c.darkened(0.35)
			img.set_pixel(px, py, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	return m

static func build(B: MeshBatch, M: Dictionary, rnd: U.Seeded, base: Vector3, h: float) -> void:
	if _trunk == null:
		_trunk = U.cyl(0.19, 0.27, 1.0, 10)
		_boot = U.cyl(0.34, 0.22, 1.0, 10)
		_date = U.sphere(0.2, 7, 4)
	var lean := Vector3(rnd.rr(-0.05, 0.05), 0, rnd.rr(-0.05, 0.05))
	var axis := (Vector3.UP + lean).normalized()
	var tb := Basis(Vector3.UP.cross(axis).normalized(), Vector3.UP.angle_to(axis)) if lean.length() > 0.001 else Basis.IDENTITY
	var tone := rnd.rr(0.9, 1.08)
	var bark := Color(tone, tone, tone)
	B.add_mesh(_trunk, M.palm_bark, Transform3D(tb * Basis.from_scale(Vector3(1, h, 1)), base + axis * (h / 2)), bark, Vector2(3, h * 1.6))
	var top := base + axis * h
	B.add_mesh(_boot, M.palm_bark, Transform3D(tb * Basis.from_scale(Vector3(1, 0.7, 1)), top - axis * 0.15), bark * Color(0.85, 0.8, 0.75), Vector2(3, 1.2))
	var frond := frond_mesh()
	var green := Color(rnd.rr(0.9, 1.05), rnd.rr(0.95, 1.08), rnd.rr(0.9, 1.0))
	var spin := rnd.rr(0, TAU)
	# dry fronds hanging under the crown
	for i in 3:
		var ang := spin + i * 2.1 + rnd.rr(-0.3, 0.3)
		var L := rnd.rr(2.2, 2.8)
		var bas := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, 1.25 + rnd.rr(0, 0.25))
		B.add_mesh(frond, M.palm_frond, Transform3D(bas.scaled(Vector3(L, L, L)), top - axis * 0.25), Color("#a08a5a"))
	# lower tier: wide, drooping
	for i in 9:
		var ang := spin + i * TAU / 9.0 + rnd.rr(-0.15, 0.15)
		var L := rnd.rr(3.0, 3.6)
		var bas := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, rnd.rr(0.35, 0.6))
		B.add_mesh(frond, M.palm_frond, Transform3D(bas.scaled(Vector3(L, L, L)), top), green)
	# upper tier: younger fronds, rising
	for i in 6:
		var ang := spin + (i + 0.5) * TAU / 6.0 + rnd.rr(-0.2, 0.2)
		var L := rnd.rr(2.4, 3.0)
		var bas := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, rnd.rr(-0.55, -0.25))
		B.add_mesh(frond, M.palm_frond, Transform3D(bas.scaled(Vector3(L, L, L)), top + axis * 0.1), green * Color(1.05, 1.08, 1.0))
	# date clusters on some palms
	if rnd.next() < 0.5:
		for i in 3:
			var ang := spin + i * 2.2
			var p := top + Vector3(cos(ang) * 0.35, -0.35, sin(ang) * 0.35)
			B.add_mesh(_date, M.plain, Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1.4, 1)), p), Color("#b0641c"))

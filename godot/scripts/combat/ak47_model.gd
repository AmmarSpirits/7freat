class_name AK47Model
## AK-47 (AKM pattern) built from real proportions: 880 mm overall, 415 mm barrel. Stamped receiver with
## ribbed dust cover and rivets, laminated wood stock and handguards (procedural grain), bakelite pistol
## grip and curved "plum" magazine, gas tube, front sight with protective ears, slant muzzle brake, leaf
## rear sight, selector lever, trigger guard, cleaning rod and sling swivels.
## Model space: +Z = muzzle direction, +Y = up, right side = -X; origin where the grip meets the receiver.
## Static parts are merged into one mesh per material (5 draw calls); the magazine and the charging
## handle are separate nodes so reloads can animate them.

const MUZZLE := Vector3(0, 0.008, 0.605)
const GRIP_R := Vector3(0.0, -0.078, -0.045)     # right palm on the pistol grip
const GRIP_L := Vector3(0.0, -0.022, 0.255)      # left palm under the handguard
const EJECT := Vector3(-0.026, 0.032, 0.03)      # ejection port (right side)
const MAG_AT := Vector3(0, -0.028, 0.072)        # magazine catch (magazine node origin)
const HANDLE_AT := Vector3(-0.028, 0.03, 0.085)  # charging handle (right side)
const BUTT := Vector3(0, -0.062, -0.437)         # centre of the butt plate
const SIGHT := Vector3(0, 0.072, 0.15)           # rear sight notch

static var _mats := {}

static func mats() -> Dictionary:
	if not _mats.is_empty():
		return _mats
	var rough := NoiseTexture2D.new()
	rough.width = 128
	rough.height = 128
	rough.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.09
	fn.fractal_octaves = 3
	rough.noise = fn
	var steel := StandardMaterial3D.new()          # blued, handled steel: satin with worn patches
	steel.albedo_color = Color("#26292d")
	steel.metallic = 0.82
	steel.roughness = 0.45
	steel.roughness_texture = rough
	steel.uv1_triplanar = true
	steel.uv1_scale = Vector3(14, 14, 14)
	var worn := StandardMaterial3D.new()           # bare steel at wear points (muzzle, sight, bolt)
	worn.albedo_color = Color("#7b8086")
	worn.metallic = 0.92
	worn.roughness = 0.28
	var wood := StandardMaterial3D.new()           # laminated birch, red-brown varnish
	wood.albedo_texture = _wood_tex()
	wood.albedo_color = Color(1, 1, 1)
	wood.roughness = 0.42
	wood.clearcoat_enabled = true
	wood.clearcoat = 0.35
	wood.clearcoat_roughness = 0.35
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3(3.2, 3.2, 3.2)
	var bakelite := StandardMaterial3D.new()       # orange-plum bakelite (grip, magazine)
	bakelite.albedo_color = Color("#6f2c12")
	bakelite.roughness = 0.38
	bakelite.roughness_texture = rough
	bakelite.uv1_triplanar = true
	bakelite.uv1_scale = Vector3(10, 10, 10)
	bakelite.clearcoat_enabled = true
	bakelite.clearcoat = 0.2
	_mats = {"steel": steel, "worn": worn, "wood": wood, "bakelite": bakelite}
	return _mats

## wood grain: long growth rings with slight waviness and laminate glue lines
static func _wood_tex() -> ImageTexture:
	var w := 64
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	var dark := Color("#4a1f0c")
	var light := Color("#9a4a22")
	for y in h:
		for x in w:
			var n := fn.get_noise_2d(x * 3.0, y * 0.4)
			var ring := 0.5 + 0.5 * sin((x + n * 9.0) * 0.55)
			var lam := 1.0 if (x % 16) == 0 else 0.0
			var c := dark.lerp(light, clampf(ring * 0.75 + n * 0.3 + 0.15, 0, 1)).darkened(lam * 0.35)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Skins the rifle onto a character skeleton: every rifle mesh is copied into a skinned mesh bound to the
## rifle's socket bones (`weapon` under hand.R, with `weapon_mag` and `weapon_handle` under it), so the rifle
## is drawn through the same skeleton as the hands and moves with them exactly on every rendered frame.
## The original mesh nodes are hidden; the node tree stays for gameplay points (muzzle, ejection port).
## bones = {"weapon": idx, "weapon_mag": idx, "weapon_handle": idx}. Returns the skinned MeshInstance3Ds.
static func skin_to(model: Dictionary, skel: Skeleton3D) -> Array:
	var parts := [[model.mag, "weapon_mag"], [model.handle, "weapon_handle"], [model.root, "weapon"]]
	var skin := Skin.new()
	var bind := {}
	for pr in parts:
		bind[pr[1]] = skin.get_bind_count()
		skin.add_named_bind(pr[1], Transform3D.IDENTITY)   # vertices are authored in each part's own frame
	var out := []
	var stack: Array = [model.root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not n is MeshInstance3D:
			continue
		var mi: MeshInstance3D = n
		# the part this mesh belongs to and the mesh's transform inside that part
		var part: Node3D = model.root
		var bone := "weapon"
		var rel := mi.transform
		var q: Node = mi.get_parent()
		while q != null:
			var hit := false
			for pr in parts:
				if q == pr[0]:
					part = pr[0]
					bone = pr[1]
					hit = true
			if hit:
				break
			rel = (q as Node3D).transform * rel
			q = q.get_parent()
		var src: Mesh = mi.mesh
		var am := ArrayMesh.new()
		for si in src.get_surface_count():
			var arr := src.surface_get_arrays(si)
			var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var NV = arr[Mesh.ARRAY_NORMAL]
			var TG = arr[Mesh.ARRAY_TANGENT]
			for i in V.size():
				V[i] = rel * V[i]
			arr[Mesh.ARRAY_VERTEX] = V
			if NV is PackedVector3Array:
				for i in NV.size():
					NV[i] = (rel.basis * NV[i]).normalized()
				arr[Mesh.ARRAY_NORMAL] = NV
			if TG is PackedFloat32Array:
				for i in range(0, TG.size(), 4):
					var tv := (rel.basis * Vector3(TG[i], TG[i + 1], TG[i + 2])).normalized()
					TG[i] = tv.x
					TG[i + 1] = tv.y
					TG[i + 2] = tv.z
				arr[Mesh.ARRAY_TANGENT] = TG
			var B := PackedInt32Array()
			var W := PackedFloat32Array()
			B.resize(V.size() * 4)
			W.resize(V.size() * 4)
			for i in V.size():
				B[i * 4] = bind[bone]
				W[i * 4] = 1.0
			arr[Mesh.ARRAY_BONES] = B
			arr[Mesh.ARRAY_WEIGHTS] = W
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var sm := src.surface_get_material(si)
			if sm:
				am.surface_set_material(si, sm)
		var sk_mi := MeshInstance3D.new()
		sk_mi.name = "Skinned_" + mi.name
		sk_mi.mesh = am
		sk_mi.material_override = mi.material_override
		sk_mi.skin = skin
		skel.add_child(sk_mi)
		sk_mi.skeleton = sk_mi.get_path_to(skel)
		mi.visible = false
		out.append(sk_mi)
	return out

class _Merge:
	var tools := {}
	func add(key: String, mesh: Mesh, xf := Transform3D.IDENTITY) -> void:
		if not tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = st
		# copy vertex by vertex with one consistent format (append_from mixes formats: extruded meshes
		# carry no tangents, primitives do, and the merged surface came out corrupted)
		var st: SurfaceTool = tools[key]
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var N = arr[Mesh.ARRAY_NORMAL]
			var T = arr[Mesh.ARRAY_TEX_UV]
			var I = arr[Mesh.ARRAY_INDEX]
			var idx: PackedInt32Array = I if I is PackedInt32Array and I.size() > 0 else PackedInt32Array(range(V.size()))
			for i in idx:
				st.set_normal((xf.basis * (N[i] if N is PackedVector3Array and N.size() > i else Vector3.UP)).normalized())
				st.set_uv(T[i] if T is PackedVector2Array and T.size() > i else Vector2.ZERO)
				st.add_vertex(xf * V[i])
	func build(parent: Node3D, M: Dictionary) -> void:
		for k in tools:
			var st: SurfaceTool = tools[k]
			st.generate_tangents()
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = M[k]
			mi.name = "AK_" + k
			parent.add_child(mi)

static func _ex(pts: Array, half_w: float, bev: float) -> ArrayMesh:
	var p := PackedVector2Array()
	for q in pts:
		p.append(Vector2(q[0], q[1]))
	return TruckModel.extrude(p, -half_w, half_w, bev)

## cylinder along +Z centred at c
static func _zc(r0: float, r1: float, z0: float, z1: float, seg := 14) -> Array:
	var m := U.cyl(r1, r0, z1 - z0, seg)
	return [m, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, (z0 + z1) / 2))]

static func _at(arr: Array, off: Vector3, sc := Vector3.ONE) -> Transform3D:
	var xf: Transform3D = arr[1]
	return Transform3D(xf.basis.scaled(sc), xf.origin + off)

## Returns {root, mag, handle, muzzle(Node3D), eject(Node3D)}
static func build() -> Dictionary:
	var M := mats()
	var root := Node3D.new()
	root.name = "AK47"
	var G := _Merge.new()
	# --- receiver: stamped body with the magazine-well lip and front trunnion
	G.add("steel", _ex([[-0.165, -0.026], [0.03, -0.026], [0.04, -0.034], [0.108, -0.034], [0.125, -0.022], [0.128, 0.03], [0.1, 0.038], [-0.16, 0.038], [-0.165, 0.03]], 0.0225, 0.0025))
	# dust cover: rounded top with three stamped ribs and the rear release button
	var cover := U.cyl(0.0235, 0.0235, 0.262, 16)
	G.add("steel", cover, Transform3D(Basis(Vector3.RIGHT, PI / 2).scaled(Vector3(1, 0.55, 1)), Vector3(0, 0.038, -0.03)))
	for z in [-0.12, -0.07, -0.02]:
		G.add("steel", U.box(0.049, 0.004, 0.006), Transform3D(Basis.IDENTITY, Vector3(0, 0.05, z)))
	G.add("worn", U.cyl(0.007, 0.007, 0.012, 10), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.036, -0.168)))
	# rivets on both sides
	for sx in [-1.0, 1.0]:
		for rv in [[-0.13, -0.012], [-0.1, -0.012], [0.09, -0.016], [0.112, 0.0], [0.112, 0.018], [-0.02, -0.016]]:
			G.add("worn", U.sphere(0.0032, 6, 4), Transform3D(Basis.IDENTITY, Vector3(sx * 0.0228, rv[1], rv[0])))
	# rear sight block + leaf + notch
	G.add("steel", U.box(0.034, 0.03, 0.05), Transform3D(Basis.IDENTITY, Vector3(0, 0.047, 0.148)))
	G.add("worn", U.box(0.02, 0.004, 0.06), Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3(0, 0.064, 0.148)))
	G.add("worn", U.box(0.022, 0.008, 0.004), Transform3D(Basis.IDENTITY, Vector3(0, 0.068, 0.12)))
	# --- stock: classic dropped butt
	G.add("wood", _ex([[-0.165, 0.03], [-0.165, -0.026], [-0.25, -0.066], [-0.35, -0.1], [-0.43, -0.131], [-0.435, -0.122], [-0.435, -0.004], [-0.43, 0.004], [-0.3, 0.017]], 0.0205, 0.005))
	G.add("steel", _ex([[-0.432, 0.006], [-0.432, -0.134], [-0.44, -0.134], [-0.442, -0.125], [-0.442, -0.003], [-0.44, 0.006]], 0.0225, 0.002))
	G.add("worn", U.box(0.012, 0.012, 0.002), Transform3D(Basis.IDENTITY, Vector3(0, -0.04, -0.4425)))   # trap door catch
	# --- pistol grip (bakelite) with finger swell
	G.add("bakelite", _ex([[-0.034, -0.026], [0.006, -0.026], [-0.012, -0.06], [-0.022, -0.082], [-0.036, -0.112], [-0.05, -0.138], [-0.074, -0.143], [-0.08, -0.132], [-0.066, -0.1], [-0.052, -0.06]], 0.0155, 0.0055))
	# --- trigger guard (U) and trigger
	G.add("steel", _ex([[0.0, -0.026], [0.0, -0.06], [0.05, -0.06], [0.054, -0.034], [0.048, -0.034], [0.045, -0.054], [0.006, -0.054], [0.006, -0.026]], 0.004, 0.001))
	G.add("worn", U.box(0.006, 0.022, 0.005), Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, -0.04, 0.022)))
	# --- selector lever on the right side
	G.add("steel", U.box(0.003, 0.01, 0.15), Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3(-0.0245, 0.022, -0.06)))
	G.add("steel", U.box(0.004, 0.022, 0.014), Transform3D(Basis.IDENTITY, Vector3(-0.0248, 0.012, 0.012)))
	# --- barrel, gas system, handguards
	G.add("steel", _zc(0.0118, 0.0118, 0.125, 0.555)[0], _at(_zc(0.0118, 0.0118, 0.125, 0.555), Vector3(0, 0.008, 0)))
	G.add("steel", _zc(0.0105, 0.0105, 0.18, 0.375)[0], _at(_zc(0.0105, 0.0105, 0.18, 0.375), Vector3(0, 0.037, 0)))
	G.add("steel", U.box(0.03, 0.052, 0.03), Transform3D(Basis.IDENTITY, Vector3(0, 0.024, 0.385)))          # gas block
	G.add("steel", U.box(0.022, 0.016, 0.02), Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0, 0.05, 0.398)))
	G.add("wood", _ex([[0.158, 0.016], [0.158, -0.03], [0.2, -0.038], [0.25, -0.041], [0.32, -0.037], [0.348, -0.03], [0.348, 0.016]], 0.0245, 0.008))
	for z in [0.2, 0.235, 0.27, 0.305]:   # palm-swell grooves
		G.add("steel", U.box(0.05, 0.003, 0.004), Transform3D(Basis.IDENTITY, Vector3(0, -0.0395, z)))
	var ug := _zc(0.0195, 0.0195, 0.19, 0.335, 14)
	G.add("wood", ug[0], _at(ug, Vector3(0, 0.038, 0), Vector3(1.18, 1, 1)))
	for z in [0.155, 0.352]:   # handguard retainers
		G.add("steel", U.box(0.054, 0.05, 0.01), Transform3D(Basis.IDENTITY, Vector3(0, -0.012, z)))
	# --- front sight: base, tower with protective ears, post, bayonet lug, cleaning rod
	G.add("steel", _zc(0.016, 0.016, 0.505, 0.535)[0], _at(_zc(0.016, 0.016, 0.505, 0.535), Vector3(0, 0.008, 0)))
	G.add("steel", U.box(0.014, 0.05, 0.026), Transform3D(Basis.IDENTITY, Vector3(0, 0.035, 0.52)))
	for sx in [-1.0, 1.0]:
		G.add("steel", U.box(0.003, 0.04, 0.022), Transform3D(Basis(Vector3.BACK, sx * 0.12), Vector3(sx * 0.012, 0.068, 0.52)))
	G.add("worn", U.cyl(0.0018, 0.0018, 0.026, 6), Transform3D(Basis.IDENTITY, Vector3(0, 0.07, 0.52)))
	G.add("steel", U.box(0.01, 0.012, 0.02), Transform3D(Basis.IDENTITY, Vector3(0, -0.012, 0.52)))
	var rod := _zc(0.0028, 0.0028, 0.35, 0.53, 6)
	G.add("worn", rod[0], _at(rod, Vector3(0, -0.012, 0)))
	# --- slant muzzle brake
	var br := _zc(0.0138, 0.0138, 0.555, 0.6, 14)
	G.add("worn", br[0], _at(br, Vector3(0, 0.008, 0)))
	G.add("steel", U.box(0.026, 0.012, 0.03), Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0.0, 0.016, 0.592)))
	# --- sling swivels
	G.add("worn", U.cyl(0.008, 0.008, 0.002, 10), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-0.022, 0.0, 0.5)))
	G.add("worn", U.cyl(0.008, 0.008, 0.002, 10), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-0.021, -0.03, -0.24)))
	G.build(root, M)
	# --- magazine (separate node: reloads): 30-round curved, ribbed, with floor plate
	var mag := Node3D.new()
	mag.name = "Magazine"
	mag.position = MAG_AT
	root.add_child(mag)
	var MG := _Merge.new()
	MG.add("bakelite", _mag_mesh())
	for s in [0.25, 0.5, 0.75]:
		var c := _mag_center(s)
		var t := _mag_tangent(s)
		MG.add("bakelite", U.box(0.031, 0.006, 0.07), Transform3D(Basis(Vector3.RIGHT, atan2(-t.z, -t.y)), c))
	var cb := _mag_center(1.0)
	MG.add("steel", U.box(0.032, 0.008, 0.07), Transform3D(Basis(Vector3.RIGHT, atan2(-_mag_tangent(1.0).z, -_mag_tangent(1.0).y)), cb + Vector3(0, -0.004, 0)))
	MG.add("steel", U.box(0.03, 0.01, 0.014), Transform3D(Basis.IDENTITY, Vector3(0, 0.0, -0.028)))   # catch lug
	MG.build(mag, M)
	# --- charging handle (bolt carrier lug): pulls back on reload, kicks on each shot
	var handle := Node3D.new()
	handle.name = "ChargingHandle"
	handle.position = HANDLE_AT
	root.add_child(handle)
	U.mesh_node(U.box(0.026, 0.012, 0.016), M.worn, Vector3(-0.006, 0, 0), handle)
	U.mesh_node(U.cyl(0.008, 0.008, 0.012, 10), M.worn, Vector3(-0.022, 0, 0), handle).rotation.z = PI / 2
	var muzzle := Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = MUZZLE
	root.add_child(muzzle)
	var eject := Node3D.new()
	eject.name = "Eject"
	eject.position = EJECT
	root.add_child(eject)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return {"root": root, "mag": mag, "handle": handle, "muzzle": muzzle, "eject": eject}

## magazine spine (relative to the catch): 0.215 m drop, curving 0.11 m forward
static func _mag_center(s: float) -> Vector3:
	return Vector3(0, -0.215 * s, 0.11 * pow(s, 1.45))

static func _mag_tangent(s: float) -> Vector3:
	var a := _mag_center(maxf(0.0, s - 0.01))
	var b := _mag_center(minf(1.0, s + 0.01))
	return (b - a).normalized()

static func _mag_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	var rings := []
	for i in n + 1:
		var s := float(i) / n
		var c := _mag_center(s)
		var t := _mag_tangent(s)
		var fwd := Vector3(0, -t.z, t.y).normalized() * -1.0   # perpendicular to the spine in the y-z plane
		if fwd.z < 0:
			fwd = -fwd
		var depth := lerpf(0.062, 0.068, s) * 0.5
		var hw := 0.0145
		rings.append([c + fwd * depth + Vector3(hw, 0, 0), c + fwd * depth - Vector3(hw, 0, 0), c - fwd * depth - Vector3(hw, 0, 0), c - fwd * depth + Vector3(hw, 0, 0)])
	for i in n:
		var A: Array = rings[i]
		var B: Array = rings[i + 1]
		for k in 4:
			var j := (k + 1) % 4
			var q := [A[k], A[j], B[j], B[k]]
			# same convention as TruckModel.extrude: (q1-q0)x(q3-q0) points inward, normal outward
			var mid: Vector3 = (A[0] + A[2]) * 0.5
			var outv: Vector3 = (q[0] + q[2]) * 0.5 - mid
			if (q[1] - q[0]).cross(q[3] - q[0]).dot(outv) > 0:
				q = [q[0], q[3], q[2], q[1]]
			var nrm: Vector3 = -(q[1] - q[0]).cross(q[3] - q[0]).normalized()
			for t in [[0, 1, 2], [0, 2, 3]]:
				for v in t:
					st.set_normal(nrm)
					st.add_vertex(q[v])
	st.index()
	return st.commit()

extends RefCounted
## Visual audit: walks every visible GeometryInstance3D in the scene and reports rendering defects that
## can be found from data rather than by eye:
## - surfaces with no material at all (Godot draws its plain default material),
## - alpha-blended materials, grouped by owner, so solid parts using a see-through material stand out,
## - ShaderMaterials whose shader declares a sampler2D that has no texture set,
## - StandardMaterial3D texture slots enabled without a texture (normal / ORM maps flagged on but empty),
## - extrusions whose side faces failed to triangulate (holes), and degenerate (zero-size) meshes.

static func run(root: Node) -> Dictionary:
	var out := {"solid_alpha": {}, "flipped": {}, "_seen": {}, "no_material": {}, "alpha": {}, "unset_sampler": {}, "empty_slot": {}, "degenerate": {}, "meshes": 0, "surfaces": 0}
	_walk(root, out)
	var holes := 0
	for e in TruckModel.extrude_stats:
		if int(e[1]) != int(e[0]) - 2:
			holes += 1
	out.extrude_holes = holes
	out.extrusions = TruckModel.extrude_stats.size()
	out.batch_flips = MeshBatch.flip_audit.size()
	out.ok = holes == 0 and out.flipped.is_empty() and out.solid_alpha.is_empty() and out.no_material.is_empty() and out.unset_sampler.is_empty() and out.empty_slot.is_empty() and out.degenerate.is_empty() and out.batch_flips == 0
	return out

static func _owner_name(n: Node) -> String:
	# a readable owner: the first two ancestors with a script or a meaningful name
	var parts := []
	var c: Node = n
	while c != null and parts.size() < 3:
		var nm := String(c.name)
		if not nm.begins_with("@") and not nm.is_empty():
			parts.push_front(nm)
		c = c.get_parent()
	return "/".join(parts)

static func _note(d: Dictionary, key: String) -> void:
	d[key] = int(d.get(key, 0)) + 1

static func _walk(n: Node, out: Dictionary) -> void:
	if n is Node3D and not (n as Node3D).visible:
		return
	if n is MeshInstance3D:
		_mesh(n, out)
	elif n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
		_check_mesh(n, n.multimesh.mesh, out)
	for c in n.get_children():
		_walk(c, out)

static func _mesh(mi: MeshInstance3D, out: Dictionary) -> void:
	if mi.mesh == null:
		return
	_check_mesh(mi, mi.mesh, out)

static func _check_mesh(gi: GeometryInstance3D, mesh: Mesh, out: Dictionary) -> void:
	out.meshes += 1
	var who := _owner_name(gi)
	var aabb := mesh.get_aabb()
	if aabb.size.length() < 1e-5 and not mesh is ImmediateMesh:
		_note(out.degenerate, who)
	for s in mesh.get_surface_count():
		out.surfaces += 1
		var m: Material = gi.material_override
		if m == null and gi is MeshInstance3D:
			m = (gi as MeshInstance3D).get_surface_override_material(s)
		if m == null:
			m = mesh.surface_get_material(s)
		if m == null:
			_note(out.no_material, who)
			continue
		_winding(gi, mesh, s, m, who, out)
		_material(m, who + " <%s %.1fx%.1fx%.1f>" % [gi.name, aabb.size.x, aabb.size.y, aabb.size.z], out)

## Godot draws a triangle's front side for clockwise winding; the vertex normals say which side is the
## outside. Count triangles whose winding disagrees with their normals: those are culled when seen
## from outside (a see-through hole) and lit from the wrong side. Materials with culling off are skipped.
static var _sign := 0.0
static func _tri_sign() -> float:
	if _sign == 0.0:
		var bm := BoxMesh.new()
		var a := bm.get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var tot := 0.0
		for t in range(0, idx.size(), 3):
			var g := (v[idx[t + 1]] - v[idx[t]]).cross(v[idx[t + 2]] - v[idx[t]])
			tot += g.dot(nn[idx[t]])
		_sign = signf(tot)
	return _sign

static func _winding(gi: GeometryInstance3D, mesh: Mesh, s: int, m: Material, who: String, out: Dictionary) -> void:
	if m is BaseMaterial3D and (m as BaseMaterial3D).cull_mode != BaseMaterial3D.CULL_BACK:
		return
	if m is ShaderMaterial and m.shader and "cull_disabled" in m.shader.code:
		return
	if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
		return
	var key := "%d:%d" % [mesh.get_rid().get_id(), s]
	if out._seen.has(key):
		return
	out._seen[key] = true
	var r := flipped(mesh, s)
	var bad := r.x
	var tris := r.y
	# sculpted characters have a few sliver triangles in seams (cm² in total); flag real inversions only
	if tris > 0 and bad * 100 > tris:
		_note(out.flipped, "%s <%s %s %s aabb %s> %d/%d tris" % [who, gi.name, mesh.get_class(), str(m.albedo_color.to_html(false)) if m is BaseMaterial3D else m.get_class(), str(mesh.get_aabb()), bad, tris])

static func _material(m: Material, who: String, out: Dictionary) -> void:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS] and b.albedo_color.a >= 0.95 and b.albedo_texture == null and not b.vertex_color_use_as_albedo:
			_note(out.solid_alpha, who)
		if b.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS]:
			_note(out.alpha, "%s  [a=%.2f col=%s tex=%s cull=%d depth=%d]" % [who, b.albedo_color.a, b.albedo_color.to_html(false), str(b.albedo_texture.resource_path.get_file() if b.albedo_texture else "-"), b.cull_mode, b.depth_draw_mode])
		var slots := [[b.normal_enabled, b.normal_texture, "normal"], [b.emission_enabled and b.emission_texture == null and b.emission == Color.BLACK, null, "emission(black)"],
			[b.heightmap_enabled, b.heightmap_texture, "height"], [b.rim_enabled and false, null, "rim"]]
		for sl in slots:
			if sl[0] and sl[1] == null:
				_note(out.empty_slot, "%s  %s" % [who, sl[2]])
	elif m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader == null:
			_note(out.unset_sampler, "%s  (no shader)" % who)
			return
		for u in sm.shader.get_shader_uniform_list():
			if int(u.type) == TYPE_OBJECT and "Texture" in String(u.hint_string):
				var v = sm.get_shader_parameter(u.name)
				if v == null and not _has_default(sm.shader, u.name):
					_note(out.unset_sampler, "%s  %s" % [who, u.name])
	if m.next_pass:
		_material(m.next_pass, who, out)

## samplers with a hint (hint_normal, source_color, ...) fall back to a sensible default texture; plain
## "uniform sampler2D x;" without any hint samples black/white zero — those are the real bugs
static func _has_default(sh: Shader, uname: String) -> bool:
	var re := RegEx.create_from_string("uniform\\s+sampler2D\\s+" + uname + "\\s*:\\s*([a-z_, ()0-9.]+)")
	var r := re.search(sh.code)
	return r != null and ("hint_" in r.get_string(1) or "source_color" in r.get_string(1))

static func report(out: Dictionary) -> String:
	var lines := ["VISUAL AUDIT: %d meshes, %d surfaces, %d extrusions (%d with holes)" % [out.meshes, out.surfaces, out.extrusions, out.extrude_holes]]
	for k in ["flipped", "solid_alpha", "no_material", "unset_sampler", "empty_slot", "degenerate", "alpha"]:
		var d: Dictionary = out[k]
		lines.append("  %s: %d kinds" % [k, d.size()])
		var keys := d.keys()
		keys.sort()
		for key in keys:
			lines.append("     %4d  %s" % [d[key], key])
	lines.append("  MeshBatch pieces with inverted faces (caller line: flipped/tris):")
	for k in MeshBatch.flip_audit:
		lines.append("     %s  %d/%d" % [k, MeshBatch.flip_audit[k][0], MeshBatch.flip_audit[k][1]])
	return "\n".join(lines)

## [flipped triangles, triangles] of one surface
static func flipped(mesh: Mesh, s: int) -> Vector2i:
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nn = a[Mesh.ARRAY_NORMAL]
	if nn == null or (nn as PackedVector3Array).size() != v.size():
		return Vector2i.ZERO
	var idx = a[Mesh.ARRAY_INDEX]
	var count := v.size() if idx == null or (idx as PackedInt32Array).is_empty() else (idx as PackedInt32Array).size()
	var bad := 0
	var tris := 0
	var sg := _tri_sign()
	for t in range(0, count, 3):
		var i0 := t; var i1 := t + 1; var i2 := t + 2
		if idx != null and not (idx as PackedInt32Array).is_empty():
			i0 = idx[t]; i1 = idx[t + 1]; i2 = idx[t + 2]
		var g := (v[i1] - v[i0]).cross(v[i2] - v[i0])
		if g.length_squared() < 1e-12:
			continue
		tris += 1
		var vn: Vector3 = nn[i0] + nn[i1] + nn[i2]
		if g.normalized().dot(vn.normalized()) * sg < -0.2:
			bad += 1
	return Vector2i(bad, tris)

## each mesh-building helper on its own
static func unit() -> String:
	var B := MeshBatch.new()
	var cases := {
		"BoxMesh": U.box(1, 1, 1), "U.cyl": U.cyl(0.3, 0.3, 0.2, 12), "U.cyl cone": U.cyl(0.0, 0.3, 0.4, 12), "U.sphere": U.sphere(0.3), "hemisphere": U.sphere(0.3, 16, 8, true), "capsule": U.capsule(0.2, 1.0),
		"rbox r.02": Furniture.rbox(1, 0.5, 0.3, 0.02), "rbox r.08": Furniture.rbox(1, 0.5, 0.3, 0.08), "rbox thin": Furniture.rbox(0.03, 0.035, 0.15, 0.01),
		"extrude box bev0": TruckModel.extrude(PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), -0.5, 0.5, 0.0),
		"extrude box bev.05": TruckModel.extrude(PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), -0.5, 0.5, 0.05),
		"extrude cw": TruckModel.extrude(PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]), -0.5, 0.5, 0.05),
		"plate": CarModel.plate_mesh(0),
	}
	var tor := TorusMesh.new()
	tor.inner_radius = 0.2
	tor.outer_radius = 0.33
	cases["TorusMesh"] = tor
	var pr := PrismMesh.new()
	cases["PrismMesh"] = pr
	var pl := PlaneMesh.new()
	cases["PlaneMesh"] = pl
	var qm := QuadMesh.new()
	cases["QuadMesh"] = qm
	var lines := ["HELPER WINDING:"]
	for k in cases:
		var m: Mesh = cases[k]
		var r := flipped(m, 0)
		lines.append("   %-20s %d/%d flipped" % [k, r.x, r.y])
	return "\n".join(lines)

## UI strings in the game scripts that have no Arabic translation (they would show in English in the
## Arabic UI). Scans the script sources; returns [] when the sources aren't readable (exported build).
static func untranslated() -> Array:
	var re := RegEx.create_from_string("(?:UIKit\\.(?:btn|lbl|para)|I18n\\.t|_head|_prompt|toast|notify|_hint)\\(\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
	var latin := RegEx.create_from_string("[A-Za-z]{2}")
	var arabic := RegEx.create_from_string("[\\x{0600}-\\x{06FF}]")
	var out := []
	var dirs := ["res://scripts"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		if d.ends_with("/dev"):
			continue
		var da := DirAccess.open(d)
		if da == null:
			continue
		for sub in da.get_directories():
			dirs.append(d + "/" + sub)
		for f in da.get_files():
			if not f.ends_with(".gd") or f == "i18n.gd":
				continue
			var txt := FileAccess.get_file_as_string(d + "/" + f)
			for m in re.search_all(txt):
				var k := m.get_string(1).c_unescape()
				if k == "English" or not latin.search(k) or arabic.search(k):
					continue
				if not I18n.AR.has(k):
					out.append("%s: %s" % [f, k])
	return out

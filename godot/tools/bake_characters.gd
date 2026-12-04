extends SceneTree
## Converts the sculptor's binaries (assets/characters/src/*.bin) into Godot mesh resources with
## automatic LODs (assets/characters/*.res). Run: godot --headless --path . --script tools/bake_characters.gd

func _init() -> void:
	var dir := DirAccess.open("res://assets/characters/src")
	if dir == null:
		push_error("no assets/characters/src")
		quit(1)
		return
	var n := 0
	for f in dir.get_files():
		if not f.ends_with(".bin"):
			continue
		var mesh := load_bin("res://assets/characters/src/" + f)
		if mesh == null:
			continue
		var out := "res://assets/characters/" + f.get_basename() + ".res"
		var err := ResourceSaver.save(mesh, out, ResourceSaver.FLAG_COMPRESS)
		print("baked ", out, " err=", err)
		n += 1
	print("BAKE DONE ", n)
	quit(0)

func load_bin(path: String) -> ArrayMesh:
	var fh := FileAccess.open(path, FileAccess.READ)
	if fh.get_buffer(4).get_string_from_ascii() != "HCH2":
		push_error("bad header " + path)
		return null
	var nv := fh.get_32()
	var ni := fh.get_32()
	var pos := fh.get_buffer(nv * 12).to_float32_array()
	var nrm := fh.get_buffer(nv * 12).to_float32_array()
	var col := fh.get_buffer(nv * 16).to_float32_array()
	var uv := fh.get_buffer(nv * 8).to_float32_array()
	var uv2 := fh.get_buffer(nv * 8).to_float32_array()
	var bones := fh.get_buffer(nv * 16).to_int32_array()
	var weights := fh.get_buffer(nv * 16).to_float32_array()
	var idx := fh.get_buffer(ni * 4).to_int32_array()
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	var U := PackedVector2Array()
	var U2 := PackedVector2Array()
	V.resize(nv); N.resize(nv); C.resize(nv); U.resize(nv); U2.resize(nv)
	for i in nv:
		V[i] = Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2])
		N[i] = Vector3(nrm[i * 3], nrm[i * 3 + 1], nrm[i * 3 + 2])
		C[i] = Color(col[i * 4], col[i * 4 + 1], col[i * 4 + 2], col[i * 4 + 3])
		U[i] = Vector2(uv[i * 2], uv[i * 2 + 1])
		U2[i] = Vector2(uv2[i * 2], uv2[i * 2 + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_TEX_UV2] = U2
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
	im.generate_lods(25.0, 60.0, [])
	var m := im.get_mesh()
	m.resource_name = path.get_file().get_basename()
	return m

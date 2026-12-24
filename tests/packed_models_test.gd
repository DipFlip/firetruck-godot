extends SceneTree

# Run: Godot --headless --path . --script tests/packed_models_test.gd
var failures:=0

func _initialize() -> void:
	var smooth:=0
	var skinned:=0
	for file in DirAccess.get_files_at("res://assets/scenery"):
		file=file.trim_suffix(".remap")
		if not file.begins_with("blend_") or file.get_extension()!="res": continue
		var mesh:=load("res://assets/scenery/"+file) as ArrayMesh
		var format:=mesh.surface_get_format(0)
		var bends:=(format&Mesh.ARRAY_FORMAT_BONES)!=0
		smooth+=1
		if bends: skinned+=1
		# Desktop rendering tears a packed mesh apart as soon as a bone moves it.
		if bends: check((format&Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)==0,file+": a bending model is not packed")
		check(mesh.surface_get_array_len(0)<9000,file+": no unseen detail is shipped")
		check(mesh.surface_get_material(0)==null or mesh.surface_get_format(0)&Mesh.ARRAY_FORMAT_COLOR,file+": its paint survived")
	check(smooth==36 and skinned>=18,"Every Toy shapes level is present")
	upright_normals()
	print("PASSED" if failures==0 else "FAILED: %d"%failures)
	quit(failures)

func check(ok: bool, message: String) -> void:
	if not ok: failures+=1
	print(("PASS: " if ok else "FAIL: ")+message)

# The race paddock's thin paving is flat, so every upper normal must point up.
func upright_normals() -> void:
	var paddock: Node=load("res://assets/scenery/race_paddock.scn").instantiate()
	var flat:=0
	for batch in paddock.find_children("*","MeshInstance3D",true,false):
		if batch.mesh.get_aabb().size.y>.01: continue
		flat+=1
		var arrays: Array=batch.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var order: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var wrong:=0
		for i in range(0,order.size(),3):
			var face:=(vertices[order[i+2]]-vertices[order[i]]).cross(vertices[order[i+1]]-vertices[order[i]])
			if face.length()<1: continue
			for j in 3:
				if face.normalized().dot(normals[order[i+j]])<.98: wrong+=1
		check(wrong==0,"Flat paving is lit evenly (%s)"%batch.name)
	check(flat>0,"The paddock has flat paving to check")
	paddock.free()

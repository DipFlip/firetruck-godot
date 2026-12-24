extends SceneTree

# The blended toys are sculpted on a much finer grid than any screen shows:
# a tree has 67,000 triangles, and Godot swaps in its 8,500 triangle version
# before it is ever drawn. Keep only the levels that can appear, so the unseen
# ones are not downloaded or held in memory. Running it twice changes nothing.
# Godot --headless --path . --script tools/trim_blend_models.gd

# Largest simplification error, in metres, that stays under a pixel at the
# closest gameplay zoom on a 4K screen.
const LIMITS:={"person":.0095,"tree":.0065,"hydrant":.0025}

func _initialize() -> void:
	for file in DirAccess.get_files_at("res://assets/scenery"):
		if not file.begins_with("blend_") or file.get_extension()!="res": continue
		var path:="res://assets/scenery/"+file
		var mesh:=load(path) as ArrayMesh
		var limit: float=LIMITS[file.get_slice("_",1).trim_suffix("1")]
		var trimmed:=trim(mesh,limit)
		assert(ResourceSaver.save(trimmed,path,ResourceSaver.FLAG_COMPRESS)==OK)
		print(file,": ",mesh.surface_get_array_len(0)," -> ",trimmed.surface_get_array_len(0)," vertices, ",FileAccess.get_file_as_bytes(path).size()/1024," KB")
	quit()

static func trim(mesh: ArrayMesh, limit: float) -> ArrayMesh:
	var arrays:=mesh.surface_get_arrays(0)
	var surface:=RenderingServer.mesh_get_surface(mesh.get_rid(),0)
	var wide: bool=surface.index_data.size()/surface.index_count==4
	var base: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var coarser: Dictionary={}
	for lod in surface.get("lods",[]):
		var indices:=PackedInt32Array()
		if wide: indices=lod.index_data.to_int32_array()
		else:
			indices.resize(lod.index_data.size()/2)
			for i in indices.size(): indices[i]=lod.index_data.decode_u16(i*2)
		if lod.edge_length<=limit: base=indices
		else: coarser[lod.edge_length]=indices
	# Levels share one vertex list; keep the vertices any remaining level uses.
	var fresh:=PackedInt32Array()
	fresh.resize(surface.vertex_count)
	fresh.fill(-1)
	var kept:=PackedInt32Array()
	for indices in [base]+coarser.values():
		for i in indices:
			if fresh[i]<0:
				fresh[i]=kept.size()
				kept.append(i)
	var renumber:=func(indices: PackedInt32Array) -> PackedInt32Array:
		var result:=PackedInt32Array()
		result.resize(indices.size())
		for i in indices.size(): result[i]=fresh[indices[i]]
		return result
	var packed:=[]
	packed.resize(Mesh.ARRAY_MAX)
	for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
		if arrays[channel]==null: continue
		var source=arrays[channel]
		var width: int=source.size()/int(surface.vertex_count)
		var target=source.duplicate()
		target.resize(kept.size()*width)
		for i in kept.size():
			for j in width: target[i*width+j]=source[kept[i]*width+j]
		packed[channel]=target
	packed[Mesh.ARRAY_INDEX]=renumber.call(base)
	var lods: Dictionary={}
	for error in coarser: lods[error]=renumber.call(coarser[error])
	# Packed vertices are smaller still, but a skeleton cannot bend them: the
	# desktop renderer tears a packed person into giant shards.
	var material:=mesh.surface_get_material(0)
	if not packed[Mesh.ARRAY_BONES]: return load("res://scripts/props.gd").packed_mesh(packed,lods,material)
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,packed,[],lods)
	result.surface_set_material(0,material)
	return result

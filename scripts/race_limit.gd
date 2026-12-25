class_name RaceLimit
extends MeshInstance3D

# The ground where a lap stops counting, covered in warning stripes. They fade
# in around the truck well before it gets there, and are not drawn otherwise.
const TRUCK_WIDTH:=2.4
const STEP:=2.0
const EXTENT:=80.0 # Just under the wooden blocks around the mat.
var race: ToyRaceTrack
var strength:=0.0
var paint:=ShaderMaterial.new()

func _init(track: ToyRaceTrack) -> void:
	race=track
	name="LapLimit"
	paint.shader=preload("res://shaders/race_limit.gdshader")
	mesh=_zone()
	material_override=paint
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_meta("assembly_ignore",true)
	set_meta("omit_mat_print",true)
	hide()

# How strongly to warn: nothing until the truck's side is two and a half truck
# widths from the limit, everything once it is one width away.
static func warning(room: float) -> float:
	return 1-smoothstep(TRUCK_WIDTH*1.5,TRUCK_WIDTH*3.0,room)

func update(room: float, dt: float) -> void:
	var goal:=warning(room) if race.running else 0.0
	strength=lerpf(strength,goal,1-exp(-9*dt))
	visible=strength>.01
	if not visible: return
	paint.set_shader_parameter("strength",strength)
	paint.set_shader_parameter("truck",race.game.truck.global_position)

# A sheet over the ground wherever a square reaches beyond LAP_LIMIT. UV.x is
# how far past the limit a point lies, so the shader can cut a clean edge.
# Baked with the scenery, since it measures the distance to the track
# thousands of times.
func _zone() -> Mesh:
	var path:="res://assets/scenery/race_limit.res"
	var fingerprint:=str([2,RaceCourse.CONTROLS,ToyRaceTrack.LAP_LIMIT,STEP,EXTENT]).sha256_text()
	if not TownProps.bake_scenery and ResourceLoader.exists(path):
		var ready: Mesh=load(path)
		if ready.get_meta("fingerprint","")==fingerprint: return ready
	var count:=int(EXTENT*2/STEP)+1
	var beyond:=PackedFloat32Array()
	for z in count:
		for x in count: beyond.append(RaceCourse.distance_to_track(Vector2(x*STEP-EXTENT,z*STEP-EXTENT))-ToyRaceTrack.LAP_LIMIT)
	var vertices:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var used: Dictionary={}
	for z in count-1:
		for x in count-1:
			var corners: Array[int]=[z*count+x,z*count+x+1,(z+1)*count+x+1,(z+1)*count+x]
			if corners.all(func(i): return beyond[i]<=0): continue
			for i in [0,1,2,0,2,3]:
				var key: int=corners[i]
				if not used.has(key):
					used[key]=vertices.size()
					var foot:=Vector2(key%count,key/count)*STEP-Vector2.ONE*EXTENT
					vertices.append(Vector3(foot.x,minf(.03,float(RaceCourse.pond_surface(foot).height))+.05,foot.y))
					uvs.append(Vector2(beyond[key],0))
				indices.append(used[key])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_TEX_UV]=uvs
	arrays[Mesh.ARRAY_INDEX]=indices
	var sheet:=ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	sheet.set_meta("fingerprint",fingerprint)
	if TownProps.bake_scenery: assert(ResourceSaver.save(sheet,path,ResourceSaver.FLAG_COMPRESS)==OK,"Could not bake the lap limit")
	return sheet

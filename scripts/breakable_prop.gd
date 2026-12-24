class_name BreakableProp
extends RigidBody3D

const ANCHORED_MASK:=1|2|16|Playroom.WALL_LAYER
const LOOSE_MASK:=ANCHORED_MASK|8

# Shared gameplay values: levels supply positions and art, never duplicate
# knock-over thresholds, masses or return timing for the same prop type.
const SETTINGS:={
	"tree":{"impact":15.0,"mass":1.5},
	"hydrant":{"impact":8.0,"mass":.85,"respawn":5.0,"fade_out":1.0,"fade_in":.5},
	"lamp":{"impact":5.5,"mass":.48},
	"bench":{"impact":4.0,"mass":.55},
	"fence":{"impact":3.5,"mass":.45},
	"bush":{"impact":1.8,"mass":.16},
	"planter":{"impact":2.8,"mass":.3},
	"rail_sign":{"impact":4.5,"mass":.35},
	"camper":{"impact":9.0,"mass":1.8},
	"picnic_table":{"impact":4.0,"mass":.6},
	"tent":{"impact":3.0,"mass":.35},
	"parked_racer":{"impact":3.0,"mass":.8},
	"race_grill":{"impact":3.0,"mass":.6},
	"flower_pot":{"impact":2.0,"mass":.3},
	"traffic_cone":{"impact":1.5,"mass":.16},
	"tire_stack":{"impact":2.0,"mass":.4},
	"snowman":{"impact":2.2,"mass":.28},
	"snow_fence":{"impact":3.2,"mass":.42}
}
@export var impact_speed := 5.0
@export var respawn_seconds := 10.0
var fade_out_seconds:=2.0
var fade_in_seconds:=1.0
var ground_effect: PropGroundEffects
var game: Node3D
var kind := "prop"
var radius := .5
var home: Transform3D:
	set(value):
		home=value
		base=Vector2(home.origin.x,home.origin.z)
		_cache_sweep()
var base:=Vector2.ZERO
var meshes: Array[GeometryInstance3D] = []
var loose := false:
	set(value):
		loose=value
		_rest()
		if loose and is_instance_valid(ground_effect): ground_effect.wake()
var age := 0.0
var appearing := false:
	set(value):
		appearing=value
		_rest()
var watch: PropWatch
var protected_cat_tree := false
var locked := false
var spawn_shape: Shape3D
var spawn_offset := Vector3.ZERO
var sweep_inverse:=Transform3D.IDENTITY
var sweep_basis_inverse:=Basis.IDENTITY
var sweep_half:=Vector3.ZERO
var sweep_radius:=0.0

func _ready() -> void:
	var settings: Dictionary=SETTINGS.get(kind,{})
	impact_speed=settings.get("impact",impact_speed)
	mass=settings.get("mass",.6)
	respawn_seconds=settings.get("respawn",respawn_seconds)
	fade_out_seconds=settings.get("fade_out",fade_out_seconds)
	fade_in_seconds=settings.get("fade_in",fade_in_seconds)
	freeze=true
	freeze_mode=RigidBody3D.FREEZE_MODE_STATIC
	collision_layer=1
	collision_mask=ANCHORED_MASK
	continuous_cd=true
	linear_damp=.55
	angular_damp=.9
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_ON
	var mat:=PhysicsMaterial.new()
	mat.friction=.7
	mat.bounce=.14
	physics_material_override=mat
	process_physics_priority=-20
	_rest()

func _enter_tree() -> void:
	watch=game.get_node_or_null(PropWatch.NAME) as PropWatch if game else null
	if watch: watch.props.append(self)

func _exit_tree() -> void:
	if watch: watch.props.erase(self)
	watch=null

# An untouched prop does nothing until PropWatch sees the truck beside it.
func _rest() -> void:
	set_physics_process(loose or appearing or not watch)

func finish_setup() -> void:
	home=global_transform
	# These tumble as one piece and never change colour.
	if kind in ["lamp","bench","fence","planter","snow_fence","snowman"]: TownProps.weld_parts(self)
	meshes.clear()
	_collect_meshes(self)
	# Ground remnants belong to the fixture, including on future maps. They
	# live beside it so the water/stump stays at home as the body tumbles.
	if kind in ["tree","hydrant"] and not is_instance_valid(ground_effect):
		ground_effect=PropGroundEffects.new()
		ground_effect.prop=self
		get_parent().add_child(ground_effect)

func _cache_sweep() -> void:
	if not spawn_shape: return
	sweep_inverse=home.affine_inverse()
	sweep_basis_inverse=home.basis.inverse()
	sweep_half=(spawn_shape as BoxShape3D).size*.5+Vector3(.84,0,.84)
	sweep_radius=Vector2(sweep_half.x,sweep_half.z).length()+1.1

func _collect_meshes(node: Node) -> void:
	if node is GeometryInstance3D: meshes.append(node)
	for child in node.get_children(): _collect_meshes(child)

func _opacity(value: float) -> void:
	for mesh in meshes: mesh.transparency=1-value

func knock(velocity: Vector3) -> bool:
	var planar:=Vector3(velocity.x,0,velocity.z)
	if loose or locked or planar.length()<impact_speed or (protected_cat_tree and not game.cat_rescued): return false
	loose=true
	game.sounds.prop_impact(kind,global_position,planar.length())
	appearing=false
	age=0
	freeze=false
	sleeping=false
	linear_velocity=planar*.58+Vector3.UP*.65
	angular_velocity=Vector3.UP.cross(planar.normalized())*minf(4,planar.length()*.28)
	return true

func _physics_process(dt: float) -> void:
	if game.paused:
		if loose and not freeze: freeze=true
		return
	if loose:
		if freeze and age<respawn_seconds: freeze=false
		age+=dt
		# Once it has started to topple, a prop also lands on the raised road,
		# curb and paving surfaces instead of sinking through to the ground slab.
		# Enabling this at the base would lift it out of the paving instead.
		if age>.3 and age<respawn_seconds: collision_mask=LOOSE_MASK
		if age>respawn_seconds-fade_out_seconds: _opacity(clampf((respawn_seconds-age)/fade_out_seconds,0,1))
		if age>=respawn_seconds:
			freeze=true
			collision_layer=0
			collision_mask=0
			if not _home_clear(): return
			global_transform=home
			reset_physics_interpolation()
			linear_velocity=Vector3.ZERO
			angular_velocity=Vector3.ZERO
			loose=false
			appearing=true
			age=0
			collision_layer=1
			collision_mask=ANCHORED_MASK
		return
	if appearing:
		age+=dt
		_opacity(minf(1,age/fade_in_seconds))
		if age>=fade_in_seconds: appearing=false
	# Sweep the truck's leading supports before the rigid solver stops it on
	# the anchored prop. A glancing scrape uses its closing speed, not speed alone.
	var velocity: Vector3=game.truck.linear_velocity
	var direction:=Vector3(velocity.x,0,velocity.z)
	var speed:=direction.length()
	if speed<impact_speed: return
	var delta:=Vector2(game.truck.global_position.x-home.origin.x,game.truck.global_position.z-home.origin.z)
	if delta.length_squared()>pow(sweep_radius+speed*dt+.10,2): return
	direction/=speed
	for z in [-1.1,1.1]:
		var start: Vector3=game.truck.global_position+game.truck.global_basis*Vector3(0,0,z)
		if start.y>global_position.y+2.1 or start.y<global_position.y-.3: continue
		var local_start:=sweep_inverse*start-spawn_offset
		var local_direction:=sweep_basis_inverse*direction
		var half:=sweep_half
		var entry:=-INF
		var leave:=INF
		var normal_speed:=speed
		for axis in [0,2]:
			if absf(local_direction[axis])<.0001:
				if absf(local_start[axis])>half[axis]: leave=-INF
				continue
			var t1: float=(-half[axis]-local_start[axis])/local_direction[axis]
			var t2: float=(half[axis]-local_start[axis])/local_direction[axis]
			var near:=minf(t1,t2)
			if near>entry:
				entry=near
				normal_speed=absf(local_direction[axis])*speed
			leave=minf(leave,maxf(t1,t2))
		if entry>leave or leave<0 or entry>speed*dt+.10 or normal_speed<impact_speed: continue
		if entry<0 and local_start.dot(local_direction)>0: continue
		if knock(velocity):
			var retention:=clampf(1-mass/(game.truck.mass+mass)*.32,.78,.98)
			game.truck.linear_velocity.x*=retention
			game.truck.linear_velocity.z*=retention
			game.truck.bump.emit(.12)
			break

func _home_clear() -> bool:
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=spawn_shape
	query.transform=home.translated_local(spawn_offset)
	query.collision_mask=18 # Traffic and the tight NPC boundaries.
	query.exclude=[get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return false
	# Truck is layer 1 alongside the ground, so check its two supports explicitly.
	for z in [-1.1,1.1]:
		var p: Vector3=game.truck.global_position+game.truck.global_basis*Vector3(0,0,z)
		var local:=home.affine_inverse()*p-spawn_offset
		var half: Vector3=(spawn_shape as BoxShape3D).size*.5+Vector3(1.1,1.0,1.1)
		if absf(local.x)<half.x and absf(local.y)<half.y and absf(local.z)<half.z: return false
	for walker in game.life.walkers:
		if walker.node.global_position.distance_to(home.origin)<radius+1: return false
	return true

# Both mats create the same breakable body before scenery batching. Keeping
# it under its own world makes arrival animation, suspension and respawn local.
static func from_parts(parent: Node3D, owner_game: Node3D, prop_kind: String, origin: Vector3, parts: Array, size: Vector3, center: Vector3, prop_radius: float) -> BreakableProp:
	var prop:=BreakableProp.new()
	prop.game=owner_game
	prop.kind=prop_kind
	prop.name=prop_kind.to_pascal_case()
	prop.radius=prop_radius
	parent.add_child(prop)
	prop.global_position=origin
	for part in parts:
		_remove_static(part)
		part.reparent(prop)
	var collision:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=size
	collision.shape=box
	collision.position=center
	prop.add_child(collision)
	prop.spawn_shape=box
	prop.spawn_offset=center
	prop.center_of_mass_mode=RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	prop.center_of_mass=center
	prop.finish_setup()
	return prop

static func tree_from_parts(parent: Node3D, owner_game: Node3D, origin: Vector3, parts: Array, size: float) -> BreakableProp:
	var prop:=from_parts(parent,owner_game,"tree",origin,parts,Vector3(.5,4.5,.5)*size,Vector3.UP*2.25*size,.34*size)
	var crown:=CollisionShape3D.new()
	var sphere:=SphereShape3D.new()
	sphere.radius=1.35*size
	crown.shape=sphere
	crown.position.y=4.1*size
	prop.add_child(crown)
	return prop

static func _remove_static(node: Node) -> void:
	for child in node.get_children():
		if child is StaticBody3D:
			node.remove_child(child)
			child.queue_free()
		else: _remove_static(child)

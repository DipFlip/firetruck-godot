class_name Barbecue
extends Node3D

var town: LittleTown

func _ready() -> void:
	name="KettleBarbecue"
	set_meta("toy_arrival","drop")
	position=TownLayout.FIRE
	# Replace the two old stacked drums (at either current or legacy baked FIRE), keeping the fire target unchanged.
	for origin in [position, Vector3(49,0,-19)]:
		for child in town.get_children():
			if child is MeshInstance3D and child.mesh is CylinderMesh and (child.position.distance_to(origin+Vector3.UP*.7)<.02 or child.position.distance_to(origin+Vector3.UP*1.35)<.02):
				town.remove_child(child)
				child.queue_free()
	var charcoal:=Color("354653")
	var steel:=Color("bdced0")
	var red:=Color("b64e42")
	# Hollow kettle with a dark rim. The grate drops inside it, onto that rim.
	TownProps.lathe(self,Vector3.ZERO,[Vector2(0,.58),Vector2(.34,.61),Vector2(.64,.73),Vector2(.87,.92),Vector2(1.0,1.14),Vector2(1.045,1.36),Vector2(1.0,1.38),Vector2(.96,1.25),Vector2(0,1.25)],red)
	TownProps.lathe(self,Vector3.ZERO,[Vector2(1.03,1.29),Vector2(1.085,1.31),Vector2(1.085,1.415),Vector2(1.05,1.44),Vector2(.985,1.44),Vector2(.95,1.41),Vector2(.95,1.30)],charcoal)
	cooking_grate(self,1.39,.95)
	for x in [-.28,.26]:
		var sausage:=TownProps.cylinder(self,Vector3(x,1.50,-.18),.095,.48,Color("d89864"))
		sausage.rotation.x=PI/2
		for z in [-.27,-.1]: TownProps.box(self,Vector3(x,1.575,z),Vector3(.13,.018,.034),Color("8d5340"))
	# A short hinge carries the lid clear of the grate.
	TownProps.box(self,Vector3(0,1.42,-1.09),Vector3(.46,.10,.14),charcoal)
	var lid:=Node3D.new()
	add_child(lid)
	lid.position=Vector3(0,1.47,-1.12)
	lid.rotation.x=deg_to_rad(-72)
	# The open lid is a hollow dome too, so its inside no longer bulges out.
	TownProps.lathe(lid,Vector3(0,0,.92),[Vector2(0,.41),Vector2(.40,.38),Vector2(.70,.27),Vector2(.90,.09),Vector2(.98,-.16),Vector2(1.04,-.16),Vector2(1.0,.08),Vector2(.86,.28),Vector2(.62,.41),Vector2(.32,.46),Vector2(0,.475)],red)
	TownProps.lathe(lid,Vector3(0,0,.92),[Vector2(.965,-.13),Vector2(.965,-.20),Vector2(1.065,-.20),Vector2(1.065,-.12),Vector2(1.02,-.10)],charcoal)
	TownProps.box(lid,Vector3(0,.56,.90),Vector3(.48,.09,.10),charcoal)
	for x in [-.19,.19]: TownProps.box(lid,Vector3(x,.50,.90),Vector3(.045,.12,.045),steel)
	TownProps.cylinder(lid,Vector3(.43,.45,.86),.13,.025,steel)
	for x in [-.07,0,.07]: TownProps.ball(lid,Vector3(.43+x,.465,.86),Vector3(.033,.01,.033),charcoal)
	for p in [Vector3(-.65,.58,.52),Vector3(.65,.58,.52),Vector3(0,.57,-.64)]:
		var leg:=TownProps.cylinder(self,p,.045,1.05,steel)
		leg.rotation.z=p.x*.30
		leg.rotation.x=-p.z*.30
	for x in [-.77,.77]:
		var wheel:=TownProps.cylinder(self,Vector3(x,.23,.67),.22,.10,charcoal)
		wheel.rotation.z=PI/2
		TownProps.ball(self,Vector3(x*1.075,.23,.67),Vector3(.035,.11,.11),steel)
	TownProps.cylinder(self,Vector3(0,.48,0),.50,.045,steel)
	# Side table: boards butt against the rim and two arms brace them to the kettle.
	for z in [-.29,0,.29]: TownProps.box(self,Vector3(1.42,1.375,z),Vector3(.70,.065,.275),Color("b98256"))
	TownProps.box(self,Vector3(1.14,1.315,0),Vector3(.13,.075,.84),charcoal)
	TownProps.box(self,Vector3(1.66,1.32,0),Vector3(.06,.06,.84),charcoal)
	for z in [-.27,.27]:
		var from:=Vector3(1.66,1.31,z)
		var to:=Vector3(.90,.98,z)
		var brace:=TownProps.cylinder(self,(from+to)*.5,.030,from.distance_to(to),steel)
		brace.quaternion=Quaternion(Vector3.UP,(from-to).normalized())
	TownProps.collider(self,Vector3(0,.7,0),Vector3(1.75,1.4,1.75))
	TownProps.merge_fixed_geometry(self,[],"barbecue")

# One welded grate: every bar runs into the ring that rests against the rim.
static func cooking_grate(parent: Node3D, y: float, reach: float) -> void:
	var steel:=Color("bdced0")
	TownProps.cylinder(parent,Vector3(0,y-.09,0),reach-.01,.04,Color("202e37"))
	var tube:=.040
	var middle:=reach-tube
	var ring: Array=[]
	for i in 9:
		var a:=-i*TAU/8
		ring.append(Vector2(middle-cos(a)*tube,y+sin(a)*tube))
	TownProps.lathe(parent,Vector3.ZERO,ring,steel)
	for i in range(-3,4):
		var offset:=i*middle*.262
		var bar:=TownProps.cylinder(parent,Vector3(0,y,offset),.032,sqrt(middle*middle-offset*offset)*2,steel)
		bar.rotation.z=PI/2
	for x in [-.42,.42]:
		var brace:=TownProps.cylinder(parent,Vector3(x*middle,y-.030,0),.028,sqrt(1-x*x)*middle*2,steel)
		brace.rotation.x=PI/2

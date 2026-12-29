extends Node3D

const Geometry = preload("res://world/geometry.gd")
const Academy = preload("res://world/academy.gd")
const RuinedAvenue = preload("res://world/ruined_avenue.gd")
const Session = preload("res://game/session.gd")
const Hero = preload("res://hero/hero.gd")
const HORIZON = preload("res://world/horizon.gdshader")
const ROAD = preload("res://world/road.gdshader")
const GATE = preload("res://world/gate.gdshader")
const GATE_CENTER := Vector3(6.64,1.53,.76)
const PAD_CENTER := Vector3(Session.PORTAL.x,.006,Session.PORTAL.y)
const SILVER := Color("c0cade")
const GRAPHITE := Color("25314a")
const TITANIUM := Color("62738e")
const CYAN := Color("82efff")
var _g := Geometry.new()
var _academy: Academy
var _avenue: RuinedAvenue
var _ruins := false
var _sky := ShaderMaterial.new()
var _field := ShaderMaterial.new()
var _dial: Node3D
var _dust: MultiMeshInstance3D
var _time := 0.0

# Follow the displayed pose, not the simulation. The guardian already has its own footprint.
class Footprint extends Node3D:
	var actor: Hero
	var contact: StandardMaterial3D

	func _process(_delta: float) -> void:
		var feet := actor.position
		position = Vector3(feet.x,.012,feet.z)
		rotation.y = actor.rotation.y
		var lift := clampf(feet.y,0.,1.)
		contact.albedo_color.a = .83-.69*lift
		scale = Vector3.ONE*(1.+lift*.22)

func _ready() -> void:
	for actor in get_parent().get_children():
		if actor is Hero:
			var wash := Footprint.new()
			wash.actor = actor
			wash.process_mode = Node.PROCESS_MODE_ALWAYS
			var core := _g.glow(wash,Vector3.ZERO,Vector2(1.33,1.18),Color(.052,.043,.12,.83),true)
			wash.contact = core.mesh.material
			_g.shadow(wash,Vector3(-.17,0,.09),Vector2(2.04,1.43),Color(.12,.14,.23,.45),.35)
			add_child(wash)

func build(place: String) -> void:
	_ruins = place == "dungeon"
	_lighting()
	_backdrop()
	_pavement(RuinedAvenue.DECK*2. if _ruins else Vector2(31.,7.))
	if _ruins:
		_avenue = RuinedAvenue.new()
		_avenue.build(self)
	else:
		_academy = Academy.new()
		_academy.build(self)
		_portal()
	_motes()

func _lighting() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("848799") if _ruins else Color("dfd2d1")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c1c5dc") if _ruins else Color("daeaf0")
	env.ambient_light_energy = .57 if _ruins else .60
	world.environment = env
	add_child(world)
	# Wardrobe inspection takes the first directional light as its key.
	var key := DirectionalLight3D.new()
	key.name = "MoonKey" if _ruins else "SunKey"
	key.light_color = Color("e9e1f5") if _ruins else Color("fff0d7")
	key.light_energy = .55 if _ruins else .61
	key.rotation_degrees = Vector3(-37,128,0) if _ruins else Vector3(-46,-38,0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 26.0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.shadow_bias = .17
	key.shadow_normal_bias = 1.85
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.name = "HorizonFill"
	fill.light_color = Color("bac5ef") if _ruins else Color("b0e1f4")
	fill.light_energy = .24 if _ruins else .23
	fill.rotation_degrees = Vector3(-19,-119,0) if _ruins else Vector3(-22,141,0)
	add_child(fill)

func _backdrop() -> void:
	_sky.shader = HORIZON
	_sky.set_shader_parameter("storm",_ruins)
	var dome := MeshInstance3D.new()
	dome.name = "Sky"
	var sphere := SphereMesh.new()
	sphere.height = 324.
	sphere.radius = 162.
	sphere.radial_segments = 52
	sphere.rings = 28
	sphere.material = _sky
	dome.mesh = sphere
	dome.position.y = 1.35
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)

func _pavement(size: Vector2) -> void:
	var ground := ShaderMaterial.new()
	ground.shader = ROAD
	ground.set_shader_parameter("storm",_ruins)
	ground.set_shader_parameter("extent",size)
	ground.set_shader_parameter("landing",Session.PORTAL)
	ground.set_shader_parameter("landing_radius",Session.PORTAL_RADIUS)
	_g.quad(self,Vector3.ZERO,size,ground,true).name = "Pavement"

func _approach() -> void:
	# All paint is below the contact wash. Only the outer hardware rises above the street.
	for i in 8:
		var a := (i-.5)*TAU/8.
		var b := (i+.5)*TAU/8.
		var left := Vector3(cos(a),0,sin(a))*Session.PORTAL_RADIUS
		var right := Vector3(cos(b),0,sin(b))*Session.PORTAL_RADIUS
		_g.strip(PAD_CENTER+left.lerp(right,.06),PAD_CENTER+left.lerp(right,.94),.003,Color("538397"),.071)
		_g.strip(PAD_CENTER+left.lerp(right,.24)*.98+Vector3.UP*.003,
			PAD_CENTER+left.lerp(right,.76)*.98+Vector3.UP*.003,.002,CYAN,.019)
	var forward := PAD_CENTER.direction_to(Vector3(GATE_CENTER.x,PAD_CENTER.y,GATE_CENTER.z))
	var across := forward.cross(Vector3.UP)
	for s: float in [-1.,1.]:
		for step: float in [-.19,.05,1.29,1.61,1.93]:
			var p := PAD_CENTER+forward*step
			_g.strip(p-forward*.139+across*s*.229,p,.003,Color("93d7e8"),.055)
	_g.flush(self,"GateApproach")
	_g.shadow(self,Vector3(GATE_CENTER.x,.007,GATE_CENTER.z),Vector2(2.48,4.73),Color(.045,.058,.123,.81),-.31)

func _portal() -> void:
	_approach()
	var portal := Node3D.new()
	portal.name = "Skygate"
	portal.position = GATE_CENTER
	portal.rotation.y = deg_to_rad(-72.)
	add_child(portal)
	_field.shader = GATE
	_g.quad(portal,Vector3.ZERO,Vector2(2.,2.64),_field).name = "Field"
	_g.stone(Vector3(0,-1.415,0),Vector3(3.06,.23,1.04),.075,GRAPHITE)
	_g.stone(Vector3(0,-1.306,0),Vector3(2.82,.096,.85),.035,TITANIUM)
	_g.stone(Vector3(0,1.414,0),Vector3(1.63,.23,.44),.073,SILVER)
	for s: float in [-1.,1.]:
		_jamb(s)
		var outer := Vector3.BACK*s
		_g.stone(Vector3.UP*1.41+outer*.233,Vector3(.93,.159,.073),.052,GRAPHITE)
		_g.stone(Vector3.DOWN*1.398+outer*.522,Vector3(1.46,.044,.028),.012,TITANIUM)
	_g.flush(portal,"InductionFrame",false,true,true)
	for s: float in [-1.,1.]:
		for face: float in [-1.,1.]:
			_g.stone(Vector3(s*1.127,.29,face*.298),Vector3(.028,1.19,.012),.008,CYAN)
			_g.stone(Vector3(s*.134,1.41,face*.273),Vector3(.215,.027,.016),.008,CYAN)
			for i in 3:
				_g.stone(Vector3(s*1.278,-.84-.078*i,face*.382),Vector3(.126,.025,.012),.008,CYAN)
	_g.flush(portal,"LightGuides")
	_dial = Node3D.new()
	portal.add_child(_dial)
	for i in 3:
		var a := i*TAU/3.
		_g.arc(Vector3.ZERO,.624,.013,.043,a,.91,Color("69d2fe"))
		_g.arc(Vector3.ZERO,.622,.039,.045,a+.94,.14,CYAN)
	_g.flush(_dial,"Rotor")

func _jamb(side: float) -> void:
	var axes := Basis(Vector3.RIGHT*side,Vector3.UP,Vector3.BACK*side)
	var frame := PackedVector2Array([Vector2(.61,1.30),Vector2(.98,.93),Vector2(.98,-.94),
		Vector2(.62,-1.30),Vector2(1.41,-1.30),Vector2(1.41,-.55),Vector2(1.29,-.42),
		Vector2(1.29,1.07),Vector2(.83,1.53),Vector2(.61,1.53)])
	_g.relief(Vector3.ZERO,frame,.54,GRAPHITE,axes)
	var plate := PackedVector2Array([Vector2(1.17,-.37),Vector2(1.31,-.23),Vector2(1.31,1.075),
		Vector2(.862,1.525),Vector2(.664,1.525),Vector2(1.17,1.017)])
	var heel := PackedVector2Array([Vector2(.94,-1.30),Vector2(1.47,-1.30),Vector2(1.47,-.71),
		Vector2(1.24,-.48),Vector2(1.095,-.48),Vector2(1.095,-1.09)])
	_g.relief(Vector3.ZERO,plate,.64,SILVER,axes)
	_g.relief(Vector3.ZERO,heel,.75,TITANIUM,axes)
	_g.stone(axes.x*1.112+Vector3.UP*.29,Vector3(.081,1.35,.59),.029,TITANIUM)
	_g.stone(axes.x*1.329+Vector3.UP*.49,Vector3(.046,.92,.32),.015,TITANIUM)
	for face: float in [-1.,1.]:
		_g.stone(axes*Vector3(1.28,-.918,.376*face),Vector3(.204,.31,.009),.038,GRAPHITE)
		for i in 4:
			_g.stone(axes*Vector3(1.242,.81-i*.087,.323*face),Vector3(.083,.03,.013),.005,GRAPHITE,
				Basis(Vector3.BACK,side*.48))

func _motes() -> void:
	_dust = MultiMeshInstance3D.new()
	_dust.name = "DriftingAsh" if _ruins else "FallingLeaves"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	_g.leaf(Vector3.ZERO,Vector3(.057,.016,0),Vector3(0,.023,0),Vector3(0,0,.009),Color.WHITE)
	var holder := Node3D.new()
	_g.flush(holder,"Flake")
	mm.mesh = holder.get_child(0).mesh
	holder.free()
	var paint := mm.mesh.surface_get_material(0) as StandardMaterial3D
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	paint.distance_fade_min_distance = .86
	paint.distance_fade_max_distance = 2.16
	var colors := [Color("242338"),Color("383247"),Color("191923"),Color("df8664")] if _ruins else \
		[Color("445044"),Color("5e644a"),Color("746053"),Color("424e3d")]
	mm.instance_count = 57 if _ruins else 22
	for i in mm.instance_count:
		mm.set_instance_color(i,colors[i%colors.size()])
	_dust.multimesh = mm
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)

func reset_transients() -> void:
	_time = 0.0
	_process(0.0)

func _process(delta: float) -> void:
	_time += delta
	_sky.set_shader_parameter("phase",_time)
	if _ruins:
		_avenue.wind(_time)
	else:
		_field.set_shader_parameter("phase",_time)
		_dial.rotation.z = _time*.31
		_academy.wind(_time)
	var mm := _dust.multimesh
	for i in mm.instance_count:
		var drift := _time*(.45 + .17*sin(i*1.7))
		var x := fposmod(i*4.181+drift,20.)-10.
		var y := fposmod(i*1.882-drift*.53,5.3)-.38
		var bank := -1. if i%2 else 1.
		var z := bank*(4.12+1.16*sin(i*51.)+.31*sin(drift*2.5+i))
		if _ruins:
			z = (4.89+sin(i*51.)**2*5.52)*bank
			if i%4 < 2:
				z = x*.74
				x = (6.63+sin(i*13.)**2*4.4)*bank
		var p := Vector3(x+.22*sin(drift+i),y+.20*sin(drift*.68+i),z)
		var pose := Basis(Vector3.BACK,.59*sin(drift*1.6+i))*Basis(Vector3.RIGHT,drift*2.2+i)*Basis(Vector3.UP,i*2.39+drift)
		var size := (.43 if _ruins else .82)*(.71+.29*sin(i*1.24))
		mm.set_instance_transform(i,Transform3D(pose.scaled(Vector3.ONE*size),p))

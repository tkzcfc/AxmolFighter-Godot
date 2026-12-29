extends "res://world/environment_forms.gd"
## 学院正面朝 +Z。路沿、门禁、三角门廊和主楼按景深分开，转向时能看到各自的侧面。

const SURFACE := preload("res://world/academy_surface.gdshader")
const AXIS := -4.09
const HALL_SCALE := Vector3(1.55,1.31,1.)
const GATE_SCALE := Vector3(1.25,1.31,1.)
const OPENING := 4.49
const CURB_GAP := (OPENING-.72)*GATE_SCALE.x
const HALL_WING := 9.3
const VIADUCT_HEIGHT := 4.03
const GRAPHITE := Color("30374a")
const JOINT := Color("222b3b")
const STEEL := Color("656d81")
const NICKEL := Color("a6a5ad")
const EDGE := Color("e2d6cd")
const ICE := Color("96ebff")
const DIODE := Color("51aecb")
const PLASTER := Color("aea4a3")
const GLASS := Color("8893b2")
const EAST_BED := Vector3(10.28,0,5.65)
const BEDS := [Vector3(-11.91,0,5.29),Vector3(-5.42,0,5.4),Vector3(1.73,0,5.55),
	EAST_BED,Vector3(13.18,0,5.68),Vector3(7.13,0,-6.81),
	Vector3(13.51,0,-5.52),Vector3(-13.38,0,-5.03)]
const VERGE := [Vector3(-5.23,0,3.94),Vector3(-1.21,0,3.95),Vector3(2.81,0,3.94)]
enum Finish { WALL, WINDOW, SHIELD, LEAVES, METAL, WATER, TINTED }

var _train: Node3D
var _seal: Node3D
var _rng := RandomNumberGenerator.new()
var _paints := {}

func build(stage: Node3D) -> void:
	_rng.seed = 410850
	_bay(stage)
	_hall(_building(stage,"AcademyHall",HALL_SCALE))
	_checkpoint(_building(stage,"Checkpoint",GATE_SCALE))
	_sidewalks(stage)
	_garden(stage)
	wind(0.0)

func wind(time: float) -> void:
	# 列车驶过只用四秒，等整列车离开堤岸后再开始下一班。
	_train.position.z = lerpf(59.,-59.,minf(1.,fposmod(time,40./3.)/4.))
	_seal.rotation.y = TAU*time*.3

func _building(stage: Node3D, label: String, size: Vector3) -> Node3D:
	var building := Node3D.new()
	building.name = label
	building.position.x = AXIS
	building.scale = size
	stage.add_child(building)
	return building

func _batch(parent: Node3D, label: String) -> MeshInstance3D:
	flush(parent,label)
	# 接下来的批次可能混合带法线的倒角与无光照色块，首顶点前固定顶点格式。
	_surface.set_normal(Vector3.UP)
	return parent.get_child(-1) as MeshInstance3D

func _paint(parent: Node3D, label: String, finish: Finish) -> MeshInstance3D:
	var mesh := _batch(parent,label)
	if not _paints.has(finish):
		var paint := ShaderMaterial.new()
		paint.shader = SURFACE
		paint.set_shader_parameter("finish",finish)
		_paints[finish] = paint
	mesh.material_override = _paints[finish]
	return mesh

func _profile(p: Vector3, outline: PackedFloat32Array, depth: float, color: Color,
		axes := Basis.IDENTITY) -> void:
	var pts := PackedVector2Array()
	for i in range(0,outline.size(),2):
		pts.append(Vector2(outline[i],outline[i+1]))
	relief(p,pts,depth,color,axes)

func _stroke(p: Vector3, coords: PackedFloat32Array, width: float, depth: float, color: Color) -> void:
	for i in range(2,coords.size(),2):
		line(p+Vector3(coords[i-2],coords[i-1],0),p+Vector3(coords[i],coords[i+1],0),width,color,depth)

func _wings(p: Vector3, radius: float, color: Color, axes := Basis.IDENTITY) -> void:
	var b := axes.scaled(Vector3.ONE*radius)
	_profile(p,[-.17,.21,.17,.21,0,-.22],.065,color,b)
	for s: float in [-1.,1.]:
		_profile(p,[.06*s,-.31,.25*s,.17,1.*s,.58,.84*s,.24],.08,color,b)
		_profile(p,[.05*s,-.48,.13*s,-.3,.64*s,.02,.54*s,-.19],.08,color,b)
		_profile(p,[.04*s,-.61,.09*s,-.5,.4*s,-.3,.31*s,-.47],.08,color,b)

func _hall(stage: Node3D) -> void:
	var center := Vector3(0,0,-11.6)
	box(Vector3(0,-.68,-12.81),Vector3(23.44,1.35,12.85),STEEL)
	# 两翼向前包围内院；玻璃与后方的结构层之间留出窗框厚度。
	box(center+Vector3(0,1.82,-1.87),Vector3(13.8,3.84,3.7),STEEL)
	for y: float in [.76,1.97,3.18]:
		box(center+Vector3(0,y,-3.745),Vector3(13.38,.83,.08),GRAPHITE)
		box(center+Vector3(0,y-.44,-3.786),Vector3(13.62,.055,.165),NICKEL)
		for i in range(-8,9):
			box(center+Vector3(i*.812,y,-3.788),Vector3(.076,.86,.068),NICKEL)
	for s: float in [-1.,1.]:
		var side := center+Vector3(s*5.47,0,1.45)
		box(side+Vector3.UP*1.86,Vector3(3.45,3.87,3.1),Color("767890"))
		stone(side+Vector3(1.11*s,2.,1.3),Vector3(1.39,4.29,1.18),.19,NICKEL)
		for i in 5:
			box(side+Vector3(1.11*s,.46+i*.78,1.9),Vector3(1.38,.018,.017),STEEL)
			box(side+Vector3(1.742*s,.46+i*.78,0),Vector3(.018,.035,2.93),STEEL)
		for i in 13:
			box(center+Vector3(s*(.96+i*.222),1.88,.145),Vector3(.023,3.54,.078),NICKEL)
			box(side+Vector3(-s*1.775,1.91,-1.4+i*.231),Vector3(.09,3.68,.028),NICKEL)
			box(side+Vector3(s*(-1.52+.185*i),1.86,1.595),Vector3(.02,3.57,.069),STEEL)
		for y: float in [.28,3.48,3.71]:
			box(center+Vector3(2.32*s,y,.185),Vector3(3.09,.102,.15),Color("c2b7bd"))
			box(side+Vector3(-1.8*s,y,0),Vector3(.14,.1,3.16),NICKEL)
			box(side+Vector3(0,y,1.64),Vector3(3.31,.1,.16),NICKEL)
		# 折翼形屋檐及下方斜置的槽钢。
		var eave := center+Vector3(0,.14,.52)
		_profile(eave,[1.21*s,3.68,1.81*s,4.06,3.42*s,4.89,4.8*s,4.48,3.26*s,3.66],1.61,Color("4c506b"))
		# 上压边沿折线连续收进中段，檐下的肋板与玻璃幕墙留出阴影缝。
		_profile(eave+Vector3.BACK*.84,[1.29*s,3.85,3.42*s,4.93,4.8*s,4.52,4.7*s,4.41,3.44*s,4.69,1.58*s,3.8],.108,Color("9a9cad"))
		_stroke(eave+Vector3.BACK*.901,[1.64*s,4.02,3.42*s,4.93,4.8*s,4.52],.037,.035,EDGE)
		_stroke(eave+Vector3.BACK*.925,[1.85*s,3.78,3.46*s,4.59,4.54*s,4.38],.031,.032,STEEL)
		for i in 4:
			var q := eave+Vector3(s*(3.02+i*.28),3.49,.78)
			line(q,q+Vector3(-.4*s,.55,0),.125,Color("878da0"),.58)
		for i in 4:
			box(center+Vector3(3.25*s,.18+i*.088,1.39),Vector3(3.92,.11,2.31-i*.37),NICKEL)
		_dorm(Vector3(HALL_WING*s,0,-12.6),3.92,5.51 if s<0 else 6.18,4.5)
	_profile(center+Vector3(0,0,-.39),[-2.34,3.68,-1.15,5.07,1.15,5.07,2.34,3.68],2.28,STEEL)
	_stroke(center+Vector3(0,0,.8),[-2.1,3.71,-1.12,4.94,1.12,4.94,2.1,3.71],.135,.18,NICKEL)
	_profile(center+Vector3(0,0,.93),[-1.65,4.02,-1.,4.71,1.,4.71,1.65,4.02],.14,Color("484964"))
	_stroke(center+Vector3(0,0,1.04),[-1.31,4.13,-.88,4.52,.88,4.52,1.31,4.13],.083,.1,NICKEL)
	_profile(center+Vector3(0,0,.79),[-3.04,3.52,-2.67,3.95,-1.96,3.95,-1.61,4.34,1.61,4.34,1.96,3.95,2.67,3.95,3.04,3.52],1.42,Color("746c88"))
	_stroke(center+Vector3(0,0,1.56),[-2.89,3.69,-1.89,3.69,-1.54,4.085,1.54,4.085,1.89,3.69,2.89,3.69],.154,.13,Color("d1c2c2"))
	stone(center+Vector3(0,1.99,.81),Vector3(1.49,3.92,1.69),.13,PLASTER)
	for x: float in [-.76,.76]:
		box(center+Vector3(x,1.92,1.56),Vector3(.082,3.67,.28),EDGE)
	for i in 5:
		box(center+Vector3(0,.33+i*.65,1.67),Vector3(1.42,.022,.025),STEEL)
	var crest := center+Vector3(0,3.45,1.72)
	_wings(crest,.62,Color("fffdf8"))
	glow(stage,crest+Vector3.BACK*.048,Vector2(2.8,2.04),Color(1.,.83,.69,.33))
	var portico := Vector3(0,0,-8.43)
	for i in 4:
		box(portico+Vector3(0,.053+i*.085,.3-i*.18),Vector3(5.3-i*.34,.11,1.35),NICKEL)
	for s: float in [-1.,1.]:
		box(portico+Vector3(s*.48,.84,0),Vector3(.935,1.48,.22),GRAPHITE)
		box(portico+Vector3(s*.082,.93,.132),Vector3(.022,.39,.056),ICE)
	_ridge(portico,.336,.81,STEEL)
	_ridge(portico+Vector3.BACK*.443,.254,.124,EDGE)
	_ridge(portico+Vector3.BACK*.51,.076,.034,STEEL)
	_ridge(portico+Vector3.BACK*.532,.023,.018,ICE)
	_paint(stage,"HallStone",Finish.WALL)
	box(center+Vector3(0,1.84,0),Vector3(7.64,3.47,.185),GLASS)
	for s: float in [-1.,1.]:
		box(center+Vector3(s*5.45,1.87,1.46),Vector3(3.51,3.6,3.14),Color("677998"))
	_profile(portico+Vector3(0,0,-.35),[-2.23,.32,0,2.39,2.23,.32],.45,Color("55768f"))
	_paint(stage,"HallGlass",Finish.WINDOW)
	# 主楼背后的五扇斜顶高翼不是同一平面上的剪影。
	for i in range(-2,3):
		var p := Vector3(i*2.93,0,-18.1+absf(i)*.42)
		var s := -1. if i>0 else 1.
		var h := 8.57-.24*i*i
		_profile(p,[-.54*s,0,-.54*s,h,.54*s,h-.65,.54*s,0],1.24,Color("a2a7b4"))
		box(p+Vector3(-.54*s,h*.5,0),Vector3(.105,h,1.32),Color("d2c9c5"))
	_paint(stage,"District2",Finish.WALL)

func _ridge(p: Vector3, half: float, depth: float, color: Color) -> void:
	# 两坡在屋脊处斜接，避免两根方梁在尖顶留下缺口。
	_profile(p,[-2.32,.36+half,0,2.47+half,2.32,.36+half,
		2.32,.36-half,0,2.47-half,-2.32,.36-half],depth,color)

func _dorm(p: Vector3, w: float, h: float, depth: float) -> void:
	box(p+Vector3.UP*(h*.5-.08),Vector3(w,h+.16,depth),PLASTER)
	box(p+Vector3.UP*h,Vector3(w+.07,.096,depth+.07),NICKEL)
	for i in 4:
		var axes := Basis(Vector3.UP,PI*.5*i)
		var span := w if i%2==0 else depth
		var q := p+axes.z*((depth if i%2==0 else w)*.5+.016)
		var floors := maxi(2,roundi(h/1.35))
		var cols := roundi(span/.99)
		for j in floors:
			var y := h*(j+.5)/floors
			_block(q+Vector3.UP*h*j/floors,Vector3(span,.019,.03),STEEL,axes)
			for k in cols:
				var a := q+axes.x*span*((k+.5)/cols-.5)+Vector3.UP*y
				_block(a,Vector3(.41,.84,.058),Color("515c70"),axes)
				_block(a+axes.z*.04,Vector3(.065,.88,.09),NICKEL,axes)
				_block(a+axes.z*.047-Vector3.UP*.42,Vector3(.47,.047,.11),EDGE,axes)

func _checkpoint(stage: Node3D) -> void:
	var threshold := Vector3(0,.0,-6.41)
	var west := Vector3(-OPENING-1.02,.055,-5.96)
	var east := Vector3(OPENING-.02,.055,-6.14)
	var coping := 2.33
	var jamb := .16
	# 右手混凝土墙：分块面、深槽与斜切末端。
	_profile(east,[jamb,0,jamb,coping,4.29,coping,4.04,1.35,4.04,0],1.18,PLASTER)
	for s: float in [-1.,1.]:
		var side := east+Vector3(0,0,s*.599)
		for x: float in [jamb+.081,1.85,3.63]:
			box(side+Vector3(x,coping*.5,0),Vector3(.021,coping,.025),Color("635e67"))
			box(side+Vector3(x+.021,coping*.5,0),Vector3(.014,coping,.024),Color("cfbfb8"))
		box(side+Vector3(2.09+jamb*.5,2.03,0),Vector3(4.1-jamb,.022,.02),STEEL)
		box(side+Vector3(2.16+jamb*.5,coping-.03,0),Vector3(4.28-jamb,.039,.024),EDGE)
		var slot := PackedFloat32Array([2.45,.26,jamb+.2,.26,1.64,1.65,3.97,1.65])
		_stroke(side+Vector3.BACK*.021*s,slot,.093,.036,JOINT)
		_stroke(side+Vector3.BACK*.043*s,slot,.021,.012,DIODE)
	box(west+Vector3(-.24,2.25,0),Vector3(1.63,4.5,1.33),GRAPHITE)
	for i in 3:
		box(west+Vector3(-.24,4.51+i*.16,-.06),Vector3(1.54-.18*i,.184,1.18-.14*i),STEEL)
	box(west+Vector3(-3.94,.31,0),Vector3(6.74,.62,.54),NICKEL)
	box(west+Vector3(-3.94,.63,0),Vector3(6.74,.092,.69),EDGE)
	for i in 5:
		box(west+Vector3(-.63-i*1.65,1.42,0),Vector3(.061,1.67,.169),NICKEL)
	box(west+Vector3(-3.93,2.25,0),Vector3(6.68,.073,.158),EDGE)
	_profile(west+Vector3(0,0,.21),[-6.93,.68,-6.93,1.95,-3.,1.95,-2.1,.68],.42,PLASTER)
	_stroke(west+Vector3(0,0,.44),[-6.87,1.62,-3.29,1.62,-2.61,.68],.054,.038,GRAPHITE)
	_perched_bird(east+Vector3(.53,coping,-.24),-1.41)
	_perched_bird(east+Vector3(1.09,coping,-.31),.37)
	_paint(stage,"Perimeter",Finish.WALL)
	for s: float in [-1.,1.]:
		var face_p := west+Vector3(-.24,2.25,.696*s)
		for k: float in [-1.,1.]:
			box(face_p+Vector3(.368*k,0,0),Vector3(.672,4.32,.107),Color("515b70"))
			box(face_p+Vector3(.792*k,0,0),Vector3(.067,4.5,.198),NICKEL)
			box(west+Vector3(.817*s-.24,2.25,.272*k),Vector3(.059,4.26,.49),Color("444d62"))
		box(face_p,Vector3(.014,4.38,.084),DIODE)
		box(face_p+Vector3(0,2.21,0),Vector3(1.642,.097,.17),NICKEL)
	# 门禁读卡台与右侧短机箱。
	var lock := west+Vector3(1.016,0,-.22)
	_profile(lock,[-.447,0,-.447,1.97,.49,1.97,.49,1.84,.4,1.73,.4,.25,.49,.14,.49,0],1.24,GRAPHITE)
	stone(lock+Vector3(-.163,1.016,.623),Vector3(.428,1.782,.064),.035,STEEL)
	_stroke(lock+Vector3(0,0,.651),[.394,.204,.28,.319,.28,1.69,.39,1.82],.02,.024,ICE)
	var reader := east+Vector3(-.391+jamb*.5,0,0)
	# 台面退到门槛后，远拉镜头从内院越过读卡台时仍能看到脚下。
	box(east+Vector3(jamb*.5-.02,.75,-.286),Vector3(jamb+.04,1.5,.46),GRAPHITE)
	stone(reader+Vector3.UP*.431,Vector3(.78+jamb,.862,1.23),.14,GRAPHITE)
	stone(reader+Vector3(0,.971,-.15),Vector3(.525+jamb,.628,.742),.11,STEEL)
	box(reader+Vector3(0,.424,.621),Vector3(.454+jamb,.787,.076),STEEL)
	_stroke(reader+Vector3(0,0,.244),[-.18,.873,-.18,1.09,-.06,1.21,.15,1.21],.033,.049,ICE)
	# 两道斜梁共用收进墙身的支脚，给路口回望的低机位留出视线。
	var base := 2.73
	var top := 6.03
	var height := 5.31
	var gap := .668
	var rise := Vector3(top-base,height,0)
	for s: float in [-1.,1.]:
		var foot := east+Vector3(base,0,s*.79)
		for i in 2:
			var a := foot+Vector3(gap*i,0,0)
			line(a,a+rise,.588,GRAPHITE,.381)
			line(a+Vector3.BACK*s*.207,a+rise+Vector3.BACK*s*.207,.521,STEEL if i==0 else NICKEL,.057)
		line(foot+Vector3(gap*.5,0,.2*s),foot+rise+Vector3(gap*.5,0,.2*s),.022,DIODE,.05)
	_profile(east,[base,0,top,height,top+gap,height,base+gap,0],1.54,GRAPHITE)
	_paint(stage,"GateSteel",Finish.METAL)
	var barrier := Node3D.new()
	barrier.name = "Barrier"
	barrier.scale.x = OPENING/2.57
	stage.add_child(barrier)
	var outline := PackedFloat32Array([-2.57,.03,-2.57,1.41,-1.65,1.41,-1.51,1.272,-1.06,1.272,-.97,1.351,.97,1.351,1.06,1.272,1.51,1.272,1.65,1.41,2.57,1.41,2.57,.03])
	for s: float in [-1.,1.]:
		var edge := threshold+Vector3(0,0,.096*s)
		_stroke(edge,outline,.036,.045,Color("acdbea"))
		_stroke(edge+Vector3.DOWN*.075,outline,.021,.024,Color("648198"))
		var rail := PackedFloat32Array([-2.45,.83,-1.38,.83,-.96,.92,.96,.92,1.38,.83,2.45,.83])
		_stroke(edge,rail,.076,.033,Color("56607c"))
		_stroke(edge+Vector3.UP*.074,rail,.022,.03,ICE)
		_stroke(edge+Vector3.DOWN*.087,rail,.036,.03,Color("838fa9"))
	box(threshold+Vector3.UP*.051,Vector3(5.15,.084,.34),GRAPHITE)
	for s: float in [-1.,1.]:
		var sill := threshold+Vector3(.91*s,.127,.094)
		_profile(sill,[-.385,-.048,-.332,.032,.332,.032,.385,-.048],.065,STEEL)
		box(sill+Vector3(0,-.015,.037),Vector3(.51,.02,.011),DIODE)
	_paint(barrier,"GateTrim",Finish.METAL)
	_profile(threshold,outline,.153,DIODE)
	_paint(barrier,"GateShield",Finish.SHIELD)
	box(west+Vector3(-3.94,1.46,0),Vector3(6.74,1.54,.07),Color("43617c"))
	var joint := lerpf(base,top,coping/height)
	_profile(east+Vector3(0,0,.52),[joint-1.33,coping,top-1.33,height,top,height,joint,coping],.16,Color("354561"))
	_paint(stage,"GateGlass",Finish.TINTED)

func _perched_bird(p: Vector3, yaw: float) -> void:
	var axes := Basis(Vector3.UP,yaw)
	var back := Color("393443")
	var neck := p+axes*Vector3(-.074,.258,0)
	branch(p+Vector3.UP*.192,p+axes*Vector3(.259,.034,0),.075,.024,back,6)
	branch(p+Vector3.UP*.117,neck,.075,.057,Color("4b4a50"),8)
	branch(neck,neck+Vector3.UP*.061,.061,.024,back,7)
	branch(neck,neck-axes.x*.112,.029,0.,Color("775b50"),5)
	for s: float in [-1.,1.]:
		var foot := p+axes.z*s*.026
		branch(foot,foot+Vector3.UP*.129,.009,.008,GRAPHITE,4)
		_profile(foot+axes.z*s*.045,[-.053,.204,.032,.219,.183,.088,.024,.116],.021,JOINT,axes)
		branch(neck+axes.z*s*.056,neck+axes.z*s*.065,.009,.005,EDGE,5)

func _bed_width(p: Vector3) -> float:
	if p == EAST_BED:
		return 1.47
	return 2.26 if p.z<0. else 4.09

func _sidewalks(stage: Node3D) -> void:
	box(Vector3(0,-.68,-1.96),Vector3(31.,1.352,20.3),Color("51596b"))
	# 路沿在校门和东侧斑马线处降为平坡，正面和转角都带压顶。
	for side: float in [-1.,1.]:
		var ranges := [Vector2(-15.5,15.5)] if side>0 else [Vector2(-15.5,AXIS-CURB_GAP),Vector2(AXIS+CURB_GAP,8.08),Vector2(12.22,15.5)]
		for span: Vector2 in ranges:
			var n := ceili((span.y-span.x)/1.06)
			var w := (span.y-span.x)/n
			for i in n:
				var x := span.x+(i+.5)*w
				box(Vector3(x,.038,3.497*side),Vector3(w-.009,.114,.182),NICKEL)
				for j in 3:
					var tint := Color("9b8c8c").lerp(Color("b0a09b"),_rng.randf())
					box(Vector3(x,.027,(3.99+j*.813)*side),Vector3(w-.009,.108,.807),tint)
				if i%4==1:
					box(Vector3(x,.087,3.84*side),Vector3(.55,.012,.224),GRAPHITE)
					for g in 9:
						box(Vector3(x-.249+g*.062,.096,3.84*side),Vector3(.026,.012,.207),STEEL)
			for x: float in [span.x,span.y]:
				box(Vector3(x,.044,4.78*side),Vector3(.103,.103,2.54),NICKEL)
		box(Vector3(0,.023,6.97*side),Vector3(31.,.103,1.93),STEEL)
		box(Vector3(0,.151,7.92*side),Vector3(31.,.68,.214),NICKEL)
	# 滨水步道的矮墙压顶与嵌灯，分开步道、水面和对岸的亮度层次。
	box(Vector3(0,.476,7.92),Vector3(31.,.057,.278),EDGE)
	for i in range(-6,7):
		var bollard := Vector3(i*2.44,.27,7.79)
		box(bollard,Vector3(.247,.49,.19),GRAPHITE)
		box(bollard+Vector3(0,.105,-.098),Vector3(.156,.048,.012),ICE)
	for i in 10:
		box(Vector3(8.35+i*.391,.002,-4.46),Vector3(.224,.01,1.83),Color("e6dbcb"))
	for i in 8:
		box(Vector3(10.15,.06+i*.042,-6.18-i*.303),Vector3(4.12,.156,.357),NICKEL)
	for s: float in [-1.,1.]:
		var end := Vector3(s*15.49,.08,0)
		for z: float in [-4.3,4.3]:
			box(end+Vector3(0,.116,z),Vector3(.673,.42,1.023),NICKEL)
	_paint(stage,"Walks",Finish.WALL)
	for x: float in [-13.23,-9.74,4.28,6.87,13.87]:
		_rail(x,-3.52)
	for x: float in [-13.82,-9.08,-3.32,.55,4.96,9.61,14.]:
		_rail(x,3.52)
	_paint(stage,"Guardrails",Finish.METAL)
	for p: Vector3 in [Vector3(-14.82,0,-4.26),Vector3(7.78,0,-4.28),Vector3(11.72,0,4.43),Vector3(-8.61,0,4.63)]:
		_sign(p)
	_paint(stage,"Signposts",Finish.METAL)
	# 滨水面保持低矮，让玩家回头时能越过花篱看见水面和对岸。
	for spec: Vector3 in BEDS:
		var w := _bed_width(spec)
		box(spec+Vector3.UP*.253,Vector3(w,.39,1.15),PLASTER)
		box(spec+Vector3.UP*.423,Vector3(w+.094,.087,1.22),NICKEL)
		box(spec+Vector3.UP*.465,Vector3(w-.15,.027,1.08),JOINT)
		for s: float in [-1.,1.]:
			box(spec+Vector3(0,.172,.576*s),Vector3(w,.033,.024),STEEL)
	for p: Vector3 in VERGE:
		box(p+Vector3.UP*.188,Vector3(1.51,.245,.643),STEEL)
		box(p+Vector3.UP*.314,Vector3(1.54,.052,.662),NICKEL)
		box(p+Vector3.UP*.349,Vector3(1.42,.028,.58),JOINT)
	_paint(stage,"Planters",Finish.WALL)
	for x: float in [-12.31,-7.26,-.33,4.73,11.45]:
		shadow(stage,Vector3(x,.01,3.37),Vector2(5.1,1.34),Color(.09,.12,.17,.41))
	for x: float in [-12.,-7.05,1.04,5.54,13.53]:
		shadow(stage,Vector3(x,.01,-3.31),Vector2(5.52,1.16),Color(.09,.11,.17,.46))

func _rail(x: float, z: float) -> void:
	var p := Vector3(x,.092,z)
	branch(p+Vector3(-1.036,.462,0),p+Vector3(1.036,.462,0),.033,.033,STEEL,8)
	for s: float in [-1.,1.]:
		for k: float in [.374,1.147]:
			var foot := p+Vector3(k*s,0,0)
			branch(foot,foot+Vector3.UP*(.462 if k<1. else .351),.037,.031,STEEL,8)
			branch(foot,foot+Vector3.UP*.048,.066,.058,GRAPHITE,8)
		var a := p+Vector3(1.147*s,.351,0)
		for i in 4:
			var angle := (i+1)*PI/8.
			var b := p+Vector3(s*(1.036+.111*cos(angle)),.351+.111*sin(angle),0)
			branch(a,b,.034,.034,STEEL,7)
			a = b
		stone(p+Vector3(.374*s,.463,0),Vector3(.135,.117,.103),.029,GRAPHITE)
		box(p+Vector3(.374*s,.468,0),Vector3(.072,.033,.118),ICE)

func _sign(p: Vector3) -> void:
	branch(p,p+Vector3.UP*3.82,.059,.037,NICKEL)
	branch(p,p+Vector3.UP*.25,.101,.081,GRAPHITE)
	var axes := Basis(Vector3.UP,-.78 if p.z<0 else -2.3)
	var q := p+axes.x*.493+Vector3.UP*2.85
	_profile(q,[-.39,-.86,.16,-.86,.39,-.64,.39,.87,-.39,.87],.064,Color("354c73"),axes)
	for s: float in [-1.,1.]:
		var center := q+axes.z*.05*s
		_wings(center-Vector3.UP*.198,.314,ICE,axes)
		for i in 16:
			var angle := TAU*i/16.
			_block(center+axes*Vector3(.274*cos(angle),.461+.274*sin(angle),0),Vector3(.023,.106,.019),DIODE,axes*Basis(Vector3.BACK,angle))
		for i in 4:
			_block(center+axes*Vector3(-.163,-.546-.052*i,0),Vector3(.304-.044*i,.018,.024),DIODE,axes)
	for y: float in [-.779,.797]:
		_block(q+Vector3.UP*y-axes.x*.238,Vector3(.536,.029,.087),NICKEL,axes)
	for s: float in [-1.,1.]:
		_block(q+axes.x*s*.39+Vector3.UP*.118,Vector3(.018,1.497,.087),ICE,axes)

func _bay(stage: Node3D) -> void:
	box(Vector3(0,-1.58,0),Vector3(157.,.49,157.),Color("899ab3"))
	_paint(stage,"Skyline0",Finish.WATER)
	for i in 76:
		var a := TAU*i/76.
		var p := Vector3(cos(a),0,sin(a))*_rng.randf_range(48.,56.)
		var h := _rng.randf_range(2.65,9.8)
		var w := _rng.randf_range(2.81,5.39)
		var tint := Color("69738e").lerp(Color("a19594"),_rng.randf())
		box(p+Vector3.UP*(h*.5-1.),Vector3(w,h+1.,3.92),tint)
		if i%3==1:
			box(p+Vector3.UP*(h-.31),Vector3(w*.72,1.22,3.11),tint)
		if i%5==2:
			box(p+Vector3.UP*h,Vector3(.094,2.56,.094),STEEL)
		for j in int(h):
			box(p+Vector3.UP*j,Vector3(w+.03,.276,3.966),tint.darkened(.16))
	# 对岸沿弧形堤岸连续铺开；二层连廊和水线下的护壁围成内湾。
	var before_quay := _rng.state
	for i in range(2,12):
		if i in [9,10]:
			continue
		var a := TAU*i/19.
		var axes := Basis(Vector3.UP,PI*.5-a)
		var quay := axes.z*19.8
		_block(quay+axes.z*9.8-Vector3.UP*.82,Vector3(13.7,1.83,19.7),STEEL,axes)
		_block(quay+axes.z*3.4+Vector3.UP*.084,Vector3(7.91,.111,6.91),PLASTER,axes)
		_block(quay-Vector3.UP*.23,Vector3(6.74,.133,.33),NICKEL,axes)
		var store := quay+axes.z*4.13
		_block(store+Vector3.UP*1.04,Vector3(8.32,2.03,2.71),Color("465978"),axes)
		if i in [3,5,8]:
			# 部分街角从底商向上退台，屋顶留出露台和遮阳檐。
			var terrace := store+axes.z*1.42+Vector3.UP*2.2
			var height := 1.33 if i==5 else 2.31
			_block(terrace+Vector3.UP*height*.5,Vector3(5.42,height,3.18),Color("727c95"),axes)
			_block(terrace+Vector3.UP*height,Vector3(5.89,.134,3.75),EDGE,axes)
			for s: float in [-1.,1.]:
				_block(terrace+axes.x*2.52*s+Vector3.UP*height*.5,Vector3(.321,height,3.59),NICKEL,axes)
			for k in 8:
				_block(terrace+axes.x*(k-3.5)*.545-axes.z*1.62+Vector3.UP*height*.51,Vector3(.403,height*.63,.092),Color("3c506a"),axes)
		for y: float in [.42,1.48,2.12]:
			_block(quay+axes.z*3.85+Vector3.UP*y,Vector3(8.54,.18,3.44),EDGE,axes)
		for j in range(-3,4):
			var q := quay+axes.x*j*1.06
			_block(q+axes.z*2.48+Vector3.UP*1.14,Vector3(.124,2.22,.752),NICKEL,axes)
			_block(q-Vector3.UP*.69,Vector3(.19,1.51,.35),STEEL,axes)
			if j in [-2,0,2] and (i+j)%5!=1:
				var tree := q+axes.z*_rng.randf_range(.79,1.48)+axes.x*_rng.randf_range(-.27,.27)
				var scale := 1.04+.29*sin(2.7*i+j)
				var flowers := (i-j)%4==0
				var fork := tree+Vector3.UP*.97*scale
				branch(tree,fork,.077,.054,JOINT,5)
				for k in 3:
					var crown := tree+Vector3.UP*scale*(1.67-.26*absf(k-1.))+axes.x*(k-1)*.47
					branch(fork,crown,.047,.017,JOINT,5)
					var tint := Color("ac728a") if flowers else Color("486258")
					_clump(crown,Vector3(.54,.39,.53),tint)
					for n in 5:
						var offset := axes*Vector3(.18*(n-2),_rng.randf_range(-.11,.39),-.39)
						_clump(crown+offset,Vector3(.317,.233,.29),tint.lightened(.32*offset.y))
			else:
				_block(q+axes.z*2.74+Vector3.UP*.93,Vector3(.761,.57,.106),Color("dab992"),axes)
	_rng.state = before_quay
	for i in 19:
		var a := TAU*i/19.
		if i in [0,1,4,9,10,15,17,18]:
			continue
		var radius := _rng.randf_range(26.8,31.)
		# 北岸两侧为高架及桥桩留出通行带。
		if i==12:
			radius = 23.9
		elif i==16:
			radius = 32.7
		var p := Vector3(cos(a),0,sin(a))*radius
		var h := _rng.randf_range(3.95,8.47)
		if i>11:
			box(p+Vector3.DOWN*.62,Vector3(8.65,1.44,6.76),STEEL)
		if i in [3,6,8]:
			h *= 1.47
		box(p+Vector3.UP*h,Vector3(2.71,.67,2.52),STEEL)
		if i%2==0:
			box(p+Vector3.UP*(h+.39),Vector3(1.16,.63,1.08),NICKEL)
			branch(p+Vector3.UP*h,p+Vector3.UP*(h+1.91),.047,.02,GRAPHITE,5)
		if i in [3,7,11]:
			# 收分的阶梯办公楼，阳台与竖向采光井打破对岸连续横窗。
			for j in 3:
				var wing := p+Vector3((j-1)*1.72,0,-.41*j)
				var rise := h*(1.-.19*absf(j-1.))
				box(wing+Vector3.UP*rise*.5,Vector3(1.71,rise,3.67),Color("8586a0"))
				for s: float in [-1.,1.]:
					box(wing+Vector3(.64*s,rise*.5,0),Vector3(.166,rise+.16,3.9),EDGE)
				for k in int(rise):
					box(wing+Vector3.UP*k,Vector3(1.74,.083,3.97),NICKEL)
		elif i%3==0:
			branch(p,p+Vector3.UP*h,2.04,2.04,NICKEL,16)
			for j in int(h*2.):
				branch(p+Vector3.UP*j*.5,p+Vector3.UP*(j*.5+.24),2.067,2.067,STEEL,16)
		else:
			box(p+Vector3.UP*h*.5,Vector3(3.81,h,3.47),NICKEL)
			for j in int(h*2.):
				box(p+Vector3.UP*(j*.5+.22),Vector3(3.834,.27,3.49),STEEL)
			for k in range(-3,4):
				box(p+Vector3(k*.59,h*.5,0),Vector3(.093,h,3.58),NICKEL)
	# 东西向校道与两端的跨湾桥齐平相接，西桥穿过滨水商街预留的缺口。
	for end: float in [-1.,1.]:
		box(Vector3(33.5*end,-.23,0),Vector3(36.,.46,7.),Color("36353c"))
		box(Vector3(15.56*end,.003,0),Vector3(.11,.007,6.59),GRAPHITE)
		for side: float in [-1.,1.]:
			box(Vector3(33.5*end,.162,3.39*side),Vector3(36.,.343,.221),NICKEL)
			box(Vector3(33.5*end,.486,3.39*side),Vector3(36.,.061,.108),EDGE)
			box(Vector3(33.5*end,.006,3.01*side),Vector3(36.,.01,.091),NICKEL)
			for i in 15:
				box(Vector3((16.65+i*2.33)*end,.006,1.44+.101*side),Vector3(2.1,.01,.103),Color("b78242"))
			for i in 6:
				var q := Vector3((17.5+5.9*i)*end,0,3.39*side)
				box(q-Vector3.UP*.84,Vector3(.71,1.21,.734),STEEL)
				line(q,q+Vector3.UP*1.95,.071,GRAPHITE)
				line(q+Vector3.UP*1.95,q+Vector3(0,2.18,-.629*side),.102,EDGE)
	# 两条高架在远岸分层交叉，东线列车在传送门上方经过。
	for i in 2:
		var axes := Basis(Vector3.UP,-PI*.5*i)
		var p := Vector3(0,VIADUCT_HEIGHT-1.65,-22.5) if i==0 else Vector3(34.,VIADUCT_HEIGHT,0)
		_block(p,Vector3(103.,.381,2.08),NICKEL,axes)
		_block(p-Vector3.UP*.212,Vector3(103.,.153,1.61),STEEL,axes)
		for s: float in [-1.,1.]:
			_block(p+Vector3.UP*.21+axes.z*.67*s,Vector3(103.,.081,.187),STEEL,axes)
		for j in range(-7,7):
			var pier := p+axes.x*(j*7.+3.5)
			_block(pier+Vector3.DOWN*(p.y*.5+.83),Vector3(.489,p.y+1.1,.748),NICKEL,axes)
			_block(pier+Vector3.DOWN*.381,Vector3(1.1,.314,1.589),STEEL,axes)
	# 湾中两片相交的扭转雕塑。
	for island: Vector3 in [Vector3(14.5,0,-20.8),Vector3(22.2,0,-6.2)]:
		branch(island-Vector3.UP*1.42,island,3.86,4.15,STEEL,28)
		branch(island,island+Vector3.UP*.22,3.93,3.81,Color("567477"),28)
		for s: float in [-1.,1.]:
			var prev := island+Vector3(.23*s,.15,0)
			for j in 14:
				var t := (j+1)/14.
				var tip := island+Vector3(s*.59*cos(t*4.39),t*(4.45+.49*s),s*.41*sin(t*4.39))
				branch(prev,tip,.49*(1.-j/14.),.49*(1.-t),EDGE if s>0 else NICKEL,8)
				prev = tip
	_paint(stage,"Skyline1",Finish.WALL)
	for i in range(-2,3):
		var p := Vector3(i*2.92,0,0)
		stone(p,Vector3(2.869,.864,1.19),.154,Color("d7d7db"))
		box(p+Vector3.UP*.038,Vector3(2.785,.312,1.224),Color("425476"))
		box(p+Vector3.DOWN*.232,Vector3(2.836,.069,1.214),DIODE)
		for j in range(-3,4):
			box(p+Vector3(j*.391,.039,0),Vector3(.051,.338,1.236),NICKEL)
	_train = _paint(stage,"Skyline2",Finish.METAL)
	_train.position = Vector3(34.,VIADUCT_HEIGHT+.69,0)
	_train.rotation.y = -PI*.5
	# 屋顶的翼徽为双面实体，旋转到侧面时由投影自然变窄。
	_wings(Vector3.ZERO,.721,ICE)
	arc(Vector3.ZERO,.805,.046,.076,0,TAU,DIODE)
	_seal = _batch(stage,"Rotor")
	_seal.position = Vector3(AXIS+HALL_WING*HALL_SCALE.x,6.18*HALL_SCALE.y+.87,-12.6)

func _garden(stage: Node3D) -> void:
	_rng.seed = 41417
	var grove := [Vector3(-12.51,0,5.33),EAST_BED,Vector3(13.47,0,-5.51),
		Vector3(-13.89,0,-5.03),Vector3(7.93,0,-7.29),Vector3(1.91,0,5.67),Vector3(-6.86,0,5.41)]
	var overhangs: Array[Vector3] = []
	var clusters: Array[Vector3] = []
	var blossoms: Array[bool] = []
	var bark := Color("473848")
	for i in grove.size():
		var p: Vector3 = grove[i]
		var street_tree := i>=5
		var fork := p+Vector3(.19,2.59 if street_tree else 1.84,.08)
		branch(p,fork,.268,.137,bark)
		for j in 7:
			var a := TAU*j/7.+i
			var reach := Vector3(cos(a),0,sin(a))
			var mid := fork+reach*_rng.randf_range(.45,1.15)+Vector3.UP*_rng.randf_range(.43,1.16)
			var crown := mid+reach*_rng.randf_range(.31,.84)+Vector3.UP*_rng.randf_range(.53,1.11)
			if j==0:
				crown = fork+Vector3(.18,2.68,.06)
			# 行道树的主枝沿街挑高，伸展的细枝只在路沿上方垂下。
			if street_tree:
				crown.y = maxf(crown.y,4.79)
				if j in [4,5]:
					var inward := -1. if i==5 else 1.
					mid = fork+Vector3((.57+.31*(j-4))*inward,1.64,-1.38)
					crown = p+Vector3((.84+(j-4)*1.08)*inward,4.29,2.79-p.z)
			# 门边的花树向阶梯一侧伸展，西侧枝叶不穿进斜撑或玻璃。
			if i==4:
				mid.x = maxf(mid.x,7.64)
				crown.x = maxf(crown.x,8.22)
			if i==1:
				crown.x = maxf(crown.x,8.66)
			if i==3:
				crown.x = minf(crown.x,-13.66)
			branch(fork,mid,.118,.072,bark,7)
			branch(mid,crown,.073,.023,bark,7)
			branch(mid,mid.lerp(crown,.81)+reach.cross(Vector3.UP)*.51,.045,.012,bark,6)
			if street_tree and j in [4,5]:
				overhangs.append(crown)
			else:
				clusters.append(crown)
				blossoms.append(i in [1,2,4])
	var shoots: Array[Vector3] = []
	for center in overhangs:
		for j in 9:
			var a := j*TAU/9.
			var end := center+Vector3(cos(a),_rng.randf_range(-.39,.19),sin(a))*_rng.randf_range(.47,.94)
			branch(center,end,.022,.006,bark,5)
			for k in 5:
				shoots.append(center.lerp(end,.23+.185*k))
	_paint(stage,"Trunks",Finish.WALL)
	# 花篱与树冠的外层同样会挡镜头，和枝干一样按完整三角面参与避让。
	for spec: Vector3 in BEDS:
		var w := _bed_width(spec)
		for j in ceili(w*2.):
			var p := spec+Vector3(-w*.5+.25+j*.47,.587,0)
			_clump(p,Vector3(.366,.221,.51),Color("3c604b"))
			for i in 19:
				var tip := p+Vector3(_rng.randf_range(-.28,.28),.119,_rng.randf_range(-.472,.472))
				_sprig(tip,.082,Color("6c864c") if i%3 else Color("b3a575"))
	for bed: Vector3 in VERGE:
		for j in 11:
			var root := bed+Vector3(-.68+j*.136,.357,_rng.randf_range(-.16,.16))
			var tip := root+Vector3(_rng.randf_range(-.11,.11),_rng.randf_range(.19,.426),-.056)
			branch(root,tip,.016,.004,Color("45394a"),5)
			_clump(root+Vector3.UP*.122,Vector3(.229,.15,.225),Color("303f37"))
			for k in 7:
				_sprig(root.lerp(tip,.39+.1*k),.084,Color("31423c").lerp(Color("808159"),_rng.randf()))
	_paint(stage,"Hedges",Finish.LEAVES)
	# 近眼的悬枝以疏密不同的叶束收边，透出枝间天空，不用实心树冠填满。
	for shoot in shoots:
		for k in 6:
			var tip := shoot+Vector3(_rng.randf_range(-.14,.14),_rng.randf_range(-.15,.17),_rng.randf_range(-.14,.14))
			var color := Color("192433").lerp(Color("58653a"),_rng.randf())
			_sprig(tip,_rng.randf_range(.068,.136),color)
	for i in clusters.size():
		var pink := blossoms[i]
		var dark := Color("75426e") if pink else Color("212939")
		var light := Color("ffbacf") if pink else Color("84935e")
		var center := clusters[i]
		_clump(center,Vector3(.96,.479,.89),dark.lerp(light,.27))
		for j in 14:
			var a := TAU*j/14.+_rng.randf_range(-.14,.14)
			var q := center+Vector3(cos(a)*.82,_rng.randf_range(-.32,.46),sin(a)*.79)
			var tint := dark.lerp(light,clampf(.43+(q.y-center.y)*.87+.09*cos(a),.08,.95))
			var r := Vector3(.438,.291,.436)*_rng.randf_range(.72,1.29)
			_clump(q,r,tint)
			for k in 16:
				var angle := _rng.randf()*TAU
				var elevation := _rng.randf_range(-.87,.99) if k<11 else _rng.randf_range(-3.,-1.35)
				var direction := Vector3(cos(angle),elevation,sin(angle)).normalized()
				var spot := q+direction*r
				var dye := tint.lerp(light,clampf(.19+.36*direction.y+_rng.randf_range(-.13,.14),0.,.64))
				_sprig(spot,_rng.randf_range(.071,.137),dye)
	_paint(stage,"Crowns",Finish.LEAVES)

func _clump(p: Vector3, radii: Vector3, color: Color) -> void:
	var belt := PackedVector3Array()
	for i in 8:
		var angle := TAU*i/8.
		belt.append(p+Vector3(cos(angle),_rng.randf_range(-.26,.26),sin(angle))*radii*_rng.randf_range(.84,1.19))
	for i in 8:
		var a := belt[i]
		var b := belt[(i+1)%8]
		var c := color.lightened(_rng.randf_range(0,.068))
		var top := p+Vector3.UP*radii.y
		var base := p-Vector3.UP*radii.y*.78
		var u := a.lerp(top,.51)+(a-p)*.211
		var v := b.lerp(top,.51)+(b-p)*.211
		wash_triangle(base,b,a,Vector3.DOWN,c.darkened(.43),c,c)
		face(a,b,v,u,c)
		wash_triangle(u,v,top,Vector3.UP,c,c,c.lightened(.18))

func _sprig(p: Vector3, r: float, tint: Color) -> void:
	var angle := _rng.randf()*TAU
	for j in 3:
		var a := angle+TAU*j/3.
		var axis := Vector3(cos(a),_rng.randf_range(-.76,1.09),sin(a))*r
		var edge := axis.cross(Vector3.UP)*.46
		var vein := p+axis*.69+Vector3.UP*r*.17
		var tip := p+axis*1.52
		wash_triangle(p,vein+edge,tip,Vector3.UP,tint.darkened(.24),tint,tint.lightened(.09))
		wash_triangle(p,vein-edge,tip,Vector3.UP,tint.darkened(.31),tint.darkened(.12),tint)

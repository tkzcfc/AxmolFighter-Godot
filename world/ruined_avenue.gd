extends "res://world/environment_forms.gd"
## 黄昏遭遇战。沿 -Z 看向旧城区，+X 是公路延伸方向。

const DECK := Vector2(7.25,6.25)
const WASH := preload("res://world/ruined_wash.gdshader")
const TAR := Color("252637")
const STEEL := Color("333239")
const DUST := Color("656478")
const CHALK := Color("97929b")
const RUST := Color("534a49")
const REBAR := Color("242430")
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
var _rng := RandomNumberGenerator.new()
var _paint := ShaderMaterial.new()
var _leaves := ShaderMaterial.new()


func build(stage: Node3D) -> void:
	_rng.seed = 2010101
	_paint.shader = WASH
	_leaves.shader = WASH
	_leaves.set_shader_parameter("woodland",true)
	_broken_ends(stage)
	_roadbed()
	_shoulder(Basis.IDENTITY,true)
	_shoulder(Basis(UP,PI),false)
	_batch(stage,"FracturedRoad")
	# Separate streams keep changes to loose grit or foliage from moving distant landmarks.
	_rng.seed = 613
	_scrub_and_gravel()
	_batch(stage,"AsphaltFractures")
	_rng.seed = 782
	_collapse(stage)
	_batch(stage,"BrokenSpans")
	_rng.seed = 309
	_lower_streets()
	_batch(stage,"District0")
	_rng.seed = 496
	_greenbelt()
	_batch(stage,"District2")
	_rng.seed = 114
	_quarter()
	_batch(stage,"District1")
	_rng.seed = 325
	_skyline()
	_batch(stage,"Skyline0")


func wind(time: float) -> void:
	_paint.set_shader_parameter("breeze",time)
	_leaves.set_shader_parameter("breeze",time)


func _batch(stage: Node3D, label: String) -> void:
	flush(stage,label)
	var mesh := stage.get_child(-1) as MeshInstance3D
	mesh.material_override = _leaves if label == "District2" else _paint


func _r(lo: float, hi: float) -> float:
	return _rng.randf_range(lo,hi)


func _radial() -> Vector3:
	return X.rotated(UP,_r(-PI,PI))


func _beam(p: Vector3, size: Vector3, col: Color, axes := Basis.IDENTITY) -> void:
	var x := axes.x * size.x * .5
	var y := axes.y * size.y * .5
	var z := axes.z * size.z * .5
	for sign_y: float in [-1.,1.]:
		var a := p + x*sign_y
		var b := p + y*sign_y
		var c := p + z*sign_y
		panel(a-y-z,a+y-z,a+y+z,a-y+z,x*sign_y,col)
		panel(b-x-z,b+x-z,b+x+z,b-x+z,y*sign_y,col)
		panel(c-x-y,c+x-y,c+x+y,c-x+y,z*sign_y,col)


func _rod(a: Vector3, b: Vector3, width: float, col: Color) -> void:
	var axis := a.direction_to(b)
	var ref := Z if absf(axis.z) < .9 else X
	var v := axis.cross(ref).normalized()
	_beam((a+b)*.5,Vector3(a.distance_to(b),width,width),col,Basis(axis,v,axis.cross(v)))


# The rough fracture face, dark underside and chipped lip share the same outline.
func _shard(p: Vector3, size: Vector3, axes: Basis, color: Color, sides := 7) -> void:
	var ring := PackedVector3Array()
	var h := axes.y * size.y * .5
	for i in sides:
		var t := TAU * (i + _r(-.23,.23))/sides
		ring.append((axes.x*size.x*cos(t)+axes.z*size.z*sin(t))*_r(.4,.6))
	var crown := p + h*1.15 + ring[0]*.18
	for i in sides:
		var a := ring[i]
		var b := ring[(i+1)%sides]
		var n := a+b
		var lo := p-h+a*.79
		var end := p-h+b*.79
		var u := p+a+h*.42
		var v := p+b+h*.42
		var q := p+h+a*.82
		var r := p+h+b*.82
		facet(lo,end,p-h,-h,TAR)
		panel(lo,end,v,u,n,color.darkened(_r(.17,.41)))
		panel(u,v,r,q,n+h,color.lerp(CHALK,_r(.0,.41)))
		facet(q,r,crown,h,color.darkened(_r(.0,.11)))
		if size.x > .42 and i%3 == 0:
			var tip := q.lerp(crown,.52)+h*.009
			var elbow := q.lerp(r,.06)+h*.009
			facet(q+h*.009,elbow,tip,h,TAR)
			facet(tip,tip.lerp(elbow,.2),tip.lerp(r,.22)+h*.009,h,STEEL)
			facet(u+h*.005,u.lerp(v,.085)+h*.005,elbow,n+h,TAR)


# Outside the play area the road tears across its width, then sinks in separate
# sections. The same world-space UVs carry both painted lines across the split.
func _broken_ends(stage: Node3D) -> void:
	var asphalt := SurfaceTool.new()
	asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.,1.]:
		var profile := [1.6,1.04,1.9,1.21,1.03,2.4,3.3,2.6,2.9,2.12,1.89,2.36,1.84] if s<0 else \
			[3.4,3.1,2.2,2.68,1.78,1.23,1.42,.81,1.04,2.05,1.37,1.88,2.54]
		var prev := PackedVector3Array()
		for i in 49:
			var z := DECK.y*(i/24.-1.)
			var j := mini(i >> 2,11)
			var reach := lerpf(profile[j],profile[j+1],i*.25-j)+_r(-.19,.19)
			var root := Vector3(DECK.x*s,0,z)
			var lip := root+X*s*reach
			var gap := .35+.72*smoothstep(-2.,2.,s*z)+_r(.0,.22)
			var split := lip+Vector3(s*gap,-.065-.082*gap,0)
			var end := root+Vector3(s*(5.7+.81*sin(z*1.47)+_r(-.51,.51)),-1.14-.13*s*z,0)
			var row := PackedVector3Array([root,lip,split,end])
			if i > 0:
				_span(asphalt,prev[0],prev[1],lip,root,i)
				_span(asphalt,prev[2],prev[3],end,split,i)
				if i%3 == 0:
					var rod := lip-UP*_r(.13,.52)
					var kink := rod+Vector3(s*_r(.17,.51),-.04,.04)
					_rod(rod,kink,.034,REBAR)
					_rod(kink,kink+Vector3(s*.26,-.31,.11),.031,RUST)
				if _rng.randf()<.25:
					var chip := _r(.11,.58)
					_shard(lip-X*s*chip*.25,Vector3(chip,chip*.4,chip*.84),Basis(Z,_r(-.48,.48)),STEEL,5)
				if i in [9,31,34,41]:
					var tilt := Basis(Z,_r(-.36,.56))*Basis(UP,_r(.2,.69))
					_shard(split+X*s*.44,Vector3(1.42,.47,1.03),tilt,DUST.darkened(.31))
			prev = row
		for sign_z: float in [-1.,1.]:
			var a := Vector3(s*DECK.x,0,sign_z*(DECK.y-.09))
			var reach: float = profile[0 if sign_z<0 else -1]
			var b := a+X*s*(reach-.16)
			_rod(a,b,.19,STEEL)
			var cap := a+UP*.67
			var torn := b+UP*(.48 if s==sign_z else .64)
			_rod(a,cap,.09,STEEL)
			_rod(b,torn,.095,STEEL)
			_rod(cap,torn,.132,STEEL)
			_rod(torn,torn+Vector3(s*.86,-.65,sign_z*.31),.122,STEEL)
	var surface := MeshInstance3D.new()
	surface.name = "ShearedAsphalt"
	surface.mesh = asphalt.commit()
	var pavement := stage.get_node("Pavement") as MeshInstance3D
	surface.material_override = pavement.get_active_material(0)
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(surface)


func _span(asphalt: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, row: int) -> void:
	var east := b.x>a.x
	for p: Vector3 in ([a,b,c,a,c,d] if east else [a,c,b,a,d,c]):
		asphalt.set_uv(Vector2(p.x,p.z)/(DECK*2.)+Vector2.ONE*.5)
		asphalt.add_vertex(p)
	var down := -UP*.83
	panel(a+down,b+down,c+down,d+down,-UP,TAR)
	var outward := X if east else -X
	for edge in [[b,c,outward],[a,d,-outward]]:
		var p: Vector3 = edge[0]
		var q: Vector3 = edge[1]
		var normal: Vector3 = edge[2]
		var bevel := down*.14+normal*.042
		panel(p,q,q+bevel,p+bevel,normal,DUST.darkened(.22))
		panel(p+bevel,q+bevel,q+down,p+down,normal,Color("383847"))
	if row == 1:
		panel(a,b,b+down,a+down,-Z,STEEL)
	if row == 48:
		panel(c,d,d+down,c+down,Z,STEEL)


func _roadbed() -> void:
	_beam(-UP*.32,Vector3(DECK.x*2.,.634,DECK.y*2.),Color("424258"))
	_beam(-UP*.74,Vector3(14.21,.27,12.21),TAR)
	for i in 6:
		var z := (i-2.5)*2.24
		_beam(Vector3(0,-1.32,z),Vector3(14.,.96,.34),Color("353749"))
		_beam(Vector3(0,-1.79,z),Vector3(14.05,.13,.64),Color("525267"))
	for s: float in [-1.,1.]:
		var head := X*s*4.72-UP*2.1
		_beam(head,Vector3(1.35,.6,12.),DUST)
		var pier := head+Z*s*1.24
		_beam(pier-UP*4.,Vector3(1.34,8.,1.74),Color("48495d"))
		for z: float in [-1.,1.]:
			_rod(pier-UP*2.8,head+Z*z*4.8,.94,Color("49485c"))
		var stub := head-Z*s*4.16
		_beam(stub-UP*.73,Vector3(1.12,1.47,1.46),STEEL)
		_shard(stub-UP*1.47,Vector3(1.37,.66,1.53),Basis.IDENTITY,DUST)
		for i in 7:
			var p := stub+_radial()*.51-UP*1.28
			_rod(p,p-UP*_r(.73,1.89)+_radial()*.31,.046,RUST)
		_shard(stub-UP*6.45,Vector3(4.16,4.12,3.52),Basis(Z,s*.23),STEEL)


func _shoulder(axes: Basis, north: bool) -> void:
	var origin := -axes.z*DECK.y
	var span := DECK.x
	var x := axes.x
	var z := axes.z
	var count := ceili(span*1.6)
	var step := span*2./count
	for i in count:
		var a := origin+x*(step*i-span)
		var drop := _r(.02,.15)
		var path := PackedVector2Array([Vector2(.01,-.43),Vector2(step-.02,-.43),
			Vector2(step-.02,-drop),Vector2(step-.09,.015),Vector2(step-.23,.08),
			Vector2(.19,.086),Vector2(.1,.04),Vector2(.01,.025)])
		relief(a+z*.075,path,.33,DUST.darkened(_r(.02,.33)),axes)
		if i%4 != (0 if north else 2):
			_beam(a+x*step*.5+UP*.087+z*.173,Vector3(step-.49,.012,.048),CHALK,axes)
		else:
			for j in 3:
				var tail := a+x*_r(.1,step)-UP*_r(.12,.4)
				var bend := tail-z*_r(.25,.55)
				_rod(tail,bend,.025,REBAR)
				_rod(bend,bend+_radial()*.35-UP*.29,.023,RUST)
	# Long, clean gaps in the railing frame the skyline. The ends buckle independently.
	var lengths := [-6.77,-3.63,-3.16,-.24,1.16,4.37,6.3,7.24] if north else \
		[-6.7,-4.7,-2.51,.24,.85,2.78,3.61,6.82]
	for j in range(0,lengths.size(),2):
		var start: float = lengths[j]
		var run: float = lengths[j+1]-start
		var anchor := origin+x*start+z*.085
		# Lower collapsed sections at the corners keep a low camera clear of the rails.
		var height := .689 if north or j == 4 else .492
		var beam := anchor+UP*height
		var rails := maxi(2,roundi(run/.81))
		for i in rails:
			var base := anchor+x*((i+.48)*run/rails)
			_beam(base+UP*height*.5,Vector3(.093,height-.069,.116),STEEL,axes)
			_beam(base+UP*.1,Vector3(.176,.042,.171),RUST,axes)
		_beam(beam+x*run*.5,Vector3(run,.124,.119),Color("292930"),axes)
		_beam(beam+x*run*.5+UP*.07,Vector3(run+.012,.021,.174),Color("605d5d"),axes)
		_beam(beam+x*run*.5-UP*.07,Vector3(run,.018,.16),REBAR,axes)
		var bent := beam-x*.29-UP*(height-.16 if j == 6 else .158)+z*_r(-.12,.12)
		_rod(beam,bent,.104,STEEL)
		_rod(beam+UP*.068,bent+UP*.068,.029,Color("575357"))
	var stop := origin+x*(5.43 if north else -4.24)+z*.17
	axes = Basis(x*(1.85 if north else 1.4),UP*(1.76 if north else 1.36),z)
	relief(stop,PackedVector2Array([Vector2(0,0),Vector2(.07,.57),Vector2(.65,.57),
		Vector2(.68,.49),Vector2(.76,.47),Vector2(.74,.4),Vector2(.87,.31),
		Vector2(.96,.31),Vector2(1.01,.18),Vector2(1.01,0)]),.38,Color("646779"),axes)
	_beam(stop+axes*Vector3(.36,.575,0),Vector3(.58,.028,.392),CHALK,axes)
	_beam(stop+axes*Vector3(.394,.34,0),Vector3(.721,.018,.39),STEEL,axes)
	for i in 5:
		_shard(stop+axes*Vector3(.65+.07*i,.54-.078*i,0),Vector3(.13,.092,.38),axes,CHALK,5)


func _pile(stage: Node3D, at: Vector3, axes: Basis, scale: float) -> void:
	shadow(stage,at+UP*.007+axes.z*.28,Vector2(3.25,1.95)*scale,Color(.046,.039,.093,.92),axes.get_euler().y)
	for i in 24:
		var distance := _r(.12,1.15)
		var radius := (.195+1.-distance)*scale
		var offset := _radial()*distance
		offset.z *= .57
		var p := at+axes*offset*scale+UP*radius*.18
		var spin := axes*Basis(UP,_r(-1.,1.))*Basis(Z,_r(-.6,.6))
		_shard(p,Vector3(.94,.42,.79)*radius,spin,DUST.darkened(_r(.0,.35)))
	var pivot := at+UP*.57*scale
	var tilt := axes*Basis(Z,.43)*Basis(X,-.22)
	_shard(pivot,Vector3(1.6,.42,1.13)*scale,tilt,Color("737384"),9)
	_shard(pivot+axes.x*.48*scale-UP*.23*scale,Vector3(1.34,.36,1.06)*scale,
		axes*Basis(Z,-.35),DUST)
	for i in 6:
		var root := pivot+tilt.z*(i-2.5)*.116*scale
		var joint := root-tilt.x*_r(.84,1.09)*scale
		var end := joint+axes*Vector3(-.25,_r(-.37,.56),_r(-.18,.23))*scale
		_rod(root,joint,.029*scale,REBAR)
		_rod(joint,end,.028*scale,STEEL)
		_rod(end,end-tilt.x*.17*scale,.024*scale,RUST)


func _collapse(stage: Node3D) -> void:
	_pile(stage,Vector3(8.76,0,-6.05),Basis.IDENTITY,1.07)
	_pile(stage,Vector3(-6.15,0,-6.09),Basis(UP,2.85),.68)
	_pile(stage,Vector3(8.82,0,3.68),Basis(UP,-1.02),.71)
	_pile(stage,Vector3(-9.83,0,-.15),Basis(UP,1.85),.68)
	_pile(stage,Vector3(-3.31,0,6.13),Basis(UP,3.4),.92)
	# An enamel sign torn from its post and jammed against the western rubble.
	var axes := Basis(Z,-.53)*Basis(X,-.76)
	var p := Vector3(-6.32,.195,-5.57)
	relief(p,PackedVector2Array([Vector2(-.34,.19),Vector2(.34,.19),Vector2(.31,-.21),
		Vector2(-.11,-.21),Vector2(-.16,-.12),Vector2(-.27,-.14)]),.038,Color("405574"),axes)
	for i in 3:
		var tip := p+axes*Vector3(i*.115-.046,0,.022)
		for s: float in [-1.,1.]:
			_rod(tip,tip+axes*Vector3(-.089,.079*s,0),.022,CHALK)
	_rod(p+axes*Vector3(-.32,.17,.022),p+axes*Vector3(.33,.17,.022),.017,CHALK)


func _grass(at: Vector3, height: float, tone: Color) -> void:
	for blade in 13:
		var direction := _radial()
		var h := height*_r(.36,1.25)
		var root := at+direction*h*.32
		var edge := direction.cross(UP)*(.007+h*.038)
		var joint := root+(direction*.36+UP*.7)*h
		var tip := root+(direction*_r(.61,1.36)+UP*_r(.6,1.28))*h
		var base := tone.darkened(.54)
		var light := Color(tone.lightened(_r(.0,.12)),1.-minf(1.,h*2.))
		wash_triangle(root-edge,root+edge,joint+edge,UP,base,base,tone)
		wash_triangle(root-edge,joint+edge,joint-edge,UP,base,tone,tone)
		wash_triangle(joint-edge,joint+edge,tip,UP,tone,tone,light)


# A low V-section between raised, chipped lips. The asphalt itself stays at y=0.
func _fissure(p: Vector3, along: Vector3, steps: int, width: float, forks: bool) -> void:
	var side := along.cross(UP)
	var last := side*width
	for i in steps:
		var q := p+along*_r(.08,.24)+side*_r(-.073,.073)
		if absf(q.x)>DECK.x-.13 or absf(q.z)>DECK.y-.13:
			return
		var rim := side*width*_r(.42,1.42)*(1.-float(i)/steps)
		for s: float in [-1.,1.]:
			var a := p+last*s+UP*.005
			var b := q+rim*s+UP*.005
			panel(p,a,b,q,UP,TAR)
			panel(a,p+last*s*1.76-UP*.003,q+rim*s*1.76-UP*.003,b,UP,DUST if s>0 else STEEL)
		if forks and i%11 == 4:
			_fissure(q,along.rotated(UP,_r(.68,1.42)*(-1. if i%2 else 1.)),13,width*.68,false)
		if _rng.randf()<.045:
			for j in _rng.randi_range(2,5):
				_grass(p+along*.039*j,_r(.045,.115),Color("47472f"))
		last = rim
		p = q


func _scrub_and_gravel() -> void:
	for side in 4:
		var axes := Basis(UP,-side*PI*.5)
		var half := DECK if side%2 == 0 else Vector2(DECK.y,DECK.x)
		for i in 2:
			var p := axes*Vector3((i-1)*3.5+_r(-1.,1.),.003,-half.y+.21)
			_fissure(p,axes.z.rotated(UP,_r(-.84,.84)),_rng.randi_range(19,37),.009,true)
		for i in 4:
			var p := axes*Vector3(_r(1.-half.x,half.x-1.),0,-half.y+_r(.55,1.95))
			_litter(p,axes,_r(.54,.83))
		for i in (10 if side%2 == 0 else 3):
			var p := axes*Vector3(_r(.6-half.x,half.x-.6),.012,-half.y+.29)
			for j in 5:
				_grass(p+axes.x*j*.093,_r(.085,.34),Color("343532"))
	_litter(Vector3(5.31,0,-3.07),Basis(UP,-.21),1.22)
	_litter(Vector3(1.67,0,-2.62),Basis(UP,.12),.8)
	_litter(Vector3(-2.42,0,3.63),Basis(UP,.43),.91)
	_litter(Vector3(-6.1,0,-1.8),Basis(UP,1.03),1.08)


func _litter(p: Vector3, axes: Basis, scale: float) -> void:
	for i in 21:
		var q := p+axes*Vector3(_r(-.92,.97),0,_r(-.42,.38))*scale
		var size := (_r(.22,.36) if i<3 else _r(.035,.18))*scale
		var spin := Basis(UP,_r(.0,TAU))*Basis(X,_r(-.4,.4))
		_shard(q+UP*.13*size,Vector3(1.,.44,.76)*size,spin,DUST.lerp(CHALK,_r(.0,.39)),5)
		if i<2:
			for j in 4:
				_grass(q+axes.x*j*.073,_r(.074,.18)*scale,Color("494729"))


# Overlapping, smooth lobes have smaller satellites on one side of the windward rim.
func _lobe(p: Vector3, r: float, tone: Color, detail: int) -> void:
	var turn := Basis(_radial(),_r(-.74,.74))
	var phase := _r(0,TAU)
	var size := Vector3(1.12,_r(.62,.85),.98)*r
	var sides := detail*2
	for row in detail:
		for i in sides:
			var a := turn*_tuft_pt(i,row,sides,detail,phase)
			var b := turn*_tuft_pt(i+1,row,sides,detail,phase)
			var c := turn*_tuft_pt(i+1,row+1,sides,detail,phase)
			var d := turn*_tuft_pt(i,row+1,sides,detail,phase)
			if row>0:
				_canopy_face(p,size,a,b,d,tone)
			if row<detail-1:
				_canopy_face(p,size,b,c,d,tone)


func _crown(p: Vector3, r: float, tone: Color) -> void:
	_lobe(p,r,tone,5)
	for i in 11:
		var d := X.rotated(UP,i*2.4)
		var q := p+(d*_r(.74,1.04)+UP*_r(-.31,.48))*r
		var tint := tone.lerp(Color("51543b"),_r(.05,.32))
		_lobe(q,r*_r(.17,.47),tint,3)


func _canopy_face(p: Vector3, size: Vector3, a: Vector3, b: Vector3, c: Vector3, tone: Color) -> void:
	for radial: Vector3 in [a,b,c]:
		_surface.set_normal(radial.normalized())
		_vertex(p+radial*size,Color(tone.darkened(.18-.16*radial.y),.77-.16*radial.y))


func _tree(at: Vector3, height: float) -> void:
	var bark := Color("25242b")
	var crotch := at+UP*height*.35+_radial()*.67
	branch(at-UP,crotch,.45,.23,bark,7)
	for i in 9:
		var sun := float(i)/9.
		var arm := X.rotated(UP,i*2.4)*height*_r(.26,.41)*(1.-sun*.64)
		var end := at+arm+UP*height*(.39+.61*sun)
		var bend := crotch+arm*.65+UP*height*.09
		branch(crotch,bend,.138,.089,bark,5)
		branch(bend,end,.093,.036,bark,5)
		_crown(end,height*_r(.135,.217),Color("21262a").lerp(Color("323627"),sun))


const GROVES := [Vector3(-16.5,5.9,-15),Vector3(23,1.5,-13),Vector3(21,2.65,-7),
	Vector3(21,.2,9),Vector3(14,2.53,17),Vector3(8,.38,20),Vector3(-12,1.48,19),
	Vector3(-20,1.64,10),Vector3(-20,2.83,-6)]


func _greenbelt() -> void:
	for place: Vector3 in GROVES:
		var root := Vector3(place.x,-3.23,place.z)
		_tree(root,place.y+3.23)
		_tree(root+_radial()*2.43,place.y+2.1)


func _lower_streets() -> void:
	# Broken viaduct over the lower streets; keep the highest foliage outside the orbit.
	_beam(-UP*10.4,Vector3(176.,1.,176.),Color("34384d"))
	for place: Vector3 in GROVES:
		var root := Vector3(place.x,-2.72,place.z)
		_shard(root-UP*3.69,Vector3(11.,7.8,9.),Basis.IDENTITY,Color("383a4b"),10)
		for j in 7:
			var p := root+_radial()*_r(2.29,4.25)
			_shard(p,Vector3(3.83,2.36,3.25),Basis(Z,_r(-.56,.56)),Color("393b4a"))
	for i in 46:
		var d := X.rotated(UP,i*TAU/46.)
		var p := d*_r(11.3,15.)-UP*_r(5.4,7.5)
		_shard(p,Vector3(5.,6.2,6.3),Basis(UP,_r(0,PI)),DUST.darkened(.38))
		for j in 3:
			_shard(p+UP*3.15+_radial(),Vector3(3.,1.5,2.3),Basis(Z,_r(-.63,.63)),DUST.darkened(.29))
	# The neighbouring carriageway has subsided. A few spans survive in the mist.
	for i in 7:
		var p := Vector3((i-3)*8.,_r(-3.62,-2.1),-25.)
		var tilt := Basis(Z,_r(-.19,.09))
		var leg := p+X*_r(-1.32,1.76)
		_rod(leg-UP*7.8,leg,1.34,STEEL)
		_rod(leg-UP*3.,p-X*2.52,.71,STEEL)
		if i == 3 or i == 1:
			_shard(leg,Vector3(3.45,.76,3.03),tilt,STEEL)
			var broken := leg+X*1.76-UP*1.27
			_shard(broken,Vector3(6.38,.92,4.15),Basis(Z,-.69),DUST.darkened(.28))
			continue
		_beam(p,Vector3(7.76,.62,4.33),Color("4c4d5b"),tilt)
		for j in 3:
			var start := p+tilt*Vector3(-3.+2.3*j,.38,2.)
			if _rng.randf()<.73:
				_beam(start,Vector3(2.1,.27,.25),DUST,tilt)
			else:
				_rod(start,start+Vector3(_r(-.79,.31),_r(.59,1.38),0),.09,STEEL)
				_shard(start,Vector3(2.8,.81,1.45),tilt,STEEL)


# Window bays leave genuine openings between piers. Each storey has a floor and a
# recessed spine; at the torn end the slab, lintel and wiring break at different points.
func _tenement(at: Vector3, angle: float, profile: PackedInt32Array) -> void:
	var axes := Basis(UP,angle)
	var wall := Color("46475a")
	var pitch := 1.21
	var rise := 1.86
	var depth := 5.38
	var length := profile.size()*pitch
	var origin := at-axes.x*length*.5
	for floor_index in profile[-1]:
		var first := 0
		while profile[first] <= floor_index:
			first += 1
		var base := origin+axes.y*rise*floor_index+axes.x*first*pitch
		var run := length-first*pitch
		var center := base+axes.x*run*.5
		var slab := Vector3(run+.15,.21,depth+.16)
		_beam(center,slab,wall,axes)
		_beam(center+UP*.92,Vector3(run-.28,1.84,.31),TAR,axes)
		if floor_index == profile[-1]-1:
			_beam(center+UP*rise,slab,wall,axes)
			var roof := center+UP*(rise+.19)
			_beam(roof,Vector3(run-.18,.24,.14),STEEL,axes)
			_beam(roof+axes.z*1.36,Vector3(1.4,.85,1.71),wall,axes)
			for j in 6:
				var foot := roof+axes.z*(j-2.5)*.86-axes.x*run*.46
				_rod(foot-UP*.21,foot+axes.x*.19+UP*_r(.34,1.1),.047,REBAR)
		for s: float in [-1.,1.]:
			var sill := base+axes.z*s*depth*.5
			var color := wall.darkened(_r(.0,.15))
			_beam(sill+axes.x*run*.5+UP*.188,Vector3(run,.35,.25),color,axes)
			_beam(sill+axes.x*run*.5+UP*1.66,Vector3(run,.27,.25),color,axes)
			for bay in range(first,profile.size()):
				var p := sill+axes.x*pitch*(bay-first)
				if bay == first and first>0:
					var torn := p+axes.x*.27+UP*1.46
					_rod(torn,torn-axes.x*.55-UP*.68,.087,REBAR)
					continue
				_beam(p+UP*.93,Vector3(.54,1.39,.24),color,axes)
				if bay%3 == 0:
					_beam(p+UP*.93,Vector3(.37,1.9,.47),wall,axes)
				if _rng.randf()<.46:
					_beam(p+axes.x*.6+UP*.91-axes.z*s*.39,Vector3(.83,1.38,.12),Color("242637"),axes)
				if _rng.randf()<.3:
					var a := p+UP*1.46+axes.z*s*.135
					for i in 4:
						var b := a-UP*.26+axes.x*_r(-.19,.19)
						_rod(a,b,_r(.017,.055),STEEL)
						a = b
			var edge := base+axes.x*run+axes.z*s*depth*.24
			_beam(edge+UP*.93,Vector3(.32,1.83,1.66),color,axes)
		_beam(base+axes.x*run+UP*.93,Vector3(.41,1.83,.67),wall,axes)
		if first>0:
			var fall := axes*Basis(Z,_r(.44,.97))
			var tip := base-fall.x*1.69
			_beam(tip,Vector3(3.76,.27,depth*.92),TAR,fall)
			for j in 9:
				var p := tip+axes.z*_r(-2.48,2.48)+fall.x*_r(-1.64,1.45)
				_shard(p+fall.y*.32,Vector3(2.1,1.04,1.72),fall*Basis(X,_r(-.48,.48)),DUST.darkened(_r(.16,.56)))
				var rebar := p-fall.x*1.05
				_rod(p,rebar,.046,STEEL)
				_rod(rebar,rebar+UP*_r(.48,1.46)-axes.x*.7,.037,REBAR)


func _highrise(at: Vector3, angle: float, width: float, height: float, ribs: int) -> void:
	var axes := Basis(UP,angle)
	var color := Color("44485b").darkened(_r(.08,.23))
	var core := at+UP*(height-1.35)*.5
	_beam(core,Vector3(width*.83,height-1.35,width*.81),color.darkened(.36),axes)
	var spacing := width/ribs
	for i in 4:
		var face_axes := axes*Basis(UP,i*PI*.5)
		var edge := at+face_axes.z*width*.43-face_axes.x*(width-spacing)*.5
		var broken := _rng.randi_range(1,ribs-2)
		for j in ribs:
			var p := edge+face_axes.x*j*spacing
			var cut := maxf(0.,2.18-absf(j-broken))*_r(1.,3.14)
			var h := height-_r(.09,.86)-cut
			var tint := color.darkened(_r(0,.26))
			_beam(p+UP*h*.5,Vector3(spacing*.8,h,.21),tint,face_axes)
			var rib := p+face_axes.x*spacing*.44+face_axes.z*.18
			_beam(rib+UP*h*.5,Vector3(.084,h,.26),color.lightened(.085),face_axes)
			_rod(rib+UP*h,rib+UP*(h+_r(.13,1.14))+face_axes.x*.08,.04,STEEL)
			for k in range(3,ceili(h/1.31)):
				if _rng.randf() < .28:
					continue
				var sill := p+UP*1.31*k+face_axes.z*.13
				_beam(sill,Vector3(spacing,.14,.17),color.lightened(.049),face_axes)
				if k%3 == 0:
					_beam(sill-UP*.6,Vector3(spacing*.72,.91,.035),TAR,face_axes)
		for j in 5:
			var p := edge+face_axes.x*(broken*spacing+_r(-.84,.84))
			_shard(p+UP*(height-_r(.62,2.32)),Vector3(1.35,1.28,.83),face_axes*Basis(Z,_r(-1.,1.)),color)
	_beam(at+UP*(height-.72),Vector3(width*.57,1.38,width*.41),color,axes)


func _overturned(at: Vector3, angle: float) -> void:
	var axes := Basis(UP,angle)
	var fall := axes*Basis(Z,-.46)*Basis(X,.17)
	var height := 9.25+at.y
	_shard(at-UP*(height*.5+.88),Vector3(6.92,height,5.43),axes,Color("39394a"))
	for j in 15:
		var q := at+_radial()*_r(.64,2.96)-UP*_r(.57,1.65)
		_shard(q,Vector3(3.23,.89,2.65),axes*Basis(Z,_r(-.72,.72)),DUST.darkened(_r(.11,.4)))
	_shard(at+UP*.21,Vector3(6.67,.81,4.1),fall,DUST,9)
	for i in 6:
		var p := at+fall.z*(i-2.5)*.44
		var joint := p+fall.x*3.36
		_rod(p,joint,.098,STEEL)
		_rod(joint,joint-UP*_r(.53,1.47)+axes.x*.49,.092,REBAR)


func _quarter() -> void:
	_overturned(Vector3(-10.2,1.46,-15.8),-.41)
	_overturned(Vector3(18,.18,-3.8),-1.53)
	_overturned(Vector3(-4,.16,17.6),2.66)
	_overturned(Vector3(-18,.16,1.1),1.35)
	_tenement(Vector3(30,-10,-16),-.15,[4,5,6,6,7,9,10,11,12,12,12,12])
	_tenement(Vector3(23,-10,14),-1.93,[4,5,6,8,9,9,9,10,10])
	_tenement(Vector3(-14,-10,21),2.89,[4,4,6,7,7,8,9,9,10,10])
	_tenement(Vector3(-22,-10,-12),1.31,[5,5,6,8,8,9,9,9])
	# The central gap is intentional: from the west end of the deck one sees
	# the low, distant roofs between the fallen slabs and the unequal twin towers.
	_highrise(Vector3(25.6,-10,-28),-.22,3.78,26.2,6)
	_highrise(Vector3(35,-10,-26),-.56,6.12,28.1,8)
	_highrise(Vector3(-24,-10,-32),.31,5.32,22.8,6)
	_highrise(Vector3(-30,-10,-30),.57,4.62,24.4,5)
	_highrise(Vector3(32,-10,-10),-.16,4.65,22.9,6)
	_highrise(Vector3(36,-10,6),.35,5.2,20.6,7)
	_highrise(Vector3(20,-10,32),-.33,6.52,25.1,7)
	_highrise(Vector3(-2,-10,37),.56,3.84,20.6,5)
	_highrise(Vector3(-30,-10,18),-.36,6.1,23.7,7)
	_highrise(Vector3(-34,-10,2),.17,4.13,19.8,5)
	_overturned(Vector3(16.82,1.03,-10.13),2.86)


func _skyline() -> void:
	for belt in 2:
		var count := 98+45*belt
		for i in count:
			var angle := TAU*(i+_r(-.28,.28))/count
			var d := X.rotated(UP,angle)
			var at := d*(_r(42.,51.)+belt*18.)-UP*10.
			var axes := Basis(UP,_r(-.5,.5))
			var w := _r(1.52,3.18)
			var h := _r(6.14,10.38)+belt*1.07
			if i%4 == 0:
				h += _r(3.12,5.08)
			var tone := Color("303041").lerp(Color("595467"),_r(.0,.71))
			_beam(at+UP*h*.5,Vector3(w,h,w*.82),tone,axes)
			_beam(at+UP*(h+.29)+axes.x*.31,Vector3(w*.63,.68,w*.55),tone,axes)
			if i%5 == 0:
				_rod(at+UP*h,at+UP*(h+_r(.9,2.18))+axes.x*.37,.137,tone)
			if belt == 0:
				for j in 3:
					_beam(at+axes.z*w*.42+UP*(h-.44-1.25*j),Vector3(w*.87,.45,.1),tone.darkened(.3),axes)

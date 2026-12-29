extends "res://world/geometry.gd"
## The same inlaid stone, forged brass and feather profiles recur in the town and the observatory.

const IVORY := Color("dcc8a5")
const CREAM := Color("e8d8b9")
const BRASS := Color("c69755")
const GOLD := Color("f5d795")
const INK := Color("2c3d56")
const JADE := Color("27998b")
const FLOOR := Basis(Vector3.RIGHT, -PI*.5)

func pilaster(at: Vector3, h: float, r: float, color: Color, sides := 12) -> void:
	turning(at,PackedVector2Array([Vector2.ZERO,Vector2(r*1.56,0),Vector2(r*1.56,.08*h),
		Vector2(r*1.32,.108*h),Vector2(r*1.08,.14*h),Vector2(r,.20*h),
		Vector2(r*.82,.79*h),Vector2(r*1.06,.84*h),Vector2(r*.98,.88*h),
		Vector2(r*1.5,.925*h),Vector2(r*1.5,h),Vector2(0,h)]),color,sides)

func gem(p: Vector3, w: float, h: float, d: float, color: Color, axes := Basis.IDENTITY) -> void:
	var rim := PackedVector2Array([Vector2(0,h),Vector2(w,h*.14),Vector2(w*.68,-h*.53),
		Vector2(0,-h),Vector2(-w*.68,-h*.53),Vector2(-w,h*.14)])
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i+1)%rim.size()]
		for s: float in [-1.,1.]:
			var tint := color.lightened(.32) if i < 2 else color.darkened(.13 if i < 4 else .26)
			facet(p+axes*Vector3(a.x,a.y,0),p+axes*Vector3(b.x,b.y,0),
				p+axes*Vector3(0,h*.15,d*s),axes.z*s,tint)

func star(p: Vector3, size: float, color: Color, axes := Basis.IDENTITY) -> void:
	var points := PackedVector2Array()
	for i in 16:
		var a := TAU*i/16.0
		var r := size * ([1.0,.25,.55,.25][i%4] as float)
		points.append(Vector2(sin(a),cos(a))*r)
	relief(p,points,.018,color,axes)

func quill(a: Vector3, b: Vector3, w: float, curve: float, depth: float, color: Color, normal := Vector3.BACK,
		steps := 10) -> void:
	var along := a.direction_to(b)
	var cross := normal.cross(along).normalized()
	var previous := a
	var prev_r := a
	var prev_l := a
	var prev_ridge := a
	for i in range(1,steps+1):
		var t := float(i)/steps
		var q := a.lerp(b,t) + cross*sin(PI*t)*curve
		var width := w * pow(sin(PI*t),.75)*lerpf(1.25,.62,t)
		var l := q-cross*width*.49
		var r := q+cross*width*.70
		var ridge := q+normal*sin(PI*t)*depth
		if i != steps:
			r += along*(.025 if i%2 else -.018)*b.distance_to(a)
		panel(prev_l,l,ridge,prev_ridge,normal,color.lightened(.18))
		panel(prev_ridge,ridge,r,prev_r,normal,color.darkened(.09))
		panel(prev_r,r,q,previous,-normal,color.darkened(.23))
		panel(previous,q,l,prev_l,-normal,color.darkened(.14))
		previous = q
		prev_r = r
		prev_l = l
		prev_ridge = ridge

## Two-tone porcelain leaf ellipsoid, irregular enough to group into sculpted foliage without spheres.
func tuft(p: Vector3, size: Vector3, tone: Color, phase: float, basis := Basis.IDENTITY, sides := 9, rings := 6) -> void:
	for j in rings:
		for i in sides:
			var a := _tuft_pt(i,j,sides,rings,phase)*size
			var b := _tuft_pt(i+1,j,sides,rings,phase)*size
			var c := _tuft_pt(i+1,j+1,sides,rings,phase)*size
			var d := _tuft_pt(i,j+1,sides,rings,phase)*size
			var tint := color_wash(tone,((a+b+c+d)*.25)/size,phase)
			if j > 0:
				facet(p+basis*a,p+basis*b,p+basis*d,basis*(a+b+d),tint)
			if j < rings-1:
				facet(p+basis*b,p+basis*c,p+basis*d,basis*(b+c+d),tint)

func _tuft_pt(i: int, j: int, sides: int, rings: int, phase: float) -> Vector3:
	if j == 0:
		return Vector3.DOWN
	if j == rings:
		return Vector3.UP
	var a := TAU*(i%sides)/sides + .24*(j%2)
	var b := PI*j/rings-PI*.5
	var r := 1.+.13*sin(3.*a+phase+j*.84)+.067*cos(5.*a-phase*.53+j*.72)
	return Vector3(cos(a)*cos(b)*r,sin(b),sin(a)*cos(b)*r)

func color_wash(tone: Color, q: Vector3, phase: float) -> Color:
	var weight := clampf(.46+.36*q.y-.11*q.x+.07*sin(q.length()*17.+phase),0.,1.)
	return tone.darkened(.21).lerp(tone.lightened(.15),weight)

## Each spray has a darker heart and translucent-looking, light-catching tips.
func spray(at: Vector3, reach: float, tone: Color, phase: float, leaves: int, dip: float) -> void:
	for i in leaves:
		var a := phase+i*2.39996
		var length := reach*(.80+.21*cos(i*1.73+phase))
		var radial := Vector3(cos(a),0,sin(a))
		var wing := Vector3(-radial.z,.24*sin(a*3.),radial.x)*length*.285
		var edge := at+radial*length*.52+Vector3.UP*length*(.21+dip*.28)
		var tip := at+(radial+Vector3.UP*(dip+.54*sin(a*2.46)))*length
		var light := tone.lightened(.13+.11*sin(a*3.1))
		for side: float in [-1.,1.]:
			var mid := edge+wing*side
			var vein := edge+Vector3.UP*length*.17
			var col := tone if side > 0. else tone.darkened(.1)
			wash_triangle(at,mid,vein,Vector3.UP,tone.darkened(.29),col,light)
			wash_triangle(vein,mid,tip,Vector3.UP,light,col,light)
			wash_triangle(at,mid,tip,Vector3.DOWN,col.darkened(.25),col,light)

func ridge(at: Vector3, radii: Vector3, levels: int, tone: Color, phase: float, sides := 12, top_shade := .17) -> void:
	var rings: Array[PackedVector3Array] = []
	for j in levels:
		var ring := PackedVector3Array()
		var t := float(j)/(levels-1)
		var r := lerpf(.13,1.,pow(t,.68+.16*sin(phase)))
		for i in sides:
			var a := TAU*i/sides
			var w := r*(1.+.14*sin(4.*a+phase+j*1.82)+.09*cos(3.*a+j*.42))
			ring.append(at+Vector3((cos(a)*w-.30*cos(phase)*(1.-t))*radii.x,
				(t-1.+.063*sin(a*3.+j*4.+phase))*radii.y,sin(a)*w*radii.z))
		rings.append(ring)
	for j in levels-1:
		for i in sides:
			var k := (i+1)%sides
			var a := rings[j][i]
			var b := rings[j][k]
			var c := rings[j+1][k]
			var d := rings[j+1][i]
			var n := Vector3(a.x+b.x-2.*at.x,0,a.z+b.z-2.*at.z)
			var wash := tone.lerp(Color("424467"),.31*(1.-float(j)/(levels-1)))
			wash = wash.darkened(.09+.10*sin(i*2.12+phase+j*.91))
			facet(a,b,c,n,wash)
			facet(a,c,d,n,wash.lightened(.065))
	for i in sides:
		var k := (i+1)%sides
		facet(rings[0][i],rings[0][k],at-Vector3.UP*radii.y*1.06,Vector3.DOWN,tone.darkened(.26))
		var top := tone.darkened(top_shade+.085*sin(i*.91+phase))
		facet(rings[-1][i],rings[-1][k],at-Vector3.UP*radii.y*.055,Vector3.UP,top)

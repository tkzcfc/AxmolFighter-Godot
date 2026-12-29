extends RefCounted
## Batch the painted facets of a static layer (or one moving part) into one mesh.

var _surface := SurfaceTool.new()
var _count := 0
var _glow: Texture2D

func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)

func _vertex(p: Vector3, color: Color) -> void:
	_surface.set_color(color)
	_surface.add_vertex(p)
	_count += 1

func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_vertex(a,color)
	_vertex(b,color)
	_vertex(c,color)

func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	tri(a,b,c,color)
	tri(a,c,d,color)

func box(p: Vector3, size: Vector3, color: Color, angle := 0.0, tilt := 0.0) -> void:
	_block(p,size,color,Basis(Vector3.BACK,angle) * Basis(Vector3.RIGHT,tilt))

func strip(a: Vector3, b: Vector3, height: float, color: Color, width: float) -> void:
	# Horizontal markings keep their thickness when the road turns along Z.
	var axis := a.direction_to(b)
	_block((a+b)*.5,Vector3(a.distance_to(b),height,width),color,Basis(axis,Vector3.UP,axis.cross(Vector3.UP)))

func _block(p: Vector3, size: Vector3, color: Color, basis: Basis) -> void:
	var x := basis.x * size.x * 0.5
	var y := basis.y * size.y * 0.5
	var z := basis.z * size.z * 0.5
	face(p-x-y+z,p+x-y+z,p+x+y+z,p-x+y+z,color)
	face(p-x-y-z,p+x-y-z,p+x+y-z,p-x+y-z,color.darkened(0.18))
	face(p+x+y-z,p-x+y-z,p-x+y+z,p+x+y+z,color.lightened(0.24))
	face(p+x-y-z,p-x-y-z,p-x-y+z,p+x-y+z,color.darkened(0.43))
	for s in [-1,1]:
		var q: Vector3 = p+x*s
		face(q-y-z,q+y-z,q+y+z,q-y+z,color.darkened(0.24) if s>0 else color.lightened(0.12))

func line(a: Vector3, b: Vector3, width: float, color: Color, depth := 0.0) -> void:
	var axis := a.direction_to(b)
	var cross := Vector3.BACK if absf(axis.z) < .99 else Vector3.UP
	var y := cross.cross(axis).normalized()
	_block((a+b)*.5,Vector3(a.distance_to(b),width,depth if depth else width),color,Basis(axis,y,axis.cross(y)))

func leaf(p: Vector3, u: Vector3, v: Vector3, depth: Vector3, color: Color) -> void:
	for sign_z in [-1,1]:
		var tip: Vector3 = p+depth*sign_z
		tri(p-u,p+v,tip,color)
		tri(p+v,p+u,tip,color.lightened(.06))
		tri(p+u,p-v,tip,color.darkened(.14))
		tri(p-v,p-u,tip,color.darkened(.22))

func arc(p: Vector3, radius: float, width: float, depth: float, start: float, span: float, color: Color) -> void:
	# 大半径远景不需要按近景门框的弧长密度细分。
	var steps := mini(96,ceili(absf(span)*radius*12.0)+1)
	var z := Vector3.BACK*depth*0.5
	var a := Vector3.RIGHT.rotated(Vector3.BACK,start)
	for i in steps:
		var b := Vector3.RIGHT.rotated(Vector3.BACK,start+span*(i+1)/steps)
		var outer := radius+width*0.5
		var inner := radius-width*0.5
		face(p+a*outer+z,p+b*outer+z,p+b*inner+z,p+a*inner+z,color)
		face(p+a*outer-z,p+b*outer-z,p+b*inner-z,p+a*inner-z,color.darkened(.13))
		if absf(span) < TAU:
			if i == 0:
				face(p+a*outer+z,p+a*inner+z,p+a*inner-z,p+a*outer-z,color.darkened(.27))
			if i == steps-1:
				face(p+b*outer+z,p+b*inner+z,p+b*inner-z,p+b*outer-z,color.darkened(.27))
		for r in [outer,inner]:
			face(p+a*r+z,p+b*r+z,p+b*r-z,p+a*r-z,color.darkened(0.38))
		a = b

## Explicit outward directions let new lit surfaces coexist with the older painted, two-sided batches.
func facet(a: Vector3, b: Vector3, c: Vector3, outward: Vector3, color: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	if n.dot(outward) < 0.0:
		_surface.set_normal(-n)
		tri(a,c,b,color)
	else:
		_surface.set_normal(n)
		tri(a,b,c,color)

func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, color: Color) -> void:
	facet(a,b,c,outward,color)
	facet(a,c,d,outward,color)

## The two halves of a folded leaf share their vein, not the direction of the light.
func wash_triangle(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	var flip := n.dot(normal) < 0.
	_surface.set_normal(-n if flip else n)
	_vertex(a,ca)
	_vertex(c if flip else b,cc if flip else cb)
	_vertex(b if flip else c,cb if flip else cc)

## Closed polygon in local XY; basis.z is its front. The contour must be simple, but need not be convex.
func relief(p: Vector3, points: PackedVector2Array, depth: float, color: Color, axes := Basis.IDENTITY) -> void:
	var area := 0.0
	for i in points.size():
		area += points[i].cross(points[(i+1)%points.size()])
	for i in points.size():
		var a := points[i]
		var b := points[(i+1)%points.size()]
		var side := (b-a).orthogonal().normalized() * signf(area)
		panel(p+axes*Vector3(a.x,a.y,depth*.5),p+axes*Vector3(b.x,b.y,depth*.5),
			p+axes*Vector3(b.x,b.y,-depth*.5),p+axes*Vector3(a.x,a.y,-depth*.5),
			axes*Vector3(side.x,side.y,0),color.darkened(.18))
	var indices := Geometry2D.triangulate_polygon(points)
	for i in range(0,indices.size(),3):
		for s: float in [-1.0,1.0]:
			var a := points[indices[i]]
			var b := points[indices[i+1]]
			var c := points[indices[i+2]]
			var center := p+axes.z*depth*.5*s
			facet(center+axes*Vector3(a.x,a.y,0),center+axes*Vector3(b.x,b.y,0),
				center+axes*Vector3(c.x,c.y,0),axes.z*s,color if s > 0.0 else color.darkened(.11))

## Mouldings use a softened octagonal section rather than a raw box edge.
func stone(p: Vector3, size: Vector3, radius: float, color: Color, axes := Basis.IDENTITY) -> void:
	var x := size.x*.5
	var y := size.y*.5
	var r := minf(radius,minf(x,y)*.76)
	relief(p,PackedVector2Array([Vector2(-x+r,-y),Vector2(x-r,-y),Vector2(x,-y+r),Vector2(x,y-r),
		Vector2(x-r,y),Vector2(-x+r,y),Vector2(-x,y-r),Vector2(-x,-y+r)]), size.z,color,axes)

## Profile pairs are radius and height; the first and last rings can close at radius zero.
func turning(p: Vector3, profile: PackedVector2Array, color: Color, sides := 24, axes := Basis.IDENTITY) -> void:
	for j in profile.size()-1:
		var a := profile[j]
		var b := profile[j+1]
		var pigment := color.lightened(.09) if b.x < a.x else color.darkened(.07 if b.x > a.x else 0.0)
		for i in sides:
			var u := Vector3(cos(TAU*i/sides),0,sin(TAU*i/sides))
			var v := Vector3(cos(TAU*(i+1)/sides),0,sin(TAU*(i+1)/sides))
			var n := (u+v)*(b.y-a.y) + Vector3.UP*(a.x-b.x)*2.0
			var q := p+axes*(Vector3.UP*a.y+u*a.x)
			var r := p+axes*(Vector3.UP*a.y+v*a.x)
			var s := p+axes*(Vector3.UP*b.y+v*b.x)
			var t := p+axes*(Vector3.UP*b.y+u*b.x)
			if a.x > 0.0:
				facet(q,r,s,axes*n,pigment)
			if b.x > 0.0:
				facet(q,s,t,axes*n,pigment)

func branch(a: Vector3, b: Vector3, start: float, end: float, color: Color, sides := 9) -> void:
	var u := a.direction_to(b)
	var ref := Vector3.RIGHT if absf(u.dot(Vector3.UP)) > .95 else Vector3.UP
	var x := ref.cross(u).normalized()
	turning(a,PackedVector2Array([Vector2.ZERO,Vector2(start,0),Vector2(end,a.distance_to(b)),
		Vector2(0,a.distance_to(b))]),color,sides,Basis(x,u,x.cross(u)))

## A closed band, with a metal or stone arris on each edge. Works in tilted orbits and floor inlays.
func band(p: Vector3, radius: float, width: float, depth: float, start: float, span: float,
		color: Color, axes := Basis.IDENTITY) -> void:
	var steps := clampi(ceili(absf(span)*radius*16.),8,190)
	var section := [Vector2(-.50,-.23),Vector2(-.33,-.50),Vector2(.33,-.50),Vector2(.50,-.23),
		Vector2(.50,.23),Vector2(.33,.50),Vector2(-.33,.50),Vector2(-.50,.23)]
	for i in steps:
		var a := axes * Vector3(cos(start+span*i/steps),sin(start+span*i/steps),0)
		var b := axes * Vector3(cos(start+span*(i+1)/steps),sin(start+span*(i+1)/steps),0)
		for j in section.size():
			var q: Vector2 = section[j]
			var r: Vector2 = section[(j+1)%section.size()]
			var n := (q+r).normalized()
			panel(p+a*(radius+q.x*width)+axes.z*q.y*depth,p+b*(radius+q.x*width)+axes.z*q.y*depth,
				p+b*(radius+r.x*width)+axes.z*r.y*depth,p+a*(radius+r.x*width)+axes.z*r.y*depth,
				(a+b)*.5*n.x+axes.z*n.y,color.lightened(.17) if j%2 == 0 else color)
			if absf(span) < TAU-.001:
				if i == 0:
					facet(p+a*radius,p+a*(radius+q.x*width)+axes.z*q.y*depth,
						p+a*(radius+r.x*width)+axes.z*r.y*depth,-axes.z.cross(a)*signf(span),color.darkened(.15))
				if i == steps-1:
					facet(p+b*radius,p+b*(radius+q.x*width)+axes.z*q.y*depth,
						p+b*(radius+r.x*width)+axes.z*r.y*depth,axes.z.cross(b)*signf(span),color.darkened(.15))

func flush(parent: Node3D, label: String, transparent := false, lit := false, shadows := false) -> void:
	if not _count:
		return
	var node := MeshInstance3D.new()
	node.name = label
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_BACK if lit else BaseMaterial3D.CULL_DISABLED
	mat.roughness = .82
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_surface.set_material(mat)
	node.mesh = _surface.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	_surface.clear()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_count = 0

## Contact wash on the painted, unlit road shader. No depth writes or camera obstruction.
func shadow(parent: Node3D, p: Vector3, size: Vector2, color: Color, angle := 0.0) -> void:
	var node := glow(parent,p,size,color,true)
	node.rotation.y = angle

func quad(parent: Node3D, p: Vector3, size: Vector2, mat: Material, floor_plane := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = size
	plane.material = mat
	node.mesh = plane
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	node.position = p
	if floor_plane:
		node.rotation.x = -PI/2
	return node

func glow(parent: Node3D, p: Vector3, size: Vector2, color: Color, floor_plane := false) -> MeshInstance3D:
	if not _glow:
		var tex := GradientTexture2D.new()
		tex.width = 128
		tex.height = 128
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5,0.5)
		tex.fill_to = Vector2(1,0.5)
		tex.gradient = Gradient.new()
		tex.gradient.offsets = PackedFloat32Array([0,0.24,0.55,1])
		tex.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.57),Color(1,1,1,0.15),Color.TRANSPARENT])
		_glow = tex
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _glow
	mat.albedo_color = color
	if color.v > 0.4:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return quad(parent,p,size,mat,floor_plane)

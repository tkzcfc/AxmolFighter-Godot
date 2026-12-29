extends RefCounted
## Shared lofts for ceramic shells, tapered vanes and the metal trim that follows them.

const INK = preload("res://world/guardian_ink.gdshader")

var _surface := SurfaceTool.new()
var _has_faces := false


func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


static func material(circuit := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = INK
	mat.set_shader_parameter("circuit", circuit)
	return mat


func _triangle(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	# Godot uses clockwise faces. Orient each patch against its outward normal.
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		_triangle(a, c, b, na, nc, nb, ca, cc, cb)
		return
	for v in [[a, na, ca], [b, nb, cb], [c, nc, cc]]:
		_surface.set_color(v[2])
		_surface.set_normal(v[1])
		_surface.add_vertex(v[0])
	_has_faces = true


static func metal(color: Color, specular: float) -> Color:
	var pigment := color.srgb_to_linear()
	pigment.a = specular
	return pigment


## Stations are [center, half width, half depth, pigment]. The reference axis follows the width.
func loft(rows: Array, across: Vector3, sides := 16, squareness := 1.0) -> void:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	for j in rows.size():
		var center: Vector3 = rows[j][0]
		var tangent := (Vector3(rows[mini(j + 1, rows.size() - 1)][0]) - Vector3(rows[maxi(j - 1, 0)][0])).normalized()
		var u := (across - tangent * across.dot(tangent)).normalized()
		var v := tangent.cross(u)
		for i in sides:
			var angle := TAU * float(i) / sides
			var a := cos(angle)
			var b := sin(angle)
			positions.append(center + u * signf(a) * pow(absf(a), squareness) * float(rows[j][1])
				+ v * signf(b) * pow(absf(b), squareness) * float(rows[j][2]))
			normals.append(u * a + v * b)
	for j in rows.size():
		for i in sides:
			var k := j * sides + i
			var around := positions[j * sides + (i + 1) % sides] - positions[j * sides + (i + sides - 1) % sides]
			var along := positions[mini(j + 1, rows.size() - 1) * sides + i] - positions[maxi(j - 1, 0) * sides + i]
			var normal := around.cross(along).normalized()
			if normal.dot(normals[k]) < 0.0:
				normal = -normal
			normals[k] = normal
	for j in rows.size() - 1:
		var a: Color = rows[j][3]
		var b: Color = rows[j + 1][3]
		for i in sides:
			var k := j * sides + i
			var l := j * sides + (i + 1) % sides
			_triangle(positions[k], positions[l], positions[l+sides], normals[k], normals[l], normals[l+sides], a, a, b)
			_triangle(positions[k], positions[l+sides], positions[k+sides], normals[k], normals[l+sides], normals[k+sides], a, b, b)
	for j in [0, rows.size() - 1]:
		var start: Vector3 = rows[j][0]
		var normal := (start - Vector3(rows[1 if j == 0 else j - 1][0])).normalized()
		var color: Color = rows[j][3]
		for i in sides:
			_triangle(start, positions[j*sides+i], positions[j*sides+(i+1)%sides], normal, normal, normal, color, color, color)


func oval(center: Vector3, size: Vector3, color: Color, axes := Basis.IDENTITY) -> void:
	var rows := []
	for i in 11:
		var a := lerpf(-PI/2.0 + .012, PI/2.0 - .012, i / 10.0)
		rows.append([center + axes.y * size.y * sin(a), cos(a) * size.z, cos(a) * size.x, color])
	loft(rows, axes.z)


func trace(points: Array[Vector3], radius: float, color: Color, across: Vector3, sides := 7) -> void:
	var rows := []
	for p in points:
		rows.append([p, radius, radius, color])
	loft(rows, across, sides)


func arc(center: Vector3, u: Vector3, v: Vector3, first: float, last: float, radius: float, color: Color) -> void:
	var points: Array[Vector3] = []
	var steps := maxi(3, ceili(absf(last-first) * 7.0))
	for i in steps + 1:
		var a := lerpf(first, last, float(i) / steps)
		points.append(center + u * cos(a) + v * sin(a))
	trace(points, radius, color, u.cross(v).normalized())


func mount(parent: Node3D, label: String, mat: ShaderMaterial) -> MeshInstance3D:
	assert(_has_faces, "Cannot mount an empty guardian mesh")
	_surface.index()
	var mesh := MeshInstance3D.new()
	mesh.name = label
	mesh.mesh = _surface.commit()
	mesh.material_override = mat
	parent.add_child(mesh)
	return mesh

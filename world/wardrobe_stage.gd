extends Node3D
## The real actor stays at the session position. Swap the scenery, not the world,
## so the same key, fill and skinned model work from every inspection camera.

const SKY := preload("res://world/wardrobe_sky.gdshader")
const DAIS := preload("res://world/wardrobe_dais.gdshader")
var _parked: Array[Node3D] = []


func _init() -> void:
	name = "WardrobeStage"
	hide()
	var shell := SphereMesh.new()
	shell.radius = 12.0
	shell.height = 24.0
	_add_mesh("CelestialAtlas", shell, SKY)
	var disk := CylinderMesh.new()
	disk.radial_segments = 192
	# Unit radius and height give the enamel shader normalized coordinates.
	disk.top_radius = 1.0
	disk.bottom_radius = disk.top_radius
	disk.height = 1.0
	var dais := _add_mesh("Astrolabe", disk, DAIS)
	dais.scale = Vector3(2.1, 0.15, 2.1)
	dais.position.y = -dais.scale.y * 0.5


func _add_mesh(label: String, mesh: PrimitiveMesh, shader: Shader) -> MeshInstance3D:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	mesh.material = paint
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func present(active: bool, feet: Vector3) -> void:
	if active == visible:
		return
	if active:
		position = feet
		# Remember only visible scenery roots. Never unhide a disabled prop on exit.
		for node in get_parent().get_children():
			if node is Node3D and not node is Light3D and node.visible:
				_parked.append(node)
				node.hide()
		show()
	else:
		hide()
		for node in _parked:
			node.show()
		_parked.clear()

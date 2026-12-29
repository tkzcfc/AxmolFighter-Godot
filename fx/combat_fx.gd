extends Node3D
## World-space presentation only. Feed the same drained event batch to every consumer.
## One transparent surface, no lights, timers, particles or per-strike scene nodes.

const U := Vector3.UP
const STARINK := preload("res://fx/starink.gdshader")
enum InkShape { FLAT, RIBBON, FIELD, FEATHER, STAR, VAPOR }

const ICE := Color("70d8ff")
const MINT := Color("63e5bb")
const SUN := Color("ffd38b")
const EMBER := Color("ff752f")
const VIOLET := Color("a4a0ff")
const RED := Color("ff3428")
const WHITE := Color("f6ffff")
const FLOOR := 0.043

var _mesh := ImmediateMesh.new()
var _material := ShaderMaterial.new()
var _painting := false
var _tails: Array[Dictionary] = []
var _last_tick := -1
var _outro := 0.0
var _previous := Vector3.ZERO
var _view := Basis.IDENTITY


func _init() -> void:
	var layer := MeshInstance3D.new()
	layer.name = "CombatInk"
	layer.top_level = true
	layer.mesh = _mesh
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = STARINK
	_material.render_priority = 2
	layer.material_override = _material
	add_child(layer)


func clear() -> void:
	_mesh.clear_surfaces()
	_tails.clear()
	_last_tick = -1
	_outro = 0.0
	_previous = Vector3.ZERO


func _world(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


func sync(game, events: Array, delta: float) -> void:
	if game.place != "dungeon" or game.clock < _last_tick:
		if _last_tick >= 0:
			clear()
		if game.place != "dungeon":
			return
	if _last_tick < 0:
		_material.set_shader_parameter("extent", game.DUNGEON_LIMIT)
	var ended: bool = not game.result.is_empty()
	if _last_tick == game.clock and events.is_empty():
		# The rule clock holds the contact pose during hitstop and camera inspection.
		if not ended or _tails.is_empty() or delta <= 0:
			return
		_outro += delta * game.HZ
	_mesh.clear_surfaces()
	_painting = false
	var camera := get_viewport().get_camera_3d()
	_view = Basis.IDENTITY if camera == null else camera.global_basis
	for e: Dictionary in events:
		_event(game, e)
	var now: int = game.clock
	_actor(game.hero, now, false, ended)
	_actor(game.enemy, now, true, ended)
	if not ended:
		_status(game.hero, now)
		_status(game.enemy, now)
	# Paint contact highlights last, even when a hit was queued before its stroke.
	var kept := 0
	for v in _tails:
		var age: float = now - v.tick + _outro
		if age >= v.life or (ended and v.kind == "field"):
			continue
		_tails[kept] = v
		kept += 1
		if v.kind != "hit":
			_draw_tail(v, age)
	_tails.resize(kept)
	for v in _tails:
		if v.kind == "hit":
			_impact(v, (now - v.tick + _outro) / v.life)
	if _painting:
		_mesh.surface_end()
	_last_tick = now
	_previous = _world(game.hero.pos, game.hero.height)


func _event(game, e: Dictionary) -> void:
	var p := _world(e.pos, e.height)
	var d := _world(e.direction)
	match e.kind:
		"cast":
			if e.source == "hero":
				_previous = p
		"field":
			# Retain the planted centre and beat even after recovery or a new cast.
			for spec: Dictionary in game.moves.skills:
				if spec.id == e.id:
					_tails.append({"kind":"field", "tick":e.tick, "life":e.duration,
						"p":p + U * FLOOR, "radius":e.radius, "period":spec.field.period,
						"delay":spec.field.delay})
					break
		"hit":
			_tails.append({"kind":"hit", "tick":e.tick, "life":12 if e.effect == "direct" else 8,
				"p":p + U * 1.03, "d":d, "event":e})
		"evade", "land", "buff":
			var color := MINT if e.kind == "evade" else ICE
			if e.kind == "buff":
				color = SUN if e.id == "burst" else MINT
			_tails.append({"kind":e.kind, "tick":e.tick, "life":14, "p":p + U * FLOOR,
				"d":d, "color":color})


func _actor(f, now: int, enemy: bool, ended: bool) -> void:
	if f.move.is_empty() or _outro > 0:
		return
	var p := _world(f.pos, f.height)
	var d := _world(f.facing)
	var id: String = f.move_id
	if not enemy and not f.move.travel.is_empty() and now != _last_tick:
		var drift := p - _previous
		if drift.length_squared() > 0.0005 and (_last_tick >= 0 or f.frame <= 1):
			var tint := MINT if id == "dodge" else ICE
			_tails.append({"kind":"slip", "tick":now, "life":8,
				"p":p, "delta":drift, "color":tint, "d":_world(f.travel_dir)})
	for i in f.move.hits.size():
		var h: Dictionary = f.move.hits[i]
		var age: int = f.frame - h.at
		if age < 0:
			if ended:
				break
			if enemy:
				_warning(p, d, h, float(f.frame) / h.at, id == "retort")
			elif age >= -4 and not h.has("requires"):
				_charge(p, d, h, (age + 5) / 5.0, id)
			break
		# A missed swing has no hit event. Cross the authored frame once, even at 30 Hz.
		var tick := now - age
		if tick <= _last_tick or f.hits < h.get("requires", 0):
			continue
		var ink := _ink(id, f.power > 0)
		_tails.append({"kind":"strike", "id":id, "i":i, "tick":tick, "life":15 if h.get("radial", false) else 10,
			"p":p, "d":d, "color":ink, "hit":h, "last":i == f.move.hits.size() - 1})


func _ink(id: String, powered: bool) -> Color:
	match id:
		"claw": return RED
		"retort": return EMBER
		"scar": return Color("86a7ff")
		"relay", "halo", "ricochet": return VIOLET
		"anchor", "aegis", "gale": return MINT
		"crater", "fall": return SUN
	return SUN if powered else ICE


func _draw_tail(v: Dictionary, age: float) -> void:
	var t: float = age / v.life
	var p: Vector3 = v.p
	match v.kind:
		"strike": _strike(v, t)
		"field": _field(v, age)
		"slip":
			var side: Vector3 = v.d.cross(U)
			for j in 2:
				var tip := p + U * (0.18 + 0.29 * j) + side * (0.34 if j % 2 else -0.38)
				_feather(tip - v.delta * 0.96, v.delta, 0.12 + v.delta.length() * 1.8,
					0.042, v.color, 0.64 * (1.0-t))
		"land":
			_ring(p, 0.26 + t * 0.68, 0.09 * (1.0-t), Color(ICE, 0.44 * (1.0-t)))
		"buff", "evade":
			for i in 6:
				var point := p + Vector3.RIGHT.rotated(U, i * TAU / 6 + t) * (0.65 + t * 0.24)
				point.y += t * (0.62 + (i % 3) * 0.31)
				_feather(point, U + (point - p) * 0.42, 0.25, 0.057, v.color, 0.84 * (1.0-t))


func _status(f, now: int) -> void:
	var p := _world(f.pos, f.height + FLOOR)
	if f.power > 0:
		for i in 6:
			var t := fmod(now / 39.0 + i * 0.43, 1.0)
			var ray := Vector3.RIGHT.rotated(U, now * 0.045 + i * TAU / 6)
			_feather(p + ray * 0.55 + U * (0.17 + t * 1.19), U + ray * 0.35,
				0.20, 0.046, SUN, sin(t * PI) * 0.65)
		_ring(p, 0.52, 0.037, Color(SUN, 0.63))
	if f.protected_now():
		var c := EMBER if f.move_id == "retort" else MINT
		for i in 4:
			var ray := Vector3.RIGHT.rotated(U, now * 0.032 + i * PI * 0.5)
			var base := p + ray * 0.66 + U * 0.50
			var half := ray.cross(U) * 0.21
			var crest := base + U * 0.51
			_quad(base-half, base+half, crest+half, crest-half,
				Color(c, 0.0), Color(c, 0.16))
			_bolt(crest-half, crest+half, U * 0.028, Color(c, 0.75))
			_star(crest, half + U * 0.38, Vector2(0.15, 0.12), c, 0.67)
	if f.in_window("invulnerable"):
		_ring(p, 0.44, 0.048, MINT)


func _warning(p: Vector3, d: Vector3, h: Dictionary, progress: float, counter: bool) -> void:
	var side := d.cross(U)
	var w: Vector3 = side * h.width
	var a := p + U * FLOOR
	var b: Vector3 = a + d * h.reach
	var c := EMBER if counter else RED
	var tip := c.lerp(Color("fff2ae"), smoothstep(0.73, 1.0, progress))
	_quad(a-w, a+w, b+w, b-w, Color(c, 0.05), Color(c, 0.26 + 0.17 * progress))
	_quad(a-w, a+w, a.lerp(b, progress)+w, a.lerp(b, progress)-w, Color(c, 0.08), Color(c, 0.41))
	for sign_x in [-1.0, 1.0]:
		var offset: Vector3 = w * sign_x
		_bar(a+offset, b+offset, side * 0.021, c)
		_bar(b+offset, b+offset * 0.52, d * 0.036, tip)
		for j in (3 if counter else 1):
			var center := b - d * (0.12 + j * 0.33)
			_bar(center, center - d * 0.22 + offset * 0.51, d * 0.046, tip)
	# A raised tell is still visible when a shoulder camera hides the floor.
	var eye := p + U * 1.29 + d * 0.56
	_shard(eye, side * (0.23 + progress * 0.63), 0.037 + progress * 0.052, tip)
	if counter:
		_shard(eye, U * 0.75, 0.055, SUN)


func _charge(p: Vector3, d: Vector3, h: Dictionary, q: float, id: String) -> void:
	var c := _ink(id, false)
	if h.get("radial", false):
		_ring(p + U * FLOOR, 0.91 - q * 0.54, 0.036, Color(c, q * 0.75))
	else:
		var side := d.cross(U)
		var a := p + U * 0.94 + d * 0.71
		for k in 2:
			var off := side.rotated(d, k * PI + 0.42) * (0.63 - q * 0.39)
			_feather(a + off, d - off, 0.18 + 0.10 * q, 0.035, c, q)
		_star(a + d * 0.20, d + U * 0.25, Vector2(0.19, 0.095), c, q * 0.85)


func _strike(v: Dictionary, t: float) -> void:
	var h: Dictionary = v.hit
	var p: Vector3 = v.p
	var d: Vector3 = v.d
	var side := d.cross(U)
	var i: int = v.i
	var flip := 1.0 if i % 2 == 0 else -1.0
	var c := Color(v.color, 1.0 - smoothstep(0.1, 1.0, t))
	var base := p + U * 1.04
	var reach: float = h.reach
	if h.get("radial", false):
		_shock(p + U * FLOOR, reach, c, t, v.id)
	elif h.get("ranged", false):
		# Instantaneous cut across the entire lane, not a travelling projectile.
		var slope := (U + side * 0.59 * flip).normalized()
		var end := base + d * reach
		_lance(base, end, slope, c, 0.17 if v.last else 0.12)
		_arc(base.lerp(end, 0.51), d * reach * 0.44, slope * 0.78, 1.32, 0.25, c, t)
		_wake_feathers(base.lerp(end, 0.72), d, slope, c, t, 4)
	elif v.id == "relay":
		_lightning(base, d, reach, c, i, v.last, t)
	elif v.id == "aegis" or (v.id == "needle" and v.last) or v.id == "rain":
		var slope := (U * flip + side * (0.4 + i * 0.3)).normalized()
		var spread := slope * (0.41 if v.id == "rain" else 0.12)
		_lance(base + spread, base + d * reach - spread, slope, c, 0.16 if v.last else 0.084)
	elif v.id in ["claw", "retort"]:
		for j in 3:
			var axis := (side - U * (0.9 if v.id == "claw" else 1.6)).normalized()
			_arc(base + axis.cross(d) * ((j - 1) * 0.22), d * reach * 0.9, axis * 1.32, 1.32, 0.13, c, t)
	else:
		var axis := side - U * 0.55
		var size := 1.4
		var width := 0.24
		match v.id:
			"draw": axis = -side + U * 0.18
			"rise", "crescent", "pile", "fall":
				axis = U * (-1.0 if h.get("slam", false) else 1.0) + side * 0.42 * flip
				size = 1.78
				width = 0.44 if v.id != "rise" else 0.38
				base += U * (0.38 if i > 0 or v.id == "fall" else 0.17)
			"scar":
				axis = -U + side * 0.65
				width = 0.44
			"rush", "wake", "gale":
				axis = side * flip + U * (0.81 if h.lift > 0 else 0.22)
				size = maxf(1.45, h.width * 1.21)
				width = 0.37
			"ricochet", "needle", "tempest":
				axis = side + U * flip * (1.1 if i < 2 else 0.42)
				width = 0.20 if v.id == "tempest" else 0.29
		var bow := d * reach * 0.91
		var trail := axis.normalized()
		_arc(base, bow, trail * size, 1.38, width, c, t)
		_wake_feathers(base + bow * 0.73 + trail * (0.53 + t * 0.20), d, trail, c, t, 4)
		if h.lift > 0.0 or h.get("slam", false):
			# At the long tip, a pair of small highlights carries the movement out of the cut.
			var tip := base + bow * (0.56 - t * 0.14) + trail * size * (0.70 + t * 0.24)
			_star(tip, trail - d * 0.65, Vector2(0.26, 0.14), c, c.a * 0.86)
			_feather(tip - d * 0.25 + trail * 0.21, trail - d * 0.36, 0.20, 0.049, SUN, c.a * 0.78)
		if v.id in ["rush", "ricochet", "scar"]:
			_lance(base - d * 0.28, base + bow, axis.normalized(), c, 0.07)


func _shock(p: Vector3, r: float, c: Color, t: float, id: String) -> void:
	var radius := r * (1.0 - 0.53 * pow(1.0-t, 4))
	_ring(p, radius, 0.16 * (1.0-t), Color(c, c.a * 0.83))
	_ring(p + U * (0.08 + t * 0.13), radius * 0.92, 0.033, Color(WHITE, c.a * 0.68))
	if id == "halo":
		_ring(p + U * (0.45 + t * 0.13), radius, 0.047, Color(c, c.a * 0.82))
	for i in 10:
		var ray := Vector3.RIGHT.rotated(U, i * TAU / 10 + t * 0.23)
		var a := p + ray * radius
		a += U * t * (0.14 + (i % 3) * 0.09)
		var height := 0.86 if id == "crater" else 0.29
		if id == "anchor":
			ray = -ray
		_feather(a, ray * 0.59 + U * height, (0.29 + (i % 3) * 0.08) * (1.0-t),
			0.063, c, c.a)


func _field(v: Dictionary, age: float) -> void:
	var p: Vector3 = v.p
	var r: float = v.radius
	var beat: float = fposmod(age - v.delay, v.period) / v.period
	_stamp(p, Vector3.RIGHT, Vector3.FORWARD, Vector2.ONE * r,
		InkShape.FIELD, beat, SUN, 1.0)
	# Roots stay planted. Only the embers and heat above them drift between beats.
	for i in 11:
		var ray := Vector3.RIGHT.rotated(U, i * TAU / 11 + sin(i * 8.1) * 0.16)
		var a := p + ray * r * (0.84 + 0.047 * cos(i * 6.4))
		var s := fposmod(age / (19.0 + i % 3 * 7.0) + i * 0.37, 1.0)
		var turn := ray.cross(U)
		if i % 3 != 1:
			var h := 0.25 + (1.0-s) * 0.12 + 0.04 * (i % 3)
			_stamp(a + U * h, _view.x, U, Vector2(0.14 + s * 0.12, h),
				InkShape.VAPOR, s, SUN, 0.35 + 0.21 * (1.0-beat))
		var ember := a + U * (0.08 + s * 0.64) + turn * s * 0.30 - ray * s * 0.14
		_feather(ember, U * 0.9 + turn * 0.43, 0.10 + 0.10 * (1.0-s),
			0.037, SUN if i % 3 else EMBER, (1.0 - s) * 0.97)
		var mote := a + U * (0.16 + s * 0.51) - turn * s * 0.15
		_star(mote, U + turn, Vector2(0.050, 0.029), SUN, (1.0-s) * 0.96)
		if i % 3 == 0:
			_star(a + U * 0.068, turn + U * 0.30, Vector2(0.15, 0.11), SUN, 0.72 + 0.22 * (1.0-beat))


func _lightning(p: Vector3, d: Vector3, reach: float, c: Color, index: int, last: bool, t: float) -> void:
	var a := p + d * 0.38
	for j in range(1, 10):
		var axis := U.rotated(d, index * 1.17 + j * 2.65)
		var b := p + d * lerpf(0.38, reach, j / 9.0) + axis * (0.4 if last else 0.24)
		_lance(a, b, axis, c, 0.13 if last else 0.073)
		a = b
	if last:
		_arc(p + U * 0.3, d * reach * 0.85, U * 1.86, 1.35, 0.29, c, t)


func _impact(v: Dictionary, t: float) -> void:
	var e: Dictionary = v.event
	var d: Vector3 = v.d
	var side := d.cross(U)
	var p: Vector3 = v.p - d * 0.34
	var strength := 1.0 - t
	if e.guarded:
		var c := MINT if e.source == "enemy" else SUN
		# A bowed rim stays readable edge-on, outside the overlapping silhouettes.
		var r := 0.94 + 0.23 * t
		var rim := p + d * 0.23
		for i in 6:
			var a := U.rotated(d, i * TAU / 6)
			var b := U.rotated(d, (i+1) * TAU / 6)
			var inset := rim - d * 0.094
			_quad(rim+a*r, rim+b*r, inset+b*(r-0.072), inset+a*(r-0.072), Color(WHITE, strength), Color(c, strength))
			_quad(p-d*0.21, p-d*0.21, rim+a*r, rim+b*r, Color(c, 0.0), Color(c, strength * 0.36))
			_shard(rim + a * (r+0.09), a * 0.21, 0.044, Color(c, strength))
		return
	if e.effect == "wound":
		for i in 3:
			var a := p + side * ((i-1) * 0.21) + U * (0.16 + 0.22 * t)
			_feather(a, U + side * 0.58, 0.34 + 0.15 * t, 0.083, VIOLET, strength)
		return
	var accent := SUN if e.source == "hero" else RED
	var field: bool = e.effect == "field"
	var scale := 0.67 if field else (1.12 if e.slam or e.lift else 1.0)
	var bias := U * 1.03 if e.lift else (-U * 0.74 if e.slam else U * 0.13)
	var axis := d + bias
	if field:
		p -= U * 0.59
		axis = d + U * 0.72
	else:
		# Expose the immediate contact to the camera without drawing over opaque actors.
		p += _view.z * 0.29 + U * 0.16
	_star(p, axis + side * 0.16, Vector2(0.77, 0.39) * scale * (1.0 - 0.47 * t),
		accent, pow(strength, 2.9))
	_star(p + d * 0.04, axis - U * 0.30, Vector2(0.44, 0.21) * scale,
		ICE if e.source == "hero" and not field else accent, strength * strength * 0.70)
	for j in (5 if field else 7):
		var fan := U.rotated(d, j * 2.3999 + float(e.tick % 7) * 0.53)
		var ray := (axis * (0.44 + j % 3 * 0.15) + fan * 0.79).normalized()
		var a := p + ray * (0.28 + (0.46 + j % 3 * 0.17) * t) * scale
		_feather(a, ray, (0.26 + j % 3 * 0.125) * scale * (1.0 - t * 0.59),
			0.043 + 0.012 * (j % 3), accent if j % 3 else WHITE, strength)


# Tapered ribbon envelope. The shader paints the seam, wash and orbit filament.
func _arc(p: Vector3, bow: Vector3, axis: Vector3, sweep: float, width: float, c: Color, t: float) -> void:
	var last_outer: Vector3
	var last_inner: Vector3
	for i in 25:
		var u := i / 24.0
		var a := lerpf(-sweep + t * 1.64, sweep * (0.69 + t * 0.50), u)
		var ray := bow * cos(a) + axis * sin(a)
		var n := ray.normalized()
		var taper := pow(maxf(0.0, sin(PI * u)), 0.64) * (0.48 + 0.77 * u) * width * (1.0 - t * 0.48)
		var edge := p + ray * (0.94 + t * 0.10)
		var outer := edge + n * taper * 0.50
		var inner := edge - n * taper * 1.54
		if i > 0:
			_tex_quad(last_inner, inner, outer, last_outer,
				Rect2(u - 1.0 / 24.0, 0.0, 1.0 / 24.0, 1.0), InkShape.RIBBON, t, c)
		last_outer = outer
		last_inner = inner


func _wake_feathers(p: Vector3, d: Vector3, axis: Vector3, c: Color, t: float, count: int) -> void:
	for i in count:
		var ray := (axis + d * (0.73 - i * 0.41)).normalized()
		var a := p + ray * (0.16 + (0.20 + 0.14 * i) * t) - d * (0.24 * i)
		_feather(a, ray, (0.28 + i % 3 * 0.08) * (1.0 - t * 0.36),
			0.065, c if i % 2 == 0 else SUN, c.a * (0.83 - i * 0.12))


func _feather(p: Vector3, angle: Vector3, length: float, width: float, color: Color, alpha: float) -> void:
	var forward := _in_view(angle)
	_stamp(p, forward, _view.z.cross(forward), Vector2(length, width),
		InkShape.FEATHER, 0.0, color, alpha)


func _star(p: Vector3, angle: Vector3, size: Vector2, color: Color, alpha: float) -> void:
	var forward := _in_view(angle)
	_stamp(p, forward, _view.z.cross(forward), size, InkShape.STAR, 0.0, color, alpha)


func _in_view(axis: Vector3) -> Vector3:
	var flat := axis - _view.z * axis.dot(_view.z)
	return flat.normalized() if flat.length_squared() > 0.015 else _view.x


func _stamp(center: Vector3, forward: Vector3, up: Vector3, size: Vector2,
		shape: InkShape, age: float, color: Color, alpha: float) -> void:
	var x := forward.normalized() * size.x
	var y := up.normalized() * size.y
	_tex_quad(center - x - y, center + x - y, center + x + y, center - x + y,
		Rect2(0.0, 0.0, 1.0, 1.0), shape, age, Color(color, alpha))


func _begin() -> void:
	if not _painting:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_painting = true


func _tex_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uv: Rect2, shape: InkShape, age: float, tint: Color) -> void:
	_begin()
	_mesh.surface_set_color(tint)
	_mesh.surface_set_uv2(Vector2(shape, age))
	_mesh.surface_set_uv(uv.position)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_uv(Vector2(uv.end.x, uv.position.y))
	_mesh.surface_add_vertex(b)
	_mesh.surface_set_uv(uv.end)
	_mesh.surface_add_vertex(c)
	_mesh.surface_add_vertex(c)
	_mesh.surface_set_uv(Vector2(uv.position.x, uv.end.y))
	_mesh.surface_add_vertex(d)
	_mesh.surface_set_uv(uv.position)
	_mesh.surface_add_vertex(a)


func _lance(a: Vector3, b: Vector3, axis: Vector3, c: Color, width: float) -> void:
	for normal in [axis, (b-a).normalized().cross(axis)]:
		_bolt(a, b, normal * width * 1.8, Color(c, 0.23 * c.a))
		_bolt(a, b, normal * width, c)
		_bolt(a, b, normal * width * 0.31, Color(WHITE, c.a))


func _ring(p: Vector3, radius: float, width: float, c: Color) -> void:
	var a := Vector3.RIGHT
	for i in range(1, 41):
		var b := Vector3.RIGHT.rotated(U, i * TAU / 40.0)
		_quad(p+a*(radius-width), p+b*(radius-width), p+b*radius, p+a*radius, Color(c, 0.11 * c.a), c)
		a = b


func _shard(p: Vector3, span: Vector3, width: float, c: Color) -> void:
	var n := span.normalized()
	var axis := n.cross(Vector3.RIGHT if absf(n.x) < 0.8 else U).normalized()
	_bolt(p-span*0.5, p+span*0.5, axis * width, c)
	_bolt(p-span*0.5, p+span*0.5, n.cross(axis) * width, c)


func _bolt(a: Vector3, b: Vector3, w: Vector3, c: Color) -> void:
	var center := a.lerp(b, 0.42)
	_quad(a, center+w, b, center-w, c, c)


func _bar(a: Vector3, b: Vector3, w: Vector3, c: Color) -> void:
	_quad(a-w, b-w, b+w, a+w, c, c)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, near: Color, far: Color) -> void:
	_begin()
	_mesh.surface_set_uv2(Vector2.ZERO)
	_mesh.surface_set_color(near)
	_mesh.surface_add_vertex(a)
	_mesh.surface_add_vertex(b)
	_mesh.surface_set_color(far)
	_mesh.surface_add_vertex(c)
	_mesh.surface_add_vertex(c)
	_mesh.surface_add_vertex(d)
	_mesh.surface_set_color(near)
	_mesh.surface_add_vertex(a)

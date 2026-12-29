extends RefCounted

## All frame numbers are one-based. Authored data is read-only during a fight.
const SLOTS := ["skill", "slot1", "slot2", "slot3"]
const PAGE_SIZE := 4
const PAGE_COUNT := 4

var normals: Array[Dictionary] = []
var fixed: Dictionary = {}
var skills: Array[Dictionary] = []
var enemy_attack: Dictionary
var counter: Dictionary


func _hit(at: int, damage: int, reach: float, width: float, effects := {}) -> Dictionary:
	var hit := {"at": at, "damage": damage, "reach": reach, "width": width,
		"stun": 12, "stop": 3, "push": 0.0, "lift": 0.0, "ceiling": 2.0}
	hit.merge(effects, true)
	return hit


func _travel(first: int, last: int, meters: float) -> Dictionary:
	return {"first": first, "last": last, "step": meters / (last - first + 1)}


func _move(id: String, title: String, info: String, duration: int, cooldown: int,
		hits: Array, extra := {}) -> Dictionary:
	var data := {"id": id, "name": title, "description": info, "pose": "skill",
		"duration": duration, "cooldown": cooldown, "hits": hits, "travel": [],
		"cancel": Vector2i.ZERO, "protection": Vector2i.ZERO, "invulnerable": Vector2i.ZERO}
	data.merge(extra, true)
	return data


func _init() -> void:
	var wound := {"kind":"wound", "count":4, "period":24, "delay":24,
		"hit":_hit(0, 3, 0, 0, {"stun":0, "stop":0})}
	var field := {"kind":"field", "count":4, "period":20, "delay":0,
		"hit":_hit(0, 6, 2.0, 0, {"radial":true, "stun":4, "stop":1})}
	normals = [
		_move("cut", "探锋", "轻斩，命中后接第二段", 26, 0, [_hit(9, 12, 2.1, 0.68)],
			{"pose":"attack", "cancel":Vector2i(11, 21)}),
		_move("draw", "回刃", "踏步反斩", 24, 0, [_hit(7, 10, 2.2, 0.82)],
			{"pose":"attack", "travel":[_travel(2, 5, 0.32)], "cancel":Vector2i(10, 19)}),
		_move("rise", "翻星", "上撩浮空", 29, 0, [_hit(10, 11, 2.35, 0.85, {"lift":6.0})],
			{"pose":"attack", "cancel":Vector2i(13, 23)}),
		_move("fall", "坠星", "终结重斩，击落并推开", 38, 0,
			[_hit(13, 17, 2.65, 1.05, {"slam":true, "push":1.05, "stop":6})], {"pose":"attack"}),
	]
	fixed = {
		"rush": _move("rush", "切线", "向前冲斩，可接普攻", 31, 105,
			[_hit(12, 13, 1.95, 0.76, {"push":0.2})],
			{"pose":"attack", "travel":[_travel(3, 11, 2.5)], "cancel":Vector2i(15, 23)}),
		"dodge": _move("dodge", "折步", "按输入滑步，前16帧回避", 20, 72, [],
			{"pose":"dodge", "invulnerable":Vector2i(1, 16), "travel":[_travel(1, 20, 2.4)]}),
		"burst": _move("burst", "极昼", "近身震开，5秒内直接伤害提升35%", 32, 840,
			[_hit(10, 6, 1.9, 0, {"radial":true, "push":0.48})],
			{"buff_at":10, "power":300, "cancel":Vector2i(13, 22)}),
	}
	skills = [
		_move("crescent", "弦月双升", "挑空后追斩，可接空中追击", 39, 180, [
			_hit(15, 12, 3.2, 1.0, {"lift":6.8}), _hit(24, 14, 3.2, 1.0, {"lift":5.2})],
			{"cancel":Vector2i(25, 34)}),
		_move("wake", "裂潮", "突进宽斩挑空", 38, 216, [
			_hit(15, 23, 2.25, 1.48, {"lift":7.2, "push":0.24})],
			{"travel":[_travel(5, 14, 2.1)], "cancel":Vector2i(18, 29)}),
		_move("crater", "陨环", "跃进避低击，落地震开四周", 48, 270, [
			_hit(27, 28, 2.45, 0, {"radial":true, "slam":true, "push":1.25, "stop":6})],
			{"jump":Vector2i(5, 27), "travel":[_travel(6, 24, 1.4)]}),
		_move("scar", "刻痕", "前方重击，留下4次创伤", 44, 300, [
			_hit(19, 18, 2.6, 0.92, {"on_hit":wound, "stop":5, "stun":17})],
			{"cancel":Vector2i(23, 32)}),
		_move("ricochet", "三折光", "进、退、再进，三次斩击", 51, 324, [
			_hit(11, 7, 2.0, 0.78), _hit(22, 8, 3.1, 0.86), _hit(34, 13, 2.35, 0.96, {"push":0.66})],
			{"travel":[_travel(4, 10, 1.7), _travel(14, 21, -1.25), _travel(26, 33, 1.7)], "cancel":Vector2i(36, 43)}),
		_move("halo", "震晕环", "快速周身震退，长硬直", 34, 240, [
			_hit(8, 19, 2.75, 0, {"radial":true, "push":1.65, "stun":24})],
			{"cancel":Vector2i(12, 23)}),
		_move("aegis", "棱盾刺", "突刺期间减伤且抗打断", 37, 270, [
			_hit(17, 21, 2.85, 0.55, {"push":0.7})],
			{"protection":Vector2i(4, 21), "travel":[_travel(8, 16, 1.3)], "cancel":Vector2i(21, 29)}),
		_move("anchor", "定锚", "震荡周身，3秒减伤且抗打断", 33, 600, [
			_hit(12, 8, 1.85, 0, {"radial":true})], {"buff_at":12, "guard":180}),
		_move("rain", "骤雨线", "站定向前五次切割", 53, 300, [
			_hit(9, 4, 3.35, 0.95), _hit(16, 4, 3.35, 0.95), _hit(23, 4, 3.35, 0.95),
			_hit(30, 4, 3.35, 0.95), _hit(37, 11, 3.35, 0.95, {"push":0.8})], {"cancel":Vector2i(39, 46)}),
		_move("pile", "断层坠", "冲挑后砸落，重击退", 49, 330, [
			_hit(12, 10, 2.1, 0.95, {"lift":7.5}), _hit(30, 19, 2.5, 1.08, {"slam":true, "push":1.1, "stop":6})],
			{"travel":[_travel(3, 11, 1.85)]}),
		_move("afterglow", "余烬圈", "后撤，在原处留下4次脉冲", 31, 360, [],
			{"travel":[_travel(7, 18, -2.1)], "field_at":6, "field":field}),
		_move("needle", "双剪穿针", "两斩接窄幅长刺", 45, 258, [
			_hit(8, 6, 2.2, 1.1), _hit(16, 6, 2.2, 1.1), _hit(28, 15, 3.75, 0.52, {"push":0.75})],
			{"travel":[_travel(21, 27, 0.9)], "cancel":Vector2i(30, 38)}),
		_move("gale", "阔风轮", "大范围三次横扫", 54, 330, [
			_hit(10, 8, 2.6, 1.9), _hit(22, 8, 2.6, 1.9), _hit(35, 12, 2.6, 1.9, {"lift":5.2})],
			{"cancel":Vector2i(37, 46)}),
		_move("relay", "引雷链", "前方三击，至少两击命中才连锁引爆", 50, 360, [
			_hit(10, 5, 3.6, 0.85), _hit(18, 5, 3.6, 0.85), _hit(26, 5, 3.6, 0.85),
			_hit(34, 16, 4.1, 1.5, {"requires":2, "lift":5.5, "stop":5})]),
		_move("tempest", "乱羽破空", "近身乱舞接远程击退", 58, 420, [
			_hit(8, 4, 2.0, 1.2), _hit(14, 4, 2.0, 1.2), _hit(20, 4, 2.0, 1.2), _hit(26, 4, 2.0, 1.2, {"stun":15}),
			_hit(39, 15, 6.8, 0.96, {"push":2.0, "stop":6, "ranged":true})]),
		_move("comet", "逆行彗雨", "后撤后发射三道远距剑气", 50, 354, [
			_hit(15, 7, 7.5, 0.8, {"ranged":true}), _hit(24, 7, 7.5, 0.8, {"ranged":true}),
			_hit(33, 11, 7.5, 0.8, {"ranged":true, "push":0.74})], {"travel":[_travel(3, 13, -1.8)]}),
	]
	enemy_attack = _move("claw", "裂爪", "前方挥击", 90, 0,
		[_hit(42, 16, 1.8, 0.63, {"stun":20, "ceiling":0.72, "push":0.22})], {"pose":"attack"})
	counter = _move("retort", "反扑", "抗打断反击，可闪避", 62, 0,
		[_hit(24, 12, 2.45, 0.8, {"stun":15, "ceiling":0.72, "push":0.5})],
		{"pose":"attack", "protection":Vector2i(1, 24)})

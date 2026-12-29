extends RefCounted
## Local poses only. A score has one wind / contact / follow triplet per rule
## contact. No animation clock, world travel, cooldown or hit detection here.

const Fighter := preload("res://game/fighter.gd")

# Columns in the key sheets below (metres, degrees):
var body: Vector4   # hip advance, height, spine lean, chest turn
var arm: Vector4    # sword shoulder swing, spread, yaw, elbow flexion
var edge: Vector3   # blade azimuth towards +Z, elevation, edge roll
var guard: Vector3  # free arm swing, spread, elbow flexion
var feet: Vector4   # lead X, rear X, rear toe roll, lift (+rear / -lead)
var look: float
var coat: float
var scarf: float
var sway: float

const BASE := Vector4(0.267, -0.267, 0, 0)
const STEP := Vector4(0.39, -0.267, 10, 0)
const WIDE := Vector4(0.48, -0.35, 24, 0)
const DRIVE := Vector4(0.58, -0.43, 48, 0)
const BRAKE := Vector4(0.42, -0.44, 0, -0.12)
const OPEN := Vector3(-58, 38, 34)
const FIST := Vector3(36, 23, 94)
const REACH := Vector3(78, 27, 15)
const READY := [Vector4(0,.988,-7,-19), Vector4(-35,-44,0,26), Vector3(180.0-rad_to_deg(.30),-22,180), Vector3(15,19,43), BASE]

# Short, snapping cuts. The backhand draws from the other side of the line.
const COIL := [Vector4(-.07,.91,2,-39), Vector4(-12,-48,-18,83), Vector3(112,31,118), FIST, BASE]
const CUT := [Vector4(.12,.91,-20,7), Vector4(88,-42,-52,9), Vector3(-22,-9,53), Vector3(-45,31,43), STEP]
const CHECK := [Vector4(.14,.87,-28,24), Vector4(73,-40,-39,17), Vector3(-53,-23,60), OPEN, STEP]
const CROSS := [Vector4(-.06,.86,-22,12), Vector4(54,-40,-31,54), Vector3(-52,-14,93), Vector3(-16,31,72), STEP]
const DRAW_BACK := [Vector4(-.07,.84,-17,14), Vector4(38,-47,-31,48), Vector3(-36,-12,99), FIST, STEP]
const DRAW := [Vector4(.15,.9,-17,-6), Vector4(82,-39,-39,19), Vector3(-10,0,102), Vector3(5,44,60), WIDE]
const FAN := [Vector4(.06,.94,-9,-38), Vector4(55,-54,-38,27), Vector3(67,14,104), REACH, STEP]

# Load the knees, lift with the hips, then carry the point above eye level.
const SCOOP := [Vector4(-.09,.76,-29,-33), Vector4(4,-48,-32,41), Vector3(70,-13,146), FIST, STEP]
const RISE := [Vector4(.11,.96,-9,5), Vector4(72,-42,-54,16), Vector3(-16,8,162), OPEN, STEP]
const SKY := [Vector4(.1,.99,5,17), Vector4(115,-42,-64,21), Vector3(-35,57,155), Vector3(-32,45,17), Vector4(.4,-.26,38,0)]
const RELOAD := [Vector4(.04,.85,-16,17), Vector4(51,-37,-39,39), Vector3(-45,-17,98), FIST, STEP]
const CHASE := [Vector4(.19,.98,-5,12), Vector4(96,-39,-62,13), Vector3(-15,14,32), Vector3(-69,54,18), Vector4(.46,-.24,46,.06)]
const CROWN := [Vector4(.1,.97,8,-9), Vector4(108,-43,-64,21), Vector3(19,68,27), OPEN, STEP]

# Shoulder-high heft, overhead fall, deep impact and a lower planted finish.
const HEFT := [Vector4(-.13,.89,13,-29), Vector4(51,-50,-38,75), Vector3(108,74,144), REACH, Vector4(.32,-.31,0,-.13)]
const FALL := [Vector4(.18,.84,-29,9), Vector4(109,-40,-49,8), Vector3(-19,-11,15), OPEN, WIDE]
const CHOP := [Vector4(.2,.74,-40,21), Vector4(89,-36,-51,9), Vector3(-31,-24,18), Vector3(-78,40,28), DRIVE]
const CRUSH := [Vector4(.23,.71,-45,10), Vector4(106,-39,-43,8), Vector3(-21,-35,0), Vector3(-72,33,28), DRIVE]
const SINK := [Vector4(.19,.68,-49,14), Vector4(102,-38,-46,10), Vector3(-21,-29,4), OPEN, DRIVE]
const AIR := [Vector4(.02,.84,14,-31), Vector4(63,-51,-41,71), Vector3(135,70,135), REACH, Vector4(.35,-.49,63,.19)]
const SCAR := [Vector4(.16,.85,-26,18), Vector4(97,-42,-57,10), Vector3(-36,-15,47), Vector3(-38,51,24), WIDE]

# Low travel, horizontal sweeps, and reversal on the rear foot.
const SKATE := [Vector4(.09,.75,-45,-26), Vector4(-37,-45,-10,18), Vector3(141,5,98), REACH, Vector4(.53,-.5,49,.07)]
const RUSH := [Vector4(.21,.76,-41,6), Vector4(92,-47,-49,10), Vector3(-16,4,102), OPEN, DRIVE]
const WAKE := [Vector4(.2,.87,-25,8), Vector4(84,-39,-52,13), Vector3(-13,11,131), Vector3(-75,42,32), DRIVE]
const OUT := [Vector4(.18,.81,-30,35), Vector4(89,-40,-40,16), Vector3(-78,9,100), OPEN, WIDE]
const IN := [Vector4(-.07,.86,-12,-43), Vector4(11,-65,-46,34), Vector3(98,4,95), REACH, WIDE]
const WHEEL := [Vector4(.13,.83,-22,18), Vector4(92,-38,-57,16), Vector3(-24,1,88), Vector3(-63,58,15), WIDE]
const RETURN := [Vector4(.03,.92,-9,-4), Vector4(90,-42,-43,17), Vector3(-15,-8,109), Vector3(28,58,49), STEP]
const RETREAT := [Vector4(-.18,.83,17,-24), Vector4(41,-47,-23,42), Vector3(-9,47,110), REACH, BRAKE]
const REVERSE := [Vector4(-.12,.91,9,-9), Vector4(71,-38,-34,24), Vector3(-19,-12,43), Vector3(4,42,86), STEP]

# Brace behind the off hand, align the point and extend into a long lunge.
const BRACE := [Vector4(-.12,.82,-17,-37), Vector4(-40,-46,-14,85), Vector3(11,9,141), FIST, WIDE]
const PIERCE := [Vector4(.26,.77,-37,15), Vector4(103,-36,-51,8), Vector3(-16,0,89), Vector3(-38,38,86), DRIVE]
const LUNGE := [Vector4(.29,.78,-34,22), Vector4(110,-31,-54,5), Vector3(-16,-3,63), Vector3(-84,46,24), DRIVE]
const LOCK := [Vector4(.17,.8,-24,14), Vector4(92,-44,-52,22), Vector3(-22,3,93), FIST, WIDE]
const TUCK := [Vector4(-.05,.9,-14,-20), Vector4(4,-46,-32,66), Vector3(11,22,61), FIST, STEP]
const DIP := [Vector4(-.04,.84,-21,-26), Vector4(8,-48,-25,45), Vector3(21,-14,125), Vector3(21,32,79), STEP]
const HIGH := [Vector4(.11,.93,-15,11), Vector4(83,-41,-58,20), Vector3(-16,-13,48), Vector3(-18,35,44), STEP]
const LOW := [Vector4(.13,.84,-24,7), Vector4(73,-44,-54,15), Vector3(-19,12,129), OPEN, STEP]
const BOLT := [Vector4(.16,.9,-19,16), Vector4(92,-40,-54,9), Vector3(-21,-4,67), Vector3(-51,52,17), STEP]

# Radial releases: open both arms, close into a shield, or plant and spring back.
const FLARE := [Vector4(-.04,1.01,14,-12), Vector4(59,-79,-59,20), Vector3(85,44,152), Vector3(69,81,8), BASE]
const SPREAD := [Vector4(.02,.92,-3,6), Vector4(36,-77,-49,23), Vector3(72,17,85), Vector3(28,74,26), STEP]
const HALO := [Vector4(.02,.81,-15,33), Vector4(79,-46,-58,21), Vector3(-43,3,90), Vector3(-42,73,15), WIDE]
const SHIELD := [Vector4(-.01,.76,-20,-6), Vector4(38,-34,-22,70), Vector3(7,73,154), Vector3(43,18,89), WIDE]
const WALL := [Vector4(.03,.82,-13,-16), Vector4(28,-41,-25,75), Vector3(27,58,143), FIST, WIDE]
const BRAND := [Vector4(.09,.73,-32,4), Vector4(56,-46,-36,30), Vector3(-18,-30,75), OPEN, STEP]

const SCORE := {
	"cut": [[COIL, CUT, CHECK]],
	"draw": [[DRAW_BACK, DRAW, FAN]],
	"rise": [[SCOOP, RISE, SKY]],
	"fall": [[HEFT, FALL, CHOP]],
	"rush": [[SKATE, RUSH, OUT]],
	"burst": [[TUCK, FLARE, SPREAD]],
	"crescent": [[SCOOP, LOW, SKY], [RELOAD, CHASE, CROWN]],
	"wake": [[SKATE, WAKE, SKY]],
	"crater": [[AIR, CRUSH, SINK]],
	"scar": [[COIL, SCAR, CHECK]],
	"ricochet": [[SKATE, LOW, WALL], [RETREAT, REVERSE, DIP], [SKATE, WAKE, OUT]],
	"halo": [[IN, HALO, OUT]],
	"aegis": [[BRACE, PIERCE, LOCK]],
	"anchor": [[COIL, SHIELD, WALL]],
	"rain": [[TUCK, HIGH, CHECK], [DIP, LOW, LOCK], [TUCK, HIGH, CHECK], [DIP, LOW, LOCK], [TUCK, BOLT, LOCK]],
	"pile": [[SKATE, RISE, SKY], [HEFT, CHOP, SINK]],
	"afterglow": [[SCOOP, BRAND, RETREAT]],
	"needle": [[SCOOP, LOW, SKY], [COIL, HIGH, BRACE], [BRACE, LUNGE, LOCK]],
	"gale": [[IN, WHEEL, OUT], [CROSS, RETURN, FAN], [IN, WAKE, SKY]],
	"relay": [[TUCK, BOLT, LOCK], [DIP, LOW, WALL], [TUCK, HIGH, CHECK], [SCOOP, CHASE, SKY]],
	"tempest": [[SCOOP, LOW, WALL], [WALL, CUT, CHECK], [CROSS, DRAW, FAN], [FAN, WHEEL, LOCK], [HEFT, BOLT, CHOP]],
	"comet": [[RETREAT, REVERSE, CHECK], [DIP, RISE, SKY], [COIL, BOLT, OUT]],
}


func _between(a: Array, b: Array, t: float, cutting := false) -> void:
	var weight := smoothstep(0.0, 1.0, t)
	# Don't ease all the way to zero speed at contact. The edge carries on
	# through the target when the rule clock is released from hitstop.
	if cutting:
		weight = lerpf(weight, t, .55)
	body = a[0].lerp(b[0], weight)
	arm = a[1].lerp(b[1], weight)
	edge = a[2].lerp(b[2], weight)
	# Let the point lag the shoulder on an overhead drop. On recovery lift
	# the sword out of the floor before drawing it back past the elbow.
	if a == AIR or a == HEFT:
		edge.y += 31 * sin(PI * weight)
	elif a == SINK or (a == COIL and b == HIGH):
		edge.y += 14 * sin(PI * weight)
	guard = a[3].lerp(b[3], weight)
	feet = a[4].lerp(b[4], weight)
	look = clampf(edge.y * .22, -6, 10) * smoothstep(0, 55, arm.x + 35)
	var drive := clampf((.988 - body.y) * 2.5 + absf(body.x), 0, 1)
	coat = -41.0 * drive - 120.0 * maxf(0, feet.w)
	scarf = 27.0 * drive
	sway = (body.w + 19) / 35.0


func sample(f: Fighter) -> void:
	var move := f.move
	var score: Array = SCORE[f.move_id]
	var frame := f.frame
	var start := 0
	var from := READY
	var linked := false
	if move.has("jump"):
		# Only tuck the legs; the actor already supplies the entire flight arc.
		start = move.jump.x
		if frame < start:
			_between(READY, SCOOP, float(frame) / start)
			return
		from = SCOOP
	for i in score.size():
		var stroke: Array = score[i]
		var at: int
		var finish: int
		var rapid := false
		if move.has("field_at"):
			at = move.field_at
			finish = move.travel.back().last
		else:
			var hit: Dictionary = move.hits[i]
			if f.hits < hit.get("requires", 0):
				break
			at = hit.at
			var next: int = move.hits[i+1].at if i+1 < score.size() else f.duration
			if i+1 < score.size() and f.hits >= move.hits[i+1].get("requires", 0):
				rapid = next - at <= 9 or stroke[2] == score[i+1][0]
			finish = at + clampi(roundi((next - at) * (.5 if rapid else .27)), 2, 6)
		# In a flurry one cut's follow-through winds up the next. A second
		# recoil in those six to nine frames would look like a teleport.
		var wind := start if linked else at - mini(7, roundi((at - start) * .6))
		if stroke[0] == DRAW_BACK:
			wind = at - 2
		if frame < wind:
			# These short openings turn the edge nearly half a revolution.
			_between(from, stroke[0], inverse_lerp(start, wind, frame), stroke[0] in [DRAW_BACK, TUCK])
			return
		if frame <= at:
			_between(stroke[0], stroke[1], inverse_lerp(wind, at, frame), true)
			return
		var through: Array = score[i+1][0] if rapid else stroke[2]
		if frame <= finish:
			_between(stroke[1], through, inverse_lerp(at, finish, frame), true)
			return
		start = finish
		from = through
		linked = rapid
	_between(from, READY, inverse_lerp(start, f.duration, frame))

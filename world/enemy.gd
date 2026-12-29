extends Node3D
## The owner sets facing (-X forward) and supplies every phase, including defeat.

const Sculpt = preload("res://world/guardian_sculpt.gd")
const Paint = preload("res://world/geometry.gd")
const THIGH := .365
const SHIN := .405
const SOLE := .136
const HEEL := .132
const SWING := .40
# Match the distance per run cycle in Combat so each stance cancels the root motion.
const STRIDE := preload("res://game/combat.gd").ENEMY_STRIDE

var _body: Node3D
var _mask: Node3D
var _hips: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _elbows: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _blades: Array[Array] = []
var _contacts: Array[MeshInstance3D] = []
var _shadow: MeshInstance3D
var _flare: MeshInstance3D
var _power: ShaderMaterial


func _init() -> void:
	var sculpt := Sculpt.new()
	var paint := Paint.new()
	_power = sculpt.power
	_body = _joint(self, "Carapace")
	_mask = _joint(_body, "RaptorMask", Vector3(-.159,.373,0))
	sculpt.body(_body)
	sculpt.mask(_mask)
	_shadow = paint.glow(self,Vector3.ZERO,Vector2(1.75,1.37),Color(.025,.018,.076,.88),true)
	_flare = paint.glow(_body,Vector3(-.328,.064,0),Vector2(.43,.40),Color(1,.18,.024,.38))
	_flare.rotation.y = -PI/2.0
	for i in 2:
		var side := i * 2.0 - 1.0
		var label := "Left" if i == 0 else "Right"
		var arm := _joint(_body,label+"Wing",Vector3(.032,.151,.316*side))
		var elbow := _joint(arm,"Elbow",Vector3(.015,-.221,0))
		var hand := _joint(elbow,"Claw",Vector3(.008,-.303,0))
		_arms.append(arm)
		_elbows.append(elbow)
		_hands.append(hand)
		sculpt.shoulder(arm,side)
		sculpt.forearm(elbow,side)
		sculpt.hand(hand,side)
		var fan: Array[Node3D] = []
		for j in 3:
			var offset := float(j - 1)
			var blade := _joint(hand,"Talon%d" % j,Vector3(-.075,-.115,offset*.068))
			var length := .253 if j == 1 else (.190 if side*offset > 0 else .149)
			sculpt.blade(blade,length,offset*.018)
			fan.append(blade)
		_blades.append(fan)
		var hip := _joint(self,label+"Hip")
		var knee := _joint(self,label+"Knee")
		var foot := _joint(self,label+"Foot")
		_hips.append(hip)
		_knees.append(knee)
		_feet.append(foot)
		sculpt.thigh(hip,side)
		sculpt.shin(knee,side)
		sculpt.foot(foot,SOLE,HEEL)
		_contacts.append(paint.glow(self,Vector3.ZERO,Vector2(.82,.49),Color(.02,.013,.06,.90),true))
	pose("idle",0.0)


func _joint(parent: Node3D, label: String, rest := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.name = label
	node.position = rest
	parent.add_child(node)
	return node


func pose(action: String, phase: float) -> void:
	var t := clampf(phase,0.0,1.0)
	var collapse := action == "defeat"
	var strike := action == "attack"
	var run := action == "run"
	var breath := sin(t*TAU)
	var load := smoothstep(.0,.26,t)*(1.0-smoothstep(.27,.42,t)) if strike else 0.0
	var snap := smoothstep(.27,.386,t)*(1.0-smoothstep(.51,.76,t)) if strike else 0.0
	var trail := smoothstep(.38,.49,t)*(1.0-smoothstep(.62,.97,t)) if strike else 0.0
	var recoil := smoothstep(0.0,.10,t)*(1.0-smoothstep(.16,.91,t)) if action == "hurt" else 0.0
	var recover := sin(TAU*smoothstep(.14,.98,t))*recoil if action == "hurt" else 0.0
	var charge := 1.0-smoothstep(.075,.22,t) if collapse else clampf(.84+.085*breath+.22*load+.18*snap-.36*recoil,.0,1.0)
	_power.set_shader_parameter("charge",charge)
	_flare.visible = charge > 0.0
	_flare.scale = Vector3.ONE*(.69+.35*charge)
	if collapse:
		_fall(t)
		return
	var bob := .042*absf(sin(t*TAU)) if run else .022*breath
	_body.position = Vector3(.115*load-.226*snap+.234*recoil,1.024+bob-.10*load-.08*snap-.073*recoil,0)
	_body.rotation = Vector3(.062*cos(t*TAU) if run else 0.0,.23*load-.42*snap+.30*trail+.12*recoil,
		(.29 if run else .095)-.185*load+.24*snap-.40*recoil+.078*recover)
	_mask.rotation = Vector3(0.0,-.13*load+.21*snap-.126*recoil,.05*cos(t*TAU)+.20*load-.12*snap-.20*recoil+.16*recover)
	_project_shadow(_body.position.x*.5,0.0)
	for i in 2:
		var side := i*2.0-1.0
		var angle := t*TAU+i*PI
		var foot := Vector3(side*.113-.060*snap*(1.0-side),0,side*(.210+.039*load+.031*snap))
		var pitch := 0.0
		if run:
			# Brief double support, then tuck the trailing toes and reach with the heel.
			var step := fposmod(t+i*.5+.10,1.0)
			var swing_phase := minf(step/SWING,1.0)
			var arc := sin(PI*swing_phase)
			foot.x = .100+STRIDE*((1.0-SWING)*.5+step-smoothstep(.0,1.0,swing_phase))
			foot.y = .120*arc*arc
			pitch = .28*arc*arc*cos(PI*swing_phase)
		_place_leg(i,foot,-.18*side,pitch)
		var swing := -.39*cos(angle) if run else .053*cos(t*TAU+side*.84)
		var lead := 1.0 if i == 1 else .25
		_arms[i].basis = Basis.from_euler(Vector3(-side*(.092+.29*load+.13*snap+.20*recoil),side*.37*load+side*.48*snap*lead-side*.72*trail*lead,
			.13+side*.11+swing+.83*load-1.47*snap*lead-.21*trail+.24*recoil))
		_elbows[i].rotation = Vector3(-side*.075,side*.038,-.62-.46*load+.48*snap*lead+.29*recoil-.16*swing)
		_hands[i].rotation = Vector3(side*.085,.21*side*(load+snap),-.12-.28*load+.22*snap-.29*trail)
		_spread_claws(i,.29+.19*load+.59*snap+.17*recoil)


func _spread_claws(i: int, spread: float) -> void:
	var side := i*2.0-1.0
	var opened := smoothstep(.29,.88,spread)
	for j in 3:
		# Turn the hook about its own shaft before pitching and fanning the digit.
		var grip: Vector3
		var strike: Vector3
		if j == 1:
			grip = Vector3(.10,-.39,.23)
			strike = Vector3(0,0,-.39)
		elif (j-1)*side > 0:
			grip = Vector3(.15,-.36,.66)
			strike = Vector3(-.43,.13,-.06)
		else:
			# Oppose the two longer blades with a reversed inner talon.
			grip = Vector3(.31,PI-.32,-1.56)
			strike = Vector3(.56,PI-.19,-2.13)
		var angles := grip.lerp(strike,opened)*Vector3(side,side,1)
		_blades[i][j].basis = Basis.from_euler(angles,EULER_ORDER_XZY)


func _project_shadow(center: float, fall: float) -> void:
	# The owner raises the entire rig during a launch, not the pavement below it.
	var air := smoothstep(.0,1.5,position.y)
	_shadow.position = Vector3(center,.004-position.y,0)
	_shadow.scale = Vector3(1.0+.43*fall+.19*air,1.0+.37*fall+.19*air,1.0)
	_shadow.mesh.material.albedo_color.a = lerpf(.85,.35,air)


func _place_leg(i: int, foot: Vector3, yaw: float, pitch: float) -> void:
	var hip := _body.transform*Vector3(.059,-.255,(2.0*i-1.0)*.170)
	var shoe := Basis.from_euler(Vector3(0,yaw,pitch))
	# The bottom rear edge of the tread is the pivot as the toes turn up during defeat.
	var ankle := foot+Vector3.UP*(SOLE*cos(pitch)+HEEL*maxf(0.0,-sin(pitch)))
	# Two-link leg with a forward pole. The ankle is posed independently of the shin.
	var delta := ankle-hip
	var aim := delta.normalized()
	var span := clampf(delta.length(),absf(THIGH-SHIN)+.001,THIGH+SHIN-.001)
	var reach := (THIGH*THIGH+span*span-SHIN*SHIN)/(2.0*span)
	var pole := Vector3(-1.0,0.0,.16*(i*2.0-1.0))
	var bend := (pole-aim*pole.dot(aim)).normalized()
	var knee := hip+aim*reach+bend*sqrt(maxf(0.0,THIGH*THIGH-reach*reach))
	_hips[i].transform = Transform3D(_bone(hip,knee),hip)
	_knees[i].transform = Transform3D(_bone(knee,ankle),knee)
	_feet[i].transform = Transform3D(shoe,ankle)
	var relief := smoothstep(.0,.15,position.y+foot.y)
	var roll := smoothstep(.0,.45,-pitch)
	var center := ankle+shoe*Vector3(lerpf(-.045,HEEL,roll),-SOLE,0)
	var contact := _contacts[i]
	contact.position = Vector3(center.x,.006-position.y,center.z)
	contact.rotation.y = yaw
	contact.scale = Vector3(1.0-.36*roll,1,1)*(1.0+.18*relief)
	contact.mesh.material.albedo_color.a = .94*(1.0-relief)


func _bone(origin: Vector3, tip: Vector3) -> Basis:
	var y := (origin-tip).normalized()
	var x := y.cross(Vector3.BACK).normalized()
	return Basis(x,y,x.cross(y))


func _fall(t: float) -> void:
	# The feet slip forward, then the armored back hits first and rings once.
	var fall := smoothstep(.03,.61,t)
	var spill := smoothstep(.08,.62,t)
	var impact := sin(PI*smoothstep(.61,.93,t))
	var brace := sin(PI*smoothstep(.0,.31,t))
	_body.position = Vector3(.231*fall,1.024-.610*fall*fall-.042*brace+.041*impact,-.038*fall)
	_body.rotation = Vector3(.142*spill,.093*spill,.095-1.655*fall+.103*impact)
	_mask.rotation = Vector3(.15*spill,-.24*fall,.156*brace+.27*spill-.13*impact)
	_project_shadow(.15*fall,fall)
	for i in 2:
		var side := i*2.0-1.0
		var slip := smoothstep(.09+.027*i,.64+.018*i,t)
		var foot := Vector3(lerpf(side*.113,-.658+side*.052,slip),0,side*(.210+.047*slip))
		_place_leg(i,foot,-side*(.18+.25*spill),-.69*slip)
		var resting := Basis.from_euler(Vector3(-side*(.092+1.113*spill),side*.14*spill,lerpf(.13+side*.11+.053*cos(side*.84),-side*.16,spill)-.13*brace))
		_arms[i].basis = _body.basis.transposed() * resting
		_elbows[i].rotation = Vector3(-side*.075,side*lerpf(.038,.14,spill),lerpf(-.62-.16*.053*cos(side*.84),-.22,spill)+.17*impact)
		_hands[i].rotation = Vector3(side*lerpf(.085,.18,spill),0.0,lerpf(-.12,-.45,spill)+.126*impact)
		_spread_claws(i,.29+.47*spill-.18*impact)

extends RefCounted
## Astral Rook: a collapsed fan of ceramic flight vanes over a dark, articulated frame.

const Meshwork = preload("res://world/guardian_mesh.gd")

var shell := Meshwork.material()
var power := Meshwork.material(true)
var void_ := Meshwork.metal(Color("15192e"), .027)
var night := Meshwork.metal(Color("292e50"), .05)
var slate := Meshwork.metal(Color("505b7b"), .12)
var porcelain := Meshwork.metal(Color("fff1df"), .14)
var pearl := Meshwork.metal(Color("fffcf2"), .16)
var shade := Meshwork.metal(Color("beb9cc"), .13)
var amber := Meshwork.metal(Color("8e4b32"), .13)
var gold := Meshwork.metal(Color("d99651"), .16)
var gilt := Meshwork.metal(Color("ffce87"), .22)
var wine := Meshwork.metal(Color("6e293e"), .07)
var ember := Meshwork.metal(Color("f44228"), 1.0)
var flame := Meshwork.metal(Color("ff8b41"), 1.0)
var spark := Meshwork.metal(Color("fff2b3"), 1.0)


func body(parent: Node3D) -> void:
	var g := Meshwork.new()
	var lit := Meshwork.new()
	g.loft([
		[Vector3(.035,-.34,0),.117,.117,void_], [Vector3(.066,-.28,0),.203,.158,night],
		[Vector3(.075,-.12,0),.221,.188,slate], [Vector3(.075,.055,0),.266,.219,night],
		[Vector3(.045,.23,0),.274,.194,void_], [Vector3(.008,.34,0),.16,.133,night]], Vector3.BACK, 24)
	# Armored keel and three nested breast plates wrap around a recessed optical chamber.
	for s: float in [-1, 1]:
		g.loft([
			[Vector3(.127,.265,s*.185),.077,.052,shade], [Vector3(.014,.280,s*.216),.096,.088,porcelain],
			[Vector3(-.126,.204,s*.212),.116,.076,pearl], [Vector3(-.222,.112,s*.150),.083,.051,porcelain],
			[Vector3(-.255,.009,s*.115),.049,.027,shade], [Vector3(-.236,-.071,s*.076),.005,.004,gold]], Vector3.BACK, 18, .8)
		g.trace([Vector3(.120,.331,s*.162),Vector3(-.018,.344,s*.164),Vector3(-.137,.266,s*.143),
			Vector3(-.224,.163,s*.102),Vector3(-.270,.045,s*.099)], .009, gilt, Vector3.BACK)
		g.trace([Vector3(.083,.298,s*.277),Vector3(-.007,.285,s*.313),Vector3(-.125,.205,s*.332),
			Vector3(-.200,.122,s*.242),Vector3(-.242,.029,s*.177)], .007, gold, Vector3.BACK)
		for i in 3:
			var y := -.104 - .064*i
			g.loft([[Vector3(.138,y+.073,s*.202),.050,.028,amber], [Vector3(.044,y+.032,s*.240),.061,.039,porcelain],
				[Vector3(-.100,y+.008,s*.193),.048,.031,shade], [Vector3(-.204,y-.028,s*.074),.015,.013,gold]], Vector3.UP, 12)
		g.loft([[Vector3(.123,-.242,s*.243),.074,.032,shade], [Vector3(.058,-.283,s*.268),.098,.047,porcelain],
			[Vector3(-.014,-.373,s*.232),.068,.034,pearl], [Vector3(-.055,-.450,s*.189),.009,.010,gold]], Vector3.RIGHT, 16)
	# An offset gimbal on the back keeps the celestial motif visible from the gameplay camera.
	g.loft([[Vector3(.181,-.23,0),.082,.032,night], [Vector3(.249,-.09,0),.155,.065,shade],
		[Vector3(.269,.045,0),.188,.089,porcelain], [Vector3(.206,.228,0),.120,.066,pearl],
		[Vector3(.148,.333,0),.035,.035,gold]], Vector3.BACK, 20)
	var back := Vector3(.350,.036,0)
	g.oval(back-Vector3.RIGHT*.003,Vector3(.024,.125,.128),void_)
	g.arc(back,Vector3.BACK*.106,Vector3.UP*.101,0,TAU,.011,gold)
	g.arc(back+Vector3.RIGHT*.014,Vector3(0,.075,.125),Vector3(0,.047,-.046),-.31,4.86,.010,gilt)
	star(g,back+Vector3.RIGHT*.028,.069,.035,1.0,gilt)
	star(lit,back+Vector3.RIGHT*.035,.041,.021,1.0,flame)
	for s: float in [-1,1]:
		g.trace([Vector3(.277,-.136,.087*s),Vector3(.309,-.076,.139*s),Vector3(.325,.047,.171*s),
			Vector3(.277,.166,.129*s)], .008, gold, Vector3.BACK)
		for i in 3:
			var k := float(i)
			g.loft([[Vector3(.224,.187-.045*k,s*(.150-.024*k)),.042,.019,night],
				[Vector3(.269,.158-.091*k,s*(.169-.014*k)),.054,.025,shade],
				[Vector3(.292,.104-.103*k,s*(.175-.014*k)),.040,.018,porcelain],
				[Vector3(.288,.061-.132*k,s*(.166-.017*k)),.004,.003,gold]],Vector3.BACK,12)
		g.trace([Vector3(.289,-.104,.144*s),Vector3(.284,-.168,.130*s),Vector3(.238,-.246,.083*s)],.011,amber,Vector3.BACK)
		g.trace([Vector3(.288,-.150,.130*s),Vector3(.275,-.187,.114*s),Vector3(.251,-.223,.093*s)],.006,gold,Vector3.BACK)
		lit.trace([Vector3(.288,-.170,.133*s),Vector3(.276,-.188,.123*s)],.006,ember,Vector3.BACK)
	# The two edges of the breastplate cradle a recessed, tapered furnace.
	g.loft([[Vector3(-.186,-.108,0),.018,.029,night], [Vector3(-.216,-.030,0),.089,.074,void_],
		[Vector3(-.224,.091,0),.133,.080,void_], [Vector3(-.199,.199,0),.072,.047,night]],Vector3.BACK,12,.74)
	for s: float in [-1,1]:
		g.loft([[Vector3(-.202,.190,s*.143),.027,.014,shade], [Vector3(-.267,.124,s*.108),.044,.022,pearl],
			[Vector3(-.290,.041,s*.082),.036,.021,porcelain], [Vector3(-.278,-.049,s*.041),.025,.015,shade],
			[Vector3(-.221,-.117,s*.007),.010,.006,gold]],Vector3.RIGHT,12,.72)
		g.trace([Vector3(-.264,.143,s*.090),Vector3(-.310,.091,s*.067),Vector3(-.318,.040,s*.055),
			Vector3(-.294,-.038,s*.030),Vector3(-.245,-.097,s*.006)],.007,gilt,Vector3.RIGHT)
	lit.loft([[Vector3(-.282,-.053,0),.003,.006,ember], [Vector3(-.301,.021,0),.030,.017,ember],
		[Vector3(-.305,.088,0),.060,.020,flame], [Vector3(-.283,.149,0),.008,.012,ember]],Vector3.BACK,6)
	star(lit,Vector3(-.324,.077,0),.056,.026,-1.0,spark)
	g.mount(parent,"KeelAndPlumage",shell)
	lit.mount(parent,"FurnaceAndAstrolabe",power)


func star(g: Meshwork, c: Vector3, h: float, w: float, out: float, color: Color) -> void:
	g.loft([[c+Vector3.DOWN*h,.001,.004,color], [c+Vector3.DOWN*h*.37,w*.34,.006,color],
		[c+Vector3.RIGHT*.005*out,w,.008,color],[c+Vector3.UP*h*.37,w*.34,.006,color],
		[c+Vector3.UP*h,.001,.004,color]], Vector3.BACK, 4)


func mask(parent: Node3D) -> void:
	var g := Meshwork.new()
	var lit := Meshwork.new()
	# A hooked central beak, forward slanted orbital sockets, and separate swept cheek vanes.
	g.loft([[Vector3(.19,.039,0),.100,.104,night], [Vector3(.104,.060,0),.148,.138,slate],
		[Vector3(-.035,.048,0),.167,.150,void_], [Vector3(-.132,.004,0),.123,.103,night],
		[Vector3(-.213,-.039,0),.045,.046,void_]], Vector3.BACK, 24)
	g.loft([[Vector3(.185,.145,0),.065,.035,gold], [Vector3(.083,.184,0),.125,.050,porcelain],
		[Vector3(-.053,.154,0),.146,.058,pearl], [Vector3(-.169,.092,0),.109,.043,porcelain],
		[Vector3(-.242,.023,0),.068,.040,shade], [Vector3(-.259,-.054,0),.031,.025,amber],
		[Vector3(-.225,-.113,0),.002,.003,gold]],Vector3.BACK,20,.81)
	# A single flight feather carries the ridge of the beak back over the crown.
	g.loft([[Vector3(-.086,.167,0),.052,.023,shade], [Vector3(.014,.244,0),.096,.055,porcelain],
		[Vector3(.123,.322,0),.066,.050,pearl], [Vector3(.245,.389,0),.030,.033,porcelain],
		[Vector3(.344,.422,0),.012,.015,gilt], [Vector3(.429,.431,0),.002,.002,gold]],Vector3.BACK,16,1.24)
	g.trace([Vector3(-.268,.000,0),Vector3(-.238,.081,0),Vector3(-.171,.149,0),Vector3(-.081,.208,0),
		Vector3(-.018,.287,0),Vector3(.096,.363,0),Vector3(.231,.416,0)],.008,gilt,Vector3.BACK)
	for s: float in [-1,1]:
		g.loft([[Vector3(-.177,.013,s*.087),.015,.015,wine], [Vector3(-.141,.014,s*.130),.052,.026,void_],
			[Vector3(-.063,.056,s*.158),.061,.018,void_], [Vector3(.041,.095,s*.159),.039,.016,night],
			[Vector3(.109,.132,s*.14),.005,.006,gold]],Vector3.UP,14)
		var eye := [[Vector3(-.201,.006,s*.082),.002,.003,ember], [Vector3(-.177,.017,s*.120),.014,.007,flame],
			[Vector3(-.138,.028,s*.153),.020,.008,flame], [Vector3(-.084,.046,s*.179),.020,.009,flame],
			[Vector3(-.016,.075,s*.180),.017,.008,ember], [Vector3(.063,.105,s*.172),.002,.003,ember]]
		lit.loft(eye,Vector3.UP,12,.78)
		lit.trace([Vector3(-.187,.014,s*.109),Vector3(-.152,.025,s*.145),Vector3(-.121,.034,s*.167),
			Vector3(-.075,.051,s*.188),Vector3(-.027,.070,s*.188)],.006,spark,Vector3.UP)
		g.loft([[Vector3(-.195,-.024,s*.084),.014,.016,gold], [Vector3(-.112,-.043,s*.141),.045,.028,porcelain],
			[Vector3(-.014,-.019,s*.162),.044,.035,pearl], [Vector3(.093,.012,s*.155),.051,.041,porcelain],
			[Vector3(.152,.071,s*.145),.035,.030,shade], [Vector3(.233,.114,s*.128),.003,.003,gold]],Vector3.UP,16)
		g.trace([Vector3(-.167,-.047,s*.105),Vector3(-.089,-.075,s*.147),Vector3(.014,-.052,s*.181),
			Vector3(.114,-.016,s*.174),Vector3(.172,.050,s*.160)],.008,gold,Vector3.UP)
		# Lower vanes peel away from the ridge, leaving daylight between the layers.
		g.loft([[Vector3(-.063,.106,s*.122),.020,.024,shade], [Vector3(.021,.157,s*.143),.045,.060,pearl],
			[Vector3(.113,.213,s*.165),.038,.052,porcelain], [Vector3(.222,.254,s*.191),.026,.034,pearl],
			[Vector3(.310,.275,s*.217),.012,.016,gilt], [Vector3(.375,.282,s*.235),.002,.002,gold]],Vector3.BACK,16,.84)
		g.trace([Vector3(-.041,.115,s*.154),Vector3(.031,.151,s*.187),Vector3(.119,.205,s*.203),
			Vector3(.227,.249,s*.217),Vector3(.310,.273,s*.229)],.007,gold,Vector3.BACK)
	g.mount(parent,"RaptorVisor",shell)
	lit.mount(parent,"Retinas",power)


func shoulder(parent: Node3D, s: float) -> void:
	var g := Meshwork.new()
	var lit := Meshwork.new()
	g.loft([[Vector3(.006,-.254,0),.074,.072,void_], [Vector3(.021,-.203,0),.098,.093,slate],
		[Vector3(.022,-.100,0),.107,.098,night], [Vector3(0,.006,0),.110,.104,void_],
		[Vector3(.008,.102,0),.080,.066,night]],Vector3.BACK,16)
	# The curved main pauldron has a broad uninterrupted highlight above the overlapping vanes.
	g.loft([[Vector3(-.193,.013,.024*s),.009,.009,gold], [Vector3(-.118,.079,.025*s),.102,.058,shade],
		[Vector3(-.020,.095,.048*s),.143,.087,pearl], [Vector3(.112,.072,.073*s),.128,.073,porcelain],
		[Vector3(.225,.026,.088*s),.086,.052,shade], [Vector3(.315,-.036,.096*s),.006,.005,gold]],Vector3.BACK,20,.82)
	for i in 3:
		var k := float(i)
		var z := (.151 - .045*k)*s
		var y := .032 - .095*k
		g.loft([[Vector3(-.134,y,z),.018,.013,amber], [Vector3(-.043,y+.007,z+.033*s),.062,.033,porcelain],
			[Vector3(.079,y-.008,z+.046*s),.066,.026,pearl], [Vector3(.208-.017*k,y-.065,z+.042*s),.044,.020,porcelain],
			[Vector3(.333-.034*k,y-.148,z+.011*s),.016,.011,gilt],
			[Vector3(.367-.048*k,y-.195,z-.006*s),.002,.002,gold]],Vector3.UP,14,.91)
		g.trace([Vector3(-.105,y-.026,z+.011*s),Vector3(-.014,y-.044,z+.049*s),Vector3(.100,y-.060,z+.066*s),
			Vector3(.206-.017*k,y-.102,z+.057*s),Vector3(.328-.034*k,y-.151,z+.020*s)],.006,gold,Vector3.BACK)
	var pivot := Vector3(-.067,-.057,.185*s)
	g.oval(pivot,Vector3(.055,.056,.021),void_)
	g.arc(pivot+Vector3.BACK*.016*s,Vector3.RIGHT*.045,Vector3.UP*.044,-.25,5.4,.007,gilt)
	lit.oval(pivot+Vector3.BACK*.019*s,Vector3(.016,.017,.007),flame)
	g.mount(parent,"FoldingFlightFeathers",shell)
	lit.mount(parent,"ShoulderOptic",power)


func forearm(parent: Node3D, s: float) -> void:
	var g := Meshwork.new()
	var lit := Meshwork.new()
	g.loft([[Vector3(.007,.072,0),.060,.058,night], [Vector3.ZERO,.105,.083,slate],
		[Vector3(.022,-.139,0),.089,.078,night], [Vector3(.013,-.304,0),.076,.055,void_]],Vector3.BACK,16)
	g.loft([[Vector3(.057,.044,.037*s),.026,.042,amber], [Vector3(.067,-.045,.052*s),.079,.090,pearl],
		[Vector3(.059,-.147,.056*s),.086,.101,porcelain], [Vector3(.051,-.257,.038*s),.061,.078,shade],
		[Vector3(.018,-.346,.031*s),.029,.034,gold]],Vector3.BACK,18,.84)
	g.trace([Vector3(-.010,.030,.081*s),Vector3(-.030,-.051,.111*s),Vector3(-.021,-.150,.126*s),
		Vector3(-.010,-.248,.099*s),Vector3(-.016,-.332,.053*s)],.009,gilt,Vector3.BACK)
	g.trace([Vector3(.081,-.052,.129*s),Vector3(.086,-.127,.147*s),Vector3(.077,-.222,.123*s)],.018,night,Vector3.BACK)
	lit.trace([Vector3(.083,-.066,.147*s),Vector3(.088,-.123,.162*s),Vector3(.080,-.200,.143*s)],.007,ember,Vector3.BACK)
	g.mount(parent,"Vambrace",shell)
	lit.mount(parent,"WristVent",power)


func hand(parent: Node3D, s: float) -> void:
	var g := Meshwork.new()
	g.loft([[Vector3(0,.081,0),.063,.057,night], [Vector3(0,.018,0),.086,.082,slate],
		[Vector3(-.039,-.086,s*.007),.109,.079,night], [Vector3(-.083,-.140,0),.085,.046,void_]],Vector3.BACK,16)
	g.loft([[Vector3(.069,.035,s*.027),.054,.027,shade], [Vector3(.050,-.054,s*.054),.088,.055,porcelain],
		[Vector3(-.010,-.126,s*.061),.080,.050,pearl], [Vector3(-.082,-.174,s*.045),.019,.013,gold]],Vector3.BACK,16)
	g.loft([[Vector3(-.038,.026,s*.016),.031,.025,shade], [Vector3(-.087,-.040,s*.033),.071,.037,pearl],
		[Vector3(-.114,-.087,s*.012),.062,.024,porcelain], [Vector3(-.125,-.121,-s*.012),.014,.009,gold]],Vector3.BACK,14,.8)
	g.mount(parent,"KnuckleShield",shell)


func blade(parent: Node3D, length: float, fan: float) -> void:
	var g := Meshwork.new()
	var reach := length*.92
	g.loft([[Vector3(0,.034,0),.024,.035,void_], [Vector3(0,-.016,0),.034,.046,night],
		[Vector3(.006,-length*.27,fan*.45),.034,.048,amber], [Vector3(.004,-length*.43,fan),.033,.052,porcelain],
		[Vector3(-reach*.13,-length*.75,fan*1.32),.030,.044,pearl],
		[Vector3(-reach*.42,-length*.95,fan*1.15),.023,.032,porcelain],
		[Vector3(-reach*.72,-length,fan*.66),.013,.016,porcelain],
		[Vector3(-reach,-length*.93,0),.002,.002,gilt]],Vector3.BACK,12,.73)
	g.trace([Vector3(-.043,-length*.27,fan*.45),Vector3(-.048,-length*.43,fan),
		Vector3(-reach*.13-.035,-length*.75+.029,fan*1.32),Vector3(-reach*.42-.013,-length*.95+.030,fan*1.15),
		Vector3(-reach*.72,-length+.016,fan*.66),Vector3(-reach*.98,-length*.93,0)],.005,gold,Vector3.BACK)
	g.mount(parent,"Sickle",shell)


func thigh(parent: Node3D, s: float) -> void:
	var g := Meshwork.new()
	g.loft([[Vector3(0,.056,0),.080,.079,void_], [Vector3(.002,-.025,0),.119,.103,slate],
		[Vector3(.023,-.161,0),.113,.089,night], [Vector3(0,-.360,0),.074,.077,void_]],Vector3.BACK)
	g.loft([[Vector3(-.020,.036,.050*s),.050,.034,shade], [Vector3(-.055,-.046,.049*s),.080,.051,pearl],
		[Vector3(-.063,-.145,.054*s),.083,.050,porcelain], [Vector3(-.043,-.244,.046*s),.049,.040,shade],
		[Vector3(-.035,-.311,.025*s),.013,.012,gold]],Vector3.BACK,16)
	g.mount(parent,"Haunch",shell)


func shin(parent: Node3D, s: float) -> void:
	var g := Meshwork.new()
	g.oval(Vector3.ZERO,Vector3(.091,.096,.103),void_)
	g.arc(Vector3(0,0,.089*s),Vector3.RIGHT*.069,Vector3.UP*.067,-.5,5.05,.010,gold)
	g.loft([[Vector3(.012,.014,0),.071,.067,slate], [Vector3(.020,-.116,0),.079,.071,slate],
		[Vector3(.023,-.272,0),.076,.070,night], [Vector3(0,-.405,0),.072,.074,void_]],Vector3.BACK)
	g.loft([[Vector3(-.018,.065,.015*s),.038,.035,gold], [Vector3(-.064,-.019,.022*s),.086,.064,pearl],
		[Vector3(-.061,-.115,.022*s),.081,.060,porcelain], [Vector3(-.035,-.241,.023*s),.065,.046,shade],
		[Vector3(-.024,-.343,.017*s),.024,.025,gold]],Vector3.BACK,16,.84)
	g.trace([Vector3(-.077,.034,.021*s),Vector3(-.131,-.029,.022*s),Vector3(-.121,-.126,.022*s),
		Vector3(-.071,-.236,.023*s),Vector3(-.050,-.329,.018*s)],.006,gilt,Vector3.BACK)
	g.mount(parent,"Tarsus",shell)


func foot(parent: Node3D, sole: float, heel: float) -> void:
	var g := Meshwork.new()
	# Horizontal rings keep the tread flat. Its rear rim supports the roll onto the heel.
	var pad := Vector3(-.033,-sole,0)
	g.loft([[pad,.112,heel-pad.x,void_], [pad+Vector3.UP*.023,.123,heel-pad.x,night],
		[pad+Vector3.UP*.045,.126,.162,slate], [pad+Vector3.UP*.068,.110,.148,night]],Vector3.BACK,24,.55)
	g.loft([[Vector3(0,-.034,0),.106,.098,night], [Vector3(0,.022,0),.101,.092,slate],
		[Vector3(0,.055,0),.094,.086,gold], [Vector3(0,.065,0),.091,.084,gilt]],Vector3.BACK,16,.8)
	g.loft([[Vector3(.131,-.047,0),.054,.043,void_], [Vector3(.059,-.034,0),.109,.068,night],
		[Vector3(-.068,-.040,0),.127,.061,slate], [Vector3(-.160,-.054,0),.103,.040,night]],Vector3.BACK,16,.69)
	g.loft([[Vector3(.078,.011,0),.057,.037,shade], [Vector3(.003,.010,0),.108,.046,pearl],
		[Vector3(-.092,-.003,0),.112,.044,porcelain], [Vector3(-.160,-.026,0),.095,.025,gold]],Vector3.BACK,16,.8)
	for i in 3:
		var w := (i-1)*.082
		var reach := .047 if i == 1 else .0
		g.loft([[Vector3(-.107,-.046,w*.86),.032,.031,shade], [Vector3(-.182,-.060,w),.035,.037,porcelain],
			[Vector3(-.229-reach*.5,-.080,w*1.14),.026,.029,pearl],
			[Vector3(-.263-reach,-.122,w*1.26),.003,.008,gold]],Vector3.BACK,12,.75)
	g.mount(parent,"GroundTalons",shell)

extends RefCounted

enum TownGrip { TRAILING, RAISED }
enum Locomotion { RUN, HOVER }

# Each slot lists the HUD label followed by the choices in Wardrobe.VARIANTS order.
const SHENYUE_FITTINGS := {
	"outfit": ["上衣", "炭黑风衣", "暮紫长衣"],
	"weapon": ["武器", "青纹长剑", "双线阔剑"],
	"collar": ["领饰", "青晶吊坠", "靛紫围巾"],
	"hair": ["发型", "斜刘海", "露额短发"],
	"pants": ["裤装", "修身长裤", "战术长裤"],
	"boots": ["鞋靴", "分段黑靴", "靛紫轻靴"],
}
const LING_FITTINGS := {
	"outfit": ["上衣", "藏青学院制服", "雪白礼仪制服"],
	"weapon": ["武器", "银紫突刺刃", "翠光双锋刃"],
	"collar": ["领饰", "紫藤条纹领带", "薄荷蝴蝶结"],
	"hair": ["发型", "银雪齐刘海", "冰蓝偏分发"],
	"pants": ["下装", "月白格纹裙", "暮紫百褶裙"],
	"boots": ["鞋靴", "黑色学院鞋", "紫夜长靴"],
}
const LILIM_FITTINGS := {
	"outfit": ["上衣", "白羽宽袖战衣", "星夜燕尾战衣"],
	"weapon": ["武器", "苍蓝锋枪", "白翼晶枪"],
	"collar": ["领饰", "暮蓝围领", "晶心蝶结"],
	"hair": ["发型", "绯羽长发", "蓝晶高马尾"],
	"pants": ["下装", "暗影运动短裤", "星纹护膝裤"],
	"boots": ["鞋靴", "白瓷护踝靴", "绯晶高筒靴"],
}
# Running orientation: yaw around +Y in radians, then tilt around local +Z in degrees.
const RUN_BLADE := {"yaw": 0.56, "tilt_deg": 197.0}
# Keep the long counterweight outside the trailing hair and below the shoulder.
const RUN_POLE := {"yaw": 0.20, "tilt_deg": 168.0}
const ACTORS := [
	{"name": "神月", "model": preload("res://hero/swordsman.glb"), "fittings": SHENYUE_FITTINGS,
		"town_grip": TownGrip.TRAILING, "run_grip": RUN_BLADE, "locomotion": Locomotion.RUN},
	{"name": "LING", "model": preload("res://hero/ling.glb"), "fittings": LING_FITTINGS,
		"town_grip": TownGrip.RAISED, "run_grip": RUN_BLADE, "locomotion": Locomotion.RUN},
	{"name": "莉莉姆", "model": preload("res://hero/lilim.glb"), "fittings": LILIM_FITTINGS,
		"town_grip": TownGrip.TRAILING, "run_grip": RUN_POLE, "locomotion": Locomotion.HOVER},
]

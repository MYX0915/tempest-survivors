extends RefCounted

const Build = preload("res://game/run_build.gd")

const MAUD := &"maud"
const NYSSA := &"nyssa"
const KANE := &"kane"
const ROLAND := &"roland"
const AISHA := &"aisha"
const VEYL := &"veyl"
const GARETH := &"gareth"
const HOLY_ARMOR := preload("res://assets/actors/gareth-holy.svg")
const SKINS := {
	&"holy_armor": [GARETH, "圣铠", HOLY_ARMOR, &""],
	&"verdigris": [MAUD, "林地行衣", preload("res://assets/actors/maud-verdigris.svg"), &"win_woods"],
	&"tide_deep": [NYSSA, "深潮祭衣", preload("res://assets/actors/nyssa-deep.svg"), &"evo_water"],
	&"storm_silver": [ROLAND, "银雷战甲", preload("res://assets/actors/roland-storm.svg"), &"boss_storm_dragon"],
	&"ashes": [KANE, "余烬长衣", preload("res://assets/actors/kane-ash.svg"), &"boss_scorch_demon"],
	&"true_gold": [MAUD, "真·天灾术士", preload("res://assets/actors/maud-gold.svg"), &"true_tempest"],
}
const ORDER: Array[StringName] = [MAUD, NYSSA, KANE, ROLAND, AISHA, VEYL, GARETH]

const DATA := {
	MAUD: {"name": "茉德", "title": "天灾术士", "art": preload("res://assets/actors/mage.svg"), "weapon": Build.ARCANE, "hp": 100, "speed": 1.00, "attack": 1.00, "armor": 0, "pickup": 60, "luck": 0.00, "regen": 0.0, "cdr": 0.00, "trait": "天灾持续 +15%，承受天灾伤害 −10%", "unlock": "默认解锁"},
	NYSSA: {"name": "妮莎", "title": "潮汐祭司", "art": preload("res://assets/actors/nyssa.svg"), "weapon": Build.WATER, "hp": 90, "speed": 0.95, "attack": 0.90, "armor": 0, "pickup": 70, "luck": 0.05, "regen": 0.01, "cdr": 0.05, "trait": "雨中伤害翻倍；涉水每秒额外回 2% 生命", "unlock": "累计获得 5,000 星辰粉尘"},
	KANE: {"name": "凯恩", "title": "熔岩德鲁伊", "art": preload("res://assets/actors/kane.svg"), "weapon": Build.FIRE, "hp": 130, "speed": 0.90, "attack": 1.10, "armor": 5, "pickup": 55, "luck": 0.00, "regen": 0.0, "cdr": 0.00, "trait": "免地火与岩浆；火伤 +25%；陨石火区内法伤翻倍", "unlock": "在焦热荒原累计击败 5,000 名敌人"},
	ROLAND: {"name": "罗兰", "title": "风暴骑士", "art": preload("res://assets/actors/roland.svg"), "weapon": Build.CHAIN, "hp": 110, "speed": 1.05, "attack": 1.00, "armor": 5, "pickup": 60, "luck": 0.00, "regen": 0.0, "cdr": -0.05, "trait": "雷击或雷电链有 30% 概率多连锁一名敌人", "unlock": "击败石像鬼领主或风暴巨龙"},
	AISHA: {"name": "艾莎", "title": "冰封女巫", "art": preload("res://assets/actors/aisha.svg"), "weapon": Build.ICE, "hp": 85, "speed": 1.00, "attack": 0.95, "armor": 0, "pickup": 65, "luck": 0.10, "regen": 0.0, "cdr": 0.10, "trait": "暴风雪不减速；15% 概率冻结攻击者 1 秒", "unlock": "在北境冰原生存至 15:00"},
	VEYL: {"name": "薇尔", "title": "暗影刺客", "art": preload("res://assets/actors/veyl.svg"), "weapon": Build.CURSE, "hp": 80, "speed": 1.20, "attack": 1.15, "armor": 0, "pickup": 55, "luck": 0.20, "regen": 0.0, "cdr": 0.00, "trait": "移动留爆炸残影；Shift / RB 位移；幸运 +20%", "unlock": "击败瘟疫女巫，或不使用血瓶通关"},
	GARETH: {"name": "加雷斯", "title": "圣武将军", "art": preload("res://assets/actors/gareth.svg"), "weapon": Build.HOLY, "hp": 150, "speed": 0.85, "attack": 0.90, "armor": 10, "pickup": 60, "luck": 0.00, "regen": 0.005, "cdr": 0.00, "trait": "生命低于 30% 时释放圣光爆炸，冷却 30 秒", "unlock": "累计使用复活十字架复活 5 次"},
}

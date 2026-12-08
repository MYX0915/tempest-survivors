extends RefCounted

const Biomes = preload("res://game/biomes.gd")
const Characters = preload("res://game/characters.gd")
const Meta = preload("res://game/meta_progression.gd")
const Storm = preload("res://game/storm.gd")
const CATEGORIES := ["击杀", "天灾", "通关", "收集", "难度", "隐藏"]
# id, title, description, reward, statistic key, threshold
const COMPLETION := &"true_tempest"
const BOSS_NAMES := {
	&"gargoyle_lord": "石像鬼领主", &"scorch_demon": "荒原炎魔", &"snow_maiden": "北境雪女",
	&"earth_colossus": "地震巨像", &"storm_dragon": "风暴巨龙", &"plague_witch": "瘟疫女巫", &"wild_wrath": "荒野之怒",
}
const INTRO_KILLS := [
	[&"skeleton", "骨屑飞扬", "骷髅兵", 250], [&"goblin", "驱逐绿潮", "哥布林", 200],
	[&"bat", "洞窟猎手", "暗影蝙蝠", 150], [&"werewolf", "月下狩猎", "狼人", 75],
	[&"cultist", "驱散密会", "邪教徒", 100], [&"gargoyle", "折翼", "石像鬼", 40],
	[&"troll", "巨人脚印", "巨魔", 15],
]
const BUILD = preload("res://game/run_build.gd")
const FIXED := [
	[
		[&"first_blood", "第一滴血", "单局击败第 1 名敌人", 10, "max.kills", 1],
		[&"novice", "初出茅庐", "累计击败 100 名敌人", 10, "total.kills", 100],
		[&"five_hundred", "百人斩", "单局击败 500 名敌人", 20, "max.kills", 500],
		[&"fifteen_hundred", "千人斩", "单局击败 1,500 名敌人", 30, "max.kills", 1500],
		[&"skeleton", "骷髅清理工", "累计击败 5,000 名骷髅兵", 20, "total.mob.skeleton", 5000],
		[&"goblin", "哥布林猎人", "累计击败 3,000 名哥布林", 20, "total.mob.goblin", 3000],
		[&"bat", "蝙蝠终结者", "累计击败 1,000 只暗影蝙蝠", 20, "total.mob.bat", 1000],
		[&"wolf", "狼王讨伐", "累计击败 500 名狼人", 30, "total.mob.werewolf", 500],
		[&"cultist", "异端审判", "累计击败 800 名邪教徒", 30, "total.mob.cultist", 800],
		[&"gargoyle", "石像粉碎者", "累计击败 200 只石像鬼", 30, "total.mob.gargoyle", 200],
		[&"troll", "屠夫", "累计击败 50 只巨魔", 50, "total.mob.troll", 50],
		[&"first_boss", "BOSS 初杀", "首次击败首领", 20, "total.bosses", 1],
		[&"boss_hunter", "BOSS 猎手", "累计击败 20 名首领", 50, "total.bosses", 20],
		[&"elite_elements", "元素克星", "两秒内以三种元素伤害击败同一名精英", 30, "total.elite_elements", 1],
		[&"elite_hunt", "精英猎手", "累计击败 100 名精英敌人", 30, "total.elites", 100],
		[&"kill_burst", "屠杀机器", "任意连续 10 秒内击败 50 名敌人", 50, "max.kill_burst", 50],
	],
	[
		[&"hazard_first_hit", "天灾初体验", "首次实际承受天灾伤害", 10, "total.hazard_hits", 1],
		[&"meteor_hit", "陨石收藏家", "单局被 20 颗陨石砸中", 30, "max.meteor_hits", 20],
		[&"thunder_hit", "落雷体质", "单局被雷击 10 次", 30, "max.thunder_hits", 10],
		[&"snow", "冰天雪地", "单局在暴风雪中累计存活 180 秒", 20, "max.snow", 180],
		[&"wind_eye", "龙卷风眼", "从龙卷风中成功挣脱", 20, "total.escapes", 1],
		[&"lava", "熔岩漫步", "连续在熔岩区存活 10 秒", 20, "max.lava", 10],
		[&"acid", "酸雨沐浴", "连续在酸雨中存活 20 秒", 20, "max.rain", 20],
		[&"flood", "洪水逃生", "在一次涨潮或洪水中存活 30 秒", 20, "max.flood", 30],
		[&"hazard_hunter", "天灾杀手", "单局用天灾击败 200 名敌人", 50, "max.hazard", 200],
		[&"hazard_master", "天灾大师", "累计用天灾击败 5,000 名敌人", 50, "total.hazard", 5000],
		[&"guide", "引导者", "单局成功偏移天灾落点 10 次", 30, "max.guides", 10],
		[&"altar", "祭坛献祭者", "累计使用荒野祭坛 20 次", 20, "total.altars", 20],
		[&"combo_first", "Combo 初学者", "首次触发天象联动", 20, "max.combos", 1],
		[&"hazard_survivor", "天灾幸存者", "单局遭遇全部 8 种天灾的实际伤害或控制并存活", 50, "max.hazard_contacts", 8],
		[&"hazard_thousand", "天灾专精", "累计用天灾击败 1,000 名敌人", 30, "total.hazard", 1000],
		[&"combo_three", "天象交汇", "单局触发 3 种不同天象联动", 30, "max.combos", 3],
		[&"combo_all", "Combo 大师", "单局内触发全部 8 种天象联动", 50, "max.combos", 8],
	],
	[
		[&"first_win", "首次通关", "成功通关任意地图", 30, "total.wins", 1],
		[&"all_maps_win", "全地图征服", "通关全部 4 张地图", 50, "collection.won_maps", 4],
		[&"all_hero_wins", "七星远征", "分别使用全部 7 名角色通关", 50, "collection.won_heroes", 7],
		[&"abyss_25", "深渊存活", "深渊模式达到 25:00", 50, "max.abyss_seconds", 1500],
	],
	[
		[&"all_chars", "全员集合", "解锁全部 7 名角色", 50, "collection.characters", 7],
		[&"first_evolution", "武器大师", "完成任意一种武器进化", 20, "collection.evolutions", 1],
		[&"all_evolution", "进化收藏家", "跨局完成全部 8 种武器进化", 50, "collection.evolutions", 8],
		[&"all_hazards", "天灾图鉴·全", "解锁全部 8 种天灾精通", 50, "collection.hazards", 8],
		[&"rich", "富有的术士", "单局累计获得 5,000 金币\n深渊击败最终首领、活到 30:00 且击杀至少 5,000 个敌人，结算额外获得 3,000 基础金币。", 20, "max.gold", 5000],
		[&"chests", "宝箱猎人", "累计开启 100 个宝箱", 30, "total.chests", 100],
		[&"shop", "商人常客", "累计在流浪商人处成功消费 20 次", 20, "total.purchases", 20],
		[&"passive_all", "被动大师", "同一局先后获得全部 12 种被动", 30, "max.passive_kinds", 12],
		[&"skin_set", "皮肤收集者", "解锁 5 个额外角色外观", 30, "collection.skins", 5],
		[&"all_maps_open", "封印地巡礼", "解锁全部 4 张正式地图", 20, "collection.maps", 4],
		[&"max_track", "术业有专攻", "任一永久成长分支项目升至满级", 20, "collection.max_tracks", 1],
		[&"all_bosses", "BOSS 图鉴", "击败过全部 7 名不同首领", 50, "collection.bosses", 7],
	],
	[
		[&"no_potion", "苦行僧", "全程不使用血瓶通关", 50, "max.win_no_heal", 1],
		[&"no_revival", "不死者", "本局未复活且通关", 30, "max.win_no_revive", 1],
		[&"low_level", "低等级通关", "低于 15 级通关", 50, "max.win_low_level", 1],
		[&"no_passives", "裸装通关", "不装备被动通关", 50, "max.win_no_passives", 1],
		[&"solo_weapon", "单武器通关", "只使用 1 把武器通关", 50, "max.win_solo_weapon", 1],
		[&"no_guide", "天灾禁忌", "未实际偏移任何天灾的落点并通关", 30, "max.win_no_guide", 1],
		[&"rush_win", "极速通关", "极速试炼中在 15:00 前击败最终首领", 50, "max.win_rush", 1],
		[&"no_altar_win", "不借神力", "不使用荒野祭坛通关", 30, "max.win_no_altar", 1],
		[&"no_trade_win", "空手贸易", "不购买任何商品通关", 30, "max.win_no_trade", 1],
		[&"no_damage_win", "毫发无伤", "不损失任何生命通关", 50, "max.win_no_damage", 1],
		[&"no_hazard_win", "踏风而行", "未受到天灾伤害通关", 50, "max.win_no_hazard", 1],
		[&"abyss_win", "深渊终点", "完成一次 30 分钟深渊通关", 50, "max.win_abyss", 1],
		[&"daily_win", "每日试炼者", "完成一次每日挑战通关", 30, "max.win_daily", 1],
		[&"elite_free_win", "只问荒野", "不击杀精英敌人通关", 50, "max.win_no_elite", 1],
		[COMPLETION, "真·天灾术士", "解锁其余 119 项成就", 100, "collection.completion", 119],
	],
	[
		[&"corner", "井底之蛙", "在出生区角落原地停留 60 秒", 10, "max.corner", 60],
		[&"camp", "篝火晚会", "在篝火旁连续站满 30 秒", 10, "max.camp", 30],
		[&"rain_walk", "雨夜漫步", "在细雨或酸雨中连续移动 60 秒，不施放法术", 20, "max.rain_walk", 60],
		[&"feed_bat", "喂蝙蝠", "连续被蝙蝠打伤 10 次；其他受伤、反击蝙蝠或复活会中断", 10, "max.feed_bat", 10],
		[&"troll_friend", "巨魔朋友", "同一只未被你攻击的巨魔持续跟随 30 秒", 30, "max.troll_friend", 30],
		[&"witch_cat", "女巫的猫", "在瘟疫女巫战中找到隐藏的黑猫", 50, "total.witch_cat", 1],
		[&"dragon_scale", "龙鳞", "累计从风暴巨龙背后击中它 50 次", 30, "total.dragon_back", 50],
		[&"coupon", "祭坛通行证", "用商人出售的使用券完成献祭", 10, "total.coupon", 1],
		[&"stop_rain", "雨过天晴", "用气象罗盘终止生效的酸雨", 10, "total.stop_rain", 1],
		[&"start_rain", "唤雨者", "用气象罗盘从无雨状态开启酸雨", 10, "total.start_rain", 1],
		[&"magnet_far", "隔山取珠", "磁力花吸回一颗原本相距至少 12 米的经验宝石", 20, "total.magnet_far", 1],
		[&"one_hp", "一线生机", "只剩 1 点生命时连续存活 10 秒", 30, "max.one_hp", 10],
		[&"three_altars", "三次献祭", "同一局用尽祭坛的三次额度", 20, "max.altars", 3],
		[&"tickets_two", "有备而来", "同一局同时持有两张荒野祭坛使用券", 20, "max.tickets", 2],
		[&"idle_title", "荒野之声", "在大厅标题画面停留 5 分钟", 20, "max.title", 300],
	],
]


static func pages() -> Array:
	var result := FIXED.duplicate(true)
	for record in INTRO_KILLS:
		result[0].append([StringName("intro_" + String(record[0])), record[1], "累计击败 %d 名%s" % [record[3], record[2]], 10, "total.mob." + String(record[0]), record[3]])
	for id: StringName in BOSS_NAMES:
		result[0].append([StringName("boss_" + String(id)), BOSS_NAMES[id] + "讨伐", "击败" + BOSS_NAMES[id], 20, "seen.boss." + String(id), 1])
	for id: StringName in BUILD.WEAPONS:
		var title: String = BUILD.WEAPONS[id][0]
		result[3].append([StringName("evo_" + String(id)), title + "进化", "完成" + title + "的进化", 10, "seen.evolution." + String(id), 1])
	for map: StringName in Biomes.ORDER:
		var name: String = Biomes.DATA[map]["name"]
		result[2].append([StringName("win_" + String(map)), name + " · 征服者", "通关" + name, 30, "seen.map." + String(map), 1])
	for id: StringName in Characters.ORDER:
		var name: String = Characters.DATA[id]["name"]
		var title: String = {Characters.NYSSA: "妮莎的潮汐", Characters.KANE: "凯恩的灰烬"}.get(id, name + "的传说")
		result[2].append([StringName("hero_" + String(id)), title, "使用" + name + "通关", 30, "seen.hero." + String(id), 1])
	for kind: StringName in Meta.CODEX:
		result[1].append([StringName("master_" + String(kind)), Storm.NAMES[kind] + "精通", "用该天灾累计击败 100 名敌人", 20, "hazard." + String(kind), 100])
	return result


static var _ids: Array[String] = []


static func ids() -> Array[String]:
	if _ids.is_empty():
		for page in pages():
			for entry in page:
				_ids.append(String(entry[0]))
		_ids.make_read_only()
	return _ids


static func total() -> int:
	return ids().size()

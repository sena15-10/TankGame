class_name RideTuning
extends RefCounted
## スペシャルモードで、自分の戦車の性能を決めるときの決まり（仕様書 4-7）。
## 性能ごとに「選べる値」を小さい順（遅い → 速い）に並べておき、選んだ値を「段」（0 から）で表す。
## ・選べる値には、どの色の値も入っている。いちばん上の段は、ゲームに出る戦車のいちばん高い値
## ・上限は、いま使える色の値と、ふつうの自機の値のうち、いちばん高い所まで。新しい色が使えると開いていく
##   例: 9面をクリアして黄緑が使えると、跳ね返り 2 回が開く
## ・変えていない性能は、色のデータの値をそのまま使う（マス/秒 に直すときの小さなずれで、もとの強さが変わらないように）

enum Stat { MOVE, BULLET_SPEED, RAPID, BULLETS, BOUNCES, MINES, FAN, AIM_LINE }

## 前に決めた性能と、敵の強さを残しておくファイル。
const DEFAULT_PATH: String = "user://special.cfg"
const SAVE_SECTION: String = "ride"
const LABELS: Dictionary[Stat, String] = {
	Stat.MOVE: "移動", Stat.BULLET_SPEED: "弾の速さ", Stat.RAPID: "連射", Stat.BULLETS: "弾の数",
	Stat.BOUNCES: "跳ね返り", Stat.MINES: "地雷", Stat.FAN: "撃つ向き", Stat.AIM_LINE: "エイム線",
}
const UNITS: Dictionary[Stat, String] = {
	Stat.MOVE: "マス/秒", Stat.BULLET_SPEED: "マス/秒", Stat.RAPID: "秒に1発", Stat.BULLETS: "発",
	Stat.BOUNCES: "回", Stat.MINES: "個", Stat.FAN: "方向", Stat.AIM_LINE: "",
}
## 選べる値。移動と弾の速さはマス/秒、連射は次の弾までの秒（右ほど強いので、だんだん小さくなる）。
## 移動を 0 にしないのは、壁の向こうの敵を倒せなくなるため。地雷を 0 にしないのは、自機が赤い壁で囲まれた面で
## 出られなくなるため。エイム線は 0 = ふつう、1 = 跳ね返りの先まで。
const VALUES: Dictionary[Stat, Array] = {
	Stat.MOVE: [1.5, 1.8, 2.1, 2.4, 2.7, 3.0, 3.3, 3.6, 3.9, 4.2, 4.5],
	Stat.BULLET_SPEED: [4.8, 5.0, 5.3, 6.0, 7.2, 8.5, 10.0, 11.0],
	Stat.RAPID: [2.0, 1.5, 1.0, 0.7, 0.5, 0.4, 0.3, 0.25, 0.22, 0.2],
	Stat.BULLETS: [1, 2, 3, 4, 5, 6],
	Stat.BOUNCES: [0, 1, 2],
	Stat.MINES: [1, 2, 3, 4],
	Stat.FAN: [1, 3],
	Stat.AIM_LINE: [0, 1],
}
const PROPERTIES: Dictionary[Stat, StringName] = {
	Stat.MOVE: &"move_speed", Stat.BULLET_SPEED: &"bullet_speed", Stat.RAPID: &"fire_interval",
	Stat.BULLETS: &"max_bullets", Stat.BOUNCES: &"max_bounces", Stat.MINES: &"max_mines", Stat.FAN: &"fan_shots",
}
## 弾の速さの説明に使う、敵までの距離（マス）。
const EXAMPLE_TILES: int = 10
const AIM_LINE_TEXTS: Array[String] = ["ふつう", "跳ね返りまで"]
const LOCKED_FORMAT: String = "この先は、%sが使えると開きます（%sをクリア）"
const FAN_RAISED_TEXT: String = "3方向に撃つには弾が3発いるので、弾の数を3発にしました"
const FAN_DROPPED_TEXT: String = "弾が3発より少ないので、撃つ向きを1方向にもどしました"


## type の色の、もとの段（Stat の順）。
static func base_levels(type: String) -> Array[int]:
	return _levels_of(RideTank.make_stats(type), RideTank.has_smart_aim(type))


static func _levels_of(stats: TankStats, smart_aim: bool) -> Array[int]:
	var levels: Array[int] = []
	for stat: Stat in VALUES:
		if stat == Stat.AIM_LINE:
			levels.append(int(smart_aim))
			continue
		var value: float = float(stats.get(PROPERTIES[stat]))
		if stat == Stat.MOVE or stat == Stat.BULLET_SPEED:
			value /= float(Constants.TILE_SIZE)
		var nearest: int = 0
		for level: int in VALUES[stat].size():
			if absf(float(VALUES[stat][level]) - value) < absf(float(VALUES[stat][nearest]) - value):
				nearest = level
		levels.append(nearest)
	return levels


## いま選べる、いちばん上の段（Stat の順）。
static func caps(unlocks: StageMakerUnlocks) -> Array[int]:
	var highest: Array[int] = _levels_of(RideTank.PLAYER_STATS, false)
	for type: String in RideTank.ridable_types(unlocks):
		var levels: Array[int] = base_levels(type)
		for index: int in highest.size():
			highest[index] = maxi(highest[index], levels[index])
	return highest


## いまの上限の先を開く色と条件の字。もう全部開いていれば空。
static func locked_text(stat: Stat, unlocks: StageMakerUnlocks, cap: int) -> String:
	var locked: Dictionary[String, int] = unlocks.locked_colors()
	for type: String in Constants.ENEMY_ORDER:
		if locked.has(type) and RideTank.can_ride(type) and base_levels(type)[stat] > cap:
			return LOCKED_FORMAT % [Constants.ENEMY_LABELS[type], StageMakerUnlocks.unlock_text(locked[type])]
	return ""


## levels の stat を level にする（0 〜 cap で止める）。いっしょに変わった性能があれば、その説明を返す。
## 3方向は1回に3発使うので、弾が3発ないと1回も撃てない。そうならないように、もう片方を合わせる。
static func change(levels: Array[int], stat: Stat, level: int, cap: int) -> String:
	levels[stat] = clampi(level, 0, cap)
	if int(VALUES[Stat.FAN][levels[Stat.FAN]]) <= int(VALUES[Stat.BULLETS][levels[Stat.BULLETS]]):
		return ""
	if stat == Stat.BULLETS:
		levels[Stat.FAN] = 0
		return FAN_DROPPED_TEXT
	levels[Stat.BULLETS] = VALUES[Stat.BULLETS].find(VALUES[Stat.FAN][levels[Stat.FAN]])
	return FAN_RAISED_TEXT


## type の色の性能を、levels の段に変えたもの。levels が空なら、色の性能のまま。
static func make_stats(type: String, levels: Array[int]) -> TankStats:
	var stats: TankStats = RideTank.make_stats(type)
	if levels.size() != VALUES.size():
		return stats
	var base: Array[int] = base_levels(type)
	if levels == base:
		return stats
	stats = stats.duplicate() as TankStats
	for stat: Stat in PROPERTIES:
		if levels[stat] == base[stat]:
			continue
		var value: Variant = VALUES[stat][levels[stat]]
		if stat == Stat.MOVE or stat == Stat.BULLET_SPEED:
			value = float(value) * float(Constants.TILE_SIZE)
		stats.set(PROPERTIES[stat], value)
	return stats


## 跳ね返りの先まで見えるエイム線を出すか。
static func has_smart_aim(type: String, levels: Array[int]) -> bool:
	return RideTank.has_smart_aim(type) if levels.size() != VALUES.size() else levels[Stat.AIM_LINE] > 0


## 画面に出す値の字（例: "3.9"・"0.25"・"跳ね返りまで"）。単位は UNITS。
static func value_text(stat: Stat, level: int) -> String:
	if stat == Stat.AIM_LINE:
		return AIM_LINE_TEXTS[level]
	if stat == Stat.MOVE or stat == Stat.BULLET_SPEED or stat == Stat.RAPID:
		return String.num(float(VALUES[stat][level]), 2)
	return str(VALUES[stat][level])


## いまの段だとどうなるかを、遊びの言葉で書いた説明（数だけでは、強さが想像しにくいため）。
static func describe(stat: Stat, level: int) -> String:
	var value: float = float(VALUES[stat][level])
	match stat:
		Stat.MOVE:
			return "ステージの端から端まで、約 %.1f 秒で走れます" % (float(Constants.STAGE_COLS) / value)
		Stat.BULLET_SPEED:
			return "%d マス先の敵に、約 %.1f 秒でとどきます" % [EXAMPLE_TILES, float(EXAMPLE_TILES) / value]
		Stat.RAPID:
			return "1発撃つと、%s 秒で次の弾が撃てます" % value_text(stat, level)
		Stat.BULLETS:
			return "画面に同時に %d 発まで出せます" % roundi(value)
		Stat.BOUNCES:
			return "壁に当たると消えます" if level == 0 else "壁で %d 回まで跳ね返ります（自分にも当たります）" % level
		Stat.MINES:
			return "同時に %d 個まで置けます" % roundi(value)
		Stat.FAN:
			return "砲台の向きへ、まっすぐ撃ちます" if level == 0 else "正面と左右へ、3発を同時に撃ちます"
	return "カーソルまでの線が出ます" if level == 0 else "弾の通り道が、跳ね返りの先まで見えます"


## type の色で前に決めた段。まだ決めていないか、ファイルがおかしければ、色のもとの段。上限をこえた所は、上限にする。
static func read(path: String, type: String, highest: Array[int]) -> Array[int]:
	var levels: Array[int] = base_levels(type)
	var config: ConfigFile = ConfigFile.new()
	if config.load(path) != OK:
		return levels
	var saved: Variant = config.get_value(SAVE_SECTION, type, [])
	if not saved is Array or (saved as Array).size() != levels.size():
		return levels
	for stat: Stat in VALUES:
		if not (saved as Array)[stat] is int:
			return base_levels(type)
		levels[stat] = clampi((saved as Array)[stat] as int, 0, highest[stat])
	# ファイルを手で書きかえても、撃てない戦車（弾 1 発で 3 方向）にならないように。
	change(levels, Stat.FAN, levels[Stat.FAN], highest[Stat.FAN])
	return levels


static func write(path: String, type: String, levels: Array[int]) -> Error:
	var config: ConfigFile = ConfigFile.new()
	config.load(path)
	config.set_value(SAVE_SECTION, type, levels)
	return config.save(path)

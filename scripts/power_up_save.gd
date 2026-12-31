class_name PowerUpSave
extends RefCounted
## 「強化あり」のセーブ（仕様書 4-8）。難易度ごとに、いちばん先まで着いたゲームの、面・パーツ・くじのもとを残す。
## 「強化なし」のセーブ（SaveData）とは別のファイルにして、本編のつづきやステージメイクの解放に混ざらないようにする。
## ・いちばん先まで着いたゲームだけを残す。あとから始めたゲームが途中で終わっても、前のつづきは消えない
##   （例: 40面まで進んだあと、新しく始めて3面で終わっても、「ロード」は40面から）
## ・くじのもとも残すので、ロードし直しても同じ候補が出る

## 難易度1つぶんの記録。
class Slot:
	extends RefCounted
	## 着いた面（1 なら、まだつづきがない）。強化ありの「何面まで」の記録でもある。
	var stage: int = GameStart.FIRST_STAGE
	## 前の面をクリアしたあと、カードを選ぶ前か。ロードすると、選ぶ画面から始める。
	var choosing: bool = false
	var run_seed: int = 0
	var levels: Dictionary[StringName, int] = {}
	## イージスバリアの残り。
	var barrier_left: int = 0
	var extras: Array[StringName] = []
	## 最後の面をクリアしたことがあるか（どのゲームでも）。
	var cleared_all: bool = false

	func can_continue() -> bool:
		return stage > GameStart.FIRST_STAGE


const PATH_FORMAT: String = "%s_power_up.%s"
const KEY_STAGE: String = "stage"
const KEY_CHOOSING: String = "choosing"
const KEY_SEED: String = "seed"
const KEY_LEVELS: String = "levels"
const KEY_BARRIER: String = "barrier"
const KEY_EXTRAS: String = "extras"
const KEY_CLEARED_ALL: String = "cleared_all"

var _path: String = ""


## main_save_path は、本編のセーブのファイル。そのとなりに置く（確認用シーンが本編のセーブを別のファイルにすれば、
## こちらも本物を書きかえない）。
func _init(main_save_path: String) -> void:
	_path = path_for(main_save_path)


static func path_for(main_save_path: String) -> String:
	return PATH_FORMAT % [main_save_path.get_basename(), main_save_path.get_extension()]


## 難易度 level の記録。ファイルが無い・壊れている・知らないパーツが書いてあるときは、その分を無いものとみなす。
func read(level: Difficulty.Level) -> Slot:
	var slot: Slot = Slot.new()
	var file: ConfigFile = ConfigFile.new()
	if file.load(_path) != OK:
		return slot
	var section: String = Difficulty.KEYS[level]
	slot.stage = maxi(_int(file.get_value(section, KEY_STAGE, 0)), GameStart.FIRST_STAGE)
	slot.choosing = _bool(file.get_value(section, KEY_CHOOSING, false))
	slot.run_seed = _int(file.get_value(section, KEY_SEED, 0))
	slot.cleared_all = _bool(file.get_value(section, KEY_CLEARED_ALL, false))
	var levels: Variant = file.get_value(section, KEY_LEVELS, {})
	if levels is Dictionary:
		for key: Variant in levels:
			var id: StringName = StringName(str(key))
			var part_level: int = _int(levels[key])
			if PowerUps.PARTS.has(id) and part_level > 0:
				slot.levels[id] = mini(part_level, PowerUps.PARTS[id].max_level())
	if slot.levels.has(PowerUps.AEGIS_BARRIER):
		slot.barrier_left = clampi(_int(file.get_value(section, KEY_BARRIER, 0)), 0, PowerUps.BARRIER_COUNT)
	var extras: Variant = file.get_value(section, KEY_EXTRAS, [])
	if extras is Array:
		for value: Variant in extras:
			var id: StringName = StringName(str(value))
			if PowerUps.EXTRAS.has(id) and not slot.extras.has(id):
				slot.extras.append(id)
	return slot


## 進んだところを残す。前の記録より先か、同じゲームのつづきのときだけ書く。
func record(level: Difficulty.Level, slot: Slot) -> Error:
	var old: Slot = read(level)
	if slot.stage < old.stage or (slot.stage == old.stage and slot.run_seed != old.run_seed):
		return OK
	slot.cleared_all = old.cleared_all
	return _write(level, slot)


## 最後の面をクリアしたことを残す。
func record_all_clear(level: Difficulty.Level) -> Error:
	var slot: Slot = read(level)
	slot.cleared_all = true
	return _write(level, slot)


func _write(level: Difficulty.Level, slot: Slot) -> Error:
	var file: ConfigFile = ConfigFile.new()
	# ほかの難易度の記録を消さないよう、いまの中身に書き足す（ファイルが無ければ、空から始まる）。
	file.load(_path)
	var section: String = Difficulty.KEYS[level]
	file.set_value(section, KEY_STAGE, slot.stage)
	file.set_value(section, KEY_CHOOSING, slot.choosing)
	file.set_value(section, KEY_SEED, slot.run_seed)
	var levels: Dictionary = {}
	for id: StringName in slot.levels:
		levels[String(id)] = slot.levels[id]
	file.set_value(section, KEY_LEVELS, levels)
	file.set_value(section, KEY_BARRIER, slot.barrier_left)
	file.set_value(section, KEY_EXTRAS, slot.extras.map(func(id: StringName) -> String: return String(id)))
	file.set_value(section, KEY_CLEARED_ALL, slot.cleared_all)
	return file.save(_path)


static func _int(value: Variant) -> int:
	return int(value) if value is int or value is float else 0


static func _bool(value: Variant) -> bool:
	return value is bool and value

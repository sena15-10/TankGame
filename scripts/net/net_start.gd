class_name NetStart
extends RefCounted
## Wi-Fi の2人で、これから始める面の決まり（仕様書 8-1）。ホストが決めて送り、参加する側は、これと自分のファイルから
## 同じ面を作る。面の中身そのものは送らず、しるし（checksum）で「同じ面になったか」を確かめる。
## 例: 本編・12 面・ふつう・残機 2・倒した敵のマス [(5, 3)] → 参加する側も、その敵のいない 12 面を作る。

## 送る数の並び: コース・面の番号・難易度・残機・ミスのやり直しか（1 か 0）。
const RULE_COUNT: int = 5

var session: int = 0
var course: RunRecord.Course = RunRecord.Course.MAIN
var stage_number: int = GameStart.FIRST_STAGE
var difficulty: Difficulty.Level = Difficulty.DEFAULT_LEVEL
var lives: int = Lives.START_COUNT
## ミスのやり直しか。このときだけ、defeated_cells の敵を置かない。
var is_retry: bool = false
var defeated_cells: Array[Vector2i] = []
var checksum: String = ""


func pack_rules() -> PackedInt32Array:
	return PackedInt32Array([course, stage_number, difficulty, lives, 1 if is_retry else 0])


func pack_cells() -> PackedInt32Array:
	var values: PackedInt32Array = PackedInt32Array()
	for cell: Vector2i in defeated_cells:
		values.append_array(PackedInt32Array([cell.x, cell.y]))
	return values


## 届いた数から作る。このゲームで遊べない値（ない面・ない難易度・壁の外のマスなど）が入っていれば null。
static func unpack(new_session: int, rules: PackedInt32Array, cells: PackedInt32Array, sum: String) -> NetStart:
	if rules.size() != RULE_COUNT or cells.size() % 2 != 0 or cells.size() > CoopEnemies.MAX_ENEMIES * 2:
		return null
	if not RunRecord.Course.values().has(rules[0]) or not Difficulty.KEYS.has(rules[2]):
		return null
	var start: NetStart = NetStart.new()
	start.session = new_session
	start.course = rules[0] as RunRecord.Course
	start.stage_number = rules[1]
	start.difficulty = rules[2] as Difficulty.Level
	start.lives = rules[3]
	start.is_retry = rules[4] == 1
	start.checksum = sum
	if (start.stage_number < GameStart.FIRST_STAGE
			or start.stage_number > CourseStages.count_stages(start.course)
			or start.lives < 1 or start.lives > Lives.MAX_COUNT):
		return null
	var stage_rect: Rect2i = Rect2i(0, 0, Constants.STAGE_COLS, Constants.STAGE_ROWS)
	for index: int in range(0, cells.size(), 2):
		var cell: Vector2i = Vector2i(cells[index], cells[index + 1])
		if not stage_rect.has_point(cell):
			return null
		start.defeated_cells.append(cell)
	return start


## 作った面のしるし。壁・自機・敵のどれか1つでもちがえば、別の文字になる。敵の性能も入れるのは、
## 面が同じでも、性能がちがう版どうしだと、見えている弾の数や速さが合わなくなるため。
static func make_checksum(data: StageData, level: Difficulty.Level, difficulty_data: Difficulty) -> String:
	return var_to_str([data.stage_number, data.floor_area, data.wall_cells, data.breakable_cells, data.hole_cells,
			data.player_cell, data.player_starts, data.enemy_types, data.enemy_cells,
			difficulty_data.get_aim_fire_rate_scale(level), difficulty_data.get_stat_overrides(level)]).md5_text()

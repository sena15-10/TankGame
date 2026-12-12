extends Node2D
## 「倒した敵は、ミスしたあとも倒れたまま」の確認用（仕様書 4-2）。本編（scenes/main.tscn）を、そのまま中で動かす。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す（4 倍の早送りで 20 秒ほど）:
## ・外し方: StageData.remove_enemies_at が、同じ番号どうしの種類と位置をいっしょに外す
## ・倒した敵は戻らない: 4面で茶を開始マスから動かして倒してからミスすると、やり直しは灰だけ
##   （開始表示・「敵 N」・位置）
## ・MISS の間の敵は戻る: 自機より後に倒れた敵は、やり直すと出てくる（敵が0台にならない）
## ・ゲームオーバーのあと: リザルトの「やり直す」で始まる面には、すべての敵がそろう
## ・次の面: クリアして進んだ面には、すべての敵がそろい、倒した敵の記録も空になる
## ・曲: 9面では黄緑の層が鳴り、黄緑を倒してからミスすると、やり直しでは黄緑の層が鳴らない（残っている敵で層を決める。仕様書 11-1）
## 調べ終わると、4面からふつうの速さで遊べる。
## [J] 敵を1台倒す ・ [K] 敵を全部倒す ・ [M] 自機を撃破する

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 倒した敵を引き継ぐのを確かめる面（茶2・灰3）。茶を倒すと、開始表示の列から茶が消える。
const CARRY_STAGE: int = 4
## 曲を確かめる面（黄緑1・灰3）。黄緑を倒すと、残りは灰3台なので、ベース曲の層だけ（ベースの層も鳴る）になる。
const BGM_STAGE: int = 9
const LIME_SCENE_PATH: String = "res://scenes/enemy_lime.tscn"
## 本編（scripts/game.gd）が画面に出す文字。
const STAGE_TEXT: String = "STAGE %d"
const MISS_TEXT: String = "MISS"
const CLEAR_TEXT: String = "CLEAR"
const GAME_OVER_TEXT: String = "GAME OVER"
## 画面上部の表示（例: "STAGE 4    残機 3    敵 5    地雷 2"）から数字を読むときの見出し。
const STATUS_LIVES_KEY: String = "残機"
const STATUS_ENEMIES_KEY: String = "敵"
## 自動の確認の間だけ、時間を早送りする倍率（開始表示やミス表示を待つ時間を短くするため）。
const AUTO_TIME_SCALE: float = 4.0
## 表示が切りかわるのを待つ上限（ゲームの中の秒）。いちばん長い待ちは、ミス表示 1.5 秒＋開始表示 2 秒。
const WAIT_TIMEOUT: float = 6.0
## 撃破してから、表示が変わったかを見るまでに待つフレーム数。
const SETTLE_FRAMES: int = 2
## 「倒した敵は戻らない」で、茶を倒す前に開始マスから動かす量（px）。本編が、倒れた場所ではなく
## 開始マスで敵を覚えていることを確かめるため、いるマスが変わるだけ（2マス）動かす。
const MOVE_BEFORE_HIT: Vector2 = Vector2(0.0, Constants.TILE_SIZE * 2.0)
## 「外す敵なし」（すべての敵がそろうときの答えを作るのに使う）。
const NO_CELLS: Array[Vector2i] = []
const CHECK_NAMES: Array[String] = [
	"外し方", "倒した敵は戻らない", "MISSの間の敵は戻る", "ゲームオーバーのあと", "次の面", "曲",
]
## 本編の表示（CanvasLayer の 1 番）より手前に、確認の結果を出す。
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const TEXT_MARGIN: float = 8.0
## 結果の欄の行数（見出し1行と、確認6項目を1行ずつ）と、1行の高さ（px。ほかの確認用シーンと同じ）。
## 1項目を1行にするのは、横に並べると折り返して、下の行が欄からはみ出して見えなくなるため。
const PANEL_LINES: int = 7
const PANEL_LINE_HEIGHT: float = 18.0
const PANEL_HEIGHT: float = PANEL_LINE_HEIGHT * PANEL_LINES + TEXT_MARGIN
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _main: Node2D = null
var _label: RichTextLabel = null
var _auto_done: bool = false
## 確認のために書きかえる前の「何面から始めるか」。閉じるときに元へ戻す。
var _start_stage_before: int = GameStart.FIRST_STAGE
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	_start_stage_before = GameStart.stage_number
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_make_panel()
	_set_check(0, _check_remove())
	_run_auto_check()


func _exit_tree() -> void:
	# 早送りの途中で閉じても、時間の速さと「何面から始めるか」を元に戻しておく。
	Engine.time_scale = 1.0
	GameStart.stage_number = _start_stage_before


func _process(_delta: float) -> void:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("引き継ぎの確認  " + ("[J] 敵を1台倒す ・ [K] 敵を全部倒す ・ [M] 自機を撃破" if _auto_done
			else "自動で確認中（%d 倍の早送り）" % int(AUTO_TIME_SCALE)))
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	# 自動の確認の間は、手で撃破すると確認の順番がくずれるので受け付けない。
	if key_event == null or not key_event.pressed or key_event.echo or not _auto_done or not _is_playing():
		return
	match key_event.physical_keycode:
		KEY_J:
			var enemies: Array[Enemy] = _get_world().get_enemies()
			if not enemies.is_empty():
				enemies[0].take_hit()
		KEY_K:
			_destroy_enemies()
		KEY_M:
			_destroy_player()


## 1. 外し方（本編を使わない）: 指定した開始マスの敵だけが、種類と位置をそろえたまま外れること。
func _check_remove() -> bool:
	var data: StageData = _load(CARRY_STAGE)
	if data == null or data.enemy_cells.size() < 3:
		_notes[0] = "ステージファイルが読めない"
		return false
	var count: int = data.enemy_cells.size()
	# 先頭と末尾を外す（どちらの端でも、残りの番号がずれないことを見る）。
	var removed: Array[Vector2i] = [data.enemy_cells[0], data.enemy_cells[count - 1]]
	var expected_cells: Array[Vector2i] = _expected_cells(data, removed)
	var expected_text: String = _expected_text(data, removed)
	data.remove_enemies_at(removed)
	var ok: bool = data.enemy_cells == expected_cells and _expected_text(data, NO_CELLS) == expected_text
	# 空の配列や、どの敵にもないマスを渡しても、何も変わらないこと。
	var none: Array[Vector2i] = []
	var outside: Array[Vector2i] = [Vector2i(-1, -1)]
	data.remove_enemies_at(none)
	data.remove_enemies_at(outside)
	ok = ok and data.enemy_cells == expected_cells and data.enemy_types.size() == expected_cells.size()
	_notes[0] = "%d台から2台外して %d台（%s）" % [count, data.enemy_cells.size(), _expected_text(data, NO_CELLS)]
	return ok


## 本編を早送りで動かし、4面で 2〜5 を、9面で 6 を確かめる。
func _run_auto_check() -> void:
	Engine.time_scale = AUTO_TIME_SCALE
	GameStart.stage_number = CARRY_STAGE
	_start_main()
	# ミスの前に倒した敵の開始マス（2 と 3 で足していき、やり直しの敵の数の答えに使う）。
	var defeated: Array[Vector2i] = []
	_set_check(1, await _check_kept(defeated))
	_set_check(2, await _check_after_miss(defeated))
	_set_check(3, await _check_game_over())
	_set_check(4, await _check_next_stage())
	GameStart.stage_number = BGM_STAGE
	_start_main()
	_set_check(5, await _check_bgm())
	Engine.time_scale = 1.0
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("引き継ぎの確認: " + " / ".join(parts))
	# 確認が終わったら、4面からふつうの速さで遊べるようにする。
	_auto_done = true
	GameStart.stage_number = CARRY_STAGE
	_start_main()


## 2. 4面で茶を全部倒してからミスすると、やり直しは残りの敵だけが最初の位置から始まること。
## 茶は開始マスから動かしてから倒す（遊んでいるときの敵は、たいてい開始マスを離れてから倒れるため）。
## 答えの開始マスは、本編の記録や敵のいまの位置ではなく、ステージファイルから作る。
func _check_kept(defeated: Array[Vector2i]) -> bool:
	var full: StageData = _load(CARRY_STAGE)
	if not await _wait_for(_is_playing):
		_notes[1] = "面が始まらない"
		return false
	# 全部倒すと開始表示の列から消える色（最初の色。台数が全体より少ないので、全滅にはならない）。
	var target: String = full.enemy_types[0]
	for index: int in full.enemy_types.size():
		if full.enemy_types[index] == target:
			defeated.append(full.enemy_cells[index])
	var hit_count: int = 0
	for enemy: Enemy in _get_world().get_enemies():
		if enemy.scene_file_path.get_file().get_basename() == "enemy_" + target:
			enemy.position += MOVE_BEFORE_HIT
			enemy.take_hit()
			hit_count += 1
	await _settle()
	var lives_before: int = _status_number(STATUS_LIVES_KEY)
	_destroy_player()
	if not await _wait_for(_is_message.bind(STAGE_TEXT % CARRY_STAGE)):
		_notes[1] = "やり直しの開始表示が出ない"
		return false
	# 開始表示の間は World が止まっているので、残った敵は最初の位置にぴったりいる。
	var expected: Array[Vector2i] = _expected_cells(full, defeated)
	var kept: Array = _main.get("_defeated_cells") as Array
	var hint: Label = _main.get_node("Hud/StageIntro").get_node(StageIntro.HINT_NODE_NAME) as Label
	var ok: bool = (not defeated.is_empty() and hit_count == defeated.size()
			and _status_number(STATUS_ENEMIES_KEY) == expected.size()
			and _sorted(_current_cells()) == _sorted(expected) and _sorted(kept) == _sorted(defeated)
			and _intro_text() == _expected_text(full, defeated)
			and _status_number(STATUS_LIVES_KEY) == lives_before - 1
			and hint.visible and hint.text == StageHints.get_hint(CARRY_STAGE))
	_notes[1] = "%s を %d台、開始マスから動かして倒してミス → 「%s」・敵 %d" % [
			Constants.ENEMY_LABELS[target], hit_count, _intro_text(), _status_number(STATUS_ENEMIES_KEY)]
	return ok


## 3. 自機を撃破したすぐあと（同じフレームで自機より後）に倒れた敵は、やり直すと出てくること。
## 残りを全部倒してもクリアにならず、やり直しが敵0台にならないこと。
func _check_after_miss(defeated: Array[Vector2i]) -> bool:
	var full: StageData = _load(CARRY_STAGE)
	if not await _wait_for(_is_playing):
		_notes[2] = "面が始まらない"
		return false
	var enemies: Array[Enemy] = _get_world().get_enemies()
	if enemies.size() < 2:
		_notes[2] = "敵が %d台しかいない" % enemies.size()
		return false
	# 1台はミスの前に倒す（この敵は戻らない）。
	defeated.append(_cell_of(enemies[0]))
	enemies[0].take_hit()
	await _settle()
	var lives_before: int = _status_number(STATUS_LIVES_KEY)
	_destroy_player()
	_destroy_enemies()
	await _settle()
	var message: String = _message()
	var lives_after: int = _status_number(STATUS_LIVES_KEY)
	if not await _wait_for(_is_message.bind(STAGE_TEXT % CARRY_STAGE)):
		_notes[2] = "「%s」のまま、やり直しの開始表示が出ない" % message
		return false
	var expected: int = full.enemy_cells.size() - defeated.size()
	var ok: bool = (message == MISS_TEXT and lives_after == lives_before - 1 and expected > 0
			and _status_number(STATUS_ENEMIES_KEY) == expected
			and _get_world().get_enemies().size() == expected
			and _intro_text() == _expected_text(full, defeated))
	_notes[2] = "「%s」→ やり直し 敵 %d" % [message, _status_number(STATUS_ENEMIES_KEY)]
	# 敵が残っているので、開始表示のあと面が始まること。
	return await _wait_for(_is_playing) and ok


## 4. ゲームオーバーのあと、リザルトの「やり直す」で始まる面には、すべての敵がそろうこと。
func _check_game_over() -> bool:
	var full: StageData = _load(CARRY_STAGE)
	while _status_number(STATUS_LIVES_KEY) > 0:
		if not await _wait_for(_is_playing):
			_notes[3] = "面が始まらない"
			return false
		# ミスの前に1台倒しておく（記録が残っていたら、やり直したときに台数が足りなくなる）。
		var enemies: Array[Enemy] = _get_world().get_enemies()
		if enemies.size() > 1:
			enemies[0].take_hit()
		await _settle()
		_destroy_player()
		await _settle()
	if not await _wait_for(_is_message.bind(GAME_OVER_TEXT)) or not await _wait_for(_is_result_shown):
		_notes[3] = "GAME OVER のあとリザルトが出ない"
		return false
	(_main.get_node("Hud/ResultScreen") as ResultScreen).retry_selected.emit()
	if not await _wait_for(_is_message.bind(STAGE_TEXT % CARRY_STAGE)):
		_notes[3] = "「やり直す」で面が始まらない"
		return false
	var count: int = full.enemy_cells.size()
	_notes[3] = "「やり直す」→ 「%s」・敵 %d・残機 %d" % [
			_intro_text(), _status_number(STATUS_ENEMIES_KEY), _status_number(STATUS_LIVES_KEY)]
	return (_status_number(STATUS_ENEMIES_KEY) == count and _get_world().get_enemies().size() == count
			and _intro_text() == _expected_text(full, NO_CELLS)
			and _status_number(STATUS_LIVES_KEY) == Lives.START_COUNT
			and (_main.get("_defeated_cells") as Array).is_empty())


## 5. ミスで1台減らしたあとクリアして進んだ次の面には、すべての敵がそろい、倒した敵の記録も空になること。
## ミスの前に倒すのは、次の面にも同じ開始マスの敵がいる敵（4面の灰 (22,8) と5面の青 (22,8)）。
## 記録が次の面へ残っていると、その敵が置かれずに台数が足りなくなるので、NG で分かる。
## 残りを全部倒し、同じフレームで自機も撃破すると、敵が先なのでクリアになり、残機は減らないこと。
func _check_next_stage() -> bool:
	var full: StageData = _load(CARRY_STAGE)
	var next: StageData = _load(CARRY_STAGE + 1)
	var shared: Array[Vector2i] = []
	for cell: Vector2i in full.enemy_cells:
		if next.enemy_cells.has(cell):
			shared.append(cell)
	if shared.is_empty():
		_notes[4] = "%d面と%d面に、同じ開始マスの敵がいない" % [CARRY_STAGE, CARRY_STAGE + 1]
		return false
	if not await _wait_for(_is_playing):
		_notes[4] = "面が始まらない"
		return false
	# 動き出した最初のフレームなので、敵はまだ開始マスにいる。
	var hit_label: String = ""
	for enemy: Enemy in _get_world().get_enemies():
		if _cell_of(enemy) == shared[0]:
			hit_label = Constants.ENEMY_LABELS[full.enemy_types[full.enemy_cells.find(shared[0])]]
			enemy.take_hit()
	if hit_label.is_empty():
		_notes[4] = "開始マス %s に敵がいない" % shared[0]
		return false
	await _settle()
	_destroy_player()
	if not await _wait_for(_is_message.bind(STAGE_TEXT % CARRY_STAGE)) or not await _wait_for(_is_playing):
		_notes[4] = "やり直しの面が始まらない"
		return false
	var retry_count: int = _status_number(STATUS_ENEMIES_KEY)
	var lives_before: int = _status_number(STATUS_LIVES_KEY)
	_destroy_enemies()
	_destroy_player()
	await _settle()
	var message: String = _message()
	var lives_after: int = _status_number(STATUS_LIVES_KEY)
	if not await _wait_for(_is_message.bind(STAGE_TEXT % (CARRY_STAGE + 1))):
		_notes[4] = "「%s」のまま、次の面が始まらない" % message
		return false
	var count: int = next.enemy_cells.size()
	var kept: Array = _main.get("_defeated_cells") as Array
	_notes[4] = "%s %s を倒してミス → やり直し 敵 %d → 「%s」・残機 %d→%d → %d面 敵 %d・記録 %d" % [
			hit_label, shared[0], retry_count, message, lives_before, lives_after, CARRY_STAGE + 1,
			_status_number(STATUS_ENEMIES_KEY), kept.size()]
	return (retry_count == full.enemy_cells.size() - 1 and message == CLEAR_TEXT
			and lives_after == lives_before and _status_number(STATUS_ENEMIES_KEY) == count
			and _get_world().get_enemies().size() == count and _intro_text() == _expected_text(next, NO_CELLS)
			and kept.is_empty())


## 6. 9面では黄緑の層が鳴り、黄緑を倒してからミスすると、やり直しでは黄緑の層が鳴らず、
## ベース曲の層（ベースも入れて）がそのままの大きさで鳴ること。
func _check_bgm() -> bool:
	var full: StageData = _load(BGM_STAGE)
	if not await _wait_for(_is_playing):
		_notes[5] = "面が始まらない"
		return false
	var bgm: BgmLayers = _main.get("_bgm") as BgmLayers
	var lime_first: bool = bgm != null and is_zero_approx(bgm.current_volume("lime"))
	var defeated: Array[Vector2i] = []
	for enemy: Enemy in _get_world().get_enemies():
		if enemy.scene_file_path == LIME_SCENE_PATH:
			defeated.append(_cell_of(enemy))
			enemy.take_hit()
	await _settle()
	_destroy_player()
	if defeated.is_empty() or not await _wait_for(_is_message.bind(STAGE_TEXT % BGM_STAGE)):
		_notes[5] = "黄緑がいないか、やり直しの開始表示が出ない"
		return false
	var text: String = _intro_text()
	var ok: bool = lime_first and text == _expected_text(full, defeated)
	ok = await _wait_for(_is_playing) and ok
	var playing: bool = bgm.is_playing()
	var base_only: bool = (bgm.current_volume("lime") <= BgmLayers.SILENT_DB
			and is_zero_approx(bgm.current_volume("drums")) and is_zero_approx(bgm.current_volume("bass")))
	_notes[5] = "はじめ黄緑の層 %s → 黄緑を倒してミス → 「%s」・%s・%s" % [
			"鳴る" if lime_first else "鳴らない", text,
			"ベース曲の層だけ" if base_only else "層がちがう", "鳴っている" if playing else "鳴らない"]
	return ok and playing and base_only


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG


func _make_panel() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	var screen: Vector2 = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE),
			float(Constants.STAGE_ROWS * Constants.TILE_SIZE))
	# 本編の「残機」の表示が画面の上にあるので、確認の結果は下に出す。
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.position = Vector2(0.0, screen.y - PANEL_HEIGHT)
	panel.size = Vector2(screen.x, PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = panel.position + Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)


## 本編を最初から作り直す（GameStart.stage_number の面から始まる）。
func _start_main() -> void:
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	_main = MAIN_SCENE.instantiate() as Node2D
	add_child(_main)


func _load(stage: int) -> StageData:
	return StageLoader.load_stage(StageLoader.stage_path(stage))


## removed の開始マスの敵を除いた、残りの開始マス（前から順に見て、外す敵をとばす。答えを別の書き方で出すため）。
func _expected_cells(data: StageData, removed: Array[Vector2i]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in data.enemy_cells:
		if not removed.has(cell):
			cells.append(cell)
	return cells


## removed の敵を除いた残りを、開始表示と同じ書き方（例: "灰×3"）にしたもの。
func _expected_text(data: StageData, removed: Array[Vector2i]) -> String:
	var counts: Dictionary[String, int] = {}
	for index: int in data.enemy_types.size():
		if not removed.has(data.enemy_cells[index]):
			counts[data.enemy_types[index]] = counts.get(data.enemy_types[index], 0) + 1
	var parts: PackedStringArray = PackedStringArray()
	for type: String in counts:
		parts.append("%s×%d" % [Constants.ENEMY_LABELS.get(type, type), counts[type]])
	return "・".join(parts)


## 開始表示に並んでいる、敵の色と台数の文字（例: "灰×3"）。
func _intro_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for row: Node in _main.get_node("Hud/StageIntro").get_children():
		if row is HBoxContainer:
			for item: Node in row.get_children():
				for part: Node in item.get_children():
					if part is Label:
						parts.append((part as Label).text)
	return "・".join(parts)


func _cell_of(node: Node2D) -> Vector2i:
	return Vector2i((node.position / float(Constants.TILE_SIZE)).floor())


func _current_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for enemy: Enemy in _get_world().get_enemies():
		cells.append(_cell_of(enemy))
	return cells


func _sorted(cells: Array) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell: Vector2i in cells:
		result.append(cell)
	result.sort()
	return result


func _get_world() -> World:
	return _main.get_node_or_null("World") as World


## 開始表示が終わって、戦車が動ける間だけ true。
func _is_playing() -> bool:
	var world: World = _get_world()
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and _message().is_empty() and is_instance_valid(world.player))


func _is_message(text: String) -> bool:
	return _message() == text


func _is_result_shown() -> bool:
	return (_main.get_node("Hud/ResultScreen") as Control).visible


func _message() -> String:
	return (_main.get_node("Hud/MessageLabel") as Label).text


## 画面上部の表示から、key の次に書いてある数字を読む。
func _status_number(key: String) -> int:
	var text: String = (_main.get_node("Hud/StatusLabel") as Label).text
	return text.get_slice(key, 1).strip_edges().get_slice(" ", 0).to_int()


func _destroy_player() -> void:
	_get_world().player.take_hit()


func _destroy_enemies() -> void:
	for enemy: Enemy in _get_world().get_enemies():
		enemy.take_hit()


func _settle() -> void:
	for frame: int in SETTLE_FRAMES:
		await get_tree().physics_frame


## condition が true になるまで待つ。WAIT_TIMEOUT（ゲームの中の秒）たっても変わらなければ false。
func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true

extends Node2D
## 残機ルールとミス表示の確認用（仕様書 4-2・4-3）。本編（scenes/main.tscn）を、そのまま中で動かす。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す（早送りで 10 秒ほど）:
## ・数え方（3 から始まり、5 面クリアごとに +1、30 面から先は +2、最大 9。エクストラは 5 から +3）
## ・ミス表示（撃破されると「MISS」が出て残機が 1 減り、同じ面をやり直す）
## ・5 面クリアで +1（5 面目の「CLEAR」の下にだけ「残機 +1」が出る）
## ・ゲームオーバー（残機が 0 になると、「MISS」のあと「GAME OVER」になる）
## 調べ終わると、1 面からふつうの速さで遊べる。
## [K] いまの面の敵を全部倒す ・ [M] 自機を撃破する ・ GAME OVER の後はリザルトの「やり直す」で 1 面から

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 本編（scripts/game.gd）が画面に出す文字。
const STAGE_TEXT: String = "STAGE %d"
const CLEAR_TEXT: String = "CLEAR"
const MISS_TEXT: String = "MISS"
const GAME_OVER_TEXT: String = "GAME OVER"
const BONUS_LIFE_TEXT: String = "残機 +1"
## 画面上部の表示（例: "STAGE 1    残機 3    敵 1    地雷 2"）から数字を読むときの見出し。
const STATUS_STAGE_KEY: String = "STAGE"
const STATUS_LIVES_KEY: String = "残機"
## 自動の確認の間だけ、時間を早送りする倍率（開始表示やクリア表示を待つ時間を短くするため）。
const AUTO_TIME_SCALE: float = 4.0
## 表示が切りかわるのを待つ上限（ゲームの中の秒）。いちばん長い待ちは、クリア表示 2 秒＋開始表示 2 秒。
const WAIT_TIMEOUT: float = 6.0
## 撃破してから、表示が変わったかを見るまでに待つフレーム数。
const SETTLE_FRAMES: int = 2
## 本編の表示（CanvasLayer の 1 番）より手前に、確認の結果を出す。
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _main: Node2D = null
var _label: RichTextLabel = null
var _auto_done: bool = false
var _count_check: Check = Check.WAITING
var _miss_check: Check = Check.WAITING
var _bonus_check: Check = Check.WAITING
var _game_over_check: Check = Check.WAITING
var _count_note: String = "-"
var _miss_note: String = "-"
var _bonus_note: String = "-"
var _game_over_note: String = "-"


func _ready() -> void:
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
	_check_counting()
	_run_auto_check()


func _exit_tree() -> void:
	# 早送りの途中で閉じても、時間の速さを元に戻しておく。
	Engine.time_scale = 1.0


func _process(_delta: float) -> void:
	var guide: String = ("[K] 敵を全部倒す ・ [M] 自機を撃破 ・ GAME OVER の後はリザルトの「やり直す」" if _auto_done
			else "自動で確認中（%d 倍の早送り）" % int(AUTO_TIME_SCALE))
	_label.text = ("残機の確認  %s\n数え方 %s（%s）  ミス表示 %s（%s）  5面クリアで+1 %s（%s）"
			+ "  ゲームオーバー %s（%s）") % [
			guide, CHECK_BBCODE[_count_check], _count_note, CHECK_BBCODE[_miss_check], _miss_note,
			CHECK_BBCODE[_bonus_check], _bonus_note, CHECK_BBCODE[_game_over_check], _game_over_note]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	# 自動の確認の間は、手で撃破すると確認の順番がくずれるので受け付けない。
	if key_event == null or not key_event.pressed or key_event.echo or not _auto_done:
		return
	match key_event.physical_keycode:
		KEY_K:
			if _is_playing():
				_destroy_enemies()
		KEY_M:
			if _is_playing():
				_destroy_player()


## 数え方だけを、面を遊ばずに確かめる（scripts/lives.gd）。
func _check_counting() -> void:
	var lives: Lives = Lives.new()
	var ok: bool = lives.count == Lives.START_COUNT and not lives.is_empty()
	# 4 面目までは増えず、5 面目で 1 増える。
	for index: int in Lives.CLEARS_PER_BONUS - 1:
		ok = not lives.add_clear() and ok
	ok = lives.add_clear() and lives.count == Lives.START_COUNT + 1 and ok
	# どれだけクリアしても、最大で止まる。
	for index: int in Lives.CLEARS_PER_BONUS * Lives.MAX_COUNT:
		lives.add_clear()
	var max_reached: int = lives.count
	ok = max_reached == Lives.MAX_COUNT and ok
	# 最大から 1 減ったあとは、次の 5 面目でまた増える。
	lives.lose_one()
	for index: int in Lives.CLEARS_PER_BONUS:
		lives.add_clear()
	ok = lives.count == Lives.MAX_COUNT and ok
	# 1 ずつ減り、0 になったら「無くなった」になる。0 より下には行かない。
	for index: int in Lives.MAX_COUNT + 1:
		ok = lives.is_empty() == (index >= Lives.MAX_COUNT) and ok
		lives.lose_one()
	ok = lives.count == 0 and lives.is_empty() and ok
	# 新しく始めると最初の数に戻り、クリアの数も数え直す。
	lives.reset()
	ok = lives.count == Lives.START_COUNT and ok
	for index: int in Lives.CLEARS_PER_BONUS - 1:
		ok = not lives.add_clear() and ok
	ok = lives.add_clear() and ok
	var late: Array[int] = _late_gains()
	# 1 面から: 25 面で +1、30・35・40・45 面で +2。26 面から（つづきから）: 30 面で +2。最大の手前では 9 で止まる。
	ok = late == [1, 2, 2, 2, 2, 2, 1, 3] and ok
	_count_check = Check.OK if ok else Check.NG
	_count_note = "はじめ %d・%d面クリアごとに+1・最大 %d・30面から先 %s" % [
			Lives.START_COUNT, Lives.CLEARS_PER_BONUS, max_reached, late]


## 30 面から先の増え方を、面の番号を付けて数える。増えた数を順に返す:
## [1 面からの 25・30・35・40・45 面, 26 面からの 30 面, 残機 8 で 30 面, エクストラの EX-5]
func _late_gains() -> Array[int]:
	var gains: Array[int] = []
	var lives: Lives = Lives.new()
	for stage: int in range(1, 46):
		var gained: int = lives.add_clear(stage)
		if stage >= 25 and stage % Lives.CLEARS_PER_BONUS == 0:
			gains.append(gained)
			# 最大で止まらないよう、増えた分だけ減らしておく（増える数だけを見る）。
			for index: int in gained:
				lives.lose_one()
	lives.reset()
	for stage: int in range(26, 31):
		var gained: int = lives.add_clear(stage)
		if stage == Lives.LATE_STAGE:
			gains.append(gained)
	lives.reset()
	lives.count = Lives.MAX_COUNT - 1
	for stage: int in range(26, 31):
		var gained: int = lives.add_clear(stage)
		if stage == Lives.LATE_STAGE:
			gains.append(gained)
	lives.reset(RunRecord.Course.EXTRA)
	for stage: int in range(1, 6):
		var gained: int = lives.add_clear(stage)
		if stage == Lives.CLEARS_PER_BONUS:
			gains.append(gained)
	return gains


## 本編を早送りで動かし、ミス → 5 面クリア → ゲームオーバーの順に確かめる。
func _run_auto_check() -> void:
	Engine.time_scale = AUTO_TIME_SCALE
	_start_main()
	_miss_check = Check.OK if await _check_miss() else Check.NG
	_bonus_check = Check.OK if await _check_bonus() else Check.NG
	_game_over_check = Check.OK if await _check_game_over() else Check.NG
	Engine.time_scale = 1.0
	print("残機の確認: 数え方 %s（%s） / ミス表示 %s（%s） / 5面クリアで+1 %s（%s） / ゲームオーバー %s（%s）" % [
			CHECK_PLAIN[_count_check], _count_note, CHECK_PLAIN[_miss_check], _miss_note,
			CHECK_PLAIN[_bonus_check], _bonus_note, CHECK_PLAIN[_game_over_check], _game_over_note])
	# 確認が終わったら、1 面からふつうの速さで遊べるようにする。
	_auto_done = true
	_start_main()


## 撃破されると「MISS」が出て残機が 1 減り、同じ面の開始表示に戻ること。
func _check_miss() -> bool:
	if not await _wait_for(_is_playing):
		_miss_note = "面が始まらない"
		return false
	var stage: int = _status_number(STATUS_STAGE_KEY)
	var lives_before: int = _status_number(STATUS_LIVES_KEY)
	_destroy_player()
	await _settle()
	var message: String = _message()
	var lives_after: int = _status_number(STATUS_LIVES_KEY)
	var restarted: bool = await _wait_for(_is_message.bind(STAGE_TEXT % stage))
	_miss_note = "「%s」・残機 %d→%d・%s" % [
			message, lives_before, lives_after, "同じ面をやり直す" if restarted else "やり直さない"]
	return message == MISS_TEXT and lives_after == lives_before - 1 and restarted


## 5 面クリアしたときだけ「残機 +1」が出て、残機が 1 増えること。
func _check_bonus() -> bool:
	var lives_start: int = _status_number(STATUS_LIVES_KEY)
	var ok: bool = true
	var bonus_texts: PackedStringArray = PackedStringArray()
	for index: int in Lives.CLEARS_PER_BONUS:
		if not await _wait_for(_is_playing):
			_bonus_note = "%d 面目が始まらない" % (index + 1)
			return false
		var stage: int = _status_number(STATUS_STAGE_KEY)
		_destroy_enemies()
		await _settle()
		var is_bonus_clear: bool = index == Lives.CLEARS_PER_BONUS - 1
		var expected_lives: int = lives_start + (1 if is_bonus_clear else 0)
		bonus_texts.append("「%s」" % _hint() if not _hint().is_empty() else "なし")
		ok = (_message() == CLEAR_TEXT and _hint() == (BONUS_LIFE_TEXT if is_bonus_clear else "")
				and _status_number(STATUS_LIVES_KEY) == expected_lives and ok)
		# 次の面の開始表示へ進むこと。
		ok = await _wait_for(_is_message.bind(STAGE_TEXT % (stage + 1))) and ok
	_bonus_note = "残機 %d→%d・クリアごとの表示 %s" % [
			lives_start, _status_number(STATUS_LIVES_KEY), " ".join(bonus_texts)]
	return ok


## 残機が 0 になるまでは同じ面をやり直し、0 になったら「GAME OVER」になること。
func _check_game_over() -> bool:
	var lives: int = _status_number(STATUS_LIVES_KEY)
	var misses: int = 0
	while lives > 0:
		if not await _wait_for(_is_playing):
			_game_over_note = "面が始まらない"
			return false
		_destroy_player()
		await _settle()
		lives -= 1
		misses += 1
		if _message() != MISS_TEXT or _status_number(STATUS_LIVES_KEY) != lives:
			_game_over_note = "%d 回目のミスで、表示か残機がちがう" % misses
			return false
	var is_over: bool = await _wait_for(_is_message.bind(GAME_OVER_TEXT))
	_game_over_note = "ミス %d 回で残機 %d・「%s」" % [misses, _status_number(STATUS_LIVES_KEY), _message()]
	return is_over


## 本編を最初から作り直す。
func _start_main() -> void:
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	_main = MAIN_SCENE.instantiate() as Node2D
	add_child(_main)


func _get_world() -> World:
	return _main.get_node_or_null("World") as World


## 開始表示が終わって、戦車が動ける間だけ true。
func _is_playing() -> bool:
	var world: World = _get_world()
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and _message().is_empty() and is_instance_valid(world.player))


func _is_message(text: String) -> bool:
	return _message() == text


func _message() -> String:
	return (_main.get_node("Hud/MessageLabel") as Label).text


func _hint() -> String:
	return (_main.get_node("Hud/HintLabel") as Label).text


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

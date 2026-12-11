extends Node2D
## 「2人協力の土台」の確認用（仕様書 8-1）。本編（scenes/main.tscn）を 2人で、そのまま中で動かす。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す（4 倍の早送りで 10 秒ほど）:
## ・操作の割り当て: 1P はキーボード＋マウス、2P はゲームパッド
## ・2台そろう: 1P は地形の P、2P は player_starts の 2 番目に、桃色で、頭上に「1P」「2P」が出る
## ・近いほうをねらう: 敵は、いちばん近い自機をねらい、2P が敵に近づくと 2P をねらいなおす
## ・1人やられても続く: 2P が撃破されても MISS にならず、残機も減らず、敵は 1P をねらう
## ・全員やられたらミス: 1P も撃破されると MISS になり、残機が 1 減る
## ・やり直しで2人そろう: やり直しの面に、また2台そろう
## ・1人のとき: 人数を 1 にすると、自機は1台だけで、頭上の表示も出ない（これまでと同じ見た目）
## 調べ終わると、1面を 2人で遊べる（1P: WASD＋マウス、2P: ゲームパッド）。
## [M] 1P を撃破する ・ [N] 2P を撃破する

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const COOP_STAGE: int = 1
const COOP_PLAYERS: int = 2
const MISS_TEXT: String = "MISS"
## 画面上部の表示（例: "STAGE 1    残機 3    敵 1    地雷 2"）から残機を読むときの見出し。
const STATUS_LIVES_KEY: String = "残機"
## 自動の確認の間だけ、時間を早送りする倍率（開始表示やミス表示を待つ時間を短くするため）。
const AUTO_TIME_SCALE: float = 4.0
## 表示が切りかわるのを待つ上限（ゲームの中の秒）。いちばん長い待ちは、ミス表示 1.5 秒＋開始表示 2 秒。
const WAIT_TIMEOUT: float = 6.0
## 撃破してから、表示が変わったかを見るまでに待つフレーム数。
const SETTLE_FRAMES: int = 2
## 「近いほうをねらう」で、2P を置く場所（敵から何マス左か）。1P よりずっと敵に近くなる。
const NEAR_ENEMY_TILES: float = 3.0
const CHECK_NAMES: Array[String] = [
	"操作の割り当て", "2台そろう", "近いほうをねらう", "1人やられても続く", "全員やられたらミス",
	"やり直しで2人そろう", "1人のとき",
]
## 本編の表示（CanvasLayer の 1 番）より手前に、確認の結果を出す。
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const TEXT_MARGIN: float = 8.0
## 結果の欄の行数（見出し1行と、確認7項目を1行ずつ）と、1行の高さ（px。ほかの確認用シーンと同じ）。
const PANEL_LINES: int = 8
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
## 確認のために書きかえる前の「何面から始めるか」と人数。閉じるときに元へ戻す。
var _start_stage_before: int = GameStart.FIRST_STAGE
var _player_count_before: int = GameStart.MIN_PLAYERS
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	_start_stage_before = GameStart.stage_number
	_player_count_before = GameStart.player_count
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_make_panel()
	_set_check(0, _check_input())
	_run_auto_check()


func _exit_tree() -> void:
	# 早送りの途中で閉じても、時間の速さと「何面から・何人で始めるか」を元に戻しておく。
	Engine.time_scale = 1.0
	GameStart.stage_number = _start_stage_before
	GameStart.player_count = _player_count_before


func _process(_delta: float) -> void:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("2人協力の確認  " + ("[M] 1P を撃破 ・ [N] 2P を撃破（2P はゲームパッドで動かす）" if _auto_done
			else "自動で確認中（%d 倍の早送り）" % int(AUTO_TIME_SCALE)))
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	# 自動の確認の間は、手で撃破すると確認の順番がくずれるので受け付けない。
	if key_event == null or not key_event.pressed or key_event.echo or not _auto_done:
		return
	match key_event.physical_keycode:
		KEY_M:
			_destroy_player(1)
		KEY_N:
			_destroy_player(2)


## 1. 操作の割り当て（本編を使わない）。
func _check_input() -> bool:
	var first: PlayerInput = PlayerInput.for_player(1)
	var second: PlayerInput = PlayerInput.for_player(2)
	var pads: int = Input.get_connected_joypads().size()
	_notes[0] = "1P: %s、2P: パッド %d 番（いまつないであるパッド %d 台）" % [
			"キーボード＋マウス" if first.device == PlayerInput.KEYBOARD_MOUSE else "パッド",
			second.device, pads]
	return first.device == PlayerInput.KEYBOARD_MOUSE and second.device >= 0


## 本編を早送りで動かし、2〜7 を順に確かめる。
func _run_auto_check() -> void:
	Engine.time_scale = AUTO_TIME_SCALE
	GameStart.stage_number = COOP_STAGE
	GameStart.player_count = COOP_PLAYERS
	_start_main()
	var playing: bool = await _wait_for(_is_playing)
	_set_check(1, playing and _check_two_players())
	_set_check(2, playing and _check_nearest())
	var one_down_ok: bool = await _check_one_down()
	_set_check(3, playing and one_down_ok)
	var all_down_ok: bool = await _check_all_down()
	_set_check(4, playing and all_down_ok)
	_set_check(5, await _check_retry())
	_set_check(6, await _check_solo())
	var results: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		results.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("2人協力の確認: " + " / ".join(results))
	# 確かめ終わったら、ふつうの速さで、2人で1面を遊べるようにする。
	Engine.time_scale = 1.0
	GameStart.player_count = COOP_PLAYERS
	_start_main()
	_auto_done = true


## 2. 2台そろう: 位置・色・頭上の表示。
func _check_two_players() -> bool:
	var world: World = _get_world()
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(COOP_STAGE))
	if world.players.size() != COOP_PLAYERS or data == null:
		_notes[1] = "自機が %d 台" % world.players.size()
		return false
	var first: Player = world.players[0]
	var second: Player = world.players[1]
	var first_ok: bool = first == world.player and first.position == StageData.cell_to_position(data.player_cell)
	var second_ok: bool = second.position == StageData.cell_to_position(data.player_starts[1])
	var color_ok: bool = _body_color(second) == Player.PLAYER_COLORS[2] and _body_color(first) == first.stats.body_color
	var labels: String = "%s・%s" % [_number_label(first), _number_label(second)]
	_notes[1] = "2P は %s、頭上 %s" % [str(_cell_of(second)), labels]
	return first_ok and second_ok and color_ok and labels == "1P・2P"


## 3. 近いほうをねらう: はじめは近い 1P を、2P が敵のそばへ行くと 2P をねらう。
func _check_nearest() -> bool:
	var world: World = _get_world()
	var enemies: Array[Enemy] = world.get_enemies()
	if enemies.is_empty():
		_notes[2] = "敵がいない"
		return false
	var enemy: Enemy = enemies[0]
	var first_ok: bool = enemy.target == world.players[0]
	var second: Player = world.players[1]
	second.global_position = enemy.global_position + Vector2.LEFT * Constants.TILE_SIZE * NEAR_ENEMY_TILES
	world.retarget_enemies()
	var second_ok: bool = enemy.target == second
	_notes[2] = "はじめ %s → 2P が近づくと %s" % ["1P" if first_ok else "?", _target_name(enemy)]
	return first_ok and second_ok


## 4. 1人やられても続く。
func _check_one_down() -> bool:
	var lives_before: int = _status_number(STATUS_LIVES_KEY)
	_destroy_player(2)
	await _settle()
	var world: World = _get_world()
	var enemies: Array[Enemy] = world.get_enemies()
	var target_ok: bool = not enemies.is_empty() and enemies[0].target == world.player
	var lives_after: int = _status_number(STATUS_LIVES_KEY)
	_notes[3] = "表示「%s」、残機 %d → %d、敵のねらい %s" % [
			_message(), lives_before, lives_after, _target_name(enemies[0]) if not enemies.is_empty() else "-"]
	return _message().is_empty() and lives_after == lives_before and target_ok and is_instance_valid(world.player)


## 5. 全員やられたらミス。
func _check_all_down() -> bool:
	var lives_before: int = _status_number(STATUS_LIVES_KEY)
	_destroy_player(1)
	var missed: bool = await _wait_for(_is_message.bind(MISS_TEXT))
	var lives_after: int = _status_number(STATUS_LIVES_KEY)
	_notes[4] = "表示「%s」、残機 %d → %d" % [_message(), lives_before, lives_after]
	return missed and lives_after == lives_before - 1


## 6. やり直しで2人そろう。
func _check_retry() -> bool:
	var playing: bool = await _wait_for(_is_playing)
	var world: World = _get_world()
	var count: int = world.players.size() if world != null else 0
	_notes[5] = "やり直しの自機 %d 台" % count
	return playing and count == COOP_PLAYERS


## 7. 1人のとき: 自機1台、頭上の表示なし、色はこれまでどおり。
func _check_solo() -> bool:
	GameStart.player_count = GameStart.MIN_PLAYERS
	_start_main()
	var playing: bool = await _wait_for(_is_playing)
	var world: World = _get_world()
	var count: int = world.players.size()
	var label_text: String = _number_label(world.player)
	_notes[6] = "自機 %d 台、頭上 %s" % [count, "なし" if label_text.is_empty() else label_text]
	return (playing and count == 1 and label_text.is_empty()
			and _body_color(world.player) == world.player.stats.body_color)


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


## 本編を最初から作り直す（GameStart.stage_number の面から、GameStart.player_count 人で始まる）。
func _start_main() -> void:
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	_main = MAIN_SCENE.instantiate() as Node2D
	add_child(_main)


func _cell_of(node: Node2D) -> Vector2i:
	return Vector2i((node.position / float(Constants.TILE_SIZE)).floor())


## 車体に塗ってある色。
func _body_color(tank: Tank) -> Color:
	return (tank.get_node("Body/BodySprite") as Sprite2D).modulate


## 頭上の表示の文字。出ていなければ空。
func _number_label(tank: Player) -> String:
	var label: Label = tank.get_node_or_null("NumberLabel") as Label
	return label.text if label != null else ""


func _target_name(enemy: Enemy) -> String:
	var target: Player = enemy.target as Player
	if target == null or not is_instance_valid(target):
		return "なし"
	return "%dP" % target.player_number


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


## 画面上部の表示から、key の次に書いてある数字を読む。
func _status_number(key: String) -> int:
	var text: String = (_main.get_node("Hud/StatusLabel") as Label).text
	return text.get_slice(key, 1).strip_edges().get_slice(" ", 0).to_int()


## number 番目（1P なら 1）の自機を撃破する。もう撃破されていれば何もしない。
func _destroy_player(number: int) -> void:
	var world: World = _get_world()
	if world == null:
		return
	for candidate: Player in world.players:
		if is_instance_valid(candidate) and candidate.player_number == number:
			candidate.take_hit()
			return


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

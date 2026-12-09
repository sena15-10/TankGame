extends Node2D
## 確認用の無敵（プレイ中に F2 キー）の確認用。本編（scenes/main.tscn）を、そのまま中で動かす。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す（早送りで数秒）:
## ・F2 で無敵が入り、画面上部の表示に「無敵」が出る
## ・無敵のあいだは、弾が当たっても、地雷の爆発に巻きこまれても、砲身が重なる距離で撃たれても倒れない
##   （当たった弾は消える。MISS にならず、残機も減らない）
## ・次の面（PageDown）へ進んでも、無敵が続く
## ・もう一度 F2 を押すと無敵が切れ、弾 1 発で倒れる（MISS になり、残機が 1 減る）
## 調べ終わると、1 面からふつうの速さで遊べる。[F2] 無敵を入れる・切る ・ [PageDown] 次の面
## 書き出したゲームで F2 が効かないことは、ここでは確かめられない（エディタの Godot で動かすため）。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const MINE_SCENE: PackedScene = preload("res://scenes/mine.tscn")
## 本編（scripts/game.gd）が画面上部に出す文字。
const INVINCIBLE_WORD: String = "無敵"
const MISS_TEXT: String = "MISS"
const STATUS_STAGE_KEY: String = "STAGE"
const STATUS_LIVES_KEY: String = "残機"
## 弾を撃ちこむ場所の、自機からの距離（px）。1 面の自機の右は床が続くので、右から左へ撃つ。
const SHOT_OFFSET: Vector2 = Vector2(64.0, 0.0)
## 地雷を置く場所の、自機からのずれ（px）。爆発の半径（48px）の中に自機が入る近さにする。
const MINE_OFFSET: Vector2 = Vector2(24.0, 0.0)
## 自動の確認の間だけ、時間を早送りする倍率（開始表示を待つ時間を短くするため）。
const AUTO_TIME_SCALE: float = 4.0
## 表示が切りかわるのを待つ上限（ゲームの中の秒）。いちばん長い待ちは開始表示の 2 秒。
const WAIT_TIMEOUT: float = 4.0
## キーを押したり撃破したりしてから、結果を見るまでに待つフレーム数。
const SETTLE_FRAMES: int = 3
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
## 確かめる順に、見出し・結果・メモを並べる。
var _names: Array[String] = ["F2で入る", "弾・地雷・砲身で倒れない", "次の面でも続く", "F2で切れる"]
var _checks: Array[Check] = [Check.WAITING, Check.WAITING, Check.WAITING, Check.WAITING]
var _notes: Array[String] = ["-", "-", "-", "-"]


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	var screen: Vector2 = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE),
			float(Constants.STAGE_ROWS * Constants.TILE_SIZE))
	# 本編の表示が画面の上にあるので、確認の結果は下に出す。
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
	_run_auto_check()


func _exit_tree() -> void:
	# 早送りの途中で閉じても、時間の速さを元に戻しておく。
	Engine.time_scale = 1.0


func _process(_delta: float) -> void:
	var guide: String = ("[F2] 無敵を入れる・切る ・ [PageDown] 次の面" if _auto_done
			else "自動で確認中（%d 倍の早送り）" % int(AUTO_TIME_SCALE))
	var parts: PackedStringArray = PackedStringArray()
	for index: int in _names.size():
		parts.append("%s %s（%s）" % [_names[index], CHECK_BBCODE[_checks[index]], _notes[index]])
	_label.text = "無敵の確認  %s\n%s" % [guide, "  ".join(parts)]


## 本編を早送りで動かし、入れる → 倒れない → 次の面でも続く → 切れる、の順に確かめる。
func _run_auto_check() -> void:
	Engine.time_scale = AUTO_TIME_SCALE
	_start_main()
	_checks[0] = Check.OK if await _check_turn_on() else Check.NG
	_checks[1] = Check.OK if await _check_survives() else Check.NG
	_checks[2] = Check.OK if await _check_next_stage() else Check.NG
	_checks[3] = Check.OK if await _check_turn_off() else Check.NG
	Engine.time_scale = 1.0
	var parts: PackedStringArray = PackedStringArray()
	for index: int in _names.size():
		parts.append("%s %s（%s）" % [_names[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("無敵の確認: " + " / ".join(parts))
	# 確認が終わったら、1 面からふつうの速さで遊べるようにする。
	_auto_done = true
	_start_main()


## 最初は無敵ではなく、F2 を押すと自機が無敵になって、上の表示に「無敵」が出ること。
func _check_turn_on() -> bool:
	if not await _wait_for(_is_playing):
		_notes[0] = "面が始まらない"
		return false
	var before: bool = _get_world().player.invincible or _status().contains(INVINCIBLE_WORD)
	await _press_f2()
	var after: bool = _get_world().player.invincible and _status().contains(INVINCIBLE_WORD)
	_notes[0] = "押す前 %s → 押した後 %s" % ["無敵" if before else "ふつう", "無敵" if after else "ふつう"]
	return not before and after


## 弾・地雷の爆発・砲身が重なる距離の命中（take_hit を直接呼ぶ）のどれでも倒れず、弾は消えること。
func _check_survives() -> bool:
	var world: World = _get_world()
	var player: Player = world.player
	var lives_before: int = _status_number(STATUS_LIVES_KEY)
	# 敵の弾として、自機へ向けて撃ちこむ。
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(player.position + SHOT_OFFSET, -SHOT_OFFSET)
	bullet.from_enemy = true
	world.add_child(bullet)
	# 弾そのものをつかんで待つと、消えたあとに「消えたものをつかんでいる」エラーになるので、番号で見る。
	var bullet_id: int = bullet.get_instance_id()
	var bullet_gone: bool = await _wait_for(
			func() -> bool: return not is_instance_id_valid(bullet_id))
	# 自機のすぐ横で地雷を爆発させる。
	var mine: Mine = MINE_SCENE.instantiate() as Mine
	mine.setup(player)
	mine.position = player.position + MINE_OFFSET
	world.add_child(mine)
	await _settle()
	mine.explode()
	await _settle()
	# 砲身が重なる距離で撃たれたとき（Tank.try_fire）と同じ呼び方。
	if is_instance_valid(player):
		player.take_hit()
	await _settle()
	var alive: bool = is_instance_valid(player) and not player.is_queued_for_deletion()
	var lives_after: int = _status_number(STATUS_LIVES_KEY)
	_notes[1] = "弾 %s・自機 %s・「%s」・残機 %d→%d" % [
			"消えた" if bullet_gone else "残った", "無事" if alive else "撃破",
			_message(), lives_before, lives_after]
	return bullet_gone and alive and _message().is_empty() and lives_after == lives_before


## PageDown で次の面へ進んでも、新しく作られた自機が無敵のままで、表示も残ること。
func _check_next_stage() -> bool:
	var stage_before: int = _status_number(STATUS_STAGE_KEY)
	var old_player: Player = _get_world().player
	await _press_key(KEY_PAGEDOWN)
	if not await _wait_for(_is_playing):
		_notes[2] = "次の面が始まらない"
		return false
	var player: Player = _get_world().player
	var stage_after: int = _status_number(STATUS_STAGE_KEY)
	var kept: bool = player.invincible and _status().contains(INVINCIBLE_WORD)
	_notes[2] = "STAGE %d→%d・%s" % [stage_before, stage_after, "無敵のまま" if kept else "切れた"]
	return stage_after == stage_before + 1 and player != old_player and kept


## もう一度 F2 を押すと無敵が切れ、1 発で倒れて MISS になり、残機が 1 減ること。
func _check_turn_off() -> bool:
	var lives_before: int = _status_number(STATUS_LIVES_KEY)
	await _press_f2()
	var player: Player = _get_world().player
	var turned_off: bool = not player.invincible and not _status().contains(INVINCIBLE_WORD)
	player.take_hit()
	await _settle()
	var lives_after: int = _status_number(STATUS_LIVES_KEY)
	_notes[3] = "%s・「%s」・残機 %d→%d" % [
			"切れた" if turned_off else "無敵のまま", _message(), lives_before, lives_after]
	return turned_off and _message() == MISS_TEXT and lives_after == lives_before - 1


## 本編を最初から作り直す。
func _start_main() -> void:
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	_main = MAIN_SCENE.instantiate() as Node2D
	add_child(_main)


## 本物のキー入力と同じ通り道（_unhandled_key_input）で、本編に F2 を届ける。
func _press_f2() -> void:
	await _press_key(KEY_F2)


func _press_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = keycode
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
	await _settle()


func _get_world() -> World:
	return _main.get_node_or_null("World") as World


## 開始表示が終わって、戦車が動ける間だけ true。
func _is_playing() -> bool:
	var world: World = _get_world()
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and _message().is_empty() and is_instance_valid(world.player))


func _message() -> String:
	return (_main.get_node("Hud/MessageLabel") as Label).text


func _status() -> String:
	return (_main.get_node("Hud/StatusLabel") as Label).text


## 画面上部の表示から、key の次に書いてある数字を読む。
func _status_number(key: String) -> int:
	return _status().get_slice(key, 1).strip_edges().get_slice(" ", 0).to_int()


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

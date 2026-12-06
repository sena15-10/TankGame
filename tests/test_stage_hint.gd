extends Node2D
## ヒント表示の確認用（仕様書 4-2）。本編（scenes/main.tscn）を、そのまま中で動かす。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す（早送りで 6 秒ほど）:
## ・表の中身（4面だけ「敵の弾は敵にも当たる！」。ほかの面はヒントなし）
## ・表示（1〜3面と5面の開始表示には出ず、4面の開始表示にだけ出る）
## ・位置（敵の色アイコンの列の下で、列と重ならず、画面の左右の中央）
## ・消える・やり直し（プレイが始まると消え、ミスして 4面をやり直すと、また出る）
## 調べ終わると、1 面からふつうの速さで遊べる。
## [K] いまの面の敵を全部倒す（3 回で 4面の開始表示） ・ [M] 自機を撃破する ・ GAME OVER の後はリザルトの「やり直す」

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## この確認で決めている中身: ヒントを出す面と、その文字。
const EXPECTED_HINTS: Dictionary[int, String] = {
	4: "敵の弾は敵にも当たる！",
}
## 本編（scripts/game.gd）が画面に出す文字。
const STAGE_TEXT: String = "STAGE %d"
## 開始表示（scripts/stage_intro.gd）が作る、ヒントのノードの名前。
const HINT_NODE_NAME: String = "StageHint"
## 自動の確認の間だけ、時間を早送りする倍率（開始表示やクリア表示を待つ時間を短くするため）。
const AUTO_TIME_SCALE: float = 4.0
## 表示が切りかわるのを待つ上限（ゲームの中の秒）。いちばん長い待ちは、クリア表示 2 秒＋開始表示 2 秒。
const WAIT_TIMEOUT: float = 6.0
## 撃破してから、表示が変わったかを見るまでに待つフレーム数。
const SETTLE_FRAMES: int = 2
## 画面の左右の中央からのずれを、ここまで許す（px）。
const CENTER_TOLERANCE: float = 1.0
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
var _screen: Vector2 = Vector2.ZERO
var _auto_done: bool = false
var _table_check: Check = Check.WAITING
var _show_check: Check = Check.WAITING
var _layout_check: Check = Check.WAITING
var _retry_check: Check = Check.WAITING
var _table_note: String = "-"
var _show_note: String = "-"
var _layout_note: String = "-"
var _retry_note: String = "-"


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	_screen = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE),
			float(Constants.STAGE_ROWS * Constants.TILE_SIZE))
	# 開始表示が画面の中央に出るので、確認の結果は下に出す。
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.position = Vector2(0.0, _screen.y - PANEL_HEIGHT)
	panel.size = Vector2(_screen.x, PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = panel.position + Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	_check_table()
	_run_auto_check()


func _exit_tree() -> void:
	# 早送りの途中で閉じても、時間の速さを元に戻しておく。
	Engine.time_scale = 1.0


func _process(_delta: float) -> void:
	var guide: String = ("[K] 敵を全部倒す ・ [M] 自機を撃破 ・ GAME OVER の後はリザルトの「やり直す」" if _auto_done
			else "自動で確認中（%d 倍の早送り）" % int(AUTO_TIME_SCALE))
	_label.text = ("ヒントの確認  %s\n表 %s（%s）  表示 %s（%s）  位置 %s（%s）"
			+ "  消える・やり直し %s（%s）") % [
			guide, CHECK_BBCODE[_table_check], _table_note, CHECK_BBCODE[_show_check], _show_note,
			CHECK_BBCODE[_layout_check], _layout_note, CHECK_BBCODE[_retry_check], _retry_note]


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


## 面とヒントの表（scripts/stage_hints.gd）を、全部の面について確かめる。
func _check_table() -> void:
	var ok: bool = true
	var parts: PackedStringArray = PackedStringArray()
	for stage: int in range(1, StageLoader.count_stages() + 1):
		var hint: String = StageHints.get_hint(stage)
		if hint != EXPECTED_HINTS.get(stage, ""):
			ok = false
		if not hint.is_empty():
			parts.append("%d面「%s」" % [stage, hint])
	_table_check = Check.OK if ok else Check.NG
	_table_note = "・".join(parts) if not parts.is_empty() else "ヒントなし"


## 本編を早送りで動かし、1 面から「ヒントのある面の次の面」までの開始表示を順に確かめる。
func _run_auto_check() -> void:
	Engine.time_scale = AUTO_TIME_SCALE
	_start_main()
	var last_stage: int = (EXPECTED_HINTS.keys().max() as int) + 1
	var show_ok: bool = true
	# やり直しの確認は、ヒントのある面まで進めたときだけ行う。進めなかったら NG にする。
	var retry_ok: bool = false
	var shown: PackedStringArray = PackedStringArray()
	for stage: int in range(1, last_stage + 1):
		var expected: String = EXPECTED_HINTS.get(stage, "")
		if not await _wait_for(_is_message.bind(STAGE_TEXT % stage)):
			show_ok = false
			shown.append("%d面の開始表示が出ない" % stage)
			break
		await _settle()
		show_ok = _shown_hint() == expected and show_ok
		shown.append("%d面 %s" % [stage, "あり" if not _shown_hint().is_empty() else "なし"])
		if not expected.is_empty():
			_check_layout()
			retry_ok = await _check_retry(stage, expected)
		if stage == last_stage:
			break
		if not await _wait_for(_is_playing):
			show_ok = false
			shown.append("%d面が始まらない" % stage)
			break
		_destroy_enemies()
	_show_check = Check.OK if show_ok else Check.NG
	_show_note = "・".join(shown)
	_retry_check = Check.OK if retry_ok else Check.NG
	if _layout_check == Check.WAITING:
		_layout_check = Check.NG
	Engine.time_scale = 1.0
	print("ヒントの確認: 表 %s（%s） / 表示 %s（%s） / 位置 %s（%s） / 消える・やり直し %s（%s）" % [
			CHECK_PLAIN[_table_check], _table_note, CHECK_PLAIN[_show_check], _show_note,
			CHECK_PLAIN[_layout_check], _layout_note, CHECK_PLAIN[_retry_check], _retry_note])
	# 確認が終わったら、1 面からふつうの速さで遊べるようにする。
	_auto_done = true
	_start_main()


## ヒントが、敵の色アイコンの列の下にあり、列と重ならず、画面の左右の中央にあること。
func _check_layout() -> void:
	var hint_rect: Rect2 = _hint_label().get_global_rect()
	var row_rect: Rect2 = _icon_row().get_global_rect()
	var gap: float = hint_rect.position.y - row_rect.end.y
	var center_offset: float = absf(hint_rect.get_center().x - _screen.x * 0.5)
	var inside: bool = (hint_rect.position.x >= 0.0 and hint_rect.end.x <= _screen.x
			and hint_rect.end.y <= _screen.y)
	_layout_check = (Check.OK if gap >= 0.0 and center_offset <= CENTER_TOLERANCE and inside
			else Check.NG)
	_layout_note = "アイコンの列の %d px 下・中央からのずれ %d px・%s" % [
			roundi(gap), roundi(center_offset), "画面の中" if inside else "画面からはみ出す"]


## プレイが始まるとヒントが消え、ミスして同じ面をやり直すと、また出ること。
func _check_retry(stage: int, expected: String) -> bool:
	if not await _wait_for(_is_playing):
		_retry_note = "面が始まらない"
		return false
	var hidden_in_play: bool = _shown_hint().is_empty()
	_destroy_player()
	var restarted: bool = await _wait_for(_is_message.bind(STAGE_TEXT % stage))
	await _settle()
	var shown_again: bool = restarted and _shown_hint() == expected
	_retry_note = "プレイ中は%s・やり直しで%s" % [
			"消える" if hidden_in_play else "消えない", "また出る" if shown_again else "出ない"]
	return hidden_in_play and shown_again


## 本編を最初から作り直す。
func _start_main() -> void:
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	_main = MAIN_SCENE.instantiate() as Node2D
	add_child(_main)


func _get_world() -> World:
	return _main.get_node_or_null("World") as World


func _hint_label() -> Label:
	return _main.get_node("Hud/StageIntro").get_node(HINT_NODE_NAME) as Label


## 敵の色アイコンの列（開始表示の中の、横並びの入れ物）。
func _icon_row() -> Control:
	for child: Node in _main.get_node("Hud/StageIntro").get_children():
		if child is HBoxContainer:
			return child as Control
	return null


## いま画面に見えているヒント。見えていなければ空文字。
func _shown_hint() -> String:
	var label: Label = _hint_label()
	return label.text if label.is_visible_in_tree() else ""


## 開始表示が終わって、戦車が動ける間だけ true。
func _is_playing() -> bool:
	var world: World = _get_world()
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and _message().is_empty() and is_instance_valid(world.player))


func _is_message(text: String) -> bool:
	return _message() == text


func _message() -> String:
	return (_main.get_node("Hud/MessageLabel") as Label).text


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

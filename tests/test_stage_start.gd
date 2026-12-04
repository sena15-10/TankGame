extends Node2D
## ステージ開始表示と、じゅんびタイムの確認用。
## [1] で1面、[2] で21面を、開始表示（2秒）から始める。R キーで同じ面をやり直す。
## 始まってすぐ、次のことを自動で調べて OK / NG を出す:
## ・開始表示の中身（1面は 灰×1、21面は 橙×2・灰×1・茶×2）
## ・じゅんびタイム（撃てる相手が目の前にいても、敵は 1.5 秒たつまで撃たない）

enum Check { WAITING, OK, NG }

const EXPECTED_TEXTS: Dictionary[int, String] = {
	1: "灰×1",
	21: "橙×2・灰×1・茶×2",
}
const GRAY_SCENE: PackedScene = preload("res://scenes/enemy_gray.tscn")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const INTRO_SCRIPT: Script = preload("res://scripts/stage_intro.gd")
## 開始表示の時間と、じゅんびタイム（秒）。本編（scripts/game.gd）と同じ値。
const INTRO_SECONDS: float = 2.0
const PREPARE_SECONDS: float = 1.5
## じゅんびタイムを測る場所（画面の外）。灰の砲台が最初から向いている右に、的を置く。
const PROBE_POSITION: Vector2 = Vector2(400.0, 2000.0)
const PROBE_TARGET_OFFSET: Vector2 = Vector2(200.0, 0.0)
## 最初の弾が、じゅんびタイムが終わってからこの時間（秒）以内に出れば OK
## （狙いを確かめる 0.25 秒ごとの計算ぶんの余裕）。
const PROBE_MARGIN: float = 0.6
const PROBE_TIMEOUT: float = 5.0
const MESSAGE_FONT_SIZE: int = 56
const MESSAGE_OUTLINE_SIZE: int = 10
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない的。
class DummyTarget:
	extends Tank

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func take_hit() -> void:
		pass


var _world: World = null
var _stage_number: int = 1
var _label: RichTextLabel = null
var _message: Label = null
var _intro: StageIntro = null
var _intro_left: float = 0.0
var _prepare_left: float = 0.0
var _text_check: Check = Check.WAITING
var _prepare_check: Check = Check.WAITING
var _texts: PackedStringArray = PackedStringArray()
var _first_shot_time: float = -1.0
var _probe_time: float = 0.0
var _probe_root: Node2D = null


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	_message = Label.new()
	_message.set_anchors_preset(Control.PRESET_FULL_RECT)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", MESSAGE_FONT_SIZE)
	_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_message.add_theme_constant_override("outline_size", MESSAGE_OUTLINE_SIZE)
	hud.add_child(_message)
	var intro_node: Control = Control.new()
	intro_node.set_script(INTRO_SCRIPT)
	intro_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(intro_node)
	_intro = intro_node as StageIntro
	_check_texts()
	_start_prepare_probe()
	_start_stage(1)


func _process(_delta: float) -> void:
	var phase: String = "プレイ中"
	if _intro_left > 0.0:
		phase = "開始表示 残り %.1f 秒（だれも動けない）" % _intro_left
	elif _prepare_left > 0.0:
		phase = "じゅんびタイム 残り %.1f 秒（敵は撃たない）" % _prepare_left
	_label.text = ("開始表示の確認（STAGE %d）  %s   [1] 1面 ・ [2] 21面 ・ [R] やり直し\n"
			+ "表示の中身 %s（%s）   じゅんびタイム %s（最初の弾 %s 秒）") % [
			_stage_number, phase, CHECK_BBCODE[_text_check], " / ".join(_texts),
			CHECK_BBCODE[_prepare_check], _first_shot_text()]


func _physics_process(delta: float) -> void:
	if _prepare_check == Check.WAITING and _probe_root != null:
		_probe_time += delta
	if _intro_left > 0.0:
		_intro_left -= delta
		if _intro_left <= 0.0:
			# 本編と同じ: 開始表示が終わったら動き出し、敵はじゅんびタイムの間だけ撃たない。
			_world.process_mode = Node.PROCESS_MODE_INHERIT
			_world.hold_enemy_fire(PREPARE_SECONDS)
			_prepare_left = PREPARE_SECONDS
			_intro.hide()
			_message.text = ""
	elif _prepare_left > 0.0:
		_prepare_left = maxf(_prepare_left - delta, 0.0)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.physical_keycode:
		KEY_1:
			_start_stage(1)
		KEY_2:
			_start_stage(21)
		KEY_R:
			_start_stage(_stage_number)


func _start_stage(stage_number: int) -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_stage_number = stage_number
	_world = World.new()
	add_child(_world)
	_world.build(data)
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	_message.text = "STAGE %d" % stage_number
	_intro.show_enemies(data)
	_intro_left = INTRO_SECONDS
	_prepare_left = 0.0


## 1面と21面の表示の文字を、ステージファイルから作って確かめる。
func _check_texts() -> void:
	var all_ok: bool = true
	for stage_number: int in EXPECTED_TEXTS:
		var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
		var text: String = StageIntro.describe(data) if data != null else "読めない"
		_texts.append("%d面 %s" % [stage_number, text])
		if text != EXPECTED_TEXTS[stage_number]:
			all_ok = false
	_text_check = Check.OK if all_ok else Check.NG


## 灰の目の前に的を置き、じゅんびタイムをかけて、最初の弾が出るまでの時間を測る。
func _start_prepare_probe() -> void:
	_probe_root = Node2D.new()
	add_child(_probe_root)
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	var dummy: DummyTarget = node as DummyTarget
	dummy.stats = PLAYER_STATS
	dummy.position = PROBE_POSITION + PROBE_TARGET_OFFSET
	_probe_root.add_child(dummy)
	var gray: Enemy = GRAY_SCENE.instantiate() as Enemy
	gray.position = PROBE_POSITION
	# じゅんびタイムの長さだけを測りたいので、ねらい撃ち率のくじで待たないように 100% にし、
	# 見張りで砲台が的から離れないようにする（最初から的のほうを向いている）。
	var gray_stats: TankStats = gray.stats.duplicate() as TankStats
	gray_stats.aim_fire_rate = 1.0
	gray_stats.watch_turn_speed_deg = 0.0
	gray.stats = gray_stats
	gray.target = dummy
	_probe_root.child_entered_tree.connect(_on_probe_child_entered)
	_probe_root.add_child(gray)
	gray.hold_fire(PREPARE_SECONDS)
	await get_tree().create_timer(PROBE_TIMEOUT, true, true).timeout
	if _prepare_check == Check.WAITING:
		_finish_probe()


func _on_probe_child_entered(node: Node) -> void:
	if node is Bullet and _first_shot_time < 0.0:
		_first_shot_time = _probe_time
		_finish_probe.call_deferred()


func _finish_probe() -> void:
	if _prepare_check != Check.WAITING:
		return
	_prepare_check = Check.OK if (_first_shot_time >= PREPARE_SECONDS
			and _first_shot_time <= PREPARE_SECONDS + PROBE_MARGIN) else Check.NG
	_probe_root.queue_free()
	_probe_root = null
	print("開始表示の確認: 表示の中身 %s（%s） / じゅんびタイム %s（最初の弾 %s 秒）" % [
			CHECK_PLAIN[_text_check], " / ".join(_texts), CHECK_PLAIN[_prepare_check], _first_shot_text()])


func _first_shot_text() -> String:
	return "%.2f" % _first_shot_time if _first_shot_time >= 0.0 else "-"

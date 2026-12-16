extends Control
## ステージメイクのテストプレイの BGM の確認用。編集画面に赤と灰の敵を置いてテストプレイを始め、OK / NG を出す:
## ・始まる前: 面が止まっている間（ready_seconds）は BGM を流さない（本編の開始表示の間と同じ）
## ・流れる: 動き出すと BGM が流れ、赤の層が鳴り、ほかの色の層（黄）は鳴らない（本編と同じ層の決め方）
## ・残りの敵: 赤が倒れたことにすると、残っている敵の色は灰だけになる（BGM の層をこれで決める）
## ・止まる: Esc で編集にもどると、BGM が止まる
## 調べ終わると、そのまま手でさわれる。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_bgm_save.cfg"
const CHECK_NAMES: Array[String] = ["始まる前", "流れる", "残りの敵", "止まる"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
const RED_CELL: Vector2i = Vector2i(20, 5)
const GRAY_CELL: Vector2i = Vector2i(20, 12)
## 鳴っているとみなす音量（dB）。鳴らさない層は BgmLayers.SILENT_DB（-80）。
const AUDIBLE_DB: float = -40.0
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)

var _maker: StageMaker = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	_maker.apply_unlocks(StageMakerUnlocks.everything())
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	StageEdit.place_enemy(_maker.data, "red", RED_CELL, _maker.max_enemies)
	StageEdit.place_enemy(_maker.data, "gray", GRAY_CELL, _maker.max_enemies)
	var test_play: StageTestPlay = _maker.find_child("TestPlay", true, false) as StageTestPlay
	var started: bool = _maker.start_test_play()
	await _wait()
	var bgm: BgmLayers = test_play.bgm()
	var silent_before: bool = started and not bgm.is_playing()
	_notes[0] = "テストプレイ %s、止まっている間に流れていない %s" % [_yes(started), _yes(silent_before)]
	_set_check(0, silent_before)
	await get_tree().create_timer(test_play.ready_seconds + 0.3).timeout
	var red_db: float = bgm.current_volume("red")
	var yellow_db: float = bgm.current_volume("yellow")
	var playing: bool = bgm.is_playing()
	_notes[1] = "流れている %s、赤の層 %.1f dB、黄の層 %.1f dB" % [_yes(playing), red_db, yellow_db]
	_set_check(1, playing and red_db > AUDIBLE_DB and yellow_db <= AUDIBLE_DB)
	test_play.world.destroyed_enemy_cells.append(RED_CELL)
	var remaining: Array[String] = test_play.remaining_enemy_types()
	_notes[2] = "赤が倒れたとき、残り %s" % str(remaining)
	_set_check(2, remaining.size() == 1 and remaining[0] == "gray")
	await _press_key(KEY_ESCAPE)
	await _wait()
	var stopped: bool = not _maker.is_test_playing() and not bgm.is_playing()
	_notes[3] = "編集にもどる %s、BGM が止まる %s" % [_yes(not _maker.is_test_playing()), _yes(not bgm.is_playing())]
	_set_check(3, stopped)
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("テストプレイの BGM の確認: " + " / ".join(parts))


func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait()


func _wait() -> void:
	for frame: int in INPUT_FRAMES:
		await get_tree().process_frame


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _make_panel() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	# テストプレイの面より上に出す（テストプレイ中も結果が見えるように）。
	layer.layer = 10
	add_child(layer)
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(110.0, 44.0)
	layer.add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_panel.add_child(_label)


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s: %s" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]]])
	_label.text = "\n".join(lines)
	_label.reset_size()
	_panel.size = _label.size + Vector2(TEXT_MARGIN * 2.0, 4.0)

extends Control
## ステージメイクの「床」のタブの確認用。編集画面を出し、次のことを自動で調べて OK / NG を出す:
## ・タブ: 左の欄の上に「部品」「床」のタブがあり、「床」を押すと床の一覧に、「部品」を押すと部品に切りかわる
## ・選ぶ: 床の一覧に本編の床が全部並び、「畳」を押すと、編集中のステージの床が畳になる。ボタンも押した見た目になる
## ・戻す: Ctrl+Z（戻す）で木の板の床に戻り、やり直すで畳に戻る
## ・ファイル: 選んだ床がファイルの「floor 名前」の行に書かれ、読むと同じ床になる。木の板は書かない。
##   床の行がない（前に保存した）ファイルは木の板として読め、知らない床の名前は理由を出して読まない
## ・遊ぶ: テストプレイ用の写しにも床が入り、41〜50面の床（コンクリート）では壁も黒い壁になる。
##   ステージメイクだけの床（人工芝・砂場・ダンボール・街）では、ふつうの壁のまま
## ・新しい床: ステージメイクだけの床も、ファイルに書いて読み直すと同じ床になり、床の一覧が左の欄からはみ出さない
## ・街の穴: 「街」の床のときだけ、穴がひび割れたアスファルトになる（通れないマスは同じ）
## 調べ終わると、そのまま手でさわれる。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_floor_save.cfg"
const CHECK_NAMES: Array[String] = ["タブ", "選ぶ", "戻す", "ファイル", "遊ぶ", "新しい床", "街の穴"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
## 畳・テーブルクロス・コンクリートの床の番号（FloorPainter.FLOOR_TEXTURES の順）。
const TATAMI: int = 1
const CLOTH: int = 2
const CONCRETE: int = 4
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
	# この確認用シーンがマウスを受け取ってしまうと、ボタンにクリックが届かないので、受け取らない。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	_set_check(0, await _check_tabs())
	_set_check(1, await _check_pick())
	_set_check(2, _check_undo())
	_set_check(3, _check_file())
	_set_check(4, _check_play())
	_set_check(5, await _check_maker_floors())
	_set_check(6, _check_town_holes())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("床のタブの確認: " + " / ".join(parts))


func _check_tabs() -> bool:
	var parts_tab: Button = _find("Tab0") as Button
	var floor_tab: Button = _find("Tab1") as Button
	if parts_tab == null or floor_tab == null:
		_notes[0] = "タブが見つからない"
		return false
	var names: String = "%s・%s" % [parts_tab.text, floor_tab.text]
	var shown_first: bool = _find("PartsPage").visible and not _find("FloorPage").visible
	await _click_control(floor_tab)
	var floor_shown: bool = _find("FloorPage").visible and not _find("PartsPage").visible
	await _click_control(parts_tab)
	var parts_back: bool = _find("PartsPage").visible and not _find("FloorPage").visible
	_notes[0] = "タブ「%s」、はじめは部品 %s、床を押す → 床の一覧 %s、部品を押す → 部品 %s" % [
			names, _yes(shown_first), _yes(floor_shown), _yes(parts_back)]
	return names == "部品・床" and shown_first and floor_shown and parts_back


func _check_pick() -> bool:
	await _click_control(_find("Tab1"))
	var count: int = 0
	for area: int in FloorPainter.FLOOR_TEXTURES.size():
		if _find("FloorButton%d" % area) != null:
			count += 1
	var tatami_button: Button = _find("FloorButton%d" % TATAMI) as Button
	await _click_control(tatami_button)
	var chosen: bool = _maker.data.floor_area == TATAMI and _maker.floor_area() == TATAMI
	var pressed: bool = tatami_button.button_pressed and not (_find("FloorButton0") as Button).button_pressed
	_notes[1] = "床のボタン %d / %d 個、畳を押す → 床 %d（畳 %s）、ボタンの見た目 %s" % [
			count, FloorPainter.FLOOR_TEXTURES.size(), _maker.data.floor_area, _yes(chosen), _yes(pressed)]
	return count == FloorPainter.FLOOR_TEXTURES.size() and chosen and pressed


func _check_undo() -> bool:
	_maker.undo()
	var undone: int = _maker.floor_area()
	var wood_pressed: bool = (_find("FloorButton0") as Button).button_pressed
	_maker.redo()
	var redone: int = _maker.floor_area()
	_notes[2] = "戻す → 床 %d（木の板のボタン %s）、やり直す → 床 %d" % [undone, _yes(wood_pressed), redone]
	return undone == 0 and wood_pressed and redone == TATAMI


func _check_file() -> bool:
	var data: StageData = StageEdit.make_new()
	StageEdit.place_enemy(data, "gray", Vector2i(20, 8), StageEdit.MAX_ENEMIES)
	var wood_text: String = CustomStageFile.to_text(data, "木の面")
	data.floor_area = CLOTH
	var cloth_text: String = CustomStageFile.to_text(data, "布の面")
	var cloth_read: CustomStageFile.Parsed = CustomStageFile.parse(cloth_text)
	var old_read: CustomStageFile.Parsed = CustomStageFile.parse(wood_text)
	var bad_read: CustomStageFile.Parsed = CustomStageFile.parse(wood_text + "floor marble\n")
	var wrote: bool = cloth_text.contains("floor cloth") and not wood_text.contains("floor")
	var read_back: bool = cloth_read.data != null and cloth_read.data.floor_area == CLOTH
	var old_ok: bool = old_read.data != null and old_read.data.floor_area == StageData.NO_FLOOR
	var bad_refused: bool = bad_read.data == null and bad_read.error.contains("marble")
	_notes[3] = "書く %s、読み直す %s、床の行のないファイル → 木の板 %s、知らない床 →「%s」" % [
			_yes(wrote), _yes(read_back), _yes(old_ok), bad_read.error]
	return wrote and read_back and old_ok and bad_refused


func _check_play() -> bool:
	_maker.select_floor(CONCRETE)
	var play_data: StageData = StageEdit.make_play_data(_maker.data)
	var stage: Stage = (load("res://scenes/stage.tscn") as PackedScene).instantiate() as Stage
	add_child(stage)
	stage.build(play_data)
	var dark: bool = stage.get("_dark_walls")
	stage.queue_free()
	_maker.select_floor(TATAMI)
	var tatami_stage: Stage = (load("res://scenes/stage.tscn") as PackedScene).instantiate() as Stage
	add_child(tatami_stage)
	tatami_stage.build(StageEdit.make_play_data(_maker.data))
	var tatami_dark: bool = tatami_stage.get("_dark_walls")
	tatami_stage.queue_free()
	_notes[4] = "写しの床 %d、コンクリートで黒い壁 %s、畳で黒い壁 %s" % [
			play_data.floor_area, _yes(dark), _yes(tatami_dark)]
	return play_data.floor_area == CONCRETE and dark and not tatami_dark


func _check_maker_floors() -> bool:
	var ok_count: int = 0
	var total: int = FloorPainter.FLOOR_TEXTURES.size() - FloorPainter.MAIN_FLOOR_COUNT
	for area: int in range(FloorPainter.MAIN_FLOOR_COUNT, FloorPainter.FLOOR_TEXTURES.size()):
		_maker.select_floor(area)
		var play_data: StageData = StageEdit.make_play_data(_maker.data)
		var data: StageData = StageEdit.make_new()
		StageEdit.place_enemy(data, "gray", Vector2i(20, 8), StageEdit.MAX_ENEMIES)
		data.floor_area = area
		var read: CustomStageFile.Parsed = CustomStageFile.parse(CustomStageFile.to_text(data, "新しい床の面"))
		if (play_data.floor_area == area and not WallDarkStyle.uses_dark(play_data)
				and read.data != null and read.data.floor_area == area):
			ok_count += 1
	await _click_control(_find("Tab1"))
	var last: Control = _find("FloorButton%d" % (FloorPainter.FLOOR_TEXTURES.size() - 1))
	var last_bottom: float = last.get_global_rect().end.y
	# 画面を大きくしていても同じ答えになるよう、いまの窓ではなく、もとの画面の高さ（576）で比べる。
	var screen_height: float = float(ProjectSettings.get_setting("display/window/size/viewport_height"))
	var stage_bottom: float = screen_height - StageMakerPalette.BAR_HEIGHT
	var fits: bool = last_bottom <= stage_bottom
	_notes[5] = "ふつうの壁・ファイル %d / %d、いちばん下のボタン %.0f（欄の下 %.0f）" % [
			ok_count, total, last_bottom, stage_bottom]
	return total > 0 and ok_count == total and fits


func _check_town_holes() -> bool:
	var cracked_areas: Array[int] = []
	var bodies_ok: bool = true
	for area: int in FloorPainter.FLOOR_TEXTURES.size():
		var data: StageData = StageEdit.make_new()
		data.floor_area = area
		data.hole_cells.append(Vector2i(10, 8))
		data.hole_cells.append(Vector2i(11, 8))
		var stage: Stage = (load("res://scenes/stage.tscn") as PackedScene).instantiate() as Stage
		add_child(stage)
		stage.build(data)
		if stage.get("_cracked_holes"):
			cracked_areas.append(area)
		# となり合う2つの穴は、当たり判定では1つの長方形にまとまる。
		bodies_ok = bodies_ok and stage.get_node(^"Holes").get_child_count() == 1
		stage.queue_free()
	_notes[6] = "ひび割れた穴になる床 %s、通れないマスは同じ %s" % [cracked_areas, _yes(bodies_ok)]
	return cracked_areas == [FloorPainter.TOWN_AREA] and FloorPainter.FLOOR_KEYS[FloorPainter.TOWN_AREA] == "town" and bodies_ok


func _find(node_name: String) -> Control:
	return _maker.find_child(node_name, true, false) as Control


func _click_control(control: Control) -> void:
	var point: Vector2 = get_viewport().get_final_transform() * control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = (MOUSE_BUTTON_MASK_LEFT if pressed else 0) as MouseButtonMask
		event.position = point
		event.global_position = point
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
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(110.0, 44.0)
	add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_panel.add_child(_label)


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
	_label.reset_size()
	_panel.size = _label.get_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)

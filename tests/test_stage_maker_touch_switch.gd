extends Node
## ステージメイクの途中でタッチと PC が入れかわったときの、言葉の確認用（仕様書 4-1）。自動で調べて OK / NG を出す:
## ・タッチで開く: 本物のゲームと同じく TouchTexts を入れ、タッチのまま編集画面を開いても、PC にもどすと PC の文になる
## ・まとめて消した知らせ: 出している間に入れかわると、数はそのままで、言葉だけが変わる
## ・テストプレイ: 遊んでいる間に入れかわると、上の表示の「編集にもどる」の操作が変わる

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const SAVE_PATH: String = "user://test_stage_maker_touch_switch_save.cfg"
const FOLDER: String = "user://test_stage_maker_touch_switch"
const PC_AREA_NOTE: String = "3×2 マスの中を消しました（Ctrl+Z で戻せます）"
const TOUCH_AREA_NOTE: String = "3×2 マスの中を消しました（「戻す」で戻せます）"
const AREA: Rect2i = Rect2i(8, 12, 3, 2)
const ENEMY_CELL: Vector2i = Vector2i(20, 8)

var _maker: StageMaker = null


func _ready() -> void:
	WideFrame.install(get_tree())
	TouchTexts.install(get_tree())
	TouchControls.active = true
	await _frames(4)
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = SAVE_PATH
	(_maker.get_node("%FileMenu") as StageMakerFileMenu).folder = FOLDER
	get_tree().root.add_child.call_deferred(_maker)
	await _frames(6)
	var parts: PackedStringArray = PackedStringArray()
	parts.append(_word("タッチで開く", await _check_dialog()))
	parts.append(_word("まとめて消した知らせ", await _check_area_note()))
	parts.append(_word("テストプレイ", await _check_test_play()))
	print("ステージメイク（タッチと PC の入れかわり）の確認: " + " / ".join(parts))
	TouchControls.active = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _check_dialog() -> bool:
	var dialog: AcceptDialog = _maker.get_node("ClearDialog") as AcceptDialog
	var touch_text: String = TouchTexts.TEXTS[StageMakerParts.CLEAR_DIALOG_TEXT]
	var first: bool = dialog.dialog_text == touch_text
	await _set_touch(false)
	var pc: bool = dialog.dialog_text == StageMakerParts.CLEAR_DIALOG_TEXT
	await _set_touch(true)
	var again: bool = dialog.dialog_text == touch_text
	await _set_touch(false)
	var pc_again: bool = dialog.dialog_text == StageMakerParts.CLEAR_DIALOG_TEXT
	return _report("タッチで開く", [first, pc, again, pc_again], "タッチの文 %s・PC の文 %s・またタッチ %s・また PC %s")


func _check_area_note() -> bool:
	var hint: StageMakerHint = _maker.get_node("%HintLabel") as StageMakerHint
	StageEdit.place(_maker.data, StageEdit.Part.WALL, AREA.position)
	var mouse: StageMakerMouse = StageMakerMouse.new(_maker, _maker.get_node("View") as Node2D,
			_maker.get_node("View/Overlay") as StageMakerOverlay, _maker.get_node("%CellLabel") as Label, hint)
	var erased: bool = mouse.erase_area(AREA)
	var pc: bool = hint.text == PC_AREA_NOTE and hint.note == PC_AREA_NOTE
	await _set_touch(true)
	var touch: bool = hint.text == TOUCH_AREA_NOTE
	await _set_touch(false)
	var back: bool = hint.text == PC_AREA_NOTE
	hint.clear_problem()
	return _report("まとめて消した知らせ", [erased, pc, touch, back], "消えた %s・PC %s・タッチ %s・PC にもどす %s")


func _check_test_play() -> bool:
	StageEdit.place_enemy(_maker.data, "gray", ENEMY_CELL, StageEdit.MAX_ENEMIES)
	_maker.start_test_play()
	await _frames(2)
	var label: Label = _maker.get_node("TestPlay/Hud/StatusLabel") as Label
	var pc_text: String = StageTestPlay.STATUS_TEXT % 1
	var pc: bool = label.text == pc_text
	await _set_touch(true)
	var touch: bool = label.text == pc_text.replace(StageTestPlay.PC_BACK_KEY, StageTestPlay.TOUCH_BACK_KEY)
	await _set_touch(false)
	var back: bool = label.text == pc_text
	var playing: bool = _maker.is_test_playing()
	(_maker.get_node("TestPlay") as StageTestPlay).finished.emit(StageTestPlay.Result.QUIT)
	await _frames(2)
	return _report("テストプレイ", [pc, touch, back, playing], "PC %s・タッチ %s・PC にもどす %s・遊んでいる %s")


func _set_touch(touch: bool) -> void:
	TouchControls.active = touch
	await _frames(4)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _word(label: String, ok: bool) -> String:
	return "%s %s" % [label, "OK" if ok else "NG"]


## 項目が全部 true なら true。ちがえば、どれがだめかを format の文で出す。
func _report(label: String, items: Array[bool], format: String) -> bool:
	if not items.has(false):
		return true
	print("  %s: %s" % [label, format % items])
	return false

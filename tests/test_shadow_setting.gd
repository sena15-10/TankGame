extends Node
## 設定の「影」（仕様書 4-1・11-4）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・保存: はじめは「あり」。「なし」にして書くと、読み直しても「なし」で、apply で見た目のスイッチに入る
## ・PC: 設定画面の「影」のボタンで入れかわり、設定画面は 576px に収まる
## ・戦車と壁: 「なし」では戦車の下の影が消え、壁の影の絵が描かれない。「あり」にもどすと出る
## ・タッチ: 見出しの行の「影」のボタンで入れかわって保存され、画面の中身は 576px に収まる

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
## 本物の設定とセーブのファイルを書きかえないよう、確かめる間だけ使うファイル（終わったら消す）。
const SETTINGS_PATH: String = "user://test_shadow_settings.cfg"
const SAVE_PATH: String = "user://test_shadow_save.cfg"

var _screen: SettingsScreen = null


func _ready() -> void:
	TouchControls.active = false
	_remove_files()
	var save: bool = _check_save()
	var title: Title = TITLE_SCENE.instantiate() as Title
	title.game_scene_path = ""
	title.settings_path = SETTINGS_PATH
	title.save_path = SAVE_PATH
	get_tree().root.add_child.call_deferred(title)
	await _frames(6)
	_screen = title.get_node("SettingsScreen") as SettingsScreen
	var pc: bool = await _check_pc(title)
	var draw: bool = await _check_draw()
	var touch: bool = await _check_touch(title)
	var label: Label = Label.new()
	label.text = "影の設定の確認: 保存 %s / PC %s / 戦車と壁 %s / タッチ %s" % [_word(save), _word(pc), _word(draw),
			_word(touch)]
	add_child(label)
	print(label.text)
	TouchControls.active = false
	_remove_files()
	# 見た目と音量を、本物の設定にもどしておく。
	var real_settings: GameSettings = GameSettings.new()
	real_settings.read()
	real_settings.apply()


func _check_save() -> bool:
	var first: GameSettings = GameSettings.new(SETTINGS_PATH)
	first.read()
	var default_on: bool = first.shadows
	first.shadows = false
	first.write()
	var second: GameSettings = GameSettings.new(SETTINGS_PATH)
	second.read()
	second.apply()
	var kept: bool = not second.shadows and not VisualStyle.shadows
	second.shadows = true
	second.write()
	second.apply()
	return default_on and kept and VisualStyle.shadows


func _check_pc(title: Title) -> bool:
	(title.get_node("%SettingsButton") as Button).pressed.emit()
	await _frames(3)
	var button: Button = _screen.get_node("%ShadowButton") as Button
	var start: bool = button.text == SettingsScreen.SHADOW_ON_TEXT
	button.pressed.emit()
	var off: bool = button.text == SettingsScreen.SHADOW_OFF_TEXT and not VisualStyle.shadows
	button.pressed.emit()
	var on: bool = button.text == SettingsScreen.SHADOW_ON_TEXT and VisualStyle.shadows
	var fits: bool = _fits()
	_screen.close()
	return start and off and on and fits


func _check_draw() -> bool:
	var player: Node2D = PLAYER_SCENE.instantiate() as Node2D
	add_child(player)
	var light: StageLight = StageLight.new()
	add_child(light)
	var solid: Dictionary[Vector2i, bool] = {Vector2i(3, 3): true}
	var holes: Array[Vector2i] = []
	light.refresh(solid, holes, false)
	await _frames(3)
	var decoration: TankDecoration = null
	for child: Node in player.get_children():
		if child is TankDecoration:
			decoration = child as TankDecoration
	var ok: bool = decoration != null and decoration._shadow_body.visible
	VisualStyle.shadows = false
	await _frames(3)
	ok = ok and not decoration._shadow_body.visible and not decoration._shadow_turret.visible \
			and decoration._outline_body.visible and not light._drawn_shadows
	VisualStyle.shadows = true
	await _frames(3)
	ok = ok and decoration._shadow_body.visible and decoration._shadow_turret.visible and light._drawn_shadows
	player.queue_free()
	light.queue_free()
	return ok


func _check_touch(title: Title) -> bool:
	TouchControls.active = true
	await _frames(3)
	(title.get_node("%SettingsButton") as Button).pressed.emit()
	await get_tree().create_timer(TouchMenuKit.LOCK_SECONDS + 0.15).timeout
	var header: SettingsTouchHeader = null
	for child: Node in _screen.get_children():
		if child is SettingsTouch:
			header = (child as SettingsTouch).header()
	if header == null or not header.row.is_visible_in_tree():
		return false
	var start: bool = header.shadow_button.text == "影：あり"
	header.shadow_button.pressed.emit()
	await _frames(2)
	var saved: GameSettings = GameSettings.new(SETTINGS_PATH)
	saved.read()
	var off: bool = not saved.shadows and not VisualStyle.shadows and header.shadow_button.text == "影：なし"
	header.shadow_button.pressed.emit()
	await _frames(2)
	saved.read()
	var on: bool = saved.shadows and VisualStyle.shadows
	var fits: bool = _fits()
	_screen.close()
	return start and off and on and fits


func _fits() -> bool:
	var content: Control = _screen.get_node("Content") as Control
	var height: float = content.get_combined_minimum_size().y
	if height > float(Constants.STAGE_ROWS * Constants.TILE_SIZE):
		print("  設定画面の高さ %.0f" % height)
		return false
	return true


func _word(ok: bool) -> String:
	return "OK" if ok else "NG"


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _remove_files() -> void:
	for path: String in [SETTINGS_PATH, SAVE_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

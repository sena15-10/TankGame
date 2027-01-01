extends Node
## 設定の「光の演出」（仕様書 4-1・11-4）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・保存: はじめは「ふつう」。書いた値が読み直せて、apply で見た目のスイッチに入る。知らない値は「ふつう」になる
## ・PC: 設定画面のボタンで ふつう → 強め → なし → ふつう と変わり、設定画面は 576px に収まる
## ・光: 値を変えると BattleGlow が描き直し、「強め」では弾の尾が長くなる
## ・タッチ: 見出しの行の「光」のボタンで同じ順に変わって保存され、画面の中身は 576px に収まる

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
## 本物の設定とセーブのファイルを書きかえないよう、確かめる間だけ使うファイル（終わったら消す）。
const SETTINGS_PATH: String = "user://test_light_settings.cfg"
const SAVE_PATH: String = "user://test_light_save.cfg"
## ボタンを押したときに進む順番（はじめの「ふつう」から）。
const ORDER: Array[VisualStyle.Light] = [VisualStyle.Light.STRONG, VisualStyle.Light.OFF, VisualStyle.Light.NORMAL]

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
	var glow: bool = await _check_glow()
	var touch: bool = await _check_touch(title)
	var label: Label = Label.new()
	label.text = "光の演出の確認: 保存 %s / PC %s / 光 %s / タッチ %s" % [_word(save), _word(pc), _word(glow), _word(touch)]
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
	var default_normal: bool = first.light == VisualStyle.Light.NORMAL
	first.light = VisualStyle.Light.OFF
	first.write()
	var second: GameSettings = GameSettings.new(SETTINGS_PATH)
	second.read()
	second.apply()
	var kept: bool = second.light == VisualStyle.Light.OFF and VisualStyle.light == VisualStyle.Light.OFF
	var file: ConfigFile = ConfigFile.new()
	file.set_value(GameSettings.SECTION_DISPLAY, GameSettings.KEY_LIGHT, 99)
	file.save(SETTINGS_PATH)
	var third: GameSettings = GameSettings.new(SETTINGS_PATH)
	third.read()
	third.apply()
	third.write()
	return default_normal and kept and third.light == VisualStyle.Light.NORMAL


func _check_pc(title: Title) -> bool:
	(title.get_node("%SettingsButton") as Button).pressed.emit()
	await _frames(3)
	var button: Button = _screen.get_node("%LightButton") as Button
	var ok: bool = button.text == SettingsScreen.LIGHT_TEXTS[VisualStyle.Light.NORMAL]
	for light: VisualStyle.Light in ORDER:
		button.pressed.emit()
		ok = ok and VisualStyle.light == light and button.text == SettingsScreen.LIGHT_TEXTS[light]
	ok = ok and _fits()
	_screen.close()
	return ok


func _check_glow() -> bool:
	var glow: BattleGlow = BattleGlow.new()
	add_child(glow)
	var ok: bool = true
	for light: VisualStyle.Light in ORDER:
		VisualStyle.light = light
		await _frames(3)
		ok = ok and glow._drawn_light == light
		var trail: int = BattleGlow.STRONG_TRAIL_COUNT if light == VisualStyle.Light.STRONG else BattleGlow.TRAIL_COUNT
		ok = ok and BattleGlow.get_trail_count() == trail
	glow.queue_free()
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
	var ok: bool = header.light_button.text == "光：ふつう"
	for light: VisualStyle.Light in ORDER:
		header.light_button.pressed.emit()
		await _frames(2)
		var saved: GameSettings = GameSettings.new(SETTINGS_PATH)
		saved.read()
		ok = ok and saved.light == light and VisualStyle.light == light \
				and header.light_button.text == "光：%s" % SettingsScreen.LIGHT_TEXTS[light]
	ok = ok and _fits()
	_screen.close()
	return ok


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

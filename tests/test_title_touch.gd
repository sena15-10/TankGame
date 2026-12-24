extends Node
## タッチで遊ぶときのタイトル画面の並べ方（TitleTouchLayout・TitleTouchMenu）の確認用。始まるとすぐ、次のことを
## 自動で調べて OK / NG を出す:
## ・並び: タッチにすると、あそびかた・設定・ステージメイクなどが真ん中から消え、はじめから などが大きくなる。
## 　≡ は左の帯に、メダルは右の帯に出る
## ・メニュー: ≡ で引き出しが開き、「設定」の行で設定画面が開く（引き出しは閉じる）。設定画面の間は ≡ を隠す。
## 　ステージメイクの行も押せる（タッチ用の操作があるため）。「×」と暗い所で閉じる
## ・狭い帯: 帯が狭い窓（16:9）では、≡ はゲームの画面の左上に、メダルは元の場所に出る
## ・PC にもどす: マウスを使ったことにすると、並べ方・大きさ・場所が、タッチにする前とまったく同じにもどる
## タッチかどうかは、画面をさわったときと同じく TouchControls.active で切りかえる。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
## 横長のスマホ（帯が広い）と、16:9 のスマホ（帯が狭い）。
const WIDE_WINDOW: Vector2i = Vector2i(2340, 1080)
const NARROW_WINDOW: Vector2i = Vector2i(1920, 1080)
const SNAPSHOT_PATHS: Array[String] = [
	"%HowToPlayButton", "%SettingsButton", "%StageMakeButton", "%StageSelectButton", "HintLabel", "%StartButton",
	"%ContinueButton", "%SpecialButton", "Menu", "MenuPanel", "MedalPanel",
]
## 本物の設定とセーブのファイルを書きかえないよう、確かめる間だけ使うファイル。
const SETTINGS_PATH: String = "user://test_title_touch_settings.cfg"
const SAVE_PATH: String = "user://test_title_touch_save.cfg"
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null
var _title: Title = null
## PC のときの、ボタンの列の上はしと、うしろの枠の下はし（タッチで大きくしても、この間に入ること）。
var _pc_menu_top: float = 0.0
var _pc_panel_bottom: float = 0.0


func _ready() -> void:
	# 結果の文字は、タイトル画面より手前に出す。
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = false
	get_window().size = WIDE_WINDOW
	_title = TITLE_SCENE.instantiate() as Title
	# 確認用シーンに残って結果を見られるよう、ほかの画面へは移らない設定にする。
	_title.game_scene_path = ""
	_title.stage_maker_scene_path = ""
	_title.tutorial_scene_path = ""
	_title.settings_path = SETTINGS_PATH
	_title.save_path = SAVE_PATH
	# 本物と同じく窓のいちばん上に置く（WideFrame がゲームの画面の箱に合わせるため）。
	get_tree().root.add_child.call_deferred(_title)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	await _frames(6)
	var before: Dictionary = _snapshot()
	_pc_menu_top = _screen_rect(_title.get_node("Menu") as Control).position.y
	_pc_panel_bottom = _screen_rect(_title.get_node("MenuPanel") as Control).end.y
	var layout: Check = _result(await _check_layout(), "並び")
	var menu: Check = _result(await _check_menu(), "メニュー")
	var narrow: Check = _result(await _check_narrow(), "狭い帯")
	var back: Check = _result(await _check_back(before), "PC にもどす")
	_label.text = "タッチのタイトルの確認: 並び %s / メニュー %s / 狭い帯 %s / PC にもどす %s" % [
			CHECK_PLAIN[layout], CHECK_PLAIN[menu], CHECK_PLAIN[narrow], CHECK_PLAIN[back]]
	print(_label.text)


func _check_layout() -> bool:
	await _set_touch(true)
	var moved_hidden: bool = true
	for path: String in ["%HowToPlayButton", "%SettingsButton", "%StageMakeButton", "%StageSelectButton", "HintLabel"]:
		moved_hidden = moved_hidden and not (_title.get_node(path) as CanvasItem).visible
	var start: Button = _title.get_node("%StartButton") as Button
	var big: bool = start.visible and start.size.y >= TitleTouchLayout.BUTTON_HEIGHT
	# 大きくしたボタンが、上の称号の文字や、うしろの枠の外へはみ出さない。
	var menu_rect: Rect2 = _screen_rect(_title.get_node("Menu") as Control)
	big = big and menu_rect.position.y >= _pc_menu_top - 0.5 and menu_rect.end.y <= _pc_panel_bottom
	var game: Rect2 = WideFrame.game_rect(get_viewport())
	var menu_button: Control = _title.get_node("TouchMenuButton") as Control
	var in_left_band: bool = menu_button.visible and _screen_rect(menu_button).end.x <= game.position.x
	var medals_in_band: bool = _screen_rect(_title.get_node("MedalPanel") as Control).position.x >= game.end.x
	if not (moved_hidden and big and in_left_band and medals_in_band):
		print("  並び: 真ん中から消す %s・大きい %s・≡ が左の帯 %s・メダルが右の帯 %s" % [
				moved_hidden, big, in_left_band, medals_in_band])
	return moved_hidden and big and in_left_band and medals_in_band


func _check_menu() -> bool:
	var drawer: TitleTouchMenu = _title.get_node("TitleTouchMenu") as TitleTouchMenu
	var menu_button: Button = _title.get_node("TouchMenuButton") as Button
	var settings: SettingsScreen = _title.get_node("SettingsScreen") as SettingsScreen
	var closed_first: bool = not drawer.visible
	menu_button.pressed.emit()
	await _frames(2)
	var opened: bool = drawer.visible
	var maker_row: Button = drawer.find_child("StageMakeButtonRow", true, false) as Button
	var maker_open: bool = not maker_row.disabled and maker_row.text.strip_edges() == "ステージメイク"
	(drawer.find_child("SettingsButtonRow", true, false) as Button).pressed.emit()
	await _frames(2)
	var to_settings: bool = settings.visible and not drawer.visible and not menu_button.visible
	# 「もどる」と同じ閉じ方（タイトルは、隠れた「設定」ボタンを選ぼうとするが、警告を出さないこと）。
	# 書きこむのは、確かめる間だけ使う設定のファイル。
	settings.close()
	await _frames(2)
	# 閉じた直後は、まだ ≡ を出さない（同じ場所の「もどる」の2回押しで、≡ まで開かないように）。少しして出る。
	var held: bool = not menu_button.visible
	await get_tree().create_timer(TitleTouchLayout.MENU_BUTTON_DELAY + 0.15).timeout
	var button_back: bool = held and menu_button.visible
	menu_button.pressed.emit()
	await _frames(1)
	(drawer.find_child("CloseButton", true, false) as Button).pressed.emit()
	await _frames(1)
	var closed_by_x: bool = not drawer.visible
	menu_button.pressed.emit()
	await _frames(1)
	var tap: InputEventMouseButton = InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	(drawer.get_child(0) as Control).gui_input.emit(tap)
	await _frames(1)
	var closed_by_dim: bool = not drawer.visible
	var ok: bool = closed_first and opened and maker_open and to_settings and button_back and closed_by_x \
			and closed_by_dim
	if not ok:
		print("  メニュー: 最初は閉じている %s・開く %s・ステージメイクも押せる %s・設定へ %s・≡ がもどる %s・× %s・暗い所 %s" % [
				closed_first, opened, maker_open, to_settings, button_back, closed_by_x, closed_by_dim])
	return ok


func _check_narrow() -> bool:
	get_window().size = NARROW_WINDOW
	await _frames(3)
	var game: Rect2 = WideFrame.game_rect(get_viewport())
	var menu_rect: Rect2 = _screen_rect(_title.get_node("TouchMenuButton") as Control)
	var menu_inside: bool = menu_rect.position.x >= game.position.x and menu_rect.position.y >= game.position.y
	var medals_inside: bool = _screen_rect(_title.get_node("MedalPanel") as Control).end.x <= game.end.x + 1.0
	get_window().size = WIDE_WINDOW
	await _frames(3)
	if not (menu_inside and medals_inside):
		print("  狭い帯: ≡ がゲームの画面の中 %s・メダルが元の場所 %s（帯 %.0f）" % [menu_inside, medals_inside,
				game.position.x])
	return menu_inside and medals_inside


func _check_back(before: Dictionary) -> bool:
	await _set_touch(false)
	var after: Dictionary = _snapshot()
	var same: bool = true
	for key: String in before:
		if before[key] != after[key]:
			print("  PC にもどす: %s が %s → %s" % [key, before[key], after[key]])
			same = false
	var hidden: bool = not (_title.get_node("TouchMenuButton") as CanvasItem).visible \
			and not (_title.get_node("TitleTouchMenu") as CanvasItem).visible
	if not hidden:
		print("  PC にもどす: ≡ と引き出しを隠す NG")
	return same and hidden


## PC の並べ方を、あとでくらべられる形で書き出す。
func _snapshot() -> Dictionary:
	var values: Dictionary = {}
	for path: String in SNAPSHOT_PATHS:
		var control: Control = _title.get_node(path) as Control
		values[path] = [control.visible, control.offset_left, control.offset_top, control.offset_right,
				control.offset_bottom, control.custom_minimum_size, control.get_theme_font_size("font_size"), control.scale,
				control.get_theme_constant("separation")]
	return values


func _screen_rect(control: Control) -> Rect2:
	return Rect2(control.get_global_transform_with_canvas().origin, control.size)


func _set_touch(touch: bool) -> void:
	TouchControls.active = touch
	await _frames(3)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG

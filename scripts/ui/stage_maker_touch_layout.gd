class_name StageMakerTouchLayout
extends RefCounted
## タッチのステージメイクの並べ方（仕様書 4-1）。PC の並び（scenes/ui/stage_maker.tscn）は変えず、タッチのときだけ
## 次のようにして、マウスやキーを使ったら、覚えておいた元の値にもどす。
## ・上の段を高くして、メニュー・保存・戻す・やり直す・テストプレイを指の大きさにし、左はしに「<」（もどる）を足す
## ・左の欄（小さいボタン）と「？ 操作一覧（F1）」を隠す（かわりは StageMakerTouchChooser と下の段の説明）
## ・高くした上の段の分だけステージを少し縮め、左に十字キーと「置くもの」、右に「置く」「消す」の場所をあける。
## 　左右の帯（4-4）が広ければ帯も使う。右に場所が取れない画面（帯のない画面）では、「置く」「消す」も左に縦に並べる
## ・メニューや確かめの窓の文字を大きくする（項目が小さいと、指でとなりを押してしまうため）
## ・ステージの名前を、せまい所でも最後まで読めるよう2段にし（StageMakerTitle）、キーの名前の入った文を外す
## スマホでは、画面の角やカメラの穴をよけた範囲（WideFrame.safe_rect）の内側にだけ置く。

## 上の段の高さと、その中のボタンの高さ・文字の大きさ（px）。下の段の高さは、シーンと同じ。
const TOP_HEIGHT: float = 68.0
const BOTTOM_HEIGHT: float = 32.0
const TOP_BUTTON_HEIGHT: float = 58.0
const TOP_FONT_SIZE: int = 20
## 上の段のボタンの幅（ノードの名前 → 幅）。
const TOP_WIDTHS: Dictionary[String, float] = {
	"%FileMenu": 108.0, "%SaveButton": 80.0, "%UndoButton": 80.0, "%RedoButton": 112.0, "%TestPlayButton": 168.0,
}
const BACK_WIDTH: float = 64.0
const BACK_FONT_SIZE: int = 36
## 色の一覧（Tab の一覧）の「✕ 閉じる」の、タッチのときの大きさ。
const CLOSE_SIZE: Vector2 = StageMakerTouchChooser.CLOSE_SIZE
## 窓（メニュー・確かめ）の文字の大きさと、メニューの項目の間のすきま、確かめの窓のボタンの大きさ。
const WINDOW_FONT_SIZE: int = 22
const MENU_ITEM_GAP: int = 22
const DIALOG_BUTTON_SIZE: Vector2 = Vector2(150.0, 56.0)
## タッチでは出さない、メニューの項目の右のキーの名前（キーボードがないため）。
const MENU_KEY_NOTES: Array[String] = ["　Ctrl+S", "　Ctrl+O", "　Esc"]
## 色の一覧の見出し（PC の見出しには「Tab・Esc で閉じる」と書いてあるので、タッチでは外す）。
const PALETTE_TITLE: String = "敵の色をえらぶ"
## 画面のはし・ステージ・部品どうしの間のすきま（px）。
const EDGE: float = 6.0
const GAP: float = 8.0
## 十字キーの1つのボタンの大きさ（いちばん大きいとき・小さいとき）と、左に取っておく幅（十字キーが大きく入る幅）。
const DPAD_KEY_MAX: float = 72.0
const DPAD_KEY_MIN: float = 42.0
const LEFT_WIDTH: float = DPAD_KEY_MAX * 3.0 + GAP
## 右に「置く」「消す」を置くのに要る幅。これより狭ければ、左に縦に並べる。
const RIGHT_MIN_WIDTH: float = 96.0
## 「置くもの」のボタンと、「置く」「消す」の大きさ（幅はここまで。帯が狭ければ、帯の幅に合わせる）。
const TOOL_SIZE: Vector2 = Vector2(170.0, 86.0)
const ACTION_MAX_WIDTH: float = 190.0
const PLACE_HEIGHT: float = 150.0
const ERASE_HEIGHT: float = 100.0
## 左に縦に並べるときの、「置く」の高さの割合（残りが「消す」）。
const STACKED_PLACE_RATIO: float = 0.55

var _maker: StageMaker = null
var _view: Node2D = null
var _top_bar: Control = null
var _top_row: HBoxContainer = null
var _back_button: Button = null
var _look: TouchMenuLook = TouchMenuLook.new()
var _window_theme: Theme = null
var _saved_themes: Dictionary[Window, Theme] = {}
var _menu: PopupMenu = null
var _saved_menu_texts: PackedStringArray = PackedStringArray()
var _palette_title: Label = null
var _title: StageMakerTitle = null
## PC の、ボタンにマウスを乗せたときの説明と、確かめの窓の文（PC にもどすときに使う）。
var _saved_tooltips: Dictionary[Control, String] = {}
var _saved_dialog_texts: Dictionary[AcceptDialog, String] = {}
var _saved_top: float = 0.0
var _saved_view: Transform2D = Transform2D.IDENTITY


func _init(maker: StageMaker) -> void:
	_maker = maker
	_view = maker.get_node(^"View") as Node2D
	_top_bar = maker.get_node(^"Bar/TopBar") as Control
	_top_row = maker.get_node(^"%TopRow") as HBoxContainer
	for path: String in TOP_WIDTHS:
		_look.enlarge([maker.get_node(path) as Button], Vector2(TOP_WIDTHS[path], TOP_BUTTON_HEIGHT), TOP_FONT_SIZE)
	_look.enlarge([maker.get_node(^"Palette").find_child("CloseButton", true, false) as Button], CLOSE_SIZE,
			TOP_FONT_SIZE)
	_look.hide_in_touch([maker.get_node(^"%Side") as CanvasItem, maker.get_node(^"%HelpButton") as CanvasItem])
	_title = _top_row.get_node(^"Title") as StageMakerTitle
	_menu = (maker.get_node(^"%FileMenu") as MenuButton).get_popup()
	for label: Node in maker.get_node(^"Palette").find_children("*", "Label", true, false):
		if (label as Label).text == StageMakerPalette.TITLE_TEXT:
			_palette_title = label as Label


func apply() -> void:
	_look.apply()
	_saved_top = _top_bar.offset_bottom
	_top_bar.offset_bottom = TOP_HEIGHT
	_saved_view = _view.transform
	if _back_button == null:
		_back_button = Button.new()
		_back_button.name = "TouchBackButton"
		_back_button.text = TouchMenuKit.BACK_TEXT
		_back_button.theme = TouchMenuLook.get_theme()
		_back_button.focus_mode = Control.FOCUS_NONE
		_back_button.custom_minimum_size = Vector2(BACK_WIDTH, TOP_BUTTON_HEIGHT)
		_back_button.add_theme_font_size_override(&"font_size", BACK_FONT_SIZE)
		# Esc と同じ「もどる」（保存していない変更があれば、先に確かめる）。
		_back_button.pressed.connect(_maker.ask_back)
	_top_row.add_child(_back_button)
	_top_row.move_child(_back_button, 0)
	for window: Window in _windows():
		_saved_themes[window] = window.theme
		window.theme = _get_window_theme()
		var dialog: AcceptDialog = window as AcceptDialog
		if dialog != null and TouchTexts.TEXTS.has(dialog.dialog_text):
			_saved_dialog_texts[dialog] = dialog.dialog_text
			dialog.dialog_text = TouchTexts.TEXTS[dialog.dialog_text]
	for path: String in TOP_WIDTHS:
		# 説明には「（Ctrl+S）」などのキーの名前が入っていて、指を置いたままにすると出ることがあるので、出さない。
		var button: Control = _maker.get_node(path) as Control
		_saved_tooltips[button] = button.tooltip_text
		button.tooltip_text = ""
	_title.set_touch(true)
	_palette_title.text = PALETTE_TITLE
	_saved_menu_texts.clear()
	for index: int in _menu.item_count:
		var text: String = _menu.get_item_text(index)
		_saved_menu_texts.append(text)
		for note: String in MENU_KEY_NOTES:
			text = text.trim_suffix(note)
		_menu.set_item_text(index, text)


func restore() -> void:
	_look.restore()
	_top_bar.offset_bottom = _saved_top
	_view.transform = _saved_view
	# PC の上の段の並びを、タッチにする前とまったく同じにもどす（足した「<」は外す）。
	_top_row.remove_child(_back_button)
	for window: Window in _saved_themes:
		window.theme = _saved_themes[window]
	_saved_themes.clear()
	for dialog: AcceptDialog in _saved_dialog_texts:
		dialog.dialog_text = _saved_dialog_texts[dialog]
	_saved_dialog_texts.clear()
	for button: Control in _saved_tooltips:
		button.tooltip_text = _saved_tooltips[button]
	_saved_tooltips.clear()
	_title.set_touch(false)
	_palette_title.text = StageMakerPalette.TITLE_TEXT
	for index: int in _saved_menu_texts.size():
		_menu.set_item_text(index, _saved_menu_texts[index])


## 作った部品を片づける（編集画面が消えるとき。上の段から外してある「<」が残らないように）。
func free_parts() -> void:
	if is_instance_valid(_back_button) and not _back_button.is_inside_tree():
		_back_button.free()


## ステージを縮めて置き、十字キー・「置く」「消す」（pad）と「置くもの」のボタン（tool_button）の場所を決める。
## どれも、ゲームの画面の箱の左上を (0, 0) とする座標（帯の中は、マイナスや 832 より大きい値になる）。
func place(viewport: Viewport, pad: StageMakerTouchPad, tool_button: Control) -> void:
	var game: Rect2 = WideFrame.game_rect(viewport)
	var safe: Rect2 = WideFrame.safe_rect(viewport)
	var left: float = maxf(safe.position.x, 0.0) - game.position.x + EDGE
	var right: float = minf(safe.end.x, viewport.get_visible_rect().size.x) - game.position.x - EDGE
	var stage_scale: float = (game.size.y - TOP_HEIGHT - BOTTOM_HEIGHT) / game.size.y
	var stage_width: float = game.size.x * stage_scale
	var free: float = right - left - stage_width
	var stacked: bool = free - LEFT_WIDTH < RIGHT_MIN_WIDTH
	var right_width: float = 0.0 if stacked else minf(free - LEFT_WIDTH, free * 0.5)
	# 上の段と下の段は箱の中にあるので、ステージも箱からはみ出さないようにする。
	var view_x: float = clampf(right - right_width - stage_width, 0.0, game.size.x - stage_width)
	_view.position = Vector2(view_x, TOP_HEIGHT)
	_view.scale = Vector2(stage_scale, stage_scale)
	var bottom: float = game.size.y - BOTTOM_HEIGHT - EDGE
	var column: Rect2 = Rect2(left, TOP_HEIGHT + GAP, view_x - GAP - left, bottom - TOP_HEIGHT - GAP)
	var tool_rect: Rect2 = _centered(column, minf(column.size.x, TOOL_SIZE.x), column.position.y, TOOL_SIZE.y)
	tool_button.position = tool_rect.position
	tool_button.size = tool_rect.size
	var key: float = clampf(column.size.x / 3.0, DPAD_KEY_MIN, DPAD_KEY_MAX)
	var dpad: Rect2 = _centered(column, key * 3.0, bottom - key * 3.0, key * 3.0)
	if stacked:
		var top: float = tool_rect.end.y + GAP
		var height: float = dpad.position.y - GAP - top
		var place_height: float = (height - GAP) * STACKED_PLACE_RATIO
		pad.set_layout(dpad, _centered(column, tool_rect.size.x, top, place_height),
				_centered(column, tool_rect.size.x, top + place_height + GAP, height - GAP - place_height))
		return
	var side: Rect2 = Rect2(view_x + stage_width + GAP, 0.0, right - view_x - stage_width - GAP, 0.0)
	var width: float = minf(side.size.x, ACTION_MAX_WIDTH)
	pad.set_layout(dpad, _centered(side, width, bottom - PLACE_HEIGHT, PLACE_HEIGHT),
			_centered(side, width, bottom - PLACE_HEIGHT - GAP - ERASE_HEIGHT, ERASE_HEIGHT))


## メニューか窓が出ているか（出ている間は、十字キーや「置く」を動かさない）。
func is_window_open() -> bool:
	for window: Window in _windows():
		if window.visible:
			return true
	return false


## column の横のまん中に置いた、幅 width・上 top・高さ height の四角。
static func _centered(column: Rect2, width: float, top: float, height: float) -> Rect2:
	return Rect2(column.position.x + (column.size.x - width) * 0.5, top, width, height)


## 文字を大きくする窓（「メニュー」の項目と、編集画面が出す確かめ・名前・一覧の窓）。
func _windows() -> Array[Window]:
	var windows: Array[Window] = [_menu]
	for node: Node in _maker.find_children("*", "Window", true, false):
		if not windows.has(node as Window):
			windows.append(node as Window)
	return windows


func _get_window_theme() -> Theme:
	if _window_theme == null:
		_window_theme = Theme.new()
		_window_theme.default_font_size = WINDOW_FONT_SIZE
		_window_theme.set_constant(&"v_separation", &"PopupMenu", MENU_ITEM_GAP)
		# 確かめの窓のボタンの大きさは、窓が自分で決め直すので、ボタンにではなく、窓のテーマに入れる。
		_window_theme.set_constant(&"buttons_min_width", &"AcceptDialog", int(DIALOG_BUTTON_SIZE.x))
		_window_theme.set_constant(&"buttons_min_height", &"AcceptDialog", int(DIALOG_BUTTON_SIZE.y))
	return _window_theme

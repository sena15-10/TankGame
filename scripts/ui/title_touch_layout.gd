class_name TitleTouchLayout
extends Node
## タッチで遊ぶとき（スマホなど）のタイトル画面の並べ方（仕様書 4-1）。よく使うボタン（はじめから・つづきから・
## エクストラ・スペシャル）だけを大きくして真ん中に残し、あそびかた・設定・面をえらぶ・ステージメイクは、
## 左上の「≡ メニュー」（TitleTouchMenu）にまとめる。メダルは、右の帯に入る幅があれば帯へ移す。
## PC の並べ方は title.tscn のまま。タッチのときだけ変え、マウスやキーを使ったら、覚えておいた元の値にもどす。
## 使い方: タイトル画面の _ready で、タイトル画面を渡して子に足す。

## ≡ メニューへ移すもの（ノードの場所 → メニューの行の文。行の文が "" なら、行は作らず隠すだけ）。
const MOVED: Dictionary[String, String] = {
	"%HowToPlayButton": "あそびかた",
	"%SettingsButton": "設定",
	"%StageSelectButton": "面をえらぶ（テスト用）",
	"%StageMakeButton": "ステージメイク",
	"HintLabel": "",
	"%UtilityRow": "",
}
## PC では横にならべている段（エクストラ・スペシャル）。タッチでは、縦にならべる。
const MODE_ROW: String = "%ModeRow"
## 大きくして残すボタン。
const MAIN_BUTTONS: Array[String] = ["%StartButton", "%ContinueButton", "%ExtraButton", "%SpecialButton"]
## 指で押しやすい大きさ（ゲームの画面の px。ふつうのスマホで約8mm）。4つ並んでも枠に入る高さにする。
const BUTTON_HEIGHT: float = 66.0
const BUTTON_FONT_SIZE: int = 30
const SEPARATION: int = 12
## ボタンの列の幅（px）。長い「つづきから」が入るように、PC より少し広くする（うしろの枠の幅はそのまま。
## 広げると、右下のメダルに重なるため）。
const MENU_HALF_WIDTH: float = 180.0
## ボタンの列の下はし（画面のまん中からの px）。列は上はしを PC と同じにして、下へだけのばす（上へのびると、
## 称号の文字に重なるため）。4つ並べると、ちょうどこの高さになる。
const MENU_BOTTOM: float = 208.0
const MENU_BUTTON_SIZE: Vector2 = Vector2(84.0, 84.0)
const MENU_CAPTION: String = "メニュー"
const MENU_CAPTION_FONT_SIZE: int = 18
const MENU_CAPTION_HEIGHT: float = 26.0
## 帯やゲームの画面のはしから、部品までのすきま（px）。
const EDGE_MARGIN: float = 16.0
## カメラの穴などから、≡ を離すすきま（px）。
const SAFE_MARGIN: float = 4.0
## メダルを右の帯に入れるとき、ここまでは小さくしてよい（これより小さいと星が見えにくいので、元の場所に残す）。
const MEDAL_MIN_SCALE: float = 0.75
## 重ねた画面を閉じてから ≡ を出すまでの時間（秒）。同じ場所の「もどる」をすばやく2回押して、≡ まで開かないように。
const MENU_BUTTON_DELAY: float = 0.32
## ≡ の3本線の色・太さ・長さ（ボタンの大きさに対する割合）。
const LINE_COLOR: Color = Color(0.25, 0.14, 0.07)
const LINE_WIDTH: float = 7.0
const LINE_LENGTH_RATIO: float = 0.56

## タイトルの上に重ねて出す画面。開いている間は ≡ を隠す（帯の上に残って、重ねて開けてしまわないように）。
const OVERLAYS: Array[String] = ["PlayerSelect", "RideSelect", "DifficultySelect", "SettingsScreen", "%StageSelectPanel",
		"WifiLobby", "MyStages", "LoadScreen", "EnemyBook"]

var _title: Control = null
## いまタッチの並べ方にしてあるか。
var _touch: bool = false
## 重ねた画面を閉じてから、≡ を出すまでの残りの時間（秒）。
var _menu_wait: float = 0.0
## ≡ を置いたときの、カメラの穴などをよけた範囲（変わったら置き直す）。
var _placed_safe: Rect2 = Rect2()
## 元にもどすために覚えておく値。
var _saved_visible: Dictionary[CanvasItem, bool] = {}
## ボタン → [custom_minimum_size, 文字の大きさを上書きしていたか, 文字の大きさ]
var _saved_buttons: Dictionary[Button, Array] = {}
## Menu・MedalPanel の [offset_left, offset_top, offset_right, offset_bottom]。
var _saved_offsets: Dictionary[Control, Array] = {}
var _saved_separation: int = 0
var _saved_row_separation: int = 0
var _menu_button: Button = null
var _menu_caption: Label = null
var _menu: TitleTouchMenu = TitleTouchMenu.new()


func _init(title: Control) -> void:
	name = "TitleTouchLayout"
	_title = title


func _ready() -> void:
	_menu_button = Button.new()
	_menu_button.name = "TouchMenuButton"
	_menu_button.theme = TitleTouchMenu.TITLE_THEME
	_menu_button.size = MENU_BUTTON_SIZE
	_menu_button.focus_mode = Control.FOCUS_NONE
	_menu_button.draw.connect(_draw_lines)
	_menu_button.pressed.connect(_menu.open_menu)
	_menu_caption = Label.new()
	_menu_caption.text = MENU_CAPTION
	_menu_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_caption.add_theme_font_size_override("font_size", MENU_CAPTION_FONT_SIZE)
	_menu_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for path: String in MOVED:
		var target: Button = _title.get_node(path) as Button
		if target != null and not MOVED[path].is_empty():
			var row: Button = _menu.add_row(MOVED[path], target)
			# 面をえらぶ（テスト用）は、PC 版と同じく、エディターで動かしたときだけ出す。
			row.visible = path != "%StageSelectButton" or target.visible
	for node: Control in [_menu_button, _menu_caption, _menu] as Array[Control]:
		node.hide()
		_title.add_child(node)
	get_viewport().size_changed.connect(_place)


func _process(delta: float) -> void:
	var touch: bool = TouchTexts.prefers_touch()
	if touch != _touch:
		_touch = touch
		if touch:
			_apply()
		else:
			_restore()
	if not _touch:
		return
	if WideFrame.safe_rect(get_viewport()) != _placed_safe:
		_place()
	# タイトル画面が、面えらびを閉じたときなどに出しなおすことがあるので、毎フレーム隠しておく。
	for path: String in MOVED:
		(_title.get_node(path) as CanvasItem).hide()
	var covered: bool = false
	for path: String in OVERLAYS:
		# Wi-Fi の部屋の画面は、開くまで作らない。
		var overlay: CanvasItem = _title.get_node_or_null(path) as CanvasItem
		covered = covered or (overlay != null and overlay.visible)
	_menu_wait = MENU_BUTTON_DELAY if covered else maxf(_menu_wait - delta, 0.0)
	_menu_button.visible = _menu_wait <= 0.0
	_menu_caption.visible = _menu_button.visible


func _apply() -> void:
	for path: String in MOVED:
		var item: CanvasItem = _title.get_node(path) as CanvasItem
		_saved_visible[item] = item.visible
		item.hide()
	for path: String in MAIN_BUTTONS:
		var button: Button = _title.get_node(path) as Button
		_saved_buttons[button] = [button.custom_minimum_size, button.has_theme_font_size_override("font_size"),
				button.get_theme_font_size("font_size")]
		button.custom_minimum_size.y = BUTTON_HEIGHT
		button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	for path: String in ["Menu", "MedalPanel"]:
		var control: Control = _title.get_node(path) as Control
		_saved_offsets[control] = [control.offset_left, control.offset_top, control.offset_right, control.offset_bottom]
	var menu: Control = _title.get_node("Menu") as Control
	_saved_separation = menu.get_theme_constant("separation")
	menu.offset_left = -MENU_HALF_WIDTH
	menu.offset_right = MENU_HALF_WIDTH
	menu.offset_bottom = MENU_BOTTOM
	menu.add_theme_constant_override("separation", SEPARATION)
	var mode_row: BoxContainer = _title.get_node(MODE_ROW) as BoxContainer
	_saved_row_separation = mode_row.get_theme_constant("separation")
	mode_row.vertical = true
	mode_row.add_theme_constant_override("separation", SEPARATION)
	_menu_button.show()
	_menu_caption.show()
	_place()


func _restore() -> void:
	_menu.close_menu()
	_menu_button.hide()
	_menu_caption.hide()
	for item: CanvasItem in _saved_visible:
		item.visible = _saved_visible[item]
	for button: Button in _saved_buttons:
		var values: Array = _saved_buttons[button]
		button.custom_minimum_size = values[0]
		if values[1]:
			button.add_theme_font_size_override("font_size", values[2])
		else:
			button.remove_theme_font_size_override("font_size")
	for control: Control in _saved_offsets:
		_set_offsets(control, _saved_offsets[control])
	(_title.get_node("MedalPanel") as Control).scale = Vector2.ONE
	(_title.get_node("Menu") as Control).add_theme_constant_override("separation", _saved_separation)
	var mode_row: BoxContainer = _title.get_node(MODE_ROW) as BoxContainer
	mode_row.vertical = false
	mode_row.add_theme_constant_override("separation", _saved_row_separation)
	_saved_visible.clear()
	_saved_buttons.clear()
	_saved_offsets.clear()


## ≡ とメダルを、帯の幅に合わせて置く。帯が狭ければ、≡ はゲームの画面の左上、メダルは元の場所のまま。
func _place() -> void:
	if not _touch or not is_inside_tree():
		return
	var game: Rect2 = WideFrame.game_rect(get_viewport())
	var band: float = game.position.x
	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var x: float = EDGE_MARGIN
	if band >= MENU_BUTTON_SIZE.x + EDGE_MARGIN * 2.0:
		x = -band + (band - MENU_BUTTON_SIZE.x) * 0.5
	# スマホでは、カメラの穴などをよけた範囲の内側に入れる。
	_placed_safe = WideFrame.safe_rect(get_viewport())
	var safe_corner: Vector2 = _placed_safe.position - game.position + Vector2.ONE * SAFE_MARGIN
	_menu_button.position = Vector2(maxf(x, safe_corner.x), maxf(EDGE_MARGIN, safe_corner.y))
	_menu_caption.position = _menu_button.position + Vector2(-EDGE_MARGIN, MENU_BUTTON_SIZE.y)
	_menu_caption.size = Vector2(MENU_BUTTON_SIZE.x + EDGE_MARGIN * 2.0, MENU_CAPTION_HEIGHT)
	_menu.place(Rect2(-game.position, view_size))
	var medals: Control = _title.get_node("MedalPanel") as Control
	if not _saved_offsets.has(medals):
		return
	_set_offsets(medals, _saved_offsets[medals])
	medals.scale = Vector2.ONE
	if band >= medals.size.x + EDGE_MARGIN:
		medals.position.x = game.size.x + (band - medals.size.x) * 0.5
		return
	# 帯に入るように少しだけ小さくし、帯の下のほうに置く（ふつうのスマホの帯は、メダルの枠より少し狭い）。
	var fit: float = minf(1.0, (band - EDGE_MARGIN) / medals.size.x)
	if fit >= MEDAL_MIN_SCALE:
		medals.scale = Vector2(fit, fit)
		medals.position = Vector2(game.size.x + (band - medals.size.x * fit) * 0.5,
				game.size.y - EDGE_MARGIN - medals.size.y * fit)


func _set_offsets(control: Control, values: Array) -> void:
	control.offset_left = values[0]
	control.offset_top = values[1]
	control.offset_right = values[2]
	control.offset_bottom = values[3]


func _draw_lines() -> void:
	var length: float = MENU_BUTTON_SIZE.x * LINE_LENGTH_RATIO
	var left: float = (MENU_BUTTON_SIZE.x - length) * 0.5
	for i: int in 3:
		var y: float = MENU_BUTTON_SIZE.y * (0.3 + 0.2 * i)
		_menu_button.draw_line(Vector2(left, y), Vector2(left + length, y), LINE_COLOR, LINE_WIDTH)

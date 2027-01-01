class_name RideTouchView
extends Control
## スペシャルの「乗る戦車をえらぶ」画面の、タッチのときだけ出す部品の並び（RideSelectTouch が、はじめてタッチに
## なったときに作る。仕様書 4-1）。ここは見た目と並べ方だけで、押されたらシグナルで知らせる。
## ・色の段: 見出し「乗る戦車をえらぶ」と説明、15色の大きなマス（RideColorCell）を 5列×3段、下に性能の欄
## 　（RideDetailPanel）
## ・どちらの段も、地と見出しは PC と同じ（TuneBackdrop）
## ・相手の段: 見出し「相手をえらぶ」と「乗る戦車：◯」、「50面にいどむ」「ランダムな敵」の大きなカード。
## 　カードの説明は、文の切れ目で改行し、カードの中の幅で折り返す（はみ出さないように）。どちらも先へ進むボタン
## 　なので、同じ紺色
## 並べる場所は、ゲームの画面（832×576）の座標。16:9 の画面では「もどる」がゲームの画面の左上に出るので、その下と
## 右だけを使う（見出しはまん中なので重ならない）。

## 色のマスが押された。
signal cell_pressed(type: String)
## 性能の欄の「これにする」が押された。
signal decide_pressed
## 相手のカードが押された。random_enemies が true なら「ランダムな敵」。
signal card_pressed(random_enemies: bool)

const COLOR_HEADING: String = "乗る戦車をえらぶ"
const COLOR_HINT: String = "もう一度タップするか「これにする」で決まります"
const RIDE_FORMAT: String = "乗る戦車：%s"
## 見出しと、その下の1行（色の段は説明、相手の段は乗る戦車）の、上はし・高さ・字の大きさ（px）。
const HEADING_TOP: float = 8.0
const HEADING_HEIGHT: float = 56.0
const HEADING_FONT_SIZE: int = 40
## 見出しと、その下の1行の左はし（左上の「もどる」より右）。
const HEADER_LEFT: float = 118.0
const HEADER_RIGHT: float = 816.0
const SUB_TOP: float = 72.0
const SUB_HEIGHT: float = 34.0
const SUB_FONT_SIZE: int = 22
const HINT_COLOR: Color = Color(0.85, 0.85, 0.85)
const RIDE_COLOR: Color = Color(1.0, 1.0, 1.0)
## 色のマスの並び。上はしは、16:9 の画面で左上に出る「もどる」（字幕の下はしが 130）より下にする。
const COLUMNS: int = 5
const CELL_GAP: float = 20.0
const GRID_TOP: float = 136.0
## 性能の欄の上はしと高さ（マスの下から、ゲームの画面の下はしの少し上まで）。
const PANEL_TOP: float = 416.0
const PANEL_HEIGHT: float = 154.0
## 相手のカードの説明。PC の説明（RideSelect.STAGES_DETAIL・RANDOM_DETAIL）と同じ文を、文の切れ目で改行したもの
## （カードの幅で自動に折り返すだけだと、「1面」や「そのまま」の途中で切れて読みにくいため）。
const CARD_DETAILS: Array[String] = [
	"本編の50面を、決めた性能で\n1面から戦います",
	"50面の地形と敵の位置は\nそのままで、敵の色だけを\nくじで決めます",
]
## 相手のカードの大きさ・すきま・上はし（見出しの下の残りの、まん中あたり）・中の余白・字の大きさ・名前と説明のすきま。
## 中身は上にそろえる（説明の行数がちがっても、2枚の名前の高さがそろうように）。
const CARD_SIZE: Vector2 = Vector2(392.0, 400.0)
const CARD_GAP: float = 16.0
const CARD_TOP: float = 146.0
const CARD_PADDING: float = 22.0
## カードの上の絵（PC のカードと同じ。RideOpponentCard.draw_art）。
const CARD_ART: Rect2 = Rect2(16.0, 16.0, 360.0, 196.0)
const CARD_TITLE_FONT_SIZE: int = 32
const CARD_DETAIL_FONT_SIZE: int = 24
const CARD_SEPARATION: int = 4

## 見出しの字（絵は _backdrop が描くので、ラベルは隠す。確認用シーンは、字と場所をここで調べる）。
var heading: Label = null
var sub_label: Label = null
## 色の名前 → そのマス（初登場の順）。
var cells: Dictionary[String, RideColorCell] = {}
var panel: RideDetailPanel = null
## [50面にいどむ, ランダムな敵] のカード。
var cards: Array[Button] = []
var _backdrop: TuneBackdrop = TuneBackdrop.new()


## titles はカードの名前（PC のボタンと同じ字）。[50面にいどむ, ランダムな敵] の順。
func _init(titles: Array[String]) -> void:
	name = "TouchRideLayout"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.header_left = HEADER_LEFT
	_backdrop.note_rect = Rect2(HEADER_LEFT, 68.0, HEADER_RIGHT - HEADER_LEFT, 42.0)
	add_child(_backdrop)
	heading = _make_label(HEADING_TOP, HEADING_HEIGHT, HEADING_FONT_SIZE)
	heading.hide()
	sub_label = _make_label(SUB_TOP, SUB_HEIGHT, SUB_FONT_SIZE)
	var game_width: float = WideFrame.GAME_SIZE.x
	var cell_size: Vector2 = RideColorCell.CELL_SIZE
	var left: float = (game_width - COLUMNS * cell_size.x - (COLUMNS - 1) * CELL_GAP) * 0.5
	for type: String in Constants.ENEMY_ORDER:
		if not RideTank.can_ride(type):
			continue
		var colors: Array[Color] = RideTank.body_colors(type)
		var cell: RideColorCell = RideColorCell.new(type, colors[0], colors[1])
		var index: int = cells.size()
		cell.position = Vector2(left + (index % COLUMNS) * (cell_size.x + CELL_GAP),
				GRID_TOP + floori(index / float(COLUMNS)) * (cell_size.y + CELL_GAP))
		cell.pressed.connect(cell_pressed.emit.bind(type))
		add_child(cell)
		cells[type] = cell
	panel = RideDetailPanel.new(Vector2(game_width - left * 2.0, PANEL_HEIGHT))
	panel.position = Vector2(left, PANEL_TOP)
	panel.decide_pressed.connect(decide_pressed.emit)
	add_child(panel)
	var card_left: float = (game_width - CARD_SIZE.x * 2.0 - CARD_GAP) * 0.5
	for index: int in titles.size():
		var card: Button = _make_card(titles[index], CARD_DETAILS[index], index == 1)
		card.name = "TouchStagesCard" if index == 0 else "TouchRandomCard"
		card.position = Vector2(card_left + index * (CARD_SIZE.x + CARD_GAP), CARD_TOP)
		card.pressed.connect(card_pressed.emit.bind(index == 1))
		add_child(card)
		cards.append(card)


## 色の段にする。locked は、まだ乗れない色と、乗れるようになる面。previous の色のマスに「前回」の札を付ける。
func show_colors(locked: Dictionary[String, int], previous: String) -> void:
	_show_texts(COLOR_HEADING, COLOR_HINT, HINT_COLOR)
	for type: String in cells:
		var cell: RideColorCell = cells[type]
		cell.set_locked(locked.has(type), StageMakerUnlocks.unlock_text(locked[type]) if locked.has(type) else "")
		cell.note = DifficultySelect.PREVIOUS_NOTE if type == previous else ""
	_set_step_visible(true)


## 相手の段にする。type は、決まった乗る色。
func show_opponents(type: String) -> void:
	_show_texts(RideSelect.OPPONENT_HEADING, RIDE_FORMAT % Constants.ENEMY_LABELS.get(type, type), RIDE_COLOR)
	_set_step_visible(false)


## type のマスに選んでいる印を付け、性能の欄をその色にする。
func select(type: String) -> void:
	for cell_type: String in cells:
		cells[cell_type].selected = cell_type == type
	if cells.has(type):
		panel.show_type(type, cells[type].unlock_text)


func _show_texts(heading_text: String, sub_text: String, sub_color: Color) -> void:
	heading.text = heading_text
	_backdrop.heading = heading_text
	sub_label.text = sub_text
	sub_label.add_theme_color_override(&"font_color", sub_color)


func _set_step_visible(is_color: bool) -> void:
	for type: String in cells:
		cells[type].visible = is_color
	panel.visible = is_color
	_backdrop.step = 0 if is_color else TuneBackdrop.STEP_LABELS.size() - 1
	_backdrop.queue_redraw()
	for card: Button in cards:
		card.visible = not is_color


func _make_label(top: float, height: float, font_size: int) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = Vector2(HEADER_LEFT, top)
	label.size = Vector2(HEADER_RIGHT - HEADER_LEFT, height)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	add_child(label)
	return label


## 相手のカード（紺のボタン）。上に絵を描く。名前と説明はボタンの字ではなくラベルにして、説明はカードの幅で折り返す。
func _make_card(title: String, detail: String, random: bool) -> Button:
	var card: Button = HudButton.new(HudButton.Look.CARD)
	card.draw.connect(func() -> void: RideOpponentCard.draw_art(card, CARD_ART, random))
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = CARD_SIZE
	card.size = CARD_SIZE
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "Texts"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.add_theme_constant_override(&"separation", CARD_SEPARATION)
	box.position = Vector2(CARD_PADDING, CARD_ART.end.y + 8.0)
	box.size = Vector2(CARD_SIZE.x - CARD_PADDING * 2.0, CARD_SIZE.y - box.position.y - 8.0)
	for index: int in 2:
		var label: Label = Label.new()
		label.name = "Title" if index == 0 else "Detail"
		label.text = title if index == 0 else detail
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override(&"font_size", CARD_TITLE_FONT_SIZE if index == 0 else CARD_DETAIL_FONT_SIZE)
		label.add_theme_color_override(&"font_color", Color.WHITE if index == 0 else HudArt.SOFT_TEXT)
		if index == 1:
			# 改行した行が長すぎたときのために、折り返す幅もはっきり決めておく（決めないと、1文字ずつの細い列に
			# なったり、カードからはみ出したりする）。
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.custom_minimum_size.x = box.size.x
		box.add_child(label)
	card.add_child(box)
	return card

class_name StageMakerHelp
extends Control
## ステージメイクの「操作一覧」。F1 キーか、下の段の「？ 操作一覧」で、画面の真ん中に全部の操作とキーの表を出す。
## 下の段の説明には、いま選んでいる部品の操作しか出さないので、ほかのキー（保存・読み込みなど）はここで分かるようにする。
## どこかをクリック・F1・Esc で閉じる（Esc でステージ一覧へもどってしまわないよう、閉じるだけにする）。

## 表に出す、仲間ごとの見出しと「キー」「すること」の組。
const SECTIONS: Array[Dictionary] = [
	{"title": "マウス", "rows": [
		["左クリック", "選んだものを置く"], ["右クリック", "消す"], ["押したまま動かす", "続けて置く・消す"],
		["X のあと左ドラッグ", "四角の中をまとめて消す"],
	]},
	{"title": "選ぶ", "rows": [
		["1・2・3", "木の壁・赤い壁・穴"], ["X", "消す（左クリックでも消せる）"], ["4〜7", "1P〜4P のスタート位置"],
		["E", "敵の色（小さな一覧）"], ["Tab", "敵の色（大きな一覧）"],
	]},
	{"title": "ステージ", "rows": [
		["Enter", "テストプレイ"], ["Ctrl+Z", "戻す"], ["Ctrl+Y", "やり直す"], ["Ctrl+S", "保存"],
		["Ctrl+O", "読み込み"], ["Esc", "ステージ一覧へもどる"], ["F1", "この一覧を開く・閉じる"],
		["「全部消す」", "置いた物を全部消す（部品のタブ）"], ["メニュー", "元のステージを借りる"],
	]},
]
## 画面にかける暗い幕と、表の地の色・縁。
const DIM_COLOR: Color = Color(0.0, 0.0, 0.0, 0.55)
const PANEL_COLOR: Color = Color(0.12, 0.11, 0.1, 0.97)
const EDGE_COLOR: Color = Color(0.5, 0.47, 0.42)
const PANEL_MARGIN: float = 16.0
## 文字の大きさと色。キーは目立つ黄色、見出しはうすい色。
const TITLE_FONT_SIZE: int = 18
const HEADER_FONT_SIZE: int = 13
const ROW_FONT_SIZE: int = 15
const KEY_COLOR: Color = Color(1.0, 0.85, 0.35)
const HEADER_COLOR: Color = Color(0.75, 0.71, 0.64)
const KEY_COLUMN_WIDTH: float = 150.0
const COLUMN_GAP: int = 28
const ROW_GAP: int = 4


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 表を開いている間は、後ろのステージにクリックを通さない（閉じるつもりのクリックで、部品を置かないように）。
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = DIM_COLOR
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.add_child(_make_panel())


func open() -> void:
	visible = true


func close() -> void:
	visible = false


func toggle() -> void:
	visible = not visible


func _gui_input(event: InputEvent) -> void:
	var button_event: InputEventMouseButton = event as InputEventMouseButton
	if button_event != null and button_event.pressed:
		accept_event()
		close()


func _make_panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "HelpPanel"
	# 表の上のクリックも、この画面（Help）まで届けて閉じる（表がクリックを止めると、閉じられなくなるため）。
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = PANEL_COLOR
	box.border_color = EDGE_COLOR
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(PANEL_MARGIN)
	panel.add_theme_stylebox_override(&"panel", box)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", ROW_GAP * 2)
	column.add_child(_make_label("操作一覧（F1・Esc・クリックで閉じる）", TITLE_FONT_SIZE, Color.WHITE))
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", COLUMN_GAP)
	# マウスと「選ぶ」を左の列、「ステージ」を右の列にして、縦に長くなりすぎないようにする。
	var left: VBoxContainer = _make_column()
	var right: VBoxContainer = _make_column()
	for index: int in SECTIONS.size():
		_add_section(right if index == SECTIONS.size() - 1 else left, SECTIONS[index])
	columns.add_child(left)
	columns.add_child(right)
	column.add_child(columns)
	panel.add_child(column)
	return panel


func _make_column() -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", ROW_GAP)
	return column


func _add_section(column: VBoxContainer, section: Dictionary) -> void:
	column.add_child(_make_label(section["title"], HEADER_FONT_SIZE, HEADER_COLOR))
	for row: Array in section["rows"]:
		var line: HBoxContainer = HBoxContainer.new()
		var key: Label = _make_label(row[0], ROW_FONT_SIZE, KEY_COLOR)
		key.custom_minimum_size = Vector2(KEY_COLUMN_WIDTH, 0.0)
		line.add_child(key)
		line.add_child(_make_label(row[1], ROW_FONT_SIZE, Color.WHITE))
		column.add_child(line)


func _make_label(text_value: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label

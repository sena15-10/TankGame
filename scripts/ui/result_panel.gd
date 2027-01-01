class_name ResultPanel
extends Control
## リザルト画面の、記録の後ろの板（仕様書 4-3）。金色のふち、見出しの帯、記録の行の下地と、左の大きな到達ステージを描く。
## 文字とボタンは ResultScreen の部品のままで、その場所に合わせて描くだけなので、行が増えても板が合わせて大きくなる。

const PANEL_COLOR: Color = Color(0.07, 0.085, 0.15, 0.97)
const CLEAR_HEADER_COLOR: Color = Color(0.72, 0.45, 0.08)
const ROW_COLOR: Color = Color(1.0, 1.0, 1.0, 0.07)
const PADDING: Vector2 = Vector2(26.0, 20.0)
const BORDER_WIDTH: float = 5.0
## 見出しの帯を、字の下へどれだけ広げるか（px）。
const HEADER_MARGIN: float = 8.0
const ROW_MARGIN: Vector2 = Vector2(12.0, 2.0)
## 板と、画面のはしとの間（px）。
const SCREEN_MARGIN: float = 6.0
const NUMBER_CAPTION: String = "到達ステージ"
const NUMBER_FONT_SIZE: int = 104
const CAPTION_FONT_SIZE: int = 17
## 左に大きな番号を出すときの、記録の左にあける幅（px）。
const NUMBER_WIDTH: float = 230.0

## 左に大きく出す面の番号（["STAGE", "05"]）。空なら出さない。
var number: PackedStringArray = PackedStringArray()
var cleared: bool = false
var _content: VBoxContainer = null
var _heading: Label = null
var _records: GridContainer = null


func _init(content: VBoxContainer, heading: Label, records: GridContainer) -> void:
	name = "ResultPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content = content
	_heading = heading
	_records = records
	# 部品は、並べ直したあとで場所が決まるので、そのたびに描き直す。
	for container: Container in [content, records] as Array[Container]:
		container.sort_children.connect(queue_redraw)


func _process(_delta: float) -> void:
	# タッチでは、出てすぐの間うすく出す（ResultScreenTouch）ので、板も同じ濃さにする。
	modulate = _content.modulate


func _draw() -> void:
	var inner: Rect2 = Rect2()
	for child: Node in _content.get_children():
		var control: Control = child as Control
		if control != null and control.visible:
			var rect: Rect2 = _local_rect(control)
			inner = rect if not inner.has_area() else inner.merge(rect)
	if not inner.has_area():
		return
	var panel: Rect2 = inner.grow_individual(PADDING.x, PADDING.y, PADDING.x, PADDING.y)
	panel = panel.intersection(Rect2(Vector2.ZERO, size).grow(-SCREEN_MARGIN - BORDER_WIDTH))
	draw_rect(panel.grow(BORDER_WIDTH), HudArt.GOLD)
	draw_rect(panel, PANEL_COLOR)
	var header: Rect2 = Rect2(panel.position, Vector2(panel.size.x, _local_rect(_heading).end.y + HEADER_MARGIN - panel.position.y))
	draw_rect(header, CLEAR_HEADER_COLOR if cleared else HudArt.RED)
	draw_rect(Rect2(header.position.x, header.end.y, header.size.x, 3.0), HudArt.GOLD)
	_draw_rows()
	if not number.is_empty():
		_draw_number()


## 記録の1行ずつに、うすい下地を敷く（タッチでは、名前と値の2組で1行）。
func _draw_rows() -> void:
	var row: Rect2 = Rect2()
	var column: int = 0
	for child: Node in _records.get_children():
		var control: Control = child as Control
		if not control.visible:
			continue
		row = _local_rect(control) if column == 0 else row.merge(_local_rect(control))
		column += 1
		if column == 2:
			draw_rect(row.grow_individual(ROW_MARGIN.x, ROW_MARGIN.y, ROW_MARGIN.x, ROW_MARGIN.y), ROW_COLOR)
			column = 0


func _draw_number() -> void:
	var records: Rect2 = _local_rect(_records)
	var center: Vector2 = Vector2(_local_rect(_content).position.x + (NUMBER_WIDTH - 20.0) * 0.5, records.get_center().y)
	HudArt.draw_text(self, NUMBER_CAPTION, center + Vector2(0.0, -58.0), CAPTION_FONT_SIZE, HudArt.SOFT_TEXT, 0.5)
	HudArt.draw_text(self, number[1], center + Vector2(-6.0, 44.0), NUMBER_FONT_SIZE, HudArt.GOLD, 0.5, 0.14)
	HudArt.draw_text(self, number[0], center + Vector2(0.0, 74.0), CAPTION_FONT_SIZE, HudArt.GOLD, 0.5, 0.14)


func _local_rect(control: Control) -> Rect2:
	return Rect2(control.global_position - global_position, control.size)

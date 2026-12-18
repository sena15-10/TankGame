class_name StageMakerOverlay
extends Node2D
## ステージメイクの編集画面で、ステージの上に重ねて出す印。
## ・スタート位置: 色つきの丸と「1P」などの文字
## ・敵: 本編の開始表示と同じ戦車の絵（StageIntro.TankIcon）。色も本編と同じ
## ・マス目の線（床のマスの間だけ。5マスごとに少し濃くして、数えやすくする）
## ・マウスが乗っているマスの枠と、そこに置く部品の下見（半透明）。消している間は赤い「×」
## ・置けない（消せない）マスでは、下見のかわりに赤い「禁止」の印（クリックする前に分かるように）
## 壁・赤い壁・穴・床は、この下の Stage が本編と同じ描き方で描く。

## スタート位置の印の色（仕様書 8-1: 1P 青緑、2P 桃、3P 金色、4P 紺）。
const START_COLORS: Array[Color] = [
	Color(0.2, 0.75, 0.7), Color(0.95, 0.45, 0.7), Color(0.9, 0.75, 0.2), Color(0.15, 0.2, 0.5),
]
## スタート位置の印（丸）の半径と縁の太さ（px）、文字の大きさと縁の太さ。
const START_RADIUS: float = 12.0
const START_OUTLINE_WIDTH: float = 2.0
const START_OUTLINE_COLOR: Color = Color(0.05, 0.05, 0.05)
const START_FONT_SIZE: int = 13
const START_FONT_OUTLINE: int = 3
## 敵の絵の大きさ（px）。1マス（32px）に収まり、となりのマスの絵とくっつかない大きさ。
const ENEMY_ICON_SIZE: Vector2 = Vector2(26.0, 26.0)
## まだ使えない色の絵の色。どの色も同じ灰色にする（もとの色の明るさを残すと、暗い赤のダークレッドが「黒」より
## 黒くなり、橙や金は「灰」とそっくりになって、ほかの色とまちがえるため）。
const LOCKED_ICON_COLOR: Color = Color(0.6, 0.6, 0.6)
## まだ使えない色の絵にかける暗さ。白いふちも一緒に暗くして、使える「灰」の絵と見分けられるようにする。
const LOCKED_ICON_DIM: Color = Color(0.62, 0.65, 0.72)
## マウスが乗っているマスに出す枠の色と太さ（px）。
## 明るい床でも暗い穴の上でも見えるよう、白い枠の外に黒い縁を付ける。
const CURSOR_COLOR: Color = Color(1.0, 1.0, 1.0, 0.95)
const CURSOR_EDGE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.7)
const CURSOR_WIDTH: float = 2.0
const CURSOR_EDGE_WIDTH: float = 4.0
## 下見の濃さ（0〜1）。下にある床や壁が少し透けて見えるくらい。
const PREVIEW_ALPHA: float = 0.6
## 消している間の、マウスの位置の色（赤い×）と、×の太さ・マスの端からのすきま（px）。
const ERASE_COLOR: Color = Color(1.0, 0.3, 0.25)
const ERASE_FILL_ALPHA: float = 0.25
const ERASE_CROSS_WIDTH: float = 3.0
const ERASE_CROSS_MARGIN: float = 7.0
## 床の模様を少し落ち着かせるための、床の地の色の重ね（濃さ 0〜1）。
## 床の板の継ぎ目はマスとずれているので、そのままだとマス目の線とまぎれて数えにくいため。
const FLOOR_CALM_COLOR: Color = Color(FloorPainter.BASE_COLOR, 0.55)
## 置けないマスの印（丸に斜めの線）の色・半径・太さと、マスに重ねる暗い色。
## 下にある 1P の印などが透けて見えるよう、うすく重ねる（何があるから置けないのかが分かるように）。
const BLOCKED_COLOR: Color = Color(1.0, 0.25, 0.2)
const BLOCKED_FILL_COLOR: Color = Color(0.1, 0.1, 0.1, 0.3)
const BLOCKED_RADIUS: float = 10.0
const BLOCKED_WIDTH: float = 3.0
const BLOCKED_ARC_POINTS: int = 24
## マス目の線の色。5マスごとの線は少し濃くする（例: 1P から右へ 10 マス、が線を2本数えて分かる）。
const GRID_COLOR: Color = Color(0.0, 0.0, 0.0, 0.26)
const GRID_MAJOR_COLOR: Color = Color(0.0, 0.0, 0.0, 0.5)
const GRID_MAJOR_STEP: int = 5
const GRID_WIDTH: float = 1.0
const GRID_MAJOR_WIDTH: float = 1.5

## マウスが乗っているマス（ステージの外なら StageEdit.NO_CELL）。
var hover_cell: Vector2i = StageEdit.NO_CELL:
	set(value):
		if value != hover_cell:
			hover_cell = value
			queue_redraw()

## マウスの位置に出す下見の色と、丸（スタート位置）か四角か。透明なら下見を出さない。
var preview_color: Color = Color.TRANSPARENT:
	set(value):
		preview_color = value
		queue_redraw()
var preview_round: bool = false
## 右クリックで消している最中か（マウスの位置を赤い×にする）。
var erasing: bool = false:
	set(value):
		if value != erasing:
			erasing = value
			queue_redraw()

## 「消す」で四角くドラッグしている間の、消す範囲（マス）。大きさが 0 なら出さない。
var erase_rect: Rect2i = Rect2i():
	set(value):
		if value != erase_rect:
			erase_rect = value
			queue_redraw()

## マウスが乗っているマスに、いまの部品を置けない（消している間は消せない）か。
var blocked: bool = false:
	set(value):
		if value != blocked:
			blocked = value
			queue_redraw()

var _data: StageData = null
## 壁（木・赤）があるマス。マス目の線を、壁の上に引かないために使う。
var _solid: Dictionary[Vector2i, bool] = {}
## 穴のマス（床の模様を落ち着かせる重ねを、穴の上には描かないため）。
var _holes: Dictionary[Vector2i, bool] = {}
var _enemy_icons: Array[Control] = []
## 敵の色は、敵のシーンを作って調べるので、1回調べたら覚えておく（[前の色, 後ろの色]）。
static var _enemy_colors: Dictionary[String, Array] = {}


## 敵の種類の絵を作る（部品の欄のボタンにも同じ絵を使う）。
## gray なら、どの色も同じ灰色の絵にする（ステージメイクで、まだ使えない色を表すため）。
static func make_enemy_icon(type: String, icon_size: Vector2, gray: bool = false) -> Control:
	if not _enemy_colors.has(type):
		_enemy_colors[type] = [World.get_enemy_color(type), World.get_enemy_rear_color(type)]
	var colors: Array = _enemy_colors[type]
	var front: Color = LOCKED_ICON_COLOR if gray else colors[0] as Color
	var rear: Color = LOCKED_ICON_COLOR if gray else colors[1] as Color
	var icon: Control = StageIntro.TankIcon.new(front, rear)
	if gray:
		icon.modulate = LOCKED_ICON_DIM
	icon.custom_minimum_size = icon_size
	icon.size = icon_size
	return icon


## 敵の種類の、前の色（下見の色に使う）。
static func enemy_color(type: String) -> Color:
	if not _enemy_colors.has(type):
		_enemy_colors[type] = [World.get_enemy_color(type), World.get_enemy_rear_color(type)]
	return _enemy_colors[type][0] as Color


## data の今の中身に合わせて、印を出し直す。
func show_data(data: StageData) -> void:
	_data = data
	_solid.clear()
	for cell: Vector2i in data.wall_cells:
		_solid[cell] = true
	for cell: Vector2i in data.breakable_cells:
		_solid[cell] = true
	_holes.clear()
	for cell: Vector2i in data.hole_cells:
		_holes[cell] = true
	for icon: Control in _enemy_icons:
		remove_child(icon)
		icon.queue_free()
	_enemy_icons.clear()
	for index: int in data.enemy_cells.size():
		var icon: Control = make_enemy_icon(data.enemy_types[index], ENEMY_ICON_SIZE)
		icon.position = StageData.cell_to_position(data.enemy_cells[index]) - ENEMY_ICON_SIZE * 0.5
		add_child(icon)
		_enemy_icons.append(icon)
	queue_redraw()


func _draw() -> void:
	if _data == null:
		return
	_draw_grid()
	var font: Font = ThemeDB.fallback_font
	for index: int in _data.player_starts.size():
		var cell: Vector2i = _data.player_starts[index]
		if cell == StageEdit.NO_CELL:
			continue
		var center: Vector2 = StageData.cell_to_position(cell)
		draw_circle(center, START_RADIUS + START_OUTLINE_WIDTH, START_OUTLINE_COLOR)
		draw_circle(center, START_RADIUS, START_COLORS[index])
		var text: String = "%dP" % (index + 1)
		var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, START_FONT_SIZE)
		# 文字の位置は、文字の下の線（ベースライン）で決まるので、高さの半分から少し上げて真ん中にそろえる。
		var text_position: Vector2 = center + Vector2(-text_size.x / 2.0, font.get_ascent(START_FONT_SIZE) / 2.0 - 1.0)
		draw_string_outline(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
				START_FONT_SIZE, START_FONT_OUTLINE, START_OUTLINE_COLOR)
		draw_string(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, START_FONT_SIZE)
	if erase_rect.has_area():
		_draw_erase_rect()
	elif hover_cell != StageEdit.NO_CELL:
		_draw_cursor()


## 四角くドラッグして消す範囲を、赤くうすくぬって、赤い枠で囲む（離すと、この中が全部消えることが分かるように）。
func _draw_erase_rect() -> void:
	var tile: float = float(Constants.TILE_SIZE)
	var rect: Rect2 = Rect2(Vector2(erase_rect.position) * tile, Vector2(erase_rect.size) * tile)
	draw_rect(rect, Color(ERASE_COLOR, ERASE_FILL_ALPHA))
	draw_rect(rect, CURSOR_EDGE_COLOR, false, CURSOR_EDGE_WIDTH)
	draw_rect(rect, ERASE_COLOR, false, CURSOR_WIDTH)


## となりあうマス a と b の間に、マス目の線を引くか（どちらもステージの中の床か穴のときだけ）。
func is_grid_line(a: Vector2i, b: Vector2i) -> bool:
	return (StageEdit.is_inside(a) and StageEdit.is_inside(b)
			and not _solid.has(a) and not _solid.has(b))


## 床の模様を少し落ち着かせてから、床のマスどうしの間にだけ、マス目の線を引く（壁の上に線を引くと、壁の立体の見た目がくずれるため）。
## 線は、マスの上の辺と左の辺を、上・左のマスも床のときだけ引く（同じ線を2回引いて濃くならないように）。
func _draw_grid() -> void:
	var tile: float = float(Constants.TILE_SIZE)
	var minor: PackedVector2Array = PackedVector2Array()
	var major: PackedVector2Array = PackedVector2Array()
	for y: int in Constants.STAGE_ROWS:
		for x: int in Constants.STAGE_COLS:
			var cell: Vector2i = Vector2i(x, y)
			if _solid.has(cell):
				continue
			var corner: Vector2 = Vector2(cell) * tile
			if not _holes.has(cell):
				draw_rect(Rect2(corner, Vector2(tile, tile)), FLOOR_CALM_COLOR)
			if is_grid_line(cell, cell + Vector2i.UP):
				var lines: PackedVector2Array = major if y % GRID_MAJOR_STEP == 0 else minor
				lines.append_array([corner, corner + Vector2(tile, 0.0)])
			if is_grid_line(cell, cell + Vector2i.LEFT):
				var lines: PackedVector2Array = major if x % GRID_MAJOR_STEP == 0 else minor
				lines.append_array([corner, corner + Vector2(0.0, tile)])
	if not minor.is_empty():
		# 縮めて置くと、1px の線が画面で 1px より細くなり、線が画素の境目にぴったり乗ると消えてしまう
		# （0.875 倍だと線の位置が整数の px になり、細い線がまったく描かれなかった）。画面で 1px 以上になる太さにする。
		var scale_x: float = absf(get_global_transform().get_scale().x)
		var width: float = maxf(GRID_WIDTH, 1.0 / scale_x) if scale_x > 0.0 else GRID_WIDTH
		draw_multiline(minor, GRID_COLOR, width)
	if not major.is_empty():
		draw_multiline(major, GRID_MAJOR_COLOR, GRID_MAJOR_WIDTH)


## マウスの位置のマスに、枠と下見（消しているときは赤い×）を描く。
func _draw_cursor() -> void:
	var tile: float = float(Constants.TILE_SIZE)
	var rect: Rect2 = Rect2(Vector2(hover_cell) * tile, Vector2(tile, tile))
	if blocked:
		_draw_blocked(rect)
		return
	if erasing:
		draw_rect(rect, Color(ERASE_COLOR, ERASE_FILL_ALPHA))
		var inner: Rect2 = rect.grow(-ERASE_CROSS_MARGIN)
		draw_line(inner.position, inner.end, ERASE_COLOR, ERASE_CROSS_WIDTH, true)
		draw_line(Vector2(inner.end.x, inner.position.y), Vector2(inner.position.x, inner.end.y),
				ERASE_COLOR, ERASE_CROSS_WIDTH, true)
		draw_rect(rect, CURSOR_EDGE_COLOR, false, CURSOR_EDGE_WIDTH)
		draw_rect(rect, ERASE_COLOR, false, CURSOR_WIDTH)
		return
	if preview_color.a > 0.0:
		var color: Color = Color(preview_color, PREVIEW_ALPHA)
		if preview_round:
			draw_circle(rect.get_center(), START_RADIUS, color, true, -1.0, true)
		else:
			draw_rect(rect.grow(-1.0), color)
	draw_rect(rect, CURSOR_EDGE_COLOR, false, CURSOR_EDGE_WIDTH)
	draw_rect(rect, CURSOR_COLOR, false, CURSOR_WIDTH)


## 置けないマスの印。丸と、左上から右下への斜めの線（「禁止」の形）。
func _draw_blocked(rect: Rect2) -> void:
	var center: Vector2 = rect.get_center()
	draw_rect(rect, BLOCKED_FILL_COLOR)
	draw_arc(center, BLOCKED_RADIUS, 0.0, TAU, BLOCKED_ARC_POINTS, BLOCKED_COLOR, BLOCKED_WIDTH, true)
	var slash: Vector2 = Vector2(BLOCKED_RADIUS, BLOCKED_RADIUS) * cos(PI / 4.0)
	draw_line(center - slash, center + slash, BLOCKED_COLOR, BLOCKED_WIDTH, true)
	draw_rect(rect, CURSOR_EDGE_COLOR, false, CURSOR_EDGE_WIDTH)
	draw_rect(rect, BLOCKED_COLOR, false, CURSOR_WIDTH)

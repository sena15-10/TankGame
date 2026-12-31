class_name WallDarkStyle
extends RefCounted
## 41〜50面の壁の見た目。つやのある黒い壁のかたまりの外まわりに、青白く光る細い縁を回す。
## 40面までの「色をぬった積み木」から雰囲気を変えて、強い敵と戦う最後の場所に来たと感じさせるため。
## 1マスごとに枠を付けると、つながった壁が小さな箱の並びに見えてしまうので、縁は「かたまりの外まわり」にだけ描く。
## 縁の形はとなりのマスで変わるので、画像には描きこまず、ここで図形として描く（画像を使わないときも同じ縁が出る）。
## 赤い壁（レンガ）は40面までと同じまま変えない（「赤いレンガは壊せる」というルールをそのまま通じさせるため）。
## 当たり判定には関わらない。WallPainter が形・高さ・影を描き、そのあと Stage がこの縁を重ねる。

## この床の番号（FloorPainter.FLOOR_TEXTURES の番号）から先の面で、黒い壁にする。4 は 41〜50面。
const FIRST_AREA: int = 4

## 上の面の表面の画像（tools/make_wall_textures.py で作る。256×256、つなぎ目なし）。
const TEXTURE: Texture2D = preload("res://assets/textures/wall_dark.png")
## 外周の枠は、同じ画像をこの色でさらに暗くして貼る（中の壁と枠を見分けるため）。
const FRAME_TEXTURE_SHADE: Color = Color(0.70, 0.66, 0.68)

## 中の壁（地形の記号 #）。画像を使わないときも、この色で同じ明るさに見せる。
const TOP_COLOR: Color = Color(0.13, 0.14, 0.18)
const SIDE_COLOR: Color = Color(0.07, 0.07, 0.10)
const EDGE_COLOR: Color = Color(0.02, 0.02, 0.03)
const HIGHLIGHT_COLOR: Color = Color(0.30, 0.34, 0.42)
## 外周の枠。
const FRAME_TOP_COLOR: Color = Color(0.09, 0.09, 0.12)
const FRAME_SIDE_COLOR: Color = Color(0.05, 0.05, 0.07)
const FRAME_EDGE_COLOR: Color = Color(0.02, 0.02, 0.03)
const FRAME_HIGHLIGHT_COLOR: Color = Color(0.22, 0.25, 0.32)

## 光る縁の色と太さ（px）。縁は、WallPainter が描く暗い外ふち（EDGE_WIDTH）のすぐ内側に入れる。
const GLOW_COLOR: Color = Color(0.55, 0.80, 0.95)
const GLOW_WIDTH: float = 2.0
const GLOW_INSET: float = WallPainter.EDGE_WIDTH
## 縁のまわりのぼんやりした光。外側ほどうすくなるように、広げる幅（px）と色を順に重ねる。
## 広げすぎると壁の外の床までにじむので、縁の内側のすき間（GLOW_INSET）より広げない。
const HALO_SPREADS: PackedFloat32Array = [2.0, 1.0]
const HALO_COLORS: PackedColorArray = [Color(0.55, 0.80, 0.95, 0.14), Color(0.55, 0.80, 0.95, 0.24)]

const DIAGONALS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]


## この面の木の壁（#）を、黒い壁として描くか。ステージメイクの面（番号なし）は40面までと同じ壁にする。
## 壁の見た目の番号（StageData.wall_style）。ステージメイクの「壁」の一覧も、この順に並べる。
const WALL_NORMAL: int = 0
const WALL_DARK: int = 1
## 壁の見た目の名前と、どの面で使うか（ステージメイクの「壁」の一覧に出す）。
const WALL_STYLE_NAMES: Array[String] = ["ふつうの壁", "黒い壁"]
const WALL_STYLE_STAGES: Array[String] = ["1〜40面", "41〜50面"]
## 自作ステージのファイルに書く、壁の名前（英語の小文字。床の名前と同じ書き方）。
const WALL_STYLE_KEYS: Array[String] = ["normal", "dark"]


## data の木の壁を、黒い壁で描くか。壁を選んだステージはその壁、選んでいなければ床に合わせ、
## 床も選んでいなければ面の番号で決める（41〜50面なら黒）。
static func uses_dark(data: StageData) -> bool:
	if data.wall_style >= 0:
		return data.wall_style == WALL_DARK
	if data.floor_area >= 0:
		# ステージメイクだけの床（本編の床より後ろの番号）は、ふつうの壁にする。エクストラの道路は黒い壁。
		return (data.floor_area >= FIRST_AREA and data.floor_area < FloorPainter.MAIN_FLOOR_COUNT
				or ExtraRoadStyle.applies_to(data))
	return applies_to(data.stage_number)


## data の壁の見た目の番号（WALL_NORMAL か WALL_DARK）。選んでいないときは、床や面の番号から決まるほう。
static func style_of(data: StageData) -> int:
	return WALL_DARK if uses_dark(data) else WALL_NORMAL


static func applies_to(stage_number: int) -> bool:
	return stage_number >= GameStart.FIRST_STAGE and FloorPainter.area_of(stage_number) >= FIRST_AREA


## wall_cells（木の壁）のかたまりの外まわりに光る縁を描く。壁を全部描いたあとに呼ぶ
## （先に描くと、となりのマスの壁に縁の光が上書きされてしまうため）。
## solid は木の壁と赤い壁を合わせたマス（手前の横の面があるかを調べるのに使う）。
static func draw_glow_edges(canvas: CanvasItem, wall_cells: Array[Vector2i],
		solid: Dictionary[Vector2i, bool]) -> void:
	var walls: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in wall_cells:
		walls[cell] = true
	var rects: Array[Rect2] = []
	for cell: Vector2i in wall_cells:
		_add_cell_rects(rects, cell, walls, solid)
	for layer: int in HALO_SPREADS.size():
		for rect: Rect2 in rects:
			canvas.draw_rect(rect.grow(HALO_SPREADS[layer]), HALO_COLORS[layer])
	for rect: Rect2 in rects:
		canvas.draw_rect(rect, GLOW_COLOR)


## 1マスぶんの縁（細い長方形）を rects に足す。
static func _add_cell_rects(rects: Array[Rect2], cell: Vector2i, walls: Dictionary[Vector2i, bool],
		solid: Dictionary[Vector2i, bool]) -> void:
	var tile: float = float(Constants.TILE_SIZE)
	var origin: Vector2 = Vector2(cell) * tile
	var top_height: float = _top_height(cell, solid)
	var open_up: bool = not _same(cell + Vector2i.UP, cell, walls)
	var open_left: bool = not _same(cell + Vector2i.LEFT, cell, walls)
	var open_right: bool = not _same(cell + Vector2i.RIGHT, cell, walls)
	# 縁が外に開いた辺で止まるよう、はしを縁の内側までにする（マスのはしまでのばすと、光が壁の外の床へにじむため）。
	var left_x: float = GLOW_INSET if open_left else 0.0
	var right_x: float = tile - GLOW_INSET if open_right else tile
	var top_y: float = GLOW_INSET if open_up else 0.0
	if open_up:
		rects.append(Rect2(origin + Vector2(left_x, GLOW_INSET), Vector2(right_x - left_x, GLOW_WIDTH)))
	if not _same(cell + Vector2i.DOWN, cell, walls):
		# 下は、上の面と手前の横の面の境目にそって回す（横の面は壁の「側面」なので、縁はその上のかどに付く）。
		rects.append(Rect2(origin + Vector2(left_x, top_height - GLOW_WIDTH),
				Vector2(right_x - left_x, GLOW_WIDTH)))
	if open_left:
		rects.append(Rect2(origin + Vector2(GLOW_INSET, top_y), Vector2(GLOW_WIDTH, top_height - top_y)))
	if open_right:
		rects.append(Rect2(origin + Vector2(tile - GLOW_INSET - GLOW_WIDTH, top_y),
				Vector2(GLOW_WIDTH, top_height - top_y)))
	# へこんだ角（となりの2辺は同じかたまりで、ななめだけ空いている）は、となりの縁どうしを角でつなぐ。
	# つながないと、L字の壁の内側の角で縁が途切れて見える。
	for diagonal: Vector2i in DIAGONALS:
		var side: Vector2i = cell + Vector2i(diagonal.x, 0)
		if not (_same(side, cell, walls) and _same(cell + Vector2i(0, diagonal.y), cell, walls)
				and not _same(cell + diagonal, cell, walls)):
			continue
		# 横の縁は、となりのマス（side）の縁と同じ高さにそろえる。
		var band_y: float = GLOW_INSET if diagonal.y < 0 else _top_height(side, solid) - GLOW_WIDTH
		var band_x: float = GLOW_INSET if diagonal.x < 0 else tile - GLOW_INSET - GLOW_WIDTH
		var horizontal_x: float = 0.0 if diagonal.x < 0 else band_x
		var horizontal_w: float = band_x + GLOW_WIDTH if diagonal.x < 0 else tile - band_x
		rects.append(Rect2(origin + Vector2(horizontal_x, band_y), Vector2(horizontal_w, GLOW_WIDTH)))
		var vertical_y: float = 0.0 if diagonal.y < 0 else band_y
		var vertical_h: float = band_y + GLOW_WIDTH if diagonal.y < 0 else tile - band_y
		rects.append(Rect2(origin + Vector2(band_x, vertical_y), Vector2(GLOW_WIDTH, vertical_h)))


## マスの上の面の高さ（px）。下が床なら、下側に手前の横の面がある（WallPainter と同じ決め方）。
static func _top_height(cell: Vector2i, solid: Dictionary[Vector2i, bool]) -> float:
	var tile: float = float(Constants.TILE_SIZE)
	return tile if solid.has(cell + Vector2i.DOWN) else tile - WallPainter.SIDE_HEIGHT


## other が cell と同じかたまりの壁か。外周の枠と中の壁は、くっついていても別のかたまりとして縁を回す
## （場の端の枠と、場の中の壁を見分けやすくするため）。赤い壁も別あつかいなので、レンガとの境目にも縁が出る。
static func _same(other: Vector2i, cell: Vector2i, walls: Dictionary[Vector2i, bool]) -> bool:
	return walls.has(other) and WallPainter._is_outer(other) == WallPainter._is_outer(cell)

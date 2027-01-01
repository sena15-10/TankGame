class_name Stage
extends Node2D
## 床（FloorPainter の板模様）・木の壁・穴を図形で描き、木の壁と穴の当たり判定を作る。
## 穴は戦車だけが止まり、弾は通り抜ける（穴だけ別のレイヤーにしてある）。
## 赤い壁は1マスずつ壊れるので、World が BreakableWall として別に置く。
## ただし見た目は、木の壁とつなげて立体に見せるため、赤い壁もここでまとめて描く（WallPainter）。
## 赤い壁が壊れたら、そのマスを描くのをやめて、まわりの壁の横の面や影を描き直す。

## 床の地の色（板模様の元の色）。床そのものは FloorPainter が描くが、ほかのシーン（tests/test_fast_bullet など）が
## 背景の色として使っているので、名前を残しておく。
const FLOOR_COLOR: Color = FloorPainter.BASE_COLOR
const GRID_COLOR: Color = Color(0.0, 0.0, 0.0, 0.06)
## 穴は、床の上の暗い丸（●）で「くぼみ」に見せる。1マスに1つ描く。
const HOLE_COLOR: Color = Color(0.10, 0.09, 0.08)
const HOLE_EDGE_COLOR: Color = Color(0.36, 0.31, 0.24)
## 丸の半径（px）。マス（32px）より少し小さくして、となりの穴とつながって見えないようにする。
const HOLE_RADIUS: float = 13.0
const HOLE_EDGE_WIDTH: float = 2.5

var _wall_cells: Array[Vector2i] = []
var _hole_cells: Array[Vector2i] = []
## ステージメイクの「街」の床では、穴をひび割れたアスファルトにする（CrackedHole）。
var _cracked_holes: bool = false
## まだ壊れていない赤い壁のマス。
var _breakable_cells: Array[Vector2i] = []
## 木の壁と赤い壁を合わせた「壁があるマス」。となりに壁があるかを調べるのに使う。
var _solid_cells: Dictionary[Vector2i, bool] = {}
## 床の板模様。面ごとに1回だけ作り、描き直しでは同じ模様を使う。
var _floor: FloorPainter = FloorPainter.new()
## 41〜50面は、木の壁を黒い壁にして、まわりに光る縁を回す（WallDarkStyle）。
var _dark_walls: bool = false
## 赤い壁の見た目。エクストラステージだけ、道路工事のバリケードにする（ExtraRoadStyle）。
var _breakable_style: WallPainter.Style = WallPainter.Style.BRICK
## 影と明かり（StageLight）と、弾や爆発の光（BattleGlow）。床と壁の上、戦車の下に重なる。
var _light: StageLight = StageLight.new()
var _glow: BattleGlow = BattleGlow.new()


func _init() -> void:
	add_child(_light)
	add_child(_glow)


func _enter_tree() -> void:
	# 赤い壁は World があとから置くので、木に入ってきた BreakableWall を見つけて、
	# 壊れて消えるときの合図（tree_exiting）につなぐ。World のコードを変えずにすむ。
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


## StageData から壁と穴を作り直す。
func build(data: StageData) -> void:
	_wall_cells = data.wall_cells.duplicate()
	_hole_cells = data.hole_cells.duplicate()
	_breakable_cells = data.breakable_cells.duplicate()
	# 面の番号を種にして、同じ面ならいつも同じ床の模様にする。
	_floor = FloorPainter.new(data.stage_number, data.floor_area)
	# ステージメイクで壁を選んだときはその壁、床だけを選んだときは、その床を使う面と同じ壁にする（41〜50面の床なら黒い壁）。
	_dark_walls = WallDarkStyle.uses_dark(data)
	_breakable_style = (WallPainter.Style.BARRICADE if ExtraRoadStyle.applies_to(data)
			else WallPainter.Style.BRICK)
	_cracked_holes = CrackedHole.applies_to(data)
	_update_solid_cells()
	_rebuild_body($Walls as StaticBody2D, Constants.LAYER_WALL, _wall_cells)
	# 弾のマスクには穴のレイヤーを入れていないので、弾は穴の上を通り抜ける。
	_rebuild_body($Holes as StaticBody2D, Constants.LAYER_HOLE, _hole_cells)
	queue_redraw()


## body の当たり判定を作り直す。cells をまとめた長方形ごとに、形を1つずつ置く。
## 穴も丸ではなくマスの四角にする（丸だと、穴の列に沿って動く戦車が引っかかるため）。
func _rebuild_body(body: StaticBody2D, layer: int, cells: Array[Vector2i]) -> void:
	body.collision_layer = layer
	body.collision_mask = 0
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()

	var tile: float = float(Constants.TILE_SIZE)
	for rect: Rect2i in merge_wall_cells(cells):
		var shape: RectangleShape2D = RectangleShape2D.new()
		shape.size = Vector2(rect.size) * tile
		var collision: CollisionShape2D = CollisionShape2D.new()
		collision.shape = shape
		collision.position = (Vector2(rect.position) + Vector2(rect.size) * 0.5) * tile
		body.add_child(collision)


## となり合う壁マスを大きな長方形にまとめる（当たり判定の継ぎ目を減らすため）。
static func merge_wall_cells(cells: Array[Vector2i]) -> Array[Rect2i]:
	var occupied: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		occupied[cell] = true

	# 横に連続する壁を1本にまとめる。
	var runs: Array[Rect2i] = []
	for row: int in Constants.STAGE_ROWS:
		var col: int = 0
		while col < Constants.STAGE_COLS:
			if not occupied.has(Vector2i(col, row)):
				col += 1
				continue
			var start: int = col
			while col < Constants.STAGE_COLS and occupied.has(Vector2i(col, row)):
				col += 1
			runs.append(Rect2i(start, row, col - start, 1))

	# 同じ位置・同じ幅で上下に続くものを縦にまとめる。
	var merged: Array[Rect2i] = []
	var last_index: Dictionary[Vector2i, int] = {}
	for run: Rect2i in runs:
		var key: Vector2i = Vector2i(run.position.x, run.size.x)
		if last_index.has(key):
			var index: int = last_index[key]
			var previous: Rect2i = merged[index]
			if previous.end.y == run.position.y:
				previous.size.y += 1
				merged[index] = previous
				continue
		last_index[key] = merged.size()
		merged.append(run)
	return merged


func _draw() -> void:
	var tile: float = float(Constants.TILE_SIZE)
	var stage_size: Vector2 = Vector2(Constants.STAGE_COLS, Constants.STAGE_ROWS) * tile
	_floor.draw(self)
	for col: int in range(1, Constants.STAGE_COLS):
		draw_line(Vector2(col * tile, 0.0), Vector2(col * tile, stage_size.y), GRID_COLOR)
	for row: int in range(1, Constants.STAGE_ROWS):
		draw_line(Vector2(0.0, row * tile), Vector2(stage_size.x, row * tile), GRID_COLOR)
	for cell: Vector2i in _hole_cells:
		if _cracked_holes:
			CrackedHole.draw(self, cell, _hole_cells)
			continue
		var hole_center: Vector2 = StageData.cell_to_position(cell)
		draw_circle(hole_center, HOLE_RADIUS, HOLE_EDGE_COLOR, true, -1.0, true)
		draw_circle(hole_center, HOLE_RADIUS - HOLE_EDGE_WIDTH, HOLE_COLOR, true, -1.0, true)
	# 影は、ふだんは StageLight が描く。画像を使わないときだけ、図形のずらした影にもどす。
	_light.visible = VisualStyle.use_images
	_glow.visible = VisualStyle.use_images
	if not VisualStyle.use_images:
		# 影は床と穴の上、壁の下に描く。先に全部の影を描いてから壁を重ねる。
		WallPainter.draw_shadows(self, _wall_cells)
		WallPainter.draw_shadows(self, _breakable_cells)
	for cell: Vector2i in _wall_cells:
		WallPainter.draw_block(self, cell, _solid_cells, WallPainter.Style.WOOD, _dark_walls)
	for cell: Vector2i in _breakable_cells:
		WallPainter.draw_block(self, cell, _solid_cells, _breakable_style)
	if _dark_walls:
		WallDarkStyle.draw_glow_edges(self, _wall_cells, _solid_cells)


func _update_solid_cells() -> void:
	_solid_cells.clear()
	for cell: Vector2i in _wall_cells:
		_solid_cells[cell] = true
	for cell: Vector2i in _breakable_cells:
		_solid_cells[cell] = true
	_light.refresh(_solid_cells, _hole_cells, _dark_walls)


func _on_node_added(node: Node) -> void:
	var wall: BreakableWall = node as BreakableWall
	if wall == null:
		return
	wall.tree_exiting.connect(_on_breakable_wall_exiting.bind(_position_to_cell(wall.position)))


## 赤い壁が壊れたら、そのマスを描くのをやめる。上の壁に横の面が出るなど、まわりも変わるので全部描き直す。
func _on_breakable_wall_exiting(cell: Vector2i) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_breakable_cells.erase(cell)
	_update_solid_cells()
	queue_redraw()


static func _position_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i((pos / float(Constants.TILE_SIZE)).floor())

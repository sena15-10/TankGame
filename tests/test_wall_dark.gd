extends Node2D
## 41〜50面の黒い壁（光る縁つき）の確認用。次のことを自動で調べて OK / NG を出す:
## ・面: 41〜50面（とその先）だけが黒い壁。1〜40面と、番号のない面（ステージメイクの面）は今までの壁
## ・画像: wall_dark.png が、マス（32px）の倍数の大きさ
## ・縁: 光る縁が、木の壁のマスの中だけに描かれる（床や赤い壁にはみ出さない）。
##   L字の壁の内側の角で、縁が途切れずにつながる
## 調べ終わったら、地形を41面として出す（41〜50面のステージファイルはまだないので、地形ファイルだけを読む）。
## [N] 次の地形  [B] 前の地形  [D] 黒い壁/40面までの壁  [I] 画像/図形

## 見比べる地形。45面の新しい地形（T12）を先頭にし、赤い壁・穴・へこんだ角が多い地形を並べる。
const TERRAINS: Array[String] = ["T12", "T6", "T9", "T1_plus", "T10", "T8_c", "T3"]
const DARK_STAGE: int = 41
const LIGHT_STAGE: int = 40
## 縁を調べる小さな地形: L字の壁（内側の角あり）と、右どなりに赤い壁がある1マスの壁。
const L_WALLS: Array[Vector2i] = [Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4), Vector2i(4, 5), Vector2i(4, 6)]
const BRICK_NEXT_TO_WALL: Vector2i = Vector2i(7, 4)
## L字の内側の角（マス (4,4) の右下）。ここに縁があれば、縁が角でつながっている。
const INNER_CORNER_POINT: Vector2 = Vector2(4 * 32 + 32 - 3, 4 * 32 + 32 - WallPainter.SIDE_HEIGHT - 1.0)

var _world: World = null
var _terrain_index: int = 0
var _dark: bool = true
var _label: Label = null
var _result: String = ""


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = 2
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	hud.add_child(_label)
	_result = "面 %s   画像 %s   縁 %s" % [_ok(_check_stages()), _ok(_check_image()), _ok(_check_edges())]
	print("41〜50面の黒い壁の確認: " + _result)
	_show()


func _process(_delta: float) -> void:
	_label.text = "黒い壁の確認 %s（%s・%s）  [N]/[B] 地形  [D] 黒い壁/今までの壁  [I] 画像/図形\n%s" % [
			TERRAINS[_terrain_index], "41面" if _dark else "40面",
			"画像" if VisualStyle.use_images else "図形", _result]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.physical_keycode:
		KEY_N:
			_terrain_index = (_terrain_index + 1) % TERRAINS.size()
		KEY_B:
			_terrain_index = (_terrain_index + TERRAINS.size() - 1) % TERRAINS.size()
		KEY_D:
			_dark = not _dark
		KEY_I:
			VisualStyle.use_images = not VisualStyle.use_images
		_:
			return
	_show()


func _check_stages() -> bool:
	for stage: int in [0, 1, 10, 31, 40]:
		if WallDarkStyle.applies_to(stage):
			return false
	for stage: int in [41, 45, 50, 51]:
		if not WallDarkStyle.applies_to(stage):
			return false
	return true


func _check_image() -> bool:
	var size: Vector2 = WallDarkStyle.TEXTURE.get_size()
	return (int(size.x) % Constants.TILE_SIZE == 0 and int(size.y) % Constants.TILE_SIZE == 0
			and size.x > 0.0)


func _check_edges() -> bool:
	var walls: Dictionary[Vector2i, bool] = {}
	var solid: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in L_WALLS:
		walls[cell] = true
		solid[cell] = true
	solid[BRICK_NEXT_TO_WALL] = true
	var rects: Array[Rect2] = []
	for cell: Vector2i in L_WALLS:
		WallDarkStyle._add_cell_rects(rects, cell, walls, solid)
	var corner_found: bool = false
	for rect: Rect2 in rects:
		# 縁の四すみが、どれも木の壁のマスの中にあるか（光のにじみをふくめて）。
		var grown: Rect2 = rect.grow(WallDarkStyle.HALO_SPREADS[0])
		for corner: Vector2 in [grown.position, grown.end - Vector2.ONE,
				Vector2(grown.end.x - 1.0, grown.position.y), Vector2(grown.position.x, grown.end.y - 1.0)]:
			if not walls.has(Vector2i((corner / float(Constants.TILE_SIZE)).floor())):
				return false
		if rect.has_point(INNER_CORNER_POINT):
			corner_found = true
	return corner_found


func _show() -> void:
	var data: StageData = StageLoader.load_terrain(StageLoader.terrain_path(TERRAINS[_terrain_index]))
	if data == null:
		return
	data.terrain_name = TERRAINS[_terrain_index]
	# 床と壁は面の番号で決まるので、番号だけ41面（または比べるための40面）にする。
	data.stage_number = DARK_STAGE if _dark else LIGHT_STAGE
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)


func _ok(ok: bool) -> String:
	return "OK" if ok else "NG"

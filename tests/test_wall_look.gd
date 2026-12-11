extends Node2D
## 壁の見た目（仕様書 11-4: 木の壁は色をぬった積み木、赤い壁はひびの入ったレンガ、外周の壁は太い木の枠）の確認用。
## 次のことを自動で調べて OK / NG を出す:
## ・外周: いちばん外側の列・行のマスだけを「枠」として描く（四すみも枠。1つ内側は枠にしない）
## ・画像: 4枚（積み木・レンガ・横向きの枠・縦向きの枠）が、マス（32px）の倍数の大きさ
## ・高さ: 手前の横の面が、マスの中に収まっている（当たり判定からはみ出さない）
## 外周の枠と床との色の差は、tests/test_floor_area で、4つの床ごとに測る。
## 調べ終わったら本物の面を出す。床ごとに見比べられる。
## [1]〜[4] その床の最初の面  [N] 次の面  [B] 前の面  [I] 画像/図形

const OUTER_CELLS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(25, 0), Vector2i(0, 17), Vector2i(25, 17),
		Vector2i(12, 0), Vector2i(0, 8), Vector2i(25, 8), Vector2i(12, 17)]
const INNER_CELLS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(24, 16), Vector2i(1, 8), Vector2i(12, 1),
		Vector2i(12, 16), Vector2i(24, 1)]
## 調べたい面: 赤い壁と穴のある面を、4つの床から1つずつ。
const SHOW_STAGES: Array[int] = [8, 13, 25, 35]

var _world: World = null
var _stage_number: int = SHOW_STAGES[0]
var _label: Label = null
var _result: String = ""


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = 2
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	hud.add_child(_label)
	_result = "外周 %s   画像 %s   高さ %s" % [_ok(_check_outer()), _ok(_check_images()), _ok(_check_height())]
	print("壁の見た目の確認: " + _result)
	_start_stage(_stage_number)


func _process(_delta: float) -> void:
	_label.text = "壁の見た目の確認 STAGE %d（%s）  [1]〜[4] 床  [N]/[B] 面  [I] 画像/図形\n%s" % [
			_stage_number, "画像" if VisualStyle.use_images else "図形", _result]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	var stage_count: int = StageLoader.count_stages()
	match key_event.physical_keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			_start_stage(SHOW_STAGES[key_event.physical_keycode - KEY_1])
		KEY_N:
			_start_stage(_stage_number % stage_count + 1)
		KEY_B:
			_start_stage((_stage_number + stage_count - 2) % stage_count + 1)
		KEY_I:
			VisualStyle.use_images = not VisualStyle.use_images
			_start_stage(_stage_number)


func _check_outer() -> bool:
	for cell: Vector2i in OUTER_CELLS:
		if not WallPainter._is_outer(cell):
			return false
	for cell: Vector2i in INNER_CELLS:
		if WallPainter._is_outer(cell):
			return false
	return true


func _check_images() -> bool:
	var textures: Array[Texture2D] = [WallPainter.WOOD_TEXTURE, WallPainter.BRICK_TEXTURE,
			WallPainter.FRAME_H_TEXTURE, WallPainter.FRAME_V_TEXTURE]
	for texture: Texture2D in textures:
		if texture == null:
			return false
		if texture.get_width() % Constants.TILE_SIZE != 0 or texture.get_height() % Constants.TILE_SIZE != 0:
			return false
	return true


func _check_height() -> bool:
	return WallPainter.SIDE_HEIGHT > 0.0 and WallPainter.SIDE_HEIGHT < float(Constants.TILE_SIZE) * 0.5


func _ok(ok: bool) -> String:
	return "OK" if ok else "NG"


func _start_stage(stage_number: int) -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_stage_number = stage_number
	_world = World.new()
	add_child(_world)
	_world.build(data)

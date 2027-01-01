extends Node2D
## 戦場の光と影・弾の光（StageLight と BattleGlow）の確認用。描いた画面の色を読んで、OK / NG を出す:
## ・影: 壁の右下の床が、同じ壁の左上の床より暗い
## ・穴: 明かりが当たる所でも、穴のまん中は黒いまま（うすれて見えない）
## ・壊す: 赤い壁が壊れると、その影も消える
## ・弾の光: 弾のまわりの床が明るくなり、弾がなくなると元にもどる
## ・図形: 画像を使わない描き方にすると、今までの、ずらした影にもどる（長い影が消える）
## 描画のない動かし方（--headless）では色を読めないので、調べずに終わる。
## 調べ終わったら、[N]/[B] で床と地形を変えて、目で見くらべられる。[I] 画像/図形

const LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#........................#",
	"#......##................#",
	"#......##................#",
	"#........................#",
	"#..............~.........#",
	"#........................#",
	"#..........===...........#",
	"#..........===...........#",
	"#..........===...........#",
	"#........................#",
	"#..P.....................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]
const TERRAINS: Array[String] = ["", "T2", "T3", "T6", "T9", "T12", "T13"]
const BRICK_CELL: Vector2i = Vector2i(15, 7)
const BULLET_AT: Vector2 = Vector2(640.0, 336.0)
## 弾の光を調べる、弾から少しはなれた床の点。
const BESIDE_BULLET: Vector2 = BULLET_AT + Vector2(0.0, 18.0)
## 明るさの差が、これより大きければ「ちがう」とみなす。
const MIN_DIFFERENCE: float = 0.03
const MAX_PIT_BRIGHTNESS: float = 0.12
const DRAW_WAIT_FRAMES: int = 3

var _world: World = null
var _label: Label = null
var _result: String = "確認中"
var _index: int = 0


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	hud.add_child(_label)
	_show()
	if DisplayServer.get_name() == "headless":
		_result = "描画がないので調べない"
	else:
		await _check_all()
	print("戦場の光と影の確認: " + _result)


func _process(_delta: float) -> void:
	_label.text = "戦場の光と影  [N]/[B] 床と地形  [I] 画像/図形\n" + _result


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.physical_keycode:
		KEY_N:
			_index += 1
			_show()
		KEY_B:
			_index -= 1
			_show()
		KEY_I:
			_set_images(not VisualStyle.use_images)


func _exit_tree() -> void:
	VisualStyle.use_images = true


func _show() -> void:
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	var terrain: String = TERRAINS[posmod(_index, TERRAINS.size())]
	var data: StageData = (StageLoader.parse("\n".join(LINES), "test_stage_light") if terrain.is_empty()
			else StageLoader.load_terrain(StageLoader.terrain_path(terrain)))
	# 地形を変えるたびに床も変えて、どの床でも影と穴が見えるかを確かめる。
	data.floor_area = posmod(_index, FloorPainter.FLOOR_TEXTURES.size())
	_world = World.new()
	add_child(_world)
	_world.build(data)


func _check_all() -> void:
	var image: Image = await _capture()
	var shadow_ok: bool = (_brightness(image, _cell_point(9, 5, 0.25, 0.5)) + MIN_DIFFERENCE
			< _brightness(image, _cell_point(6, 5, 0.40, 0.5)))
	var pit_ok: bool = _brightness(image, _cell_point(12, 10, 0.5, 0.5)) < MAX_PIT_BRIGHTNESS
	var long_shadow: float = _brightness(image, _cell_point(8, 6, 0.75, 0.45))
	var beside_brick: Vector2 = _cell_point(BRICK_CELL.x + 1, BRICK_CELL.y, 0.2, 0.7)
	var brick_before: float = _brightness(image, beside_brick)
	var floor_before: float = _brightness(image, BESIDE_BULLET)
	for child: Node in _world.get_children():
		if child is BreakableWall:
			child.queue_free()
	var bullet: Bullet = Tank.BULLET_SCENE.instantiate() as Bullet
	bullet.setup(BULLET_AT, Vector2.RIGHT)
	_world.add_child(bullet)
	bullet.set_physics_process(false)
	image = await _capture()
	var broken_ok: bool = _brightness(image, beside_brick) > brick_before + MIN_DIFFERENCE
	var glow_ok: bool = _brightness(image, BESIDE_BULLET) > floor_before + MIN_DIFFERENCE
	bullet.queue_free()
	image = await _capture()
	glow_ok = glow_ok and absf(_brightness(image, BESIDE_BULLET) - floor_before) < MIN_DIFFERENCE
	_set_images(false)
	image = await _capture()
	var flat_ok: bool = _brightness(image, _cell_point(8, 6, 0.75, 0.45)) > long_shadow + MIN_DIFFERENCE
	_set_images(true)
	_result = "影 %s   穴 %s   壊す %s   弾の光 %s   図形 %s" % [
			_ok(shadow_ok), _ok(pit_ok), _ok(broken_ok), _ok(glow_ok), _ok(flat_ok)]


func _set_images(on: bool) -> void:
	VisualStyle.use_images = on
	(_world.find_child("Stage", true, false) as Stage).queue_redraw()


func _capture() -> Image:
	for i: int in DRAW_WAIT_FRAMES:
		await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


## マス (col, row) の中の点（right・down は 0〜1）。
func _cell_point(col: int, row: int, right: float, down: float) -> Vector2:
	return Vector2(float(col) + right, float(row) + down) * float(Constants.TILE_SIZE)


## ゲームの座標 at の明るさ（0〜1）。窓が大きくても、同じ場所を読めるように直す。
func _brightness(image: Image, at: Vector2) -> float:
	var on_screen: Vector2 = get_viewport().get_screen_transform() * get_viewport().get_canvas_transform() * at
	return image.get_pixelv(Vector2i(on_screen).clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)).get_luminance()


func _ok(ok: bool) -> String:
	return "OK" if ok else "NG"

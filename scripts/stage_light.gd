class_name StageLight
extends Node2D
## 床に落ちる長い影・部屋のすみの暗さ・明かりを、ステージの上に重ねて描く（仕様書 11-4 の「高さがあるように見せる」）。
## 光は左上から当たる。真上から見た平らな絵でも、壁が立っているように見せるため。
## 見た目だけで、当たり判定・ルールには関わらない。戦車・弾・地雷は Stage より後に描かれるので、暗くならない。
## 1ドットごとに計算するので、毎フレーム描くとスマホでは重い。面を作ったときと、赤い壁が壊れたときに1回だけ
## 別の絵（SubViewport）に描いておき、ふだんはその絵を1枚重ねるだけにする。
## 使い方: Stage が子として持ち、マスが変わるたびに refresh を呼ぶ。

## 前もって描く絵の細かさ。窓を大きくしても、影のふちがぼやけないように2倍で描く。
const BAKE_SCALE: int = 2
## マスの地図の色分け（シェーダーが読む）。
const SOLID_COLOR: Color = Color(1.0, 0.0, 0.0)
const HOLE_COLOR: Color = Color(0.0, 1.0, 0.0)

## 影と明かりの描き方。
const LIGHT_SHADER: Shader = preload("res://scripts/stage_light.gdshader")

var _cells_image: Image = null
var _cells_texture: ImageTexture = null
var _material: ShaderMaterial = ShaderMaterial.new()
var _bake: SubViewport = SubViewport.new()
## いま画面に出ている絵が、影ありで描いたものか。
var _drawn_shadows: bool = true


func _init() -> void:
	name = "StageLight"
	# 一時停止の中の設定画面で「影」を変えても、その場で描き直せるようにする。
	process_mode = Node.PROCESS_MODE_ALWAYS
	var stage_size: Vector2i = Vector2i(Constants.STAGE_COLS, Constants.STAGE_ROWS) * Constants.TILE_SIZE
	_cells_image = Image.create(Constants.STAGE_COLS, Constants.STAGE_ROWS, false, Image.FORMAT_RGB8)
	_cells_texture = ImageTexture.create_from_image(_cells_image)
	_material.shader = LIGHT_SHADER
	_material.set_shader_parameter("cells", _cells_texture)
	_material.set_shader_parameter("grid", Vector2(Constants.STAGE_COLS, Constants.STAGE_ROWS))
	_material.set_shader_parameter("side_start",
			1.0 - WallPainter.SIDE_HEIGHT / float(Constants.TILE_SIZE))
	_material.set_shader_parameter("hole_radius", Stage.HOLE_RADIUS / float(Constants.TILE_SIZE))
	var painter: ColorRect = ColorRect.new()
	painter.size = Vector2(stage_size * BAKE_SCALE)
	painter.material = _material
	_bake.size = stage_size * BAKE_SCALE
	_bake.transparent_bg = true
	_bake.disable_3d = true
	_bake.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_bake.add_child(painter)
	add_child(_bake)
	# 描いた絵は、暗くする分（透明度）と明るくする分（色）が別々に入っているので、専用の重ね方にする。
	var blend: CanvasItemMaterial = CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = blend
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


## solid（壁のあるマス）と holes（穴のマス）に合わせて、影と明かりを描き直す。dark_walls は、41〜50面の黒い壁か。
func refresh(solid: Dictionary[Vector2i, bool], holes: Array[Vector2i], dark_walls: bool) -> void:
	_cells_image.fill(Color.BLACK)
	for cell: Vector2i in holes:
		_cells_image.set_pixelv(cell, HOLE_COLOR)
	for cell: Vector2i in solid:
		_cells_image.set_pixelv(cell, SOLID_COLOR)
	_cells_texture.update(_cells_image)
	_material.set_shader_parameter("wall_shine", 0.0 if dark_walls else 1.0)
	_bake.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(_delta: float) -> void:
	if _drawn_shadows != VisualStyle.shadows:
		queue_redraw()


func _draw() -> void:
	_drawn_shadows = VisualStyle.shadows
	if not _drawn_shadows:
		return
	draw_texture_rect(_bake.get_texture(), Rect2(Vector2.ZERO, Vector2(_bake.size) / float(BAKE_SCALE)), false)

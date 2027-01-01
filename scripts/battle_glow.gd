class_name BattleGlow
extends Node2D
## 弾・地雷・爆発が、まわりの床と壁をほんのり照らす光。戦車の下、床と壁の上に描く。
## 設定の「光の演出」で、強くしたり消したりできる（VisualStyle.light）。
## 倒したときの爆発は派手にしない（本人の希望）: 爆発の絵はそのままで、すぐまわりが一瞬明るくなるだけにする。
## 見た目だけで、当たり判定・ルールには関わらない。

## 敵の弾の光の色。自機の弾は、撃った人の色（弾の目印と同じ）で光らせ、だれの弾か見分けやすくする。
const BULLET_COLOR: Color = Color(1.0, 0.62, 0.25)
const FAST_BULLET_COLOR: Color = Color(0.40, 0.80, 1.0)
const BULLET_RADIUS: float = 56.0
const BULLET_ALPHA: float = 0.36
## 弾のうしろに残る光の数・間隔（px）・半径（px）・濃さ。後ろほど小さく、うすくする。
const TRAIL_COUNT: int = 7
const TRAIL_START: float = 9.0
const TRAIL_GAP: float = 5.5
const TRAIL_RADIUS: float = 9.0
const TRAIL_ALPHA: float = 0.42
const MINE_COLOR: Color = Color(1.0, 0.75, 0.20, 0.30)
const MINE_RADIUS: float = 40.0
const EXPLOSION_COLOR: Color = Color(1.0, 0.60, 0.28)
const EXPLOSION_RADIUS: float = 105.0
const EXPLOSION_ALPHA: float = 0.5
## 「強め」のときに、光の大きさと濃さに掛ける割合と、弾の尾の数。
const STRONG_RADIUS_SCALE: float = 1.35
const STRONG_ALPHA_SCALE: float = 1.6
const STRONG_TRAIL_COUNT: int = 11
const TEXTURE_SIZE: int = 128

static var _texture: GradientTexture2D = null

## 前のフレームで光を描いたか。光るものがなくなったときに、1回だけ描き直して消すため。
var _was_lit: bool = false
## いま画面に出ている光を描いたときの、設定の強さ。
var _drawn_light: VisualStyle.Light = VisualStyle.Light.NORMAL


func _init() -> void:
	name = "BattleGlow"
	# 一時停止の中の設定画面で「光の演出」を変えても、その場で描き直せるようにする。
	process_mode = Node.PROCESS_MODE_ALWAYS
	var add: CanvasItemMaterial = CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _process(_delta: float) -> void:
	var tree: SceneTree = get_tree()
	var is_lit: bool = (tree.has_group(Bullet.GROUP) or tree.has_group(Mine.GROUP)
			or tree.has_group(Explosion.GROUP))
	if is_lit or _was_lit or _drawn_light != VisualStyle.light:
		queue_redraw()
	_was_lit = is_lit


func _draw() -> void:
	_drawn_light = VisualStyle.light
	if _drawn_light == VisualStyle.Light.OFF:
		return
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		_draw_light((node as Node2D).global_position, MINE_RADIUS, MINE_COLOR)
	for node: Node in get_tree().get_nodes_in_group(Explosion.GROUP):
		var explosion: Explosion = node as Explosion
		_draw_light(explosion.global_position, EXPLOSION_RADIUS,
				Color(EXPLOSION_COLOR, EXPLOSION_ALPHA * explosion.get_light_strength()))
	for node: Node in get_tree().get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet != null:
			_draw_bullet(bullet)


func _draw_bullet(bullet: Bullet) -> void:
	var color: Color = FAST_BULLET_COLOR if bullet.is_fast() else BULLET_COLOR
	if bullet.aura_color.a > 0.0:
		color = bullet.aura_color
	var at: Vector2 = bullet.global_position
	_draw_light(at, BULLET_RADIUS, Color(color, BULLET_ALPHA))
	var count: int = get_trail_count()
	for i: int in count:
		var left: float = 1.0 - float(i) / float(count)
		_draw_light(at - bullet.direction * (TRAIL_START + TRAIL_GAP * i), TRAIL_RADIUS * (0.4 + 0.6 * left),
				Color(color, TRAIL_ALPHA * left))


## 弾のうしろに残す光の数（確認用シーンも使う）。
static func get_trail_count() -> int:
	return STRONG_TRAIL_COUNT if VisualStyle.light == VisualStyle.Light.STRONG else TRAIL_COUNT


## at（グローバル座標）を中心に、外へ行くほどうすくなる丸い光を描く。
func _draw_light(at: Vector2, radius: float, color: Color) -> void:
	if VisualStyle.light == VisualStyle.Light.STRONG:
		radius *= STRONG_RADIUS_SCALE
		color.a = minf(color.a * STRONG_ALPHA_SCALE, 1.0)
	draw_texture_rect(_get_texture(), Rect2(to_local(at) - Vector2.ONE * radius, Vector2.ONE * radius * 2.0),
			false, color)


static func _get_texture() -> GradientTexture2D:
	if _texture == null:
		var gradient: Gradient = Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 1.0])
		gradient.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.5),
				Color(1.0, 1.0, 1.0, 0.14), Color(1.0, 1.0, 1.0, 0.0)])
		_texture = GradientTexture2D.new()
		_texture.gradient = gradient
		_texture.width = TEXTURE_SIZE
		_texture.height = TEXTURE_SIZE
		_texture.fill = GradientTexture2D.FILL_RADIAL
		_texture.fill_from = Vector2(0.5, 0.5)
		_texture.fill_to = Vector2(1.0, 0.5)
	return _texture

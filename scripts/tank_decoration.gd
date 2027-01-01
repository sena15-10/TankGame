class_name TankDecoration
extends Node2D
## 戦車の下に落ちる影と、まわりの縁取り（仕様書 11-4）。
## 影は木の壁と同じく右下にずらして、光が左上から当たっているように見せる。
## 縁取りは、床や壁と戦車を見分けやすくするためのもの。戦車の色を暗くした色で、太さはどこも同じ。
## 車体・砲台の画像を1色で塗った「写し」を、本物の下に重ねて描く（なめらかに描く材料は TankEdge）。
## 当たり判定やルールには関わらない。

const NODE_NAME: String = "Decoration"
## 影をどれだけ右下にずらすか（px）。壁の影（5px）より少し小さくして、
## 壁より背が低く見えるようにする。
const SHADOW_OFFSET: Vector2 = Vector2(4.0, 4.0)
const SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.28)
## 縁取りの色は、戦車の色にこの割合を掛けて暗くする（青い戦車なら紺になる）。
const OUTLINE_DARKEN: float = 0.22
## 画像の形（透明でない所）だけを使い、色は1色でぬりつぶすシェーダー。
## modulate だけでは画像の暗い所（キャタピラなど）が暗いまま残り、縁が明るく見えないため。
const SILHOUETTE_SHADER_CODE: String = """
shader_type canvas_item;
// 頂点の色（modulate を含む）を覚えておき、画像の色は使わずに、形（透明度）だけを使う。
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	COLOR = vec4(tint.rgb, tint.a * texture(TEXTURE, UV).a);
}
"""

static var _silhouette_material: ShaderMaterial = null

var _body: Node2D = null
var _body_sprite: Sprite2D = null
var _turret: Node2D = null
var _turret_sprite: Sprite2D = null
var _shadow_body: Sprite2D = null
var _shadow_turret: Sprite2D = null
var _outline_body: Sprite2D = null
var _outline_turret: Sprite2D = null


## tank の最初の子として影と縁取りを置く（最初に描かれるので、本物の車体・砲台の下になる）。
static func attach(tank: Node2D, body: Node2D, body_sprite: Sprite2D, turret: Node2D,
		turret_sprite: Sprite2D) -> TankDecoration:
	var decoration: TankDecoration = TankDecoration.new()
	decoration.name = NODE_NAME
	decoration._body = body
	decoration._body_sprite = body_sprite
	decoration._turret = turret
	decoration._turret_sprite = turret_sprite
	tank.add_child(decoration)
	tank.move_child(decoration, 0)
	return decoration


func _ready() -> void:
	# 一時停止の中の設定画面で「影」を変えても、その場で反映されるようにする。
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 描く順は、影（車体→砲台）、縁取り（車体→砲台）。どれも本物の車体・砲台より先に描く。
	_shadow_body = _make_copy(TankEdge.get_shadow_material())
	_shadow_turret = _make_copy(TankEdge.get_shadow_material())
	_outline_body = _make_copy(TankEdge.get_outline_material())
	_outline_turret = _make_copy(TankEdge.get_outline_material())
	_shadow_body.modulate = SHADOW_COLOR
	_shadow_turret.modulate = SHADOW_COLOR
	_smooth_sprites(_body)
	_smooth_sprites(_turret)
	_add_barrel_outlines()
	_sync()


func _process(_delta: float) -> void:
	# 車体と砲台は毎フレーム回るので、写しも同じ向き・同じ画像にそろえる。
	_sync()


func _make_copy(copy_material: ShaderMaterial) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.material = copy_material
	add_child(sprite)
	return sprite


## 本物の絵も、なめらかに描く。灰＋茶の後ろ半分のように、重ねてある絵もふくめる。
## 金のように専用の材料を使う戦車は、このあとで自分の材料に付けかえる。
static func _smooth_sprites(part: Node2D) -> void:
	for child: Node in part.get_children():
		var sprite: Sprite2D = child as Sprite2D
		if sprite != null and sprite.material == null:
			sprite.material = TankEdge.get_image_material()
		_smooth_polygons(child)


## 図形で足してある部品（長い砲身、地雷の箱など。どれも四角）のふちも、なめらかにする。
static func _smooth_polygons(node: Node) -> void:
	var part: Polygon2D = node as Polygon2D
	if part != null:
		part.material = TankEdge.get_box_material(_box_of(part))
	for child: Node in node.get_children():
		_smooth_polygons(child)


## 図形で足した砲身は絵の写しに入らないので、少し大きい四角を、砲台の縁取りの子として置く
## （縁取りの色・向き・大きさは、親から受けつぐ）。
func _add_barrel_outlines() -> void:
	# 太さはゲームの画面の px で決まっているので、砲台の拡大率で割っておく。
	var grow: float = TankEdge.OUTLINE_WIDTH / (_turret.scale.x * _turret_sprite.scale.x)
	for child: Node in _turret_sprite.get_children():
		var part: Polygon2D = child as Polygon2D
		if part == null:
			continue
		var box: Rect2 = _box_of(part).grow(grow)
		var outline: Polygon2D = Polygon2D.new()
		outline.polygon = PackedVector2Array([box.position, Vector2(box.end.x, box.position.y),
				box.end, Vector2(box.position.x, box.end.y)])
		outline.transform = part.transform
		outline.material = TankEdge.get_box_material(box)
		_outline_turret.add_child(outline)


static func _box_of(part: Polygon2D) -> Rect2:
	var box: Rect2 = Rect2(part.polygon[0], Vector2.ZERO)
	for point: Vector2 in part.polygon:
		box = box.expand(point)
	return box


## 弾の目印（BulletAura）も、同じぬり方を使う。
static func get_silhouette_material() -> ShaderMaterial:
	return _get_silhouette_material()


## どの戦車も同じシェーダーを使うので、1つだけ作って使い回す。
static func _get_silhouette_material() -> ShaderMaterial:
	if _silhouette_material == null:
		var shader: Shader = Shader.new()
		shader.code = SILHOUETTE_SHADER_CODE
		_silhouette_material = ShaderMaterial.new()
		_silhouette_material.shader = shader
	return _silhouette_material


func _sync() -> void:
	_copy(_shadow_body, _body, _body_sprite, SHADOW_OFFSET)
	_copy(_shadow_turret, _turret, _turret_sprite, SHADOW_OFFSET)
	if not VisualStyle.shadows:
		_shadow_body.visible = false
		_shadow_turret.visible = false
	_copy(_outline_body, _body, _body_sprite, Vector2.ZERO)
	_copy(_outline_turret, _turret, _turret_sprite, Vector2.ZERO)
	# 2P〜4P の色などは、あとから付くことがあるので、ここで毎回そろえる。
	_outline_body.modulate = _outline_color(_body_sprite.modulate)
	_outline_turret.modulate = _outline_color(_turret_sprite.modulate)


static func _outline_color(tank_color: Color) -> Color:
	return Color(tank_color.r * OUTLINE_DARKEN, tank_color.g * OUTLINE_DARKEN,
			tank_color.b * OUTLINE_DARKEN)


## copy を、source（車体か砲台）とそのスプライトに合わせる。影は向きに関係なく右下へずらすので、
## source の子にせず、ここでずらす。本物が隠れているとき（仮の敵など）は写しも隠す。
static func _copy(copy: Sprite2D, source: Node2D, source_sprite: Sprite2D,
		offset: Vector2) -> void:
	if copy == null or source == null or source_sprite == null:
		return
	copy.visible = source.visible and source_sprite.visible
	copy.texture = source_sprite.texture
	copy.position = source.position + offset
	copy.rotation = source.rotation
	copy.scale = source.scale * source_sprite.scale

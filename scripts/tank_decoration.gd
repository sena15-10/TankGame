class_name TankDecoration
extends Node2D
## 戦車の下に落ちる影と、まわりの明るい縁取り（仕様書 11-4）。
## 影は木の壁と同じく右下にずらして、光が左上から当たっているように見せる。
## 縁取りは、茶色の木の壁や床と戦車を見分けやすくするためのもの。
## 車体・砲台の画像を黒や明るい色で塗った「写し」を、本物の下に重ねて描く。
## 当たり判定やルールには関わらない。

const NODE_NAME: String = "Decoration"
## 影をどれだけ右下にずらすか（px）。壁の影（5px）より少し小さくして、
## 壁より背が低く見えるようにする。
const SHADOW_OFFSET: Vector2 = Vector2(4.0, 4.0)
const SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.28)
## 縁取りは、本物より少し大きい写しを明るい色で塗って、本物の後ろに置く。
## 1.12倍だと、縁の太さが約2pxになる。
const OUTLINE_SCALE: float = 1.12
const OUTLINE_COLOR: Color = Color(1.0, 0.98, 0.92, 0.9)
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
	# 描く順は、影（車体→砲台）、縁取り（車体→砲台）。どれも本物の車体・砲台より先に描く。
	_shadow_body = _make_copy(SHADOW_COLOR)
	_shadow_turret = _make_copy(SHADOW_COLOR)
	_outline_body = _make_copy(OUTLINE_COLOR)
	_outline_turret = _make_copy(OUTLINE_COLOR)
	_sync()


func _process(_delta: float) -> void:
	# 車体と砲台は毎フレーム回るので、写しも同じ向き・同じ画像にそろえる。
	_sync()


func _make_copy(color: Color) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.modulate = color
	sprite.material = _get_silhouette_material()
	add_child(sprite)
	return sprite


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
	_copy(_shadow_body, _body, _body_sprite, SHADOW_OFFSET, 1.0)
	_copy(_shadow_turret, _turret, _turret_sprite, SHADOW_OFFSET, 1.0)
	_copy(_outline_body, _body, _body_sprite, Vector2.ZERO, OUTLINE_SCALE)
	_copy(_outline_turret, _turret, _turret_sprite, Vector2.ZERO, OUTLINE_SCALE)


## copy を、source（車体か砲台）とそのスプライトに合わせる。影は向きに関係なく右下へずらすので、
## source の子にせず、ここでずらす。本物が隠れているとき（仮の敵など）は写しも隠す。
static func _copy(copy: Sprite2D, source: Node2D, source_sprite: Sprite2D, offset: Vector2,
		scale_factor: float) -> void:
	if copy == null or source == null or source_sprite == null:
		return
	copy.visible = source.visible and source_sprite.visible
	copy.texture = source_sprite.texture
	copy.position = source.position + offset
	copy.rotation = source.rotation
	copy.scale = source.scale * source_sprite.scale * scale_factor

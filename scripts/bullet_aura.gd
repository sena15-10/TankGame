class_name BulletAura
extends Node2D
## 自機の弾に付ける、撃った人の色の目印（仕様書 5-2）。
## 弾の画像の形を外へ太らせた「色のふち」と、その外側の細い線、まわりのうすい光でできている。
## 敵の弾には付けないので、「色のふちがある弾＝自機たちの弾、白いだけの弾＝敵の弾」と見分けられる。
## 見た目だけのもので、当たり判定やルールには関わらない。

const NODE_NAME: String = "Aura"
## 弾の画像より1つ下の高さに描く。目印が、近くを飛ぶほかの弾（とくに敵の弾）の絵をかくさないようにするため。
const Z_BELOW_BULLETS: int = -1
## 色のふちの太さ（px）。これより太いと、弾が当たり判定（半径 5px）よりずっと大きく見えてしまう。
const BAND_WIDTH: float = 2.5
## 色のふちの外側の線の太さ（px）。床の色がふちの色に近いとき（ピンクの布の上のピンクなど）でも、形が分かるようにする。
const EDGE_WIDTH: float = 1.0
## 外側の線の色。明るい色のふちには黒、暗い色のふち（紺など）には戦車の縁取りと同じクリーム色を使う。
const EDGE_DARK: Color = Color(0.0, 0.0, 0.0, 0.8)
const EDGE_LIGHT: Color = Color(1.0, 0.98, 0.92, 0.9)
## ふちの色の明るさ（0〜1）がこれより暗ければ、外側の線をクリーム色にする（黒い線では、暗い床で見えないため）。
const DARK_BAND_LUMINANCE: float = 0.3
## ふちは、弾の形の写しを、まわりに少しずつずらして重ねて作る（形にそって同じ太さになり、角が丸くなる）。
## これは1周ぶんの枚数。少ないと、ふちがでこぼこになる。
const STAMPS_PER_RING: int = 16
## 色のふちを重ねる輪（太さに対する割合）。外の輪だけだと、細い所（先のとがり）で内側にすき間ができる。
const BAND_RINGS: Array[float] = [1.0, 0.5]
## まわりの光の半径（px）と、進む向き・横向きにのばす倍率、色のうすさ。暗い床で、弾のまわりが少し明るく見える。
const GLOW_RADIUS: float = 10.0
const GLOW_STRETCH: Vector2 = Vector2(1.35, 0.95)
const GLOW_ALPHA: float = 0.22
## 光は、ふちの色を白に近づけた色にする（0 ならふちと同じ色、1 なら白）。
const GLOW_LIGHTEN: float = 0.35

var _sprite: Sprite2D = null
var _color: Color = Color.WHITE


## bullet の最初の子として目印を置く。sprite は弾の画像（向きと大きさを合わせる）、color は撃った人の色。
static func attach(bullet: Node2D, sprite: Sprite2D, color: Color) -> BulletAura:
	var aura: BulletAura = BulletAura.new()
	aura.name = NODE_NAME
	aura._sprite = sprite
	aura._color = Color(color, 1.0)
	aura.z_index = Z_BELOW_BULLETS
	# 形（透明でない所）だけを使って1色でぬるので、戦車の縁取りと同じぬり方を使う。
	aura.material = TankDecoration.get_silhouette_material()
	bullet.add_child(aura)
	bullet.move_child(aura, 0)
	return aura


## 外側の線の色（ふちの色が暗ければクリーム、明るければ黒）。
static func edge_color(band: Color) -> Color:
	return EDGE_LIGHT if band.get_luminance() < DARK_BAND_LUMINANCE else EDGE_DARK


## 目印の色（撃った人の色）。
func get_color() -> Color:
	return _color


## 目印の大きさ（px。x が進む向き、y が横）。弾の画像に、ふちと外側の線を足した大きさ。
func get_outline_size() -> Vector2:
	return _sprite_size() + Vector2.ONE * (BAND_WIDTH + EDGE_WIDTH) * 2.0


func _ready() -> void:
	rotation = _sprite.rotation


func _process(_delta: float) -> void:
	# 弾は壁で跳ね返るたびに向きが変わるので、目印も同じ向きにそろえる（描き直しはしない）。
	rotation = _sprite.rotation


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, GLOW_STRETCH)
	draw_circle(Vector2.ZERO, GLOW_RADIUS, Color(_color.lightened(GLOW_LIGHTEN), GLOW_ALPHA))
	# 先に外側の線、その上に色のふちを重ねる。重なった下の線は、外側の細い所だけが見える。
	_draw_ring(BAND_WIDTH + EDGE_WIDTH, edge_color(_color))
	for ring: float in BAND_RINGS:
		_draw_ring(BAND_WIDTH * ring, _color)
	draw_set_transform(Vector2.ZERO)


## 弾の形の写しを、中心から distance（px）はなれた輪の上に並べて描く。
func _draw_ring(distance: float, color: Color) -> void:
	var size: Vector2 = _sprite_size()
	var rect: Rect2 = Rect2(-size * 0.5, size)
	for index: int in STAMPS_PER_RING:
		var offset: Vector2 = Vector2.from_angle(TAU * float(index) / float(STAMPS_PER_RING)) * distance
		draw_set_transform(offset)
		draw_texture_rect(_sprite.texture, rect, false, color)


## 画面に出ている弾の画像の大きさ（px）。高速弾は進む向きに長い。
func _sprite_size() -> Vector2:
	return _sprite.texture.get_size() * _sprite.scale

class_name GoldShine
extends RefCounted
## 金（トリックスター（仮））の車体と砲台を、光沢のある金色にぬるシェーダー（仕様書 6-1）。
## ほかの色は「白っぽい絵 × 色」でぬるが、金でそうすると平らな黄色になり、黄の敵と見分けにくいうえ、
## 暗い所がくすんで汚れのように見えた。そこで、絵の明るさに合わせて、暗い所はこげ茶、ふつうの所は濃い金、
## いちばん明るい所は淡い金にぬり分け、光の筋を斜めに走らせ続ける（筋が出ていくと、すぐ次の筋が入る）。
## 光の筋はシェーダーの中の時間（TIME）で動かすので、毎フレームの処理は増えない。
## どの金も同じ材料（ShaderMaterial）を使い回す（光の筋は、どの金でも同じときに走る）。

## 絵の明るさ（0〜1）を、この3色にぬり分ける。
const DARK_COLOR: Color = Color(0.32, 0.2, 0.03)
const MID_COLOR: Color = Color(0.9, 0.66, 0.1)
const LIGHT_COLOR: Color = Color(1.0, 0.94, 0.62)
## 明るさがこの値までは、こげ茶から濃い金へ。そこから上は濃い金のまま、LIGHT_FROM より明るい所だけ淡い金へ。
const MID_AT: float = 0.7
const LIGHT_FROM: float = 0.86
## 光の筋: くり返す間隔（秒）、1回に車体を横切る時間（秒）、筋の太さ（絵の大きさを 1 とした幅）、明るさ（0〜1）。
## 間隔と横切る時間を同じにして、いつも光らせる（人が決めたこと）。
const SHINE_PERIOD: float = 1.2
const SHINE_SWEEP_SECONDS: float = 1.2
const SHINE_WIDTH: float = 0.09
const SHINE_STRENGTH: float = 0.75
const SHINE_COLOR: Color = Color(1.0, 0.98, 0.85)

const SHADER_CODE: String = "shader_type canvas_item;\n" + TankEdge.SMOOTH_READ_CODE + """
uniform vec4 dark_color : source_color;
uniform vec4 mid_color : source_color;
uniform vec4 light_color : source_color;
uniform vec4 shine_color : source_color;
uniform float mid_at;
uniform float light_from;
uniform float shine_period;
uniform float shine_sweep_seconds;
uniform float shine_width;
uniform float shine_strength;
uniform float blend_pixels = 1.0;
// 頂点の COLOR は modulate（親から受けつぐ薄まりなどもふくむ）。fragment の COLOR には絵の色がもう
// 掛かっているので、modulate だけを頂点から受けわたし、最後に掛ける。
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 tex = smooth_read(TEXTURE, UV, blend_pixels);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 c = lum < mid_at
			? mix(dark_color.rgb, mid_color.rgb, smoothstep(0.1, mid_at, lum))
			: mix(mid_color.rgb, light_color.rgb, smoothstep(light_from, 1.0, lum));
	// 光の筋: 左上から右下へ、斜めの帯が横切る（帯が絵の外にある間は光らない）。
	float sweep = mod(TIME, shine_period) / shine_sweep_seconds;
	float pos = sweep * (1.0 + 4.0 * shine_width) - 2.0 * shine_width;
	float d = abs((UV.x + UV.y) * 0.5 - pos);
	c = mix(c, shine_color.rgb, smoothstep(shine_width, 0.0, d) * shine_strength);
	COLOR = vec4(c * tint.rgb, tex.a * tint.a);
}
"""

static var _material: ShaderMaterial = null


## 車体と砲台の絵を、光沢のある金色にする。絵に掛けていた色（modulate）は白に戻す（色はシェーダーが決めるため）。
static func apply(body_sprite: Sprite2D, turret_sprite: Sprite2D) -> void:
	for sprite: Sprite2D in [body_sprite, turret_sprite]:
		sprite.material = get_material()
		sprite.modulate = Color.WHITE


## どの金も使い回す材料。
static func get_material() -> ShaderMaterial:
	if _material == null:
		var shader: Shader = Shader.new()
		shader.code = SHADER_CODE
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter("dark_color", DARK_COLOR)
		_material.set_shader_parameter("mid_color", MID_COLOR)
		_material.set_shader_parameter("light_color", LIGHT_COLOR)
		_material.set_shader_parameter("shine_color", SHINE_COLOR)
		_material.set_shader_parameter("mid_at", MID_AT)
		_material.set_shader_parameter("light_from", LIGHT_FROM)
		_material.set_shader_parameter("shine_period", SHINE_PERIOD)
		_material.set_shader_parameter("shine_sweep_seconds", SHINE_SWEEP_SECONDS)
		_material.set_shader_parameter("shine_width", SHINE_WIDTH)
		_material.set_shader_parameter("shine_strength", SHINE_STRENGTH)
		_material.set_shader_parameter("blend_pixels", TankEdge.BLEND_PIXELS)
	return _material

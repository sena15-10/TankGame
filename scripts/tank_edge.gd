class_name TankEdge
extends RefCounted
## 戦車の絵・影・ふちを、ななめに向いてもなめらかに描くための材料（シェーダー）。
## 絵はドットのまま大きく表示するので、ふつうに回すと、ふちが階段のようにギザギザになる。
## そこで、ドットの境目だけを画面の1ピクセル分の幅でまぜる（ドットの中は、ぼかさない）。
## どの戦車も同じ材料を使い、色は modulate で決める。

## ふちの太さ（ゲームの画面の px。戦車の大きさが違っても同じ太さになる）。
const OUTLINE_WIDTH: float = 1.5
## 境目をまぜる幅（画面の1ピクセルを 1.0 とする）。
const BLEND_PIXELS: float = 1.15

## 絵と影のシェーダー。flat_color が true なら、形だけを使って1色でぬる（影用）。
const SMOOTH_SHADER_CODE: String = """
shader_type canvas_item;
uniform bool flat_color = false;
uniform float blend_pixels = 1.0;
// modulate（白の敵が消えるときの薄まりもふくむ）。
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

// 透明な所の色（黒）がふちにまざらないよう、透明度を掛けてから返す。
vec4 dot_at(sampler2D image, ivec2 at) {
	ivec2 size = textureSize(image, 0);
	if (at.x < 0 || at.y < 0 || at.x >= size.x || at.y >= size.y) {
		return vec4(0.0);
	}
	vec4 c = texelFetch(image, at, 0);
	return vec4(c.rgb * c.a, c.a);
}

void fragment() {
	vec2 p = UV * vec2(textureSize(TEXTURE, 0));
	vec2 blend = max(fwidth(p), vec2(0.0001)) * blend_pixels;
	vec2 border = floor(p + 0.5);
	vec2 rate = clamp((p - border) / blend + 0.5, 0.0, 1.0);
	ivec2 at = ivec2(border);
	vec4 up = mix(dot_at(TEXTURE, at + ivec2(-1, -1)), dot_at(TEXTURE, at + ivec2(0, -1)), rate.x);
	vec4 down = mix(dot_at(TEXTURE, at + ivec2(-1, 0)), dot_at(TEXTURE, at), rate.x);
	vec4 c = mix(up, down, rate.y);
	vec3 rgb = flat_color ? vec3(1.0) : c.rgb / max(c.a, 0.001);
	COLOR = vec4(rgb, c.a) * tint;
}
"""

## ふちのシェーダー。近くのドットまでの距離を測り、決めた太さの所までを1色でぬる。
## 絵を拡大した写しだと、砲身の先は太く、横は細くなるため、距離で決める。
const OUTLINE_SHADER_CODE: String = """
shader_type canvas_item;
uniform float width_px;
// 絵の外へ広げる幅。砲身の先は絵の端まであるので、広げないとふちが切れる。
const float MARGIN = 3.0;
const int REACH = 3;
varying vec4 tint;
varying float dot_px;

void vertex() {
	tint = COLOR;
	vec2 outward = sign(UV - 0.5);
	VERTEX += outward * MARGIN;
	UV += outward * MARGIN * TEXTURE_PIXEL_SIZE;
	dot_px = length(MODEL_MATRIX[0].xy);
}

void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	vec2 p = UV * vec2(size);
	ivec2 center = ivec2(floor(p));
	float nearest = float(REACH);
	for (int y = -REACH; y <= REACH; y++) {
		for (int x = -REACH; x <= REACH; x++) {
			ivec2 at = center + ivec2(x, y);
			if (at.x < 0 || at.y < 0 || at.x >= size.x || at.y >= size.y
					|| texelFetch(TEXTURE, at, 0).a < 0.5) {
				continue;
			}
			vec2 corner = vec2(at);
			nearest = min(nearest, distance(p, clamp(p, corner, corner + 1.0)));
		}
	}
	// 画面の1ピクセルが、ゲームの何 px にあたるか。その幅で外側をなめらかに消す。
	float pixel = max(length(dFdx(p)), 0.0001) * dot_px;
	float cover = clamp((width_px - nearest * dot_px) / pixel + 0.5, 0.0, 1.0);
	COLOR = vec4(tint.rgb, tint.a * cover);
}
"""

static var _image_material: ShaderMaterial = null
static var _shadow_material: ShaderMaterial = null
static var _outline_material: ShaderMaterial = null


## 車体・砲台の絵に使う材料。
static func get_image_material() -> ShaderMaterial:
	if _image_material == null:
		_image_material = _make_material(SMOOTH_SHADER_CODE)
		_image_material.set_shader_parameter("blend_pixels", BLEND_PIXELS)
	return _image_material


## 影に使う材料。
static func get_shadow_material() -> ShaderMaterial:
	if _shadow_material == null:
		_shadow_material = _make_material(SMOOTH_SHADER_CODE)
		_shadow_material.set_shader_parameter("blend_pixels", BLEND_PIXELS)
		_shadow_material.set_shader_parameter("flat_color", true)
	return _shadow_material


## ふちに使う材料。絵と同じ大きさのスプライトに付ける（拡大しない）。
static func get_outline_material() -> ShaderMaterial:
	if _outline_material == null:
		_outline_material = _make_material(OUTLINE_SHADER_CODE)
		_outline_material.set_shader_parameter("width_px", OUTLINE_WIDTH)
	return _outline_material


static func _make_material(code: String) -> ShaderMaterial:
	var shader: Shader = Shader.new()
	shader.code = code
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	return material

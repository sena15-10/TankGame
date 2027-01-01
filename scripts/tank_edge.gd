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

## ドットの境目をなめらかにまぜて読む関数（金の光沢のシェーダーでも使う）。
const SMOOTH_READ_CODE: String = """
// 透明な所の色（黒）がふちにまざらないよう、透明度を掛けてから返す。
vec4 dot_at(sampler2D image, ivec2 at) {
	ivec2 size = textureSize(image, 0);
	if (at.x < 0 || at.y < 0 || at.x >= size.x || at.y >= size.y) {
		return vec4(0.0);
	}
	vec4 c = texelFetch(image, at, 0);
	return vec4(c.rgb * c.a, c.a);
}

vec4 smooth_read(sampler2D image, vec2 uv, float blend_pixels) {
	vec2 p = uv * vec2(textureSize(image, 0));
	vec2 blend = max(fwidth(p), vec2(0.0001)) * blend_pixels;
	vec2 border = floor(p + 0.5);
	vec2 rate = clamp((p - border) / blend + 0.5, 0.0, 1.0);
	ivec2 at = ivec2(border);
	vec4 up = mix(dot_at(image, at + ivec2(-1, -1)), dot_at(image, at + ivec2(0, -1)), rate.x);
	vec4 down = mix(dot_at(image, at + ivec2(-1, 0)), dot_at(image, at), rate.x);
	vec4 c = mix(up, down, rate.y);
	return vec4(c.rgb / max(c.a, 0.001), c.a);
}
"""

## 絵と影のシェーダー。flat_color が true なら、形だけを使って1色でぬる（影用）。
const SMOOTH_SHADER_CODE: String = "shader_type canvas_item;\n" + SMOOTH_READ_CODE + """
uniform bool flat_color = false;
uniform float blend_pixels = 1.0;
// modulate（白の敵が消えるときの薄まりもふくむ）。
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = smooth_read(TEXTURE, UV, blend_pixels);
	COLOR = vec4(flat_color ? vec3(1.0) : c.rgb, c.a) * tint;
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

## 四角い図形（長い砲身、地雷の箱など）のシェーダー。Polygon2D の antialiased では
## なめらかにならないので、四角の辺までの距離で、外側の1ピクセルをうすくする。
const BOX_SHADER_CODE: String = """
shader_type canvas_item;
uniform vec2 box_center;
uniform vec2 box_half;
// うすくする所の分だけ、図形を外へ広げる。
const float MARGIN = 1.0;
varying vec4 tint;
varying vec2 local;

void vertex() {
	tint = COLOR;
	VERTEX += sign(VERTEX - box_center) * MARGIN;
	local = VERTEX - box_center;
}

void fragment() {
	vec2 pixel = max(fwidth(local), vec2(0.0001));
	vec2 cover = clamp((box_half - abs(local)) / pixel + 0.5, 0.0, 1.0);
	COLOR = vec4(tint.rgb, tint.a * cover.x * cover.y);
}
"""

static var _image_material: ShaderMaterial = null
static var _shadow_material: ShaderMaterial = null
## 四角の位置と大きさごとの、図形の材料。
static var _box_materials: Dictionary[Rect2, ShaderMaterial] = {}
## 太さごとの、ふちの材料。
static var _outline_materials: Dictionary[float, ShaderMaterial] = {}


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
static func get_outline_material(width: float = OUTLINE_WIDTH) -> ShaderMaterial:
	if not _outline_materials.has(width):
		var material: ShaderMaterial = _make_material(OUTLINE_SHADER_CODE)
		material.set_shader_parameter("width_px", width)
		_outline_materials[width] = material
	return _outline_materials[width]


## 四角い図形に使う材料。box は図形の中での位置と大きさ。
static func get_box_material(box: Rect2) -> ShaderMaterial:
	if not _box_materials.has(box):
		var material: ShaderMaterial = _make_material(BOX_SHADER_CODE)
		material.set_shader_parameter("box_center", box.get_center())
		material.set_shader_parameter("box_half", box.size / 2.0)
		_box_materials[box] = material
	return _box_materials[box]


static func _make_material(code: String) -> ShaderMaterial:
	var shader: Shader = Shader.new()
	shader.code = code
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	return material

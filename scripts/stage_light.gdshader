shader_type canvas_item;
render_mode blend_premul_alpha;

// 1マス1ドットの地図。赤 = 壁、緑 = 穴。
uniform sampler2D cells : filter_nearest, repeat_disable;
uniform vec2 grid;
// 41〜50面の黒い壁は、光る縁を自分で持っているので、明るいふちを足さない。
uniform float wall_shine = 1.0;
// 横の面が始まる高さ（マスの上はしを 0、下はしを 1 とする）。WallPainter.SIDE_HEIGHT に合わせる。
uniform float side_start;
// 床に落ちる影の長さ（マス）と濃さ。
uniform float shadow_length = 1.15;
uniform float shadow_strength = 0.55;
// 壁ぎわの暗さと、部屋のすみの暗さ。
uniform float contact_strength = 0.55;
uniform float corner_dark = 0.52;
// 穴の丸の半径（マス）。Stage.HOLE_RADIUS に合わせる。
uniform float hole_radius;

const vec2 LIGHT_DIR = vec2(0.648, 0.762);
const vec3 SHADE = vec3(0.03, 0.04, 0.10);
const vec3 LAMP = vec3(1.0, 0.82, 0.54);

float wall_at(vec2 p) { return texture(cells, p / grid).r; }
// 穴の黒い丸の中か。
float in_hole(vec2 p) { return texture(cells, p / grid).g * step(distance(fract(p), vec2(0.5)), hole_radius); }

void fragment() {
	vec2 p = UV * grid;
	float lamp = 1.0 - smoothstep(0.15, 1.05, distance(UV * vec2(1.3, 1.0), vec2(0.48, 0.38)));
	float dark = 0.0;
	vec3 shine = vec3(0.0);
	if (wall_at(p) > 0.5) {
		vec2 f = fract(p);
		float side = (1.0 - wall_at(p + vec2(0.0, 1.0))) * step(side_start, f.y);
		dark = mix(0.42, 0.0, lamp) + side * mix(0.30, 0.62, f.y);
		float edge = max((1.0 - wall_at(p - vec2(0.0, 1.0))) * (1.0 - smoothstep(0.03, 0.22, f.y)),
				(1.0 - wall_at(p - vec2(1.0, 0.0))) * (1.0 - smoothstep(0.03, 0.18, f.x)));
		shine = LAMP * (edge * 0.42 + 0.05) * (0.35 + lamp) * (1.0 - side) * wall_shine;
	} else {
		float shadow = 0.0;
		for (int i = 1; i <= 24; i++) {
			float t = float(i) / 24.0;
			shadow = max(shadow, wall_at(p - LIGHT_DIR * t * shadow_length) * (1.0 - t * t * 0.75));
		}
		float contact = 0.0;
		for (int i = 0; i < 12; i++) {
			float angle = float(i) * TAU / 12.0;
			vec2 toward = vec2(cos(angle), sin(angle));
			contact += (wall_at(p + toward * 0.22) + wall_at(p + toward * 0.5) * 0.7) / 20.4;
		}
		dark = 1.0 - (1.0 - shadow * shadow_strength) * (1.0 - contact * contact_strength)
				* (1.0 - mix(corner_dark, 0.05, lamp));
		// 穴の底まで明るくすると、黒い穴が灰色にうすれて見えるので、穴には足さない。
		shine = LAMP * lamp * lamp * 0.14 * (1.0 - shadow) * (1.0 - in_hole(p));
	}
	COLOR = vec4(SHADE * dark + shine, dark);
}

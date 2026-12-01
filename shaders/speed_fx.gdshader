// Screen effects for speed, drawn over the 3D view (under the HUD):
//  - zoom blur: the edges smear outward from the centre, scaled by speed
//  - anime speed lines: white/tinted streaks flashing in from the edges
//  - boost flash and a soft vignette pulse
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur = 0.0;          // 0..1
uniform float lines = 0.0;         // 0..1 density/strength
uniform vec4 line_col : source_color = vec4(1.0);
uniform float flash = 0.0;         // 0..1
uniform vec4 flash_col : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform float vignette = 0.0;      // 0..1
uniform vec2 centre = vec2(0.5, 0.56);

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	float aspect = px.y / px.x;
	vec2 d = uv - centre;
	float r = length(d * vec2(aspect, 1.0)) / aspect * 1.6;
	vec3 col = texture(screen_tex, uv).rgb;

	// zoom blur: only towards the edges, so the road ahead stays sharp
	float bm = blur * smoothstep(0.18, 0.75, r);
	if (bm > 0.002) {
		vec3 acc = col;
		for (int i = 1; i <= 6; i++) {
			float k = float(i) / 6.0;
			acc += texture(screen_tex, uv - d * k * bm * 0.09).rgb;
		}
		col = acc / 7.0;
	}

	// speed lines: thin wedges around the centre, re-rolled ~16 times a second
	if (lines > 0.002) {
		float ang = atan(d.y * aspect, d.x);
		float slots = 90.0;
		float s = (ang / 6.2831853 + 0.5) * slots;
		float id = floor(s);
		float frame = floor(TIME * 16.0);
		float h = hash(id + frame * 13.7);
		float on = step(1.0 - 0.4 * lines, h);
		float width = 0.1 + 0.18 * hash(id * 3.1 + frame);
		float wedge = 1.0 - smoothstep(width * 0.5, width * 0.5 + 0.08, abs(fract(s) - 0.5));
		float start = 0.5 + 0.35 * hash(id * 7.7 + frame * 1.3) - 0.1 * lines;
		float len_m = smoothstep(start, start + 0.18, r);
		float a = on * wedge * len_m * clamp(lines * 1.4, 0.0, 1.0);
		col = mix(col, line_col.rgb, a * 0.72);
	}

	col = mix(col, flash_col.rgb, flash * (0.25 + 0.75 * smoothstep(0.1, 0.9, r)));
	col *= 1.0 - vignette * smoothstep(0.45, 1.0, r) * 0.65;
	COLOR = vec4(col, 1.0);
}

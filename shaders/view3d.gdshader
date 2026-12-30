// Puts the 3D picture on screen. In one pass: smooth or chunky scaling, edge
// smoothing, and the speed effects (zoom blur, anime speed lines, boost flash, vignette).
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D view_lin : filter_linear, repeat_disable;
uniform bool pixel_look = false;
uniform bool smooth_edges = true;
uniform vec2 texel = vec2(0.001);
uniform vec2 cover = vec2(1.0);    // how much of the picture fills the screen (pixel look)

uniform float blur = 0.0;          // 0..1
uniform float lines = 0.0;         // 0..1 density/strength
uniform vec4 line_col : source_color = vec4(1.0);
uniform float flash = 0.0;         // 0..1
uniform vec4 flash_col : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform float vignette = 0.0;      // 0..1
uniform vec2 centre = vec2(0.5, 0.56);

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

vec3 view_at(vec2 uv) {
	if (pixel_look) {
		// aim at the middle of a texel, so the smooth sampler gives one flat colour
		uv = (floor(uv * cover / texel) + 0.5) * texel;
	}
	return texture(view_lin, uv).rgb;
}

// Edge smoothing (the well known FXAA idea): find edges by brightness, then blend along them.
vec3 smoothed(vec2 uv) {
	vec3 m = texture(view_lin, uv).rgb;
	float lnw = luma(texture(view_lin, uv + vec2(-1.0, -1.0) * texel).rgb);
	float lne = luma(texture(view_lin, uv + vec2(1.0, -1.0) * texel).rgb);
	float lsw = luma(texture(view_lin, uv + vec2(-1.0, 1.0) * texel).rgb);
	float lse = luma(texture(view_lin, uv + vec2(1.0, 1.0) * texel).rgb);
	float lm = luma(m);
	float lo = min(lm, min(min(lnw, lne), min(lsw, lse)));
	float hi = max(lm, max(max(lnw, lne), max(lsw, lse)));
	if (hi - lo < max(0.04, hi * 0.1)) {
		return m;
	}
	vec2 dir = vec2(-((lnw + lne) - (lsw + lse)), (lnw + lsw) - (lne + lse));
	float red = max((lnw + lne + lsw + lse) * 0.03125, 0.0078);
	dir = clamp(dir / (min(abs(dir.x), abs(dir.y)) + red), vec2(-8.0), vec2(8.0)) * texel;
	vec3 a = 0.5 * (texture(view_lin, uv + dir * (1.0 / 3.0 - 0.5)).rgb + texture(view_lin, uv + dir * (2.0 / 3.0 - 0.5)).rgb);
	vec3 b = a * 0.5 + 0.25 * (texture(view_lin, uv - dir * 0.5).rgb + texture(view_lin, uv + dir * 0.5).rgb);
	float lb = luma(b);
	return (lb < lo || lb > hi) ? a : b;
}

void fragment() {
	vec2 uv = UV;
	float aspect = texel.y / texel.x;
	vec2 d = uv - centre;
	float r = length(d * vec2(aspect, 1.0)) / aspect * 1.6;
	vec3 col = smooth_edges ? smoothed(uv) : view_at(uv);

	// zoom blur: only towards the edges, so the road ahead stays sharp
	float bm = blur * smoothstep(0.18, 0.75, r);
	if (bm > 0.002) {
		vec3 acc = col;
		for (int i = 1; i <= 6; i++) {
			float k = float(i) / 6.0;
			acc += view_at(uv - d * k * bm * 0.09);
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

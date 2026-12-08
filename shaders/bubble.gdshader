// Bubble Shield, cel style: clear middle, bright hard rim, a white highlight
// crescent and a band of light sliding up the bubble.
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;

varying float wy;

void vertex() {
	wy = VERTEX.y;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float rim = 1.0 - dot(n, normalize(VIEW));
	vec3 c = vec3(0.55, 0.88, 1.0);
	float a = 0.1;
	if (rim > 0.8) {
		c = vec3(1.0);
		a = 0.95;
	} else if (rim > 0.64) {
		c = vec3(0.4, 0.8, 1.0);
		a = 0.6;
	}
	if (fract(wy * 0.9 - TIME * 0.7) < 0.1 && rim < 0.64) {
		a = 0.3;
	}
	if (dot(n, normalize(vec3(-0.5, 0.6, 0.62))) > 0.978 || dot(n, normalize(vec3(-0.2, 0.28, 0.94))) > 0.994) {
		c = vec3(1.0);
		a = 0.92;
	}
	ALBEDO = c;
	ALPHA = a;
}

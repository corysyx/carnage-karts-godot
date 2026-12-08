// Blood splat decal on a flat quad: a wobbly pool with spikes and satellite
// droplets, a darker dried edge, a deeper centre and a wet glint.
// COLOR.a is a per-splat seed; 1.0 means "plain oval" (tyre tracks).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform bool boxy = false;      // tyre lines: fill the whole strip

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec3 col = COLOR.rgb;
	if (COLOR.a > 0.995) {
		if (r > 1.0 && !boxy) {
			discard;
		}
	} else {
		float seed = COLOR.a * 37.0;
		float a = atan(p.y, p.x);
		float edge = 0.5 + 0.13 * sin(a * 3.0 + seed) + 0.08 * sin(a * 7.0 + seed * 2.3) + 0.05 * sin(a * 13.0 + seed * 5.1);
		edge += 0.3 * pow(max(0.0, sin(a * 2.5 + seed * 1.7)), 10.0);
		edge += 0.18 * pow(max(0.0, sin(a * 4.0 - seed * 2.9)), 14.0);
		bool inside = r < edge;
		float rimd = edge - r;
		for (int i = 0; i < 6; i++) {
			float fi = float(i) + 1.0;
			float ang = seed * fi * 1.31;
			float d = 0.74 + 0.16 * sin(seed * fi * 0.77);
			float rad = 0.045 + 0.05 * fract(seed * fi * 0.37);
			float dd = rad - length(p - d * vec2(cos(ang), sin(ang)));
			if (dd > 0.0) {
				inside = true;
				rimd = max(rimd, dd);
			}
		}
		if (!inside) {
			discard;
		}
		if (rimd < 0.035) {
			col *= 0.62;
		} else if (r < edge * 0.5) {
			col *= 0.84;
		}
		vec2 g = p - vec2(-0.16, -0.14);
		if (g.x * g.x * 9.0 + g.y * g.y * 30.0 < 0.03 && r < edge) {
			col = mix(col, vec3(1.0, 0.72, 0.72), 0.7);
		}
	}
	ALBEDO = col;
	ALPHA = 1.0;
}

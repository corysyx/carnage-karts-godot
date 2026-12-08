// Shockwave ring lying on the ground: hard-edged, thins as it spreads.
// COLOR.a carries the progress (0..1).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = COLOR.a;
	float th = mix(0.4, 0.05, t);
	if (r > 1.0 || r < 1.0 - th) {
		discard;
	}
	ALBEDO = r > 1.0 - th * 0.45 ? COLOR.rgb : vec3(1.0);
}

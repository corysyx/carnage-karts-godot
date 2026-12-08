// Soft light halo, added on top of the picture (fire, sparks, jets, hit stars).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float g = max(0.0, 1.0 - r);
	ALBEDO = COLOR.rgb;
	ALPHA = g * g * COLOR.a;
}

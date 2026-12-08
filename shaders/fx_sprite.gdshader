// Hand-drawn effect sprite on a camera-facing quad (smoke, dust, fire puffs).
// The instance colour tints the white fill; the ink outline stays dark.
// Soft edges from the drawing's own alpha; COLOR.a fades the whole puff in and out.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a * COLOR.a;
}

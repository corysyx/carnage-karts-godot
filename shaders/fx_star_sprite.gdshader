// Hand-drawn hit star (SpriteCook) on a camera-facing quad. The drawing's white
// centre stays white, its yellow spikes take the instance colour, the ink stays ink.
// (It pops out and then shrinks away; the size is set by the game.)
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 t = texture(tex, UV);
	if (t.a < 0.5) {
		discard;
	}
	vec3 c = t.rgb;
	if (t.r > 0.5) {
		c = mix(COLOR.rgb, vec3(1.0), smoothstep(0.4, 0.7, t.b));
	}
	ALBEDO = c;
}

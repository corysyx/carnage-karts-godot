// Ink outline for merged models: each vertex carries its own push-out vector
// (worked out per part before merging) in UV.xy + UV2.x.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 ink : source_color = vec4(0.16, 0.09, 0.19, 1.0);

void vertex() {
	VERTEX += vec3(UV, UV2.x);
}

void fragment() {
	ALBEDO = ink.rgb;
}

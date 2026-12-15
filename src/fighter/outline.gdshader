// Bright outline drawn around the opponent so they stand out from the arena.
// Used as a second pass on the fighter's materials: the mesh is drawn again,
// pushed out along its normals, showing only its back faces.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform vec4 outline_color : source_color = vec4(1.0, 0.3, 0.2, 1.0);
// Thickness in metres, before the model is scaled.
uniform float thickness = 0.035;

void vertex() {
	VERTEX += normalize(NORMAL) * thickness;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}

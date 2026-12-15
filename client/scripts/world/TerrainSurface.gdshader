shader_type canvas_item;
render_mode unshaded;

uniform vec3 season_tint = vec3(1.0);
varying vec4 ground_color;
varying float variation;

void vertex() {
	ground_color = vec4(COLOR.rgb * season_tint, COLOR.a);
	variation = 1.0 + sin(VERTEX.x * .012 + sin(VERTEX.y * .009)) * sin(VERTEX.y * .018) * .035;
}

void fragment() {
	vec4 detail = texture(TEXTURE, UV);
	// World-space variation crosses tile boundaries, with no extra texture fetch.
	vec3 surface = mix(ground_color.rgb, detail.rgb, ground_color.a * detail.a);
	COLOR = vec4(surface * variation, 1.0);
}

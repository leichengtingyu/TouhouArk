shader_type canvas_item;

uniform float contrast = 1.0;

void fragment() {
	COLOR.rgb = mix(vec3(0.55, 0.36, 0.24), COLOR.rgb, contrast);
}

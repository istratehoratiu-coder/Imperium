shader_type spatial;
// Trees: vertex colour (sRGB, baked light and shade of the crown) times the instance tint, broken up in world space
// into leafy dapples, with no shine.
render_mode cull_disabled;

varying vec3 world_pos;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float dapple = hash(floor(world_pos * 2.5));
	ALBEDO = base * (0.8 + 0.35 * dapple);
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}

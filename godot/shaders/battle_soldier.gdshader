shader_type spatial;
// Pixel-art soldiers as upright billboards (they turn to face the camera around the vertical axis only), drawn
// with one MultiMesh per regiment. Per instance: the transform holds position and sprite size (x = width,
// y = height), COLOR tints the sprite, INSTANCE_CUSTOM.x > 0.5 mirrors it (sprites are drawn facing right).
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D sprite : source_color, filter_nearest;

varying float flip;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	cam_right = normalize(vec3(cam_right.x, 0.0, cam_right.z) + vec3(1e-5, 0.0, 0.0));
	flip = INSTANCE_CUSTOM.x;
	// The quad is 1 x 1 with its bottom edge at y = 0 (centre_offset), so VERTEX.x is -0.5..0.5 and VERTEX.y 0..1.
	vec3 world = origin + cam_right * (VERTEX.x * w) + vec3(0.0, VERTEX.y * h, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 uv = UV;
	if (flip > 0.5) {
		uv.x = 1.0 - uv.x;
	}
	vec4 c = texture(sprite, uv);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * COLOR.rgb;
}

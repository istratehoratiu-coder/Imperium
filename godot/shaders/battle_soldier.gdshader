shader_type spatial;
// Soldiers as upright billboards (they turn to face the camera around the vertical axis only), drawn with one
// MultiMesh per regiment. The texture is an animation sheet: `frames` columns of frames, `variants` rows of look
// variants. Per instance: the transform holds position and sprite size (x = width, y = height), COLOR tints the
// sprite, INSTANCE_CUSTOM.x > 0.5 mirrors it (sprites are drawn facing right), INSTANCE_CUSTOM.y is the animation
// frame and INSTANCE_CUSTOM.z the variant.
//
// To keep the hand-drawn sheets from reading as flat pixel art, the silhouette is cut from the bilinear alpha (smooth
// curves instead of stair steps), and each figure is lit: edges facing the sun catch light, edges away from it and
// the feet fall into shade, as if the men were small rounded figures standing in daylight.
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D sprite : source_color, filter_nearest_mipmap;
uniform sampler2D sprite_smooth : source_color, filter_linear_mipmap;
uniform int frames = 1;
uniform int variants = 1;
uniform vec3 to_sun = vec3(0.4, 0.75, 0.5); // world direction towards the sun
uniform float light = 0.85; // overall brightness of the figures

varying float flip;
varying vec2 cell;
varying float sun_side; // > 0: the sun is to the camera's right

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	cam_right = normalize(vec3(cam_right.x, 0.0, cam_right.z) + vec3(1e-5, 0.0, 0.0));
	flip = INSTANCE_CUSTOM.x;
	cell = floor(INSTANCE_CUSTOM.yz + 0.5);
	sun_side = dot(normalize(vec3(to_sun.x, 0.0, to_sun.z)), cam_right);
	// The quad is 1 x 1 with its bottom edge at y = 0 (centre_offset), so VERTEX.x is -0.5..0.5 and VERTEX.y 0..1.
	vec3 world = origin + cam_right * (VERTEX.x * w) + vec3(0.0, VERTEX.y * h, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

vec2 to_atlas(vec2 uv) {
	uv = clamp(uv, vec2(0.002), vec2(0.998)); // stay inside this frame
	return (cell + uv) / vec2(float(frames), float(variants));
}

void fragment() {
	vec2 uv = UV;
	if (flip > 0.5) {
		uv.x = 1.0 - uv.x;
	}
	vec2 texel = 1.0 / vec2(textureSize(sprite, 0));
	vec2 cell_uv = vec2(float(frames), float(variants)); // frame-space step for one atlas texel
	vec2 step_uv = texel * cell_uv;

	vec4 smooth_c = texture(sprite_smooth, to_atlas(uv));
	if (smooth_c.a < 0.5) {
		discard;
	}
	vec4 sharp = texture(sprite, to_atlas(uv));
	// Inside the figure keep the crisp painted detail; along the smoothed rim take the averaged colour.
	vec3 col = sharp.a > 0.5 ? sharp.rgb : smooth_c.rgb / max(smooth_c.a, 0.001);

	// Edge normals from the alpha: which way the rim of the figure faces.
	float a_l = texture(sprite_smooth, to_atlas(uv - vec2(step_uv.x * 1.5, 0.0))).a;
	float a_r = texture(sprite_smooth, to_atlas(uv + vec2(step_uv.x * 1.5, 0.0))).a;
	float a_u = texture(sprite_smooth, to_atlas(uv - vec2(0.0, step_uv.y * 1.5))).a;
	float a_d = texture(sprite_smooth, to_atlas(uv + vec2(0.0, step_uv.y * 1.5))).a;
	float nx = a_l - a_r; // > 0 on the right-hand rim (in the drawn, unflipped frame)
	float ny = a_d - a_u; // > 0 on the top rim
	if (flip > 0.5) {
		nx = -nx;
	}
	float side = clamp(sun_side * 1.4, -1.0, 1.0);
	float shade = 1.0 + nx * side * 0.32 + ny * 0.18;
	// Feet in the shade of the body, heads in the open sky.
	shade *= mix(0.72, 1.06, smoothstep(0.0, 0.55, 1.0 - UV.y));
	ALBEDO = col * COLOR.rgb * shade * light;
}

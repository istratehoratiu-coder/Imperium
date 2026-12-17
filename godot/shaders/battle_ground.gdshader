shader_type spatial;
// The battlefield ground: the terrain mesh's vertex colour (height and woods, in sRGB) broken up in world space
// into meadow grass of varying tone, sun-dried patches, bare trodden earth and fine grain, so the field reads as a
// real meadow rather than a flat green sheet.
render_mode cull_disabled;

varying vec3 world_pos;

float hash(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.07 + vec2(13.7, 5.3);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 base = pow(COLOR.rgb, vec3(2.2)); // sRGB vertex colour to linear
	float broad = fbm(p * 0.018);
	float mid = fbm(p * 0.09 + 31.0);
	float fine = vnoise(p * 1.7);
	float grain = vnoise(p * 7.0);

	vec3 col = base * mix(0.78, 1.12, broad);
	// Sun-bleached, yellower grass in drifts.
	vec3 dry = vec3(0.3, 0.26, 0.13);
	col = mix(col, dry, smoothstep(0.5, 0.72, mid) * 0.45);
	// Lusher, darker clumps.
	col *= mix(1.0, 0.8, smoothstep(0.55, 0.8, fbm(p * 0.25 + 7.0)));
	// Bare earth where the turf has worn through.
	vec3 earth = vec3(0.19, 0.14, 0.09);
	float bare = smoothstep(0.66, 0.78, fbm(p * 0.035 + 91.0) + (fine - 0.5) * 0.15);
	col = mix(col, earth, bare * 0.5);
	// Blades and pebbles: fine light/dark grain.
	col *= 0.86 + 0.24 * fine * 0.5 + 0.14 * grain;
	// Real grass is less green than it looks in the mind's eye: pull towards olive grey.
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(vec3(l), col, 0.72) * vec3(1.02, 0.97, 0.9) * 0.82;
	ALBEDO = col;
	// The terrain mesh is wound so we see its back faces: keep the normal pointing up out of the ground.
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}

// Paints the campaign board as a natural map seen from high above: relief-shaded terrain (green lowlands, dry
// Mediterranean scrub, desert, rocky ranges with snow), smooth coastlines and a sea that deepens away from the
// shore. Ownership is laid over the land as a translucent wash that grows stronger towards a region's edge, with
// a fine border line, the way a strategy map marks territory.
//
// Raster (see MapRasterData): R = region, G = coast/border flags, B = sea depth (sea) or shade noise (land).
// fill_palette: per region, rgb = owner wash colour, a = wash strength.
// border_palette: per region, rgb = border line colour, a = highlight (hover / selection lightening).
// Mountain ranges come in as segments in raster pixels (ax, ay, bx, by) with (half-width, height) each.
shader_type canvas_item;

const int MAX_RANGES = 96;

uniform sampler2D fill_palette : filter_nearest;
uniform sampler2D border_palette : filter_nearest;
uniform vec4 ranges[MAX_RANGES];
uniform vec2 range_shape[MAX_RANGES];
uniform int range_count = 0;
uniform float pixels_per_degree = 30.0;
uniform float lat_max = 57.0;

const vec3 DEEP_SEA = vec3(0.07, 0.17, 0.27);
const vec3 OPEN_SEA = vec3(0.11, 0.27, 0.38);
const vec3 SHALLOW_SEA = vec3(0.17, 0.38, 0.45);
const vec3 SURF = vec3(0.72, 0.78, 0.74);
const vec3 SAND = vec3(0.76, 0.69, 0.52);
const vec3 LUSH = vec3(0.3, 0.38, 0.19);
const vec3 FOREST = vec3(0.18, 0.26, 0.13);
const vec3 SCRUB = vec3(0.47, 0.45, 0.28);
const vec3 DRY = vec3(0.64, 0.56, 0.37);
const vec3 DESERT = vec3(0.8, 0.67, 0.45);
const vec3 ROCK = vec3(0.46, 0.42, 0.36);
const vec3 SNOW = vec3(0.92, 0.93, 0.95);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return s;
}

// Sharp crests: valleys and ridges like real ranges.
float ridged(vec2 p) {
	float s = 0.0;
	float a = 0.55;
	for (int i = 0; i < 5; i++) {
		float n = 1.0 - abs(vnoise(p) * 2.0 - 1.0);
		s += a * n * n;
		p = p * 2.1 + vec2(3.7, 11.3);
		a *= 0.5;
	}
	return s;
}

// How mountainous a spot is (0 = plain) from the range segments.
float range_mask(vec2 p) {
	float m = 0.0;
	for (int i = 0; i < MAX_RANGES; i++) {
		if (i >= range_count) break;
		vec4 s = ranges[i];
		vec2 a = s.xy;
		vec2 ab = s.zw - a;
		float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
		float d = length(p - a - ab * t) / range_shape[i].x;
		m = max(m, exp(-d * d) * range_shape[i].y);
	}
	return m;
}

float elevation(vec2 p, float mask) {
	float base = fbm(p / 70.0) * 0.14 + fbm(p / 24.0) * 0.035;
	float peaks = ridged(p / 16.0 + 3.0);
	return base + mask * (0.35 + 0.75 * peaks);
}

ivec2 clamp_px(ivec2 q, ivec2 size) {
	return clamp(q, ivec2(0), size - 1);
}

int region_of(vec4 d) {
	return int(round(d.r * 255.0));
}

void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	vec2 p = UV * vec2(size); // raster pixels
	vec2 q = p - 0.5;
	ivec2 i0 = ivec2(floor(q));
	vec2 f = fract(q);

	// The four texels around this point, for smooth coasts and borders.
	vec4 d00 = texelFetch(TEXTURE, clamp_px(i0, size), 0);
	vec4 d10 = texelFetch(TEXTURE, clamp_px(i0 + ivec2(1, 0), size), 0);
	vec4 d01 = texelFetch(TEXTURE, clamp_px(i0 + ivec2(0, 1), size), 0);
	vec4 d11 = texelFetch(TEXTURE, clamp_px(i0 + ivec2(1, 1), size), 0);
	int r00 = region_of(d00);
	int r10 = region_of(d10);
	int r01 = region_of(d01);
	int r11 = region_of(d11);
	vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);

	// Land fraction and sea depth from a soft 4 x 4 texel kernel, so coasts are smooth curves, not steps.
	float land_w = 0.0;
	float depth = 0.0;
	float wsum = 0.0;
	for (int j = -1; j <= 2; j++) {
		for (int i = -1; i <= 2; i++) {
			ivec2 t = i0 + ivec2(i, j);
			vec2 dv = vec2(t) + 0.5 - p;
			float k = max(0.0, 1.0 - length(dv) / 2.1);
			k *= k;
			vec4 dt = texelFetch(TEXTURE, clamp_px(t, size), 0);
			bool is_sea = region_of(dt) == 255;
			land_w += k * (is_sea ? 0.0 : 1.0);
			depth += k * (is_sea ? dt.b * 255.0 : 0.0);
			wsum += k;
		}
	}
	land_w /= wsum;
	depth /= wsum;
	float coast_noise = (vnoise(p * 0.45) - 0.5) * 0.2 + (vnoise(p * 1.7) - 0.5) * 0.1;
	float land = smoothstep(0.45, 0.55, land_w + coast_noise);

	// --- sea
	depth = clamp(depth / 14.0 + (fbm(p / 40.0) - 0.5) * 0.2, 0.0, 1.0);
	vec3 sea = mix(SHALLOW_SEA, OPEN_SEA, smoothstep(0.0, 0.5, depth));
	sea = mix(sea, DEEP_SEA, smoothstep(0.35, 1.0, depth));
	float waves = fbm(p / 3.0 + vec2(TIME * 0.15, TIME * 0.05)) - 0.5;
	sea *= 1.0 + waves * 0.12;
	float surf = (1.0 - smoothstep(0.0, 0.09, depth)) * (0.5 + 0.5 * sin(TIME * 1.3 + vnoise(p * 0.4) * 12.0));
	sea = mix(sea, SURF, surf * 0.25 * (1.0 - land));

	// --- land
	float lat = lat_max - p.y / pixels_per_degree;
	float mask = range_mask(p);
	float e = elevation(p, mask);
	float ex = elevation(p + vec2(0.8, 0.0), mask);
	float ey = elevation(p + vec2(0.0, 0.8), mask);
	vec3 n = normalize(vec3(-(ex - e) * 9.0, -(ey - e) * 9.0, 1.0));
	vec3 sun = normalize(vec3(-0.65, -0.75, 0.9)); // from the north-west, as on relief maps
	float lit = clamp(dot(n, sun) / sun.z, 0.0, 1.6);

	float moist = fbm(p / 55.0 + 40.0);
	float aridity = smoothstep(46.0, 35.0, lat + (moist - 0.5) * 6.0);
	vec3 col = mix(LUSH, SCRUB, aridity);
	col = mix(col, DRY, smoothstep(0.55, 1.0, aridity) * 0.7);
	col = mix(col, DESERT, smoothstep(34.0, 31.0, lat + (moist - 0.5) * 3.0));
	float woods = smoothstep(0.52, 0.66, fbm(p / 18.0 + 7.0) + (1.0 - aridity) * 0.08 + mask * 0.15);
	col = mix(col, FOREST, woods * (1.0 - aridity * 0.75) * 0.8);
	float fields = vnoise(p * 0.7) * 0.06 - 0.03;
	col += vec3(fields, fields * 0.8, fields * 0.4);
	col = mix(col, ROCK, smoothstep(0.3, 0.65, e) * clamp(mask * 2.0, 0.0, 0.9));
	float snow_line = mix(1.15, 0.9, smoothstep(38.0, 47.0, lat));
	col = mix(col, SNOW, smoothstep(snow_line, snow_line + 0.12, e) * smoothstep(0.5, 0.8, mask) * 0.9);
	col *= mix(0.6, 1.25, clamp(lit * 0.62, 0.0, 1.0));
	// A pale beach where the land meets the sea.
	col = mix(col, SAND, (1.0 - smoothstep(0.55, 0.7, land_w + coast_noise)) * 0.4);

	// --- ownership: the region of the nearest texel, washed with its owner's colour.
	ivec2 near = clamp_px(ivec2(floor(p)), size);
	vec4 dn = texelFetch(TEXTURE, near, 0);
	int region = region_of(dn);
	if (region < 254) {
		vec4 tint = texelFetch(fill_palette, ivec2(region, 0), 0);
		vec4 edge_info = texelFetch(border_palette, ivec2(region, 0), 0);
		// How close a region edge is: look around for other regions.
		float other = 0.0;
		for (int k = 0; k < 8; k++) {
			float ang = float(k) * 0.785398;
			for (int r = 1; r <= 2; r++) {
				vec2 o = vec2(cos(ang), sin(ang)) * float(r) * 3.0;
				int rr = region_of(texelFetch(TEXTURE, clamp_px(near + ivec2(o), size), 0));
				if (rr != region && rr != 255) other += r == 1 ? 0.09 : 0.035;
			}
		}
		float glow = clamp(other, 0.0, 1.0);
		float lum = dot(col, vec3(0.3, 0.59, 0.11));
		vec3 washed = tint.rgb * (0.45 + 0.85 * lum);
		col = mix(col, washed, clamp(tint.a * (0.8 + 1.6 * glow), 0.0, 0.88));
		col = mix(col, vec3(1.0), edge_info.a * 0.5 * (0.5 + 0.5 * lum));
	}

	// --- a smooth border line where the four texels disagree (land against land).
	int ra = r00;
	vec4 same = vec4(1.0, r10 == ra ? 1.0 : 0.0, r01 == ra ? 1.0 : 0.0, r11 == ra ? 1.0 : 0.0);
	bool mixed = (r10 != ra || r01 != ra || r11 != ra);
	bool all_land = r00 != 255 && r10 != 255 && r01 != 255 && r11 != 255;
	if (mixed && all_land) {
		float wa = dot(w, same);
		float line = 1.0 - smoothstep(0.1, 0.38, abs(wa - 0.5));
		int line_region = region < 254 ? region : (ra < 254 ? ra : -1);
		vec3 line_col = vec3(0.16, 0.12, 0.08);
		if (line_region >= 0) {
			line_col = texelFetch(border_palette, ivec2(line_region, 0), 0).rgb;
		}
		col = mix(col, line_col, line * 0.85);
	}

	vec3 c = mix(sea, col, land);
	// A dark rim along the shore, like an ink coastline.
	float rim = 1.0 - abs(land - 0.5) * 2.0;
	c = mix(c, vec3(0.12, 0.13, 0.11), rim * rim * 0.3);
	COLOR = vec4(c, 1.0);
}

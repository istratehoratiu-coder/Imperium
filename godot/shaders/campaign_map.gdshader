// Paints the campaign board as an old hand-drawn map, in the manner of ancient and medieval charts: aged parchment,
// a pale watercolour sea with ink coastlines and ripple lines hatched along the shore, little drawn mountains along
// the great ranges, clumps of tree symbols for forests, stippled desert and the odd wave stroke out at sea.
// Ownership is a watercolour wash, stronger towards a region's edge, with a dotted ink border.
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

const vec3 PARCHMENT = vec3(0.89, 0.81, 0.63);
const vec3 PARCHMENT_DARK = vec3(0.72, 0.6, 0.42);
const vec3 SEA_WASH = vec3(0.64, 0.74, 0.72);
const vec3 INK = vec3(0.2, 0.14, 0.09);
const vec3 SEPIA = vec3(0.42, 0.3, 0.19);
const vec3 TREE_GREEN = vec3(0.47, 0.52, 0.3);
const vec3 MOUNTAIN_SHADE = vec3(0.62, 0.5, 0.34);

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

ivec2 clamp_px(ivec2 q, ivec2 size) {
	return clamp(q, ivec2(0), size - 1);
}

int region_of(vec4 d) {
	return int(round(d.r * 255.0));
}

bool land_at(sampler2D tex, vec2 p, ivec2 size) {
	return region_of(texelFetch(tex, clamp_px(ivec2(floor(p)), size), 0)) != 255;
}

// Ink coverage of a line at distance d (raster pixels) for a pen `w` wide, anti-aliased over `aa`.
float pen(float d, float w, float aa) {
	return 1.0 - smoothstep(w * 0.5 - aa, w * 0.5 + aa, d);
}

// Signed distance from p to the line through a and b.
float side(vec2 p, vec2 a, vec2 b) {
	vec2 e = b - a;
	return (e.x * (p.y - a.y) - e.y * (p.x - a.x)) / length(e);
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	return length(p - a - ab * t);
}

// A little drawn mountain: ink outline, hatched shady flank. Returns (ink, shade, fill) coverage.
// `q` is in raster pixels relative to the foot centre (y down), `h` the peak height, `w` the half base width.
vec3 mountain_glyph(vec2 q, float h, float w, float lean, float aa) {
	vec2 apex = vec2(lean, -h);
	vec2 bl = vec2(-w, 0.0);
	vec2 br = vec2(w, 0.0);
	bool inside = side(q, bl, apex) >= 0.0 && side(q, apex, br) >= 0.0 && q.y <= 0.0;
	float ink = 0.0;
	if (q.y <= 0.3) {
		ink = max(pen(seg_dist(q, bl, apex), 1.0, aa), pen(seg_dist(q, apex, br), 1.0, aa));
	}
	float shade = 0.0;
	float fill = 0.0;
	if (inside) {
		fill = 1.0;
		vec2 ridge_foot = vec2(lean * 0.3 + w * 0.15, 0.0);
		if (side(q, ridge_foot, apex) < 0.0) {
			// The shadowed flank: a brown wash with a few hatch strokes.
			shade = 0.7 + 0.3 * step(0.7, fract((q.x - q.y) * 0.45));
		}
		ink = max(ink, pen(seg_dist(q, apex, apex + (ridge_foot - apex) * 0.55), 0.7, aa));
	}
	return vec3(ink, shade, fill);
}

// A round-topped tree: canopy outline, shade underneath, a short trunk. Returns (ink, shade, fill).
vec3 tree_glyph(vec2 q, float r, float aa) {
	vec2 c = vec2(0.0, -r - 1.2);
	float d = length((q - c) * vec2(1.0, 1.15));
	float ink = pen(abs(d - r), 0.8, aa);
	float fill = d < r ? 1.0 : 0.0;
	float shade = (d < r && q.y > c.y + r * 0.15) ? 1.0 : 0.0;
	ink = max(ink, (abs(q.x) < 0.45 && q.y > c.y + r * 0.8 && q.y < 0.3) ? 1.0 : 0.0);
	return vec3(ink, shade, fill);
}

void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	vec2 p = UV * vec2(size); // raster pixels
	vec2 q = p - 0.5;
	ivec2 i0 = ivec2(floor(q));
	vec2 f = fract(q);
	float aa = max(fwidth(p.x), 0.35); // about a screen pixel, in raster pixels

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
	float coast_noise = (vnoise(p * 0.45) - 0.5) * 0.16 + (vnoise(p * 1.7) - 0.5) * 0.08;
	float lw = land_w + coast_noise;
	float land = smoothstep(0.47, 0.53, lw);

	// --- the parchment: blotchy, fibrous, browner towards the edges of the sheet.
	float stain = fbm(p / 60.0);
	float fibre = vnoise(p * vec2(1.6, 0.25)) * 0.5 + vnoise(p * 3.0) * 0.5;
	vec3 paper = mix(PARCHMENT, PARCHMENT_DARK, smoothstep(0.35, 0.85, stain) * 0.45);
	paper *= 0.95 + 0.07 * fibre;
	float spot = smoothstep(0.78, 0.84, fbm(p / 25.0 + 13.0));
	paper = mix(paper, PARCHMENT_DARK * 0.9, spot * 0.25);
	vec2 edge = min(UV, 1.0 - UV);
	float vignette = smoothstep(0.0, 0.12, min(edge.x * 1.4, edge.y));
	paper = mix(paper * vec3(0.72, 0.62, 0.48), paper, vignette);

	// --- sea: a pale watercolour wash, with ripple lines drawn along every shore.
	vec3 sea = mix(paper, paper * SEA_WASH / PARCHMENT, 0.75);
	sea *= 0.96 + 0.08 * fbm(p / 18.0 + 5.0);
	float ripple = 0.0;
	for (int k = 1; k <= 4; k++) {
		float at = float(k) * 2.4 + (vnoise(p * 0.2 + float(k)) - 0.5) * 0.6;
		ripple = max(ripple, pen(abs(depth - at), 0.75, aa * 0.9) * (1.0 - float(k - 1) * 0.2));
	}
	ripple *= step(lw, 0.47);
	sea = mix(sea, SEPIA, ripple * 0.55);
	// Now and then a wave stroke on the open sea.
	vec2 wc = floor(p / vec2(26.0, 18.0));
	vec2 wl = fract(p / vec2(26.0, 18.0));
	if (hash(wc + 3.1) > 0.72 && depth > 12.5) {
		float x = (wl.x - 0.5) * 26.0;
		float y = (wl.y - 0.5) * 18.0 + (hash(wc) - 0.5) * 6.0;
		float wave = abs(y - sin(x * 0.55) * 1.3);
		sea = mix(sea, SEPIA, pen(wave, 0.8, aa) * step(abs(x), 6.0) * 0.6);
	}

	// --- land: bare parchment, warmer in the dry south, with drawn symbols.
	float lat = lat_max - p.y / pixels_per_degree;
	vec3 col = paper * mix(vec3(1.02, 1.0, 0.96), vec3(1.0, 0.95, 0.86), smoothstep(42.0, 33.0, lat));
	float mask_here = range_mask(p);
	col = mix(col, col * MOUNTAIN_SHADE / PARCHMENT, smoothstep(0.25, 0.7, mask_here) * 0.25);

	// Desert stipple.
	float desert = smoothstep(33.5, 31.0, lat + (fbm(p / 40.0) - 0.5) * 3.0);
	if (desert > 0.0) {
		vec2 dc = floor(p / 3.0);
		vec2 dl = fract(p / 3.0) - 0.5 - (vec2(hash(dc), hash(dc + 7.0)) - 0.5) * 0.6;
		float dot_ink = pen(length(dl * 3.0), 0.9, aa) * step(0.55, hash(dc + 2.0));
		col = mix(col, SEPIA, dot_ink * desert * 0.5);
	}

	// Symbols on staggered grids, only where a symbol's foot stands on land.
	float ink = 0.0;
	vec3 sym_col = col;
	{ // forests: small trees in clumps
		float cw = 6.0;
		float ch = 5.0;
		float row = floor(p.y / ch);
		vec2 cell = vec2(floor(p.x / cw + 0.5 * mod(row, 2.0)), row);
		vec2 foot = vec2((cell.x + 0.5 - 0.5 * mod(row, 2.0)) * cw, (row + 0.9) * ch);
		foot += (vec2(hash(cell), hash(cell + 4.0)) - 0.5) * vec2(2.0, 1.0);
		float woods = fbm(foot / 22.0 + 7.0) + smoothstep(44.0, 52.0, lat) * 0.1 - smoothstep(42.0, 36.0, lat) * 0.15;
		if (woods > 0.63 && hash(cell + 9.0) > 0.3 && land_at(TEXTURE, foot, size) && range_mask(foot) < 0.3) {
			vec3 g = tree_glyph(p - foot, 1.9 + hash(cell + 1.0) * 0.6, aa);
			sym_col = mix(sym_col, TREE_GREEN * (g.y > 0.5 ? 0.78 : 1.0) * (paper / PARCHMENT), g.z * 0.85);
			ink = max(ink, g.x);
		}
	}
	if (mask_here > 0.05) { // mountains, drawn over the trees, nearer (lower) ones in front of farther ones
		float cw = 15.0;
		float ch = 10.0;
		float row = floor(p.y / ch);
		for (int dy = 0; dy <= 2; dy++) {
			float r = row + float(dy); // a peak rises into the rows above its foot
			for (int dx = -1; dx <= 1; dx++) {
				vec2 cell = vec2(floor(p.x / cw + 0.5 * mod(r, 2.0)) + float(dx), r);
				vec2 foot = vec2((cell.x + 0.5 - 0.5 * mod(r, 2.0)) * cw, (r + 0.85) * ch);
				foot += (vec2(hash(cell + 2.0), hash(cell + 6.0)) - 0.5) * vec2(3.0, 2.0);
				if (abs(p.x - foot.x) > 14.0 || p.y > foot.y + 1.0 || p.y < foot.y - 16.0) continue;
				float m = range_mask(foot);
				if (m > 0.4 + hash(cell + 5.0) * 0.3 && land_at(TEXTURE, foot, size)) {
					float h = mix(7.0, 14.0, clamp(m, 0.0, 1.0)) * (0.8 + 0.4 * hash(cell + 8.0));
					vec3 g = mountain_glyph(p - foot, h, h * 0.9, (hash(cell + 3.0) - 0.5) * 2.0, aa);
					if (g.z > 0.0) {
						sym_col = mix(col * 1.04, col * MOUNTAIN_SHADE / PARCHMENT * 0.95, g.y);
						ink = g.x;
					} else {
						ink = max(ink, g.x);
					}
				}
			}
		}
	}
	col = mix(sym_col, INK, ink * 0.85);

	// --- ownership: a watercolour glaze of the owner's colour, pooling darker along the region's edge.
	ivec2 near = clamp_px(ivec2(floor(p)), size);
	int region = region_of(texelFetch(TEXTURE, near, 0));
	if (region < 254) {
		vec4 tint = texelFetch(fill_palette, ivec2(region, 0), 0);
		vec4 edge_info = texelFetch(border_palette, ivec2(region, 0), 0);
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
		float bleed = 0.85 + 0.3 * fbm(p / 9.0 + float(region));
		float a = clamp(tint.a * (0.55 + 1.6 * glow) * bleed, 0.0, 0.75);
		vec3 glaze = mix(vec3(dot(tint.rgb, vec3(0.33))), tint.rgb, 0.7) * 1.2 + 0.15;
		col = mix(col, col * glaze, a);
		col = mix(col, vec3(1.0, 0.97, 0.88), edge_info.a * 0.45);
	}

	// --- dotted ink border where the four texels around disagree (land against land).
	int ra = region_of(texelFetch(TEXTURE, clamp_px(i0, size), 0));
	int r10 = region_of(texelFetch(TEXTURE, clamp_px(i0 + ivec2(1, 0), size), 0));
	int r01 = region_of(texelFetch(TEXTURE, clamp_px(i0 + ivec2(0, 1), size), 0));
	int r11 = region_of(texelFetch(TEXTURE, clamp_px(i0 + ivec2(1, 1), size), 0));
	vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	bool mixed = (r10 != ra || r01 != ra || r11 != ra);
	bool all_land = ra != 255 && r10 != 255 && r01 != 255 && r11 != 255;
	if (mixed && all_land) {
		float wa = dot(w, vec4(1.0, r10 == ra ? 1.0 : 0.0, r01 == ra ? 1.0 : 0.0, r11 == ra ? 1.0 : 0.0));
		float line = 1.0 - smoothstep(0.12, 0.36, abs(wa - 0.5));
		float dots = step(0.35, fract((p.x + p.y) * 0.22));
		int line_region = region < 254 ? region : (ra < 254 ? ra : -1);
		vec3 line_col = INK;
		if (line_region >= 0) {
			line_col = mix(INK, texelFetch(border_palette, ivec2(line_region, 0), 0).rgb, 0.6);
		}
		col = mix(col, line_col, line * mix(0.4, 0.9, dots));
	}

	vec3 c = mix(sea, col, land);
	// The coastline: a firm, slightly uneven ink line, as if drawn with a quill.
	float coast_d = abs(lw - 0.5) * 4.2;
	float quill = 1.0 + 0.35 * (vnoise(p * 0.3) - 0.5);
	c = mix(c, INK, pen(coast_d, 1.1 * quill, aa * 0.9) * 0.9);
	COLOR = vec4(c, 1.0);
}

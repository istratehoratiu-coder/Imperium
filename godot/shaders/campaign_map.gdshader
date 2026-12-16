// Paints the campaign board from the pre-computed raster (see MapRasterData):
// R = region, G = coast/border flags, B = sea depth or land shade.
// Region colours come from two small palette textures (fill and border per region), so repainting a
// region when its owner, hover or selection changes is a 32-pixel update instead of a whole-map repaint.
shader_type canvas_item;

uniform sampler2D fill_palette : filter_nearest;
uniform sampler2D border_palette : filter_nearest;
uniform vec4 deep_sea = vec4(0.2, 0.36, 0.52, 1.0);
uniform vec4 shallow_sea = vec4(0.42, 0.62, 0.72, 1.0);
uniform vec4 wild_land = vec4(0.6, 0.58, 0.5, 1.0);
uniform vec4 coast_line = vec4(0.25, 0.2, 0.15, 1.0);
uniform vec4 border_line = vec4(0.3, 0.22, 0.14, 1.0);

void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	ivec2 px = clamp(ivec2(UV * vec2(size)), ivec2(0), size - 1);
	vec4 d = texelFetch(TEXTURE, px, 0);
	int region = int(round(d.r * 255.0));
	int flags = int(round(d.g * 255.0));
	bool coast = (flags & 1) != 0;
	bool border = (flags & 2) != 0;
	float shade = mix(0.85, 1.08, d.b);
	vec4 c;
	if (region == 255) {
		float depth = round(d.b * 255.0);
		c = mix(shallow_sea, deep_sea, sqrt(depth / 14.0));
		if (depth == 1.0) c = mix(c, coast_line, 0.35); // surf line
	} else if (region == 254) {
		c = coast ? coast_line : border ? mix(wild_land, border_line, 0.5) : vec4(wild_land.rgb * shade, 1.0);
	} else if (coast) {
		c = coast_line;
	} else if (border) {
		c = texelFetch(border_palette, ivec2(region, 0), 0);
	} else {
		vec4 f = texelFetch(fill_palette, ivec2(region, 0), 0);
		c = vec4(f.rgb * shade, 1.0);
	}
	COLOR = vec4(c.rgb, 1.0);
}

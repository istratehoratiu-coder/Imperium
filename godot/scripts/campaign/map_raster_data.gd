class_name MapRasterData
extends Resource
## The Risk-style board as a pixel grid, pre-computed by tools/build_map.gd (MapRasterBuilder).
##
## image (RGBA8, row 0 = north, so it can be shown as-is):
##   R = region index, or SEA (255) / WILD (254, unclaimed land)
##   G = flags: bit 0 = coast (land touching sea), bit 1 = border (land touching another region)
##   B = sea: distance to land in pixels (0-14) · land: brightness variation, 0-255 maps to 0.85-1.08

const SEA := 255
const WILD := 254
const FLAG_COAST := 1
const FLAG_BORDER := 2
const PIXELS_PER_UNIT := 30.0
const SHADE_MIN := 0.85
const SHADE_MAX := 1.08

@export var image: Image
## Pairs of region indices whose land touches (smaller index first).
@export var adjacency: Array[Vector2i] = []
@export var region_count := 0
## Number of land pixels per region (0 = the region's centre is not on land).
@export var region_sizes: PackedInt32Array = []


func width() -> int:
	return image.get_width()


func height() -> int:
	return image.get_height()


## Map units (x east, y north) to image pixel coordinates (x right, y down).
func map_to_pixel(map_units: Vector2) -> Vector2:
	return Vector2(map_units.x * PIXELS_PER_UNIT, height() - map_units.y * PIXELS_PER_UNIT)


func pixel_to_map(pixel: Vector2) -> Vector2:
	return Vector2(pixel.x / PIXELS_PER_UNIT, (height() - pixel.y) / PIXELS_PER_UNIT)


## Region index under an image pixel, or -1 for sea, wilderness or outside the map.
func region_at_pixel(pixel: Vector2) -> int:
	var x := int(floor(pixel.x))
	var y := int(floor(pixel.y))
	if x < 0 or y < 0 or x >= width() or y >= height():
		return -1
	var r := int(round(image.get_pixel(x, y).r * 255.0))
	return -1 if r >= WILD else r

class_name PixelCanvas
extends RefCounted
## Tiny pixel-art canvas for placeholder sprites drawn in code. Origin bottom-left (like the Unity version);
## to_texture() flips it into a normal top-down image.

var width: int
var height: int
var pixels: PackedColorArray


func _init(w: int, h: int) -> void:
	width = w
	height = h
	pixels = PackedColorArray()
	pixels.resize(w * h)
	pixels.fill(Color(0, 0, 0, 0))


func set_px(x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= width or y >= height:
		return
	pixels[y * width + x] = c


func rect(x: int, y: int, w: int, h: int, c: Color) -> void:
	for j in range(y, y + h):
		for i in range(x, x + w):
			set_px(i, j, c)


func circle(cx: int, cy: int, r: int, c: Color) -> void:
	ellipse(cx, cy, r, r, c)


func ellipse(cx: int, cy: int, rx: int, ry: int, c: Color) -> void:
	for j in range(-ry, ry + 1):
		for i in range(-rx, rx + 1):
			if i * i / float(rx * rx) + j * j / float(ry * ry) <= 1.05:
				set_px(cx + i, cy + j, c)


## Filled triangle pointing up: base from (x0, y) to (x1, y), apex at (apex_x, apex_y).
func roof(x0: int, x1: int, y: int, apex_x: int, apex_y: int, c: Color) -> void:
	for j in range(y, apex_y + 1):
		var t := (j - y) / float(maxi(1, apex_y - y))
		var l := int(round(lerpf(x0, apex_x, t)))
		var r := int(round(lerpf(x1, apex_x, t)))
		for i in range(l, r + 1):
			set_px(i, j, c)


func line(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	var steps := maxi(absi(x1 - x0), absi(y1 - y0))
	for s in steps + 1:
		var t := 0.0 if steps == 0 else s / float(steps)
		set_px(int(round(lerpf(x0, x1, t))), int(round(lerpf(y0, y1, t))), c)


## Dark 1-pixel border around everything drawn, so sprites stay readable on any background.
func add_outline(c: Color) -> void:
	var copy := pixels.duplicate()
	for y in height:
		for x in width:
			if copy[y * width + x].a != 0.0:
				continue
			if _opaque(copy, x - 1, y) or _opaque(copy, x + 1, y) or _opaque(copy, x, y - 1) or _opaque(copy, x, y + 1):
				pixels[y * width + x] = c


func _opaque(p: PackedColorArray, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height and p[y * width + x].a != 0.0


func to_image() -> Image:
	var img := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	for y in height:
		for x in width:
			img.set_pixel(x, height - 1 - y, pixels[y * width + x])
	return img


func to_texture() -> ImageTexture:
	return ImageTexture.create_from_image(to_image())

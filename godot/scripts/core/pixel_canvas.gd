class_name PixelCanvas
extends RefCounted
## Tiny pixel-art canvas for placeholder sprites drawn in code. Origin bottom-left (like the Unity version);
## to_texture() flips it into a normal top-down image.

var width: int
var height: int
var pixels: PackedColorArray
## Added to every coordinate drawn, to shift a whole figure inside the canvas.
var ox := 0
var oy := 0


func _init(w: int, h: int) -> void:
	width = w
	height = h
	pixels = PackedColorArray()
	pixels.resize(w * h)
	pixels.fill(Color(0, 0, 0, 0))


func set_px(x: int, y: int, c: Color) -> void:
	x += ox
	y += oy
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


## A line `w` pixels wide (thickened sideways for steep lines, upwards for flat ones).
func thick_line(x0: int, y0: int, x1: int, y1: int, w: int, c: Color) -> void:
	var steep := absi(y1 - y0) >= absi(x1 - x0)
	for k in w:
		var d := k - (w - 1) / 2
		if steep:
			line(x0 + d, y0, x1 + d, y1, c)
		else:
			line(x0, y0 + d, x1, y1 + d, c)


## Draws another canvas rotated by `angle` (radians, counter-clockwise) about its point `pivot`, which lands on
## `at` here. Nearest-pixel sampling, transparent pixels skipped. Ignores this canvas's offset.
func blit_rotated(src: PixelCanvas, pivot: Vector2, angle: float, at: Vector2) -> void:
	var ca := cos(angle)
	var sa := sin(angle)
	for y in height:
		for x in width:
			var dx := x - at.x
			var dy := y - at.y
			var sx := int(round(pivot.x + dx * ca + dy * sa))
			var sy := int(round(pivot.y - dx * sa + dy * ca))
			if sx < 0 or sy < 0 or sx >= src.width or sy >= src.height:
				continue
			var col := src.pixels[sy * src.width + sx]
			if col.a != 0.0:
				pixels[y * width + x] = col


## Dark 1-pixel border around everything drawn, so sprites stay readable on any background.
func add_outline(c: Color) -> void:
	var copy := pixels.duplicate()
	for y in height:
		for x in width:
			if copy[y * width + x].a != 0.0:
				continue
			if _opaque(copy, x - 1, y) or _opaque(copy, x + 1, y) or _opaque(copy, x, y - 1) or _opaque(copy, x, y + 1):
				pixels[y * width + x] = c


## A softer border: each empty pixel next to the figure takes a darkened copy of its neighbour's colour (a
## "selective outline"), so edges read clearly without a hard black line around everything.
func add_soft_outline(darken: float) -> void:
	var copy := pixels.duplicate()
	for y in height:
		for x in width:
			if copy[y * width + x].a != 0.0:
				continue
			var n := Color(0, 0, 0, 0)
			for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				if _opaque(copy, x + d.x, y + d.y):
					n = copy[(y + d.y) * width + x + d.x]
					break
			if n.a != 0.0:
				var c := n.darkened(darken)
				c.a = 1.0
				pixels[y * width + x] = c


func _opaque(p: PackedColorArray, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height and p[y * width + x].a != 0.0


func to_image() -> Image:
	var data := PackedByteArray()
	data.resize(width * height * 4)
	var k := 0
	for y in range(height - 1, -1, -1):
		for x in width:
			var col := pixels[y * width + x]
			data[k] = col.r8
			data[k + 1] = col.g8
			data[k + 2] = col.b8
			data[k + 3] = col.a8
			k += 4
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, data)


func to_texture() -> ImageTexture:
	return ImageTexture.create_from_image(to_image())

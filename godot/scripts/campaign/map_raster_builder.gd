class_name MapRasterBuilder
extends RefCounted
## Builds the campaign board raster (port of the Unity CampaignMapRaster): which region every pixel
## belongs to, coasts, borders and which regions touch. Regions grow from their centres over the land of
## their own landmass (Sicily doesn't eat Calabria), with noisy borders so they don't look like straight
## Voronoi cuts. Deterministic. Slow in GDScript, so it runs once from tools/build_map.gd and the result
## is saved as a resource.

const SEA := MapRasterData.SEA
const WILD := MapRasterData.WILD
const UNASSIGNED := 253
const PPU := MapRasterData.PIXELS_PER_UNIT
## Land farther than this (map units) from every region centre stays unclaimed wilderness.
const MAX_REGION_RADIUS := 6.5
const MIN_SHARED_BORDER := 6
const MAX_SEA_DEPTH := 14

var width: int
var height: int
## Region per pixel, row-major, row 0 = south (like the Unity version).
var region := PackedByteArray()
var border := PackedByteArray()
var coast := PackedByteArray()
var sea_depth := PackedByteArray()
var adjacent: Array[Vector2i] = []
var region_sizes := PackedInt32Array()


## centres: region centres in longitude/latitude, one per region (max 250).
func build(centres: Array[Vector2]) -> MapRasterData:
	width = int(ceil(EuropeGeography.WIDTH * PPU))
	height = int(ceil(EuropeGeography.HEIGHT * PPU))
	var n := width * height
	region.resize(n)
	border.resize(n)
	coast.resize(n)
	sea_depth.resize(n)

	var land := PackedByteArray()
	land.resize(n)
	_fill(land, EuropeGeography.MAINLAND, 1)
	_fill(land, EuropeGeography.BLACK_SEA, 0)
	for island in EuropeGeography.ISLANDS:
		_fill(land, island, 1)

	var component := _label_components(land)
	_assign_regions(land, component, centres)
	_find_edges()
	_compute_sea_depth()
	return _to_data(centres.size())


func _index(x: int, y: int) -> int:
	return y * width + x


# ------------------------------------------------------------------ building

## Scanline fill of a (lon, lat) polygon.
func _fill(grid: PackedByteArray, lon_lat: Array, value: int) -> void:
	var count := lon_lat.size() / 2
	var pts: Array[Vector2] = []
	for i in count:
		pts.append(EuropeGeography.to_map(Vector2(lon_lat[i * 2], lon_lat[i * 2 + 1])) * PPU)

	var hits: Array[float] = []
	for y in height:
		var py := y + 0.5
		hits.clear()
		for i in count:
			var a := pts[i]
			var b := pts[(i + 1) % count]
			if (a.y <= py and b.y > py) or (b.y <= py and a.y > py):
				hits.append(a.x + (py - a.y) / (b.y - a.y) * (b.x - a.x))
		hits.sort()
		var h := 0
		while h + 1 < hits.size():
			var x0 := maxi(0, int(ceil(hits[h] - 0.5)))
			var x1 := mini(width - 1, int(floor(hits[h + 1] - 0.5)))
			for x in range(x0, x1 + 1):
				grid[_index(x, y)] = value
			h += 2


## Connected landmasses (4-neighbour flood fill). Sea = -1.
func _label_components(land: PackedByteArray) -> PackedInt32Array:
	var comp := PackedInt32Array()
	comp.resize(land.size())
	comp.fill(-1)
	var stack := PackedInt32Array()
	var next := 0
	for start in land.size():
		if land[start] == 0 or comp[start] >= 0:
			continue
		comp[start] = next
		stack.append(start)
		while stack.size() > 0:
			var p := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			var x := p % width
			var y := p / width
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var qx: int = x + d.x
				var qy: int = y + d.y
				if qx < 0 or qy < 0 or qx >= width or qy >= height:
					continue
				var q := _index(qx, qy)
				if land[q] == 0 or comp[q] >= 0:
					continue
				comp[q] = next
				stack.append(q)
		next += 1
	return comp


## Regions grow outwards from their centres over land only (cheapest-path flood with noisy step costs,
## so borders wander naturally). Islands with no centre of their own join the nearest region.
func _assign_regions(land: PackedByteArray, component: PackedInt32Array, centres: Array[Vector2]) -> void:
	var count := centres.size()
	var n := region.size()
	var cost := PackedFloat32Array()
	cost.resize(n)
	for i in n:
		region[i] = UNASSIGNED if land[i] != 0 else SEA
		cost[i] = INF

	# Step costs are fixed per pixel, so compute them once.
	var step_cost := PackedFloat32Array()
	step_cost.resize(n)
	for y in height:
		for x in width:
			if land[_index(x, y)] != 0:
				step_cost[_index(x, y)] = _step_cost(x, y)

	var heap := _MinHeap.new()
	var seeds: Array[Vector2] = []
	var seeded_components := {}
	for r in count:
		seeds.append(EuropeGeography.to_map(centres[r]))
		var start := _land_near(land, seeds[r])
		if start < 0:
			continue
		seeded_components[component[start]] = true
		cost[start] = 0.0
		region[start] = r
		heap.push(0.0, start)

	var max_cost := MAX_REGION_RADIUS * PPU
	var w := width
	var h := height
	while heap.size > 0:
		var c := heap.top_key()
		var p := heap.pop()
		if c > cost[p]:
			continue
		var px := p % w
		var py := p / w
		var r := region[p]
		for dy in range(-1, 2):
			var qy := py + dy
			if qy < 0 or qy >= h:
				continue
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var qx := px + dx
				if qx < 0 or qx >= w:
					continue
				var q := qy * w + qx
				if land[q] == 0:
					continue
				var nc := c + (1.414 if dx != 0 and dy != 0 else 1.0) * step_cost[q]
				if nc >= cost[q] or nc > max_cost:
					continue
				cost[q] = nc
				region[q] = r
				heap.push(nc, q)

	# Unreached land on a seeded landmass is wilderness. A seedless island joins, whole, the region
	# whose centre is nearest to the island's middle (Corsica goes with Sardinia, Crete with Greece).
	var island_sum := {}
	var island_count := {}
	for i in n:
		if region[i] != UNASSIGNED or seeded_components.has(component[i]):
			continue
		var k := component[i]
		island_sum[k] = island_sum.get(k, Vector2.ZERO) + Vector2((i % w + 0.5) / PPU, (i / w + 0.5) / PPU)
		island_count[k] = island_count.get(k, 0) + 1
	var island_region := {}
	for k in island_sum:
		var middle: Vector2 = island_sum[k] / float(island_count[k])
		var best := WILD
		var best_dist := MAX_REGION_RADIUS * MAX_REGION_RADIUS
		for r in count:
			var d := seeds[r].distance_squared_to(middle)
			if d < best_dist:
				best_dist = d
				best = r
		island_region[k] = best
	for i in n:
		if region[i] == UNASSIGNED:
			region[i] = island_region.get(component[i], WILD)

	region_sizes.resize(count)
	region_sizes.fill(0)
	for i in n:
		if region[i] < WILD:
			region_sizes[region[i]] += 1


## Cost of stepping onto a pixel: 0.5–1.5, varying smoothly, so borders meander.
static func _step_cost(x: int, y: int) -> float:
	var u := x / PPU
	var v := y / PPU
	return 0.5 + noise(u * 0.8 + 3.0, v * 0.8) * 0.7 + noise(u * 3.0, v * 3.0 + 9.0) * 0.3


## The land pixel at a map position, or the nearest one within 30 pixels; -1 if none.
func _land_near(land: PackedByteArray, map_units: Vector2) -> int:
	var cx := int(floor(map_units.x * PPU))
	var cy := int(floor(map_units.y * PPU))
	for radius in 31:
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var x := cx + dx
				var y := cy + dy
				if x < 0 or y < 0 or x >= width or y >= height:
					continue
				if land[_index(x, y)] != 0:
					return _index(x, y)
	return -1


func _find_edges() -> void:
	var shared := {}
	for y in height:
		for x in width:
			var i := _index(x, y)
			if x + 1 < width:
				_compare(i, i + 1, shared)
			if y + 1 < height:
				_compare(i, i + width, shared)
	for key in shared:
		if shared[key] >= MIN_SHARED_BORDER:
			adjacent.append(key)
	adjacent.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))


func _compare(p: int, q: int, shared: Dictionary) -> void:
	var a := region[p]
	var b := region[q]
	if a == b:
		return
	if a == SEA or b == SEA:
		if a != SEA:
			coast[p] = 1
		if b != SEA:
			coast[q] = 1
		return
	border[p] = 1
	border[q] = 1
	if a == WILD or b == WILD:
		return
	var key := Vector2i(mini(a, b), maxi(a, b))
	shared[key] = shared.get(key, 0) + 1


func _compute_sea_depth() -> void:
	var queue := PackedInt32Array()
	for i in region.size():
		sea_depth[i] = MAX_SEA_DEPTH
		if region[i] != SEA:
			sea_depth[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		var d := sea_depth[p] + 1
		if d >= MAX_SEA_DEPTH:
			continue
		var x := p % width
		var y := p / width
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var vx: int = x + o.x
			var vy: int = y + o.y
			if vx < 0 or vy < 0 or vx >= width or vy >= height:
				continue
			var q := _index(vx, vy)
			if sea_depth[q] <= d:
				continue
			sea_depth[q] = d
			queue.append(q)


func _to_data(count: int) -> MapRasterData:
	var bytes := PackedByteArray()
	bytes.resize(width * height * 4)
	for y in height:
		var img_row := height - 1 - y
		for x in width:
			var i := _index(x, y)
			var o := (img_row * width + x) * 4
			var r := region[i]
			bytes[o] = r
			bytes[o + 1] = coast[i] * MapRasterData.FLAG_COAST + border[i] * MapRasterData.FLAG_BORDER
			if r == SEA:
				bytes[o + 2] = sea_depth[i]
			else:
				var u := x / PPU
				var v := y / PPU
				var s := noise(u * 1.3 + 100.0, v * 1.3) * 0.6 + noise(u * 5.0, v * 5.0 + 50.0) * 0.3 + noise(u * 14.0, v * 14.0) * 0.1
				bytes[o + 2] = clampi(int(round(s * 255.0)), 0, 255)
			bytes[o + 3] = 255
	var data := MapRasterData.new()
	data.image = Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, bytes)
	data.adjacency = adjacent
	data.region_count = count
	data.region_sizes = region_sizes
	return data


# ------------------------------------------------------------------ noise

## Smooth value noise in [0, 1].
static func noise(x: float, y: float) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var xf := x - xi
	var yf := y - yi
	var u := xf * xf * (3.0 - 2.0 * xf)
	var v := yf * yf * (3.0 - 2.0 * yf)
	var a := _hash(xi, yi)
	var b := _hash(xi + 1, yi)
	var c := _hash(xi, yi + 1)
	var d := _hash(xi + 1, yi + 1)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)


## Same integer hash as the Unity version (32-bit wrap-around emulated with masks).
static func _hash(x: int, y: int) -> float:
	var h := (x * 374761393 + y * 668265263) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h ^= h >> 16
	return (h & 0xFFFFFF) / float(0x1000000)


## Binary min-heap of (cost, pixel).
class _MinHeap:
	var keys := PackedFloat32Array()
	var values := PackedInt32Array()
	var size := 0

	func push(key: float, value: int) -> void:
		if size == keys.size():
			keys.resize(maxi(1024, size * 2))
			values.resize(maxi(1024, size * 2))
		var i := size
		size += 1
		while i > 0:
			var parent := (i - 1) / 2
			if keys[parent] <= key:
				break
			keys[i] = keys[parent]
			values[i] = values[parent]
			i = parent
		keys[i] = key
		values[i] = value

	func top_key() -> float:
		return keys[0]

	func pop() -> int:
		var value := values[0]
		size -= 1
		var last_key := keys[size]
		var last_value := values[size]
		var i := 0
		while true:
			var child := i * 2 + 1
			if child >= size:
				break
			if child + 1 < size and keys[child + 1] < keys[child]:
				child += 1
			if keys[child] >= last_key:
				break
			keys[i] = keys[child]
			values[i] = values[child]
			i = child
		keys[i] = last_key
		values[i] = last_value
		return value

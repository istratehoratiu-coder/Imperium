class_name BattleView
extends Node3D
## Draws the battle in 3D: sky and sun, the hilly ground and its woods, every soldier as an upright, lit sprite
## billboard standing on the terrain, the fallen, missile volleys, drawn paths, the command radius, the selection
## and the deployment zone.
##
## The simulation moves regiments; here every man is a small steering agent anchored to his place in the ranks. Each
## has his own pace, acceleration and a slowly drifting spot around his slot, keeps his distance from the men around
## him, and can only walk (or run) so fast, so a regiment starts, stops and wheels a little raggedly, like men do,
## and its flanks fall behind in a turn instead of sprinting. In melee the front ranks pair off with enemy soldiers
## and fight them man to man (every man in reach joins in, so a regiment hit in the flank fights back along its side
## and a flanking regiment wraps round); the men who fall are the ones fighting.
##
## Every man is animated from his regiment's sprite sheet (see SoldierSprites): he idles, walks or runs with his own
## stride, winds up, strikes and recovers against his opponent, raises his shield (or parries) when the other man
## swings and staggers when a blow gets through, throws or shoots when his regiment looses a volley, and falls when
## he dies before lying among the fallen.
##
## Battle coordinates (x, z), kept in a Vector2 (x, y), map to the 3D world as (x, height, -z): the player, at
## negative z, is towards +Z and looks along -Z at the enemy.

const FOOT_HEIGHT := 1.8
const HORSE_HEIGHT := 2.5
const MAX_FALLEN_PER_SPRITE := 3000
const FLOATS_PER_SOLDIER := 20 ## MultiMesh buffer: 12 transform + 4 colour + 4 custom

# Soldier steering
const SLOT_GAIN := 2.2 ## how hard a man corrects towards his slot (per second)
const CATCH_UP := 0.25 ## extra speed a man finds when he has fallen behind his place
const ACCEL := 2.5 ## acceleration, in multiples of the regiment's speed per second
const PERSONAL_SPACE := 0.62 ## in multiples of the regiment's spacing
const WANDER := 0.14 ## how far (in spacings) a man drifts around his slot while standing
## Loose ranks (low cohesion): extra drift, extra offset from the slot and extra spacing, at cohesion 0.
const LOOSE_WANDER := 2.5 ## times WANDER
const LOOSE_JITTER := 0.9 ## spacings
const LOOSE_SPREAD := 0.15 ## fraction of the spacing
const DUEL_DISTANCE := 1.0 ## how far apart two men fighting each other stand
const DUEL_LEASH := 9.0 ## how far a man leaves his place in the ranks to fight
const PAIR_INTERVAL := 0.3 ## seconds between looks for a new opponent
const PAIR_REACH := 9.0 ## farthest enemy a man will go for
const CROWDING := 5.0 ## extra cost (distance squared) per man already fighting an enemy, to spread the fights out

# Animation
const WALK_STRIDE := 1.4 ## metres a man covers in one walk cycle (two steps); a horse covers twice as much
const RUN_STRIDE := 2.4
const DEATH_TIME := 0.75 ## seconds a man takes to fall
const MAX_DYING := 400 ## men falling at the same moment, per sprite sheet
const HURT := Color(1.0, 0.5, 0.45)

# Natural colours (sRGB): meadow, drier upland grass, shaded forest floor, bark and foliage.
const GROUND := Color(0.36, 0.42, 0.22)
const GROUND_HIGH := Color(0.46, 0.46, 0.27)
const FOREST_FLOOR := Color(0.22, 0.22, 0.13)
const TRUNK := Color(0.36, 0.29, 0.22)
const PINE := Color(0.22, 0.32, 0.2)
const PINE_LIGHT := Color(0.3, 0.4, 0.24)
const OAK := Color(0.3, 0.38, 0.17)
const OAK_LIGHT := Color(0.45, 0.5, 0.24)
const DEPLOY_ZONE := Color(0.55, 0.85, 0.4, 0.28)
const DEPLOY_EDGE := Color(0.8, 0.95, 0.6, 0.9)
const COMMAND_RING := Color(1.0, 0.85, 0.3, 0.85)
const SELECTION := Color(0.4, 1.0, 0.4)
const MISSILE_TRAIL := Color(0.92, 0.9, 0.82)
const REACH := Color(1.0, 0.78, 0.3, 0.85)
const TRAIL_STEPS := 6
const TRAIL_SPAN := 0.07 ## how far back along its flight (fraction of the flight) an arrow's trail reaches
const MISSILE := Color(0.15, 0.11, 0.08)
const WALK_PATH := Color(0.95, 0.92, 0.8)
const RUN_PATH := Color(1.0, 0.55, 0.15)
const FIELD_EDGE := Color(0.25, 0.2, 0.12, 0.7)

const SOLDIER_SHADER := preload("res://shaders/battle_soldier.gdshader")
const GROUND_SHADER := preload("res://shaders/battle_ground.gdshader")
const TREE_SHADER := preload("res://shaders/battle_tree.gdshader")

var sim: BattleSimulation
var screen: BattleScreen
var terrain: BattleTerrain

## Visual state of one regiment's soldiers. All per-soldier arrays are indexed by the soldier's slot in the ranks.
class Formation:
	var pos := PackedVector2Array()
	var hgt := PackedFloat32Array() ## ground height under each soldier
	var vel := PackedVector2Array()
	var last_slot := PackedVector2Array() ## where his slot was last frame, to march with it
	var pace := PackedFloat32Array() ## personal speed factor, about 1
	var phase := PackedFloat32Array() ## personal 0..1 offset for drifting and swinging
	var step := PackedFloat32Array() ## 0..1: where he is in his walking or running cycle
	var foe := PackedInt32Array() ## index of the enemy soldier he fights, in foe_f, or -1
	var foe_f: Array = [] ## the Formation of each man's opponent (null when none)
	var enemies: Array = [] ## formations in melee with this one this frame
	var pair_timer := 0.0
	var last_forward := Vector2.ZERO
	var count := 0
	var sheet: SoldierSprites.Sheet
	var height := FOOT_HEIGHT
	var size := Vector2.ZERO ## sprite size in battle units
	var node: MultiMeshInstance3D
	var buffer := PackedFloat32Array()

## Men falling right now, drawn from one sprite sheet.
class Dying:
	var node: MultiMeshInstance3D
	var size := Vector2.ZERO
	var pos := PackedVector2Array()
	var hgt := PackedFloat32Array()
	var start := PackedFloat32Array() ## when he was struck down (view clock)
	var flip := PackedFloat32Array()
	var variant := PackedFloat32Array()
	var rnd := PackedFloat32Array() ## how he will lie once fallen

var _formations := {} # BattleUnit -> Formation
var _to_sun := Vector3(0.4, 0.75, 0.5) ## world direction towards the sun, for lighting the soldier sprites
var _fallen := {} # Texture2D -> MultiMeshInstance3D
var _dying := {} # SoldierSprites.Sheet -> Dying
var _materials := {} # Texture2D -> ShaderMaterial
var _clock := 0.0
var _quad: QuadMesh
var _overlay: ImmediateMesh
var _volleys: ImmediateMesh
var _overlay_material: StandardMaterial3D
var _volley_material: StandardMaterial3D
var _deploy_zone: MeshInstance3D
var _everywhere := AABB(Vector3(-600, -100, -600), Vector3(1200, 300, 1200))


func setup(simulation: BattleSimulation, owner: BattleScreen) -> void:
	sim = simulation
	screen = owner
	terrain = sim.terrain
	_build_environment()
	_build_ground()
	_build_trees()
	_build_deploy_zone()
	_build_overlays()

	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	_quad.center_offset = Vector3(0, 0.5, 0)
	for u in sim.units:
		var sheet := SoldierSprites.sheet(u.unit_class, u.side.color, u.is_general, u.side.faction_id)
		var f := Formation.new()
		f.sheet = sheet
		f.height = HORSE_HEIGHT if sheet.mounted else FOOT_HEIGHT
		f.size = Vector2(f.height * sheet.frame_size.x / float(sheet.frame_size.y), f.height)
		f.count = u.men
		var capacity := maxi(1, u.start_men)
		f.pos.resize(capacity)
		f.hgt.resize(capacity)
		f.vel.resize(capacity)
		f.last_slot.resize(capacity)
		f.pace.resize(capacity)
		f.phase.resize(capacity)
		f.step.resize(capacity)
		f.foe.resize(capacity)
		f.foe.fill(-1)
		f.foe_f.resize(capacity)
		for i in capacity:
			f.pace[i] = 0.92 + 0.16 * hash01(u.id * 6151 + i * 17)
			f.phase[i] = hash01(u.id * 3079 + i * 101)
			f.step[i] = hash01(u.id * 911 + i * 7)
		for i in f.count:
			f.pos[i] = _slot(u, i, f.count)
			f.last_slot[i] = f.pos[i]
			f.hgt[i] = terrain.height_at(f.pos[i])
		f.last_forward = u.forward
		_create_formation_node(f, capacity)
		_formations[u] = f


static func to_3d(p: Vector2, height := 0.0) -> Vector3:
	return Vector3(p.x, height, -p.y)


static func to_battle(v: Vector3) -> Vector2:
	return Vector2(v.x, -v.z)


## The 3D point on the ground at a battle position, raised by `lift`.
func ground(p: Vector2, lift := 0.0) -> Vector3:
	return to_3d(p, terrain.height_at(p) + lift)


## Height of a unit's sprites (for name tags).
static func sprite_height(u: BattleUnit) -> float:
	return HORSE_HEIGHT if SoldierSprites.is_mounted(u.unit_class, u.is_general) else FOOT_HEIGHT


## Where a ray (from the camera) first meets the ground, as a battle position; null if it never does.
func ray_to_ground(from: Vector3, dir: Vector3) -> Variant:
	if dir.y > -0.0001 and from.y > 60.0:
		return null
	var step := 3.0
	var t := 0.0
	var prev := 0.0
	while t < 2500.0:
		var p := from + dir * t
		if p.y <= terrain.height_at(to_battle(p)):
			# Refine between the last point above the ground and this one.
			var lo := prev
			var hi := t
			for i in 10:
				var mid := (lo + hi) * 0.5
				var q := from + dir * mid
				if q.y <= terrain.height_at(to_battle(q)):
					hi = mid
				else:
					lo = mid
			return to_battle(from + dir * hi)
		prev = t
		t += step
		step = minf(step * 1.04, 12.0)
	return null


# ------------------------------------------------------------------ the world

func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.36, 0.5, 0.7)
	sky_material.sky_horizon_color = Color(0.76, 0.78, 0.78)
	sky_material.ground_horizon_color = Color(0.7, 0.71, 0.68)
	sky_material.ground_bottom_color = Color(0.27, 0.28, 0.22)
	sky_material.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# Aerial perspective: distant ground and woods fade into a pale haze.
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.72, 0.74)
	env.fog_density = 0.0004
	env.fog_sky_affect = 0.1
	env.fog_aerial_perspective = 0.25
	# A slightly muted, warm grade, like daylight through dust.
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.88
	env.adjustment_contrast = 1.06
	env.adjustment_brightness = 1.08
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -30.0, 0.0)
	sun.light_energy = 1.4
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.shadow_blur = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 320.0
	add_child(sun)
	_to_sun = sun.transform.basis.z.normalized()


## The terrain as one mesh straight from the height map, coloured by height and woods.
func _build_ground() -> void:
	var cols := terrain.cols
	var rows := terrain.rows
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(cols * rows)
	normals.resize(cols * rows)
	colors.resize(cols * rows)
	var c := BattleTerrain.CELL
	for j in rows:
		for i in cols:
			var k := j * cols + i
			var p := terrain.origin + Vector2(i, j) * c
			var h := terrain.heights[k]
			verts[k] = to_3d(p, h)
			var hl := terrain.heights[j * cols + maxi(i - 1, 0)]
			var hr := terrain.heights[j * cols + mini(i + 1, cols - 1)]
			var hd := terrain.heights[maxi(j - 1, 0) * cols + i]
			var hu := terrain.heights[mini(j + 1, rows - 1) * cols + i]
			normals[k] = Vector3(-(hr - hl) / (2.0 * c), 1.0, (hu - hd) / (2.0 * c)).normalized()
			var col := GROUND.lerp(GROUND_HIGH, clampf(h / 16.0, 0.0, 1.0))
			col = col.lerp(FOREST_FLOOR, terrain.forest[k])
			var n := (hash01(k * 2654435761) - 0.5) * 0.06
			col = Color(col.r + n, col.g + n * 1.2, col.b + n * 0.6)
			if absf(p.x) > terrain.half_width or absf(p.y) > terrain.half_depth:
				col = col.darkened(0.1)
			colors[k] = col
	var indices := PackedInt32Array()
	indices.resize((cols - 1) * (rows - 1) * 6)
	var n_idx := 0
	for j in rows - 1:
		for i in cols - 1:
			var k := j * cols + i
			indices[n_idx] = k
			indices[n_idx + 1] = k + 1
			indices[n_idx + 2] = k + cols
			indices[n_idx + 3] = k + 1
			indices[n_idx + 4] = k + cols + 1
			indices[n_idx + 5] = k + cols
			n_idx += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)


## Woods: broadleaf trees and conifers, one MultiMesh per kind. A few lone trees dot the open ground too.
func _build_trees() -> void:
	var transforms: Array[Transform3D] = []
	var tints: Array[Color] = []
	var kinds: Array[int] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.cols * 7919 + int(terrain.heights[terrain.heights.size() / 2] * 1000.0)
	var spacing := 4.2
	var y := terrain.origin.y
	while y < -terrain.origin.y:
		var x := terrain.origin.x
		while x < -terrain.origin.x:
			var p := Vector2(x, y) + Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.6, 1.6))
			var f := terrain.forest_at(p)
			var place := rng.randf() < f * 0.95 if f > 0.25 else rng.randf() < 0.0025
			if place:
				var s := rng.randf_range(0.75, 1.3)
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.2), s))
				transforms.append(Transform3D(basis, ground(p, -0.3)))
				var shade := rng.randf_range(0.82, 1.12)
				tints.append(Color(shade * rng.randf_range(0.94, 1.06), shade, shade * rng.randf_range(0.9, 1.05)))
				kinds.append(1 if rng.randf() < 0.45 + 0.3 * terrain.height_at(p) / 16.0 else 0)
			x += spacing
		y += spacing
	if transforms.is_empty():
		return
	# Broadleaf (oak, beech) and conifers, each kind one MultiMesh.
	for kind in 2:
		var idx: Array[int] = []
		for i in transforms.size():
			if kinds[i] == kind:
				idx.append(i)
		if idx.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _pine_mesh() if kind == 1 else _oak_mesh()
		mm.instance_count = idx.size()
		for j in idx.size():
			mm.set_instance_transform(j, transforms[idx[j]])
			mm.set_instance_color(j, tints[idx[j]])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		var mat := ShaderMaterial.new()
		mat.shader = TREE_SHADER
		node.material_override = mat
		add_child(node)


## A conifer: a tall trunk and drooping, ragged tiers of needles that narrow towards the top.
static func _pine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cylinder(st, 0.28, 0.0, 6.5, 6, TRUNK)
	var tiers := 5
	for t in tiers:
		var k := t / float(tiers - 1)
		var radius := lerpf(2.6, 0.9, k)
		var base_y := lerpf(1.6, 6.4, k)
		_skirt(st, radius, base_y, lerpf(3.0, 2.2, k), 11, PINE.lerp(PINE_LIGHT, k), 1.2, t * 1.7)
	return st.commit()


## A broadleaf tree: a short trunk forking into a crown of lumpy, overlapping clumps of leaves.
static func _oak_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cylinder(st, 0.35, 0.0, 3.2, 6, TRUNK)
	var clumps := [Vector4(0.0, 4.6, 0.0, 2.3), Vector4(1.5, 4.0, 0.6, 1.6), Vector4(-1.3, 4.2, -0.8, 1.7),
		Vector4(0.4, 5.6, -1.1, 1.5), Vector4(-0.6, 5.4, 1.2, 1.5), Vector4(0.9, 3.6, -1.4, 1.3)]
	for i in clumps.size():
		var c: Vector4 = clumps[i]
		_clump(st, Vector3(c.x, c.y, c.z), c.w, i * 3.1)
	return st.commit()


## A cone whose rim zig-zags in and out and droops, like a tier of branches.
static func _skirt(st: SurfaceTool, radius: float, base_y: float, height: float, sides: int, col: Color, droop: float, seed_value: float) -> void:
	var tip := Vector3(0.0, base_y + height, 0.0)
	var rim: Array[Vector3] = []
	for i in sides * 2:
		var a := TAU * i / (sides * 2) + seed_value
		var r := radius * (1.0 if i % 2 == 0 else 0.68) * (0.9 + 0.2 * sin(seed_value * 3.0 + i * 1.7))
		var y := base_y - (droop * 0.5 if i % 2 == 0 else 0.0)
		rim.append(Vector3(cos(a) * r, y, sin(a) * r))
	for i in rim.size():
		var p0 := rim[i]
		var p1 := rim[(i + 1) % rim.size()]
		var n := (p1 - p0).cross(tip - p0).normalized()
		if n.y < 0.0:
			n = -n
		var nn := (n + Vector3(p0.x, 0.0, p0.z).normalized() * 0.6).normalized()
		st.set_color(col.darkened(0.15))
		st.set_normal(nn)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.set_color(col.lightened(0.05))
		st.set_normal(Vector3.UP.lerp(nn, 0.5).normalized())
		st.add_vertex(tip)
		# Underside, in deep shade.
		st.set_color(col.darkened(0.4))
		st.set_normal(Vector3.DOWN)
		st.add_vertex(Vector3(0.0, base_y + height * 0.15, 0.0))
		st.add_vertex(p1)
		st.add_vertex(p0)


## A lumpy ball of leaves: a low-poly sphere pushed in and out by noise, darker underneath.
static func _clump(st: SurfaceTool, centre: Vector3, radius: float, seed_value: float) -> void:
	var rings := 5
	var segs := 8
	var pts := []
	for r in rings + 1:
		var row: Array[Vector3] = []
		var lat := PI * r / rings - PI * 0.5
		for s in segs:
			var lon := TAU * s / segs + r * 0.4
			var dir := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			var bump := 1.0 + 0.22 * sin(seed_value + lon * 3.0 + lat * 2.0) * cos(seed_value * 1.3 + lat * 3.0)
			row.append(dir * bump)
		pts.append(row)
	for r in rings:
		for s in segs:
			var quad: Array[Vector3] = [pts[r][s], pts[r][(s + 1) % segs], pts[r + 1][(s + 1) % segs], pts[r + 1][s]]
			for tri in [[0, 1, 2], [0, 2, 3]]:
				for k in tri:
					var d: Vector3 = quad[k]
					var light := clampf(0.5 + d.y * 0.5, 0.0, 1.0)
					st.set_color(OAK.darkened(0.3).lerp(OAK_LIGHT, light))
					st.set_normal(d.normalized())
					st.add_vertex(centre + Vector3(d.x * radius, d.y * radius * 0.85, d.z * radius))


static func _cylinder(st: SurfaceTool, radius: float, base_y: float, height: float, sides: int, col: Color) -> void:
	st.set_color(col)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var n0 := Vector3(cos(a0), 0.0, sin(a0))
		var n1 := Vector3(cos(a1), 0.0, sin(a1))
		var b0 := n0 * radius + Vector3(0, base_y, 0)
		var b1 := n1 * radius + Vector3(0, base_y, 0)
		var t0 := n0 * radius * 0.6 + Vector3(0, base_y + height, 0)
		var t1 := n1 * radius * 0.6 + Vector3(0, base_y + height, 0)
		for v in [[n0, b0], [n1, b1], [n1, t1], [n0, b0], [n1, t1], [n0, t0]]:
			st.set_normal(v[0])
			st.add_vertex(v[1])


## The player's deployment zone as a translucent sheet lying on the ground (shown only while deploying).
func _build_deploy_zone() -> void:
	var x0 := -BattleSimulation.DEPLOY_HALF_WIDTH
	var x1 := BattleSimulation.DEPLOY_HALF_WIDTH
	var z0 := -BattleSimulation.DEPLOY_BACK
	var z1 := -BattleSimulation.DEPLOY_FRONT
	var step := 4.0
	var nx := int(ceil((x1 - x0) / step))
	var nz := int(ceil((z1 - z0) / step))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(DEPLOY_ZONE)
	for j in nz:
		for i in nx:
			var a := Vector2(x0 + i * step, z0 + j * step)
			var b := Vector2(minf(a.x + step, x1), minf(a.y + step, z1))
			var q := [ground(a, 0.3), ground(Vector2(b.x, a.y), 0.3), ground(b, 0.3), ground(Vector2(a.x, b.y), 0.3)]
			for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
				st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_deploy_zone = MeshInstance3D.new()
	_deploy_zone.mesh = st.commit()
	_deploy_zone.material_override = mat
	_deploy_zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_deploy_zone)


func _build_overlays() -> void:
	_overlay_material = StandardMaterial3D.new()
	_overlay_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay_material.vertex_color_use_as_albedo = true
	_overlay_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_overlay_material.render_priority = 1
	_overlay = ImmediateMesh.new()
	var node := MeshInstance3D.new()
	node.mesh = _overlay
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = _everywhere
	add_child(node)

	_volley_material = StandardMaterial3D.new()
	_volley_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_volley_material.vertex_color_use_as_albedo = true
	_volley_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_volleys = ImmediateMesh.new()
	var vnode := MeshInstance3D.new()
	vnode.mesh = _volleys
	vnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vnode.custom_aabb = _everywhere
	add_child(vnode)


func _create_formation_node(f: Formation, capacity: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _quad
	mm.instance_count = capacity
	mm.visible_instance_count = f.count
	# Fill the parts of the buffer that never change: sprite size in the basis, white tint.
	f.buffer.resize(capacity * FLOATS_PER_SOLDIER)
	f.buffer.fill(0.0)
	for i in capacity:
		var o := i * FLOATS_PER_SOLDIER
		f.buffer[o] = f.size.x
		f.buffer[o + 5] = f.size.y
		f.buffer[o + 10] = 1.0
		f.buffer[o + 12] = 0.95
		f.buffer[o + 13] = 0.95
		f.buffer[o + 14] = 0.95
		f.buffer[o + 15] = 1.0
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = _soldier_material(f.sheet.texture)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = _everywhere
	add_child(node)
	f.node = node


func _soldier_material(tex: Texture2D) -> ShaderMaterial:
	if not _materials.has(tex):
		var mat := ShaderMaterial.new()
		mat.shader = SOLDIER_SHADER
		mat.set_shader_parameter("sprite", tex)
		mat.set_shader_parameter("sprite_smooth", tex)
		mat.set_shader_parameter("to_sun", _to_sun)
		mat.set_shader_parameter("frames", SoldierSprites.FRAMES)
		mat.set_shader_parameter("variants", SoldierSprites.VARIANTS)
		_materials[tex] = mat
	return _materials[tex]


# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	if sim == null:
		return
	var fighting := screen.phase == BattleScreen.Phase.FIGHT
	var dt := delta * screen.speed if fighting else delta
	_clock += dt
	var snap := screen.phase == BattleScreen.Phase.DEPLOY
	var cam_right := screen.camera_right()
	var player := sim.player()
	# Who is in melee with whom: a regiment fights its own opponent and everyone attacking it.
	for u: BattleUnit in _formations:
		(_formations[u] as Formation).enemies.clear()
	for u: BattleUnit in _formations:
		var e := u.melee_opponent
		if u.is_fighting() and e != null and e.is_fighting():
			var fu: Formation = _formations[u]
			var fe: Formation = _formations[e]
			if not fu.enemies.has(fe):
				fu.enemies.append(fe)
			if not fe.enemies.has(fu):
				fe.enemies.append(fu)
	for u: BattleUnit in _formations:
		var f: Formation = _formations[u]
		_update_formation(u, f, dt, snap)
		var shown := u.is_active() and sim.can_see(player, u)
		f.node.visible = shown
		if shown:
			_write_formation(u, f, cam_right)
	_update_dying()
	_deploy_zone.visible = screen.phase == BattleScreen.Phase.DEPLOY
	_draw_overlays()
	_draw_volleys()


func _update_formation(u: BattleUnit, f: Formation, dt: float, snap: bool) -> void:
	# Soldiers lost since last frame fall where they stand (the ones fighting first); a man from the back steps up.
	var alive := u.men if u.is_active() else 0
	while f.count > alive:
		var victim := _pick_victim(u, f)
		if u.status != BattleUnit.Status.FLED:
			var rnd := sim.rng.randf()
			if f.node.visible:
				_add_dying(f, victim, rnd)
			else:
				_add_fallen(f.sheet, f.size, f.pos[victim], rnd)
		_remove_soldier(f, victim)
	if not u.is_active():
		return

	# An about-face (or any sudden change of facing): every man takes the nearest place in the new ranks.
	if f.last_forward.dot(u.forward) < 0.5 and f.count > 1:
		_reassign_slots(u, f)
	f.last_forward = u.forward

	if snap or dt <= 0.0:
		for i in f.count:
			f.pos[i] = _slot(u, i, f.count)
			f.last_slot[i] = f.pos[i]
			f.vel[i] = Vector2.ZERO
			f.hgt[i] = terrain.height_at(f.pos[i])
		return

	# Who fights whom: every man pairs off with a soldier of a regiment in melee with his.
	var in_melee := not f.enemies.is_empty() and not (u.status == BattleUnit.Status.ROUTING)
	for i in f.count:
		if f.foe[i] >= 0:
			var g: Formation = f.foe_f[i]
			if not in_melee or not f.enemies.has(g) or f.foe[i] >= g.count:
				f.foe[i] = -1
				f.foe_f[i] = null
	if in_melee:
		f.pair_timer -= dt
		if f.pair_timer <= 0.0:
			f.pair_timer = PAIR_INTERVAL
			_pair_off(f)

	var routing := u.status == BattleUnit.Status.ROUTING
	var run := 1.7 if u.is_running_now or routing else 1.0
	var pace := u.speed * run
	var accel := u.speed * ACCEL * (1.5 if routing else 1.0)
	var standing := u.status == BattleUnit.Status.READY
	for i in f.count:
		var slot := _slot(u, i, f.count)
		# March with the slot (feed-forward), but never faster than a man can walk.
		var slot_vel := (slot - f.last_slot[i]) / dt
		f.last_slot[i] = slot
		var max_speed := pace * f.pace[i]
		if slot_vel.length() > max_speed:
			slot_vel = slot_vel.normalized() * max_speed
		var target := slot
		if standing or in_melee:
			var ph := f.phase[i] * TAU
			var wander := WANDER * (1.0 + LOOSE_WANDER * looseness(u))
			target += Vector2(sin(_clock * 0.31 + ph), cos(_clock * 0.23 + ph * 1.7)) * (wander * u.spacing)
		var j := f.foe[i]
		if j >= 0:
			var opp: Formation = f.foe_f[i]
			var foe_pos := opp.pos[j]
			var away := f.pos[i] - foe_pos
			var gap := away.length()
			var duel := foe_pos + (away / gap if gap > 0.05 else -u.forward) * DUEL_DISTANCE
			if duel.distance_to(slot) > DUEL_LEASH:
				_drop_pair(f, i)
			else:
				target = duel
				slot_vel = Vector2.ZERO
				max_speed = u.speed * f.pace[i]
		var to := target - f.pos[i]
		var behind := to.length()
		var desired := slot_vel + to * SLOT_GAIN
		var limit := max_speed * (1.0 + CATCH_UP * clampf((behind - u.spacing) / (2.0 * u.spacing), 0.0, 1.0))
		if desired.length() > limit:
			desired = desired.normalized() * limit
		f.vel[i] = f.vel[i].move_toward(desired, accel * f.pace[i] * dt)
		f.pos[i] += f.vel[i] * dt
		var v := f.vel[i].length()
		var stride := (RUN_STRIDE if v > u.speed * 1.2 else WALK_STRIDE) * (2.0 if f.sheet.mounted else 1.0)
		f.step[i] = fposmod(f.step[i] + v * dt / stride, 1.0)
	# Marching men keep their spacing by keeping their places; in a melee or a rout they jostle.
	if in_melee or routing:
		_keep_apart(u, f, dt)
	for i in f.count:
		f.hgt[i] = terrain.height_at(f.pos[i])


## 0 for closed ranks (full cohesion) to 1 for a loose mob.
static func looseness(u: BattleUnit) -> float:
	return 1.0 - clampf(u.cohesion, 0.0, 100.0) / 100.0


## Who falls: a man who is fighting someone if there is one, else one of the front two ranks (the last when fleeing).
func _pick_victim(u: BattleUnit, f: Formation) -> int:
	if u.status == BattleUnit.Status.ROUTING or not u.is_active():
		return f.count - 1
	var fighting: Array[int] = []
	for i in f.count:
		if f.foe[i] >= 0:
			fighting.append(i)
	if not fighting.is_empty():
		return fighting[sim.rng.randi_range(0, fighting.size() - 1)]
	return sim.rng.randi_range(0, mini(f.count, u.files * 2) - 1)


## Removes a soldier: the last man in the ranks takes his place. Opponents' pairings are kept pointing right.
func _remove_soldier(f: Formation, victim: int) -> void:
	_drop_pair(f, victim)
	var last := f.count - 1
	if victim != last:
		f.pos[victim] = f.pos[last]
		f.hgt[victim] = f.hgt[last]
		f.vel[victim] = f.vel[last]
		f.last_slot[victim] = f.last_slot[last]
		f.pace[victim] = f.pace[last]
		f.phase[victim] = f.phase[last]
		f.step[victim] = f.step[last]
		var o := victim * FLOATS_PER_SOLDIER
		var ol := last * FLOATS_PER_SOLDIER
		f.buffer[o + 16] = f.buffer[ol + 16]
		f.foe[victim] = f.foe[last]
		f.foe_f[victim] = f.foe_f[last]
		for g: Formation in f.enemies:
			for k in g.count:
				if g.foe[k] == last and g.foe_f[k] == f:
					g.foe[k] = victim
	f.foe[last] = -1
	f.foe_f[last] = null
	f.count -= 1


## Ends soldier i's fight, and his opponent's if he was fighting him back.
func _drop_pair(f: Formation, i: int) -> void:
	f.foe[i] = -1
	f.foe_f[i] = null
	for g: Formation in f.enemies:
		for k in g.count:
			if g.foe[k] == i and g.foe_f[k] == f:
				g.foe[k] = -1
				g.foe_f[k] = null


## Every man without an opponent picks the nearest enemy soldier in reach, preferring one few others are fighting, so
## the fights spread along the whole line of contact (front, flanks and rear) instead of bunching up.
func _pair_off(f: Formation) -> void:
	var crowd := {} # Formation -> PackedInt32Array: how many men already fight each enemy soldier
	for g: Formation in f.enemies:
		var counts := PackedInt32Array()
		counts.resize(g.count)
		for k in g.count:
			if g.foe[k] >= 0 and g.foe_f[k] == f:
				counts[k] += 1
		crowd[g] = counts
	for i in f.count:
		var j := f.foe[i]
		if j >= 0 and crowd.has(f.foe_f[i]):
			var counts: PackedInt32Array = crowd[f.foe_f[i]]
			counts[j] += 1
			crowd[f.foe_f[i]] = counts
	for i in f.count:
		if f.foe[i] >= 0:
			continue
		var best := -1
		var best_g: Formation = null
		var best_score := PAIR_REACH * PAIR_REACH
		var p := f.pos[i]
		for g: Formation in f.enemies:
			var counts: PackedInt32Array = crowd[g]
			for k in g.count:
				var d := p.distance_squared_to(g.pos[k]) + counts[k] * CROWDING
				if d < best_score:
					best_score = d
					best = k
					best_g = g
		if best < 0:
			continue
		f.foe[i] = best
		f.foe_f[i] = best_g
		var c: PackedInt32Array = crowd[best_g]
		c[best] += 1
		crowd[best_g] = c
		if best_g.foe[best] < 0 and best_g.enemies.has(f):
			best_g.foe[best] = i # he fights back
			best_g.foe_f[best] = f


## Men push apart from friends (and, in melee, enemies) who stand too close.
func _keep_apart(u: BattleUnit, f: Formation, dt: float) -> void:
	var min_d := PERSONAL_SPACE * u.spacing
	var cell := maxf(min_d, 0.5)
	var grid := {}
	for i in f.count:
		var key := Vector2i(floori(f.pos[i].x / cell), floori(f.pos[i].y / cell))
		if grid.has(key):
			grid[key].append(i)
		else:
			grid[key] = [i]
	var push := PackedVector2Array()
	push.resize(f.count)
	for i in f.count:
		var p := f.pos[i]
		var key := Vector2i(floori(p.x / cell), floori(p.y / cell))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var bucket: Array = grid.get(key + Vector2i(dx, dy), [])
				for k: int in bucket:
					if k <= i:
						continue
					var d := p - f.pos[k]
					var l := d.length()
					if l >= min_d:
						continue
					var n := d / l if l > 0.001 else Vector2.RIGHT.rotated(f.phase[i] * TAU)
					var shove := n * (min_d - l) * 0.5
					push[i] += shove
					push[k] -= shove
	var enemy_d := DUEL_DISTANCE * 0.8
	for i in f.count:
		var j := f.foe[i]
		if j < 0:
			continue
		var opp: Formation = f.foe_f[i]
		if j >= opp.count:
			continue
		var d := f.pos[i] - opp.pos[j]
		var l := d.length()
		if l < enemy_d and l > 0.001:
			push[i] += d / l * (enemy_d - l)
	var rate := minf(1.0, 8.0 * dt)
	for i in f.count:
		f.pos[i] += push[i] * rate


## Gives every man the nearest place in the ranks, front rank first (after an about-face the rear rank leads).
func _reassign_slots(u: BattleUnit, f: Formation) -> void:
	var n := f.count
	var used := PackedByteArray()
	used.resize(n)
	var order := PackedInt32Array()
	order.resize(n)
	for s in n:
		var slot := _slot(u, s, n)
		var best := -1
		var best_d := INF
		for i in n:
			if used[i] == 0:
				var d := f.pos[i].distance_squared_to(slot)
				if d < best_d:
					best_d = d
					best = i
		used[best] = 1
		order[s] = best
	var pos := f.pos.duplicate()
	var hgt := f.hgt.duplicate()
	var vel := f.vel.duplicate()
	var pace := f.pace.duplicate()
	var phase := f.phase.duplicate()
	var step := f.step.duplicate()
	for s in n:
		var i := order[s]
		f.pos[s] = pos[i]
		f.hgt[s] = hgt[i]
		f.vel[s] = vel[i]
		f.pace[s] = pace[i]
		f.phase[s] = phase[i]
		f.step[s] = step[i]
		f.last_slot[s] = _slot(u, s, n)
	# Pairings refer to old places: let everyone involved find his man again.
	for i in n:
		f.foe[i] = -1
		f.foe_f[i] = null
	for g: Formation in f.enemies:
		for k in g.count:
			if g.foe_f[k] == f:
				g.foe[k] = -1
				g.foe_f[k] = null


## Copies the soldiers into the MultiMesh: where each stands, which way he faces and which animation frame he shows.
func _write_formation(u: BattleUnit, f: Formation, cam_right: Vector2) -> void:
	# Sprites are drawn facing right on screen; each man is mirrored when he faces left as seen by the camera: towards
	# his opponent, where he walks when on the move, else the regiment's way.
	var walk_speed := u.speed * 0.3
	var shot_age := sim.time - u.last_shot_time
	var block_chance := 0.7 if f.sheet.has_shield else 0.4
	var buf := f.buffer
	for i in f.count:
		var o := i * FLOATS_PER_SOLDIER
		var p := f.pos[i]
		var v := f.vel[i]
		var speed := v.length()
		var face := u.forward
		var frame := SoldierSprites.IDLE + int(fposmod(_clock * 0.45 + f.phase[i] * 2.0, 2.0))
		var hurt := false
		var j := f.foe[i]
		var opp: Formation = f.foe_f[i] if j >= 0 else null
		if opp != null and j < opp.count:
			# Man to man: each swings in his own rhythm; between his own blows he blocks the other's, or takes them.
			var to_foe := opp.pos[j] - p
			face = to_foe
			var dir := to_foe.normalized()
			var mine := _swing(f, i)
			var theirs := _swing(opp, j)
			if mine < 0.2:
				frame = SoldierSprites.ATTACK
			elif mine < 0.32:
				frame = SoldierSprites.ATTACK + 1
				p += dir * 0.3
			elif mine < 0.44:
				frame = SoldierSprites.ATTACK + 2
				p += dir * 0.15
			elif theirs >= 0.2 and theirs < 0.44:
				var blow := floori(_clock * _swing_rate(opp, j) + opp.phase[j] * 3.7)
				if hash01(blow * 7919 + i * 131 + u.id * 31) < block_chance:
					frame = SoldierSprites.BLOCK
				else:
					frame = SoldierSprites.HIT
					hurt = true
					p -= dir * 0.15
		elif speed > walk_speed:
			face = v
			var running := speed > u.speed * 1.2
			frame = (SoldierSprites.RUN if running else SoldierSprites.WALK) + mini(3, int(f.step[i] * 4.0))
		elif shot_age < 1.2:
			# Loosing a volley: each man throws or shoots a moment after the next.
			var t := shot_age - f.phase[i] * 0.45
			if t >= 0.0 and t < 0.65:
				face = u.last_shot_at - p
				frame = SoldierSprites.ATTACK + (0 if t < 0.32 else (1 if t < 0.45 else 2))
		var side := face.dot(cam_right)
		if absf(side) > 0.2 * face.length():
			buf[o + 16] = 1.0 if side < 0.0 else 0.0
		buf[o + 17] = frame
		buf[o + 18] = _variant(f.phase[i])
		var tint := HURT if hurt else Color(0.95, 0.95, 0.95)
		buf[o + 12] = tint.r
		buf[o + 13] = tint.g
		buf[o + 14] = tint.b
		buf[o + 3] = p.x
		buf[o + 7] = f.hgt[i] - 0.05
		buf[o + 11] = -p.y
	f.buffer = buf
	var mm := f.node.multimesh
	mm.buffer = buf
	mm.visible_instance_count = f.count


## Blows a man strikes per second.
static func _swing_rate(f: Formation, i: int) -> float:
	return 0.75 + 0.3 * f.pace[i]


## Where a fighting man is in his cycle of blows, 0..1: wind-up, strike and recovery come first (up to 0.44).
func _swing(f: Formation, i: int) -> float:
	return fposmod(_clock * _swing_rate(f, i) + f.phase[i] * 3.7, 1.0)


## Which look variant (sheet row) a man wears, fixed by his personal phase.
static func _variant(phase: float) -> float:
	return float(int(phase * 977.0) % SoldierSprites.VARIANTS)


## Where soldier i of n stands: a slot in the ranks, or a loose crowd when routing.
func _slot(u: BattleUnit, i: int, n: int) -> Vector2:
	var h1 := hash01(u.id * 7919 + i)
	var h2 := hash01(u.id * 104729 + i * 31)
	if u.status == BattleUnit.Status.ROUTING:
		# A loose crowd around the fleeing centre, each man keeping his own spot in it.
		var radius := sqrt(n) * u.spacing * 0.9
		var angle := h1 * TAU
		return u.position + Vector2(cos(angle), sin(angle)) * (sqrt(h2) * radius)
	var files := u.files
	var ranks := ceili(n / float(files))
	var file := i % files
	var rank := i / files
	# Closed ranks stand in neat lines; as cohesion drops the men spread out and lose their places.
	var loose := looseness(u)
	var gap := u.spacing * (1.0 + LOOSE_SPREAD * loose)
	var jitter := u.spacing * (0.3 + LOOSE_JITTER * loose)
	var x := (file - (files - 1) * 0.5) * gap + (h1 - 0.5) * jitter
	var z := ((ranks - 1) * 0.5 - rank) * gap + (h2 - 0.5) * jitter
	if u.status == BattleUnit.Status.MELEE and rank >= 2:
		z += u.spacing * 0.25 # the rear ranks press up behind the fighters
	return u.position + u.right() * x + u.forward * z


## Soldier i of a regiment is struck down: he plays his death where he stood, then joins the fallen.
func _add_dying(f: Formation, i: int, rnd: float) -> void:
	var d: Dying = _dying.get(f.sheet)
	if d == null:
		d = Dying.new()
		d.size = f.size
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _quad
		mm.instance_count = MAX_DYING
		mm.visible_instance_count = 0
		d.node = MultiMeshInstance3D.new()
		d.node.multimesh = mm
		d.node.material_override = _soldier_material(f.sheet.texture)
		d.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.node.custom_aabb = _everywhere
		add_child(d.node)
		_dying[f.sheet] = d
	if d.pos.size() >= MAX_DYING:
		_add_fallen(f.sheet, f.size, f.pos[i], rnd)
		return
	d.pos.append(f.pos[i])
	d.hgt.append(f.hgt[i])
	d.start.append(_clock)
	d.flip.append(f.buffer[i * FLOATS_PER_SOLDIER + 16])
	d.variant.append(_variant(f.phase[i]))
	d.rnd.append(rnd)


## Plays the falling men's death frames; those who have hit the ground join the fallen.
func _update_dying() -> void:
	for sheet: SoldierSprites.Sheet in _dying:
		var d: Dying = _dying[sheet]
		var k := 0
		while k < d.pos.size():
			if _clock - d.start[k] >= DEATH_TIME:
				_add_fallen(sheet, d.size, d.pos[k], d.rnd[k])
				d.pos.remove_at(k)
				d.hgt.remove_at(k)
				d.start.remove_at(k)
				d.flip.remove_at(k)
				d.variant.remove_at(k)
				d.rnd.remove_at(k)
			else:
				k += 1
		var n := d.pos.size()
		var mm := d.node.multimesh
		mm.visible_instance_count = n
		if n == 0:
			continue
		var buf := PackedFloat32Array()
		buf.resize(MAX_DYING * FLOATS_PER_SOLDIER)
		for i in n:
			var o := i * FLOATS_PER_SOLDIER
			var t := (_clock - d.start[i]) / DEATH_TIME
			buf[o] = d.size.x
			buf[o + 5] = d.size.y
			buf[o + 10] = 1.0
			buf[o + 3] = d.pos[i].x
			buf[o + 7] = d.hgt[i] - 0.05
			buf[o + 11] = -d.pos[i].y
			var shade := lerpf(0.95, 0.7, t)
			buf[o + 12] = shade
			buf[o + 13] = shade
			buf[o + 14] = shade
			buf[o + 15] = 1.0
			buf[o + 16] = d.flip[i]
			buf[o + 17] = SoldierSprites.DEATH + mini(2, int(t * 3.0))
			buf[o + 18] = d.variant[i]
		mm.buffer = buf


## A fallen soldier: his sprite lying flat on the ground, darkened.
func _add_fallen(sheet: SoldierSprites.Sheet, size: Vector2, pos: Vector2, rnd: float) -> void:
	var tex := sheet.corpse
	var node: MultiMeshInstance3D = _fallen.get(tex)
	if node == null:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = plane
		mm.instance_count = MAX_FALLEN_PER_SPRITE
		mm.visible_instance_count = 0
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.albedo_color = Color(0.5, 0.46, 0.43)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.5
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		node = MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = _everywhere
		add_child(node)
		_fallen[tex] = node
	var mm := node.multimesh
	var n := mm.visible_instance_count
	if n >= MAX_FALLEN_PER_SPRITE:
		return
	var angle := (rnd - 0.5) * 0.8 + PI * 0.5 + (PI if rnd > 0.5 else 0.0)
	var basis := Basis(Vector3.UP, angle) * Basis.from_scale(Vector3(size.x, 1.0, size.y))
	mm.set_instance_transform(n, Transform3D(basis, ground(pos, 0.06)))
	mm.visible_instance_count = n + 1


# ------------------------------------------------------------------ overlays

var _ov_verts := PackedVector3Array()
var _ov_colors := PackedColorArray()


func _draw_overlays() -> void:
	_ov_verts.clear()
	_ov_colors.clear()
	if screen.phase == BattleScreen.Phase.DEPLOY:
		var x := BattleSimulation.DEPLOY_HALF_WIDTH
		var zf := -BattleSimulation.DEPLOY_FRONT
		var zb := -BattleSimulation.DEPLOY_BACK
		_ribbon([Vector2(-x, zf), Vector2(x, zf), Vector2(x, zb), Vector2(-x, zb), Vector2(-x, zf)], DEPLOY_EDGE, 0.8)
	# Field edge
	var hw := BattleSimulation.FIELD_HALF_WIDTH
	var hd := BattleSimulation.FIELD_HALF_DEPTH
	_ribbon([Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd), Vector2(-hw, -hd)], FIELD_EDGE, 1.2)

	var g := sim.player().general
	if sim.player().general_alive():
		_ring(g.position, BattleSimulation.COMMAND_RADIUS, COMMAND_RING, 0.7)
	for s in screen.selection:
		if s.is_active() and sim.can_see(sim.player(), s):
			_ring(s.position, maxf(s.half_width(), s.half_depth()) + 2.0, SELECTION, 0.6)
	_draw_paths()
	_draw_placement()
	_draw_reach()

	_overlay.clear_surfaces()
	if _ov_verts.is_empty():
		return
	_overlay.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _overlay_material)
	for i in _ov_verts.size():
		_overlay.surface_set_color(_ov_colors[i])
		_overlay.surface_add_vertex(_ov_verts[i])
	_overlay.surface_end()


## Drawn paths: the one being drawn now, and the remaining route of every player unit on the move.
func _draw_paths() -> void:
	var preview := screen.path_preview
	if preview.size() > 1:
		var col := RUN_PATH if screen.preview_running else WALK_PATH
		_ribbon(preview, col, 1.1)
		_ring(preview[preview.size() - 1], 2.0, col, 0.5)
	for u in sim.player().units:
		if not u.is_fighting() or u.order != BattleUnit.Order.MOVE_TO:
			continue
		var col := RUN_PATH if u.running else WALK_PATH
		var pts: Array[Vector2] = [u.position]
		if u.path.is_empty():
			pts.append(u.move_point)
		else:
			pts.append_array(u.path)
		_ribbon(pts, Color(col, 0.9), 0.9 if screen.is_selected(u) else 0.5)
		_ring(u.move_point, 2.0, col, 0.45)


## While the player drags out a position: each unit's footprint where it will stand, with an arrow the way it faces.
func _draw_placement() -> void:
	for entry: Array in screen.placement_preview:
		var u: BattleUnit = entry[0]
		var p: Vector2 = entry[1]
		var f: Vector2 = entry[2]
		var r := Vector2(f.y, -f.x)
		var hw := u.half_width()
		var hd := u.half_depth()
		var corners := [p - r * hw + f * hd, p + r * hw + f * hd, p + r * hw - f * hd, p - r * hw - f * hd]
		_ribbon([corners[0], corners[1], corners[2], corners[3], corners[0]], SELECTION, 0.5)
		var tip := p + f * (hd + 4.0)
		_ribbon([p + f * hd, tip], SELECTION, 0.6)
		_ribbon([tip - f * 1.6 + r * 1.2, tip, tip - f * 1.6 - r * 1.2], SELECTION, 0.6)


func _ring(center: Vector2, radius: float, col: Color, width: float) -> void:
	var pts: Array[Vector2] = []
	var segments := clampi(int(radius * 1.2), 24, 120)
	for i in segments + 1:
		var a := TAU * i / segments
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	_ribbon(pts, col, width)


## A flat band of the given width following a polyline over the ground.
func _ribbon(points: Array, col: Color, width: float) -> void:
	if points.size() < 2:
		return
	# Resample long segments so the band hugs hills instead of cutting through them.
	var pts: Array[Vector2] = [points[0]]
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var n := maxi(1, int(a.distance_to(b) / 2.5))
		for k in range(1, n + 1):
			pts.append(a.lerp(b, float(k) / n))
	var half := width * 0.5
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var d := b - a
		if d.length_squared() < 0.0001:
			continue
		var side := Vector2(-d.y, d.x).normalized() * half
		var a0 := ground(a - side, 0.35)
		var a1 := ground(a + side, 0.35)
		var b0 := ground(b - side, 0.35)
		var b1 := ground(b + side, 0.35)
		for v in [a0, a1, b1, a0, b1, b0]:
			_ov_verts.append(v)
			_ov_colors.append(col)


## The reach of each selected missile unit: an outline on the ground, pushed out over low ground and pulled in
## towards hills (shooting downhill carries farther). Recomputed only when the unit moves.
var _reach_cache := {} # BattleUnit -> [position, PackedVector2Array]

func _draw_reach() -> void:
	for u in screen.selection:
		if not u.is_fighting() or not u.can_shoot():
			continue
		var cached: Array = _reach_cache.get(u, [])
		if cached.is_empty() or (cached[0] as Vector2).distance_to(u.position) > 0.75:
			cached = [u.position, sim.reach_outline(u)]
			_reach_cache[u] = cached
		_ribbon(Array(cached[1]), REACH, 0.55)


## Volleys in flight: each arrow follows its arc smoothly between simulation steps and leaves a fading trail.
func _draw_volleys() -> void:
	_volleys.clear_surfaces()
	var started := false
	var now := screen.smooth_time()
	for v in sim.volleys:
		var k := (now - v.time) / 1.2
		if k < 0.0 or k > 1.0:
			continue
		if not v.shooter_seen and k < 0.55:
			continue # arrows from a hidden shooter appear only as they come down
		var from := ground(v.from, 1.5)
		var to := ground(v.to, 1.0)
		var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
		var length := maxf(1.0, flat.length())
		var dir := flat / length
		var side := Vector3(-dir.z, 0.0, dir.x)
		var arc := minf(18.0, length * 0.25)
		if not started:
			_volleys.surface_begin(Mesh.PRIMITIVE_LINES, _volley_material)
			started = true
		for i in v.count:
			var h := hash01(i * 13 + int(v.time * 10.0))
			var spread := (h - 0.5) * 6.0
			var ki := clampf(k + (h - 0.5) * 0.04, 0.0, 1.0) # arrows of a volley don't fly in perfect step
			var p := _arrow_point(from, to, side * spread, arc, ki)
			var slope := cos(ki * PI) * arc * PI / length
			var heading := (dir + Vector3(0.0, slope, 0.0)).normalized()
			# Trail: short segments back along the arc, fading out.
			var prev := p - heading * 0.7
			var hidden_from := 0.55 if not v.shooter_seen else 0.0
			for t in TRAIL_STEPS:
				var kb := ki - TRAIL_SPAN * float(t + 1) / TRAIL_STEPS
				if kb < hidden_from:
					break
				var q := _arrow_point(from, to, side * spread, arc, kb)
				var fade := 0.45 * (1.0 - float(t) / TRAIL_STEPS)
				_volleys.surface_set_color(Color(MISSILE_TRAIL, fade))
				_volleys.surface_add_vertex(prev)
				_volleys.surface_set_color(Color(MISSILE_TRAIL, fade * 0.7))
				_volleys.surface_add_vertex(q)
				prev = q
			_volleys.surface_set_color(MISSILE)
			_volleys.surface_add_vertex(p - heading * 0.7)
			_volleys.surface_set_color(MISSILE)
			_volleys.surface_add_vertex(p + heading * 0.7)
	if started:
		_volleys.surface_end()


static func _arrow_point(from: Vector3, to: Vector3, offset: Vector3, arc: float, k: float) -> Vector3:
	return from.lerp(to, k) + offset + Vector3(0.0, sin(k * PI) * arc, 0.0)


static func hash01(n: int) -> float:
	var x := n & 0xFFFFFFFF
	x ^= x >> 16
	x = (x * 0x7feb352d) & 0xFFFFFFFF
	x ^= x >> 15
	x = (x * 0x846ca68b) & 0xFFFFFFFF
	x ^= x >> 16
	return (x & 0xFFFFFF) / float(0x1000000)

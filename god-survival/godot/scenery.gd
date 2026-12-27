extends RefCounted

const GOLD := Color("#dcb363")
const IVORY := Color("#e6e3d8")
const OBSIDIAN := Color("#181d26")

const BIOMES := [
	[Color("#737e86"), Color("#343d49"), Color("#95adbc"), "Les Hautes Portes"],
	[Color("#8b7771"), Color("#432d36"), Color("#f6af79"), "Les Jardins de Cendre"],
	[Color("#617976"), Color("#233f44"), Color("#a3e6cf"), "Le Sanctuaire englouti"],
	[Color("#777188"), Color("#39354d"), Color("#cfb5f6"), "Les Cloîtres de Verre"],
	[Color("#928679"), Color("#463b47"), Color("#ffe4ac"), "La Citadelle du Zénith"],
]

static func material(color: Color, metallic := 0.0, glow := 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.metallic = metallic
	result.roughness = 0.78 - metallic * 0.4
	if glow > 0.0:
		result.emission_enabled = true
		result.emission = color
		result.emission_energy_multiplier = glow
	return result

static func mesh(parent: Node3D, shape: Mesh, surface: Material, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = shape
	instance.material_override = surface
	instance.position = at
	parent.add_child(instance)
	return instance

static func box(parent: Node3D, at: Vector3, size: Vector3, surface: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return mesh(parent, shape, surface, at)

static func camera_blocker(parent: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = 4
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)
	return body

static func prism(parent: Node3D, at: Vector3, size: Vector3, top: float, surface: Material, sides := 6) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.radial_segments = sides
	shape.rings = 0
	shape.top_radius = top * 0.5
	shape.bottom_radius = 0.5
	shape.height = size.y
	var instance := mesh(parent, shape, surface, at)
	instance.scale = Vector3(size.x, 1, size.z)
	return instance

static func joint(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node

static func label(parent: Node3D, at: Vector3, value: String, tint := Color.WHITE) -> Label3D:
	var node := Label3D.new()
	node.position = at
	node.text = value
	node.font_size = 46
	node.pixel_size = 0.0075
	node.modulate = tint
	node.outline_size = 11
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(node)
	return node

static func ring(parent: Node3D, radius: float, width: float, at: Vector3, surface: Material) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = radius - width
	shape.outer_radius = radius
	shape.rings = 36
	shape.ring_segments = 8
	return mesh(parent, shape, surface, at)

static func angel_name(rank: int) -> String:
	var titles := ["L’Ange des Portes", "Le Veilleur", "L’Ange d’Albâtre", "L’Archange solaire", "Le Séraphin"]
	if rank < titles.size():
		return titles[rank]
	return "L’Ascendant · %s" % (rank + 1)

static func figure(parent: Node3D, rank: int, enemy := false, boss := false) -> Dictionary:
	var model := joint(parent, Vector3.ZERO)
	var primary := material(IVORY, 0.2)
	var dark := material(Color("#555b66"), 0.28)
	var accent := material(GOLD, 0.56)
	var light := material(Color("#ffe3a2"), 0.14, 0.60)
	if enemy:
		primary = material(Color("#583c49") if boss else Color("#4c5362"), 0.24)
		dark = material(OBSIDIAN, 0.26)
		accent = material(Color("#b65d56") if boss else Color("#a97c76"), 0.46)
		light = material(Color("#ff794d"), 0.22, 1.4)
	elif rank > 0:
		var hues := [Color("#8ee4fa"), Color("#cab5f9"), Color("#ffa778"), Color("#fff1c0")]
		light = material(hues[(rank - 1) % hues.size()], 0.17, 1.15)
		primary = material(IVORY.lerp(hues[(rank - 1) % hues.size()], 0.21), 0.2)

	prism(model, Vector3(0, 0.98, 0), Vector3(0.61, 0.33, 0.44), 0.88, dark)
	prism(model, Vector3(0, 1.34, 0), Vector3(0.57, 0.57, 0.49), 1.42, primary)
	prism(model, Vector3(0, 1.12, 0), Vector3(0.60, 0.085, 0.49), 1.0, accent)
	prism(model, Vector3(0, 1.82, 0), Vector3(0.41, 0.45, 0.43), 0.87, primary, 8)
	box(model, Vector3(0, 1.84, -0.186), Vector3(0.30, 0.055, 0.08), dark)
	box(model, Vector3(0, 1.84, -0.23), Vector3(0.22, 0.019, 0.022), light)
	box(model, Vector3(0, 1.43, -0.233), Vector3(0.115, 0.19, 0.064), accent).rotation.z = PI / 4.0
	if boss:
		for side in [-1, 1]:
			var horn := prism(model, Vector3(side * 0.17, 2.12, 0.045), Vector3(0.18, 0.40, 0.20), 0.03, accent, 5)
			horn.rotation.z = -side * 0.40

	var legs: Array[Node3D] = []
	var arms: Array[Node3D] = []
	for side in [-1, 1]:
		var leg := joint(model, Vector3(side * 0.19, 0.92, 0.0))
		prism(leg, Vector3(0, -0.25, 0.01), Vector3(0.28, 0.56, 0.28), 1.0, primary)
		prism(leg, Vector3(0, -0.62, 0.01), Vector3(0.25, 0.49, 0.28), 0.92, dark)
		prism(leg, Vector3(0, -0.62, -0.096), Vector3(0.19, 0.39, 0.15), 1.12, primary)
		box(leg, Vector3(0, -0.833, -0.078), Vector3(0.25, 0.15, 0.38), primary)
		legs.append(leg)
		var arm := joint(model, Vector3(side * 0.43, 1.50, 0.015))
		prism(arm, Vector3(side * 0.023, -0.04, 0), Vector3(0.43, 0.26, 0.44), 0.75, primary, 5)
		prism(arm, Vector3(0, -0.25, 0), Vector3(0.22, 0.38, 0.24), 1.01, dark)
		prism(arm, Vector3(0, -0.48, -0.02), Vector3(0.24, 0.25, 0.27), 0.90, primary)
		arms.append(arm)

	var blade := joint(arms[1], Vector3(0, -0.58, -0.055))
	blade.rotation = Vector3(-0.88, 0, -0.55)
	prism(blade, Vector3(0, 0.10, 0), Vector3(0.08, 0.29, 0.09), 1.0, dark)
	box(blade, Vector3(0, 0.23, 0), Vector3(0.36, 0.07, 0.10), accent)
	prism(blade, Vector3(0, 0.81, 0), Vector3(0.20, 1.14, 0.087), 0.58, accent, 4)
	prism(blade, Vector3(0, 1.40, 0), Vector3(0.13, 0.21, 0.055), 0.0, light, 4)

	if not enemy:
		add_wings(model, primary, accent, light, rank)
	var size := 1.83 if boss else 1.0
	model.scale = Vector3.ONE * size
	return {"model": model, "legs": legs, "arms": arms}

static func add_wings(model: Node3D, feather: Material, gold: Material, light: Material, rank: int) -> void:
	for side in [-1, 1]:
		var wing := joint(model, Vector3(side * 0.30, 1.39, 0.25))
		var span := 1.0 + minf(float(rank) * 0.04, 0.32)
		wing.scale = Vector3(span, span, 1.0)
		var shoulder := prism(wing, Vector3(side * 0.49, 0.17, 0.025), Vector3(0.32, 1.04, 0.18), 0.60, gold, 4)
		shoulder.rotation.z = -side * 1.16
		for i in range(6):
			var length := 1.19 - i * 0.11
			var vane := prism(wing, Vector3(side * (0.90 - i * 0.12), -0.06 - i * 0.087, 0.04 + i * 0.01),
				Vector3(0.21, length, 0.14), 0.17, feather, 4)
			vane.rotation.z = -side * (2.42 + i * 0.075)
	var clock := joint(model, Vector3(0, 1.60, 0.47))
	clock.rotation.x = PI / 2.0
	prism(clock, Vector3.ZERO, Vector3(0.75, 0.045, 0.75), 1.0, material(OBSIDIAN, 0.4), 16)
	ring(clock, 0.43, 0.053, Vector3(0, 0.02, 0), gold)
	for i in range(12):
		var tick := joint(clock, Vector3(0, 0.038, 0))
		tick.rotation.y = TAU * i / 12.0
		box(tick, Vector3(0, 0, 0.35), Vector3(0.019, 0.024, 0.068 if i % 3 == 0 else 0.043), light)
	for hand in [Vector2(0.27, 0.35), Vector2(0.19, -1.30)]:
		var pivot := joint(clock, Vector3(0, 0.047, 0))
		pivot.rotation.y = hand.y
		box(pivot, Vector3(0, 0, hand.x * 0.5), Vector3(0.025, 0.026, hand.x), gold)

static func arch(parent: Node3D, at: Vector3, color: Color) -> Dictionary:
	var root := joint(parent, at)
	var stone := material(Color("#3a404d"), 0.18)
	var trim := material(GOLD, 0.5)
	var light := material(color, 0.18, 1.0)
	for side in [-1, 1]:
		box(root, Vector3(side * 2.28, 0.22, 0), Vector3(1.13, 0.44, 1.97), stone)
		prism(root, Vector3(side * 2.19, 2.45, 0), Vector3(0.94, 4.6, 1.41), 0.75, stone, 6)
		box(root, Vector3(side * 2.03, 2.18, 0.63), Vector3(0.08, 3.91, 0.08), trim)
		box(root, Vector3(side * 2.03, 3.93, 0.72), Vector3(0.13, 0.61, 0.09), light)
		var slope := box(root, Vector3(side * 1.50, 4.79, 0), Vector3(1.48, 0.62, 1.05), stone)
		slope.rotation.z = -side * 0.55
	box(root, Vector3(0, 5.19, 0), Vector3(1.94, 0.58, 1.06), stone)
	box(root, Vector3(0, 4.96, 0.57), Vector3(2.07, 0.076, 0.08), trim)
	var seal := box(root, Vector3(0, 5.3, 0.59), Vector3(0.42, 0.42, 0.13), light)
	seal.rotation.z = PI / 4.0
	var door := joint(root, Vector3.ZERO)
	for side in [-1, 1]:
		box(door, Vector3(side * 0.92, 2.03, 0), Vector3(1.80, 4.06, 0.32), stone)
		box(door, Vector3(side * 0.38, 2.0, 0.20), Vector3(0.052, 3.38, 0.055), trim)
		box(door, Vector3(side * 0.91, 2.0, 0.21), Vector3(0.08, 2.80, 0.055), trim)
	var marker := ring(root, 1.61, 0.09, Vector3(0, 0.035, 0.85), light)
	return {
		"door": door, "marker": marker,
		"blocker": camera_blocker(root, Vector3(0, 2.03, 0), Vector3(3.64, 4.06, 0.38)),
	}

static func floor_grid(parent: Node3D, center_x: float, width: float, length: float, color: Color) -> void:
	box(parent, Vector3(center_x, -0.28, 0), Vector3(width, 0.50, length), material(color.darkened(0.36)))
	var tile_colors: Array[StandardMaterial3D] = []
	for shade in [0.0, 0.04, 0.085]:
		tile_colors.append(material(color.darkened(shade)))
	var tile_size := 4.0
	var columns := int(width / tile_size)
	var rows := int(length / tile_size)
	for x in range(columns):
		for z in range(rows):
			var at := Vector3(center_x + (x - (columns - 1) * 0.5) * tile_size,
				-0.09, (z - (rows - 1) * 0.5) * tile_size)
			box(parent, at, Vector3(3.964, 0.18, 3.964), tile_colors[(x * 7 + z * 11 + x * z) % 3])

static func arena(parent: Node3D, level: int) -> Dictionary:
	var biome: Array = BIOMES[((level - 1) / 10) % BIOMES.size()]
	var floor_color: Color = biome[0]
	var stone := material(biome[1])
	var trim := material(biome[2], 0.2, 0.32)
	var gold := material(GOLD, 0.44)
	floor_grid(parent, 0.0, 36.0, 52.0, floor_color)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1873 + level
	for side in [-1, 1]:
		box(parent, Vector3(side * 16.4, 0.36, -0.3), Vector3(0.95, 0.72, 39.0), stone)
		camera_blocker(parent, Vector3(side * 16.4, 0.40, -0.3), Vector3(1.1, 0.82, 39.0))
		box(parent, Vector3(side * 16.4, 0.77, -0.3), Vector3(1.1, 0.11, 39.0), gold)
		for index in range(8):
			var z := -19.0 + index * 5.4
			var height := rng.randf_range(3.0, 7.3)
			box(parent, Vector3(side * 17.02, height / 2, z), Vector3(1.85, height, 1.6), stone)
			box(parent, Vector3(side * 16.03, height - 0.64, z), Vector3(0.14, 0.46, 0.5), trim)
			var distant := prism(parent, Vector3(side * rng.randf_range(23.0, 33.0), -0.3, z - 7),
				Vector3(6, rng.randf_range(8.0, 19.0), 6), 0.65, stone, 5)
			distant.rotation.y = rng.randf_range(0.0, PI)
		for z in [-17.2, 16.0]:
			box(parent, Vector3(side * 9.18, 1.01, z), Vector3(12.99, 2.02, 0.76), stone)
			camera_blocker(parent, Vector3(side * 9.18, 1.07, z), Vector3(13.13, 2.14, 0.89))
			box(parent, Vector3(side * 9.18, 2.06, z), Vector3(13.13, 0.16, 0.89), gold)
		box(parent, Vector3(side * 2.15, 0.018, 0), Vector3(0.034, 0.035, 30.0), gold)
	ring(parent, 6.0, 0.065, Vector3(0, 0.014, 0), gold)
	ring(parent, 5.62, 0.028, Vector3(0, 0.014, 0), gold)
	var entrance := arch(parent, Vector3(0, 0, 16), biome[2])
	var exit := arch(parent, Vector3(0, 0, -17.2), biome[2])
	entrance.door.hide()
	entrance.blocker.collision_layer = 0
	exit.marker.hide()
	return {"entrance": entrance, "exit": exit, "title": biome[3]}

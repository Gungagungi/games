extends RefCounted

const GOLD := Color("#d9ad64")
const IVORY := Color("#fff1df")
const MARBLE := preload("res://marble.gdshader")
const CLOUD := preload("res://cloud.gdshader")

const BIOMES := [
	[Color("#e4d7c3"), Color("#efe3cd"), Color("#8be9f0"), "Les Hautes Portes"],
	[Color("#eddbcb"), Color("#f0d7ca"), Color("#ffb17a"), "Les Jardins de l’Aurore"],
	[Color("#c6deda"), Color("#ddede2"), Color("#89efd5"), "Le Sanctuaire des Sources"],
	[Color("#d7d4ee"), Color("#e5dff2"), Color("#cfa8ff"), "Les Cloîtres de Verre"],
	[Color("#e8d8ba"), Color("#fff0d4"), Color("#ffd086"), "La Citadelle du Zénith"],
]

static var sphere := make_sphere(24, 12)

static func make_sphere(segments: int, rings: int) -> SphereMesh:
	var shape := SphereMesh.new()
	shape.radial_segments = segments
	shape.rings = rings
	return shape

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

static func oval(parent: Node3D, at: Vector3, size: Vector3, surface: Material) -> MeshInstance3D:
	var instance := mesh(parent, sphere, surface, at)
	instance.scale = size
	return instance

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
	shape.rings = 72 if radius > 4.0 else 36
	shape.ring_segments = 8
	return mesh(parent, shape, surface, at)

static func angel_name(rank: int) -> String:
	var titles := ["L’Ange des Portes", "Le Veilleur", "L’Ange d’Albâtre", "L’Archange solaire", "Le Séraphin"]
	if rank < titles.size():
		return titles[rank]
	return "L’Ascendant · %s" % (rank + 1)

# Chaque section décrit la hauteur, les deux rayons et le décalage en profondeur.
static var profiles := {}

static func profile(parent: Node3D, key: String, surface: Material, sections: Array, folds := 0) -> MeshInstance3D:
	if not profiles.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count := maxi(20, folds * 6)
		for row in range(sections.size()):
			var section: Vector4 = sections[row]
			for i in range(count):
				var angle := TAU * i / count
				var pleat := 1.0 + 0.075 * sin(angle * folds + row * 0.23)
				tool.add_vertex(Vector3(section.y * sin(angle) * pleat, section.x,
					section.w + section.z * cos(angle) * pleat))
				if row > 0:
					var a := (row - 1) * count + i
					var b := (row - 1) * count + (i + 1) % count
					for index in [a, a + count, b, b, a + count, b + count]:
						tool.add_index(index)
		tool.generate_normals()
		profiles[key] = tool.commit()
	return mesh(parent, profiles[key], surface, Vector3.ZERO)

static func angel_head(model: Node3D, skin: Material, hair: Material, enemy: bool) -> void:
	var head := joint(model, Vector3(0, 1.81, -0.035))
	profile(head, "face", skin, [
		Vector4(-0.141, 0.026, 0.035, -0.053), Vector4(-0.121, 0.062, 0.067, -0.034),
		Vector4(-0.076, 0.091, 0.094, -0.012), Vector4(-0.012, 0.104, 0.117, 0),
		Vector4(0.048, 0.101, 0.119, 0.005), Vector4(0.115, 0.075, 0.083, 0.014),
		Vector4(0.14, 0.01, 0.01, 0.014)])
	var shadow := material(Color("#352329"))
	var lips := material(Color("#9e5e52"))
	var iris := material(Color("#ffc68a"), 0.0, 0.7) if enemy else shadow
	oval(head, Vector3(0, -0.031, -0.115), Vector3(0.032, 0.074, 0.037), skin).rotation.x = 0.33
	oval(head, Vector3(0, -0.081, -0.106), Vector3(0.061, 0.009, 0.009), lips)
	oval(head, Vector3(0, 0.049, 0.033), Vector3(0.239, 0.237, 0.269), hair)
	var strand := material(hair.albedo_color.lightened(0.12))
	for side in [-1, 1]:
		oval(head, Vector3(side * 0.101, -0.031, 0.004), Vector3(0.031, 0.071, 0.041), skin)
		var eye := oval(head, Vector3(side * 0.045, -0.013, -0.107), Vector3(0.045, 0.012, 0.013), iris)
		eye.rotation.y = -side * 0.45
		var brow := oval(head, Vector3(side * 0.046, 0.007, -0.108), Vector3(0.062, 0.012, 0.015), shadow)
		brow.rotation = Vector3(0, -side * 0.44, side * 0.19)
		for i in range(4):
			var lock := oval(head, Vector3(side * (0.024 + i * 0.023), 0.106 - i * 0.023, -0.055 + i * 0.01),
				Vector3(0.076, 0.105, 0.155), strand if i % 2 else hair)
			lock.rotation.z = side * 0.7
		for i in range(6):
			var angle := i * 0.35
			var lock := profile(head, "lock", strand if i % 3 == 0 else hair, [
				Vector4(-0.32, 0.001, 0.001, 0.079), Vector4(-0.24, 0.026, 0.032, 0.037),
				Vector4(-0.14, 0.033, 0.039, 0.007), Vector4(-0.04, 0.036, 0.051, 0.024),
				Vector4(0.067, 0.029, 0.042, 0.008), Vector4(0.105, 0.003, 0.004, 0)])
			lock.position = Vector3(side * 0.095 * cos(angle), 0, 0.133 * sin(angle))
			lock.rotation.z = side * (0.12 + 0.07 * sin(i * 2.0))
			lock.scale.y = 0.8 + 0.18 * cos(i * 2.6)

# Les rémiges et les couvertures partagent un maillage par aile.
static var plumage: ArrayMesh

static func wing_mesh() -> ArrayMesh:
	if plumage:
		return plumage
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for layer in range(3):
		var count := 14 + layer * 3
		for i in range(count):
			var t := float(i) / (count - 1)
			var start := Vector2(0.01 + 0.60 * t, 0.015 + 0.39 * sin(t * 1.65))
			var tip := Vector2(0.16 + 1.29 * pow(t, 0.84), -0.65 + 1.32 * pow(t, 2.2))
			tip = tip.lerp(start, layer * 0.32)
			var across := (tip - start).normalized().orthogonal()
			for j in range(10):
				var u := float(j) / 9.0
				var curve := sin(PI * u)
				var center := start.lerp(tip, u) + Vector2(0.11, 0.10) * curve
				var width := (0.091 - layer * 0.014) * pow(maxf(curve, 0.0), 0.55) * (1.13 - 0.34 * u)
				for k in range(8):
					var angle := TAU * k / 8.0
					var point := center + across * width * cos(angle)
					var depth := (0.025 + layer * 0.036) * sin(angle) * curve + t * 0.062 + u * u * 0.10
					var shade := 0.60 + 0.32 * u + 0.035 * layer + 0.04 * sin(i * 4.0)
					if k == 2 or k == 6:
						shade += 0.08
					tool.set_color(Color(shade, shade, shade, 1))
					tool.add_vertex(Vector3(point.x, point.y, depth))
					if j > 0:
						var a := base + (j - 1) * 8 + k
						var b := base + (j - 1) * 8 + (k + 1) % 8
						for index in [a, b, a + 8, b, b + 8, a + 8]:
							tool.add_index(index)
			base += 10 * 8
	tool.generate_normals()
	plumage = tool.commit()
	return plumage

static func back_clock(model: Node3D, gold: Material, light: Material) -> Array[Node3D]:
	var dial := joint(model, Vector3(0, 1.356, 0.266))
	dial.rotation.x = PI * 0.5 - 0.12
	var enamel := material(Color("#101e35"), 0.14)
	var ivory := material(Color("#ffedb9"), 0.15, 0.36)
	prism(dial, Vector3.ZERO, Vector3(0.49, 0.074, 0.49), 1.0, enamel, 48)
	ring(dial, 0.263, 0.032, Vector3(0, 0.034, 0), gold)
	ring(dial, 0.172, 0.006, Vector3(0, 0.041, 0), gold)
	for i in range(12):
		var tick := joint(dial, Vector3(0, 0.044, 0))
		tick.rotation.y = -TAU * i / 12.0
		var major := i % 3 == 0
		box(tick, Vector3(0, 0, -0.203), Vector3(0.018 if major else 0.01, 0.009, 0.046 if major else 0.026), ivory)
	var hands: Array[Node3D] = []
	for length in [0.114, 0.163, 0.192]:
		var hand := joint(dial, Vector3(0, 0.054 + hands.size() * 0.009, 0))
		var second := hands.size() == 2
		box(hand, Vector3(0, 0, -length * 0.4), Vector3(0.007 if second else 0.016, 0.007, length * 1.2), light if second else ivory)
		hand.rotation.y = [0.96, -1.05, -PI][hands.size()]
		hands.append(hand)
	oval(dial, Vector3(0, 0.079, 0), Vector3(0.043, 0.027, 0.043), gold)
	return hands

static func figure(parent: Node3D, rank: int, enemy := false, boss := false) -> Dictionary:
	var model := joint(parent, Vector3.ZERO)
	var hue := Color("#7ad6ee")
	var cloth_color := Color("#719ab6")
	var feather_color := IVORY
	if enemy:
		hue = Color("#ff986b") if boss else Color("#ff796b")
		cloth_color = Color("#12131b") if boss else Color.WHITE
		feather_color = Color("#327aff") if boss else Color("#ffbf32")
	elif rank > 0:
		var hues := [Color("#8ee4fa"), Color("#cab5f9"), Color("#ffa778"), Color("#fff1c0")]
		hue = hues[(rank - 1) % hues.size()]
		cloth_color = cloth_color.lerp(hue, 0.62)
	var cloth := material(cloth_color)
	var sash := material(cloth_color.darkened(0.08 if enemy and not boss else 0.35))
	var feather := material(feather_color, 0.35 if enemy and not boss else 0.0)
	feather.vertex_color_use_as_albedo = true
	var accent := material(Color("#d4a454"), 0.53)
	var light := material(hue, 0.12, 0.72)
	var skin := material(Color("#ca9070") if not enemy else Color("#bc8469"))
	var hair := material(Color("#352432") if enemy else Color("#583426"))
	angel_head(model, skin, hair, enemy)
	prism(model, Vector3(0, 1.65, 0), Vector3(0.15, 0.20, 0.15), 0.86, skin, 18)
	profile(model, "tunic", cloth, [
		Vector4(0.69, 0.26, 0.208, 0.032), Vector4(0.73, 0.252, 0.201, 0.028),
		Vector4(0.96, 0.206, 0.158, 0), Vector4(1.11, 0.151, 0.122, 0),
		Vector4(1.22, 0.166, 0.125, 0), Vector4(1.42, 0.223, 0.151, -0.015),
		Vector4(1.52, 0.243, 0.131, 0), Vector4(1.57, 0.211, 0.105, 0),
		Vector4(1.612, 0.089, 0.085, 0), Vector4(1.613, 0.06, 0.055, 0)], 12)
	profile(model, "hem", accent, [
		Vector4(0.686, 0.264, 0.212, 0.032), Vector4(0.713, 0.259, 0.212, 0.032)], 12)
	prism(model, Vector3(0, 1.112, 0), Vector3(0.364, 0.12, 0.28), 1.0, sash, 28)
	for y in [1.061, 1.165]:
		prism(model, Vector3(0, y, 0), Vector3(0.371, 0.016, 0.29), 1.0, accent, 28)
	oval(model, Vector3(0, 1.115, -0.145), Vector3(0.098, 0.103, 0.037), accent)
	oval(model, Vector3(0, 1.115, -0.163), Vector3(0.054, 0.074, 0.023), light)
	ring(model, 0.239, 0.019, Vector3(0, 2.065, 0.018), light).rotation.x = 0.19
	if boss:
		ring(model, 0.31, 0.015, Vector3(0, 2.076, 0.036), accent).rotation.x = 0.39

	var legs: Array[Node3D] = []
	var arms: Array[Node3D] = []
	var wings: Array[Node3D] = []
	for side in [-1, 1]:
		var drape := oval(model, Vector3(side * 0.099, 1.447, -0.134), Vector3(0.081, 0.36, 0.073), sash)
		drape.rotation.z = -side * 0.55
		oval(model, Vector3(side * 0.178, 1.556, -0.116), Vector3(0.087, 0.087, 0.043), accent)
		var leg := joint(model, Vector3(side * 0.108, 0.989, 0))
		legs.append(leg)
		profile(leg, "leg", sash, [
			Vector4(-0.88, 0.05, 0.055, 0), Vector4(-0.64, 0.078, 0.086, 0.012),
			Vector4(-0.48, 0.071, 0.083, -0.025), Vector4(-0.43, 0.075, 0.085, -0.025),
			Vector4(-0.22, 0.102, 0.119, 0), Vector4(0.02, 0.094, 0.105, 0)])
		profile(leg, "boot", hair, [
			Vector4(-0.972, 0.068, 0.147, -0.074), Vector4(-0.922, 0.072, 0.144, -0.075),
			Vector4(-0.86, 0.057, 0.083, -0.012), Vector4(-0.81, 0.056, 0.067, 0.004),
			Vector4(-0.64, 0.085, 0.095, 0.012), Vector4(-0.566, 0.084, 0.092, 0)])
		prism(leg, Vector3(0, -0.578, 0), Vector3(0.174, 0.025, 0.193), 1.0, accent, 18)
		var arm := joint(model, Vector3(side * 0.254, 1.495, 0))
		arms.append(arm)
		arm.rotation.z = side * 0.095
		profile(arm, "arm", skin, [
			Vector4(-0.662, 0.038, 0.043, -0.117), Vector4(-0.56, 0.047, 0.048, -0.073),
			Vector4(-0.432, 0.066, 0.073, -0.02), Vector4(-0.358, 0.056, 0.064, 0.007),
			Vector4(-0.223, 0.073, 0.085, 0), Vector4(-0.079, 0.082, 0.089, 0)])
		profile(arm, "sleeve", cloth, [
			Vector4(-0.19, 0.099, 0.108, 0), Vector4(-0.07, 0.096, 0.113, 0),
			Vector4(0.013, 0.094, 0.103, 0), Vector4(0.07, 0.058, 0.064, 0),
			Vector4(0.085, 0.001, 0.001, 0)], 7)
		prism(arm, Vector3(0, -0.18, 0), Vector3(0.214, 0.026, 0.23), 1.0, accent, 18)
		prism(arm, Vector3(0, -0.541, -0.068), Vector3(0.099, 0.167, 0.115), 1.39, accent, 18).rotation.x = 0.37
		oval(arm, Vector3(0, -0.688, -0.134), Vector3(0.106, 0.153, 0.125), skin)
		oval(arm, Vector3(-side * 0.04, -0.673, -0.17), Vector3(0.045, 0.085, 0.06), skin)

		var wing := joint(model, Vector3(side * 0.122, 1.385, 0.134))
		var span := 1.0 + minf(float(rank) * 0.035, 0.20)
		var vanes := mesh(wing, wing_mesh(), feather, Vector3.ZERO)
		vanes.scale = Vector3(side * span, span, 1)
		# Laisser le champ de visée libre au-dessus des ailes du joueur.
		if not enemy:
			wing.rotation.z = -side * 0.19
		wings.append(wing)
		var shoulder := oval(wing, Vector3(side * 0.287, 0.168, 0.026), Vector3(0.127, 0.74, 0.106), feather)
		shoulder.rotation.z = -side * 1.01

	var hands: Array[Node3D] = []
	if not enemy:
		hands = back_clock(model, accent, light)
	var blade := joint(arms[1], Vector3(0, -0.689, -0.14))
	blade.rotation = Vector3(-0.88, 0, -0.55)
	prism(blade, Vector3(0, 0.10, 0), Vector3(0.08, 0.29, 0.09), 1.0, cloth, 12)
	oval(blade, Vector3(0, 0.23, 0), Vector3(0.36, 0.095, 0.12), accent)
	prism(blade, Vector3(0, 0.81, 0), Vector3(0.20, 1.14, 0.087), 0.58, accent, 4)
	prism(blade, Vector3(0, 1.40, 0), Vector3(0.13, 0.21, 0.055), 0.0, light, 4)

	model.scale = Vector3.ONE * (1.83 if boss else 1.0)
	return {"model": model, "legs": legs, "arms": arms, "wings": wings, "hands": hands}

static func arch_band(parent: Node3D, at: Vector3, radius: Vector2, width: float, surface: Material) -> void:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ARC_STEPS := 32
	const TUBE_STEPS := 8
	for segment in range(ARC_STEPS + 1):
		var angle := PI * segment / ARC_STEPS
		var axis := Vector2.from_angle(angle)
		var radial := Vector3(axis.x / radius.x, axis.y / radius.y, 0).normalized()
		var center := Vector3(radius.x * axis.x, radius.y * axis.y, 0)
		for side in range(TUBE_STEPS):
			var turn := TAU * side / TUBE_STEPS
			var normal := radial * cos(turn) + Vector3.BACK * sin(turn)
			shape.set_normal(normal)
			shape.add_vertex(center + width * normal)
	for segment in range(ARC_STEPS):
		for side in range(TUBE_STEPS):
			var next_side := (side + 1) % TUBE_STEPS
			var a := segment * TUBE_STEPS + side
			var b := segment * TUBE_STEPS + next_side
			for index in [a, b, a + TUBE_STEPS, b, b + TUBE_STEPS, a + TUBE_STEPS]:
				shape.add_index(index)
	mesh(parent, shape.commit(), surface, at)

static func column(parent: Node3D, at: Vector3, height: float, width: float, stone: Material, trim: Material) -> void:
	prism(parent, at + Vector3.UP * height * 0.5, Vector3(width, height, width), 0.79, stone, 20)
	for y in [0.19, height - 0.13]:
		prism(parent, at + Vector3.UP * y, Vector3(width * 1.36, 0.27, width * 1.36), 0.87, stone, 20)
		ring(parent, width * 0.68, 0.065, at + Vector3.UP * (y + 0.11), trim)

static func arch(parent: Node3D, at: Vector3, color: Color) -> Dictionary:
	var root := joint(parent, at)
	var stone := material(Color("#eee2cf"))
	var trim := material(GOLD, 0.5)
	var light := material(color, 0.18, 0.8)
	for side in [-1, 1]:
		column(root, Vector3(side * 2.13, 0, 0), 3.70, 0.82, stone, trim)
	arch_band(root, Vector3(0, 3.68, 0), Vector2(2.13, 1.61), 0.42, stone)
	arch_band(root, Vector3(0, 3.68, 0.37), Vector2(2.13, 1.61), 0.051, trim)
	arch_band(root, Vector3(0, 3.68, -0.37), Vector2(2.13, 1.61), 0.051, trim)
	oval(root, Vector3(0, 5.29, 0), Vector3(0.59, 0.71, 0.98), trim)
	oval(root, Vector3(0, 5.33, 0.42), Vector3(0.22, 0.40, 0.22), light)
	oval(root, Vector3(0, 5.33, -0.42), Vector3(0.22, 0.40, 0.22), light)
	var door := joint(root, Vector3.ZERO)
	var rail := material(Color("#987554"), 0.42)
	for index in range(-4, 5):
		var x := index * 0.43
		var height := 4.69 - absf(x) * 0.68
		prism(door, Vector3(x, height / 2.0, 0), Vector3(0.11, height, 0.13), 0.79, rail, 10)
		oval(door, Vector3(x, height, 0), Vector3(0.19, 0.35, 0.19), light)
	for y in [0.27, 1.78, 3.14]:
		box(door, Vector3(0, y, 0), Vector3(3.63, 0.11, 0.14), rail)
	for side in [-1, 1]:
		var seal := ring(door, 0.58, 0.075, Vector3(0, 2.13, side * 0.12), trim)
		seal.rotation.x = PI * 0.5
	var marker := ring(root, 1.61, 0.09, Vector3(0, 0.035, 0.85), light)
	return {
		"door": door, "marker": marker,
		"blocker": camera_blocker(root, Vector3(0, 2.03, 0), Vector3(3.64, 4.06, 0.38)),
	}

static func terrace(parent: Node3D, center_x: float, width: float, length: float, color: Color) -> void:
	var marble := ShaderMaterial.new()
	marble.shader = MARBLE
	marble.set_shader_parameter("stone", color)
	box(parent, Vector3(center_x, -0.155, 0), Vector3(width, 0.31, length), marble)
	box(parent, Vector3(center_x, -0.40, 0), Vector3(width - 0.25, 0.18, length - 0.25), material(GOLD, 0.38))
	box(parent, Vector3(center_x, -0.89, 0), Vector3(width - 0.56, 0.80, length - 0.56), material(color.darkened(0.16)))

static func cloudscape(parent: Node3D, center_x: float, span: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3187
	var cloud := ShaderMaterial.new()
	cloud.shader = CLOUD
	var puffs: Array[Transform3D] = []
	for x in range(-ceili(span * 0.5 / 12.0) - 5, ceili(span * 0.5 / 12.0) + 6):
		for row in range(4):
			var z: float = [-67.0, -44.0, 39.0, 64.0][row]
			var at := Vector3(center_x + x * 12.0, rng.randf_range(-6.3, -3.2), z + rng.randf_range(-5, 5))
			add_cloud(puffs, at, rng)
	for side in [-1, 1]:
		for z in range(-26, 34, 12):
			add_cloud(puffs, Vector3(center_x + side * (span * 0.5 + 9.0), -3.9, z), rng)
	var clouds := MultiMesh.new()
	clouds.transform_format = MultiMesh.TRANSFORM_3D
	clouds.mesh = make_sphere(16, 8)
	clouds.instance_count = puffs.size()
	for i in range(puffs.size()):
		clouds.set_instance_transform(i, puffs[i])
	var bank := MultiMeshInstance3D.new()
	bank.multimesh = clouds
	bank.material_override = cloud
	bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bank)

	var stone := material(Color("#eeebf7"))
	var gold := material(GOLD, 0.24)
	for offset in [Vector2(-30, -40), Vector2(30, -50), Vector2(-33, 41), Vector2(37, 43)]:
		var landmark_center := Vector3(center_x + offset.x, -3.7, offset.y)
		for i in range(-2, 3):
			var at := landmark_center + Vector3(i * 3.10, 0, 0)
			column(parent, at, 8.5, 1.05, stone, gold)
			if i < 2:
				arch_band(parent, at + Vector3(1.55, 8.4, 0), Vector2(1.55, 1.8), 0.45, stone)
		prism(parent, landmark_center, Vector3(18, 1.15, 8), 1.02, stone, 32)

static func add_cloud(puffs: Array[Transform3D], at: Vector3, rng: RandomNumberGenerator) -> void:
	for i in range(5):
		var origin := at + Vector3((i - 2) * 2.65, rng.randf_range(-1.3, 0.85), rng.randf_range(-2.2, 2.2))
		var size := Vector3(rng.randf_range(7.5, 12.5), rng.randf_range(3.0, 6.2), rng.randf_range(7, 12))
		puffs.append(Transform3D(Basis.from_scale(size), origin))

static func garden_tree(parent: Node3D, at: Vector3, height: float, bark: Material, foliage: Material) -> void:
	var trunk := prism(parent, at + Vector3.UP * height * 0.35,
		Vector3(0.26, height * 0.70, 0.26), 0.55, bark, 12)
	trunk.rotation.z = 0.09
	oval(parent, at + Vector3.UP * height * 0.72, Vector3(1.35, height * 0.78, 1.30), foliage)
	for side in [-1, 1]:
		var bough := oval(parent, at + Vector3(side * 0.49, height * 0.60, side * 0.25),
			Vector3(0.91, height * 0.52, 1.06), foliage)
		bough.rotation.z = -side * 0.41

static func arena(parent: Node3D, level: int) -> Dictionary:
	var biome: Array = BIOMES[((level - 1) / 10) % BIOMES.size()]
	var floor_color: Color = biome[0]
	var stone := material(biome[1])
	var trim := material(biome[2], 0.2, 0.47)
	var gold := material(GOLD, 0.44)
	var foliage := material(Color("#77a5a0").lerp(biome[2], 0.32))
	var bark := material(Color("#8c725e"))
	terrace(parent, 0.0, 36.0, 52.0, floor_color)
	cloudscape(parent, 0.0, 36.0)
	for side in [-1, 1]:
		box(parent, Vector3(side * 16.4, 0.29, -0.3), Vector3(0.79, 0.58, 39.0), stone)
		camera_blocker(parent, Vector3(side * 16.4, 0.40, -0.3), Vector3(1.1, 0.82, 39.0))
		box(parent, Vector3(side * 16.4, 0.62, -0.3), Vector3(0.89, 0.10, 39.0), gold)
		for index in range(7):
			var z := -18.3 + index * 6.0
			column(parent, Vector3(side * 16.58, 0, z), 2.1, 0.71, stone, gold)
			oval(parent, Vector3(side * 16.58, 2.27, z), Vector3(0.33, 0.53, 0.33), trim)
			if index < 6:
				garden_tree(parent, Vector3(side * 17.28, 0, z + 2.5), 3.5 + (index % 2) * 0.7, bark, foliage)
		for z in [-17.2, 16.0]:
			box(parent, Vector3(side * 9.18, 0.31, z), Vector3(12.99, 0.62, 0.64), stone)
			box(parent, Vector3(side * 9.18, 1.22, z), Vector3(12.99, 0.16, 0.65), gold)
			for index in range(9):
				prism(parent, Vector3(side * (3.3 + index * 1.47), 0.88, z),
					Vector3(0.24, 0.64, 0.24), 0.76, stone, 12)
			camera_blocker(parent, Vector3(side * 9.18, 0.65, z), Vector3(13.13, 1.3, 0.76))
		box(parent, Vector3(side * 2.15, 0.011, 0), Vector3(0.043, 0.025, 30.0), gold)
	for radius in [5.62, 6.0, 9.5]:
		ring(parent, radius, 0.055, Vector3(0, 0.032, 0), gold).scale.y = 0.38
	var entrance := arch(parent, Vector3(0, 0, 16), biome[2])
	var exit := arch(parent, Vector3(0, 0, -17.2), biome[2])
	entrance.door.hide()
	entrance.blocker.collision_layer = 0
	exit.marker.hide()
	return {"entrance": entrance, "exit": exit, "title": biome[3]}

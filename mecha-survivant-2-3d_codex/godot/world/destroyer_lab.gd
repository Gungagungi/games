extends Village
## Six galeries reliées par des sas alternés. La grille sert aussi aux
## collisions de la caméra et au guidage du Destructeur d'une salle à l'autre.

const DURATION := 60.0
const SECTORS := ["CONFINEMENT", "ANALYSES", "CRYOGÉNIE", "RÉACTEUR", "CONTRÔLE", "EXTRACTION"]
const FIRST_ROW := 9
const ROW_SPACING := 13
const LEFT_LANE := 16
const RIGHT_LANE := 54
const WALL_HEIGHT := 11.0
const EXIT_RADIUS := 3.0

var elapsed := 0.0
var extraction: Vector3
var _doors: Array[Vector3] = []
var _route: Array[Vector3] = []
var _pilot_checkpoint := 0
var _exit_signal: StandardMaterial3D

func start_position() -> Vector3:
	return _at(LEFT_LANE + 4, FIRST_ROW)

func _at(x: float, z: float) -> Vector3:
	return Vector3((x + 0.5) * CELL, 0.0, (z + 0.5) * CELL)

func generate() -> void:
	var n := COLS * ROWS
	_kind.resize(n)
	_kind.fill(WALL)
	_height.resize(n)
	_height.fill(WALL_HEIGHT)
	_hit_r.resize(n)
	_reach.resize(n)
	_center = cell_of(Vector2(start_position().x, start_position().z))
	extraction = _at(LEFT_LANE, FIRST_ROW + ROW_SPACING * (SECTORS.size() - 1))
	var floor_mat := Shapes.mat(Color("263744"), 0.14)
	var wall_mat := Shapes.mat(Color("445768"), 0.24)
	var frame := Shapes.mat(Color("152833"), 0.3)
	var white := Shapes.glow_mat(Color("adf9ff"), 1.3)
	var cyan := Shapes.glow_mat(Color("2ae3d5"), 1.55)
	var amber := Shapes.glow_mat(Color("ffa54c"), 1.45)
	var glass := Shapes.ghost_mat(Color(0.14, 0.86, 0.78, 0.31), true)

	for i in SECTORS.size():
		var row := FIRST_ROW + i * ROW_SPACING
		var hall := Rect2i(12, row - 4, 47, 9)
		var lane := RIGHT_LANE if i % 2 == 0 else LEFT_LANE
		_fill_rect(hall, FLOOR)
		_shell(hall, floor_mat, frame)
		_route.append(_at(lane, row))
		var middle := _at(35, row)
		for side in [-1, 1]:
			Shapes.box(self, Vector3(88, 0.035, 0.13), middle + Vector3(0, 0.02, side * 4), cyan)
			Shapes.box(self, Vector3(90, 0.14, 0.3), middle + Vector3(0, 9.9, side * 5), white)
		_sign("%02d   %s" % [i + 1, SECTORS[i]], middle + Vector3(0, 6.2, -8.94),
			Color("b9e8ef"), 0.015)
		for x in [24, 35, 46]:
			var cell := Vector2i(x, row + 4)
			_kind[idx(cell)] = BLOCK
			_height[idx(cell)] = 5.65
			_tank(_at(x, cell.y), frame, glass, cyan)
		if i == SECTORS.size() - 1:
			break
		var passage := Rect2i(lane - 2, row + 5, 5, ROW_SPACING - 9)
		_fill_rect(passage, FLOOR)
		_shell(passage, floor_mat, frame)
		_route.append(_at(lane, row + ROW_SPACING))
		var door := _at(lane, row + ROW_SPACING * 0.5)
		_doors.append(door)
		_door_frame(door, i + 2, frame, amber)

	_build_walls(wall_mat)
	_compute_reach()
	_exit_signal = Shapes.glow_mat(Color("ff9941"), 1.4)
	Shapes.cylinder(self, EXIT_RADIUS, 0.20, extraction + Vector3.DOWN * 0.08, frame, 32)
	var ring := Shapes.ring(self, 0.92, _exit_signal)
	ring.position = extraction + Vector3.UP * 0.06
	ring.scale = Vector3(EXIT_RADIUS, 0.05, EXIT_RADIUS)
	Shapes.cylinder(self, 0.12, 8, extraction + Vector3.UP * 4, _exit_signal)
	_sign("SORTIE   •   PLACE CENTRALE", extraction + Vector3(0, 6.8, 8.94),
		Color("adf9ff"), 0.014).rotation.y = PI

func lighting() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("101e2b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d1ebfa")
	env.ambient_light_energy = 0.85
	env.fog_enabled = true
	env.fog_light_color = Color("152839")
	env.fog_density = 0.005
	return env

func advance(delta: float, player: Vector3) -> bool:
	var previous := elapsed
	elapsed += delta
	if previous < DURATION and elapsed >= DURATION:
		_exit_signal.albedo_color = Color("51ffcf") * 1.6
		AudioManager.sfx("ui_click")
	return elapsed >= DURATION and player.distance_squared_to(extraction) <= EXIT_RADIUS * EXIT_RADIUS

func next_door(player: Vector3) -> int:
	for i in _doors.size():
		# La flèche continue de guider au travers du sas jusqu'à la salle.
		if player.z < _doors[i].z + 5.0:
			return i
	return _doors.size()

func guide_point(door: int) -> Vector3:
	return _doors[door] + Vector3.BACK * 5.1 if door < _doors.size() else extraction

func pilot_move(player: Vector3) -> Vector3:
	if _pilot_checkpoint < _route.size() - 1 and player.distance_squared_to(_route[_pilot_checkpoint]) < 0.64:
		_pilot_checkpoint += 1
	return (_route[_pilot_checkpoint] - player).limit_length(1.0)

func _shell(rect: Rect2i, floor_mat: Material, ceiling: Material) -> void:
	var middle := (Vector2(rect.position) + Vector2(rect.size) * 0.5) * CELL
	var slab := Vector3(rect.size.x * CELL, 0.4, rect.size.y * CELL)
	Shapes.box(self, slab, Vector3(middle.x, -0.2, middle.y), floor_mat)
	Shapes.box(self, slab, Vector3(middle.x, WALL_HEIGHT, middle.y), ceiling)

func _build_walls(material: Material) -> void:
	var transforms: Array[Transform3D] = []
	for z in range(FIRST_ROW - 5, FIRST_ROW + ROW_SPACING * (SECTORS.size() - 1) + 6):
		for x in range(11, 60):
			var c := Vector2i(x, z)
			if kind_at(c) != WALL:
				continue
			for offset: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				if kind_at(c + offset) != WALL:
					transforms.append(Transform3D(Basis.IDENTITY, _at(x, z) + Vector3.UP * WALL_HEIGHT * 0.5))
					break
	var mesh := BoxMesh.new()
	mesh.size = Vector3(CELL, WALL_HEIGHT, CELL)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
	var walls := MultiMeshInstance3D.new()
	walls.multimesh = batch
	walls.material_override = material
	add_child(walls)

func _door_frame(at: Vector3, number: int, frame: Material, lamp: Material) -> void:
	for side in [-1, 1]:
		var post := at + Vector3(side * 4.82, 5, 0)
		Shapes.box(self, Vector3(0.36, 10, 0.85), post, frame)
		Shapes.box(self, Vector3(0.11, 8.4, 0.89), post + Vector3(-side * 0.2, 0, 0), lamp)
	Shapes.box(self, Vector3(10, 0.9, 0.86), at + Vector3.UP * 10.1, frame)
	Shapes.box(self, Vector3(9.8, 0.12, 0.92), at + Vector3.UP * 9.63, lamp)
	Shapes.box(self, Vector3(10, 0.035, 0.4), at + Vector3.UP * 0.02, lamp)
	_sign("SAS  %02d   ▼" % number, at + Vector3(0, 10.1, -0.46),
		Color("ffce81"), 0.012).rotation.y = PI

func _tank(at: Vector3, frame: Material, glass: Material, lamp: Material) -> void:
	for y in [0.4, 5.3]:
		Shapes.cylinder(self, 0.99, 0.65, at + Vector3.UP * y, frame, 12)
	Shapes.cylinder(self, 0.88, 4.6, at + Vector3.UP * 2.85, glass, 12)
	Shapes.cylinder(self, 0.21, 4.6, at + Vector3.UP * 2.85, lamp, 8)

func _sign(value: String, at: Vector3, color: Color, pixel: float) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.position = at
	label.font_size = 48
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 8
	add_child(label)
	return label

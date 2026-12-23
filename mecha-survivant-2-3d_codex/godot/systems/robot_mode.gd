extends RefCounted

const TITLES := ["Le Grand 1", "La guerre des robots", "Le Suprême"]
var game: Node
var towers := 0
var robots := 0
var cooldown := 0.0
var statue: Node3D
var goal: Node3D
var objective := ""

func _init(world: Node) -> void:
	game = world
	for direction in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		_spawn(game.village.start_position() + direction * 34.0, true)
	objective = "Tours  0 / 4"

func _spawn(at: Vector3, tower: bool) -> void:
	var bot := DestroyerRobot.new()
	bot.configure({"type": "tower" if tower else "robot", "max_hp": 1800 if tower else 120,
		"speed": 0.0 if tower else 5.0, "radius": 2.4 if tower else .8,
		"damage": 12, "color": DestroyerRobot.METAL})
	bot.mech = game.mech
	bot.position = at
	game.add_child(bot)

func award(index: int) -> void:
	if game.counts_points():
		Progress.unlock_robot(1 << index)
	game._show_banner("SUCCÈS   •   " + TITLES[index], 3.0)
	AudioManager.sfx("ui_click")

func killed(kind: String) -> void:
	if kind == "tower":
		towers += 1
		if towers == 4:
			award(0)
	elif kind == "robot":
		robots += 1
		if robots == 100:
			award(1)
			_build_statue()

func tick(delta: float, enemies: Array) -> void:
	if statue:
		if not game.escape_ray and game.mech.position.distance_to(statue.position) < 4:
			game._escape()
			goal = null
		objective = "Rayon jaune" if game.escape_ray else "Trouve ta statue"
		goal = statue if not game.escape_ray else null
		return
	goal = null
	var distance := INF
	var living := 0
	for enemy in enemies:
		if enemy.alive:
			living += 1
			var d: float = enemy.distance_to_mech()
			if d < distance:
				distance = d
				goal = enemy
	if towers < 4:
		objective = "Tours  %d / 4" % towers
		return
	objective = "Robots  %d / 100" % robots
	cooldown -= delta
	if living < 12 and robots + living < 100 and cooldown <= 0:
		var at: Vector2 = game.village.spawn_point(game.mech.flat(), game.camera)
		_spawn(Vector3(at.x,0,at.y), false)
		cooldown = .55

func _build_statue() -> void:
	var at: Vector3 = game.village.start_position()
	at.x += 88 if game.mech.position.x < at.x else -88
	statue = Shapes.pivot(game, at)
	var diamond := Shapes.mat(Color("64eaff"), .55, .12)
	Shapes.cylinder(statue, 2.2, 1, Vector3.UP*.5, diamond, 8)
	var figure := Shapes.pivot(statue, Vector3.UP)
	figure.scale = Vector3.ONE * 2.2
	for part in [game.mech.legs, game.mech.torso]:
		var copy: Node3D = part.duplicate(0)
		figure.add_child(copy)
		copy.show()
		copy.rotation.y = PI/2 if at.x > game.village.start_position().x else -PI/2
		for mesh in copy.find_children("*","MeshInstance3D",true,false):
			mesh.material_override = diamond
		for child in copy.find_children("*","Light3D",true,false) + copy.find_children("*","CPUParticles3D",true,false):
			child.queue_free()
	var glow := Shapes.glow_mat(Color("83ffff"),2)
	Shapes.ring(statue,2.25,glow,1.02)
	Shapes.sphere(statue,.68,Vector3.UP*11,glow,5)

extends RefCounted

const Android = preload("res://actors/enemies/android.gd")
# Le bit 1 appartenait aux anciennes tours.
const HUNDRED := 2
const STATUE := 4
const GOLD := 8
var game: Node
var robots := 0
var specials := 0
var spawned := 0
var cooldown := 0.0
var statue: Node3D
var beam: Node3D
var windows: Array[Vector3] = []
var landings: Array[Vector3] = []
var announcements: Array[String] = []

func _init(world: Node) -> void:
	game = world
	_build_statue()
	var v: Village = game.village
	for r in v.buildings:
		var center := r.get_center()
		for cell in [Vector2i(r.position.x-1,center.y),Vector2i(r.end.x,center.y),
				Vector2i(center.x,r.position.y-1),Vector2i(center.x,r.end.y)]:
			var p := v.cell_center(cell)
			if not v.is_reachable(p):
				continue
			landings.append(Vector3(p.x,0,p.y))
			# Centres des fenêtres du shader wall.gdshader.
			var pane := (floorf((p.y if cell.y == center.y else p.x)/1.72)+.5)*1.72
			var edge := p.clamp(Vector2(r.position)*Village.CELL,Vector2(r.end)*Village.CELL)
			windows.append(Vector3(edge.x,10.75,pane) if cell.y == center.y else Vector3(pane,10.75,edge.y))

func _spawn() -> void:
	var nearby: Array[int] = []
	var closest := -1
	var distance := INF
	for i in landings.size():
		var d := landings[i].distance_to(game.mech.position)
		if d >= 10 and d <= 42:
			nearby.append(i)
		if d < distance:
			distance = d
			closest = i
	if closest < 0:
		return
	var i: int = closest if nearby.is_empty() else nearby.pick_random()
	spawned += 1
	var gold := spawned % 14 == 0
	var bot := Android.new()
	bot.configure({"type": "gold_robot" if gold else "robot", "max_hp": 200 if gold else 120,
		"speed": 5.0, "radius": .72, "damage": 12, "color": Color.GOLD if gold else DestroyerRobot.METAL})
	bot.mech = game.mech
	bot.position = windows[i]
	bot.landing = landings[i]
	game.add_child(bot)

func award(bit: int, title: String) -> void:
	if game.counts_points():
		Progress.unlock_robot(bit)
	announcements.append(title)

func killed(kind: String) -> void:
	if kind == "gold_robot":
		specials += 1
		if specials == 10:
			award(GOLD,"10 ROBOTS DORÉS")
	if kind in ["robot","gold_robot"]:
		robots += 1
		if robots == 100:
			award(HUNDRED,"LA GUERRE DES ROBOTS")

func interact() -> bool:
	if beam or game.mech.position.distance_to(statue.position) > 4:
		return false
	beam = Shapes.pivot(statue,Vector3.UP*42)
	Shapes.cylinder(beam,.43,65,Vector3.UP*32.5,Shapes.glow_mat(Color("ffe412"),2),16)
	return true

func tick(delta: float, enemies: Array) -> void:
	if beam and beam.position.y > 0:
		beam.position.y = maxf(0,beam.position.y-delta*55)
		if beam.position.y == 0:
			award(STATUE,"LA STATUE")
	if not announcements.is_empty() and game._banner_t <= 0:
		game._show_banner("SUCCÈS DÉBLOQUÉ\n"+announcements.pop_front(),3.0)
		var music := AudioStreamPlayer.new()
		music.stream = preload("res://assets/sfx/victoire.wav")
		statue.add_child(music)
		music.finished.connect(music.queue_free)
		music.play()
	cooldown -= delta
	if enemies.size() < 12 and cooldown <= 0:
		_spawn()
		cooldown = .65

func _build_statue() -> void:
	var at: Vector3 = game.village.start_position()
	at.x += [-88,88].pick_random()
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
	Shapes.ring(statue,.96,glow,1.02).scale = Vector3(2.25,.05,2.25)
	Shapes.sphere(statue,.68,Vector3.UP*11,glow,5)

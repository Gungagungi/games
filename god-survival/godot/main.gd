extends Node3D

const Art := preload("res://scenery.gd")
const Progress := preload("res://progress.gd")
const Interface := preload("res://hud.gd")

enum Mode { MENU, PODIUM, ENTRANCE, FIGHT, EXIT }

const SPEED := 6.7
const SWING_TIME := 0.53
const SWING_IMPACT := 0.15
const SWORD_REACH := 2.95
const PLATE_SPACING := 4.65
const BOSS_NAMES := [
	"L’Archange des Portes", "Le Dieu du Fer", "L’Ange de l’Aurore", "Le Dieu des Braises",
	"La Séraphine des Sources", "Le Dieu des Abysses", "L’Archange de Verre", "Le Dieu des Miroirs",
	"Le Séraphin de l’Aube", "Le Dieu du Zénith",
]

var progress := Progress.new()
var hud: CanvasLayer
var world: Node3D
var camera: Camera3D
var avatar: CharacterBody3D
var avatar_art: Dictionary
var podium_width := 0.0
var podium_center := 0.0
var next_plate := Vector3.ZERO
var level := 1
var mode := Mode.MENU
var paused := false
var health := 110
var yaw := 0.0
var pitch := -0.12
var step := 0.0
var swing := 0.0
var swing_requested := false
var damage_flash := 0.0
var hit_flash := 0.0
var gate: Dictionary
var enemies: Array[Dictionary] = []
var status := ""
var local_offset := int(Time.get_time_zone_from_system().bias) * 60

func _ready() -> void:
	progress.load_save()
	add_lighting()
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 69.0
	camera.far = 125.0
	add_child(camera)

	hud = Interface.new()
	add_child(hud)
	hud.play.connect(start_run)
	hud.visit.connect(visit_podium)
	hud.resume.connect(set_paused.bind(false))
	hud.leave.connect(show_menu.bind("Tentative terminée. Tes points et ton évolution sont conservés."))
	get_window().focus_exited.connect(pause_on_focus_loss)
	show_menu("Traverse les 50 arènes de la Citadelle.")

func add_lighting() -> void:
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	var sky := Sky.new()
	var atmosphere := ProceduralSkyMaterial.new()
	atmosphere.sky_top_color = Color("#486eae")
	atmosphere.sky_horizon_color = Color("#e6ebfa")
	atmosphere.sky_curve = 0.30
	atmosphere.ground_horizon_color = atmosphere.sky_horizon_color
	atmosphere.ground_curve = 0.45
	atmosphere.ground_bottom_color = Color("#899ac7")
	sky.sky_material = atmosphere
	settings.background_mode = Environment.BG_SKY
	settings.sky = sky
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("#d8e6ff")
	settings.ambient_light_energy = 0.42
	settings.fog_enabled = true
	settings.fog_light_color = Color("#cbdcf1")
	settings.fog_density = 0.010
	settings.fog_sky_affect = 0.24
	environment.environment = settings
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -39, 0)
	sun.light_energy = 0.36
	sun.light_color = Color("#fff0d6")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 63.0
	add_child(sun)

func clear_world() -> void:
	if is_instance_valid(world):
		remove_child(world)
		world.queue_free()
	world = Node3D.new()
	add_child(world)
	enemies.clear()
	swing = 0.0
	swing_requested = false
	step = 0.0

func make_body(at: Vector3, radius: float, height: float, layer: int, mask: int) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position = at
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.collision_layer = layer
	body.collision_mask = mask
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = height
	collider.shape = capsule
	collider.position.y = height / 2.0
	body.add_child(collider)
	world.add_child(body)
	return body

func make_avatar(at: Vector3) -> void:
	avatar = make_body(at, 0.34, 1.98, 1, 2)
	avatar_art = Art.figure(avatar, progress.rank)
	avatar.rotation.y = 0.0
	yaw = 0.0
	pitch = -0.12
	camera.fov = 69.0

func show_menu(message: String) -> void:
	mode = Mode.MENU
	paused = false
	status = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	build_podium()
	var center := PLATE_SPACING * progress.rank
	camera.fov = 56.0
	camera.position = Vector3(center - 4.5, 4.1, 8.7)
	camera.look_at(Vector3(center + 1.15, 1.30, -0.4))
	hud.menu.show()
	hud.pause.hide()
	hud.combat.hide()
	hud.menu_detail.text = message
	hud.menu_stats.text = "%s points   ·   Meilleur niveau %s / %s" % [
		progress.points, progress.best_level, Progress.LAST_LEVEL]

func build_podium() -> void:
	clear_world()
	var last := progress.rank + 1
	podium_center = last * PLATE_SPACING * 0.5
	podium_width = ceilf((last + 1) * PLATE_SPACING / 4.0) * 4.0 + 16.0
	Art.terrace(world, podium_center, podium_width, 32, Color("#e4d7c3"))
	Art.cloudscape(world, podium_center, podium_width)
	var stone := Art.material(Color("#efe3cd"))
	var red := Art.material(Color("#933e53"), 0.22)
	var crimson := Art.material(Color("#f06c57"), 0.16, 0.60)
	var gold := Art.material(Art.GOLD, 0.48)
	for index in range(last + 1):
		var x := index * PLATE_SPACING
		var at := Vector3(x, 0, 0)
		Art.prism(world, at + Vector3(0, 0.08, 0), Vector3(3.30, 0.17, 3.30), 0.94, red, 32)
		Art.ring(world, 1.51, 0.065, at + Vector3(0, 0.178, 0), crimson)
		Art.prism(world, at + Vector3(0, 0.19, -0.35), Vector3(1.17, 0.12, 1.17), 0.94, stone, 32)
		var statue := Art.joint(world, at + Vector3(0, 0.24, -0.40))
		statue.rotation.y = PI
		Art.figure(statue, index)
		var tag := "ANGE ACTUEL" if index == progress.rank else "ACQUIS"
		if index == last:
			tag = "%s POINTS" % Progress.price(last)
			next_plate = at
		Art.label(world, at + Vector3(0, 3.0, -0.1), Art.angel_name(index))
		Art.label(world, at + Vector3(0, 2.57, -0.1), tag, Color("#ffd196"))
	for index in range(-2, last + 3):
		var x := index * PLATE_SPACING - PLATE_SPACING * 0.5
		Art.column(world, Vector3(x, 0, -4.7), 3.80, 0.78, stone, gold)
		if index < last + 2:
			var arch_center := Vector3(x + PLATE_SPACING * 0.5, 3.76, -4.7)
			Art.arch_band(world, arch_center, Vector2(PLATE_SPACING * 0.5, 1.77), 0.38, stone)
			Art.arch_band(world, arch_center + Vector3(0, 0, 0.34), Vector2(PLATE_SPACING * 0.5, 1.77), 0.055, gold)
	Art.box(world, Vector3(podium_center, 0.36, -5.15), Vector3(podium_width, 0.72, 0.70), stone)
	Art.box(world, Vector3(podium_center, 0.74, -5.15), Vector3(podium_width, 0.09, 0.79), gold)
	for z in [-2.5, 2.5]:
		Art.box(world, Vector3(podium_center, 0.012, z), Vector3(podium_width - 2, 0.024, 0.055), gold)

func visit_podium() -> void:
	mode = Mode.PODIUM
	hud.menu.hide()
	hud.combat.show()
	make_avatar(Vector3(progress.rank * PLATE_SPACING, 0, 5.3))
	health = Progress.max_health(progress.rank)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	update_camera()
	update_hud()

func buy_evolution() -> void:
	if not on_next_plate():
		return
	if not progress.evolve():
		status = "Il te manque %s points." % (Progress.price(progress.rank + 1) - progress.points)
		return
	var at := avatar.position
	var heading := yaw
	var tilt := pitch
	build_podium()
	make_avatar(at)
	yaw = heading
	pitch = tilt
	health = Progress.max_health(progress.rank)
	status = "%s débloqué%s" % [Art.angel_name(progress.rank), save_warning()]
	update_camera()

func on_next_plate() -> bool:
	return Vector2(avatar.position.x - next_plate.x, avatar.position.z - next_plate.z).length() < 1.48

func start_run() -> void:
	paused = false
	health = Progress.max_health(progress.rank)
	damage_flash = 0.0
	hit_flash = 0.0
	hud.menu.hide()
	hud.pause.hide()
	hud.combat.show()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	load_arena(1)

func load_arena(number: int) -> void:
	clear_world()
	mode = Mode.ENTRANCE
	level = number
	status = ""
	gate = Art.arena(world, level)
	make_avatar(Vector3(0, 0, 21.3))
	update_camera()
	update_hud()

func populate_arena() -> void:
	mode = Mode.FIGHT
	gate.entrance.marker.hide()
	gate.entrance.door.show()
	gate.entrance.blocker.collision_layer = 4
	var boss_level := Progress.is_boss(level)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1321 + level
	var count := 2 + ceili(float(level) / 5.0)
	if boss_level:
		add_enemy(Vector3(0, 0, -10.8), true)
		count = 1 + level / 10
	for index in range(count):
		var spread := Vector3(rng.randf_range(-11, 11), 0, rng.randf_range(-11, 7))
		add_enemy(spread, false)

func add_enemy(at: Vector3, boss: bool) -> void:
	var radius := 0.74 if boss else 0.35
	var body := make_body(at, radius, 3.42 if boss else 2.0, 2, 3)
	var art := Art.figure(body, 0, true, boss)
	var threat := Art.ring(body, 2.74 if boss else 1.8, 0.08, Vector3(0, 0.045, 0),
		Art.material(Color("#ff785c"), 0.12, 1.0))
	threat.hide()
	var max_hp := (145 + level * 10) if boss else (65 + level * 4)
	var boss_name: String = BOSS_NAMES[level / Progress.BOSS_INTERVAL - 1] if boss else ""
	var tag := Art.label(body, Vector3.UP * (4.46 if boss else 2.45), boss_name)
	if not boss:
		tag.hide()
	enemies.append({
		"body": body, "art": art, "boss": boss, "hp": max_hp, "max_hp": max_hp,
		"threat": threat, "tag": tag, "boss_name": boss_name, "cooldown": 0.35,
		"windup": 0.0, "heading": Vector3.FORWARD, "walk": 0.0, "flash": 0.0,
		"wing_phase": enemies.size() * 1.8,
	})

func finish_arena() -> void:
	mode = Mode.EXIT
	progress.complete_level(level)
	status = "+%s points%s" % [Progress.reward(level), save_warning()]
	gate.exit.door.hide()
	gate.exit.blocker.collision_layer = 0
	gate.exit.marker.show()

func save_warning() -> String:
	if progress.save_progress() == OK:
		return ""
	return " · Écriture de la sauvegarde impossible"

func set_paused(value: bool) -> void:
	paused = value
	hud.pause.visible = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED

func pause_on_focus_loss() -> void:
	if mode in [Mode.ENTRANCE, Mode.FIGHT, Mode.EXIT]:
		set_paused(true)
	elif mode == Mode.PODIUM:
		show_menu("Traverse les 50 arènes de la Citadelle.")

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if mode == Mode.PODIUM:
			show_menu("Traverse les 50 arènes de la Citadelle.")
		elif mode != Mode.MENU:
			set_paused(not paused)
		get_viewport().set_input_as_handled()
		return
	if mode == Mode.MENU or paused:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0026
		pitch = clampf(pitch - event.relative.y * 0.0026, -0.87, 0.65)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if mode in [Mode.ENTRANCE, Mode.FIGHT, Mode.EXIT]:
			swing_requested = true
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		if mode == Mode.PODIUM:
			buy_evolution()

func movement() -> Vector2:
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var forward := Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var backward := Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	return Vector2(int(right) - int(left), int(backward) - int(forward)).limit_length()

func _physics_process(delta: float) -> void:
	if mode == Mode.MENU or paused:
		return
	var input := movement()
	avatar.rotation.y = yaw
	avatar.velocity = Vector3(input.x, 0, input.y).rotated(Vector3.UP, yaw) * SPEED
	avatar.move_and_slide()
	enforce_boundaries()
	update_camera()
	step += delta * 11.0
	walk_pose(avatar_art, step, input.length())
	wing_pose(avatar_art, step * 0.52)
	var seconds := Time.get_unix_time_from_system() + local_offset
	var hands: Array = avatar_art.hands
	hands[0].rotation.y = -TAU * fmod(seconds, 43200.0) / 43200.0
	hands[1].rotation.y = -TAU * fmod(seconds, 3600.0) / 3600.0
	hands[2].rotation.y = -TAU * fmod(seconds, 60.0) / 60.0
	var target := aimed_enemy()
	update_sword(delta)
	update_enemy_attacks(delta)
	damage_flash = move_toward(damage_flash, 0.0, delta * 1.7)
	hit_flash = move_toward(hit_flash, 0.0, delta * 3.0)
	if mode == Mode.MENU:
		return
	if mode == Mode.ENTRANCE and avatar.position.z < 15.1:
		populate_arena()
	if mode == Mode.EXIT and avatar.position.z < -17.70:
		if level == Progress.LAST_LEVEL:
			show_menu("Citadelle conquise. Tu as vaincu le dernier dieu !")
			return
		load_arena(level + 1)
	hud.reticle.color = Color("#fff4d8") if target.is_empty() else Color("#ffb76a")
	if hit_flash > 0.0:
		hud.reticle.color = Color("#ff7254")
	update_hud()

func enforce_boundaries() -> void:
	var at := avatar.position
	if mode == Mode.PODIUM:
		at.x = clampf(at.x, podium_center - podium_width / 2.0 + 1, podium_center + podium_width / 2.0 - 1)
		at.z = clampf(at.z, -3.55, 12.5)
	else:
		at.x = clampf(at.x, -15.68, 15.68)
		if mode == Mode.ENTRANCE:
			at.z = clampf(at.z, 15.00, 24.7)
			if absf(at.x) > 1.72:
				at.z = maxf(at.z, 16.69)
		else:
			at.z = clampf(at.z, -19.0, 15.35)
			if mode != Mode.EXIT or absf(at.x) > 1.72:
				at.z = maxf(at.z, -16.62)
	at.y = 0.0
	avatar.position = at

func update_camera() -> void:
	var rotation_basis := Basis.from_euler(Vector3(pitch, yaw, 0))
	var anchor := avatar.position + Vector3(0, 1.67, 0)
	var arm := rotation_basis * Vector3(0.67, 0.34, 3.65)
	var at := anchor + arm
	var ray := PhysicsRayQueryParameters3D.create(anchor, at, 4)
	var obstruction := get_world_3d().direct_space_state.intersect_ray(ray)
	if not obstruction.is_empty():
		at = obstruction.position - arm.normalized() * 0.22
	avatar_art.model.visible = at.distance_squared_to(anchor) > 1.30
	camera.global_transform = Transform3D(rotation_basis, at)

func walk_pose(art: Dictionary, phase: float, amount: float) -> void:
	var cycle := sin(phase) * amount * 0.57
	art.legs[0].rotation.x = cycle
	art.legs[1].rotation.x = -cycle
	art.arms[0].rotation.x = -cycle * 0.55
	art.arms[1].rotation.x = cycle * 0.48
	art.arms[1].rotation.z = 0.08

func wing_pose(art: Dictionary, phase: float) -> void:
	var flutter := sin(phase) * 0.14
	art.wings[0].rotation.y = -0.14 - flutter
	art.wings[1].rotation.y = 0.14 + flutter

func update_sword(delta: float) -> void:
	if swing_requested and swing == 0.0:
		swing = SWING_TIME
	swing_requested = false
	if swing == 0.0:
		return
	var elapsed := SWING_TIME - swing
	swing = maxf(0.0, swing - delta)
	var phase := SWING_TIME - swing
	var arm: Node3D = avatar_art.arms[1]
	if phase <= SWING_IMPACT:
		var windup := phase / SWING_IMPACT
		arm.rotation.x = lerpf(0.0, -2.72, windup)
		arm.rotation.z = lerpf(0.08, -0.63, windup)
	else:
		var follow := (phase - SWING_IMPACT) / (SWING_TIME - SWING_IMPACT)
		arm.rotation.x = lerpf(-2.72, 0.0, ease(follow, 0.42))
		arm.rotation.z = lerpf(0.40, 0.08, follow)
	if elapsed < SWING_IMPACT and phase >= SWING_IMPACT:
		var hit := aimed_enemy()
		if not hit.is_empty():
			damage_enemy(hit)

func aimed_enemy() -> Dictionary:
	if mode != Mode.FIGHT:
		return {}
	var origin := camera.global_position
	var ray := PhysicsRayQueryParameters3D.create(origin, origin - camera.global_basis.z * 16.0, 2)
	var result := camera.get_world_3d().direct_space_state.intersect_ray(ray)
	if result.is_empty():
		return {}
	var offset: Vector3 = result.position - avatar.position
	var on_floor := Vector2(offset.x, offset.z)
	if on_floor.length() > SWORD_REACH or offset.dot(-avatar.global_basis.z) < -0.25:
		return {}
	for enemy in enemies:
		if enemy.body == result.collider:
			return enemy
	return {}

func damage_enemy(enemy: Dictionary) -> void:
	enemy.hp -= Progress.sword_damage(progress.rank)
	hit_flash = 0.34
	if enemy.hp <= 0:
		enemy.body.collision_layer = 0
		enemy.body.hide()
		enemy.body.queue_free()
		enemies.erase(enemy)
		if enemies.is_empty():
			finish_arena()
		return
	enemy.flash = 1.0
	enemy.tag.text = "%s / %s" % [enemy.hp, enemy.max_hp]
	if enemy.boss:
		enemy.tag.text = "%s  ·  %s" % [enemy.boss_name, enemy.tag.text]
	enemy.tag.show()

func update_enemy_attacks(delta: float) -> void:
	for enemy in enemies:
		var body: CharacterBody3D = enemy.body
		var offset := avatar.position - body.position
		offset.y = 0
		var distance := offset.length()
		var forward := offset.normalized()
		var range_limit := 2.74 if enemy.boss else 1.8
		enemy.flash = move_toward(enemy.flash, 0.0, delta * 6.0)
		var model: Node3D = enemy.art.model
		enemy.wing_phase += delta * (4.0 if enemy.boss else 5.4)
		wing_pose(enemy.art, enemy.wing_phase)
		model.position.y = 0.13 + sin(enemy.wing_phase) * 0.073 + sin(enemy.flash * PI) * 0.13
		var arm: Node3D = enemy.art.arms[1]
		if enemy.windup > 0.0:
			enemy.windup = maxf(0.0, enemy.windup - delta)
			arm.rotation.x = -2.6
			if enemy.windup == 0.0:
				enemy.threat.hide()
				enemy.cooldown = 1.20 if enemy.boss else 0.93
				if distance < range_limit and forward.dot(enemy.heading) > (0.25 if enemy.boss else 0.59):
					take_damage(enemy.boss)
					if mode == Mode.MENU:
						return
			continue
		enemy.cooldown = maxf(0.0, enemy.cooldown - delta)
		if distance > 0.05:
			body.rotation.y = atan2(-forward.x, -forward.z)
		if distance < range_limit - 0.23 and enemy.cooldown == 0.0:
			enemy.heading = forward
			enemy.windup = 0.83 if enemy.boss else 0.59
			enemy.threat.show()
			continue
		var speed := 2.28 if enemy.boss else 2.40 + level * 0.014
		if distance < range_limit - 0.29:
			speed = 0.0
		body.velocity = forward * speed
		body.move_and_slide()
		enemy.walk += delta * 7.0
		walk_pose(enemy.art, enemy.walk, speed / 3.1)
		if enemy.cooldown > (1.01 if enemy.boss else 0.77):
			arm.rotation.x = 0.7

func take_damage(boss: bool) -> void:
	var raw := 32.0 + level * 0.65 if boss else 11.0 + level * 0.35
	health = maxi(0, health - roundi(raw * (1.0 - Progress.resistance(progress.rank))))
	damage_flash = 0.29
	if health == 0:
		show_menu("Tu es tombé au niveau %s. Tes points et ton évolution sont conservés." % level)

func update_hud() -> void:
	hud.points_label.text = "%s points" % progress.points
	hud.health_label.text = "Vie   %s / %s" % [health, Progress.max_health(progress.rank)]
	hud.health_bar.max_value = Progress.max_health(progress.rank)
	hud.health_bar.value = health
	hud.hit_tint.color = Color(0.75, 0.13, 0.10, damage_flash)
	hud.hint.text = "Échap · Pause"
	if mode == Mode.PODIUM:
		hud.level_label.text = "Podium des anges"
		hud.objective.text = "Avance jusqu’à la prochaine plaque rouge."
		hud.hint.text = "%s   ·   Échap : Menu" % status if not status.is_empty() else "Échap · Menu"
		if on_next_plate():
			var cost := Progress.price(progress.rank + 1)
			hud.hint.text = "E · Évoluer pour %s points" % cost if progress.points >= cost else "Il te manque %s points" % (cost - progress.points)
		return
	hud.level_label.text = "Niveau %02d / %02d" % [level, Progress.LAST_LEVEL]
	if Progress.is_boss(level):
		hud.level_label.text += "  ·  Boss"
	if mode == Mode.ENTRANCE:
		hud.objective.text = "%s · Franchis la grande porte." % gate.title
	elif mode == Mode.FIGHT:
		var remaining := enemies.size()
		hud.objective.text = "Élimine le dernier ange ennemi." if remaining == 1 else "Anges ennemis restants   %s" % remaining
	else:
		hud.objective.text = "Arène nettoyée. Franchis la porte ouverte."
		hud.hint.text = "%s   ·   Échap : Pause" % status

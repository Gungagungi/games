class_name WaveManager
extends Node
## Orchestration des vagues, reprise de la v2 : `5 + n*2` ennemis,
## `tier = floor((n-1)/2)`, trente vagues (`GameState.FINAL_WAVE`) et la 30
## conclut la partie. Les types sont tirés au sort parmi ceux débloqués à
## cette vague (`EnemyStats.available_types`).
##
## Vagues de boss (v2 : `BOSS_BY_WAVE`) : la 1 et toutes les cinq. Le boss y
## vient seul — ses invocations mises à part — et la vague ne se conclut que
## par sa défaite (`boss_defeated`) ou, pour le leurre de la vague 1, par sa
## réplique (`titan_decoy_defeated`) puis la fin des ennemis restants.
##
## Hors des vagues : le niveau spécial du Destructeur d'univers
## (`start_destroyer`) et l'entraînement contre le Cristal (`start_crystal`),
## où `GameState.special_level` coupe la conclusion de vague.

const SCRIPTS := {
	"zombie": preload("res://actors/enemies/zombie.gd"),
	"skeleton": preload("res://actors/enemies/skeleton.gd"),
	"risen": preload("res://actors/enemies/risen.gd"),
	"shade": preload("res://actors/enemies/shade.gd"),
	"flameling": preload("res://actors/enemies/flameling.gd"),
	"fire_skeleton": preload("res://actors/enemies/fire_skeleton.gd"),
}
const BOSS_BY_WAVE := {
	1: preload("res://actors/bosses/titan_decoy.gd"),
	5: preload("res://actors/bosses/giant_knight.gd"),
	10: preload("res://actors/bosses/sewer_monster.gd"),
	15: preload("res://actors/bosses/zombie_titan.gd"),
	20: preload("res://actors/bosses/galaxy_boss.gd"),
	25: preload("res://actors/bosses/destroyer_thrall.gd"),
	30: preload("res://actors/bosses/mutant_robot.gd"),
}
## Noms des boss de vague, pour la liste déroulante du titre (les mêmes que
## leur `display_name`).
const BOSS_NAMES := {
	1: "Titan de la Mort", 5: "Chevalier Géant", 10: "Monstre des Égouts",
	15: "Zombie Titan", 20: "Boss Galaxie", 25: "L'Esclave du Destructeur",
	30: "Robot géant mutant",
}
const DESTROYER := preload("res://actors/bosses/destroyer_boss.gd")
const CRYSTAL := preload("res://actors/bosses/crystal_boss.gd")
## Plafond d'ennemis vivants en même temps : au-delà, l'apparition attend.
## La v2 n'en avait pas, mais la 3D coûte plus cher par ennemi.
const MAX_ALIVE := 70
## Le boss arrive devant le mech, à cette distance (v2 : 140 px au-dessus,
## en haut de l'écran) : de quoi le voir entrer.
const BOSS_DISTANCE := 18.0

var world: Node3D
var mech: Mech
var camera: CameraRig
var remaining_to_spawn := 0
var spawn_cd := 0.0
var wave_active := false
## Boss en jeu, pour la barre de vie du HUD.
var boss: Boss = null
var _boss_alive := false
## Potion de soin de la vague en cours (voir `_drop_wave_potion`).
var _wave_potion: Pickup = null

func _ready() -> void:
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.titan_decoy_defeated.connect(_on_titan_decoy_defeated)

func start_wave(n: int) -> void:
	GameState.wave = n
	wave_active = true
	_boss_alive = false
	boss = null
	spawn_cd = 0.6
	AudioManager.sfx("wave_start", -4.0)
	EventBus.wave_started.emit(n)
	_drop_wave_potion()
	if GameState.is_boss_wave(n) and BOSS_BY_WAVE.has(n):
		remaining_to_spawn = 0
		_spawn_boss(BOSS_BY_WAVE[n])
		AudioManager.play_music("titan" if n == 1 or n == GameState.FINAL_WAVE else "boss")
	else:
		remaining_to_spawn = GameState.enemy_count(n)
		AudioManager.play_music("dungeon")

## Une potion de soin par vague, sur une case accessible du village entre 20
## et 46 m du mech, sans limite de durée et signalée par un drapeau. Si celle
## de la vague précédente n'a pas été ramassée, la nouvelle la remplace : il
## n'y en a jamais qu'une. Ajout absent de la v2.
func _drop_wave_potion() -> void:
	if is_instance_valid(_wave_potion):
		_wave_potion.queue_free()
	_wave_potion = null
	if mech == null or world == null or Village.current == null:
		return
	var at := Village.current.spawn_point(mech.flat(), null)
	var potion := Pickup.potion()
	potion.lifetime = 0.0
	potion.flagged = true
	potion.position = Vector3(at.x, 0.0, at.y)
	world.call_deferred("add_child", potion)
	_wave_potion = potion

## Niveau spécial : le Destructeur seul, sans renforts. La partie se termine
## par la gemme dorée qu'il lâche (écoutée par `main.gd`).
func start_destroyer(final_phase := false) -> DestroyerBoss:
	wave_active = true
	_boss_alive = false
	remaining_to_spawn = 0
	AudioManager.sfx("wave_start", -4.0)
	EventBus.wave_started.emit(GameState.wave)
	_spawn_boss(DESTROYER, final_phase)
	AudioManager.play_music("titan")
	return boss as DestroyerBoss

## Entraînement contre le Cristal : même cadre que le Destructeur ; la fin
## passe par `EventBus.crystal_destroyed` (écouté par `main.gd`).
func start_crystal() -> void:
	wave_active = true
	_boss_alive = false
	remaining_to_spawn = 0
	AudioManager.sfx("wave_start", -4.0)
	EventBus.wave_started.emit(GameState.wave)
	_spawn_boss(CRYSTAL)
	AudioManager.play_music("boss")

func stop() -> void:
	wave_active = false
	remaining_to_spawn = 0
	_boss_alive = false
	boss = null

func _process(delta: float) -> void:
	if not wave_active or not GameState.running or GameState.special_level:
		return
	if remaining_to_spawn > 0:
		spawn_cd -= delta
		if spawn_cd <= 0.0 and living() < MAX_ALIVE:
			spawn_cd = GameState.spawn_interval(GameState.wave)
			_spawn_regular()
			remaining_to_spawn -= 1
	elif not _boss_alive and living() == 0:
		wave_active = false
		EventBus.wave_cleared.emit(GameState.wave)

func living() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if (e as Enemy).alive:
			n += 1
	return n

func remaining() -> int:
	return living() + remaining_to_spawn

func _spawn_regular() -> void:
	var types := EnemyStats.available_types(GameState.wave)
	if types.is_empty():
		types = ["zombie"]
	var type: String = types[randi() % types.size()]
	var enemy: Enemy = SCRIPTS[type].new()
	enemy.configure(EnemyStats.scaled(type, GameState.tier()))
	enemy.mech = mech
	var at := Village.current.spawn_point(Vector2(mech.position.x, mech.position.z), camera)
	enemy.position = Vector3(at.x, 0.0, at.y)
	enemy.rotation.y = randf() * TAU
	world.add_child(enemy)

## Le boss entre devant le mech, dans l'axe de la caméra, borné à la carte :
## il traverse les ruines, peu importe où il tombe. Ajout différé, comme dans
## la v2 (sa naissance peut remonter de la mort d'un autre).
func _spawn_boss(script: Script, final_phase := false) -> void:
	var b: Boss = script.new()
	b.configure_boss(GameState.tier())
	# Raccourci « PHASE 5 » : après la configuration, avant l'entrée dans l'arbre.
	if final_phase and b is DestroyerBoss:
		(b as DestroyerBoss).skip_to_final_phase()
	b.mech = mech
	var fwd := camera.forward_flat() if camera != null else Vector3.FORWARD
	var at := mech.position + fwd * BOSS_DISTANCE
	var size := Village.current.world_size()
	var m := b.radius + 4.0
	at.x = clampf(at.x, m, size.x - m)
	at.z = clampf(at.z, m, size.y - m)
	b.position = Vector3(at.x, 0.0, at.z)
	b.rotation.y = atan2(at.x - mech.position.x, at.z - mech.position.z)
	world.call_deferred("add_child", b)
	boss = b
	_boss_alive = true
	AudioManager.sfx("boss_spawn")
	if GameState.smoke_test:
		print("[smoke] boss : %s (%d phase(s), %.0f PV)" % [b.display_name, b.phase_count(), b.hp])

func _on_boss_defeated() -> void:
	_boss_alive = false
	if GameState.special_level:
		wave_active = false
		return
	if wave_active and living() == 0:
		wave_active = false
		EventBus.wave_cleared.emit(GameState.wave)

## Le leurre meurt sans `boss_defeated` : la vague reste active, en pause le
## temps de la réplique, puis se conclut par la boucle de `_process`.
func _on_titan_decoy_defeated() -> void:
	_boss_alive = false
	EventBus.dialogue_requested.emit("Titan de la Mort",
		"Ha... tu crois m'avoir vaincu ? Je ne suis même pas le plus puissant d'entre eux.")

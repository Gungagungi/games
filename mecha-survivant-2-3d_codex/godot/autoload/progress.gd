extends Node
## Progression gardée d'une partie à l'autre, dans `user://progression.cfg`
## (IndexedDB sur le web) : les points de skin, le skin équipé, et le Cristal
## débloqué par la gemme dorée.
##
## Les points s'ajoutent en mémoire à chaque ennemi détruit et ne s'écrivent
## qu'aux moments calmes (`save()` : fin de vague, fin de partie, retour au
## titre, changement de skin, et toutes les `AUTOSAVE` secondes de jeu) —
## écrire dans IndexedDB à chaque mort de la horde coûterait cher.
##
## Le mode smoke n'écrit jamais : `check.sh` débloquerait sinon des skins sur
## le poste qui le lance.

signal skin_unlocked(index: int)

const PATH := "user://progression.cfg"
const AUTOSAVE := 20.0

var robot_unlocked := false
var feats := 0
var points := 0
var skin := 0
var crystal_unlocked := false
var _dirty := false
var _since_save := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		robot_unlocked = bool(cfg.get_value("eclipse", "robot", false))
		feats = int(cfg.get_value("eclipse", "feats", 0))
		points = maxi(0, int(cfg.get_value("progression", "points", 0)))
		crystal_unlocked = bool(cfg.get_value("progression", "cristal", false))
		skin = clampi(int(cfg.get_value("progression", "skin", 0)), 0, Skins.count() - 1)
		if not Skins.is_unlocked(skin, points):
			skin = 0

func _process(delta: float) -> void:
	if not _dirty:
		return
	_since_save += delta
	if _since_save >= AUTOSAVE:
		save()

func add_points(n: int) -> void:
	if n <= 0:
		return
	var before := Skins.unlocked_count(points)
	points += n
	_dirty = true
	for i in range(before, Skins.unlocked_count(points)):
		skin_unlocked.emit(i)

func equip(i: int) -> bool:
	if not Skins.is_unlocked(i, points):
		return false
	skin = i
	_dirty = true
	save()
	return true

func unlock_crystal() -> void:
	crystal_unlocked = true
	_dirty = true
	save()

func save() -> void:
	_since_save = 0.0
	if not _dirty or GameState.smoke_test:
		return
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value("eclipse", "robot", robot_unlocked)
	cfg.set_value("eclipse", "feats", feats)
	cfg.set_value("progression", "points", points)
	# `?skin=N` peut équiper un skin verrouillé pour une capture : jamais écrit.
	cfg.set_value("progression", "skin", skin if Skins.is_unlocked(skin, points) else 0)
	cfg.set_value("progression", "cristal", crystal_unlocked)
	var err := cfg.save(PATH)
	if err != OK:
		push_warning("progression non enregistrée (%s)" % error_string(err))
		return
	_dirty = false

func unlock_robot(feat := 0) -> void:
	robot_unlocked = true
	feats |= feat
	_dirty = true
	save()

extends RefCounted

const SAVE_PATH := "user://progression.cfg"
const LAST_LEVEL := 50
const BOSS_INTERVAL := 5

var points := 0
var rank := 0
var best_level := 0

static func is_boss(level: int) -> bool:
	return level % BOSS_INTERVAL == 0

static func reward(level: int) -> int:
	return 15 if is_boss(level) else 10

static func price(next_rank: int) -> int:
	return 20 + next_rank * (next_rank + 3) * 5

static func max_health(angel_rank: int) -> int:
	return 110 + angel_rank * 30

static func sword_damage(angel_rank: int) -> int:
	return 46 + angel_rank * 10

static func resistance(angel_rank: int) -> float:
	return 0.62 * float(angel_rank) / (float(angel_rank) + 10.0)

func load_save() -> void:
	var save := ConfigFile.new()
	if save.load(SAVE_PATH) == OK:
		points = maxi(0, int(save.get_value("angel", "points", 0)))
		rank = maxi(0, int(save.get_value("angel", "rank", 0)))
		best_level = clampi(int(save.get_value("angel", "best_level", 0)), 0, LAST_LEVEL)

func complete_level(level: int) -> void:
	points += reward(level)
	best_level = maxi(best_level, level)

func evolve() -> bool:
	var cost := price(rank + 1)
	if points < cost:
		return false
	points -= cost
	rank += 1
	return true

func save_progress() -> Error:
	var save := ConfigFile.new()
	save.set_value("angel", "points", points)
	save.set_value("angel", "rank", rank)
	save.set_value("angel", "best_level", best_level)
	var temporary := SAVE_PATH + ".tmp"
	var error := save.save(temporary)
	if error != OK:
		return error
	return DirAccess.rename_absolute(temporary, SAVE_PATH)

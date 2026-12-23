extends Node
## Progression persistante (or, épée, armure, Yeux corrompus et enchantements)
## et préférence son. Distincte de la v1 : `user://` est stocké en IndexedDB
## dans le navigateur, sans lien avec le localStorage de `hells-survivant/`.

const PATH := "user://save.cfg"

var checkpoint := {}
var gold := 0
var sword_tier := 0
var armor_tier := 0
## Yeux corrompus ramassés et pas encore dépensés à la forge.
var eyes := 0
## Équipement enchanté par un Œil corrompu : l'enchantement est lié à la pièce
## (épée ou armure), pas au niveau, et survit donc aux achats suivants.
var sword_corrupt := false
var armor_corrupt := false
var muted := false
## Classe de personnage choisie au menu (clé de `Data.HERO_CLASSES`).
var hero_class := "survivant"
## Classes débloquées (achetées une fois pour toutes au menu).
var owned_classes: Array[String] = ["survivant"]

func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	gold = int(cfg.get_value("save", "gold", 0))
	sword_tier = clampi(int(cfg.get_value("save", "sword_tier", 0)), 0, Data.SWORDS.size() - 1)
	armor_tier = clampi(int(cfg.get_value("save", "armor_tier", 0)), 0, Data.ARMORS.size() - 1)
	eyes = maxi(0, int(cfg.get_value("save", "eyes", 0)))
	sword_corrupt = bool(cfg.get_value("save", "sword_corrupt", false))
	armor_corrupt = bool(cfg.get_value("save", "armor_corrupt", false))
	muted = bool(cfg.get_value("save", "muted", false))
	for id: Variant in cfg.get_value("save", "owned_classes", []):
		if Data.HERO_CLASSES.has(String(id)) and not owned_classes.has(String(id)):
			owned_classes.append(String(id))
	var c := String(cfg.get_value("save", "hero_class", "survivant"))
	hero_class = c if owned_classes.has(c) else "survivant"

	var saved: Dictionary = cfg.get_value("save", "checkpoint", {})
	if Data.ELEMENTS.has(saved.get("element")) and Data.DIFFICULTIES.has(saved.get("difficulty")) \
			and owns_class(saved.get("hero", "")) and saved.get("wave", 0) > 0:
		checkpoint = saved

func save_wave() -> void:
	if Game.boss_rush or Game.smoke_test:
		return
	checkpoint = {"element": Game.element, "difficulty": Game.difficulty,
		"hero": hero_class, "wave": Game.wave, "queue": Game.boss_queue.duplicate(),
		"gold": Game.run_gold}
	write()

func write() -> void:
	if Game.smoke_test:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("save", "gold", gold)
	cfg.set_value("save", "sword_tier", sword_tier)
	cfg.set_value("save", "armor_tier", armor_tier)
	cfg.set_value("save", "eyes", eyes)
	cfg.set_value("save", "sword_corrupt", sword_corrupt)
	cfg.set_value("save", "armor_corrupt", armor_corrupt)
	cfg.set_value("save", "muted", muted)
	cfg.set_value("save", "hero_class", hero_class)
	cfg.set_value("save", "owned_classes", owned_classes)
	cfg.set_value("save", "checkpoint", checkpoint)
	cfg.save(PATH)

func sword() -> Dictionary:
	return Data.SWORDS[sword_tier]

func armor() -> Dictionary:
	return Data.ARMORS[armor_tier]

## Nom d'une pièce de la forge, suivi de « Corrompu » (accordé) si la pièce
## de ce type est enchantée.
func item_name(item: Dictionary, is_sword: bool) -> String:
	var corrupt := sword_corrupt if is_sword else armor_corrupt
	return "%s %s" % [item["name"], item["corrupt"]] if corrupt else String(item["name"])

## Vitesse de marche du héros : +25 % avec l'armure corrompue.
func speed_mult() -> float:
	return Data.CORRUPT_SPEED if armor_corrupt else 1.0

func owns_class(id: String) -> bool:
	return owned_classes.has(id)

## Débloque et choisit la classe si l'or suffit. Faux sinon, sans rien changer.
func buy_class(id: String) -> bool:
	var cost: int = Data.HERO_CLASSES[id]["cost"]
	if owns_class(id) or gold < cost:
		return false
	gold -= cost
	owned_classes.append(id)
	hero_class = id
	write()
	return true

func is_archer() -> bool:
	return hero_class == "archer"

func is_gladiator() -> bool:
	return hero_class == "gladiateur"

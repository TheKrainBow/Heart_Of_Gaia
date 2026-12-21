extends Node
## Global game state (autoload): the hero chosen on the start screen. The online
## session (rooms, players) is the Net autoload.

const HERO_SCENES := {
	"Gardien": "res://scenes/characters/gardien.tscn",
	"Archer": "res://scenes/characters/archer.tscn",
	"Barde": "res://scenes/characters/barde.tscn",
}
const DEFAULT_HERO := "Gardien"

var selected_hero: String = DEFAULT_HERO


func selected_hero_path() -> String:
	return HERO_SCENES.get(selected_hero, HERO_SCENES[DEFAULT_HERO])


## Leaves the online room, if any.
func leave_game() -> void:
	Net.leave()


## True when playing in an online room.
func in_session() -> bool:
	return Net.in_room()

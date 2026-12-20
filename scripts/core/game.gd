extends Node
## Global game state (autoload): the hero chosen on the start screen.

const HERO_SCENES := {
	"Gardien": "res://scenes/characters/gardien.tscn",
	"Archer": "res://scenes/characters/archer.tscn",
	"Tambour": "res://scenes/characters/tambour.tscn",
}
const DEFAULT_HERO := "Gardien"

var selected_hero: String = DEFAULT_HERO


func selected_hero_path() -> String:
	return HERO_SCENES.get(selected_hero, HERO_SCENES[DEFAULT_HERO])

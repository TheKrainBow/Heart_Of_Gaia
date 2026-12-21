extends Node3D
## A hero of a room, as the server knows it: a point that follows what the player sends, and
## what the knights ask of a hero (see knight.gd): is its shield up at a given time, and the
## blow it takes. Nothing of the hero itself is simulated here.

const GardienVisual := preload("res://scripts/characters/gardien_visual.gd")

## The player, and the arena (room_arena.gd) the hero fights in.
var peer_id := 0
var hero_name := ""
var arena: Node3D
## When the last parry of the player started (server time).
var parry_time := -10.0
## One way trip (s) of the player's packets, and the kindness it earns (Net.MAX_FORGIVENESS).
var lag := 0.0
var forgive := 0.0


## The knights ask the visual of the hero for its shield: here, the hero itself.
func hero() -> Node3D:
	return self


## True if the shield of a Gardien who started its parry at `parry_time` protects at `time`.
func guarding_at(time: float) -> bool:
	return (
		hero_name == "Gardien"
		and time >= parry_time + GardienVisual.PARRY_GUARD_FROM
		and time <= parry_time + GardienVisual.PARRY_GUARD_TO
	)


## True for the Gardien: the one who takes most of the aggro.
func is_gardien() -> bool:
	return hero_name == "Gardien"


## A knight strikes: the team loses a heart and the player's own game plays the blow.
func take_hit(from: Vector3) -> void:
	arena.lose_heart()
	var net: Node = get_node("/root/Net")
	net.send_hit(peer_id, from - arena.global_position)

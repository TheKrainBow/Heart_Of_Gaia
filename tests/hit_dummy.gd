extends Node3D
## Stand-in for the player in the knight tests: counts the hits it takes.

var hits: Array = [0]


func take_hit(_from: Vector3) -> void:
	hits[0] += 1

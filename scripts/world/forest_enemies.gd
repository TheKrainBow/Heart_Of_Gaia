extends Node3D
## The enemies of the forest beyond the village gate: possessed skeleton knights, each
## standing guard at its own post along the trail and in the clearing at its end.
## Only in the running game (the editor shows none).

const Knight := preload("res://scripts/enemies/knight.gd")
## Posts of the knights: x, z (m).
const POSTS: Array = [
	Vector2(4.0, -52.0),
	Vector2(-3.5, -62.0),
	Vector2(-5.0, -76.0),
	Vector2(6.0, -80.0),
	Vector2(0.5, -88.0),
]


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for i in POSTS.size():
		var post: Vector2 = POSTS[i]
		var knight := Knight.new()
		knight.name = "Knight_%d" % i
		knight.position = Vector3(post.x, 0.05, post.y)
		add_child(knight)


func knights() -> Array[Node]:
	return get_children()

extends Node3D
## The enemies of the forest beyond the village gate: possessed skeleton knights, each
## standing guard at its own post along the trail and in the clearing at its end. Purple
## ones strike once, the blue one twice, the gold one three times (see knight.gd).
## Only in the running game (the editor shows none).

const Knight := preload("res://scripts/enemies/knight.gd")
## Posts of the knights: x, z (m), and the kind (a key of Knight.KINDS).
const POSTS: Array = [
	[Vector2(4.0, -52.0), &"purple"],
	[Vector2(-3.5, -62.0), &"purple"],
	[Vector2(-5.0, -76.0), &"purple"],
	[Vector2(6.0, -80.0), &"purple"],
	[Vector2(0.5, -88.0), &"purple"],
	[Vector2(-8.0, -84.0), &"blue"],
	[Vector2(9.0, -87.0), &"gold"],
]


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for i in POSTS.size():
		var post: Vector2 = POSTS[i][0]
		var knight := Knight.new()
		knight.name = "Knight_%d" % i
		knight.variety = POSTS[i][1]
		knight.position = Vector3(post.x, 0.05, post.y)
		add_child(knight)


func knights() -> Array[Node]:
	return get_children()

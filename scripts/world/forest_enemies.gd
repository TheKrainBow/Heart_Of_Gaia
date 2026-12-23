extends Node3D
## The enemies of the forest beyond the village gate: possessed skeleton knights, each
## standing guard at its own post along the trail and in the clearing at its end. Purple
## ones strike once, the blue one twice, the gold one three times (see knight.gd).
## Only in the running game (the editor shows none).

const Knight := preload("res://scripts/enemies/knight.gd")
const KnightPuppet := preload("res://scripts/enemies/knight_puppet.gd")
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

## How the knights live here: alone in a local game (Knight.Role.LOCAL, which becomes a puppet
## of the server's knights in an online room), or as the server of a room (SERVER, with the
## node whose children are the heroes of the room, and how long a strike waits for a parry).
var role: int = Knight.Role.LOCAL
var heroes_root: Node
var hit_grace := 0.0


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	# Online, the knights are the server's: these only show them.
	var online := role == Knight.Role.LOCAL and Net.in_room()
	if online:
		Net.knights_received.connect(_on_knights)
	for i in POSTS.size():
		var post: Vector2 = POSTS[i][0]
		var knight: CharacterBody3D = (KnightPuppet if online else Knight).new()
		knight.role = Knight.Role.PUPPET if online else role
		if role == Knight.Role.SERVER:
			knight.heroes_root = heroes_root
			knight.hit_grace = hit_grace
		knight.name = "Knight_%d" % i
		knight.variety = POSTS[i][1]
		knight.position = Vector3(post.x, 0.05, post.y)
		add_child(knight)


## The snapshots of the server, in the order of the posts. Found by name: a dead knight is
## removed here after a while, which must not shift the others.
func _on_knights(snapshots: Array, _health: int) -> void:
	for i in snapshots.size():
		var knight := get_node_or_null("Knight_%d" % i)
		if knight != null and snapshots[i] is Array:
			knight.apply_snapshot(snapshots[i])


func knights() -> Array[Node]:
	return get_children()

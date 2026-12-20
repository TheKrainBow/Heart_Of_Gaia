extends SceneTree
## Headless checks for the hero scenes.
## Run with: godot --headless --path . -s res://tests/run_tests.gd
## Exit code 0 when every check passes, 1 otherwise.

const HEROES := {
	"Gardien": "res://scenes/characters/gardien.tscn",
	"Archer": "res://scenes/characters/archer.tscn",
	"Tambour": "res://scenes/characters/tambour.tscn",
}
const REQUIRED_ANIMATIONS: PackedStringArray = ["Idle", "Walk", "Action", "Hit"]
const LOOPING_ANIMATIONS: PackedStringArray = ["Idle", "Walk"]
const MIN_BONES := 19
const MAX_BONES := 20
const LOD_END_METRES: Array = [12.0, 35.0, 0.0]

var _failures := 0


func _initialize() -> void:
	for hero_name in HEROES:
		_check_hero(hero_name, HEROES[hero_name])
	await _check_play_scenes()
	if _failures == 0:
		print("ALL TESTS PASSED")
		quit(0)
	else:
		print("%d CHECK(S) FAILED" % _failures)
		quit(1)


## Start screen, playground and player: they load, and the player gets the chosen hero.
func _check_play_scenes() -> void:
	print("Play scenes")
	var menu := load("res://scenes/ui/main_menu.tscn") as PackedScene
	var menu_instance: Node = menu.instantiate() if menu != null else null
	_check(menu_instance != null, "main menu scene instantiates")
	if menu_instance != null:
		menu_instance.free()

	var game = root.get_node("Game")
	game.selected_hero = "Archer"
	var playground := load("res://scenes/world/playground.tscn") as PackedScene
	_check(playground != null, "playground scene loads")
	if playground == null:
		return
	var level := playground.instantiate()
	root.add_child(level)
	# Nodes added during _initialize only get _ready on the next frame.
	await process_frame
	var player := level.find_child("Player", true, false) as CharacterBody3D
	_check(player != null, "playground contains a Player")
	if player != null:
		var visual := player.find_child("Visual", true, false)
		var hero: Node = null
		if visual != null and visual.get_child_count() > 0:
			hero = visual.get_child(0)
		_check(hero != null and hero.name == "Archer", "player loads the chosen hero (Archer)")
		_check(
			hero != null and hero.find_child("AnimationPlayer", true, false) != null,
			"chosen hero has an AnimationPlayer"
		)
	root.remove_child(level)
	level.free()
	game.selected_hero = game.DEFAULT_HERO


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  OK    ", message)
	else:
		print("  FAIL  ", message)
		_failures += 1


func _check_hero(hero_name: String, path: String) -> void:
	print("Hero: ", hero_name)
	var packed := load(path) as PackedScene
	_check(packed != null, "scene loads (%s)" % path)
	if packed == null:
		return

	var instance := packed.instantiate()
	root.add_child(instance)
	_check(instance != null, "scene instantiates")

	var player := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_check(player != null, "AnimationPlayer present")
	if player != null:
		_check_animations(player)

	var skeleton := instance.find_child("Skeleton3D", true, false) as Skeleton3D
	_check(skeleton != null, "Skeleton3D present")
	if skeleton != null:
		var bones := skeleton.get_bone_count()
		_check(
			bones >= MIN_BONES and bones <= MAX_BONES,
			"bone count in [%d, %d] (found %d)" % [MIN_BONES, MAX_BONES, bones]
		)

	var meshes: Array[MeshInstance3D] = []
	_collect_lod_meshes(instance, meshes)
	for lod in range(LOD_END_METRES.size()):
		var tag := "_LOD%d_" % lod
		var count := 0
		for mesh in meshes:
			if String(mesh.name).contains(tag):
				count += 1
				_check(
					mesh.visibility_range_end == LOD_END_METRES[lod],
					"%s visibility_range_end is %s" % [mesh.name, LOD_END_METRES[lod]]
				)
		_check(count > 0, "LOD%d has meshes (found %d)" % [lod, count])

	root.remove_child(instance)
	instance.free()


func _check_animations(player: AnimationPlayer) -> void:
	for anim_name in REQUIRED_ANIMATIONS:
		_check(player.has_animation(anim_name), "animation exists: %s" % anim_name)
		if not player.has_animation(anim_name):
			continue
		var expected := (
			Animation.LOOP_LINEAR if anim_name in LOOPING_ANIMATIONS else Animation.LOOP_NONE
		)
		_check(
			player.get_animation(anim_name).loop_mode == expected,
			(
				"loop mode of %s is %s"
				% [anim_name, "linear" if expected == Animation.LOOP_LINEAR else "none"]
			)
		)


func _collect_lod_meshes(node: Node, into: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and String(node.name).contains("_LOD"):
		into.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_lod_meshes(child, into)

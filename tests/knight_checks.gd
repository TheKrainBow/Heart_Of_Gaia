extends RefCounted
## Checks of the knights (the enemies of the forest): attack pattern, turns, surround.
## Run from run_tests.gd on the village level.

var root: Node
## Callable(condition: bool, message: String), the check of the test run.
var check: Callable


func _init(tree_root: Node, check_function: Callable) -> void:
	root = tree_root
	check = check_function


func _check(condition: bool, message: String) -> void:
	check.call(condition, message)


## The knight's attack pattern: red pulse, strike on the next drum, verdict on a parry.
func check_all(level: Node) -> void:
	_check_knight_rhythm(level)
	_check_knight_patterns(level)
	check_stun(level)


## Purple strikes once, blue twice and gold three times, on sixteenths of the beat.
func _check_knight_patterns(level: Node) -> void:
	var beat: float = root.get_node("Conductor").beat_duration()
	var expected := {&"purple": [0.0], &"blue": [0.0, 0.5], &"gold": [0.0, 0.5, 0.75]}
	var seen := {}
	for knight in level.get_node("ForestEnemies").get_children():
		if not knight.is_in_group(&"enemy"):
			continue
		var kind: StringName = knight.variety
		if seen.has(kind):
			continue
		seen[kind] = true
		knight.set("_state", &"chase")
		knight._begin_windup()
		var hits: Array = knight.get("_hits")
		var offsets: Array = hits.map(func(time: float) -> float: return (time - hits[0]) / beat)
		var same: bool = offsets.size() == expected[kind].size()
		for i in offsets.size():
			same = same and is_equal_approx(offsets[i], expected[kind][i])
		_check(same, "the %s knight strikes %s beats after its first" % [kind, expected[kind]])
		knight.set("_state", &"guard")
	_check(seen.size() == 3, "the forest has purple, blue and gold knights")


func _check_knight_rhythm(level: Node) -> void:
	var knight_script := load("res://scripts/enemies/knight.gd")
	_check(
		knight_script.verdict(-0.4) == &"early",
		"a parry planted 0.4 s before the strike is too early"
	)
	_check(
		knight_script.verdict(-0.05) == &"perfect",
		"a parry planted just before the strike is perfect"
	)
	_check(knight_script.verdict(0.0) == &"perfect", "a parry planted on the strike is perfect")
	_check(
		knight_script.verdict(0.2) == &"late", "a parry planted 0.2 s after the strike is too late"
	)
	var knight: Node = level.get_node("ForestEnemies").get_child(0)
	_check_knight_swing_speed(knight)
	_check_knight_surround(level)
	_check_knight_turns(knight, level.get_node("ForestEnemies").get_child(1))
	knight.set("_state", &"chase")
	knight._begin_windup()
	var beat: float = root.get_node("Conductor").beat_duration()
	_check(
		is_equal_approx(knight.strike_time() - knight.get("_warn_time"), beat),
		"the strike falls one drum after the red pulse"
	)
	_check(knight.get("_warn_time") >= knight.now(), "the red pulse waits for the next drum")
	_check(knight._red_pulse(0.05) > 0.99, "the red pulse is full right after its drum")
	_check(knight._red_pulse(-0.1) == 0.0, "no red pulse before its drum")
	# A parry planted right on the strike is perfect; the popup says so.
	knight.set("_clock", knight.strike_time() - 0.07)
	knight.set("_state", &"attack")
	knight.judge_parry()
	var shown := root.find_child("JudgementPopup", true, false)
	_check(shown != null and shown.text() == "Parfait!", "a well-timed parry shows Parfait!")
	knight.set("_judged", false)
	knight.set("_clock", knight.strike_time() - 0.6)
	knight.judge_parry()
	_check(shown.text() == "Trop tôt!", "a parry far before the strike shows Trop tôt!")
	knight.set("_judged", false)
	knight.set("_clock", knight.strike_time() + 0.2)
	knight.judge_parry()
	_check(shown.text() == "Trop tard!", "a parry after the strike shows Trop tard!")


## A swing never inherits the speed of the run before it.
func _check_knight_swing_speed(knight: Node) -> void:
	var anim := knight.find_child("AnimationPlayer", true, false) as AnimationPlayer
	knight._play(&"Walk", 3.0)
	knight._play(&"Attack", 1.0, true)
	_check(is_equal_approx(anim.speed_scale, 1.0), "the swing plays at normal speed after a run")


## Knights take turns: never two attacks at once, one drum between two strikes.
func _check_knight_turns(first: Node, second: Node) -> void:
	first.set("_state", &"chase")
	second.set("_state", &"chase")
	first.set("_struck", false)
	first._begin_windup()
	_check(first.is_attacking(), "a knight that warns is attacking")
	_check(second._others_busy(), "another knight waits while one prepares its strike")
	first.set("_struck", true)
	_check(not second._others_busy(), "the next knight may warn once the sword has fallen")
	second._begin_windup()
	var beat: float = root.get_node("Conductor").beat_duration()
	_check(
		second.get("_warn_time") >= first.strike_time() + beat - 0.001,
		"the next knight warns one drum after the strike"
	)
	_check(first._drum != null, "a knight carries its drum")


## Knights around a hero: four fight (one strikes in turn), the others circle; a strike
## that is not blocked hits the hero.
func _check_knight_surround(level: Node) -> void:
	var guards := level.get_node("ForestEnemies").get_children()
	var hero := Node3D.new()
	hero.add_to_group(&"player")
	var hits := [0]
	hero.set_script(load("res://tests/hit_dummy.gd"))
	hero.hits = hits
	root.add_child(hero)
	hero.global_position = Vector3(0.0, 0.0, -30.0)
	for i in guards.size():
		var guard := guards[i] as Node3D
		guard.set("_state", &"chase")
		guard.set("_strike_time", -10.0)
		guard.global_position = (
			hero.global_position + Vector3(2.0 + i, 0.0, 0.0).rotated(Vector3.UP, i * 1.2)
		)
	var roles := {&"striker": 0, &"fighter": 0, &"circle": 0}
	for guard in guards:
		roles[guard._role(hero)] += 1
	_check(roles[&"striker"] == 1, "exactly one knight is up to strike (%d)" % roles[&"striker"])
	var close: int = roles[&"striker"] + roles[&"fighter"]
	_check(close == 4, "four knights stay in fight mode close to the hero (%d)" % close)
	_check(roles[&"circle"] == guards.size() - 4, "the others circle (%d)" % roles[&"circle"])
	var circler: Node3D = null
	for guard in guards:
		if guard._role(hero) == &"circle":
			circler = guard
	if circler != null:
		circler.global_position = hero.global_position + Vector3(3.6, 0.0, 0.0)
		var velocity: Vector3 = circler._orbit(hero, 3.6, 1.7)
		_check(absf(velocity.z) > 0.5, "a knight at the circle radius moves around the hero")
	# A strike that falls on a hero without shield hits it.
	var knight: Node3D = guards[0]
	knight.global_position = hero.global_position + Vector3(1.5, 0.0, 0.0)
	knight.set("_blocked", false)
	knight._land_strike()
	_check(hits[0] == 1, "an unblocked strike hits the hero")
	knight.set("_blocked", true)
	knight._land_strike()
	_check(hits[0] == 1, "a blocked strike does not hit the hero")
	hero.queue_free()
	for guard in guards:
		guard.set("_state", &"guard")


## A knight whose whole series was parried is stunned for two sixteenths of a beat.
func check_stun(level: Node) -> void:
	var knight: Node = level.get_node("ForestEnemies").get_child(0)
	var beat: float = root.get_node("Conductor").beat_duration()
	knight.set("_clock", 100.0)
	knight._stun()
	_check(knight.state() == &"stun", "a parried knight is stunned")
	_check(
		is_equal_approx(knight.get("_stun_until") - 100.0, beat / 2.0),
		"the stun lasts two sixteenths of a beat"
	)
	_check(not knight.is_attacking(), "a stunned knight is not attacking")
	knight.set("_clock", 100.0 + beat / 2.0 + 0.01)
	knight._update_attack()
	_check(knight.state() == &"chase", "the knight recovers after the stun")
	knight.set("_state", &"guard")

extends RefCounted

const KNIGHT := preload("res://scripts/enemies/knight.gd")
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
	check_aim(level)
	check_hit_points(level)
	check_no_freeze(level)
	check_small_rocks(level)
	check_spacing(level)
	check_gold_realigned(level)
	check_series_parries(level)


## Purple strikes once, blue twice and gold three times, on sixteenths of the beat.
func _check_knight_patterns(level: Node) -> void:
	var beat: float = root.get_node("Conductor").beat_duration()
	var expected := {&"purple": [0.0], &"blue": [0.0, 0.5], &"gold": [0.0, 0.5, 0.75]}
	var expected_pulses := {&"purple": [0.0], &"blue": [0.0, 0.5], &"gold": [0.0, 0.5, 0.75]}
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
		var pulses: Array = knight.get("_pulses")
		var pulse_offsets: Array = pulses.map(
			func(time: float) -> float: return (time - knight.get("_warn_time")) / beat
		)
		var pulses_ok: bool = pulse_offsets.size() == expected_pulses[kind].size()
		for i in pulse_offsets.size():
			pulses_ok = pulses_ok and is_equal_approx(pulse_offsets[i], expected_pulses[kind][i])
		_check(pulses_ok, "the %s knight pulses red at %s beats" % [kind, expected_pulses[kind]])
		for i in offsets.size():
			same = same and is_equal_approx(offsets[i], expected[kind][i])
		_check(same, "the %s knight strikes %s beats after its first" % [kind, expected[kind]])
		knight.set("_state", &"guard")
	_check(seen.size() == 3, "the forest has purple, blue and gold knights")


func _check_knight_rhythm(level: Node) -> void:
	var knight_script := KNIGHT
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
	knight.set("_judged_hits", [false])
	knight.set("_blocked_hits", [false])
	knight.set("_clock", knight.strike_time() - 0.07)
	knight.set("_state", &"attack")
	knight.judge_parry()
	var shown := root.find_child("JudgementPopup", true, false)
	_check(shown != null and shown.text() == "Parfait!", "a well-timed parry shows Parfait!")
	knight.set("_judged_hits", [false])
	knight.set("_clock", knight.strike_time() - 0.6)
	knight.judge_parry()
	_check(shown.text() == "Trop tôt!", "a parry far before the strike shows Trop tôt!")
	knight.set("_judged_hits", [false])
	knight.set("_clock", knight.strike_time() + 0.2)
	knight.judge_parry()
	_check(shown.text() == "Trop tard!", "a parry after the strike shows Trop tard!")


## A swing never inherits the speed of the run before it.
func _check_knight_swing_speed(knight: Node) -> void:
	var anim := knight.find_child("AnimationPlayer", true, false) as AnimationPlayer
	knight._play(&"Walk", 3.0)
	knight._play(&"Attack", 1.0, true)
	_check(is_equal_approx(anim.speed_scale, 1.0), "the swing plays at normal speed after a run")


## Knights alternate: one pulses while another strikes, but two strikes never meet.
func _check_knight_turns(first: Node, second: Node) -> void:
	first.set("_state", &"chase")
	second.set("_state", &"chase")
	first.set("_next_warn", 0.0)
	second.set("_next_warn", 0.0)
	first.set("_clock", 100.0)
	second.set("_clock", 100.0)
	first.set("_struck", false)
	first._begin_windup()
	_check(first.is_attacking(), "a knight that warns is attacking")
	var beat: float = root.get_node("Conductor").beat_duration()
	_check(
		not second._may_call(), "a knight cannot call an attack whose strike would meet another one"
	)
	second.set("_clock", first.get("_warn_time") + beat * 0.5)
	_check(second._may_call(), "but it can call it once its strike falls on another drum")
	second._begin_windup()
	_check(
		second.get("_warn_time") <= first.end_time() + 0.001,
		"it pulses while the other knight strikes"
	)
	_check(
		second.strike_time() >= first.end_time() + beat / 4.0 - 0.001,
		"and its strike comes after the other one"
	)
	_check(
		(
			is_equal_approx(fposmod(second.get("_warn_time"), beat), 0.0)
			or is_equal_approx(fposmod(second.get("_warn_time"), beat), beat)
		),
		"every pattern starts on a drum"
	)
	first.set("_state", &"guard")
	second.set("_state", &"guard")
	first.set("_struck", true)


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
		guard.set("_target", null)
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


## Every strike of a series has its own parry; a perfect parry frees the Gardien at once.
func check_series_parries(level: Node) -> void:
	var gold: Node = null
	for child in level.get_node("ForestEnemies").get_children():
		if child.is_in_group(&"enemy") and child.variety == &"gold":
			gold = child
	gold.set("_state", &"chase")
	gold._begin_windup()
	var hits: Array = gold.get("_hits")
	# A parry planted on the second strike judges the second one, not the first.
	gold.set("_clock", hits[1] - 0.07)
	gold.set("_state", &"attack")
	gold.judge_parry()
	_check(
		gold.get("_judged_hits") == [false, true, false] and gold.get("_blocked_hits")[1],
		"a parry planted on the second strike blocks the second strike"
	)
	gold.set("_clock", hits[2] - 0.07)
	gold.judge_parry()
	_check(gold.get("_blocked_hits") == [false, true, true], "and another one blocks the third")
	gold.set("_state", &"guard")
	var packed := load("res://scenes/characters/gardien.tscn") as PackedScene
	var hero := packed.instantiate()
	root.add_child(hero)
	hero.primary_action()
	_check(hero.is_parrying(), "the Gardien parries")
	hero.reset_parry()
	_check(not hero.is_parrying(), "a perfect parry frees the shield at once")
	hero.primary_action()
	_check(hero.is_parrying(), "and the Gardien parries again right away")
	hero.queue_free()


## After a gold series (which ends between two drums) the next one still starts on a drum.
func check_gold_realigned(level: Node) -> void:
	var beat: float = root.get_node("Conductor").beat_duration()
	for child in level.get_node("ForestEnemies").get_children():
		if not child.is_in_group(&"enemy") or child.variety != &"gold":
			continue
		child.set("_state", &"chase")
		child.set("_clock", 200.0)
		child._begin_windup()
		child.set("_clock", child.end_time() + 0.1)
		child.set("_next_warn", child.end_time() + 2.0 * beat)
		child.set("_state", &"chase")
		child._begin_windup()
		var warn: float = child.get("_warn_time")
		var off: float = absf(warn / beat - roundf(warn / beat))
		_check(off < 0.001, "the next gold series starts on a drum (%.3f beats off)" % off)
		child.set("_state", &"guard")


## Knights collide with each other, and fighters spread around the hero instead of piling up.
func check_spacing(level: Node) -> void:
	var guards: Array = []
	for child in level.get_node("ForestEnemies").get_children():
		if child.is_in_group(&"enemy"):
			guards.append(child)
	_check(guards[0].collision_mask & 2 != 0, "knights collide with each other")
	var hero := Node3D.new()
	hero.add_to_group(&"player")
	root.add_child(hero)
	hero.global_position = Vector3(0.0, 0.0, -30.0)
	for i in 4:
		guards[i].set("_state", &"chase")
		guards[i].set("_target", null)
		guards[i].set("_strike_time", -10.0)
		guards[i].global_position = hero.global_position + Vector3(3.2, 0.0, 0.3 * i)
	var first: Vector3 = guards[0]._slot_velocity(hero).normalized()
	var last: Vector3 = guards[3]._slot_velocity(hero).normalized()
	_check(first.dot(last) < 0.5, "knights bunched on one side move apart toward other sides")
	_check(guards[0].FIGHT_RADIUS >= 3.0, "fighters keep room around the hero")
	hero.queue_free()
	for guard in guards:
		guard.set("_state", &"guard")


## Small rocks and stumps of the forest have no collision: nothing to get stuck on.
func check_small_rocks(level: Node) -> void:
	var props := level.get_node("ForestScatter/Generated/Props")
	var small := 0
	var solid := 0
	for prop in props.get_children():
		var path: String = prop.scene_file_path
		if path.ends_with("Rocher_M.glb") or path.ends_with("Souche_Petite.glb"):
			small += 1
			solid += prop.find_children("*", "CollisionObject3D", true, false).size()
	_check(small > 0, "the forest has small rocks and stumps (%d)" % small)
	_check(solid == 0, "small rocks and stumps have no collision (%d solid)" % solid)


## A gold knight never stays frozen in its attack, and nobody waits for a knight that cannot strike.
func check_no_freeze(level: Node) -> void:
	var beat: float = root.get_node("Conductor").beat_duration()
	var gold: Node = null
	for child in level.get_node("ForestEnemies").get_children():
		if child.is_in_group(&"enemy") and child.variety == &"gold":
			gold = child
	gold.set("_state", &"chase")
	gold.set("_next_warn", 0.0)
	gold.set("_clock", 300.0)
	gold._begin_windup()
	# Run the whole series on the clock, with no animation signal at all.
	var time: float = gold.get("_warn_time")
	var end: float = gold.end_time() + 1.0
	while time < end:
		time += 0.02
		gold.set("_clock", time)
		gold._update_attack()
	_check(gold.state() == &"chase", "a gold knight ends its attack by itself (%s)" % gold.state())
	_check(not gold.is_attacking(), "and is no longer counted as attacking")
	# A hero out of reach of the knight whose turn it is: another knight takes the turn.
	var hero := Node3D.new()
	hero.add_to_group(&"player")
	root.add_child(hero)
	hero.global_position = Vector3(0.0, 0.0, -30.0)
	var guards: Array = []
	for child in level.get_node("ForestEnemies").get_children():
		if child.is_in_group(&"enemy"):
			guards.append(child)
	for i in 3:
		guards[i].set("_state", &"chase")
		guards[i].set("_target", null)
		guards[i].set("_strike_time", -10.0 + i)
		guards[i].set("_next_warn", 0.0)
		guards[i].set("_clock", 400.0 + beat)
	guards[0].global_position = hero.global_position + Vector3(9.0, 0.0, 0.0)
	guards[1].global_position = hero.global_position + Vector3(3.0, 0.0, 0.0)
	guards[2].global_position = hero.global_position + Vector3(-3.0, 0.0, 0.0)
	var striker: Node = guards[0]._striker(hero)
	_check(striker == guards[1] or striker == guards[0], "a knight has the turn")
	_check(
		guards[1]._wants_to_call(hero, &"fighter"),
		"a close knight calls when the one with the turn is out of reach"
	)
	hero.queue_free()
	for guard in guards:
		guard.set("_state", &"guard")


## Enemies have 3 life points; an arrow shot during the stun costs one, and none left kills.
func check_hit_points(level: Node) -> void:
	var parent := level.get_node("ForestEnemies")
	var knight: Node = KNIGHT.new()
	parent.add_child(knight)
	_check(knight.hp == 3, "a knight starts with 3 life points")
	_check(knight._hearts.size() == 3, "three hearts show above its head")
	knight.set("_clock", 500.0)
	knight.shot_fired()
	_check(knight.hp == 3, "an arrow shot while the knight is not stunned costs nothing")
	knight._stun()
	knight.set("_clock", 500.1)
	knight.shot_fired()
	_check(knight.hp == 2, "an arrow shot during the stun costs one life point")
	knight.shot_fired()
	_check(knight.hp == 2, "only one per stun")
	knight.set("_clock", 500.0 + knight.get("_stun_until") - 500.0 + 0.5)
	knight._stun()
	knight.set("_clock", knight.get("_stun_until") + 0.3)
	knight.shot_fired()
	_check(knight.hp == 2, "a shot after the stun is too late")
	knight.set("_clock", 600.0)
	knight._stun()
	knight.shot_fired()
	knight.set("_clock", 700.0)
	knight._stun()
	knight.shot_fired()
	_check(knight.hp == 0 and knight.state() == &"dead", "no life point left: the knight dies")
	_check(not knight.is_in_group(&"enemy"), "a dead knight is no longer an enemy")
	knight.free()


## The shot must be aimed at the knight: the one closest to the line of the shot takes it.
func check_aim(level: Node) -> void:
	var parent := level.get_node("ForestEnemies")
	var near: Node = KNIGHT.new()
	var far: Node = KNIGHT.new()
	parent.add_child(near)
	parent.add_child(far)
	near.global_position = Vector3(0.0, 0.0, -20.0)
	far.global_position = Vector3(0.4, 0.0, -26.0)
	for knight in [near, far]:
		knight.set("_clock", 900.0)
		knight._stun()
		knight.set("_clock", 900.1)
	var origin := Vector3(0.0, 1.6, -14.0)
	# Aimed at the far one, a little to the side: it takes the shot, the near one does not.
	near.shot_at(
		origin, Vector3(0.4, 0.0, -6.0) - Vector3(0.0, 0.4, 0.0) * 0.0 + Vector3(0.0, -0.4, 0.0)
	)
	far.shot_at(origin, Vector3(0.4, -0.4, -12.0))
	_check(
		far.hp == 2 and near.hp == 3,
		"the shot hits the knight it is aimed at (%d, %d)" % [far.hp, near.hp]
	)
	near.shot_at(origin, Vector3(8.0, 0.0, -6.0))
	_check(near.hp == 3, "a shot aimed far from a knight costs it nothing")
	near.shot_at(origin, Vector3(0.0, -0.3, 6.0))
	_check(near.hp == 3, "a shot aimed the other way costs it nothing")
	near.shot_at(origin, Vector3(0.0, -0.2, -6.0))
	_check(near.hp == 2, "a shot aimed at the near knight takes its life point")
	near.free()
	far.free()

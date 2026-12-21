extends RefCounted
## Recorded sound effects (assets/audio/*.mp3). They replace the synthesised sound
## of the same name in SoundBank; a sound without a file keeps the synthesised one.
## Every file starts with a silence (encoder delay, a quiet lead-in), so each entry
## has a `start`: the player begins there, which makes the sound immediate.
## `gain_db` levels the files (peak at -3 dBFS, capped at +12 dB).
## Both numbers come from scripts/tools/measure_audio.py: re-run it after changing
## a file, and copy the new values here.

const DIRECTORY := "res://assets/audio/"
## The fire's crackling: a long ambience, 140 s, quiet and steady (about -55 dB), with
## a fade in at the start and a fade out at the end. The loop plays LOOP_START to
## LOOP_END, between the two fades.
const CAMPFIRE := DIRECTORY + "campfire.mp3"
const CAMPFIRE_LOOP_START := 4.0
const CAMPFIRE_LOOP_END := 136.5

## Sound name -> variants [file name, start (s), gain (dB)]; one is picked at random.
const FILES := {
	&"step": [["walking_grass", 0.106, 5.5]],
	&"jump": [["jump", 0.041, 12.0]],
	# Same sound as the jump until the double jump has its own.
	&"air_jump": [["jump", 0.041, 12.0]],
	&"land": [["landing_grass", 0.098, 6.9]],
	&"bow": [["bow_release", 0.165, -2.7]],
	&"arrow_impact": [["arrow_impact", 0.120, -3.0]],
	&"nock": [["bow_loading", 0.126, 12.0]],
	&"block": [["block", 0.715, -6.0]],
	&"drum_hit": [["drum_hit", 0.011, -3.0]],
	# The last parry of a series of strikes, all perfect: a ringing clash.
	&"parry_final": [["sword-parry", 0.029, -5.0]],
}


## Sound name -> Array of {"stream": AudioStream, "start": float, "gain_db": float}.
## A file that cannot be loaded is left out (the caller falls back on the bank).
static func load_all() -> Dictionary:
	var sounds := {}
	for sound: StringName in FILES:
		var variants: Array = []
		for entry: Array in FILES[sound]:
			var stream := load(DIRECTORY + "%s.mp3" % entry[0]) as AudioStream
			if stream == null:
				push_warning("audio: cannot load %s" % entry[0])
				continue
			variants.append({"stream": stream, "start": entry[1], "gain_db": entry[2]})
		if not variants.is_empty():
			sounds[sound] = variants
	return sounds

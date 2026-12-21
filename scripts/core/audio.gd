extends Node
## Sound effects (autoload). Plays the recorded sounds of SoundFiles, or the
## synthesised ones of SoundBank for the names without a file, through a small pool
## of players on the "Effets" bus. Keeps playing while the game is paused, so the
## pause menu can preview the volume sliders.

const SoundBank := preload("res://scripts/audio/sound_bank.gd")
const SoundFiles := preload("res://scripts/audio/sound_files.gd")
const POOL_SIZE := 12

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Name -> variants {"stream", "start", "gain_db"}: the files first, the bank for the rest.
	var bank := SoundBank.build_all()
	for sound: StringName in bank:
		var variants: Array = []
		for stream: AudioStream in bank[sound]:
			variants.append({"stream": stream, "start": 0.0, "gain_db": 0.0})
		_sounds[sound] = variants
	_sounds.merge(SoundFiles.load_all(), true)
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


## Lets go of the streams that are still playing, so that quitting leaks nothing.
func _exit_tree() -> void:
	for player in _players:
		player.stop()
		player.stream = null


## Plays a sound by name. pitch_jitter randomises the pitch by that fraction so
## repeated sounds (footsteps) do not sound mechanical.
func play(
	sound: StringName,
	volume_db: float = 0.0,
	pitch_jitter: float = 0.06,
	bus: StringName = SoundBank.BUS_SFX
) -> void:
	var variants: Array = _sounds.get(sound, [])
	if variants.is_empty():
		push_warning("audio: unknown sound %s" % sound)
		return
	var player := _free_player()
	var variant: Dictionary = variants.pick_random()
	player.stream = variant["stream"]
	player.volume_db = volume_db + variant["gain_db"]
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.bus = bus
	player.play(variant["start"])


## Plays a sound at a place in the world (it fades with distance), on the "Effets" bus.
func play_at(
	sound: StringName, position: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.06
) -> void:
	var variants: Array = _sounds.get(sound, [])
	if variants.is_empty():
		push_warning("audio: unknown sound %s" % sound)
		return
	var variant: Dictionary = variants.pick_random()
	var player := AudioStreamPlayer3D.new()
	player.stream = variant["stream"]
	player.volume_db = volume_db + variant["gain_db"]
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.bus = SoundBank.BUS_SFX
	player.unit_size = 6.0
	player.max_distance = 60.0
	add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free)
	player.play(variant["start"])


func _free_player() -> AudioStreamPlayer:
	for player in _players:
		if not player.playing:
			return player
	# All busy: take the one that has been playing the longest.
	var oldest: AudioStreamPlayer = _players.pop_front()
	_players.append(oldest)
	return oldest

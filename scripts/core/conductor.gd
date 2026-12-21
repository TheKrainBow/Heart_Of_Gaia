extends Node
## Musical clock (autoload). Plays a silent drum at 65 BPM (the enemies make the sound) and
## tells where the beat is. The clock reads the audio playback position, never
## frame counts: the drum loop is exactly one beat long, so the position inside
## the loop plus the number of loops is the position in the song.

## Emitted at each beat (the start of a drum loop); index counts from 0.
signal beat(index: int)

const BPM := 65.0
## The Conductor drum is silent: the enemies are what drums (3D, on every beat), so that
## the drum tells where they are. The player still follows its position as the clock.
const DRUM_DB := -80.0
const SoundBank := preload("res://scripts/audio/sound_bank.gd")

var _player: AudioStreamPlayer
var _loops := 0
var _last_position := 0.0


func _process(_delta: float) -> void:
	if not is_running():
		return
	var position := _player.get_playback_position()
	if position < _last_position - 0.1:
		_loops += 1
		beat.emit(_loops)
	_last_position = position


## Starts the drum from the first beat (no effect if it already plays).
func start() -> void:
	if is_running():
		return
	if _player == null:
		_player = AudioStreamPlayer.new()
		_player.stream = SoundBank.drum_loop()
		_player.bus = SoundBank.BUS_AMBIENCE
		_player.volume_db = DRUM_DB
		add_child(_player)
	_loops = 0
	_last_position = 0.0
	_player.play()
	beat.emit(0)


func stop() -> void:
	if _player != null:
		_player.stop()


func is_running() -> bool:
	return _player != null and _player.playing


## Seconds between two beats.
static func beat_duration() -> float:
	return 60.0 / BPM


## Position in the song in beats (fractional), compensated for the audio buffer
## and output latency. 0 when the drum is not running.
func beat_position() -> float:
	if not is_running():
		return 0.0
	var seconds := _player.get_playback_position()
	seconds += AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	return _loops + maxf(seconds, 0.0) / beat_duration()

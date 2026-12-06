class_name Sound
extends Node
## Sound effects and music. Effects go on the "Sfx" bus and music on the
## "Music" bus, so the settings can set their volume apart. The sounds are
## made by tools/make_audio.py into audio/*.wav.
##
## Call the static functions from anywhere; they do nothing until the game
## has added a Sound node (so tests run silent).

const EFFECTS := ["jump", "slide", "coin", "treasure", "hit", "troll", "crash", "gate",
	"count", "go", "click", "warning"]
const SONGS := ["run", "village"]
const FADE := 0.8 ## s to cross over between songs
const VOICES := 8

static var _i: Sound

var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _songs := {} ## name: AudioStreamPlayer
var _song := ""


static func ensure_buses() -> void:
	for bus: String in ["Music", "Sfx"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, "Master")


static func play(effect: String, pitch := 1.0) -> void:
	if _i != null:
		_i._play(effect, pitch)


## Crosses over to another song ("" for silence).
static func music(song: String) -> void:
	if _i != null:
		_i._music(song)


func _ready() -> void:
	ensure_buses()
	_i = self
	for name: String in EFFECTS:
		var path := "res://audio/%s.wav" % name
		if ResourceLoader.exists(path):
			_streams[name] = load(path)
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = "Sfx"
		add_child(voice)
		_voices.append(voice)
	for name: String in SONGS:
		var path := "res://audio/music_%s.wav" % name
		if not ResourceLoader.exists(path):
			continue
		# Looping is set in the .import file (loop_mode 2, forward).
		var stream: AudioStream = load(path)
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.bus = "Music"
		player.volume_db = -80.0
		add_child(player)
		_songs[name] = player


func _exit_tree() -> void:
	if _i == self:
		_i = null


func _play(effect: String, pitch: float) -> void:
	if not _streams.has(effect):
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = _streams[effect]
	voice.pitch_scale = pitch
	voice.play()


func _music(song: String) -> void:
	if song == _song:
		return
	_song = song
	for name: String in _songs:
		var player: AudioStreamPlayer = _songs[name]
		if name == song:
			if not player.playing:
				player.play()
			create_tween().tween_property(player, "volume_db", 0.0, FADE).from(-40.0)
		elif player.playing:
			var tween := create_tween()
			tween.tween_property(player, "volume_db", -80.0, FADE)
			tween.tween_callback(player.stop)

extends Node
# Background music and sound effects. Autoloaded as `Audio` so the music keeps
# playing when a round restarts and the arena scene reloads.

const TITLE_MUSIC = preload("res://assets/audio/bgm_arcade.wav")
# Rounds take turns through these, in order.
const FIGHT_MUSIC = [
	preload("res://assets/audio/bgm_fight_1.wav"),
	preload("res://assets/audio/bgm_fight_2.wav"),
	preload("res://assets/audio/bgm_fight_3.wav"),
]
const VICTORY_MUSIC = preload("res://assets/audio/victory.wav")
const SOUNDS = {
	"hit": preload("res://assets/audio/hit.wav"),
	"block": preload("res://assets/audio/block.wav"),
	"guard_break": preload("res://assets/audio/guard_break.wav"),
	"dodge": preload("res://assets/audio/dodge.wav"),
}
const MUSIC_VOLUME_DB = -9.0
const SFX_VOLUME_DB = -2.0
const SFX_VOICES = 8

var music_player = AudioStreamPlayer.new()
var sfx_players = []
var next_voice = 0
var next_fight_track = 0

func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	music_player.volume_db = MUSIC_VOLUME_DB
	add_child(music_player)
	for _i in range(SFX_VOICES):
		var player = AudioStreamPlayer.new()
		player.volume_db = SFX_VOLUME_DB
		add_child(player)
		sfx_players.append(player)

func play_title_music() -> void:
	_play_music(TITLE_MUSIC)

# Called at the start of every round: the next track, from its beginning.
func play_fight_music() -> void:
	_play_music(FIGHT_MUSIC[next_fight_track])
	next_fight_track = (next_fight_track + 1) % FIGHT_MUSIC.size()

# Plays once, replacing the fight music.
func play_victory_music() -> void:
	music_player.stop()
	music_player.stream = VICTORY_MUSIC
	music_player.play()

func _play_music(source: AudioStreamSample) -> void:
	var music = source.duplicate()
	music.loop_mode = AudioStreamSample.LOOP_FORWARD
	music.loop_begin = 0
	music.loop_end = int(music.get_length() * music.mix_rate)
	music_player.stop()
	music_player.stream = music
	music_player.play()

func play_sfx(sound: String) -> void:
	if not SOUNDS.has(sound):
		push_warning("Unknown sound effect: %s" % sound)
		return
	# Round-robin voices so overlapping hits do not cut each other off.
	var player = sfx_players[next_voice]
	next_voice = (next_voice + 1) % SFX_VOICES
	player.stream = SOUNDS[sound]
	player.pitch_scale = rand_range(0.95, 1.05)
	player.play()

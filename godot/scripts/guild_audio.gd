class_name GuildAudio extends Node
## Music (two CC0-by-construction loops from tools/make_music.py) and CC0 Kenney sound effects.
## Every sound is triggered by a real beat (Party.acted / Director outcomes), never on a timer of its own.

const K := "res://assets/vendor/"
const SFX := {
	"swing": ["kenney_rpg-audio/Audio/drawKnife1.ogg", "kenney_rpg-audio/Audio/drawKnife2.ogg", "kenney_rpg-audio/Audio/drawKnife3.ogg"],
	"hit": ["kenney_rpg-audio/Audio/chop.ogg", "kenney_rpg-audio/Audio/knifeSlice.ogg", "kenney_rpg-audio/Audio/knifeSlice2.ogg"],
	"page": ["kenney_rpg-audio/Audio/bookFlip1.ogg", "kenney_rpg-audio/Audio/bookFlip2.ogg", "kenney_rpg-audio/Audio/bookFlip3.ogg"],
	"spell": ["kenney_impact-sounds/Audio/impactBell_heavy_000.ogg", "kenney_impact-sounds/Audio/impactBell_heavy_001.ogg"],
	"fail": ["kenney_impact-sounds/Audio/impactGeneric_light_002.ogg", "kenney_impact-sounds/Audio/impactGeneric_light_003.ogg"],
	"step_grass": ["kenney_impact-sounds/Audio/footstep_grass_000.ogg", "kenney_impact-sounds/Audio/footstep_grass_001.ogg", "kenney_impact-sounds/Audio/footstep_grass_002.ogg"],
	"step_wood": ["kenney_impact-sounds/Audio/footstep_wood_000.ogg", "kenney_impact-sounds/Audio/footstep_wood_001.ogg", "kenney_impact-sounds/Audio/footstep_wood_002.ogg"],
	"door": ["kenney_rpg-audio/Audio/doorOpen_1.ogg"],
	"coins": ["kenney_rpg-audio/Audio/handleCoins.ogg", "kenney_rpg-audio/Audio/handleCoins2.ogg"],
	"click": ["kenney_ui-audio/Audio/click1.ogg"],
	"alert": ["kenney_ui-audio/Audio/switch10.ogg"],
	"victory": ["kenney_music-jingles/Audio/Pizzicato jingles/jingles_PIZZI00.ogg"],
	"defeat": ["kenney_music-jingles/Audio/Pizzicato jingles/jingles_PIZZI07.ogg"],
}
const MUSIC := {"hall": "res://assets/audio/hall.ogg", "battle": "res://assets/audio/battle.ogg"}

var music: Array[AudioStreamPlayer] = []
var current := ""
var pool: Array[AudioStreamPlayer] = []
var muted := false


func _ready() -> void:
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = -80
		add_child(p)
		music.append(p)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)


## Crossfade to a loop ("" = silence, e.g. the infirmary plays the hall theme slowed).
func play_music(name: String, pitch := 1.0) -> void:
	if name == current and music[0].pitch_scale == pitch: return
	current = name
	var old := music[0]
	var nxt := music[1]
	music.reverse()
	if name != "":
		var s: AudioStreamOggVorbis = load(MUSIC[name])
		s.loop = true
		nxt.stream = s
		nxt.pitch_scale = pitch
		nxt.play()
	var tw := create_tween().set_parallel()
	tw.tween_property(old, "volume_db", -80.0, 1.2)
	if name != "": tw.tween_property(nxt, "volume_db", -14.0 if not muted else -80.0, 1.2)


func sfx(name: String, vol := -6.0, pitch_jitter := 0.06) -> void:
	if muted or not SFX.has(name): return
	var list: Array = SFX[name]
	for p in pool:
		if not p.playing:
			p.stream = load(K + list[randi() % list.size()])
			p.volume_db = vol
			p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
			p.play()
			return


func toggle_mute() -> void:
	muted = not muted
	if muted: DisplayServer.tts_stop()
	music[0].volume_db = -80.0 if muted else -14.0

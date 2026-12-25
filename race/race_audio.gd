class_name RaceAudio
extends Node3D
## M3 race sound: impact sounds for every marble (pooled 3D players),
## countdown / go / finish cues and the music loop. The camera is the 3D listener, so the
## marble you're watching is the one you hear best.
##
## Buses: music on "Music", everything else on "SFX" (volumes in AudioSettings).

## Sound per surface kind from Marble.impact.
const IMPACT_SOUNDS := {"marble": "clack", "peg": "peg", "diverter": "diverter", "switch": "diverter",
	"gate": "thud", "funnel": "funnel_hit", "track": "thud"}
## Approach speed (m/s) that plays a kind at full volume.
const IMPACT_FULL := {"marble": 3.0, "peg": 2.5, "diverter": 2.5, "switch": 2.5, "gate": 2.0,
	"funnel": 3.0, "track": 3.5}
## Extra gain per kind (dB) to balance the set.
const IMPACT_GAIN := {"marble": -2.0, "peg": -3.0, "diverter": -3.0, "switch": -3.0, "gate": -2.0,
	"funnel": -4.0, "track": -6.0}
const POOL_SIZE := 16
## Impact sounds allowed per second (a big pack hitting everything at once would
## otherwise turn into noise). Quiet hits are dropped first when the budget runs low.
const IMPACTS_PER_SECOND := 24.0
const MUSIC_DB := 0.0
## Music level while not racing (setup, results).
const MUSIC_DUCKED_DB := -9.0

## No impact sounds or cues while a knockout is skipped to its end.
var muted := false
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _impact_budget := IMPACTS_PER_SECOND * 0.25
var _cue: AudioStreamPlayer
var _cue2: AudioStreamPlayer
var _music: AudioStreamPlayer
var _music_tween: Tween


func _ready() -> void:
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.unit_size = 4.0
		p.max_distance = 50.0
		p.attenuation_filter_cutoff_hz = 8000.0
		add_child(p)
		_pool.append(p)
	_cue = _make_player(&"SFX")
	_cue2 = _make_player(&"SFX")
	_music = _make_player(&"Music")
	_music.stream = SoundBank.race_music()
	_music.volume_db = -40.0


func _make_player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


## Hooks up a freshly built race: impact sounds from every marble. (Switches have no
## visible gate any more, so they make no click.)
func attach(marbles: Array[Marble], _pieces: Array[TrackPiece]) -> void:
	for m in marbles:
		m.impact.connect(_on_impact)


## One-shot 3D sound at a point, pitch varied slightly so repeats don't sound identical.
func play_at(sound: String, pos: Vector3, gain_db := 0.0, pitch := 1.0) -> void:
	var stream := SoundBank.pick(sound)
	if stream == null:
		return
	var p := _free_player()
	p.stream = stream
	p.global_position = pos
	p.volume_db = gain_db
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.play()


func _free_player() -> AudioStreamPlayer3D:
	for i in POOL_SIZE:
		var p := _pool[(_next + i) % POOL_SIZE]
		if not p.playing:
			_next = (_next + i + 1) % POOL_SIZE
			return p
	# All busy: reuse the oldest.
	var q := _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	return q


func _process(delta: float) -> void:
	_impact_budget = minf(_impact_budget + IMPACTS_PER_SECOND * delta, IMPACTS_PER_SECOND * 0.25)


func _on_impact(kind: String, strength: float, _other: Object, pos: Vector3) -> void:
	if muted:
		return
	var sound: String = IMPACT_SOUNDS.get(kind, "thud")
	var level := clampf(strength / float(IMPACT_FULL.get(kind, 3.0)), 0.06, 1.0)
	# Over budget: drop it. Low on budget: only louder hits get through.
	if _impact_budget < 1.0 or (_impact_budget < 3.0 and level < 0.4):
		return
	_impact_budget -= 1.0
	var gain := linear_to_db(level) + float(IMPACT_GAIN.get(kind, 0.0))
	# Harder hits sound a touch brighter.
	play_at(sound, pos, gain, 0.95 + level * 0.1)


# --- Cues ---------------------------------------------------------------------------------

func countdown_tick() -> void:
	_play_cue(_cue, "countdown_beep", -4.0)


func go() -> void:
	_play_cue(_cue, "go", -2.0)
	music_level(MUSIC_DB)


## place counts from 1. player: the marble the player picked.
func finished(place: int, player: bool) -> void:
	if place == 1:
		_play_cue(_cue, "finish_bell", -3.0)
	if player:
		_play_cue(_cue2, "finish_chime", -2.0)


func results() -> void:
	_play_cue(_cue2, "results", -4.0)
	music_level(MUSIC_DUCKED_DB)


func _play_cue(p: AudioStreamPlayer, sound: String, gain_db: float) -> void:
	if muted:
		return
	var stream := SoundBank.pick(sound)
	if stream == null:
		return
	p.stream = stream
	p.volume_db = gain_db
	p.play()


# --- Music --------------------------------------------------------------------------------

## Starts the music loop if it isn't playing, and fades to level_db.
func music_level(level_db: float, seconds := 1.5) -> void:
	if _music.stream == null:
		return
	if not _music.playing:
		_music.volume_db = -40.0
		_music.play()
	if _music_tween != null:
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", level_db, seconds)


func music_ducked() -> void:
	music_level(MUSIC_DUCKED_DB)

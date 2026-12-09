extends Node
## Autoload "AudioSettings": volume per audio bus, saved between runs. M4's options screen
## only needs get_volume / set_volume / set_muted with a bus name.
##
## Buses (default_bus_layout.tres): Master -> Music, SFX (marbles, track, cues), UI.

signal changed(bus: StringName, volume: float, muted: bool)

const BUSES: Array[StringName] = [&"Master", &"Music", &"SFX", &"UI"]
const DEFAULTS := {&"Master": 0.8, &"Music": 0.55, &"SFX": 1.0, &"UI": 0.8}
const SAVE_PATH := "user://audio.cfg"

## Linear 0..1 per bus.
var _volume := {}
var _muted := {}


func _ready() -> void:
	for b in BUSES:
		_volume[b] = DEFAULTS[b]
		_muted[b] = false
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		for b in BUSES:
			_volume[b] = clampf(float(cfg.get_value("volume", String(b), _volume[b])), 0.0, 1.0)
			_muted[b] = bool(cfg.get_value("muted", String(b), false))
	for b in BUSES:
		_apply(b)


func get_volume(bus: StringName) -> float:
	return _volume.get(bus, 1.0)


func is_muted(bus: StringName) -> bool:
	return _muted.get(bus, false)


func set_volume(bus: StringName, linear: float, save_now := true) -> void:
	if not _volume.has(bus):
		return
	_volume[bus] = clampf(linear, 0.0, 1.0)
	_apply(bus)
	if save_now:
		save()


func set_muted(bus: StringName, muted: bool, save_now := true) -> void:
	if not _muted.has(bus):
		return
	_muted[bus] = muted
	_apply(bus)
	if save_now:
		save()


func save() -> void:
	var cfg := ConfigFile.new()
	for b in BUSES:
		cfg.set_value("volume", String(b), _volume[b])
		cfg.set_value("muted", String(b), _muted[b])
	cfg.save(SAVE_PATH)


func _apply(bus: StringName) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	var v: float = _volume[bus]
	# Volume sliders feel more even on a squared curve than straight linear-to-dB.
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v * v, 0.0001)))
	AudioServer.set_bus_mute(idx, _muted[bus] or v <= 0.0)
	changed.emit(bus, v, _muted[bus])

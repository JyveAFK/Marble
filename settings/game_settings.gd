extends Node
## Autoload "GameSettings": graphics and camera options from the Options screen, saved
## between runs (audio volumes live in AudioSettings).
##
## Graphics quality: 0 Low, 1 Medium, 2 High. The race scene calls apply_scene() on its
## WorldEnvironment and Sun, and again whenever a setting changes.

signal changed

const SAVE_PATH := "user://settings.cfg"
const QUALITY_NAMES := ["Low", "Medium", "High"]
## Sun shadow reach per quality (metres from the camera); Low has no shadows.
const SHADOW_DISTANCE := [0.0, 35.0, 55.0]
const CAMERA_DISTANCE_MIN := 0.6
const CAMERA_DISTANCE_MAX := 1.6
const ORBIT_SPEED_MIN := 0.3
const ORBIT_SPEED_MAX := 2.5

## 0 Low, 1 Medium, 2 High.
var quality := 2
var fullscreen := false
var show_fps := true
## Chase camera distance, x the normal distance behind and above the marble.
var camera_distance := 1.0
## Drag-to-orbit speed, x normal.
var orbit_speed := 1.0
## Drag up looks down (and the other way round).
var invert_drag := false
## The marble last picked (0-7), on the title screen or the race setup.
var marble := 0
## Sky and light (Daylight.NAMES): 0 = match the player's clock.
var time_of_day := 0
## Pack pacing in races (Race.pack_pacing): keeps the marbles bunched and on the target
## time. Off by default: marbles roll free.
var pack_pacing := false
## Setup page "Marbles": 4, 8, 16 or 32 (0 = not picked yet: Race.marble_count). Saved
## so the title screen's picker shows the same marbles.
var marble_count := 0
## Setup page scoring for fields over 8: false = "Selected colour wins" (your colour's
## best finisher scores), true = "Colours count" (every marble's place scores for its
## colour; colours ranked by their totals).
var colours_count := false
## What every marble is made of (Marble.MATERIALS). Looks only.
var marble_material := 0
## Set by the title screen's Daily Race button: the race scene opens on the Daily Race.
## Not saved.
var open_daily := false
## Track seed for this run of the game: the launch time as HHMMSS, then whatever seed
## the last race used. Not saved, so every launch starts on a new track.
var session_seed := 1


func _ready() -> void:
	var now := Time.get_time_dict_from_system()
	session_seed = int(now.hour) * 10000 + int(now.minute) * 100 + int(now.second)
	# Phones and browsers start on Medium; desktops on High.
	quality = 1 if (OS.has_feature("web") or OS.has_feature("mobile")) else 2
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		quality = clampi(int(cfg.get_value("graphics", "quality", quality)), 0, 2)
		fullscreen = bool(cfg.get_value("graphics", "fullscreen", fullscreen))
		show_fps = bool(cfg.get_value("graphics", "show_fps", show_fps))
		camera_distance = clampf(float(cfg.get_value("camera", "distance", camera_distance)), CAMERA_DISTANCE_MIN, CAMERA_DISTANCE_MAX)
		orbit_speed = clampf(float(cfg.get_value("camera", "orbit_speed", orbit_speed)), ORBIT_SPEED_MIN, ORBIT_SPEED_MAX)
		invert_drag = bool(cfg.get_value("camera", "invert_drag", invert_drag))
		marble = clampi(int(cfg.get_value("race", "marble", marble)), 0, 7)
		time_of_day = clampi(int(cfg.get_value("graphics", "time_of_day", time_of_day)), 0, Daylight.NAMES.size() - 1)
		pack_pacing = bool(cfg.get_value("race", "pack_pacing", pack_pacing))
		# Older saves had a "half field" tickbox (4 of 8 marbles).
		var old_half := bool(cfg.get_value("race", "half_field", false))
		marble_count = clampi(int(cfg.get_value("race", "marble_count", 4 if old_half else 0)), 0, 32)
		colours_count = bool(cfg.get_value("race", "colours_count", colours_count))
		marble_material = clampi(int(cfg.get_value("race", "marble_material", marble_material)), 0, Marble.MATERIALS.size() - 1)
	Marble.material_kind = marble_material
	_apply_window()


## Sets one option by name ("quality", "fullscreen", "show_fps", "camera_distance",
## "orbit_speed", "invert_drag", "marble", "time_of_day", "marble_material"...), saves, and tells listeners.
func set_option(key: String, value: Variant) -> void:
	match key:
		"quality":
			quality = clampi(int(value), 0, 2)
		"fullscreen":
			fullscreen = bool(value)
		"show_fps":
			show_fps = bool(value)
		"camera_distance":
			camera_distance = clampf(float(value), CAMERA_DISTANCE_MIN, CAMERA_DISTANCE_MAX)
		"orbit_speed":
			orbit_speed = clampf(float(value), ORBIT_SPEED_MIN, ORBIT_SPEED_MAX)
		"invert_drag":
			invert_drag = bool(value)
		"marble":
			marble = clampi(int(value), 0, 7)
		"time_of_day":
			time_of_day = clampi(int(value), 0, Daylight.NAMES.size() - 1)
		"pack_pacing":
			pack_pacing = bool(value)
		"marble_count":
			marble_count = clampi(int(value), 0, 32)
		"colours_count":
			colours_count = bool(value)
		"marble_material":
			marble_material = clampi(int(value), 0, Marble.MATERIALS.size() - 1)
			Marble.material_kind = marble_material
		_:
			push_warning("Unknown setting: " + key)
			return
	_apply_window()
	save()
	changed.emit()


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("graphics", "fullscreen", fullscreen)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("camera", "distance", camera_distance)
	cfg.set_value("camera", "orbit_speed", orbit_speed)
	cfg.set_value("camera", "invert_drag", invert_drag)
	cfg.set_value("race", "marble", marble)
	cfg.set_value("graphics", "time_of_day", time_of_day)
	cfg.set_value("race", "pack_pacing", pack_pacing)
	cfg.set_value("race", "marble_count", marble_count)
	cfg.set_value("race", "colours_count", colours_count)
	cfg.set_value("race", "marble_material", marble_material)
	cfg.save(SAVE_PATH)


## True where a fullscreen switch makes sense (not phones or browsers).
static func can_fullscreen() -> bool:
	return not (OS.has_feature("web") or OS.has_feature("mobile"))


func _apply_window() -> void:
	DebugOverlay.visible = show_fps
	if DisplayServer.get_name() == "headless" or not can_fullscreen():
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)


## Applies the graphics quality to a scene's viewport, environment and sun.
## Low: no shadows, glow or SSIL, no MSAA, 3D drawn at 75% and scaled up.
## Medium: shadows, glow and 2x MSAA. High: adds SSIL (Forward+ only) and softer shadows.
## time: a time of day to use instead of the player's choice (-1 = theirs).
func apply_scene(viewport: Viewport, env: Environment, sun: DirectionalLight3D, time := -1) -> void:
	viewport.msaa_3d = Viewport.MSAA_DISABLED if quality == 0 else Viewport.MSAA_2X
	viewport.scaling_3d_scale = 0.75 if quality == 0 else 1.0
	if env != null:
		env.ssil_enabled = quality >= 2
		env.glow_enabled = quality >= 1
	# Sky, sun and ambient light for the time of day (Match my clock reads the time now).
	Daylight.apply(time_of_day if time < 0 else time, env, sun)
	if sun != null:
		sun.shadow_enabled = quality >= 1
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		# Shadows only near the camera, fading out: one shadow map stretched over 120 m
		# gave stair-stepped edges, worst on web. Splits blend so their joins don't show.
		sun.directional_shadow_max_distance = SHADOW_DISTANCE[quality]
		sun.directional_shadow_fade_start = 0.75
		sun.directional_shadow_blend_splits = true
		sun.shadow_blur = 1.5

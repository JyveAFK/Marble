class_name RaceConfig
extends Resource
## Everything needed to set up a race. Passed from the menus into the race scene.

@export var track_seed := 1
## Target race length in minutes: about 1, 3, 5 or 10.
@export var length_minutes := 3.0
## Index (0-7) of the marble the player picked.
@export var player_marble := 0
## Pinball mode: flipper bays (ObstacleBuilder "flipper_bay") come up every
## flipper_min..flipper_max metres along the track (picked per bay by the seed).
@export var pinball := false
@export var flipper_min := 60.0
@export var flipper_max := 120.0


static func make(p_seed: int, p_minutes: float, p_marble := 0) -> RaceConfig:
	var c := RaceConfig.new()
	c.track_seed = p_seed
	c.length_minutes = p_minutes
	c.player_marble = p_marble
	return c


## Turns typed text into a seed: numbers are used as is, anything else is hashed.
static func seed_from_text(text: String) -> int:
	text = text.strip_edges()
	if text.is_valid_int():
		return text.to_int()
	return hash(text) & 0x7fffffff

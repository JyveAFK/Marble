class_name RaceConfig
extends Resource
## Everything needed to set up a race. Passed from the menus into the race scene.

@export var track_seed := 1
## Target race length in minutes: about 1, 3, 5 or 10.
@export var length_minutes := 3.0
## Index of the marble the player picked (0 = marble 1).
@export var player_marble := 0
## Marbles in the race: marbles 1..marble_count race (Race.marble_count, halved by the
## setup page's "Marbles" option).
@export var marble_count := 8
## Setup page "Marbles" option: race half the field (marbles 1-4 of 8).
@export var half_field := false
## Pinball mode: flipper bays (ObstacleBuilder "flipper_bay") come up every
## flipper_min..flipper_max metres along the track (picked per bay by the seed).
@export var pinball := false
@export var flipper_min := 60.0
@export var flipper_max := 120.0


## Rows of 8 slots the start gate needs for marble_count marbles.
func start_rows() -> int:
	return maxi(1, ceili(float(marble_count) / float(ObstacleBuilder.START_LANES)))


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

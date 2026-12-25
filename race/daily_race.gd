class_name DailyRace
extends RefCounted
## The Daily Race: one race a day, the same for everyone. The day (UTC, "YYYY-MM-DD") seeds
## the whole setup: track, route length, marbles, scoring, start lanes and time of day.
## The player only picks a marble, and gets one counted try a day.
##
## Starting the race locks the pick in. If the game is closed before the end, the same
## marble can race again and that still counts, because the same day and marble give the
## same race. After the counted try the day can be raced again just for fun.
## Saved in user://daily.cfg.

const SAVE_PATH := "user://daily.cfg"
## What the day's seed picks from. Repeats make an entry come up more often.
const LENGTHS := [1.0, 3.0, 3.0, 5.0, 5.0, 10.0]
const FIELDS := [4, 8, 8, 8, 16, 32]
const TIMES := [Daylight.MORNING, Daylight.MIDDAY, Daylight.GOLDEN, Daylight.NIGHT]
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August",
	"September", "October", "November", "December"]

## The last day played: {"day", "marble", "done", "text"} ({} = never played).
static var _record := {}
static var _loaded := false
## Off in tests and --report runs, so they never touch the player's saved day.
static var save_enabled := true


## Today's day, UTC.
static func today() -> String:
	return Time.get_date_string_from_system(true)


## Seconds until the next day starts (midnight UTC).
static func seconds_left() -> int:
	return 86400 - int(Time.get_unix_time_from_system()) % 86400


## True for a real date written as YYYY-MM-DD.
static func is_day(day: String) -> bool:
	return Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string(day)) == day \
			if day.length() == 10 and day.replace("-", "").is_valid_int() else false


## "25 December 2026".
static func day_name(day: String) -> String:
	return "%d %s %s" % [int(day.get_slice("-", 2)), MONTHS[clampi(int(day.get_slice("-", 1)), 1, 12) - 1], day.get_slice("-", 0)]


## The race for a day. Changing anything here changes every day's race.
static func config_for(day: String, marble := 0) -> RaceConfig:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(day.replace("-", ""))
	# Neighbouring seeds start out alike; the first few numbers shake that out.
	for i in 8:
		rng.randi()
	var c := RaceConfig.make(rng.randi_range(0, 999999), LENGTHS[rng.randi_range(0, LENGTHS.size() - 1)], marble)
	c.marble_count = FIELDS[rng.randi_range(0, FIELDS.size() - 1)]
	c.time_of_day = TIMES[rng.randi_range(0, TIMES.size() - 1)]
	c.colours_count = rng.randi_range(0, 1) == 1
	c.daily_day = day
	return c


## The saved try for a day ({} if it hasn't been started).
static func record(day: String) -> Dictionary:
	_ensure_loaded()
	return _record if _record.get("day", "") == day else {}


static func is_done(day: String) -> bool:
	return bool(record(day).get("done", false))


## Locks in the marble for a day's counted try. A try already started keeps its marble.
## Returns the marble that races.
static func begin(day: String, marble: int) -> int:
	var r := record(day)
	if r.is_empty():
		_record = {"day": day, "marble": marble, "done": false, "text": ""}
		_save()
		return marble
	return marble if bool(r.done) else int(r.marble)


## Ends the counted try with the result to show and share.
static func finish(day: String, text: String) -> void:
	var r := record(day)
	if r.is_empty() or bool(r.done):
		return
	r.done = true
	r.text = text
	_save()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if not save_enabled or cfg.load(SAVE_PATH) != OK:
		return
	_record = {"day": str(cfg.get_value("daily", "day", "")),
		"marble": clampi(int(cfg.get_value("daily", "marble", 0)), 0, 7),
		"done": bool(cfg.get_value("daily", "done", false)),
		"text": str(cfg.get_value("daily", "text", ""))}


static func _save() -> void:
	if not save_enabled:
		return
	var cfg := ConfigFile.new()
	for key: String in _record:
		cfg.set_value("daily", key, _record[key])
	cfg.save(SAVE_PATH)

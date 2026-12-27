extends SceneTree
## Runs the project's checks and prints a short summary to paste back: every scene loads,
## the self test, track validation and timed test races. Start it with tools/run_checks.bat
## (Windows) or tools/run_checks.sh (macOS, Linux), or directly:
##
## godot --headless --path . -s res://tools/run_checks.gd -- [--full] [--jobs=N]
##
## --full adds more seeds, longer races, pack pacing and more big fields (several minutes).
## --jobs=N runs N checks at a time (default: half the CPU cores, at most 4).
##
## Each check is its own headless Godot, with its output in build/checks/<name>.log and the
## summary in build/checks/summary.txt (the launchers show only the summary). Exit code 1 if any check failed. This script uses
## none of the game's classes, so it still runs when they don't compile.

const OUT_DIR := "res://build/checks"
const RACE_SCENE := "res://race/race.tscn"
## Log lines that fail a check whatever its exit code (GDScript::reload = a script warning).
const BAD_LINES := ["SCRIPT ERROR", "Parse Error", "Compile Error", "GDScript::reload"]
## A check still running after this many seconds is stopped and counts as failed (a script
## error can leave headless Godot waiting for a debugger).
const TIMEOUT := 300.0

## Checks waiting to run, in order: {"name", "args", "solo", "same_as"}. A solo check runs
## on its own; same_as names an earlier race whose results must match exactly.
var _queue: Array[Dictionary] = []
var _running: Array[Dictionary] = []
var _done: Array[Dictionary] = []
var _jobs := 1
var _started := 0


func _initialize() -> void:
	var full := false
	_jobs = clampi(floori(OS.get_processor_count() / 2.0), 1, 4)
	for arg in OS.get_cmdline_user_args():
		if arg == "--full":
			full = true
		elif arg.begins_with("--jobs="):
			_jobs = maxi(1, int(arg.get_slice("=", 1)))
	Engine.max_fps = 20
	_started = Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_plan(full)
	print("Running %d checks, %d at a time..." % [_queue.size(), _jobs])


func _plan(full: bool) -> void:
	# The import builds the class cache, which everything after it needs.
	_add("import", ["--import"], true)
	for scene: String in ["res://ui/title.tscn", RACE_SCENE, "res://ui/track_debug.tscn"]:
		_add("load_" + scene.get_file().get_basename(), [scene, "--quit"])
	_add("self_test", ["-s", "res://tools/self_test.gd"])
	for minutes: int in [1, 3, 5, 10]:
		_add("tracks_%dmin" % minutes, ["-s", "res://tools/validate_tracks.gd", "--",
			"--seeds=%d" % (200 if full else 25), "--lengths=%d" % minutes])
	for minutes: int in ([1, 3, 5, 10] if full else [1, 3]):
		for race_seed: int in [1, 2, 3]:
			_add_race("race_%dmin_seed%d" % [minutes, race_seed], race_seed, minutes)
	# Race speed must not change the race.
	_add_race("race_1min_seed1_speed2", 1, 1, ["--race_speed=2"], "race_1min_seed1")
	# Nor must a race run before it, or the Daily Race wouldn't be the same for everyone.
	_add_race("race_1min_seed2_after", 2, 1, ["--after=5"], "race_1min_seed2")
	_add_race("daily_race", 1, 1, ["--daily=2026-12-25"])
	# Nor may changed inspector settings.
	_add_race("daily_race_tweaked", 1, 1, ["--daily=2026-12-25", "--tweaked"], "daily_race")
	_add_race("knockout", 5, 1, ["--knockout"])
	_add_race("race_4_marbles", 1, 1, ["--half", "--fixed_lanes"])
	for race_seed: int in [1, 2]:
		_add_race("pinball_seed%d" % race_seed, race_seed, 3, ["--pinball", "--autoflip", "--max_resets=12"])
	if full:
		for race_seed: int in [1, 2, 3]:
			_add_race("pacing_seed%d" % race_seed, race_seed, 3, ["--pacing", "--max_resets=12"])
		_add_race("race_16_marbles", 1, 1, ["--marbles=16", "--max_resets=60"])
		_add("build_benchmark", ["-s", "res://tools/build_benchmark.gd", "--", "--seed=1", "--length=10"], true)
	# On its own, so its physics time isn't skewed by other checks.
	_add_race("race_32_marbles", 1, 1, ["--marbles=32", "--max_resets=60"], "", true)


func _add(check_name: String, args: Array, solo := false, same_as := "") -> void:
	_queue.append({"name": check_name, "args": args, "solo": solo, "same_as": same_as})


func _add_race(check_name: String, race_seed: int, minutes: int, extra: Array = [], same_as := "", solo := false) -> void:
	_add(check_name, ["--fixed-fps", "60", RACE_SCENE, "--", "--seed=%d" % race_seed,
		"--length=%d" % minutes, "--autostart", "--report"] + extra, solo, same_as)


func _process(_delta: float) -> bool:
	for job: Dictionary in _running.duplicate():
		var secs := (Time.get_ticks_msec() - int(job.start)) / 1000.0
		var running := OS.is_process_running(int(job.pid))
		if running and secs < TIMEOUT:
			continue
		if running:
			OS.kill(int(job.pid))
		_running.erase(job)
		_finish(job, secs, running)
	while not _queue.is_empty() and _can_start(_queue[0]):
		_start(_queue.pop_front())
	if _queue.is_empty() and _running.is_empty():
		_summarise()
		return true
	return false


func _can_start(job: Dictionary) -> bool:
	if _running.is_empty():
		return true
	return _running.size() < _jobs and not bool(job.solo) and not bool(_running[0].solo)


func _start(job: Dictionary) -> void:
	var log_path := _log_path(job)
	if FileAccess.file_exists(log_path):
		DirAccess.remove_absolute(log_path)
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", log_path])
	args.append_array(PackedStringArray(job.args))
	job.start = Time.get_ticks_msec()
	job.pid = OS.create_process(OS.get_executable_path(), args)
	_running.append(job)


## Works out whether a finished check passed, and the note shown beside it.
func _finish(job: Dictionary, secs: float, timed_out: bool) -> void:
	var text := FileAccess.get_file_as_string(_log_path(job))
	var problems: Array[String] = []
	if timed_out:
		problems.append("stopped after %.0f s" % secs)
	elif int(job.pid) < 0:
		problems.append("could not start Godot")
	elif text.is_empty():
		problems.append("no output")
	else:
		var code := OS.get_process_exit_code(int(job.pid))
		if code != 0:
			problems.append("exit code %d" % code)
	var note := ""
	for line in text.split("\n"):
		if _is_bad(line) or line.begins_with("  FAIL "):
			if problems.size() < 6:
				problems.append(line.strip_edges())
		elif line.begins_with("Race seed "):
			note = line.get_slice(": ", 1).replace("generator ", "")
		elif " marbles, physics frame " in line:
			note += ", physics %s ms" % line.get_slice("physics frame ", 1).get_slice(" ", 0)
		elif line.begins_with("Knockout winner: "):
			note = line.to_lower()
		elif line.begins_with("RESULT: "):
			note += (", " if note != "" else "") + line.get_slice("(", 1).trim_suffix(")")
		elif line.begins_with("seed ") and " | total " in line:
			note = line.get_slice(" | ", 3)
	if job.same_as != "":
		for other in _done:
			if other.name == job.same_as:
				if _finish_lines(text) == other.finish and other.finish != "":
					note += ", same result as " + String(job.same_as)
				else:
					problems.append("result differs from " + String(job.same_as))
	# One broken script fails many checks: list its errors only the first time.
	for other in _done:
		if not problems.is_empty() and other.found == problems:
			job.found = problems
			problems = ["same errors as " + String(other.name)]
			break
	if not job.has("found"):
		job.found = problems
	job.finish = _finish_lines(text)
	job.secs = secs
	job.note = note
	job.problems = problems
	_done.append(job)
	print(_row(job))


static func _is_bad(line: String) -> bool:
	for bad: String in BAD_LINES:
		if bad in line:
			return true
	return false


## The per-marble result lines of a --report race.
static func _finish_lines(text: String) -> String:
	var out := PackedStringArray()
	for line in text.split("\n"):
		if line.ends_with(" spins"):
			out.append(line)
	return "\n".join(out)


static func _row(job: Dictionary) -> String:
	var row := "%s %-24s %5.1f s  %s" % ["ok  " if job.problems.is_empty() else "FAIL", job.name, job.secs, job.note]
	for p: String in job.problems:
		row += "\n       " + p
	return row.strip_edges(false, true)


static func _log_path(job: Dictionary) -> String:
	return ProjectSettings.globalize_path("%s/%s.log" % [OUT_DIR, job.name])


func _summarise() -> void:
	var failed := 0
	var rows := PackedStringArray()
	for job in _done:
		failed += 0 if job.problems.is_empty() else 1
		rows.append(_row(job))
	var head := "!Marbles checks: %s (%d of %d passed) in %.0f s\nGodot %s, %s, %s" % [
		"PASS" if failed == 0 else "FAIL", _done.size() - failed, _done.size(),
		(Time.get_ticks_msec() - _started) / 1000.0, Engine.get_version_info().string,
		OS.get_name(), OS.get_processor_name()]
	var summary := head + "\n" + "\n".join(rows) + "\n"
	var path := ProjectSettings.globalize_path(OUT_DIR + "/summary.txt")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(summary)
		file.close()
	print("\n%s\nSaved in %s" % [summary, path])
	quit(0 if failed == 0 else 1)

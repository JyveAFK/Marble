# Code map

Where things live in !Marbles, so you can open the right script first. What the game does, its controls,
inspector settings and test commands are in [README.md](README.md); most scripts also open with a `##`
comment that explains them in full.

## How it fits together

- **Screens:** `ui/title.tscn` (main scene) → `race/race.tscn` (setup page, race and end card in one scene)
  → optionally `ui/track_debug.tscn` (track overview). Nearly all UI and nodes are built in code; the scenes are thin.
- **Track:** `RaceConfig` → `TrackGenerator` → `TrackLayout` (a list of `PieceSpec`, pure data) →
  `TrackBuilder` → `PieceBuilder` → `TrackPiece` nodes with meshes and colliders.
- **Race:** `Race` owns the flow. It spawns `Marble` bodies, and every physics tick `TrackFlow` locates each
  one on the track and adds the hidden forces. `RaceCamera`, `RaceHud` and `RaceAudio` present the result.
- **Autoloads:** `DebugOverlay`, `AudioSettings`, `GameSettings`. Scripts run with `-s` (the headless tools)
  have no autoloads, so they must not use `Race` or anything else that touches these.

## Scripts

**`track/generator/`**: decides the track. No nodes, runs headless.
- `track_generator.gd`: picks curves and obstacles from the seed, places them, backtracks on overlaps, ends on the target time.
- `curve_builder.gd`: curve pieces (turns, spirals, drops) and their inner ridges and bumps.
- `obstacle_builder.gd`: every obstacle, the pinball flipper bay, and the start and finish gates. `KINDS` lists the obstacles; `KIND_BIAS` and `KIND_ZERO_CHANCE` set how common they are.
- `piece_spec.gd`: data for one piece. Its `parts` dictionaries are what `PieceBuilder` turns into geometry.
- `track_path.gd`: a sampled centerline (points, tangents, bank, width), used by generator, meshes and `TrackFlow`.
- `track_layout.gd`: the finished piece list, totals and checksum.
- `track_math.gd`: sine, cosine and the like with the same bits on every system. Use it, not the built-in ones, for anything that shapes the track or its colliders.
- `track_const.gd`: shared sizes, slopes, clearances and nominal speeds.
- `sample_hash.gd`: spatial hash for overlap checks. `track_validator.gd`: independent checks on a finished layout.
- `race_config.gd`: seed, length, marble, field size, scoring, pinball, Daily Race and knockout options, passed from the menus to the race.

**`track/pieces/`**: turns specs into nodes.
- `piece_builder.gd`: builds each part type, tags colliders with the `sfx` meta that picks impact sounds, merges meshes.
- `channel_mesh.gd`: channel sweep and funnel bowl, meshes and collision.
- `track_piece.gd`: the node every piece becomes, with the same contract for all kinds.
- `route_switch.gd`: invisible router that hands out routes at toggles and crossovers; `TrackFlow` calls it.
- `pinball_kicker.gd`: bumpers and slingshots on pinball boards. `flipper.gd`: Pinball mode flippers, fired by `Race.flip`.

**`track/`**: `track_builder.gd` is the `Track` node, building a few pieces per frame; `track_materials.gd` holds the
colours; `track_style.gd` is the optional look set in the inspector; `track.gdshader` draws it all, plus marble shadows.

**`race/`**
- `race.gd`: states (setup, building, countdown, racing, finished), inspector settings, command line, scoring, keys and `--report`.
- `track_flow.gd`: speed assist, race-place rules, slipstream, funnel and route steering, stuck and off-track resets, standings, passing stats.
- `race_hud.gd`: setup page, Daily Race card, knockout cards, live standings, buttons, flipper pads and end card.
- `race_camera.gd`: chase camera, orbit and overview. `race_audio.gd`: impact sounds, cues and music.
- `daily_race.gd`: turns a day into a race setup, and saves the day's one counted try in `user://daily.cfg`.
- `knockout.gd`: who is still in and who is out. `Race` runs the rounds and `skip_to_end`.
- `betting.gd`: coins, bets and seasons (off by default), saved in `user://wallet.cfg`.

**`marbles/`**: `marble.gd` is the physics body, plus looks, names, stats, impact signal, shadow slots and materials (`MATERIALS`); `marble_look.gdshaderinc` draws every marble, through `marble.gdshader` or, for glass, `marble_glass.gdshader`.

**`ui/`**
- `title.gd`: title screen. `track_debug.gd`: track overview, using `camera/debug_camera.gd` (fly, ride, overview).
- `marble_picker.gd` and `options_menu.gd`: shared by the title and race setup pages.
- `ui_style.gd`: shared colours, cards and buttons. `glyph.gd`: drawn icons.
- `flip_input.gd`, `flipper_pad.gd`, `flipper_icon.gd`: Pinball mode input actions, touch pads and warning icon.
- `debug_overlay.gd`: FPS, physics time and seed readout (autoload).

**Settings, sound and sky**
- `settings/game_settings.gd`: graphics, camera and race options, saved in `user://`; also applies quality to a scene.
- `audio/audio_settings.gd`: bus volumes. `audio/sound_bank.gd`: sound names to files.
- `world/daylight.gd`: time-of-day presets for sun, ambient light and `world/sky.gdshader`.

**`tools/`**: `run_checks.gd` runs every check and prints a summary, started by `run_checks.bat` (Windows) or
`run_checks.sh` (macOS, Linux); it uses `self_test.gd`, `validate_tracks.gd`, `build_benchmark.gd` and `Race`'s
`--report`, which all run headless; `test_sphere.gd` is an export smoke test scene; `audio/make_sounds.py` generates every sound.

## Where to start for common jobs

| Job | Start in |
| --- | --- |
| Add an obstacle | `obstacle_builder.gd` (`KINDS` and `build`), a colour in `track_materials.gd`, its speed in `TrackFlow.nominal_speed` |
| Add a new kind of part | the obstacle's `parts`, `PieceBuilder.build`, and `PieceSpec.apply_transform` so it moves with its piece |
| Change how often obstacles appear | `KIND_BIAS` and `KIND_ZERO_CHANCE` in `obstacle_builder.gd` |
| Tune speed, drift, chaos or stuck marbles | `track_flow.gd` |
| Change race rules, points or timing | `race.gd` |
| Change the setup page, standings or end card | `race_hud.gd`, with shared looks in `ui_style.gd` |
| Add a saved option | `game_settings.gd` (variable, `_ready`, `set_option`, `save`), then `options_menu.gd` |
| Change pinball flippers | `flipper.gd`, `ObstacleBuilder._flipper_bay`, `Race.flip`, `flip_input.gd` |
| Change marble looks, materials or physics | `marble.gd`, `marble_look.gdshaderinc` |
| Change what a day's race can be | `daily_race.gd` (`config_for`; changes every day's race) |
| Add a check | `self_test.gd` for logic, `_plan` in `run_checks.gd` for a test race |
| Add or swap a sound | `make_sounds.py`, `sound_bank.gd`, `race_audio.gd` |

# !Marbles

Pick one of 8 marbles and watch them race down a track generated from a seed.
Built with Godot 4.8 (GDScript, Jolt physics). The game has the seeded track generator,
physics races for 4 to 32 marbles, a Pinball mode, sound and music, options, and a
setup page and end card. Betting, seasons and marble stats are built too, but switched
off by default.

To find your way round the code, start with [CODEMAP.md](CODEMAP.md).

## Running it

Open the folder in Godot 4.8 (last checked with 4.8 stable) and press Play. The game opens
on the **title screen** (`ui/title.tscn`): the marbles turning under the lights, with
**Play**, **Daily Race**, **Options** and **Quit** (Quit is hidden on phones and the web).

**Options** (also on the race setup panel) sets Master, Music, Sound effects and
Menu sounds volume with a mute each, graphics quality (Low, Medium, High),
fullscreen (desktop) and the FPS readout, and the chase camera's follow
distance, drag speed and invert, the time of day, and pack pacing. Everything saves as it changes
(`user://audio.cfg`, `user://settings.cfg`; autoloads `AudioSettings` and
`GameSettings`). Quality: Low turns off shadows, glow, SSIL and MSAA and draws
3D at 75%; Medium has shadows, glow and 2x MSAA; High adds SSIL (desktop only).

**Play** opens the race screen:

- The seed starts as the time the game was launched (HHMMSS, e.g. 151403), then
  carries on from the last race. Type another (or press the dice for a random one), pick a route (Very short,
  Short, Medium or Long: about 1, 3, 5 or 10 minutes), a **Mode** (race, Pinball or Knockout), what the marbles are made of, and
  how many **Marbles** race (4, 8, 16 or 32), click your marble (they turn in 3D;
  arrow keys work too) and press **Start race**. The
  marble you pick is remembered (also from the title screen).
- The camera follows your marble. **<** / **>** (or Left / Right, A / D, Tab / Shift+Tab, or keys
  1-8) watch another marble, **Mine** (Space) goes back to yours, **Overview**
  (O) shows the whole track. R races the same track again. Drag with any mouse
  button (or a finger) to orbit the camera, scroll to zoom, double click to reset.
- When the first marble crosses the line a 10 second finish window opens.
  Marbles over the line inside it score points (10, 8, 6, 5, 4, 3, 2, 1);
  later ones score 0. When the window closes the clock stops and
  the **end card** shows (styled after the finish cards in Downhill Surf and Solar
  Punk Glider): your place, your score for the race and your total this session,
  your marble's stats (place, time, top speed, marbles passed, times passed, spins
  worked out from distance rolled), the standings, and icon buttons: **Again**
  (same track), **Next** (seed + 1), **Random** (dice), **Marble** (pick another)
  and **Title**. The next race (seed + 1) starts on its own after 10 seconds
  unless you press **Stay here**. H hides the card, N starts a random track.
- Marbles start in random lanes each race (see `random_start_lanes` below).
- Esc leaves the race and goes back to the setup; Esc again (or **Title
  screen**) goes back to the title.
- Race command-line options given to the title scene go straight on to the race.

**Track overview** (button on the setup page, or open
`ui/track_debug.tscn`) is for inspecting tracks:

- Type a seed (numbers or any text) or press **Random**, pick a race length
  (1, 3, 5 or 10 minutes), and press **Regenerate**.
- **Overview** frames the whole track, **Ride** follows the centerline (with the
  track's banking), **Fly** is a free camera: hold right mouse and use WASD,
  Q/E for down/up, Shift to go faster, the wheel to change speed. On touch
  screens, drag to look. `+`/`-` change ride speed, `R` ride, `O` overview,
  `H` hides the panel, `F3` hides the FPS/seed overlay.
- The **Whole track / Piece** menu shows a single obstacle on its own, so each
  piece type can be inspected (it's shaped by the current seed).

**Inspector tweaks.** Select the `Race` root in `race/race.tscn` to change
`finish_window` (10 s), `countdown_time` (3 s), `next_race_delay` (10 s) and
`place_rules_interval` (1 s: how often the place used by the race-place rules is
refreshed, so marbles don't flip between two places' rules every tick; standings,
HUD and passing stats stay live, slipstream stays per tick).
**Pack pacing** (off by default; Options screen "Pack pacing", or tick `pack_pacing`
on the `Race` node to force it on, or `--pacing`): marbles are pushed up to each piece's
set speed and braked above it, which keeps the pack together and the winner near the
route's time. Off, gravity sets the speed: stalling marbles still get a push, speed is
capped at `free_speed_cap` (4.0) x the set speed, and the race-place speed rules and
slipstream become a small push or drag along the track.

**Track style (inspector only for now).** Select the `Track` node in
`race/race.tscn` (or the root of `ui/track_debug.tscn`) and give **Style** a new
`TrackStyle`: finish (Plastic, Glossy, Metallic, Matte or Custom metallic /
roughness / specular), pattern (None, Streaks, Stripes, Bands; items such as pegs
and bumpers take the finish only), streak scale / strength / colour, band spacing,
per-section variation, and **Randomise from seed** (with a seed offset to flick
through looks). Edits apply at once, also from the remote inspector while the game
runs. Empty (the default) keeps the plain plastic look. One shared shader:
`track/track.gdshader`.

**Performance.** Each piece's plain meshes are merged into one mesh per material
(`PieceBuilder.merge_meshes`); pegs and ridges are MultiMeshes. Marbles cast no
real shadow: the track's shader (`track/track.gdshader`) darkens the floor under each
one, using the global shader uniforms `marble_shadow_0..7` that each marble updates, so
the soft shadow follows curves, bumps and edges on every renderer (they still get
lighting and specular). Sun shadows reach 35 m on Medium and 55 m on High, fade
out over the last quarter, blend their splits and use soft filtering; web and
mobile get a 4096 shadow atlas.

Lighting: both scenes have a `WorldEnvironment` and a `Sun` (DirectionalLight3D)
node you can select and tweak in the editor. They share
`world/default_environment.tres`, so sky and ambient changes apply to both.

`tools/test_sphere.tscn` is a smoke-test scene: a ball rolling down a ramp,
for checking each export target runs rendering and physics.

## Layout

| Folder | What's in it |
| --- | --- |
| `track/generator/` | Pure-logic generator: `TrackGenerator`, `CurveBuilder`, `ObstacleBuilder`, `TrackValidator`, data classes (`PieceSpec`, `TrackPath`, `TrackLayout`, `RaceConfig`) and shared rules in `TrackConst`. No nodes, runs headless. |
| `track/pieces/` | `TrackPiece` (the piece contract), `PieceBuilder` (spec to nodes), `ChannelMesh` (channel sweep and funnel mesh), `RouteSwitch` (toggle and sweep switch logic), `PinballKicker` (bumpers and kickers), `Flipper`. |
| `track/` | `TrackBuilder` (builds a layout a few pieces per frame), `TrackMaterials` (plastic palette), `TrackStyle` (optional looks), `track.gdshader`. |
| `camera/` | `DebugCamera` (fly, ride, overview). |
| `race/` | Race screen (`race.tscn`): `Race` (race flow, finish window, points), `TrackFlow` (hidden assist forces, progress, checkpoint resets), `RaceCamera`, `RaceHud`, `RaceAudio`, `DailyRace`, `Knockout`, `Betting` (bets and seasons). |
| `marbles/` | `Marble`: the RigidBody3D marble (they roll the same and differ in look), `marble_look.gdshaderinc`: how they're all drawn. |
| `settings/` | `GameSettings` autoload (graphics, camera and race options). |
| `world/` | Shared environment, sky shader and `Daylight` (time of day). |
| `ui/` | Title screen, `MarblePicker`, `OptionsMenu`, track overview screen, flipper input and pads, `DebugOverlay` autoload (FPS, physics time, seed). |
| `tools/` | The check runner (`run_checks`), track validation, self test, build benchmark, smoke-test scene, sound generator. |
| `audio/` | Sounds and music (generated, CC0; see `audio/CREDITS.md`), `SoundBank`, the `AudioSettings` autoload. |

## How generation works

1. A `RandomNumberGenerator` is seeded from the race seed. Same seed, same track.
2. The seed gives every obstacle type a weight; about 30% of the time a type's
   weight is zero (10% for diverter boards and wavy channels), so some tracks
   have none of it while others have several. `ObstacleBuilder.KIND_BIAS` makes
   some types more common (diverter boards, wavy channels) or rarer (S-shapes,
   4-6 lane crossovers).
3. After the start gate (8 lanes, release gate, spawn markers), the generator
   alternates 1 to 3 curve pieces (straight, drop, S-bend, banked turn,
   corkscrew, spiral) with one obstacle (peg board, diverter board, funnel
   spiral, wavy channel, S-shape, wavy S-shape, alternating toggle, one-off
   toggle, crossovers with 2 to 6 lanes, a pinball section with round bumpers or
   angled kickers, an occasional chokepoint that files the pack into a line, a
   centre-post fork, staggered gates (V walls with offset openings, sometimes a
   chokepoint after a gate), step-down stairs, a wide shallow dish, and a split
   chamber: an arrow of pegs splits the pack round a central island and the two
   sides merge into one exit). Spirals loop at most twice, and a spiral or
   corkscrew always opens into an obstacle rather than another curve. Most turning curves have a long
   ridge or a few bumps on the inner side, angled forward so they push
   corner-cutters toward the outside. Half of the toggles and crossovers have low
   bumps along one route, so that route is a little slower.
4. Each piece is snapped to the previous exit and checked against everything
   placed so far with a spatial hash; a clash means up to 10 retries, then
   backing up a piece. Far from the origin, turns lean back toward it, so the
   track coils downward rather than wandering.
5. Pieces are added until the estimated time reaches the target, then a final
   straight lands the total on the target and the finish gate (finish line
   sensor, arch, collection tray) closes the track.
6. The whole track is moved so it's centred on the origin.

Every connector is straight, unbanked and at the 4 degree base grade, so pieces
always join cleanly. Times come from a nominal speed per piece type
(`TrackConst.SPEED_*`).

### Obstacles

- **Toggle switches** and **crossovers** have an invisible `RouteSwitch` (no
  gate to see): each marble arriving at the T is handed its route in turn, and
  a sensor on each route counts marbles going through. Alternating toggles and
  2-lane crossovers alternate; one-off toggles send the first marble down the
  slightly longer route and everyone after it down the other; the 3-lane
  crossover sweeps 1, 2, 3, 2, 1...; 4 to 6 lanes take each lane in order.
- **Crossovers** split at a T into 2 to 6 routes, each crossing to the mirror
  lane. Route i drops i steps first and the rest at the end, so crossing routes
  are always a step apart in height and all merge at the same height. Every
  route keeps descending.
- **Curve ridges/bumps**: 30% of turning curves get angled long ridges (at least one)
  that reach most of the way across from the inner side and push marbles right out
  wide. 90% of the other turning curves get 1 to 3 inner bumps.
- **Peg boards** come standard, long, wide or long and wide, with one round
  bumper against each side wall (staggered, one higher up than the other) that
  kicks marbles back in towards the middle (pegs close to a bumper are left out, so
  marbles can't wedge between them); **diverter boards** hold 1 to 5 diverters.
- **Funnel**: marbles enter tangentially, spiral down a cone (the centerline is
  a constant-grade log spiral), drop through the centre hole into a catch
  chute below and leave in a seeded direction.

## Start grid, field size and race speed

- `random_start_lanes` on the `Race` node (on by default): untick it and marble 1 always
  starts in slot 1, marble 2 in slot 2 and so on (`--fixed_lanes`).
- The setup page's **Marbles** option (next to Mode) races 4, 8, 16 or 32. 4 is always
  marbles 1-4 (`--half`; the picker then shows just those four, centred, on the setup
  page and the title screen). Saved.
- `marble_count` on the `Race` node (2-32, `--marbles=N`) is the number used until the
  player picks one. Above 8 the start
  gate gets another row of 8 slots per 8 marbles and marbles 9+ get generated looks
  (darker / lighter / shifted colours with a different pattern and finish mix). With
  more than 8 you back a **colour**: the picker shows colours only, every marble of your
  colour races for you. Two ways to score, picked on the setup page: **Selected colour
  wins** (your colour's best finisher sets your place and points; places past 8 score 0)
  or **Colours count** (`colours_count`, `--colours_count`: place p of N scores N - p + 1
  for its colour, and colours are ranked by their totals). Places 9+ repeat the
  race-place rules of 2nd-8th (only the leader gets 1st's slowdown). The standings and results show the top 7 plus your best
  marble, only the 8 marbles nearest the camera get shadows, and impact sounds are
  capped at 24 a second.
- `race_speed` on the `Race` node (0.25-4, default 1, `--race_speed=N`): runs the race
  that many times faster, from the gate opening to the end (menus and countdown at
  normal speed). There are more (or fewer) physics steps a second to match, so each step
  stays the same size and marbles take the same paths; the clock and times are in race
  seconds. 2x needs about twice the physics work.

## Marble names

`marble_names` on the `Race` node (inspector only for now) renames marbles 1-8 in order:
the picker, standings, toasts, bets and results all use it, and the title screen reads it
from `race.tscn`. A blank entry keeps the colour name. `--names=A,B,...` sets it for a run.

## Marble stats

**Off by default**: all eight marbles are exactly the same. Tick `use_marble_stats` on
the `Race` node (or run with `--stats`) to switch them on. Then each marble has four
small stats, 1 to 5, shown as pips on the setup page under the picked marble. Every marble's stats add up to 12, so none is simply better
(`Marble.STATS`). Each point away from 3 is a small nudge, well under the race-place
rules, so races stay chaotic:

| Stat | Per point | Effect |
| --- | --- | --- |
| Speed | +-1.2% | top speed it's pushed up to and braked above |
| Acceleration | +-8% | the speed-up push on slow stretches |
| Weight | +-6% mass | how hard it knocks others, and how little it's knocked |
| Bounce | +-0.04 | bounciness (0.25 at 3) |

| # | Marble | Speed | Accel | Weight | Bounce |
| --- | --- | --- | --- | --- | --- |
| 1 | Red | 4 | 3 | 2 | 3 |
| 2 | Orange | 3 | 4 | 3 | 2 |
| 3 | Yellow | 2 | 3 | 4 | 3 |
| 4 | Green | 3 | 2 | 3 | 4 |
| 5 | Teal | 4 | 2 | 4 | 2 |
| 6 | Blue | 2 | 4 | 2 | 4 |
| 7 | Purple | 3 | 3 | 3 | 3 |
| 8 | Pink | 5 | 3 | 2 | 2 |

## Daily Race

**Daily Race** on the title screen is one race a day, the same for everyone. The day (it
changes at midnight UTC) seeds the track, route length, number of marbles, scoring, start
lanes and time of day (`DailyRace.config_for`). You only pick a marble. Player settings that
would change the race, such as pack pacing, are ignored, and so are inspector changes to the
`Race` node (`Race.STANDARD` holds the values it always uses).

- You get one counted try a day. Starting locks your pick in; if you leave before the end,
  the same marble can race again and it still counts, because it runs exactly the same.
- After that you can race the day again with any marble, just for fun.
- **Copy result** puts the counted result on the clipboard to share.
- It's saved in `user://daily.cfg`, and stays out of session totals, bets and seasons.
- `--daily` opens today's, `--daily=2026-12-25` any other day's.

**Who gets the same finishing order.** The setup is the same everywhere. The rolling also
matches exactly between Windows, Linux and web builds, so any browser agrees with any PC,
phone browsers included. Builds for ARM processors (the Android app, Macs with Apple chips)
round the physics differently, so their finishing order can differ. Three things keep the rest in
step: `TrackMath` replaces the maths functions that vary between systems, every race gets a
new physics world (used ones make the same race run differently), and dead heats have a
fixed order. Everyone also needs the same version of the game. Other races match too if the
`Race` node's inspector settings are the same, except Pinball mode: its flippers still use
each system's own maths.

## Knockout mode

Pick **Mode: Knockout** on the setup page (`--knockout`). Eight marbles race a new Very
short track each round (the seed goes up by one), and the last one goes out until one is
left. A round ends when only one marble is still rolling, or 30 seconds after the first
is home, when the one furthest back goes out.

Once yours is out the camera follows the leader. **Skip to end** plays the remaining rounds
out fast behind a cover, really racing them, and shows who won. No points, bets or seasons.

## Pinball mode

Pick **Mode: Pinball** on the setup page (or run with `--pinball`). You still pick a
marble and score the same way, but:

- The track gets **flipper bays** every 60-120 m (each gap picked by the seed;
  `pinball_min_spacing` / `pinball_max_spacing` on the `Race` node). A bay is a short,
  wide, gentle board with two flippers at the bottom angled down to a centre gap.
- **A** fires the left flippers and **D** the right ones, in every bay at once. A flip
  knocks any marble on it (yours too) back up the board and across to the other side
  (`flipper_kick`, 5 m/s, harder toward the tip). The arms are always solid. Flips are
  unlimited for now. A marble nobody flips rolls off the flipper and out through the gap.
  Bays your own marble has passed stay still.
- The camera follows the **leader** (the first marble still racing). A new leader has to
  hold the lead for `leader_hold` (0.5 s) before the camera moves, and it then glides
  across over `camera_switch_time` (0.8 s). Arrow keys, < >, 1-8 or **Mine** watch a marble of your choice;
  Space or **Leader** goes back to following the leader.
- A flipper icon pulses at the top of the screen while the watched marble is within
  `flipper_warning` (3) seconds of a bay.
- Touch screens get a flipper pad in each bottom corner (`flipper_pads_always` or `--pads`
  shows them anywhere), and a gamepad's shoulder buttons and triggers flip too.
- No betting in this mode. `--autoflip` flips both sides every 1.3 s (for testing).

## Betting and seasons

Both are **off by default**: tick them on the `Race` node in `race/race.tscn`
(group "Betting and seasons"), or run with `--betting` / `--seasons`.

- **Betting** (`betting_enabled`): you start with 100 coins (saved in
  `user://wallet.cfg`). The setup page gets a **Bet** row: stake (No bet, 10, 25, 50,
  All in) on any marble. A win bet pays 6x the stake when that marble finishes 1st.
  `top3_bets_enabled` adds top-3 bets that pay 2x. The bet repeats every race until
  you change it; a race that is restarted or left gives the stake back. Below 10
  coins after a race you're topped up to 50. Your bet and coins show under the
  standings and on the end card.
- **Seasons** (`seasons_enabled`, `season_length` 10): every race's points go into a
  season table. After 10 races the marble with the most points is champion (shown on
  the end card), you get 100 coins if it was yours, and a new season starts.
- Numbers live in `race/betting.gd` (`Betting`).

## Standings panel options

Select the `HUD` node in `race/race.tscn` (group "Standings panel") to switch on any
of: round colour dots, an accent bar on your marble's row (and a light highlight on
the watched one), right-aligned monospace gaps, gaps as time behind the leader
("+1.2s") instead of metres, rows sliding to their new place, a rounded translucent
card, and gold/silver/bronze for the top three. All off is the original look; they
apply at once. `--standings_all` turns them all on.

## Sky and time of day

`world/sky.gdshader` is a light sky shader for every platform (web and phones too): a
gradient from horizon to zenith, a sun or moon disc with a glow, and stars at night,
with no TIME input so Godot only redraws it when a setting changes. `Daylight` sets the
sky, the sun's angle and colour and the ambient light from presets: **Match my clock**
(the default; blends Night, Morning, Midday and Golden hour by the player's local
time), Morning, Midday, Golden hour, Night, or Black (the old black sky). Pick it from
**Time of day** on the setup page or in Options (saved). `--time=N` sets it for one run.

## Marble looks

**Marbles made of** on the setup page changes every marble at once: Classic, Glass (see-through,
with a ribbon of colour inside), Steel (coloured, with bare brushed metal), Wood (stained,
with grain) or Radioactive (glows in its own colour). Looks only, and saved. Colours,
patterns and numbers stay. `--material=N` (0-4) sets it for one run.

Every marble is drawn by one shader, `marbles/marble_look.gdshaderinc` (used by
`marble.gdshader`, and by `marble_glass.gdshader` for the see-through one), with its own
material settings: colour, number (pool-ball style, in a white spot on two
sides), pattern (solid, striped, or banded with a thin white band and white
poles) and finish (glossy, matte or metallic). Metal gets a soft fake studio
reflection. The eight Classic looks are in `Marble.LOOKS`:

| # | Marble | Pattern | Finish |
| --- | --- | --- | --- |
| 1 | Red | solid | glossy |
| 2 | Orange | striped | matte |
| 3 | Yellow | solid | metallic |
| 4 | Green | striped | glossy |
| 5 | Teal | banded | metallic |
| 6 | Blue | solid | matte |
| 7 | Purple | striped | metallic |
| 8 | Pink | banded | glossy |

## How the marbles roll

Marbles are Jolt `RigidBody3D` spheres (radius 0.25 m, CCD on) rolling on the
track's collision meshes at 60 Hz with physics interpolation. All of them
are identical (unless marble stats are on), so who wins is down to bumps and bounces. `TrackFlow` adds small
hidden forces every physics tick:

- **Speed band.** Each piece type has a nominal speed (`TrackConst.SPEED_*`,
  the same numbers the generator uses for its time estimate, scaled by
  `TrackFlow.PACE`). Below it a marble is pushed along the track, harder the
  slower it is, so it gets up to speed quickly on gentle sections; above it,
  it's braked. This is with **pack pacing** on, which keeps races close to the length
  you picked. With it off (the default) gravity sets the speed, so race times vary more.
- **Switches and crossovers.** In the T-piece each marble is steered toward the
  route its switch handed it on arrival, so the pack splits up in turn with no
  gate in the way.
- **Race-place rules.** To stop the order settling, each place gets its own tweak
  (`TrackFlow.PLACE_*`), re-checked every `place_rules_interval`: 1st runs 6% slower; 2nd drifts
  right on straights; 3rd drifts left; 4th runs 6% faster; 5th drifts right on
  straights; 6th runs 2% faster and drifts left; 7th runs 4% faster; 8th drifts
  right and runs 6% faster. Drifts are a sideways push (1.4 m/s²) and are off in
  the funnel and in a splitter's T-piece. A marble tucked in close behind another
  gets a 4% slipstream boost. Drift pushing into a nearby wall fades out over the
  last 0.45 m (drift away from a wall is left alone), and a marble riding high up a
  side wall is pulled back in and down, so drift can't carry a marble over the top.
  On diverter boards the wall is 0.35 m higher where each diverter meets it.
- **Pinball kicks.** Bumpers and kickers give a sideways shove on contact; the
  part that would send a marble back up the board is dropped, so marbles are
  deflected, never bounced back and forth. The same one can't kick a marble again for
  0.3 s of race time.
- **Funnel.** For the first 9-14 s in the bowl (per funnel) marbles are held at
  orbit speed so the pack laps the rim together and knocks each other about;
  then marbles are leaned inward on the bowl's flat outer ring and their
  orbit speed is braked more nearer the hole, so they spiral in and drop through;
  falling through the hole they're kept over the catch chute.
  Within 1 m of the hole is a drain zone where every catch-up rule is off (place
  speed, slipstream, drift, speed push, jam nudges): marbles just spin round and
  drop, with a gentle pull towards the hole. In a bowl the whole path is searched
  when locating a marble, so it can't latch onto the hole's drop section.
- **Checkpoints.** A marble that leaves the track for 0.75 s, falls, or makes no
  progress for 5 s is put back at the start of its piece. A marble reset twice
  on one piece goes to the next piece instead, so every race finishes.
- After the finish line marbles coast into the run-out bay at walking pace.

Race checks (headless, as fast as the CPU allows):

```sh
godot --headless --fixed-fps 60 --path . res://race/race.tscn -- --seed=3 --length=3 --autostart --report
```

prints every marble's time, points and resets, the measured average speed per
piece type, and how many marbles took each switch route, then exits with code 1
if a marble didn't finish or there were more than 4 resets (`--max_resets=N`). Add
`--timescale=8` to watch a race (or take a `--shot`) faster.

## Audio

- New contacts play an impact sound scaled by how hard they hit: marble on marble
  (clack), pegs and corner ridges, diverters, the funnel bowl, the channel and the start
  gate. There is no rolling loop (removed after playtesting). Collision shapes
  carry an `sfx` meta tag that picks the sound (`Marble.surface_kind`).
- Countdown beeps (3, 2, 1), a go cue when the
  gate drops, a bell for the first marble home, a chime when your marble finishes, and a
  short jingle on the results.
- A 16-bar music loop plays throughout, quieter outside the race itself.
- Buses: Master (with a limiter) -> Music, SFX, UI. The `AudioSettings` autoload sets
  and saves a 0-1 volume and mute per bus (`user://audio.cfg`), set on the options
  screen.
- All sounds come from `tools/audio/make_sounds.py` (numpy + ffmpeg). Rebuild them with
  `python3 tools/audio/make_sounds.py`.

## Checks

The checks run on your own machine:

- **Windows:** drag the Godot `.exe` onto `tools/run_checks.bat`.
- **macOS, Linux:** run `tools/run_checks.sh /path/to/godot`.

The path can be left out if `godot` is on the PATH or the `GODOT` environment variable
is set. Close the Godot editor first, since the first step re-imports the project. After
a minute or two it prints a summary to copy (also in `build/checks/summary.txt`, with a
log for every check next to it):

- every scene loads with no script errors or warnings;
- the self test (`tools/self_test.gd`) passes;
- 25 seeds of each race length give valid tracks;
- timed test races at 1 and 3 minutes, with 4, 8 and 32 marbles and in Pinball mode:
  every marble finishes with few resets, and a race at double `race_speed`, or run after
  another race, gives exactly the same result;
- a Daily Race and a whole knockout run to the end.

Add `--full` for 200 seeds per length, 5 and 10 minute races, pack pacing and more. It
all runs headless, so it can't catch shader errors or anything that only looks wrong.

To run one check by hand:

```sh
godot --headless --import                       # once, builds the class cache
godot --headless -s res://tools/self_test.gd
godot --headless -s res://tools/validate_tracks.gd -- --seeds=1000 --lengths=1,3,5,10
godot --headless -s res://tools/build_benchmark.gd -- --seed=1 --length=10
```

The validator checks every route of every piece: connectors match in position
and heading, samples are at most 0.25 m apart, every sample descends at 3
degrees or more, no two pieces overlap (with vertical clearance where they
pass over each other), crossover routes keep 1 m between passes, and the
estimated time is within 10% of the target.

## Not done yet

- Export presets exist for Windows, Android and Web. The Windows and Android exports
  haven't been checked.
- Marbles collide with each other; turning that off is a one-line change if it
  races better.
- The chase camera can pass through track above the marble on tightly stacked
  sections.
- Meshes and collision are built per piece in GDScript; fine on PC, to be
  measured on phone and web.

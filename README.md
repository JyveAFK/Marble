# Marble Roller

Pick one of 8 marbles and watch them race down a track generated from a seed.
Built with Godot 4.7 (GDScript, Jolt physics). The plan lives in the project's
development plan doc; this repo currently covers **M0 (project setup)** and
**M1 (map generation)**.

## Running it

Open the folder in Godot 4.7.x and press Play. The main scene is the track debug
screen:

- Type a seed (numbers or any text) or press **Random**, pick a race length
  (1, 3, 5 or 10 minutes), and press **Regenerate**.
- **Overview** frames the whole track, **Ride** follows the centerline (with the
  track's banking), **Fly** is a free camera: hold right mouse and use WASD,
  Q/E for down/up, Shift to go faster, the wheel to change speed. On touch
  screens, drag to look. `+`/`-` change ride speed, `R` ride, `O` overview,
  `H` hides the panel, `F3` hides the FPS/seed overlay.
- The **Whole track / Piece** menu shows a single obstacle on its own, so each
  piece type can be inspected (it's shaped by the current seed).

`tools/test_sphere.tscn` is the M0 smoke scene: a ball rolling down a ramp,
for checking each export target runs rendering and physics.

## Layout

| Folder | What's in it |
| --- | --- |
| `track/generator/` | Pure-logic generator: `TrackGenerator`, `CurveBuilder`, `ObstacleBuilder`, `TrackValidator`, data classes (`PieceSpec`, `TrackPath`, `TrackLayout`, `RaceConfig`) and shared rules in `TrackConst`. No nodes, runs headless. |
| `track/pieces/` | `TrackPiece` (the piece contract), `PieceBuilder` (spec to nodes), `ChannelMesh` (channel sweep and funnel mesh), `RouteSwitch` (toggle and sweep switch logic). |
| `track/` | `TrackBuilder` (builds a layout a few pieces per frame), `TrackMaterials` (plastic palette). |
| `camera/` | `DebugCamera` (fly, ride, overview). |
| `ui/` | Track debug screen, `DebugOverlay` autoload (FPS, physics time, seed). |
| `tools/` | Headless validation, self tests, build benchmark, M0 test scene. |
| `marbles/`, `audio/` | Empty until M2 and M3. |

## How generation works

1. A `RandomNumberGenerator` is seeded from the race seed. Same seed, same track.
2. The seed gives every obstacle type a weight; about 30% of the time a type's
   weight is zero, so some tracks have none of it while others have several.
3. After the start gate (8 lanes, release gate, spawn markers), the generator
   alternates 1 to 3 curve pieces (straight, drop, S-bend, banked turn,
   corkscrew, spiral) with one obstacle (peg board, diverter board, funnel
   spiral, wavy channel, alternating toggle, one-off toggle, crossover,
   three-way crossover).
4. Each piece is snapped to the previous exit and checked against everything
   placed so far with a spatial hash; a clash means up to 10 retries, then
   backing up a piece. Far from the origin, turns lean back toward it, so the
   track coils downward rather than wandering.
5. Pieces are added until the estimated time reaches the target, then a final
   straight lands the total on the target and the finish gate (finish line
   sensor, arch, collection tray) closes the track.
6. The whole track is moved so it's centred on the origin.

Every connector is straight, unbanked and at the 4 degree base grade, so pieces
always join cleanly. Times use nominal speeds per piece type for now; M2
replaces them with measured values.

### Obstacles in this first version

- **Toggle switches** and the **three-way crossover** have a `RouteSwitch`: a
  gate blocks every route but the open one, and a sensor on each route reports
  marbles going through. Alternating flips every marble; one-off starts on the
  slightly longer route and flips once for good; the three-way switch sweeps
  1, 2, 3, 2, 1...
- **Crossovers** split at a T into 2 (or 3) routes. Routes that pass underneath
  drop first, routes that pass over drop at the end, so they cross with clear
  headroom and merge at the same height. Every route keeps descending.
- **Funnel**: marbles enter tangentially, spiral down a cone (the centerline is
  a constant-grade log spiral), drop through the centre hole into a catch
  chute below and leave in a seeded direction.

## Checks

```sh
godot --headless --import                       # once, builds the class cache
godot --headless -s res://tools/self_test.gd    # validator catches bad tracks; switch sequences
godot --headless -s res://tools/validate_tracks.gd -- --seeds=1000 --lengths=1,3,5,10
godot --headless -s res://tools/build_benchmark.gd -- --seed=1 --length=10
```

The validator checks every route of every piece: connectors match in position
and heading, samples are at most 0.25 m apart, every sample descends at 3
degrees or more, no two pieces overlap (with vertical clearance where they
pass over each other), crossover routes keep 1 m between passes, and the
estimated time is within 10% of the target. The same checks run in GitHub
Actions on every pull request (200 seeds per length).

## Not done yet

- Export presets exist for Windows, Android and Web, but nobody has exported
  and run them yet (needs export templates and the Android SDK on a dev machine).
- The funnel, crossovers and switches are first versions: geometry is generated
  in code, and they'll need tuning once marbles roll in M2 (gate timing when a
  marble sits on a gate, hole sizes, the funnel entry ledge).
- Meshes and collision are built per piece in GDScript; fine on PC, to be
  measured on phone and web.

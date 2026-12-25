class_name TrackConst
extends RefCounted
## Shared dimensions and rules for every track piece. Units are metres and radians
## unless a name says _DEG.

const MARBLE_RADIUS := 0.25
## Inner half width of the standard channel. Every connector uses this width.
const CHANNEL_HALF_WIDTH := 0.9
const WALL_HEIGHT := 0.6
const WALL_THICKNESS := 0.15
const FLOOR_THICKNESS := 0.15
const CORNER_RADIUS := 0.3
const OUTER_HALF_WIDTH := CHANNEL_HALF_WIDTH + WALL_THICKNESS

## Grade at every connector, so pieces always join with matching slopes.
const BASE_GRADE_DEG := 4.0
## The downhill guarantee: no centerline sample may be flatter than this.
const MIN_GRADE_DEG := 3.0
## Centerlines are sampled at this spacing (the validator checks every sample).
const SAMPLE_STEP := 0.25

## Overlap rules between pieces. A channel occupies [y - BODY_BELOW, y + BODY_ABOVE]
## around its floor centerline; two bodies must keep VERTICAL_GAP between them,
## or be HORIZONTAL_MARGIN apart sideways.
const BODY_BELOW := 0.3
const BODY_ABOVE := 0.7
const VERTICAL_GAP := 1.2
const HORIZONTAL_MARGIN := 0.6
## Samples closer than this along the track are neighbours and never conflict.
const ADJACENT_EXCLUSION := 10.0

## Multi-route pieces (toggle switches and crossovers).
const ROUTE_HALF_WIDTH := 0.7
const ROUTE_SPACING := 1.75
## Vertical floor-to-floor clearance where two routes inside a crossover pass over each other.
const ROUTE_VERTICAL_CLEARANCE := 1.0

## Nominal speeds for M1 time estimates (replaced by a measured table in M2).
const SPEED_CURVE := 3.2
const SPEED_DROP := 4.5
const SPEED_BOARD := 2.0
const SPEED_ROUTES := 2.6
const SPEED_WAVY := 2.8
const SPEED_FUNNEL := 2.2


static func base_grade() -> float:
	return deg_to_rad(BASE_GRADE_DEG)


static func forward(heading: float) -> Vector3:
	return Vector3(TrackMath.cos(heading), 0.0, TrackMath.sin(heading))


static func right(heading: float) -> Vector3:
	return Vector3(-TrackMath.sin(heading), 0.0, TrackMath.cos(heading))


## Unit tangent for a horizontal heading and a downhill grade (radians, positive = down).
static func tangent(heading: float, grade: float) -> Vector3:
	return Vector3(TrackMath.cos(heading) * TrackMath.cos(grade), -TrackMath.sin(grade), TrackMath.sin(heading) * TrackMath.cos(grade))


static func heading_of(t: Vector3) -> float:
	return TrackMath.atan2(t.z, t.x)


static func sstep(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## 0 at both ends, 1 in the middle, smooth ramps of fraction q at each end.
static func plateau(u: float, q: float) -> float:
	return sstep(u / q) * sstep((1.0 - u) / q)


static func wrap_angle(a: float) -> float:
	return wrapf(a, -PI, PI)

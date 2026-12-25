class_name TrackMath
extends RefCounted
## Sine, cosine and friends that give exactly the same bits on every system. The built-in
## ones come from each system's own maths library, and a difference in the last digit moves
## a wall by a hair, which is enough to send a race another way. These use only + - * /,
## which every processor rounds the same.
##
## Anything that decides where the track or its colliders go must use these, and basis_y
## instead of Basis(axis, angle), so the Daily Race matches on every PC and browser.
## (The polynomials are fdlibm's.)

const _HALF_PI_HI := 1.57079632673412561417
const _HALF_PI_LO := 6.07710050650619224932e-11


static func sin(x: float) -> float:
	var k := floorf(x / (PI * 0.5) + 0.5)
	var r := (x - k * _HALF_PI_HI) - k * _HALF_PI_LO
	match posmod(int(k), 4):
		0:
			return _sin_kernel(r)
		1:
			return _cos_kernel(r)
		2:
			return -_sin_kernel(r)
	return -_cos_kernel(r)


static func cos(x: float) -> float:
	var k := floorf(x / (PI * 0.5) + 0.5)
	var r := (x - k * _HALF_PI_HI) - k * _HALF_PI_LO
	match posmod(int(k), 4):
		0:
			return _cos_kernel(r)
		1:
			return -_sin_kernel(r)
		2:
			return -_cos_kernel(r)
	return _sin_kernel(r)


static func tan(x: float) -> float:
	return TrackMath.sin(x) / TrackMath.cos(x)


static func atan(x: float) -> float:
	if x < 0.0:
		return -TrackMath.atan(-x)
	if x > 1.0:
		return PI * 0.5 - TrackMath.atan(1.0 / x)
	# Halve the angle twice, then a short series.
	var t := x / (1.0 + sqrt(1.0 + x * x))
	t = t / (1.0 + sqrt(1.0 + t * t))
	var z := t * t
	var s := 0.0
	for k in range(12, -1, -1):
		s = (1.0 if k % 2 == 0 else -1.0) / float(2 * k + 1) + z * s
	return 4.0 * t * s


static func atan2(y: float, x: float) -> float:
	if x == 0.0 and y == 0.0:
		return 0.0
	if absf(y) > absf(x):
		return (PI * 0.5 if y > 0.0 else -PI * 0.5) - TrackMath.atan(x / y)
	var a := TrackMath.atan(y / x)
	if x > 0.0:
		return a
	return a + PI if y >= 0.0 else a - PI


static func exp(x: float) -> float:
	# e^x = (e^(x / 2^n))^(2^n), with x / 2^n small enough for a short series.
	var n := 0
	var r := x
	while absf(r) > 0.125:
		r *= 0.5
		n += 1
	var s := 1.0
	for k in range(12, 0, -1):
		s = 1.0 + r / float(k) * s
	for i in n:
		s *= s
	return s


## Basis(Vector3.UP, angle).
static func basis_y(angle: float) -> Basis:
	var c := TrackMath.cos(angle)
	var s := TrackMath.sin(angle)
	return Basis(Vector3(c, 0.0, -s), Vector3.UP, Vector3(s, 0.0, c))


static func _sin_kernel(r: float) -> float:
	var z := r * r
	return r + r * z * (-1.66666666666666324348e-01 + z * (8.33333333332248946124e-03
		+ z * (-1.98412698298579493134e-04 + z * (2.75573137070700676789e-06
		+ z * (-2.50507602534068634195e-08 + z * 1.58969099521155010221e-10)))))


static func _cos_kernel(r: float) -> float:
	var z := r * r
	return 1.0 - 0.5 * z + z * z * (4.16666666666666019037e-02 + z * (-1.38888888888741095749e-03
		+ z * (2.48015872894767294178e-05 + z * (-2.75573143513906633035e-07
		+ z * (2.08757232129817482790e-09 + z * -1.13596475577881948265e-11)))))

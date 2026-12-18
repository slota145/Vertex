class_name EnemyLimbIK
extends RefCounted
## Proceduralne pozy wrogów z kończynami (strażnik, pies): IK dwóch członów i obroty członów modelu.
## Modele z Blendera mają człony z originem w stawie i bez obrotu w spoczynku, więc spoczynkowy kierunek
## członu (od stawu do następnego stawu) i jego „bok” wystarczą, żeby ustawić go w dowolnej pozie.


## Staw pośredni (kolano, łokieć) dla członów `l1`, `l2` od `root` do `target`; `pole` = kierunek, w który
## ma wystawać staw. Cel poza zasięgiem jest przyciągany (kończyna prosta).
static func two_bone(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var to: Vector3 = target - root
	var dist: float = clampf(to.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.0005)
	var dir: Vector3 = to.normalized() if to.length_squared() > 1e-8 else Vector3.DOWN
	var along: float = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var height: float = sqrt(maxf(l1 * l1 - along * along, 0.0))
	var bend: Vector3 = pole - dir * pole.dot(dir)
	if bend.length_squared() < 1e-6:
		bend = dir.cross(Vector3.RIGHT)
	return root + dir * along + bend.normalized() * height


## Obrót, który przenosi spoczynkowy kierunek członu `rest_dir` na `dir`, a `rest_side` możliwie na `side`.
static func aim(rest_dir: Vector3, rest_side: Vector3, dir: Vector3, side: Vector3) -> Basis:
	return _frame(dir, side) * _frame(rest_dir, rest_side).transposed()


## Transformacja członu w układzie wroga: staw w `from`, kierunek do `to`, bok możliwie `side`.
static func bone(from: Vector3, to: Vector3, rest_dir: Vector3, rest_side: Vector3, side: Vector3) -> Transform3D:
	return Transform3D(aim(rest_dir, rest_side, (to - from).normalized(), side), from)


## Płynne przejście transformacji (pozycja liniowo, obrót sferycznie).
static func blend(a: Transform3D, b: Transform3D, t: float) -> Transform3D:
	var q: Quaternion = a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), t)
	return Transform3D(Basis(q), a.origin.lerp(b.origin, t))


## Obrót z kątów (radiany): odchylenie (Y), pochylenie (X), przechył (Z).
static func ypr(yaw: float, pitch: float, roll: float = 0.0) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)


static func _frame(dir: Vector3, side: Vector3) -> Basis:
	var u: Vector3 = dir.normalized()
	var v: Vector3 = side - u * side.dot(u)
	if v.length_squared() < 1e-6:
		v = u.cross(Vector3.FORWARD if absf(u.y) > 0.9 else Vector3.UP)
	v = v.normalized()
	return Basis(u, v, u.cross(v))

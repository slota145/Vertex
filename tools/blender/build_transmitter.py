"""Builds the corporate transmitter (concepts E11/E11b) and the data core from code.

    xvfb-run -a blender -b -P tools/blender/build_transmitter.py -- [--render dir]

Output: assets/models/enemies/transmitter.glb and assets/models/enemies/data_core.glb.
Same conventions as tools/blender/build_mech.py (front = +Y, up = +Z, origin at the feet).
Transmitter top-level objects = hit parts of `scripts/contracts/transmitter_enemy.gd`:
  base (plinth with the mast stump and lower collar), mast (from the break point up, upper collar),
  dish (turntable, yaw pivot) -> dish_head (tilt hinge) -> tip (empty at the antenna tip).
Data core: one object `data_core` centred at the origin (frame + glowing cube); materials
data_glow / data_glass are driven from `scripts/contracts/data_core.gd`.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_mech as kit  # noqa: E402
from build_mech import Part, beam, collect, cube, cyl, empty, lathe, prism, xform  # noqa: E402

OUT = os.path.join(kit.ROOT, "assets/models/enemies/transmitter.glb")
CORE_OUT = os.path.join(kit.ROOT, "assets/models/enemies/data_core.glb")
MAST_BREAK = 1.75
DISH_PIVOT = (0.0, 0.0, 3.2)
DISH_HINGE = (0.0, 0.0, 3.42)
DISH_TILT = -28.0


def octagon(half: float, cut: float) -> list:
	return [(-half + cut, -half), (half - cut, -half), (half, -half + cut), (half, half - cut), (half - cut, half),
		(-half + cut, half), (-half, half - cut), (-half, -half + cut)]


def around(piece_fn, mat: str, part: Part, count: int = 4, offset: float = 0.0) -> None:
	"""Adds the same piece rotated about the Z axis `count` times."""
	for k in range(count):
		part.add(xform(piece_fn(), (0.0, 0.0, 0.0), (0.0, 0.0, offset + k * 360.0 / count)), mat)


def collar(p: Part, z: float, h: float) -> None:
	"""Mast collar: dark band with white corner blocks and a dark plate on each face."""
	p.add(cube((0.0, 0.0, z), (0.5, 0.5, h), 0.02), "dark")
	around(lambda: cube((0.25, 0.25, z), (0.18, 0.18, h + 0.05), 0.035), "body", p, 4, 0.0)
	around(lambda: cube((0.0, 0.265, z), (0.22, 0.04, h * 0.6), 0.01), "joint", p)


def build_base() -> object:
	b = Part("base", (0.0, 0.0, 0.6))
	b.add(prism(octagon(0.9, 0.26), "z", 0.0, 0.1, 0.02), "dark")
	b.add(prism(octagon(0.74, 0.24), "z", 0.1, 0.86, 0.05), "body")
	b.add(prism(octagon(0.56, 0.18), "z", 0.86, 1.0, 0.03), "dark")
	# Corner feet and wedge brackets on the diagonals.
	around(lambda: cube((0.66, 0.0, 0.14), (0.2, 0.3, 0.2), 0.03, top=(0.6, 0.8), top_shift=(-0.03, 0.0)), "body",
		b, 4, 45.0)
	around(lambda: cube((0.74, 0.0, 0.07), (0.1, 0.16, 0.1), 0.015), "dark", b, 4, 45.0)
	# Each face: inset panel with a cyan hexagonal frame (two slanted bars + a bottom light).
	for k in range(4):
		rot = (0.0, 0.0, k * 90.0)
		b.add(xform(cube((0.0, 0.745, 0.48), (0.46, 0.03, 0.5), 0.02), (0, 0, 0), rot), "joint")
		for s in (-1.0, 1.0):
			b.add(xform(cube((s * 0.27, 0.755, 0.5), (0.03, 0.02, 0.36), 0.0, rot=(0.0, s * 18.0, 0.0)), (0, 0, 0), rot),
				"glow")
		b.add(xform(cube((0.0, 0.755, 0.2), (0.22, 0.02, 0.04), 0.0), (0, 0, 0), rot), "glow")
		b.add(xform(cube((0.0, 0.62, 0.9), (0.2, 0.12, 0.1), 0.015), (0, 0, 0), rot), "dark")
		b.add(xform(cube((0.0, 0.68, 0.92), (0.06, 0.02, 0.03), 0.0), (0, 0, 0), rot), "glow")
	# Mast socket, stump and the lower collar.
	b.add(cyl((0.0, 0.0, 1.06), "z", 0.25, 0.12, 16, 0.015), "joint")
	around(lambda: cube((0.15, 0.15, 1.36), (0.1, 0.1, 0.5), 0.015), "body", b)
	b.add(cube((0.0, 0.0, 1.36), (0.2, 0.2, 0.5), 0.0), "dark")
	collar(b, 1.62, 0.2)
	b.add(cube((0.0, 0.0, 1.74), (0.26, 0.26, 0.04), 0.008), "recess")
	# Cables from the base into the mast.
	for s in (-1.0, 1.0):
		pts = [(s * 0.42, -0.36, 0.95), (s * 0.3, -0.26, 1.2), (s * 0.24, -0.2, 1.48)]
		for p0, p1 in zip(pts, pts[1:]):
			b.add(beam(p0, p1, 0.04), "dark")
	return b.make()


def build_mast() -> object:
	m = Part("mast", (0.0, 0.0, MAST_BREAK))
	z0, z1 = MAST_BREAK, 3.1
	zc, h = (z0 + z1) * 0.5, z1 - z0
	for s in (-1.0, 1.0):
		m.add(cube((s * 0.15, 0.0, zc), (0.1, 0.34, h), 0.025), "body")
		m.add(cube((s * 0.205, 0.09, zc + 0.3), (0.02, 0.03, 0.16), 0.0), "glow")
		m.add(cube((s * 0.205, 0.09, zc - 0.35), (0.02, 0.03, 0.16), 0.0), "glow")
	m.add(cube((0.0, 0.0, zc), (0.16, 0.16, h), 0.0), "dark")
	# X bracing on the front and back faces.
	for y in (-0.14, 0.14):
		zs = [z0 + 0.05, z0 + 0.4, z0 + 0.75, z0 + 1.1]
		for za, zb in zip(zs, zs[1:]):
			m.add(beam((-0.1, y, za), (0.1, y, zb), 0.03, 0.02), "dark")
			m.add(beam((0.1, y, za), (-0.1, y, zb), 0.03, 0.02), "dark")
	collar(m, 2.98, 0.22)
	m.add(cyl((0.0, 0.0, 3.14), "z", 0.21, 0.08, 16, 0.01), "dark")
	return m.make()


def build_dish() -> object:
	d = Part("dish", DISH_PIVOT)
	d.add(cyl((0.0, 0.0, 3.22), "z", 0.19, 0.06, 16, 0.01), "joint")
	d.add(cube((0.0, 0.0, 3.28), (0.3, 0.18, 0.08), 0.02), "dark")
	for s in (-1.0, 1.0):
		d.add(cube((s * 0.15, 0.0, 3.38), (0.06, 0.16, 0.24), 0.015), "dark")
		d.add(cyl((s * 0.19, 0.0, 3.42), "x", 0.06, 0.04, 12), "joint")
	dish = d.make()

	hx, hy, hz = DISH_HINGE
	head = Part("dish_head", DISH_HINGE)
	head.add(cyl((0.0, 0.0, hz), "x", 0.07, 0.26, 12, 0.008), "joint")
	head.add(cyl((0.0, 0.0, hz + 0.08), "z", 0.12, 0.1, 14, 0.01), "dark")
	bowl = [(0.06, 0.1), (0.3, 0.14), (0.52, 0.22), (0.68, 0.35), (0.71, 0.35), (0.7, 0.31), (0.5, 0.18),
		(0.28, 0.1), (0.06, 0.07)]
	head.add(lathe(bowl, 28, (0.0, 0.0, hz)), "body")
	head.add(lathe([(0.68, 0.352), (0.715, 0.352), (0.715, 0.33)], 28, (0.0, 0.0, hz)), "dark")
	head.add(cyl((0.0, 0.0, hz + 0.5), "z", 0.035, 0.42, 8), "dark")
	head.add(cyl((0.0, 0.0, hz + 0.32), "z", 0.07, 0.06, 10, 0.008), "joint")
	for k in range(4):
		a = k * math.pi * 0.5 + math.pi * 0.25
		head.add(beam((0.6 * math.cos(a), 0.6 * math.sin(a), hz + 0.3), (0.0, 0.0, hz + 0.62), 0.025), "dark")
	head.add(cyl((0.0, 0.0, hz + 0.77), "z", 0.035, 0.12, 8, 0.0, r2=0.022), "glow")
	head.add(cyl((0.0, 0.0, hz + 0.7), "z", 0.05, 0.03, 8), "joint")
	obj = head.make(dish)
	empty("tip", (0.0, 0.0, hz + 0.84), obj)
	obj.rotation_euler = (math.radians(DISH_TILT), 0.0, 0.0)
	return dish


def build_transmitter() -> list:
	objs = []
	for o in (build_base(), build_mast(), build_dish()):
		objs += collect(o)
	return objs


def build_data_core() -> list:
	c = Part("data_core", (0.0, 0.0, 0.0))
	h = 0.25
	c.add(cube((0.0, 0.0, 0.0), (0.3, 0.3, 0.3), 0.06), "data_glow")
	c.add(cube((0.0, 0.0, 0.0), (0.44, 0.44, 0.44), 0.0), "data_glass")
	corners = [(x, y, z) for x in (-h, h) for y in (-h, h) for z in (-h, h)]
	for a in corners:
		for b in corners:
			diff = sum(1 for i in range(3) if a[i] != b[i])
			if diff == 1 and a < b:
				c.add(beam(a, b, 0.05, bevel=0.01), "dark")
	for p in corners:
		c.add(cube(p, (0.1, 0.1, 0.1), 0.025), "body")
	return [c.make()]


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	kit.reset_scene()
	kit.MAT["data_glow"] = kit.make_mat("data_glow", "4dffa0", 0.0, 0.3, 5.0)
	kit.MAT["data_glass"] = kit.make_mat("data_glass", "6dffc0", 0.0, 0.1, 1.0, alpha=0.3)
	objs = build_transmitter()
	if "--render" in argv:
		kit.render(argv[argv.index("--render") + 1], objs, "transmitter", 4.2)
	kit.export(objs, OUT)
	for o in objs:
		o.hide_set(True)
		o.hide_render = True
	core = build_data_core()
	if "--render" in argv:
		kit.render(argv[argv.index("--render") + 1], core, "data_core", 0.6)
	kit.export(core, CORE_OUT)


if __name__ == "__main__":
	main()

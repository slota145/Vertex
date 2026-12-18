"""Buduje model psa (koncepty E2, E2b, E2c) -> assets/models/enemies/hound.glb.

    xvfb-run -a blender -b -P tools/blender/build_hound.py -- [--out plik.glb] [--render katalog]

Obiekty najwyższego poziomu = części trafień z `scripts/enemies/hound_enemy.gd`:
  torso  (origin w środku tułowia) -> neck (nasada szyi), tail_1 -> tail_2 -> tail_3 (ogon, ozdoba)
  head   (origin u nasady głowy) -> jaw (zawias żuchwy)
  leg_fl / leg_fr (bark) -> leg_f?_lower (łokieć) -> leg_f?_paw (nadgarstek)
  leg_bl / leg_br (biodro) -> leg_b?_lower (kolano) -> leg_b?_paw (staw skokowy: śródstopie i łapa)
Pozycja spoczynkowa = stanie (koncept E2, bok). Chód, galop, przysiad i skok liczy kod (IK nóg).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import limb_kit as lk  # noqa: E402
from limb_kit import bm_box, bm_cyl, bm_hull, piece, pts, rect_x, rect_y, rect_z, side_joint, side_piece  # noqa: E402
from mathutils import Vector  # noqa: E402

DEFAULT_OUT = os.path.join(lk.ROOT, "assets/models/enemies/hound.glb")

BODY = (0.0, 0.0, 0.72)
NECK = (0.0, 0.42, 0.84)
HEAD = (0.0, 0.58, 0.95)
JAW = (0.0, 0.63, 0.89)
TAIL = [(0.0, -0.53, 0.84), (0.0, -0.69, 0.87), (0.0, -0.85, 0.86)]
TAIL_END = (0.0, -1.02, 0.80)
LEG_X = 0.2
# Stawy przedniej nogi (y, z): bark, łokieć, nadgarstek, środek łapy; tylnej: biodro, kolano, staw skokowy, łapa.
FRONT = [(0.38, 0.70), (0.31, 0.42), (0.35, 0.13), (0.40, 0.0)]
HIND = [(-0.38, 0.70), (-0.27, 0.44), (-0.43, 0.20), (-0.36, 0.0)]


# --- tułów, szyja, ogon ---------------------------------------------------------------------

def build_torso():
	p = [
		# klatka piersiowa (głęboka z przodu) i zad
		piece(bm_hull(rect_y(0.5, -0.13, 0.13, 0.63, 0.88, 0.05), rect_y(0.36, -0.18, 0.18, 0.52, 0.92, 0.08),
			rect_y(0.12, -0.17, 0.17, 0.57, 0.91, 0.07)), "body", 0.01),
		piece(bm_hull(rect_y(-0.2, -0.16, 0.16, 0.6, 0.91, 0.06), rect_y(-0.44, -0.165, 0.165, 0.6, 0.9, 0.07),
			rect_y(-0.56, -0.11, 0.11, 0.68, 0.86, 0.05)), "body", 0.01),
		# talia: ciemny kręgosłup z żebrami
		piece(bm_hull(rect_y(0.16, -0.12, 0.12, 0.6, 0.86, 0.04), rect_y(-0.24, -0.11, 0.11, 0.62, 0.85, 0.04)), "dark", 0.0),
	]
	for i, y in enumerate((0.08, -0.02, -0.12)):
		p.append(piece(bm_hull(rect_y(y + 0.035, -0.14 + i * 0.005, 0.14 - i * 0.005, 0.6, 0.86, 0.05),
			rect_y(y - 0.035, -0.135, 0.135, 0.61, 0.855, 0.05)), "metal", 0.004))
	# płyty na grzbiecie
	for y, w in ((0.06, 0.15), (-0.08, 0.14), (-0.2, 0.15)):
		p.append(piece(bm_hull(rect_z(0.9, -w / 2, w / 2, y - 0.05, y + 0.05, 0.02),
			rect_z(0.93, -w / 2 + 0.02, w / 2 - 0.02, y - 0.04, y + 0.04, 0.015)), "body", 0.004))
	for s in (1.0, -1.0):
		p.append(side_piece(bm_box((0.181, 0.22, 0.6), (0.008, 0.16, 0.014)), "glow", s, 0.0))
		p.append(side_piece(bm_box((0.168, -0.33, 0.82), (0.008, 0.12, 0.012)), "glow", s, 0.0))
		# gniazda nóg (ciemne tarcze pod osłonami)
		p.append(side_piece(bm_cyl((0.17, 0.38, 0.7), "x", 0.09, 0.05, 12), "dark", s, 0.0))
		p.append(side_piece(bm_cyl((0.17, -0.38, 0.7), "x", 0.095, 0.05, 12), "dark", s, 0.0))
	# anteny na grzbiecie (E2)
	p.append(piece(bm_cyl((0.04, -0.02, 1.0), "z", 0.007, 0.16, 6, 0.004), "dark", 0.0))
	p.append(piece(bm_cyl((0.04, -0.02, 0.93), "z", 0.02, 0.03, 8), "metal", 0.0))
	p.append(piece(bm_cyl((-0.035, -0.1, 0.97), "z", 0.006, 0.1, 6, 0.004), "dark", 0.0))
	torso = lk.segment("torso", p, BODY)

	neck = [
		piece(bm_hull(rect_y(0.36, -0.085, 0.085, 0.72, 0.9, 0.03), rect_y(0.6, -0.07, 0.07, 0.83, 0.99, 0.03)), "dark", 0.0),
		piece(bm_hull(pts((-0.075, 0.4, 0.88), (0.075, 0.4, 0.88), (-0.075, 0.5, 0.93), (0.075, 0.5, 0.93),
			(-0.06, 0.4, 0.92), (0.06, 0.4, 0.92), (-0.06, 0.5, 0.97), (0.06, 0.5, 0.97))), "body", 0.006),
		piece(bm_hull(pts((-0.065, 0.5, 0.93), (0.065, 0.5, 0.93), (-0.065, 0.59, 0.97), (0.065, 0.59, 0.97),
			(-0.05, 0.5, 0.97), (0.05, 0.5, 0.97), (-0.05, 0.59, 1.01), (0.05, 0.59, 1.01))), "body", 0.006),
	]
	for s in (1.0, -1.0):
		neck.append(side_piece(bm_hull(pts((0.08, 0.4, 0.8), (0.08, 0.56, 0.9), (0.088, 0.4, 0.8), (0.088, 0.56, 0.9),
			(0.08, 0.4, 0.812), (0.08, 0.56, 0.912))), "glow", s, 0.0))
	lk.segment("neck", neck, NECK, torso)

	parent = torso
	ends = TAIL[1:] + [TAIL_END]
	for i, (a, b) in enumerate(zip(TAIL, ends)):
		r0, r1 = 0.032 - i * 0.007, 0.026 - i * 0.007
		ta, tb = Vector(a), Vector(b)
		seg = [
			piece(bm_hull([v + ta for v in rect_y(0.0, -r0, r0, -r0, r0, r0 * 0.4)],
				[v + tb for v in rect_y(0.0, -r1, r1, -r1, r1, r1 * 0.4)]), "body" if i < 2 else "dark", 0.003),
			piece(bm_cyl(a, "x", r0 * 0.9, r0 * 2.6, 8), "dark", 0.0),
		]
		if i == 2:
			seg.append(piece(bm_hull([v + tb for v in rect_y(0.0, -r1, r1, -r1, r1, 0.0)],
				pts((b[0], b[1] - 0.08, b[2] - 0.03))), "body", 0.0))
		parent = lk.segment(f"tail_{i + 1}", seg, a, parent)
	return torso


# --- głowa ----------------------------------------------------------------------------------

def build_head():
	p = [
		piece(bm_hull(rect_y(0.55, -0.095, 0.095, 0.85, 1.04, 0.04), rect_y(0.66, -0.105, 0.105, 0.87, 1.045, 0.045),
			rect_y(0.75, -0.075, 0.075, 0.885, 1.0, 0.03)), "body", 0.008),
		# pysk (górna szczęka) zwężający się do nosa
		piece(bm_hull(rect_y(0.72, -0.068, 0.068, 0.885, 0.99, 0.025), rect_y(0.9, -0.036, 0.036, 0.895, 0.945, 0.012)), "body", 0.006),
		piece(bm_hull(rect_y(0.9, -0.03, 0.03, 0.9, 0.945, 0.01), rect_y(0.93, -0.02, 0.02, 0.905, 0.935, 0.006)), "dark", 0.0),
		piece(bm_hull(rect_y(0.64, -0.07, 0.07, 0.87, 0.895, 0.01), rect_y(0.89, -0.033, 0.033, 0.888, 0.9, 0.005)), "metal", 0.0),
		# brwi nad oczami
		piece(bm_hull(pts((-0.085, 0.69, 1.03), (0.085, 0.69, 1.03), (-0.06, 0.765, 1.0), (0.06, 0.765, 1.0),
			(-0.085, 0.65, 1.05), (0.085, 0.65, 1.05), (-0.05, 0.75, 1.02), (0.05, 0.75, 1.02))), "body", 0.004),
	]
	for s in (1.0, -1.0):
		# oko: ukośna szczelina
		p.append(side_piece(bm_hull(pts((0.03, 0.775, 0.975), (0.08, 0.735, 0.99), (0.092, 0.69, 0.985),
			(0.04, 0.78, 0.965), (0.088, 0.725, 0.975), (0.098, 0.69, 0.97))), "glow", s, 0.0))
		# ucho
		p.append(side_piece(bm_hull(pts((0.035, 0.6, 1.02), (0.1, 0.6, 1.02), (0.035, 0.67, 1.03), (0.1, 0.66, 1.03),
			(0.075, 0.6, 1.19))), "body", s, 0.004))
		p.append(side_piece(bm_hull(pts((0.05, 0.655, 1.04), (0.09, 0.652, 1.04), (0.072, 0.645, 1.15),
			(0.05, 0.665, 1.04), (0.09, 0.662, 1.04))), "dark", s, 0.0))
		# tarcza z pierścieniem z boku głowy
		p += side_joint((0.1, 0.6, 0.94), "x", 0.042, 0.02, s, sides=(1,))
		# kły górnej szczęki
		p.append(side_piece(bm_hull(pts((0.03, 0.85, 0.89), (0.045, 0.85, 0.89), (0.03, 0.87, 0.89), (0.038, 0.86, 0.855))), "body", s, 0.0))
	head = lk.segment("head", p, HEAD)

	jaw = [
		piece(bm_hull(rect_y(0.6, -0.075, 0.075, 0.8, 0.885, 0.02), rect_y(0.87, -0.032, 0.032, 0.85, 0.885, 0.01)), "body", 0.005),
		piece(bm_hull(rect_y(0.62, -0.06, 0.06, 0.86, 0.888, 0.008), rect_y(0.85, -0.025, 0.025, 0.87, 0.888, 0.004)), "dark", 0.0),
	]
	for s in (1.0, -1.0):
		jaw.append(side_piece(bm_hull(pts((0.022, 0.83, 0.885), (0.036, 0.83, 0.885), (0.022, 0.85, 0.885), (0.028, 0.84, 0.92))), "body", s, 0.0))
		jaw.append(side_piece(bm_box((0.05, 0.75, 0.888), (0.014, 0.1, 0.012)), "body", s, 0.0))
	lk.segment("jaw", jaw, JAW, head)
	return head


# --- nogi -----------------------------------------------------------------------------------

def limb(a: tuple, b: tuple, r0: tuple, r1: tuple, x: float, mat: str, dz: float = 0.0, bevel: float = 0.005):
	"""Człon od a do b (y, z) jako fasetowana bryła; r = (pół szerokości X, pół głębokości Y)."""
	return piece(bm_hull(rect_z(a[1], x - r0[0], x + r0[0], a[0] - r0[1] + dz, a[0] + r0[1] + dz, min(r0) * 0.45),
		rect_z(b[1], x - r1[0], x + r1[0], b[0] - r1[1] + dz, b[0] + r1[1] + dz, min(r1) * 0.45)), mat, bevel)


def paw(cy: float, x: float) -> list:
	out = [
		piece(bm_hull(rect_z(0.085, x - 0.04, x + 0.04, cy - 0.05, cy + 0.02, 0.015),
			rect_z(0.012, x - 0.05, x + 0.05, cy - 0.06, cy + 0.075, 0.02), rect_z(0.035, x - 0.045, x + 0.045, cy + 0.08, cy + 0.09, 0.01)), "body", 0.006),
		piece(bm_box((x, cy + 0.01, 0.006), (0.1, 0.14, 0.012), 0.004), "dark", 0.0),
	]
	for dx in (-0.032, 0.0, 0.032):
		out.append(piece(bm_hull(pts((x + dx - 0.01, cy + 0.07, 0.0), (x + dx + 0.01, cy + 0.07, 0.0),
			(x + dx - 0.01, cy + 0.07, 0.03), (x + dx + 0.01, cy + 0.07, 0.03), (x + dx, cy + 0.12, 0.0))), "dark", 0.0))
	return out


def build_leg(name: str, front: bool, s: float):
	x = LEG_X
	j = FRONT if front else HIND
	(sy, sz), (ky, kz), (wy, wz), (py, _pz) = j
	cap_y0, cap_y1 = (sy - 0.13, sy + 0.12) if front else (sy - 0.15, sy + 0.13)
	up = [
		# duża osłona barku / zadu z pierścieniem (E2)
		side_piece(bm_hull(rect_x(x - 0.01, cap_y0, cap_y1, sz - 0.14, sz + 0.15, 0.08),
			rect_x(x + 0.045, cap_y0 + 0.02, cap_y1 - 0.02, sz - 0.12, sz + 0.13, 0.07),
			rect_x(x + 0.055, sy - 0.07, sy + 0.07, sz - 0.07, sz + 0.07, 0.04)), "body", s, 0.01),
		side_piece(bm_cyl((x + 0.058, sy, sz), "x", 0.05, 0.008, 12), "glow", s, 0.0),
		side_piece(bm_cyl((x + 0.062, sy, sz), "x", 0.036, 0.008, 12), "metal", s, 0.0),
		side_piece(bm_hull(rect_z(sz - 0.05, x - 0.045, x + 0.04, sy - 0.06, sy + 0.06, 0.02),
			rect_z(kz + 0.03, x - 0.035, x + 0.035, ky - 0.045, ky + 0.045, 0.015)), "dark", s, 0.0),
	]
	upper = lk.segment(name, up, (x * s, sy, sz))
	lo = side_joint((x, ky, kz), "x", 0.042, 0.1, s, sides=(1,))
	if front:
		lo += [
			_flip_obj(limb((ky, kz - 0.02), (wy, wz + 0.03), (0.04, 0.05), (0.03, 0.04), x, "body"), s),
			side_piece(bm_hull(rect_z(kz - 0.02, x - 0.025, x + 0.025, ky - 0.065, ky - 0.035, 0.008),
				rect_z(wz + 0.04, x - 0.02, x + 0.02, wy - 0.05, wy - 0.025, 0.006)), "dark", s, 0.0),
		]
	else:
		lo += [
			_flip_obj(limb((ky, kz - 0.02), (wy, wz + 0.03), (0.04, 0.05), (0.03, 0.04), x, "body"), s),
			side_piece(bm_hull(rect_z(kz - 0.02, x - 0.025, x + 0.025, ky + 0.035, ky + 0.065, 0.008),
				rect_z(wz + 0.04, x - 0.02, x + 0.02, wy + 0.025, wy + 0.05, 0.006)), "dark", s, 0.0),
		]
	lower = lk.segment(f"{name}_lower", lo, (x * s, ky, kz), upper)
	ft = side_joint((x, wy, wz), "x", 0.032, 0.08, s, sides=(1,))
	if not front:
		ft.append(_flip_obj(limb((wy, wz), (py - 0.02, 0.07), (0.03, 0.035), (0.028, 0.03), x, "dark", 0.0, 0.0), s))
	ft += [_flip_obj(o, s) for o in paw(py, x)]
	lk.segment(f"{name}_paw", ft, (x * s, wy, wz), lower)
	return upper


def _flip_obj(o, s: float):
	"""Kawałek zbudowany dla prawej strony odbity na lewą (obiekt)."""
	if s < 0:
		import bmesh
		bm = bmesh.new()
		bm.from_mesh(o.data)
		lk.flip(bm, s)
		bm.to_mesh(o.data)
		bm.free()
	return o


def build() -> list:
	lk.clear_scene()
	lk.setup_materials()
	objs = [build_torso(), build_head()]
	for name, front, s in (("leg_fl", True, -1.0), ("leg_fr", True, 1.0), ("leg_bl", False, -1.0), ("leg_br", False, 1.0)):
		objs.append(build_leg(name, front, s))
	return objs


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	objs = build()
	if "--render" in argv:
		lk.render(argv[argv.index("--render") + 1], "hound", (0.0, 0.0, 0.55), 3.4,
			[("front", 0, 5), ("side", 90, 5), ("back", 180, 5), ("three_quarter", 35, 15)])
	lk.export(out, objs)


if __name__ == "__main__":
	main()

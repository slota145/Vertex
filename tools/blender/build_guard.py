"""Buduje model strażnika (koncepty E1, E1b, E1c) -> assets/models/enemies/guard.glb.

    xvfb-run -a blender -b -P tools/blender/build_guard.py -- [--out plik.glb] [--render katalog]

Obiekty najwyższego poziomu = części trafień z `scripts/enemies/guard_enemy.gd` (+ broń):
  legs   (miednica, origin w miednicy) -> thigh_s (biodro) -> shin_s (kolano) -> foot_s (kostka), s = l / r
  torso  (origin w pasie)
  head   (origin u nasady szyi)
  arm_s  (ramię, origin w barku) -> fore_s (łokieć) -> hand_s (nadgarstek)
  rifle  (origin w środku chwytu prawej dłoni; znaczniki muzzle, grip_l = chwyt lewej dłoni, stock = kolba)
Model stoi w pozycji spoczynkowej: proste nogi, ręce w dół, broń przy prawej dłoni. Pozy (chód, kucanie,
celowanie) liczy kod w Godocie (IK nóg i rąk).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import limb_kit as lk  # noqa: E402
from limb_kit import bm_box, bm_cyl, bm_hull, piece, rect_x, rect_y, rect_z, side_joint, side_piece  # noqa: E402

DEFAULT_OUT = os.path.join(lk.ROOT, "assets/models/enemies/guard.glb")

LEG_X = 0.12
HIP_Z, KNEE_Z, ANKLE_Z = 0.90, 0.49, 0.10
PELVIS = (0.0, 0.0, 0.94)
WAIST = (0.0, 0.0, 1.0)
NECK = (0.0, 0.0, 1.54)
SHOULDER_X, SHOULDER_Z, ELBOW_Z, WRIST_Z = 0.27, 1.43, 1.15, 0.90
ARM_X = 0.28
# Środek chwytu prawej dłoni na karabinie (origin obiektu rifle) w spoczynku.
RIFLE_REST = (0.29, 0.0, 0.80)


# --- nogi -----------------------------------------------------------------------------------

def build_legs():
	x = LEG_X
	pel = [
		piece(bm_hull(rect_z(0.84, -0.17, 0.17, -0.09, 0.09, 0.03), rect_z(1.0, -0.19, 0.19, -0.1, 0.1, 0.03)), "dark"),
		# płyta krocza (odwrócony trapez z przodu)
		piece(bm_hull(rect_y(0.08, -0.12, 0.12, 0.9, 1.01, 0.02), rect_y(0.135, -0.095, 0.095, 0.91, 0.995, 0.02),
			rect_y(0.11, -0.045, 0.045, 0.77, 0.80, 0.012), rect_y(0.07, -0.05, 0.05, 0.77, 0.80, 0.0)), "body", 0.008),
		piece(bm_hull(rect_y(-0.09, -0.13, 0.13, 0.86, 1.0, 0.03), rect_y(-0.13, -0.1, 0.1, 0.88, 0.985, 0.025)), "body"),
		piece(bm_box((0.0, 0.0, 1.01), (0.30, 0.18, 0.03), 0.01), "metal", 0.004),
	]
	for s in (1.0, -1.0):
		pel.append(side_piece(bm_hull(rect_x(0.175, -0.085, 0.09, 0.85, 1.0, 0.03), rect_x(0.215, -0.07, 0.075, 0.87, 0.985, 0.025)), "body", s))
	legs = lk.segment("legs", pel, PELVIS)

	for tag, s in (("r", 1.0), ("l", -1.0)):
		thigh = [
			side_piece(bm_hull(rect_z(0.88, x - 0.072, x + 0.072, -0.075, 0.06, 0.02),
				rect_z(0.53, x - 0.052, x + 0.052, -0.055, 0.045, 0.015)), "dark", s, 0.0),
			side_piece(bm_hull(rect_z(0.865, x - 0.062, x + 0.095, -0.03, 0.105, 0.035),
				rect_z(0.70, x - 0.072, x + 0.102, -0.045, 0.117, 0.04),
				rect_z(0.57, x - 0.05, x + 0.075, -0.015, 0.09, 0.025)), "body", s, 0.008),
			# szczelina na udzie (ciemny pasek z przodu, jak na E1)
			side_piece(bm_box((x - 0.04, 0.112, 0.66), (0.02, 0.012, 0.16), 0.004), "dark", s, 0.0),
		]
		thigh += side_joint((x, 0.0, HIP_Z), "x", 0.06, 0.15, s, ring=False)
		t = lk.segment(f"thigh_{tag}", thigh, (x * s, 0.0, HIP_Z), legs)

		shin = side_joint((x, 0.0, KNEE_Z), "x", 0.056, 0.17, s)
		shin += [
			side_piece(bm_hull(rect_y(0.08, x - 0.05, x + 0.05, 0.43, 0.56, 0.025),
				rect_y(0.108, x - 0.035, x + 0.035, 0.455, 0.54, 0.02)), "body", s),
			side_piece(bm_hull(rect_z(0.45, x - 0.05, x + 0.05, -0.065, 0.04, 0.015),
				rect_z(0.29, x - 0.056, x + 0.056, -0.088, 0.03, 0.02),
				rect_z(0.12, x - 0.035, x + 0.035, -0.045, 0.03, 0.012)), "dark", s, 0.0),
			side_piece(bm_hull(rect_z(0.42, x - 0.062, x + 0.068, -0.02, 0.088, 0.025),
				rect_z(0.30, x - 0.066, x + 0.074, -0.03, 0.102, 0.03),
				rect_z(0.16, x - 0.048, x + 0.052, -0.01, 0.072, 0.02)), "body", s, 0.008),
			side_piece(bm_box((x, -0.083, 0.24), (0.024, 0.012, 0.07), 0.003), "glow", s, 0.0),
		]
		sh = lk.segment(f"shin_{tag}", shin, (x * s, 0.0, KNEE_Z), t)

		foot = side_joint((x, 0.0, ANKLE_Z), "x", 0.042, 0.14, s, sides=(1,))
		foot += [
			side_piece(bm_hull(rect_y(-0.075, x - 0.06, x + 0.06, 0.02, 0.10, 0.02),
				rect_y(0.07, x - 0.065, x + 0.065, 0.02, 0.085, 0.02),
				rect_y(0.20, x - 0.05, x + 0.05, 0.02, 0.04, 0.012)), "body", s),
			side_piece(bm_hull(rect_y(-0.08, x - 0.06, x + 0.06, 0.0, 0.03, 0.01),
				rect_y(0.21, x - 0.055, x + 0.055, 0.0, 0.025, 0.008)), "dark", s, 0.004),
		]
		lk.segment(f"foot_{tag}", foot, (x * s, 0.0, ANKLE_Z), sh)
	return legs


# --- tułów i głowa --------------------------------------------------------------------------

def build_torso():
	p = [
		piece(bm_hull(rect_z(0.97, -0.13, 0.13, -0.085, 0.09, 0.03), rect_z(1.24, -0.16, 0.16, -0.1, 0.11, 0.035)), "dark"),
		piece(bm_hull(rect_z(1.21, -0.17, 0.17, -0.1, 0.115, 0.04), rect_z(1.32, -0.25, 0.25, -0.125, 0.15, 0.06),
			rect_z(1.46, -0.255, 0.255, -0.12, 0.13, 0.06), rect_z(1.53, -0.16, 0.16, -0.08, 0.08, 0.04)), "body", 0.01),
		# szew „V” na napierśniku (E1)
		piece(bm_hull(lk.pts((-0.13, 0.155, 1.44), (-0.11, 0.155, 1.45), (0.0, 0.17, 1.33), (0.0, 0.17, 1.355),
			(-0.13, 0.135, 1.44), (0.0, 0.15, 1.33))), "dark", 0.0),
		piece(bm_hull(lk.pts((0.13, 0.155, 1.44), (0.11, 0.155, 1.45), (0.0, 0.17, 1.33), (0.0, 0.17, 1.355),
			(0.13, 0.135, 1.44), (0.0, 0.15, 1.33))), "dark", 0.0),
		# dolna krawędź napierśnika: ciemne „V” pod płytą
		piece(bm_hull(rect_y(0.11, -0.12, 0.12, 1.17, 1.2, 0.01), rect_y(0.135, -0.06, 0.06, 1.165, 1.2, 0.01)), "dark", 0.003),
		piece(bm_cyl((0.0, 0.0, 1.5), "z", 0.075, 0.09, 10), "dark", 0.004),
		piece(bm_hull(rect_y(-0.12, -0.17, 0.17, 1.2, 1.48, 0.04), rect_y(-0.19, -0.13, 0.13, 1.24, 1.44, 0.04)), "body", 0.008),
		piece(bm_box((0.0, -0.115, 1.09), (0.12, 0.04, 0.17), 0.01), "metal", 0.004),
	]
	for z in (1.03, 1.09, 1.15):
		p.append(piece(bm_box((0.0, 0.1, z), (0.17, 0.02, 0.035), 0.006), "metal", 0.003))
	for s in (1.0, -1.0):
		p.append(piece(bm_box((0.105 * s, 0.103, 1.09), (0.012, 0.012, 0.15), 0.002), "glow", 0.0))
		p.append(piece(bm_hull(rect_y(0.14, 0.03 * s, 0.22 * s, 1.27, 1.45, 0.04) if s > 0 else rect_y(0.14, -0.22, -0.03, 1.27, 1.45, 0.04),
			rect_y(0.168, 0.045 * s, 0.2 * s, 1.29, 1.43, 0.035) if s > 0 else rect_y(0.168, -0.2, -0.045, 1.29, 1.43, 0.035)), "body", 0.006))
		p.append(piece(bm_box((0.13 * s, 0.158, 1.255), (0.08, 0.012, 0.012)), "glow", 0.0))
		p.append(piece(bm_box((0.13 * s, 0.0, 1.53), (0.08, 0.15, 0.05), 0.012), "body", 0.005))
		p.append(piece(bm_box((0.09 * s, -0.19, 1.34), (0.012, 0.012, 0.12), 0.002), "glow", 0.0))
	return lk.segment("torso", p, WAIST)


def build_head():
	p = [
		piece(bm_cyl((0.0, 0.0, 1.585), "z", 0.042, 0.1, 10), "dark", 0.0),
		piece(bm_hull(rect_z(1.63, -0.1, 0.1, -0.11, 0.07, 0.04), rect_z(1.72, -0.118, 0.118, -0.125, 0.09, 0.05),
			rect_z(1.80, -0.1, 0.1, -0.105, 0.08, 0.045), rect_z(1.845, -0.055, 0.055, -0.06, 0.04, 0.025)), "body", 0.01),
		# płyta twarzy: klin z ostrym podbródkiem
		piece(bm_hull(rect_y(0.05, -0.108, 0.108, 1.6, 1.8, 0.045), rect_y(0.125, -0.088, 0.088, 1.625, 1.775, 0.04),
			rect_y(0.11, -0.03, 0.03, 1.575, 1.6, 0.01)), "body", 0.008),
		piece(bm_hull(rect_y(0.118, -0.094, 0.094, 1.692, 1.748, 0.012), rect_y(0.132, -0.09, 0.09, 1.696, 1.744, 0.012)), "dark", 0.0),
		piece(bm_hull(rect_y(0.128, -0.082, 0.082, 1.703, 1.736, 0.008), rect_y(0.138, -0.066, 0.066, 1.709, 1.73, 0.006)), "glow", 0.0),
		piece(bm_box((0.0, 0.118, 1.655), (0.07, 0.02, 0.008)), "dark", 0.0),
		piece(bm_box((0.0, 0.114, 1.638), (0.05, 0.02, 0.008)), "dark", 0.0),
		piece(bm_hull(rect_z(1.835, -0.022, 0.022, -0.1, 0.07, 0.008), rect_z(1.855, -0.015, 0.015, -0.08, 0.04, 0.006)), "body", 0.0),
	]
	for s in (1.0, -1.0):
		p.append(piece(bm_cyl((0.12 * s, -0.02, 1.715), "x", 0.05, 0.03, 10), "metal", 0.004))
		p.append(piece(bm_cyl((0.137 * s, -0.02, 1.715), "x", 0.028, 0.008, 10), "dark", 0.0))
	return lk.segment("head", p, NECK)


# --- ramiona i broń -------------------------------------------------------------------------

def build_arm(tag: str, s: float):
	x = ARM_X
	up = [
		side_piece(bm_cyl((0.28, 0.0, SHOULDER_Z), "x", 0.06, 0.09, 10), "dark", s, 0.0),
		side_piece(bm_hull(rect_x(0.25, -0.11, 0.11, 1.42, 1.54, 0.045), rect_x(0.37, -0.105, 0.105, 1.36, 1.52, 0.045),
			rect_x(0.405, -0.075, 0.075, 1.38, 1.47, 0.03)), "body", s, 0.009),
		side_piece(bm_cyl((0.41, 0.0, 1.425), "x", 0.036, 0.008, 12), "glow", s, 0.0),
		side_piece(bm_cyl((0.416, 0.0, 1.425), "x", 0.022, 0.008, 10), "metal", s, 0.0),
		side_piece(bm_hull(rect_z(1.40, x - 0.05, x + 0.05, -0.05, 0.05, 0.015), rect_z(1.17, x - 0.04, x + 0.04, -0.04, 0.04, 0.012)), "dark", s),
		side_piece(bm_hull(rect_z(1.35, x - 0.04, x + 0.066, -0.035, 0.066, 0.02), rect_z(1.2, x - 0.035, x + 0.056, -0.025, 0.056, 0.015)), "body", s),
	]
	arm = lk.segment(f"arm_{tag}", up, (SHOULDER_X * s, 0.0, SHOULDER_Z))
	fore = side_joint((x, 0.0, ELBOW_Z), "x", 0.045, 0.1, s, sides=(1,))
	fore += [
		side_piece(bm_hull(rect_z(1.12, x - 0.06, x + 0.06, -0.06, 0.06, 0.025), rect_z(1.02, x - 0.058, x + 0.066, -0.066, 0.066, 0.03),
			rect_z(0.925, x - 0.036, x + 0.036, -0.045, 0.045, 0.015)), "body", s, 0.008),
		side_piece(bm_box((x + 0.066, 0.0, 1.035), (0.006, 0.022, 0.09), 0.002), "glow", s, 0.0),
		side_piece(bm_cyl((x, 0.0, 0.915), "z", 0.033, 0.035, 10), "dark", s, 0.003),
	]
	f = lk.segment(f"fore_{tag}", fore, (x * s, 0.0, ELBOW_Z), arm)
	hand = [
		side_piece(bm_hull(rect_z(0.898, x - 0.03, x + 0.03, -0.042, 0.042, 0.012), rect_z(0.775, x - 0.028, x + 0.026, -0.04, 0.04, 0.014)), "dark", s, 0.004),
		side_piece(bm_box((x + 0.028, 0.0, 0.825), (0.012, 0.07, 0.055), 0.004), "metal", s, 0.003),
		side_piece(bm_box((x - 0.022, 0.042, 0.845), (0.026, 0.024, 0.05), 0.006), "dark", s, 0.003),
	]
	lk.segment(f"hand_{tag}", hand, (x * s, 0.0, WRIST_Z), f)
	return arm


def build_rifle():
	ox, oy, oz = RIFLE_REST

	def at(bm):
		import bmesh
		bmesh.ops.translate(bm, vec=(ox, oy, oz), verts=bm.verts[:])
		return bm

	# układ broni: origin = środek chwytu dłoni, lufa wzdłuż +Y
	g = (0.0, 0.02, 0.03)  # przesunięcie od chwytu do osi komory

	def box(c, size, cc=0.0):
		return at(bm_box((c[0] + g[0], c[1] + g[1], c[2] + g[2]), size, cc))

	def hull(*secs):
		from mathutils import Vector
		return at(bm_hull(*[[p + Vector(g) for p in s] for s in secs]))

	p = [
		piece(hull(rect_y(-0.10, -0.028, 0.028, 0.0, 0.085, 0.012), rect_y(0.19, -0.028, 0.028, 0.0, 0.085, 0.012)), "metal", 0.004),
		piece(hull(rect_y(0.19, -0.031, 0.031, -0.005, 0.075, 0.014), rect_y(0.37, -0.026, 0.026, 0.008, 0.07, 0.012)), "body", 0.005),
		piece(box((0.0, 0.07, 0.092), (0.032, 0.30, 0.012), 0.003), "dark", 0.002),
		piece(at(bm_cyl((g[0], 0.43 + g[1], 0.04 + g[2]), "y", 0.013, 0.13, 8)), "dark", 0.0),
		piece(at(bm_cyl((g[0], 0.48 + g[1], 0.04 + g[2]), "y", 0.02, 0.045, 8)), "dark", 0.003),
		piece(hull(rect_y(-0.10, -0.024, 0.024, -0.01, 0.075, 0.01), rect_y(-0.29, -0.021, 0.021, -0.035, 0.06, 0.01)), "metal", 0.004),
		piece(box((0.0, -0.298, 0.012), (0.05, 0.02, 0.11), 0.005), "dark", 0.002),
		piece(hull(rect_z(0.0, -0.017, 0.017, -0.035, 0.015, 0.007), rect_z(-0.105, -0.017, 0.017, -0.065, -0.02, 0.007)), "dark", 0.003),
		piece(hull(rect_z(0.0, -0.019, 0.019, 0.055, 0.105, 0.006), rect_z(-0.13, -0.019, 0.019, 0.075, 0.125, 0.006)), "dark", 0.003),
		piece(box((0.0, 0.0, 0.115), (0.036, 0.07, 0.034), 0.006), "dark", 0.003),
		piece(box((0.0, 0.036, 0.115), (0.024, 0.004, 0.018)), "glow", 0.0),
	]
	for s in (1.0, -1.0):
		p.append(piece(box((0.0295 * s, 0.07, 0.045), (0.004, 0.15, 0.008)), "glow", 0.0))
	rifle = lk.segment("rifle", p, RIFLE_REST)
	lk.marker("muzzle", (ox, oy + 0.505 + g[1], oz + 0.04 + g[2]), rifle)
	lk.marker("grip_l", (ox, oy + 0.29 + g[1], oz - 0.025 + g[2]), rifle)
	lk.marker("stock", (ox, oy - 0.305 + g[1], oz + 0.03 + g[2]), rifle)
	return rifle


def build() -> list:
	lk.clear_scene()
	lk.setup_materials()
	return [build_legs(), build_torso(), build_head(), build_arm("r", 1.0), build_arm("l", -1.0), build_rifle()]


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	objs = build()
	if "--render" in argv:
		lk.render(argv[argv.index("--render") + 1], "guard", (0.0, 0.0, 0.95), 4.2,
			[("front", 0, 5), ("side", 90, 5), ("back", 180, 5), ("three_quarter", 35, 15)])
	lk.export(out, objs)


if __name__ == "__main__":
	main()

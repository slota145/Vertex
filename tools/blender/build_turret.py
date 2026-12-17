"""Buduje wieżyczkę dachową (koncepty E9 / E9b) -> assets/models/enemies/turret.glb.

    xvfb-run -a blender -b -P tools/blender/build_turret.py -- [--out plik.glb]

Układ Blendera: przód = +Y, góra = +Z, metry, początek = środek podstawy na dachu.
Oś obrotu głowicy (odchylenie i pochylenie) leży na wysokości HEAD_Z (= `TurretEnemy.HEAD_HEIGHT`).
Węzły najwyższego poziomu (siatki w układzie wieżyczki, w pozycji spoczynkowej):
  base      nogi z kotwami, bęben, pierścień (nie obraca się)
  yoke      talerz obrotowy i jarzmo (obraca się w poziomie razem z głowicą, nie pochyla się)
  housing   obudowa z czopami (obrót + pochylenie)
  sensor    blok sensora z obiektywem na grzbiecie (krytyk)
  shield    tarcza z otworem na lufy
  barrel    zamek luf, emiter lasera; dzieci gun_top / gun_bottom = lufy (origin w osi, odrzut w -Y)
            puste: muzzle, muzzle_2 (wyloty górnej i dolnej lufy), laser (wylot emitera)
Materiały: body, dark, glow (oko), laser (czerwona soczewka emitera).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_drone as kit  # noqa: E402  (materiały i bryły)

DEFAULT_OUT = os.path.join(kit.ROOT, "assets/models/enemies/turret.glb")

HEAD_Z = 1.15
BARREL_Z = (HEAD_Z - 0.005, HEAD_Z - 0.095)
EMITTER_Z = HEAD_Z - 0.19
MAT = kit.MAT


def setup_materials() -> None:
	kit.setup_materials()
	MAT["laser"] = kit.make_mat("laser", "ff4a2a", 0.0, 0.3, emit=5.0)
	MAT["bore"] = kit.make_mat("bore", "0b0b0d", 0.0, 0.9)


def obj(bm: bmesh.types.BMesh, name: str, mat, bevel: float = 0.0, angle: float = 35.0) -> bpy.types.Object:
	return kit.to_object(bm, name, mat, bevel=bevel, angle=angle)


# --- podstawa ------------------------------------------------------------------------------

def build_base() -> bpy.types.Object:
	parts = []
	# bęben: grafitowy dół, jasny pas, pierścień pod talerzem
	parts.append(obj(kit.bm_lathe_z([(0.04, 0.17), (0.08, 0.2), (0.3, 0.2), (0.3, 0.0)], 12), "drum", "dark"))
	parts.append(obj(kit.bm_lathe_z([(0.17, 0.215), (0.2, 0.235), (0.33, 0.235), (0.36, 0.21), (0.36, 0.0)], 16),
		"band", "body", bevel=0.008))
	parts.append(obj(kit.bm_tube_z([(0.20, 0.36), (0.30, 0.36), (0.315, 0.375), (0.315, 0.415), (0.30, 0.43),
		(0.20, 0.43)], 20), "ring", "body"))
	parts.append(obj(kit.bm_lathe_z([(0.43, 0.24), (0.47, 0.24), (0.47, 0.0)], 20), "bearing", "dark"))
	parts.append(obj(kit.bm_tube_z([(0.233, 0.255), (0.239, 0.255), (0.239, 0.27), (0.233, 0.27)], 16), "band_glow",
		"glow"))
	# 4 nogi po przekątnych: górny i dolny wahacz, przeguby, stopa z kotwami
	for k in range(4):
		a = math.pi / 4 + k * math.pi / 2
		d = Vector((math.cos(a), math.sin(a), 0.0))
		side = Vector((-d.y, d.x, 0.0))
		hip = d * 0.2 + Vector((0, 0, 0.26))
		knee = d * 0.4 + Vector((0, 0, 0.17))
		foot = d * 0.5 + Vector((0, 0, 0.05))
		parts.append(obj(kit.bm_beam(hip, knee, 0.09, 0.07), "thigh", "body", bevel=0.01))
		parts.append(obj(kit.bm_beam(knee, foot, 0.075, 0.06), "shin", "body", bevel=0.01))
		parts.append(obj(kit.bm_beam(d * 0.2 + Vector((0, 0, 0.1)), d * 0.42 + Vector((0, 0, 0.08)), 0.04, 0.035),
			"strut", "dark"))
		for p, r in ((hip, 0.045), (knee, 0.042)):
			parts.append(obj(kit.bm_cyl(p - side * 0.055, p + side * 0.055, r, 8), "pin", "dark"))
		pad = kit.bm_box((0, 0, 0.0), (0.2, 0.15, 0.035))
		m = Matrix((side, d, Vector((0, 0, 1)))).transposed().to_4x4()
		m.translation = d * 0.52 + Vector((0, 0, 0.0175))
		parts.append(obj(kit.xform(pad, m), "pad", "dark", bevel=0.006))
		for s in (-1, 1):
			bolt = d * 0.52 + side * (0.07 * s) + Vector((0, 0, 0.035))
			parts.append(obj(kit.bm_cyl(bolt, bolt + Vector((0, 0, 0.018)), 0.014, 6), "bolt", "body"))
	return kit.merge(parts, "base")


# --- głowica -------------------------------------------------------------------------------

def build_yoke() -> bpy.types.Object:
	parts = []
	parts.append(obj(kit.bm_lathe_z([(0.47, 0.25), (0.5, 0.26), (0.54, 0.26), (0.56, 0.24), (0.56, 0.0)], 20),
		"turntable", "body", bevel=0.006))
	# pień: trapez (wąski u góry) z grafitowym prześwitem
	pedestal = [(-0.19, 0.56), (0.19, 0.56), (0.12, 0.92), (-0.14, 0.92)]
	parts.append(obj(kit.bm_prism_x(pedestal, -0.13, 0.13), "pedestal", "body", bevel=0.012))
	parts.append(obj(kit.bm_prism_x([(-0.1, 0.62), (0.1, 0.62), (0.07, 0.8), (-0.08, 0.8)], -0.135, 0.135),
		"pedestal_panel", "dark"))
	# ramiona jarzma do czopów
	arm = [(-0.11, 0.6), (0.11, 0.6), (0.1, HEAD_Z - 0.04), (0.06, HEAD_Z + 0.06), (-0.06, HEAD_Z + 0.06),
		(-0.1, HEAD_Z - 0.04)]
	for s in (-1, 1):
		x0, x1 = s * 0.25, s * 0.31
		parts.append(obj(kit.bm_prism_x(arm, min(x0, x1), max(x0, x1)), "yoke_arm", "body", bevel=0.01))
		parts.append(obj(kit.bm_box((s * 0.2, 0.0, 0.62), (0.12, 0.2, 0.08)), "yoke_foot", "dark", bevel=0.008))
	return kit.merge(parts, "yoke")


def build_housing() -> bpy.types.Object:
	parts = []
	# bryła z boku: niski nos za tarczą, garb z tyłu
	side = [(0.24, HEAD_Z - 0.17), (0.28, HEAD_Z - 0.1), (0.28, HEAD_Z + 0.1), (0.18, HEAD_Z + 0.19),
		(-0.2, HEAD_Z + 0.21), (-0.31, HEAD_Z + 0.12), (-0.33, HEAD_Z - 0.06), (-0.26, HEAD_Z - 0.16),
		(-0.1, HEAD_Z - 0.2), (0.1, HEAD_Z - 0.2)]
	parts.append(obj(kit.bm_prism_x(side, -0.215, 0.215), "shell", "body", bevel=0.018))
	# boczne płyty pancerza z grafitowym pasem pod spodem
	plate = [(0.22, HEAD_Z - 0.02), (0.22, HEAD_Z + 0.08), (0.14, HEAD_Z + 0.16), (-0.2, HEAD_Z + 0.17),
		(-0.28, HEAD_Z + 0.1), (-0.28, HEAD_Z - 0.02)]
	low = [(0.2, HEAD_Z - 0.15), (0.24, HEAD_Z - 0.07), (-0.29, HEAD_Z - 0.07), (-0.24, HEAD_Z - 0.15)]
	for s in (-1, 1):
		parts.append(obj(kit.bm_prism_x(plate, min(s * 0.21, s * 0.24), max(s * 0.21, s * 0.24)), "side_plate",
			"body", bevel=0.008))
		parts.append(obj(kit.bm_prism_x(low, min(s * 0.2, s * 0.235), max(s * 0.2, s * 0.235)), "side_low", "dark",
			bevel=0.005))
		# czop: tarcza ze szczeliną śruby
		parts.append(obj(kit.bm_cyl((s * 0.31, 0, HEAD_Z), (s * 0.345, 0, HEAD_Z), 0.085, 16), "trunnion", "body",
			bevel=0.006))
		parts.append(obj(kit.bm_cyl((s * 0.24, 0, HEAD_Z), (s * 0.31, 0, HEAD_Z), 0.06, 12), "axle", "dark"))
		slot = kit.bm_box((s * 0.347, 0, HEAD_Z), (0.008, 0.11, 0.022))
		kit.xform(slot, Matrix.Translation((s * 0.347, 0, HEAD_Z)) @ Matrix.Rotation(math.radians(-35), 4, "X")
			@ Matrix.Translation((-s * 0.347, 0, -HEAD_Z)))
		parts.append(obj(slot, "trunnion_slot", "dark"))
		# świecące paski na górze boku
		parts.append(obj(kit.bm_box((s * 0.242, 0.06, HEAD_Z + 0.115), (0.006, 0.12, 0.018)), "glow_side", "glow"))
	parts.append(obj(kit.bm_box((0.0, -0.02, HEAD_Z + 0.212), (0.3, 0.012, 0.006)), "glow_top", "glow"))
	# tylne żaluzje i grafitowy brzuch
	for i in range(3):
		parts.append(obj(kit.bm_box((0.0, -0.33, HEAD_Z + 0.06 - i * 0.05), (0.26, 0.02, 0.018)), "vent", "dark"))
	parts.append(obj(kit.bm_box((0.0, -0.05, HEAD_Z - 0.21), (0.34, 0.38, 0.04)), "belly", "dark", bevel=0.008))
	# słupek sensora
	parts.append(obj(kit.bm_box((0.0, -0.08, HEAD_Z + 0.24), (0.07, 0.07, 0.07)), "post", "dark", bevel=0.006))
	return kit.merge(parts, "housing")


def build_sensor() -> bpy.types.Object:
	parts = []
	cy, cz = -0.08, HEAD_Z + 0.3
	block = [(cy + 0.12, cz - 0.03), (cy + 0.12, cz + 0.05), (cy + 0.08, cz + 0.075), (cy - 0.11, cz + 0.075),
		(cy - 0.12, cz + 0.04), (cy - 0.12, cz - 0.06), (cy + 0.07, cz - 0.06)]
	parts.append(obj(kit.bm_prism_x(block, -0.12, 0.12), "s_block", "body", bevel=0.01))
	parts.append(obj(kit.bm_box((0, cy - 0.01, cz - 0.07), (0.1, 0.12, 0.03)), "s_mount", "dark", bevel=0.005))
	rot = Matrix.Rotation(-math.pi / 2, 4, "X")
	bezel = kit.bm_lathe_z([(0.0, 0.055), (0.03, 0.055), (0.03, 0.0)], 12)
	parts.append(obj(kit.xform(bezel, Matrix.Translation((0, cy + 0.1, cz + 0.005)) @ rot), "s_bezel", "dark"))
	lens = kit.bm_lathe_z([(0.0, 0.04), (0.012, 0.037), (0.02, 0.0)], 12)
	parts.append(obj(kit.xform(lens, Matrix.Translation((0, cy + 0.128, cz + 0.005)) @ rot), "s_lens", "glow"))
	for s in (-1, 1):
		parts.append(obj(kit.bm_box((s * 0.09, cy + 0.121, cz + 0.005), (0.04, 0.004, 0.012)), "s_glow", "glow"))
	return kit.merge(parts, "sensor")


def clip(poly: list, x0: float, x1: float) -> list:
	"""Przycina wielokąt (x, z) do pasa x0 <= x <= x1 (Sutherland–Hodgman)."""
	def cut(pts: list, keep, inter) -> list:
		out = []
		for i in range(len(pts)):
			a, b = pts[i - 1], pts[i]
			if keep(b):
				if not keep(a):
					out.append(inter(a, b))
				out.append(b)
			elif keep(a):
				out.append(inter(a, b))
		return out

	def at(x: float):
		return lambda a, b: (x, a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]))

	poly = cut(poly, lambda p: p[0] >= x0, at(x0))
	return cut(poly, lambda p: p[0] <= x1, at(x1))


def build_shield() -> bpy.types.Object:
	cy, cz = 0.38, HEAD_Z + 0.05
	# obrys z przodu (x, z względem środka): fazowane narożniki, wycięcie na górze
	outline = [(-0.47, -0.25), (-0.36, -0.37), (0.36, -0.37), (0.47, -0.25), (0.47, 0.24), (0.37, 0.37),
		(0.13, 0.37), (0.09, 0.32), (-0.09, 0.32), (-0.13, 0.37), (-0.37, 0.37), (-0.47, 0.24)]
	hinge = 0.27
	tilt = Matrix.Translation((0, cy, cz)) @ Matrix.Rotation(math.radians(14), 4, "X")
	pieces = []
	for x0, x1, s in ((-hinge, hinge, 0), (hinge, 0.5, 1), (-0.5, -hinge, -1)):
		poly = clip(outline, x0, x1)
		bm = kit.bm_prism_y([(x, z) for x, z in reversed(poly)], -0.035, 0.035)
		if s != 0:
			# skrzydła odgięte do tyłu wokół pionowej krawędzi
			m = Matrix.Translation((s * hinge, 0, 0)) @ Matrix.Rotation(math.radians(24 * s), 4, "Z") \
				@ Matrix.Translation((-s * hinge, 0, 0))
			kit.xform(bm, m)
		pieces.append(obj(kit.xform(bm, tilt), "shield_piece", "body", bevel=0.01))
	main = pieces[0]
	# otwór na lufy i emiter (wycinany po pochyleniu, wzdłuż osi luf)
	kit.bake(main)
	cutter = kit.to_object(kit.bm_box((0.0, cy, HEAD_Z - 0.0925), (0.16, 0.4, 0.285)), "cutter", "dark")
	kit.bake(cutter)
	mod = main.modifiers.new("slot", "BOOLEAN")
	mod.operation = "DIFFERENCE"
	mod.object = cutter
	mod.solver = "EXACT"
	kit.bake(main)
	bpy.data.objects.remove(cutter, do_unlink=True)
	parts = pieces
	# pasek świetlny nad otworem
	glow = kit.bm_box((0.0, 0.04, 0.24), (0.36, 0.006, 0.014))
	parts.append(obj(kit.xform(glow, tilt), "shield_glow", "glow"))
	# śruby w narożnikach
	bolts = []
	for x, z in ((-0.4, -0.28), (0.4, -0.28), (-0.2, 0.3), (0.2, 0.3), (-0.2, -0.32), (0.2, -0.32)):
		b = kit.bm_cyl((x, 0.035, z), (x, 0.045, z), 0.012, 6)
		bolts.append(b)
	parts.append(obj(kit.xform(kit.join(bolts), tilt), "bolts", "dark"))
	return kit.merge(parts, "shield")


def build_barrel() -> list:
	parts = []
	# zamek za tarczą, przechodzi przez otwór
	parts.append(obj(kit.bm_box((0.0, 0.26, HEAD_Z - 0.05), (0.13, 0.2, 0.17)), "breech", "body", bevel=0.012))
	parts.append(obj(kit.bm_box((0.0, 0.39, HEAD_Z - 0.05), (0.13, 0.1, 0.19)), "collar", "dark", bevel=0.008))
	# emiter lasera pod lufami: rurka z cyjanowym paskiem i czerwoną soczewką
	parts.append(obj(kit.bm_box((0.0, 0.3, (HEAD_Z - 0.05 + EMITTER_Z) / 2 - 0.02), (0.05, 0.1, 0.08)), "em_mount",
		"dark"))
	parts.append(obj(kit.bm_cyl((0, 0.3, EMITTER_Z), (0, 0.6, EMITTER_Z), 0.032, 10), "emitter", "body",
		bevel=0.004))
	parts.append(obj(kit.bm_cyl((0, 0.6, EMITTER_Z), (0, 0.625, EMITTER_Z), 0.026, 10), "em_tip", "dark"))
	parts.append(obj(kit.bm_cyl((0, 0.625, EMITTER_Z), (0, 0.63, EMITTER_Z), 0.018, 10), "em_lens", "laser"))
	parts.append(obj(kit.bm_box((0.0, 0.5, EMITTER_Z + 0.031), (0.012, 0.07, 0.006)), "em_glow", "glow"))
	barrel = kit.merge(parts, "barrel")
	kit.empty("laser", (0.0, 0.64, EMITTER_Z), barrel)
	out = [barrel]
	for name, z, muzzle in (("gun_top", BARREL_Z[0], "muzzle"), ("gun_bottom", BARREL_Z[1], "muzzle_2")):
		g = []
		g.append(obj(kit.bm_cyl((0, 0.34, z), (0, 1.0, z), 0.026, 10), "tube", "dark"))
		g.append(obj(kit.bm_cyl((0, 0.36, z), (0, 0.48, z), 0.036, 10), "sleeve", "dark"))
		for k in range(4):
			y = 0.5 + k * 0.035
			g.append(obj(kit.bm_cyl((0, y, z), (0, y + 0.018, z), 0.034, 10), "fin", "dark"))
		g.append(obj(kit.bm_tube_z([(0.016, 0.0), (0.034, 0.0), (0.034, 0.1), (0.016, 0.1)], 10), "brake", "dark"))
		g[-1].matrix_world = Matrix.Translation((0, 0.95, z)) @ Matrix.Rotation(-math.pi / 2, 4, "X")
		g.append(obj(kit.bm_cyl((0, 0.96, z), (0, 1.03, z), 0.017, 8), "bore", "bore"))
		g.append(obj(kit.bm_box((0, 1.0, z), (0.072, 0.025, 0.014)), "brake_slot", "dark"))
		gun = kit.merge(g, name, origin=(0.0, 0.6, z))
		gun.parent = barrel
		gun.matrix_parent_inverse = barrel.matrix_world.inverted()
		out.append(gun)
		kit.empty(muzzle, (0.0, 1.07, z), barrel)
	out += [c for c in barrel.children if c.type == "EMPTY"]
	return out


def build() -> list:
	setup_materials()
	objs = [build_base(), build_yoke(), build_housing(), build_sensor(), build_shield()]
	objs += build_barrel()
	return objs


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	kit.reset_scene()
	kit.export(build(), out)


if __name__ == "__main__":
	main()

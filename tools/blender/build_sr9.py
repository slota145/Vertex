"""Buduje model karabinu snajperskiego SR-9 (widok FPP) z profili odrysowanych z konceptu E15 (mechanika: E15b).

    blender -b -P tools/blender/build_sr9.py -- [--out plik.glb] [--render katalog] [--blend plik.blend]

Profile części: tools/blender/sr9_profiles.json (z trace_long_guns.py). Układ jak w build_ar7.py: +Y = do przodu
(lufa), +Z = w górę, +X = prawa strona broni; origin na osi lufy nad spustem. Eksport glTF zamienia to na układ
Godota (-Z = do przodu).

Części ruchome to osobne obiekty z originem w punkcie obrotu/przesuwu:
  bolt (zamek czterotaktowy: walec widoczny w oknie wyrzutowym po prawej + osłona z tyłu; origin na osi zamka,
  obrót wokół niej i przesuw w -Y o BOLT_TRAVEL), bolt_handle (dziecko zamka: ramię z kulką po prawej, opuszczone;
  w nim pusty węzeł bolt_knob = środek kulki), chamber_round (nabój dosyłany do komory przed czołem zamka),
  magazine (5 naboi; + mag_round), trigger, bipod_l / bipod_r (nogi dwójnogu złożone do przodu, zawias wokół X),
  scope_cap_front / scope_cap_rear (klapki lunety zamknięte, zawias u góry wokół X), core (świecące okna rdzenia).
Puste węzły: muzzle, ejector, sight_eye (oko przy celowaniu: na osi lunety, EYE_RELIEF za okularem),
scope_eyepiece (środek szkła okularu; maska lunety w grze).
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_ar7 as kit  # noqa: E402
import long_gun_kit as lg  # noqa: E402

ROOT = kit.ROOT
PROFILES = os.path.join(ROOT, "tools/blender/sr9_profiles.json")
DEFAULT_OUT = os.path.join(ROOT, "assets/models/weapons/sniper_sr9.glb")

DATA = json.load(open(PROFILES))
S = DATA["scale"]
X0, Y0 = DATA["x0"], DATA["y0"]
MAT = kit.MAT
# Skok zamka (m), jak BOLT_TRAVEL w sniper_viewmodel.gd.
BOLT_TRAVEL = 0.1
EYE_RELIEF = 0.065
# Nabój .338: promień łuski, długość całkowita.
ROUND_R = 0.0058
ROUND_LEN = 0.088


def px(x: float, y: float) -> tuple:
	"""Piksel arkusza -> (Y, Z) w metrach."""
	return ((X0 - x) * S, (Y0 - y) * S)


def pxy(x: float) -> float:
	return (X0 - x) * S


def pxz(y: float) -> float:
	return (Y0 - y) * S


def hw(name: str) -> float:
	return DATA["parts"][name]["width"] / 2.0


PORT = (pxy(1668), pxy(1488), pxz(441), pxz(396))
BOLT_Z = pxz(419)
BOLT_R = 0.0095
SHROUD = (pxy(1856), pxy(1757))
CORE = (pxy(1752), pxy(1660), pxz(505), pxz(470))
MAG_TOP = pxz(500)
BIPOD = (pxy(945), pxz(586))


def build_receiver() -> list:
	rec = lg.build_part(DATA, "receiver", "graphite")
	h = hw("receiver")
	py0, py1, pz0, pz1 = PORT
	port = lg.stadium(py0, py1, pz0, pz1, 3)
	cuts = [kit.bm_prism(port, 0.0, h + 0.02)]
	cuts += lg.side_recess(port, h, 0.005, (-1.0,))
	# kanał zamka (zamek cofa się w nim) i gniazdo magazynka
	cuts.append(kit.bm_box((0.0, (py0 + SHROUD[1]) / 2.0, BOLT_Z), (2.0 * BOLT_R + 0.002, py1 - SHROUD[1] + 0.02,
		2.0 * BOLT_R + 0.002)))
	m = DATA["parts"]["magazine"]["outlines"][0]
	my0, my1, mz0, mz1 = kit.bbox_px(m)
	cuts.append(kit.bm_box((0.0, (my0 + my1) / 2.0, mz1 + 0.015), (0.03, my1 - my0 - 0.006, 0.05)))
	cuts += lg.side_recess(lg.stadium(CORE[0], CORE[1], CORE[2], CORE[3], 3), h, 0.005)
	lg.bevel_then_cut(rec, cuts, 0.0018, "rec_cut")
	out = [rec]
	for o in DATA["parts"]["receiver"]["orange"]:
		ys, ye, zs, ze = kit.bbox_px(o)
		if ye - ys > 0.03:
			out.append(lg.side_plate(o, h, "orange", "rec_orange"))
	for x, y in ((1420, 410), (1720, 520)):
		for s in (-1.0, 1.0):
			out.append(lg.screw(pxy(x), pxz(y), 0.0032, s * (h + 0.0002)))
	return out


def build_forend() -> list:
	fe = lg.build_part(DATA, "forend", "polymer")
	h = hw("forend")
	cuts = []
	# podkładki pod dwójnogiem (wnęki) i wybranie pod palce
	for x in (935, 1032):
		cuts += lg.side_recess(lg.stadium(pxy(x + 50), pxy(x), pxz(500), pxz(486), 3), h, 0.0025)
	cuts += lg.side_recess([px(1100, 520), px(1395, 520), px(1395, 548), px(1100, 548)], h, 0.003)
	lg.bevel_then_cut(fe, cuts, 0.002, "fe_cut", "polymer_light")
	out = [fe]
	for o in DATA["parts"]["forend"]["orange"]:
		out.append(lg.side_plate(o, h, "orange", "fe_orange"))
	return out


def build_handguard() -> list:
	hg = lg.build_part(DATA, "handguard", "graphite")
	h = hw("handguard")
	cuts = []
	for row, (z0, z1) in enumerate(((388, 402), (414, 430))):
		for i in range(5):
			x = 830 + i * 98
			cuts += lg.side_recess(lg.stadium(pxy(x + 80), pxy(x), pxz(z1), pxz(z0), 3), h, 0.004 + 0.003 * row)
	lg.bevel_then_cut(hg, cuts, 0.0016, "hg_cut")
	out = [hg]
	for s in (-1.0, 1.0):
		out.append(lg.screw(pxy(1340), pxz(440), 0.003, s * (h * 0.92)))
	return out


def build_scope() -> tuple:
	L = DATA["lathes"]["scope"]
	az = L["axis_z"]
	tube, eye = lg.scope(L["profile"], az, 18, "scope", eps=0.0013)
	out = [tube]
	out.append(lg.reticle((eye["y"] + eye["front_y"]) / 2.0 + 0.05, az, eye["r"] * 0.95))
	ty = pxy(1577)
	out.append(lg.lathe_along([(0.012, 0.016), (0.034, 0.016), (0.034, 0.0172), (0.046, 0.0172), (0.0465, 0.011)],
		(0.0, ty, az), "Z", 18, "graphite_dark", "turret_top"))
	out.append(lg.lathe_along([(0.012, 0.019), (0.026, 0.019), (0.0265, 0.013)], (0.0, ty, az), "X", 20,
		"graphite_dark", "turret_left"))
	knob = lg.lathe_along([(0.012, 0.0125), (0.026, 0.0125), (0.0265, 0.009)], (0.0, ty, az), "X", 16,
		"graphite_dark", "turret_right")
	knob.data.transform(Matrix.Scale(-1.0, 4, Vector((1.0, 0.0, 0.0))))
	knob.data.flip_normals()
	out.append(knob)
	return out, eye, az


def build_muzzle() -> bpy.types.Object:
	L = DATA["lathes"]["muzzle"]
	mz = kit.to_object(kit.bm_lathe(lg.simplify([tuple(p) for p in L["profile"]], 0.0006), L["axis_z"], 16), "muzzle",
		MAT["steel"], smooth=True)
	slots = [kit.bm_box((0.0, pxy(x + 17), 0.0), (0.05, 34 * S, 0.02)) for x in (115, 165)]
	kit.apply_boolean(mz, kit.cutter_from(slots, "mz_slots", MAT["recess"]), "DIFFERENCE")
	kit.finish(mz, 0.0, angle=50.0)
	return mz


def build_bolt() -> tuple:
	"""Zamek (origin na osi przy czole osłony) i rączka (dziecko, origin u nasady)."""
	py0, py1, pz0, pz1 = PORT
	front = py1 + 0.002
	body = kit.to_object(kit.bm_lathe([(front, BOLT_R * 0.8), (front - 0.003, BOLT_R), (SHROUD[1], BOLT_R)], BOLT_Z, 14),
		"bolt_body", MAT["steel_bright"], smooth=True)
	kit.finish(body, 0.0, angle=40.0)
	shroud = kit.to_object(kit.bm_lathe([(SHROUD[1], 0.0118), (SHROUD[1] - 0.004, 0.0135), (SHROUD[0] + 0.03, 0.0135),
		(SHROUD[0] + 0.026, 0.0112), (SHROUD[0] + 0.004, 0.0112), (SHROUD[0], 0.009)], BOLT_Z, 16), "shroud",
		MAT["graphite_dark"], smooth=True)
	kit.finish(shroud, 0.0, angle=40.0)
	dot = kit.to_object(kit.bm_box((0.0, SHROUD[0] + 0.0005, BOLT_Z + 0.004), (0.004, 0.002, 0.003)), "cock_dot",
		MAT["orange"])
	# wypustki ryglowe na czole zamka (widać je w oknie, gdy zamek się obraca)
	lugs = [kit.to_object(kit.bm_box((s * BOLT_R * 0.9, front - 0.008, BOLT_Z), (0.004, 0.012, 0.006)), "lug",
		MAT["steel"]) for s in (-1.0, 1.0)]
	bolt = kit.merge([body, shroud, dot] + lugs, "bolt")
	pivot = Vector((0.0, SHROUD[1], BOLT_Z))
	kit.recenter(bolt, pivot)

	root_y = pxy(1792)
	knob = Vector((0.042, root_y - 0.006, BOLT_Z - 0.04))
	base = Vector((0.0, root_y, BOLT_Z))
	arm_dir = (knob - base)
	arm_len = arm_dir.length
	arm = kit.to_object(kit.bm_lathe([(0.0, 0.0048), (arm_len * 0.75, 0.0042), (arm_len, 0.0038)], 0.0, 10),
		"handle_arm", MAT["steel"], smooth=True)
	# profil wzdłuż +Y -> wzdłuż kierunku ramienia
	rot = Vector((0.0, 1.0, 0.0)).rotation_difference(arm_dir.normalized()).to_matrix().to_4x4()
	arm.data.transform(rot)
	arm.data.transform(Matrix.Translation(base))
	kit.finish(arm, 0.0, angle=50.0)
	ball = kit.to_object(kit.bm_lathe([(-0.0125, 0.002), (-0.011, 0.0065), (-0.006, 0.0112), (0.0, 0.0125),
		(0.006, 0.0112), (0.011, 0.0065), (0.0125, 0.002)], 0.0, 10), "handle_ball", MAT["graphite_dark"], smooth=True)
	ball.data.transform(Matrix.Rotation(math.radians(90.0), 4, "X"))
	ball.data.transform(Matrix.Translation(knob))
	kit.finish(ball, 0.0, angle=60.0)
	collar = kit.to_object(kit.bm_lathe([(root_y + 0.008, 0.0122), (root_y - 0.008, 0.0122)], BOLT_Z, 14), "collar",
		MAT["steel"], smooth=True)
	kit.finish(collar, 0.0, angle=40.0)
	handle = kit.merge([arm, ball, collar], "bolt_handle")
	kit.recenter(handle, base)
	handle.parent = bolt
	handle.location = base - pivot
	kit.empty("bolt_knob", tuple(knob - base), handle)
	return bolt, front


def build_bipod_leg(side: float) -> bpy.types.Object:
	"""Noga dwójnogu złożona do przodu (wzdłuż +Y od zawiasu)."""
	y0, z0 = BIPOD
	x = side * 0.0125
	leg = kit.to_object(kit.bm_lathe([(0.0, 0.0062), (0.012, 0.0062), (0.012, 0.0055), (0.11, 0.0055),
		(0.112, 0.0062), (0.122, 0.0062), (0.124, 0.0043), (0.178, 0.0043)], 0.0, 8, 0.0), "leg", MAT["graphite_dark"],
		smooth=True)
	kit.finish(leg, 0.0, angle=40.0)
	foot = kit.to_object(kit.bm_lathe([(0.176, 0.0035), (0.18, 0.0085), (0.19, 0.0085), (0.193, 0.005)], 0.0, 8, 0.0),
		"foot", MAT["rubber"], smooth=True)
	kit.finish(foot, 0.0, angle=40.0)
	spring = kit.to_object(kit.bm_lathe([(0.03, 0.0035), (0.09, 0.0035)], 0.009 * 0.0, 8, side * 0.008), "spring",
		MAT["steel"], smooth=True)
	spring.data.transform(Matrix.Translation((0.0, 0.0, 0.007)))
	kit.finish(spring, 0.0, angle=40.0)
	obj = kit.merge([leg, foot, spring], "bipod_" + ("r" if side > 0 else "l"))
	obj.data.transform(Matrix.Translation((x, y0, z0)))
	kit.recenter(obj, Vector((x, y0, z0)))
	return obj


def build() -> dict:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	lg.setup_materials()
	static = []
	static += build_receiver()
	static += build_forend()
	static += build_handguard()
	for name, mat, bevel in (("rail", "graphite_dark", 0.0), ("mount", "graphite_dark", 0.0), ("guard", "polymer", 0.0),
			("grip", "polymer", 0.0025), ("cheek", "polymer_light", 0.002), ("buttpad", "rubber", 0.0),
			("stock", "graphite", 0.0)):
		static.append(lg.build_part(DATA, name, mat, bevel))
	static.append(build_muzzle())
	bp = DATA["lathes"]["barrel"]["profile"]
	prof = lg.simplify([tuple(p) for p in bp], 0.0006)
	prof = [(bp[0][0] + 0.002, prof[0][1])] + prof[1:] + [(pxy(1380), prof[-1][1])]
	static.append(lg.lathe(prof, DATA["lathes"]["barrel"]["axis_z"], 16, "steel", "barrel"))
	# zawias dwójnogu pod łożem
	y0, z0 = BIPOD
	static.append(lg.box("bipod_mount", (0.0, y0 + 0.012, z0 + 0.006), (0.036, 0.05, 0.016), "graphite_dark", 0.001))
	static.append(lg.lathe_along([(-0.02, 0.0045), (0.02, 0.0045)], (0.0, y0, z0), "X", 10, "steel", "bipod_pin"))
	scope_parts, eye, az = build_scope()
	static += scope_parts
	parts = [x for o in static for x in kit.collect(o)]
	for o in parts:
		kit.bake_modifiers_all(o)
		o.data.validate()
	body = kit.merge(parts, "body")
	root = kit.empty("SR9", (0.0, 0.0, 0.0))
	body.parent = root

	# --- zamek z rączką ---------------------------------------------------------------------
	bolt, bolt_front = build_bolt()
	bolt.parent = root

	# --- nabój dosyłany do komory (spoczynek: w komorze przed czołem zamka) -----------------
	ch = lg.cartridge(ROUND_R, ROUND_LEN, "chamber_round")
	ch.location = (0.0, bolt_front + ROUND_LEN / 2.0, BOLT_Z)
	ch.parent = root

	# --- magazynek (5 naboi) ----------------------------------------------------------------
	mag = lg.build_part(DATA, "magazine", "polymer")
	w = DATA["parts"]["magazine"]["width"]
	m = DATA["parts"]["magazine"]["outlines"][0]
	my0, my1, mz0, mz1 = kit.bbox_px(m)
	top = kit.to_object(kit.bm_box((0.0, (my0 + my1) / 2.0, (mz1 + MAG_TOP) / 2.0 - 0.003),
		(w * 0.9, my1 - my0 - 0.01, MAG_TOP - mz1 + 0.006)), "mag_top", MAT["polymer"])
	kit.apply_boolean(mag, top, "UNION")
	rib = [[(my0 + 0.03, mz0 + 0.012), (my0 + 0.036, mz0 + 0.012), (my0 + 0.036, mz1 - 0.008), (my0 + 0.03, mz1 - 0.008)]]
	lg.bevel_then_cut(mag, lg.side_recess(rib[0], w / 2.0, 0.0015), 0.0016, "mag_rib", "polymer")
	my = (my0 + my1) / 2.0
	mag = kit.merge([mag], "magazine")
	kit.recenter(mag, Vector((0.0, my, MAG_TOP)))
	mag.parent = root
	rnd = lg.cartridge(ROUND_R, ROUND_LEN, "mag_round")
	rnd.data.transform(Matrix.Translation((0.0, -0.004, ROUND_R + 0.001)))
	rnd.parent = mag
	rnd.location = (0.0, 0.0, 0.0)

	# --- spust ------------------------------------------------------------------------------
	trig = lg.build_part(DATA, "trigger", "steel", 0.0005)
	trig = kit.merge([trig], "trigger")
	kit.recenter(trig, Vector((0.0, *px(1788, 560))))
	trig.parent = root

	# --- dwójnóg (złożony) ------------------------------------------------------------------
	for side in (-1.0, 1.0):
		leg = build_bipod_leg(side)
		leg.parent = root

	# --- klapki lunety (zamknięte) ----------------------------------------------------------
	front = lg.cap(eye["tube_front"], az, eye["outer_front"] + 0.0015, 1.0, "scope_cap_front")
	front.parent = root
	rear = lg.cap(eye["tube_back"], az, eye["outer_back"] + 0.0015, -1.0, "scope_cap_rear")
	rear.parent = root

	# --- rdzeń: świecące okna po obu bokach -------------------------------------------------
	h = hw("receiver")
	glows = []
	for s in (-1.0, 1.0):
		g = kit.to_object(kit.bm_prism(lg.stadium(CORE[0] + 0.003, CORE[1] - 0.003, CORE[2] + 0.003, CORE[3] - 0.003, 3),
			s * (h - 0.0042), s * (h - 0.0018)), "core_glow", MAT["glow"])
		kit.finish(g, 0.0)
		glows.append(g)
	core = kit.merge(glows, "core")
	kit.recenter(core, Vector((0.0, (CORE[0] + CORE[1]) / 2.0, (CORE[2] + CORE[3]) / 2.0)))
	core.parent = root

	# --- punkty dla gry ---------------------------------------------------------------------
	mzl = DATA["lathes"]["muzzle"]
	py0, py1, pz0, pz1 = PORT
	kit.empty("muzzle", (0.0, mzl["profile"][0][0], mzl["axis_z"]), root)
	kit.empty("ejector", (h + 0.002, (py0 + py1) / 2.0, BOLT_Z), root)
	kit.empty("sight_eye", (0.0, eye["y"] - EYE_RELIEF, az), root)
	kit.empty("scope_eyepiece", (0.0, eye["y"], az), root)
	for o in root.children_recursive:
		if o.type == "MESH":
			o.data.validate()
	print(f"SCOPE eyepiece_y={eye['y']:.4f} lens_r={eye['r']:.4f} outer_r={eye['outer_back']:.4f} axis_z={az:.4f}")
	print(f"BOLT front={bolt_front:.4f} z={BOLT_Z:.4f} port={PORT}")
	return {"root": root}


def render(out_dir: str) -> None:
	os.makedirs(out_dir, exist_ok=True)
	sc, cam, cam_d = lg.setup_render()
	lg.side_views(out_dir, pxy(1290), pxz(470), 2500 * S)
	cam.location = (0.95, 0.75, 0.40)
	cam.rotation_euler = (math.radians(72), 0, math.radians(128))
	lg.shot(out_dir, "three_quarter_right", 1600, 900)
	bolt = bpy.data.objects["bolt"]
	bolt.rotation_euler.y = math.radians(-70)
	bolt.location.y -= BOLT_TRAVEL
	bpy.data.objects["scope_cap_front"].rotation_euler.x = math.radians(-110)
	bpy.data.objects["scope_cap_rear"].rotation_euler.x = math.radians(110)
	bpy.data.objects["bipod_l"].rotation_euler.x = math.radians(-80)
	bpy.data.objects["bipod_r"].rotation_euler.x = math.radians(-80)
	bpy.data.objects["magazine"].location.z -= 0.08
	lg.shot(out_dir, "mechanics_right", 1600, 900)
	lg.aim(cam, (0.3, -0.7, 0.3), (0.0, 0.0, 0.0))
	lg.shot(out_dir, "rear_right", 1600, 900)


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	build()
	if "--blend" in argv:
		bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index("--blend") + 1])
	if "--render" in argv:
		render(argv[argv.index("--render") + 1])
	if os.environ.get("LG_DEBUG"):
		lg.per_object_tris()
	lg.export(out, argv)
	print(f"TRIS {lg.triangle_count()}")


if __name__ == "__main__":
	main()

"""Buduje model karabinu wyborowego DM-5 (widok FPP) z profili odrysowanych z konceptu E14 (mechanika: E14b).

    blender -b -P tools/blender/build_dm5.py -- [--out plik.glb] [--render katalog] [--blend plik.blend]

Profile części: tools/blender/dm5_profiles.json (z trace_long_guns.py). Układ jak w build_ar7.py: +Y = do przodu
(lufa), +Z = w górę, +X = prawa strona broni; origin na osi lufy nad spustem. Eksport glTF zamienia to na układ
Godota (-Z = do przodu).

Części ruchome to osobne obiekty z originem w punkcie obrotu/przesuwu:
  bolt (suwadło widoczne w oknie wyrzutowym po prawej, jedzie w -Y o BOLT_TRAVEL), charging_handle (rączka
  napinająca „T” z tyłu komory, jedzie razem z suwadłem tylko przy napinaniu), dust_cover (pokrywa okna
  wyrzutowego, zawias na dole, obrót wokół Y), magazine (10 naboi; + mag_round), trigger, core (świecące okno
  rdzenia po lewej).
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
PROFILES = os.path.join(ROOT, "tools/blender/dm5_profiles.json")
DEFAULT_OUT = os.path.join(ROOT, "assets/models/weapons/dmr_dm5.glb")

DATA = json.load(open(PROFILES))
S = DATA["scale"]
X0, Y0 = DATA["x0"], DATA["y0"]
MAT = kit.MAT
# Skok suwadła i rączki napinającej (m), jak BOLT_TRAVEL w dmr_viewmodel.gd.
BOLT_TRAVEL = 0.09
# Oko za okularem przy celowaniu (m).
EYE_RELIEF = 0.06


def px(x: float, y: float) -> tuple:
	"""Piksel arkusza -> (Y, Z) w metrach."""
	return ((X0 - x) * S, (Y0 - y) * S)


def pxy(x: float) -> float:
	return (X0 - x) * S


def pxz(y: float) -> float:
	return (Y0 - y) * S


def hw(name: str) -> float:
	return DATA["parts"][name]["width"] / 2.0


# Okno wyrzutowe po prawej stronie komory (Y przód/tył, Z dół/góra).
PORT = (pxy(1592), pxy(1442), pxz(373), pxz(333))
CORE = (pxy(1752), pxy(1612), pxz(398), pxz(362))
MAG_TOP = pxz(452)


def build_upper() -> list:
	up = lg.build_part(DATA, "upper", "graphite")
	h = hw("upper")
	py0, py1, pz0, pz1 = PORT
	port = lg.stadium(py0, py1, pz0, pz1, 2)
	cuts = [kit.bm_prism(port, h - 0.006, h + 0.02)]
	core = lg.stadium(CORE[0], CORE[1], CORE[2], CORE[3], 3)
	cuts += lg.side_recess(core, h, 0.005, (-1.0,))
	# forward assist (wnęka) i zaczep zamka po lewej
	cuts += lg.side_recess(lg.stadium(pxy(1440), pxy(1370), pxz(312), pxz(290), 2), h, 0.002, (-1.0,))
	lg.bevel_then_cut(up, cuts, 0.0016, "upper_cut")
	out = [up]
	for x, y in ((1330, 395), (1870, 395)):
		for s in (-1.0, 1.0):
			out.append(lg.screw(pxy(x), pxz(y), 0.003, s * (h + 0.0002)))
	return out


def build_lower() -> list:
	low = lg.build_part(DATA, "lower", "graphite")
	h = hw("lower")
	cuts = []
	# gniazdo magazynka (widać je, gdy magazynek wyjęty)
	m = DATA["parts"]["magazine"]["outlines"][0]
	my0, my1, mz0, mz1 = kit.bbox_px(m)
	cuts.append(kit.bm_box((0.0, (my0 + my1) / 2.0, mz1 + 0.02), (0.028, my1 - my0 - 0.006, 0.07)))
	# panel z oznaczeniami selektora (płytkie)
	cuts += lg.side_recess(lg.stadium(pxy(1620), pxy(1560), pxz(410), pxz(395), 2), h, 0.0015, (-1.0,))
	lg.bevel_then_cut(low, cuts, 0.0015, "lower_cut")
	out = [low]
	for o in DATA["parts"]["lower"]["orange"]:
		out.append(lg.side_plate(o, h, "orange", "lower_orange", (-1.0, 1.0)))
	for x, y in ((1330, 432), (1655, 432), (1760, 438)):
		for s in (-1.0, 1.0):
			out.append(lg.screw(pxy(x), pxz(y), 0.0032, s * (h + 0.0002)))
	return out


def build_handguard() -> list:
	hg = lg.build_part(DATA, "handguard", "graphite")
	h = hw("handguard")
	cuts = lg.traced_recesses(DATA, "handguard", 0.004, 0.02, 0.012)
	# skośne szczeliny: górny rząd (ciemne) i dolny (na wylot do lufy), jak na koncepcie
	for i in range(5):
		x = 592 + i * 105
		cuts += lg.side_recess([px(x + 8, 335), px(x + 92, 335), px(x + 84, 318), px(x, 318)], h, 0.005)
		cuts += lg.side_recess([px(x + 8, 420), px(x + 92, 420), px(x + 84, 436), px(x, 436)], h, 0.008)
	lg.bevel_then_cut(hg, cuts, 0.0016, "hg_cut")
	out = [hg]
	for o in DATA["parts"]["handguard"]["orange"]:
		out.append(lg.side_plate(o, h, "orange", "hg_orange"))
	# panel szyny M-LOK z żeberkami (jak na koncepcie)
	py0, py1 = pxy(808), pxy(622)
	pz0, pz1 = pxz(405), pxz(353)
	for s in (-1.0, 1.0):
		out.append(lg.box("hg_panel", (s * (h + 0.0012), (py0 + py1) / 2.0, (pz0 + pz1) / 2.0),
			(0.0026, py1 - py0, pz1 - pz0), "graphite_dark", 0.0006))
		for i in range(6):
			yy = pxy(650 + i * 26)
			out.append(lg.box("hg_rib", (s * (h + 0.0028), yy, (pz0 + pz1) / 2.0), (0.002, 0.004, pz1 - pz0 - 0.004),
				"graphite", 0.0))
	for x, y in ((1205, 440), (1272, 440)):
		for s in (-1.0, 1.0):
			out.append(lg.screw(pxy(x), pxz(y), 0.003, s * (h * 0.9)))
	return out


def build_scope() -> tuple:
	L = DATA["lathes"]["scope"]
	az = L["axis_z"]
	tube, eye = lg.scope(L["profile"], az, 16, "scope", eps=0.0012)
	out = [tube]
	# krzyż w połowie tuby
	out.append(lg.reticle((eye["y"] + eye["front_y"]) / 2.0 + 0.04, az, eye["r"] * 0.95))
	# wieżyczka elewacji (góra), paralaksy (lewa), wiatru (prawa)
	ty = pxy(1512)
	out.append(lg.lathe_along([(0.008, 0.0135), (0.03, 0.0135), (0.03, 0.0145), (0.038, 0.0145), (0.0385, 0.009)],
		(0.0, ty, az), "Z", 18, "graphite_dark", "turret_top"))
	out.append(lg.lathe_along([(0.008, 0.0155), (0.022, 0.0155), (0.0225, 0.01)], (0.0, ty, az), "X", 20,
		"graphite_dark", "turret_left"))
	knob = lg.lathe_along([(0.008, 0.0105), (0.021, 0.0105), (0.0215, 0.007)], (0.0, ty, az), "X", 16,
		"graphite_dark", "turret_right")
	knob.data.transform(Matrix.Scale(-1.0, 4, Vector((1.0, 0.0, 0.0))))
	knob.data.flip_normals()
	out.append(knob)
	return out, eye, az


def build_muzzle() -> bpy.types.Object:
	L = DATA["lathes"]["muzzle"]
	mz = kit.to_object(kit.bm_lathe(lg.simplify([tuple(p) for p in L["profile"]], 0.0006), L["axis_z"], 14), "muzzle",
		MAT["steel"], smooth=True)
	slots = []
	for x in (120, 162, 204):
		slots.append(kit.bm_box((0.0, pxy(x + 10), 0.0), (0.04, 18 * S, 0.018)))
	kit.apply_boolean(mz, kit.cutter_from(slots, "mz_slots", MAT["recess"]), "DIFFERENCE")
	kit.finish(mz, 0.0, angle=50.0)
	return mz


def build_magazine() -> bpy.types.Object:
	mag = lg.build_part(DATA, "magazine", "polymer")
	w = DATA["parts"]["magazine"]["width"]
	m = DATA["parts"]["magazine"]["outlines"][0]
	my0, my1, mz0, mz1 = kit.bbox_px(m)
	# część schowana w gnieździe (widać ją przy wymianie)
	top = kit.to_object(kit.bm_box((0.0, (my0 + my1) / 2.0 - 0.002, (mz1 + MAG_TOP) / 2.0 - 0.004),
		(w * 0.92, my1 - my0 - 0.012, MAG_TOP - mz1 + 0.008)), "mag_top", MAT["polymer"])
	kit.apply_boolean(mag, top, "UNION")
	# trzy pionowe rowki na bokach
	grooves = []
	for i in range(3):
		yc = my0 + (my1 - my0) * (0.3 + 0.2 * i)
		grooves += lg.side_recess([(yc - 0.003, mz0 + 0.02), (yc + 0.003, mz0 + 0.02), (yc + 0.003, mz1 - 0.012),
			(yc - 0.003, mz1 - 0.012)], w / 2.0, 0.0016)
	lg.bevel_then_cut(mag, grooves, 0.0016, "mag_grooves", "polymer")
	return mag, (my0 + my1) / 2.0


def build() -> dict:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	lg.setup_materials()
	static = []
	static += build_upper()
	static += build_lower()
	static += build_handguard()
	for name, mat, bevel in (("rail", "graphite_dark", 0.0), ("front_sight", "graphite_dark", 0.0008),
			("rear_sight", "graphite_dark", 0.0008), ("mount", "graphite_dark", 0.0), ("gas_block", "steel", 0.0),
			("grip", "polymer", 0.003), ("buttpad", "rubber", 0.0)):
		static.append(lg.build_part(DATA, name, mat, bevel))
	stock = lg.build_part(DATA, "stock", "polymer")
	sh = hw("stock")
	# podpórka policzka (wpuszczona płyta) i regulacja długości jak na koncepcie
	cheek = [px(x, y) for x, y in ((2068, 262), (2352, 262), (2340, 330), (2300, 405), (2160, 405))]
	knob = lg.stadium(pxy(2290), pxy(2190), pxz(545), pxz(512), 3)
	lg.bevel_then_cut(stock, lg.side_recess(cheek, sh, 0.003) + lg.side_recess(knob, sh, 0.004), 0.0022, "stock_cut",
		"polymer_light")
	static.append(stock)
	static.append(build_muzzle())
	bp = DATA["lathes"]["barrel"]["profile"]
	static.append(lg.lathe([(bp[0][0] + 0.002, 0.0112), (pxy(1320), 0.0112)], 0.0, 16, "steel", "barrel"))
	# rura bufora pod kolbą (od komory do kolby)
	static.append(lg.lathe([(pxy(1890), 0.0165), (pxy(1960), 0.0165), (pxy(1965), 0.0145), (pxy(2060), 0.0145)],
		pxz(330), 18, "graphite", "buffer_tube"))
	scope_parts, eye, az = build_scope()
	static += scope_parts
	parts = [x for o in static for x in kit.collect(o)]
	for o in parts:
		kit.bake_modifiers_all(o)
		o.data.validate()
	body = kit.merge(parts, "body")
	root = kit.empty("DM5", (0.0, 0.0, 0.0))
	body.parent = root

	# --- suwadło (widać je w oknie wyrzutowym) ----------------------------------------------
	h = hw("upper")
	py0, py1, pz0, pz1 = PORT
	b_front = py1 + 0.004
	carrier = kit.to_object(kit.bm_box((0.0, b_front - 0.075, (pz0 + pz1) / 2.0), (2.0 * (h - 0.005), 0.15,
		pz1 - pz0 + 0.008)), "carrier", MAT["steel_bright"])
	groove = kit.cutter_from([kit.bm_box((h - 0.005, b_front - 0.03, (pz0 + pz1) / 2.0 + 0.004), (0.004, 0.035, 0.004)),
		kit.bm_box((h - 0.005, b_front - 0.006, (pz0 + pz1) / 2.0 - 0.003), (0.004, 0.006, 0.01))], "car_cut",
		MAT["steel"])
	kit.apply_boolean(carrier, groove, "DIFFERENCE")
	kit.finish(carrier, 0.0006, 1)
	bolt = kit.merge([carrier], "bolt")
	kit.recenter(bolt, Vector((0.0, b_front, (pz0 + pz1) / 2.0)))
	bolt.parent = root

	# --- rączka napinająca (T z tyłu komory pod szyną) --------------------------------------
	cz = pxz(292)
	cy = pxy(1888)
	shaft = lg.box("ch_shaft", (0.0, cy + 0.07, cz), (0.009, 0.14, 0.006), "steel", 0.0005)
	bar = lg.box("ch_bar", (0.0, cy - 0.004, cz), (0.05, 0.012, 0.008), "graphite_dark", 0.0012)
	latch = lg.box("ch_latch", (-0.021, cy - 0.001, cz + 0.002), (0.012, 0.018, 0.007), "graphite_dark", 0.001)
	ch = kit.merge([shaft, bar, latch], "charging_handle")
	kit.recenter(ch, Vector((0.0, cy, cz)))
	ch.parent = root

	# --- pokrywa okna wyrzutowego (zawias na dolnej krawędzi) -------------------------------
	dc = lg.box("dc_plate", (0.0, (py0 + py1) / 2.0, (pz0 + pz1) / 2.0), (0.0022, py1 - py0 + 0.006, pz1 - pz0 + 0.005),
		"graphite", 0.0006)
	rib = lg.box("dc_rib", (0.0014, (py0 + py1) / 2.0, (pz0 + pz1) / 2.0), (0.0014, 0.005, pz1 - pz0), "graphite", 0.0004)
	dust = kit.merge([dc, rib], "dust_cover")
	kit.recenter(dust, Vector((0.0, (py0 + py1) / 2.0, pz0 - 0.0025)))
	dust.location.x += h + 0.0012
	dust.parent = root

	# --- magazynek (10 naboi) ---------------------------------------------------------------
	mag, my = build_magazine()
	mag = kit.merge([mag], "magazine")
	kit.recenter(mag, Vector((0.0, my, MAG_TOP)))
	mag.parent = root
	rnd = lg.cartridge(0.0042, 0.07, "mag_round")
	rnd.data.transform(Matrix.Translation((0.0, -0.004, 0.0045)))
	rnd.parent = mag
	rnd.location = (0.0, 0.0, 0.0)

	# --- spust ------------------------------------------------------------------------------
	trig = lg.build_part(DATA, "trigger", "steel", 0.0005)
	trig = kit.merge([trig], "trigger")
	kit.recenter(trig, Vector((0.0, *px(1650, 516))))
	trig.parent = root

	# --- rdzeń: świecące okno po lewej ------------------------------------------------------
	glow = kit.to_object(kit.bm_prism(lg.stadium(CORE[0] + 0.003, CORE[1] - 0.003, CORE[2] + 0.003, CORE[3] - 0.003, 3),
		-h + 0.0018, -h + 0.0042), "core_glow", MAT["glow"])
	kit.finish(glow, 0.0)
	core = kit.merge([glow], "core")
	kit.recenter(core, Vector((-h, (CORE[0] + CORE[1]) / 2.0, (CORE[2] + CORE[3]) / 2.0)))
	core.parent = root

	# --- punkty dla gry ---------------------------------------------------------------------
	mzl = DATA["lathes"]["muzzle"]
	kit.empty("muzzle", (0.0, mzl["profile"][0][0], mzl["axis_z"]), root)
	kit.empty("ejector", (h + 0.002, (py0 + py1) / 2.0, (pz0 + pz1) / 2.0), root)
	kit.empty("sight_eye", (0.0, eye["y"] - EYE_RELIEF, az), root)
	kit.empty("scope_eyepiece", (0.0, eye["y"], az), root)
	print(f"SCOPE eyepiece_y={eye['y']:.4f} lens_r={eye['r']:.4f} outer_r={eye['outer_back']:.4f} axis_z={az:.4f}")
	for o in root.children_recursive:
		if o.type == "MESH":
			o.data.validate()
	return {"root": root}


def render(out_dir: str) -> None:
	os.makedirs(out_dir, exist_ok=True)
	sc, cam, cam_d = lg.setup_render()
	lg.side_views(out_dir, pxy(1290), pxz(470), 2450 * S)
	cam.location = (0.95, 0.75, 0.40)
	cam.rotation_euler = (math.radians(72), 0, math.radians(128))
	lg.shot(out_dir, "three_quarter_right", 1600, 900)
	bolt = bpy.data.objects["bolt"]
	ch = bpy.data.objects["charging_handle"]
	dust = bpy.data.objects["dust_cover"]
	mag = bpy.data.objects["magazine"]
	bolt.location.y -= BOLT_TRAVEL
	ch.location.y -= BOLT_TRAVEL
	dust.rotation_euler.y = math.radians(100)
	mag.location.z -= 0.08
	lg.shot(out_dir, "mechanics_right", 1600, 900)
	lg.aim(cam, (-0.25, -0.75, 0.3), (0.0, 0.0, 0.03))
	lg.shot(out_dir, "rear_top", 1600, 900)
	bolt.location.y += BOLT_TRAVEL
	ch.location.y += BOLT_TRAVEL
	dust.rotation_euler.y = 0.0
	mag.location.z += 0.08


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

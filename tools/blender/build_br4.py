"""Buduje model karabinu bojowego BR-4 (widok FPP) z profili odrysowanych z konceptu E16 (mechanika: E16b).

    blender -b -P tools/blender/build_br4.py -- [--out plik.glb] [--render katalog] [--blend plik.blend]

Profile części: tools/blender/br4_profiles.json (z trace_br4.py). Układ jak w build_ar7.py: +Y = do przodu
(lufa), +Z = w górę, +X = prawa strona broni; origin na osi lufy nad spustem. Eksport glTF zamienia to na układ
Godota (-Z = do przodu). Wspólne klocki: long_gun_kit.py (graniastosłupy z odrysu, wcięcia, nabój, podgląd).

Rodzina AR: łoże quad-rail z gniazdami M-LOK, krótką szyną boczną i pomarańczowym akcentem, lufa z blokiem gazowym
i kanciastym hamulcem wylotowym, komora ze świecącym oknem rdzenia (lewa), wspomaganiem zamka i pokrywą okna
wyrzutowego (prawa), prosty magazynek na 20 naboi z pomarańczową stopką i paskiem, chwyt pistoletowy, kolba
teleskopowa z podpórką policzka, składane przyrządy awaryjne i zamknięty kolimator (czerwona kropka) na niskim
montażu w połowie komory.

Części ruchome to osobne obiekty z originem w punkcie obrotu/przesuwu:
  bolt (suwadło widoczne w oknie wyrzutowym po prawej, jedzie w -Y o BOLT_TRAVEL), charging_handle (rączka
  napinająca „T” z tyłu komory, jedzie razem z suwadłem tylko przy napinaniu), dust_cover (pokrywa okna
  wyrzutowego, zawias na dole, obrót wokół Y), magazine (20 naboi; + mag_round), trigger, selector (bezpiecznik
  po lewej, obrót wokół X), core (świecące okno rdzenia po lewej).
Kolimator: optic_lens (szybka, półprzezroczysta) i red_dot (świecąca czerwona kropka tuż za szybką, od strony oka).
Puste węzły: muzzle, ejector, sight_eye (oko przy celowaniu: na osi okienka kolimatora, na wysokości kropki).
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
PROFILES = os.path.join(ROOT, "tools/blender/br4_profiles.json")
DEFAULT_OUT = os.path.join(ROOT, "assets/models/weapons/battle_br4.glb")

DATA = json.load(open(PROFILES))
S = DATA["scale"]
X0, Y0 = DATA["x0"], DATA["y0"]
MAT = kit.MAT
# Skok suwadła i rączki napinającej (m), jak BOLT_TRAVEL w battle_viewmodel.gd.
BOLT_TRAVEL = 0.08
# Oko przy celowaniu: nad spustem (jak AR-7), kadr ustawia ads_position w player.tscn.
EYE_Y = -0.17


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
PORT = (pxy(1602), pxy(1452), pxz(380), pxz(336))
# Okno rdzenia po lewej.
CORE = (pxy(1754), pxy(1604), pxz(404), pxz(356))
# Górna krawędź magazynka w gnieździe.
MAG_TOP = pxz(448)
# Okienko kolimatora: przelot wzdłuż Y (Z dół/góra) i płaszczyzna szybki z kropką.
WIN_Z = (pxz(201), pxz(146))
LENS_Y = pxy(1448)


def setup_materials() -> None:
	lg.setup_materials()
	MAT["dot_lens"] = kit.make_mat("dot_lens", "5f97a8", 0.3, 0.05, alpha=0.14)
	MAT["red_dot"] = kit.make_mat("red_dot", "ff1608", 0.0, 0.4, emit=2.2)


def build_upper() -> list:
	up = lg.build_part(DATA, "upper", "graphite")
	h = hw("upper")
	py0, py1, pz0, pz1 = PORT
	cuts = [kit.bm_prism(lg.stadium(py0, py1, pz0, pz1, 2), h - 0.006, h + 0.02)]
	cuts += lg.side_recess(lg.stadium(CORE[0], CORE[1], CORE[2], CORE[3], 3), h, 0.005, (-1.0,))
	# wnęka nad oknem rdzenia (jak na koncepcie) i płytka z oznaczeniami po lewej
	cuts += lg.side_recess(lg.stadium(pxy(1470), pxy(1384), pxz(356), pxz(320), 2), h, 0.002, (-1.0,))
	# rowek wzdłuż komory (przejście góra/dół, oba boki)
	cuts += lg.side_recess([px(1310, 352), px(1600, 352), px(1600, 349), px(1310, 349)], h, 0.0012)
	lg.bevel_then_cut(up, cuts, 0.0016, "upper_cut")
	out = [up]
	# ramka okna rdzenia (wystająca obwódka)
	fr = lg.stadium(CORE[0] - 0.004, CORE[1] + 0.004, CORE[2] - 0.004, CORE[3] + 0.004, 3)
	frame = lg.side_plate(fr, h, "graphite_dark", "core_frame", (-1.0,))
	inner = kit.cutter_from([kit.bm_prism(lg.stadium(CORE[0], CORE[1], CORE[2], CORE[3], 3), -h - 0.01, -h + 0.01)],
		"core_frame_cut", MAT["recess"])
	frame.modifiers.clear()
	kit.apply_boolean(frame, inner, "DIFFERENCE")
	kit.finish(frame, 0.0)
	out.append(frame)
	# wspomaganie zamka (prawa, z tyłu): krótki walec skośnie w bok
	fa = lg.lathe_along([(0.0, 0.0072), (0.009, 0.0072), (0.0095, 0.0062), (0.012, 0.0062)],
		(h - 0.002, pxy(1842), pxz(346)), "X", 10, "graphite_dark", "forward_assist")
	out.append(fa)
	for x, y in ((1330, 395), (1862, 395)):
		for s in (-1.0, 1.0):
			out.append(lg.screw(pxy(x), pxz(y), 0.0028, s * (h + 0.0002)))
	return out


def build_lower() -> list:
	low = lg.build_part(DATA, "lower", "graphite")
	h = hw("lower")
	cuts = []
	# gniazdo magazynka (widać je, gdy magazynek wyjęty)
	m = DATA["parts"]["magazine"]["outlines"][0]
	my0, my1, mz0, mz1 = kit.bbox_px(m)
	cuts.append(kit.bm_box((0.0, (my0 + my1) / 2.0, MAG_TOP - 0.033), (0.0236, my1 - my0 - 0.008, 0.07)))
	# płytki panel z oznaczeniami selektora
	cuts += lg.side_recess(lg.stadium(pxy(1810), pxy(1730), pxz(472), pxz(452), 2), h, 0.0012, (-1.0,))
	lg.bevel_then_cut(low, cuts, 0.0015, "lower_cut", "graphite_dark")
	out = [low]
	for o in DATA["parts"]["lower"]["orange"]:
		out.append(lg.side_plate(o, h, "orange", "lower_orange", (-1.0, 1.0)))
	for x, y in ((1332, 440), (1712, 440), (1852, 440), (1652, 485)):
		for s in (-1.0, 1.0):
			out.append(lg.screw(pxy(x), pxz(y), 0.003, s * (h + 0.0002)))
	# zaczep zamka (lewa): łopatka nad gniazdem magazynka
	out.append(lg.box("bolt_catch", (-h - 0.0016, pxy(1560), pxz(412)), (0.003, 0.012, 0.03), "graphite_dark",
		0.0008))
	out.append(lg.box("bolt_catch_pad", (-h - 0.003, pxy(1560), pxz(392)), (0.003, 0.015, 0.011), "graphite_dark",
		0.001))
	# przycisk zwalniania magazynka (prawa)
	out.append(lg.lathe_along([(0.0, 0.0055), (0.0035, 0.0055), (0.004, 0.0045)], (h - 0.0005, pxy(1585), pxz(472)),
		"X", 8, "graphite_dark", "mag_release"))
	return out


def build_handguard() -> list:
	hg = lg.build_part(DATA, "handguard", "graphite")
	h = hw("handguard")
	cuts = []
	# M-LOK: górny rząd skośnych gniazd (ciemne), dolny rząd na wylot (do lufy), środkowe za szyną boczną
	for x in (637, 745, 850, 958, 1063):
		cuts += lg.side_recess([px(x, 336), px(x + 82, 336), px(x + 90, 317), px(x + 8, 317)], h, 0.012)
		cuts += lg.side_recess([px(x + 8, 419), px(x + 90, 419), px(x + 82, 438), px(x, 438)], h, 0.014)
	for x0, x1 in ((872, 912), (935, 1025), (1050, 1137)):
		cuts += lg.side_recess(lg.stadium(pxy(x1), pxy(x0), pxz(390), pxz(364), 4), h, 0.005)
	lg.bevel_then_cut(hg, cuts, 0.0016, "hg_cut")
	out = [hg]
	for o in DATA["parts"]["handguard"]["orange"]:
		out.append(lg.side_plate(o, h, "orange", "hg_orange"))
	# krótka szyna boczna (oba boki) z żeberkami i śrubami
	py0, py1 = pxy(868), pxy(620)
	pz0, pz1 = pxz(404), pxz(346)
	for s in (-1.0, 1.0):
		out.append(lg.box("hg_panel", (s * (h + 0.0013), (py0 + py1) / 2.0, (pz0 + pz1) / 2.0),
			(0.0026, py1 - py0, pz1 - pz0), "graphite_dark", 0.0006))
		for i in range(6):
			yy = pxy(680 + i * 26)
			out.append(lg.box("hg_rib", (s * (h + 0.0032), yy, (pz0 + pz1) / 2.0), (0.0024, 0.0045, pz1 - pz0 - 0.003),
				"graphite_dark", 0.0003))
		for x in (642, 846):
			out.append(lg.screw(pxy(x), pxz(375), 0.0034, s * (h + 0.0026)))
	for x, y in ((1212, 440), (1276, 440)):
		for s in (-1.0, 1.0):
			out.append(lg.screw(pxy(x), pxz(y), 0.003, s * (h * 0.94)))
	return out


def build_optic() -> list:
	"""Zamknięty kolimator: korpus z odrysu z przelotem okienka, pokrętła na boku, szybka i czerwona kropka."""
	op = lg.build_part(DATA, "optic", "graphite_dark")
	h = hw("optic")
	z0, z1 = WIN_Z
	ys, ye, zs, ze = kit.bbox_px([q for o in DATA["parts"]["optic"]["outlines"] for q in o])
	win = kit.octagon(2.0 * (h - 0.0026), z0, z1, 0.004)
	cuts = [kit.bm_section(win, ys - 0.01, ye + 0.01)]
	# owalna wnęka z pokrętłami (oba boki)
	knob_y = (pxy(1552), pxy(1460))
	cuts += lg.side_recess(lg.stadium(knob_y[0], knob_y[1], pxz(245), pxz(208), 4), h, 0.0015)
	lg.bevel_then_cut(op, cuts, 0.0014, "optic_cut", "graphite_dark")
	out = [op]
	for x in (1484, 1530):
		for s in (-1.0, 1.0):
			knob = lg.lathe_along([(0.0, 0.0072), (0.0022, 0.0072), (0.0026, 0.006)],
				(s * (h - 0.0015), pxy(x), pxz(226)), "X", 10, "graphite", "optic_knob")
			if s < 0.0:
				knob.data.transform(Matrix.Translation((-s * (h - 0.0015), 0.0, 0.0)))
				knob.data.transform(Matrix.Scale(-1.0, 4, Vector((1.0, 0.0, 0.0))))
				knob.data.transform(Matrix.Translation((s * (h - 0.0015), 0.0, 0.0)))
				knob.data.flip_normals()
			out.append(knob)
			out.append(lg.box("optic_slot", (s * (h + 0.0012), pxy(x), pxz(226)), (0.001, 0.009, 0.0016), "recess", 0.0))
	for x in (1440, 1585):
		for s in (-1.0, 1.0):
			out.append(lg.screw(pxy(x), pxz(229), 0.0024, s * (h + 0.0002)))
	return out


def build_mount() -> list:
	m = lg.build_part(DATA, "optic_mount", "graphite_dark", 0.0006)
	h = hw("optic_mount")
	out = [m]
	for x in (1484, 1578):
		for s in (-1.0, 1.0):
			out.append(lg.screw(pxy(x), pxz(282), 0.0042, s * (h + 0.0002)))
	return out


def build_muzzle() -> bpy.types.Object:
	"""Kanciasty hamulec wylotowy (przekrój ośmiokątny) z dwoma oknami na wylot."""
	L = DATA["lathes"]["muzzle"]
	mz = kit.to_object(kit.bm_lathe(lg.simplify([tuple(p) for p in L["profile"]], 0.0006), L["axis_z"], 8), "muzzle",
		MAT["steel"], smooth=True)
	slots = []
	for x0, x1 in ((118, 148), (164, 196)):
		slots.append(kit.bm_box((0.0, (pxy(x0) + pxy(x1)) / 2.0, 0.0), (0.05, (x1 - x0) * S, 0.012)))
	kit.apply_boolean(mz, kit.cutter_from(slots, "mz_slots", MAT["recess"]), "DIFFERENCE")
	kit.finish(mz, 0.0, angle=50.0)
	return mz


def build_magazine() -> tuple:
	mag = lg.build_part(DATA, "magazine", "polymer")
	w = DATA["parts"]["magazine"]["width"]
	m = DATA["parts"]["magazine"]["outlines"][0]
	my0, my1, mz0, mz1 = kit.bbox_px(m)
	# część schowana w gnieździe (widać ją przy wymianie)
	top = kit.to_object(kit.bm_box((0.0, (my0 + my1) / 2.0 - 0.001, (mz1 + MAG_TOP) / 2.0 - 0.004),
		(w * 0.9, my1 - my0 - 0.01, MAG_TOP - mz1 + 0.008)), "mag_top", MAT["polymer"])
	kit.apply_boolean(mag, top, "UNION")
	# trzy pionowe żebra-rowki na bokach i okienko podglądu u góry
	grooves = []
	for i in range(3):
		yc = my0 + (my1 - my0) * (0.28 + 0.22 * i)
		grooves += lg.side_recess([(yc - 0.0028, mz0 + 0.018), (yc + 0.0028, mz0 + 0.018), (yc + 0.0028, mz1 - 0.012),
			(yc - 0.0028, mz1 - 0.012)], w / 2.0, 0.0015)
	lg.bevel_then_cut(mag, grooves, 0.0015, "mag_grooves", "polymer")
	out = [mag]
	# pomarańczowa stopka (pochyła jak dno magazynka) i poziomy pasek nad nią
	fz = min(p[1] for p in m if p[0] > my1 - 0.01)
	rz = min(p[1] for p in m if p[0] < my0 + 0.01)
	base = [(my0 + 0.0015, rz + 0.0004), (my1 + 0.0006, fz - 0.0006), (my1 + 0.0006, fz + 0.0075),
		(my0 + 0.0002, rz + 0.0085)]
	plate = kit.to_object(kit.bm_prism(base, -w / 2.0 - 0.0008, w / 2.0 + 0.0008), "mag_base", MAT["orange"])
	kit.finish(plate, 0.0012, 1)
	out.append(plate)
	stripe = [(my0 + 0.004, rz + 0.016), (my1 - 0.004, fz + 0.016), (my1 - 0.004, fz + 0.0195),
		(my0 + 0.004, rz + 0.0195)]
	out.append(lg.side_plate(stripe, w / 2.0, "orange", "mag_stripe"))
	return out, (my0 + my1) / 2.0


def build_stock() -> list:
	stock = lg.build_part(DATA, "stock", "polymer")
	sh = hw("stock")
	cuts = lg.traced_recesses(DATA, "stock", 0.0025, 0.03, 0.01)
	lg.bevel_then_cut(stock, cuts, 0.0022, "stock_cut", "polymer")
	out = [stock]
	# podpórka policzka: jaśniejsza nakładka na górze kolby
	cheek = [px(x, y) for x, y in ((2064, 318), (2356, 316), (2366, 326), (2362, 392), (2340, 404), (2120, 404),
		(2064, 340))]
	c = kit.to_object(kit.bm_prism(cheek, -sh - 0.0009, sh + 0.0009), "cheek", MAT["polymer_light"])
	kit.finish(c, 0.002, 1)
	out.append(c)
	return out


def build_grip() -> list:
	g = lg.build_part(DATA, "grip", "polymer")
	panel = [px(x, y) for x, y in ((1768, 602), (1806, 596), (1900, 724), (1898, 752), (1820, 762), (1786, 680))]
	cuts = lg.side_recess(panel, hw("grip"), 0.0018)
	lg.bevel_then_cut(g, cuts, 0.003, "grip_cut", "graphite_dark")
	return [g]


def build() -> dict:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	setup_materials()
	static = []
	static += build_upper()
	static += build_lower()
	static += build_handguard()
	static += build_optic()
	static += build_mount()
	static += build_stock()
	static += build_grip()
	for name, mat, bevel in (("rail", "graphite_dark", 0.0), ("front_sight", "graphite_dark", 0.0008),
			("rear_sight", "graphite_dark", 0.0008), ("gas_block", "steel", 0.0006), ("buttpad", "rubber", 0.0)):
		static.append(lg.build_part(DATA, name, mat, bevel))
	static.append(build_muzzle())
	bp = DATA["lathes"]["barrel"]["profile"]
	static.append(lg.lathe([(bp[0][0] + 0.002, 0.0098), (pxy(1310), 0.0098)], 0.0, 16, "steel", "barrel"))
	bt = DATA["lathes"]["buffer_tube"]
	static.append(lg.lathe(lg.simplify([tuple(p) for p in bt["profile"]], 0.0005) + [(pxy(2000), 0.0155)],
		bt["axis_z"], 18, "graphite", "buffer_tube"))
	parts = [x for o in static for x in kit.collect(o)]
	for o in parts:
		kit.bake_modifiers_all(o)
		o.data.validate()
	body = kit.merge(parts, "body")
	root = kit.empty("BR4", (0.0, 0.0, 0.0))
	body.parent = root

	# --- kolimator: szybka i kropka ----------------------------------------------------------
	h_op = hw("optic")
	z0, z1 = WIN_Z
	zc = (z0 + z1) / 2.0
	lens = kit.to_object(kit.bm_section(kit.octagon(2.0 * (h_op - 0.0024), z0 - 0.0004, z1 + 0.0004, 0.0042),
		LENS_Y - 0.0006, LENS_Y + 0.0006), "optic_lens_src", MAT["dot_lens"])
	kit.finish(lens, 0.0)
	lens = kit.merge([lens], "optic_lens")
	kit.recenter(lens, Vector((0.0, LENS_Y, zc)))
	lens.parent = root
	dot = kit.to_object(kit.bm_lathe([(LENS_Y - 0.0016, 0.0007), (LENS_Y - 0.0011, 0.0007)], zc, 12), "red_dot_src",
		MAT["red_dot"])
	dot = kit.merge([dot], "red_dot")
	kit.recenter(dot, Vector((0.0, LENS_Y - 0.0013, zc)))
	dot.parent = root

	# --- suwadło (widać je w oknie wyrzutowym) ----------------------------------------------
	h = hw("upper")
	py0, py1, pz0, pz1 = PORT
	b_front = py1 + 0.004
	carrier = kit.to_object(kit.bm_box((0.0, b_front - 0.07, (pz0 + pz1) / 2.0), (2.0 * (h - 0.005), 0.14,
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
	cz = pxz(304)
	cy = pxy(1874)
	shaft = lg.box("ch_shaft", (0.0, cy + 0.065, cz), (0.009, 0.13, 0.006), "steel", 0.0005)
	bar = lg.box("ch_bar", (0.0, cy - 0.003, cz), (0.044, 0.011, 0.0075), "graphite_dark", 0.0012)
	latch = lg.box("ch_latch", (-0.019, cy + 0.006, cz + 0.002), (0.012, 0.024, 0.0065), "graphite_dark", 0.001)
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

	# --- magazynek (20 naboi) ---------------------------------------------------------------
	mag_parts, my = build_magazine()
	mag = kit.merge(mag_parts, "magazine")
	kit.recenter(mag, Vector((0.0, my, MAG_TOP)))
	mag.parent = root
	rnd = lg.cartridge(0.0033, 0.057, "mag_round")
	rnd.data.transform(Matrix.Translation((0.0, -0.002, 0.0036)))
	rnd.parent = mag
	rnd.location = (0.0, 0.0, 0.0)

	# --- spust ------------------------------------------------------------------------------
	trig = lg.build_part(DATA, "trigger", "steel", 0.0005)
	trig = kit.merge([trig], "trigger")
	kit.recenter(trig, Vector((0.0, *px(1668, 526))))
	trig.parent = root

	# --- bezpiecznik (lewa): okrągła piasta i dźwignia do tyłu ------------------------------
	hl = hw("lower")
	sp = Vector((-hl - 0.0012, *px(1752, 471)))
	hub = lg.lathe_along([(0.0, 0.0058), (0.0024, 0.0058), (0.0028, 0.0048)], (0.0, 0.0, 0.0), "X", 14, "graphite_dark",
		"sel_hub")
	hub.data.transform(Matrix.Scale(-1.0, 4, Vector((1.0, 0.0, 0.0))))
	hub.data.flip_normals()
	hub.data.transform(Matrix.Translation(sp + Vector((0.0012, 0.0, 0.0))))
	lever = lg.box("sel_lever", (sp.x - 0.0012, sp.y - 0.011, sp.z - 0.0004), (0.0026, 0.022, 0.0062), "graphite_dark",
		0.001)
	sel = kit.merge([hub, lever], "selector")
	kit.recenter(sel, sp)
	sel.parent = root

	# --- rdzeń: świecące okno po lewej ------------------------------------------------------
	hu = hw("upper")
	glow = kit.to_object(kit.bm_prism(lg.stadium(CORE[0] + 0.003, CORE[1] - 0.003, CORE[2] + 0.003, CORE[3] - 0.003, 3),
		-hu + 0.0018, -hu + 0.0042), "core_glow", MAT["glow"])
	kit.finish(glow, 0.0)
	core = kit.merge([glow], "core")
	kit.recenter(core, Vector((-hu, (CORE[0] + CORE[1]) / 2.0, (CORE[2] + CORE[3]) / 2.0)))
	core.parent = root

	# --- punkty dla gry ---------------------------------------------------------------------
	mzl = DATA["lathes"]["muzzle"]
	kit.empty("muzzle", (0.0, mzl["profile"][0][0], mzl["axis_z"]), root)
	kit.empty("ejector", (h + 0.002, (py0 + py1) / 2.0, (pz0 + pz1) / 2.0), root)
	kit.empty("sight_eye", (0.0, EYE_Y, zc), root)
	print(f"SIGHT lens_y={LENS_Y:.4f} dot_z={zc:.5f} window={z1 - z0:.4f}x{2.0 * (h_op - 0.0026):.4f}")
	for o in root.children_recursive:
		if o.type == "MESH":
			o.data.validate()
	return {"root": root}


def render(out_dir: str) -> None:
	os.makedirs(out_dir, exist_ok=True)
	sc, cam, cam_d = lg.setup_render()
	lg.side_views(out_dir, pxy(1279), pxz(480), 2400 * S)
	cam.location = (0.85, 0.62, 0.34)
	cam.rotation_euler = (math.radians(72), 0, math.radians(128))
	lg.shot(out_dir, "three_quarter_right", 1600, 900)
	cam.location = (-0.85, 0.62, 0.34)
	cam.rotation_euler = (math.radians(72), 0, math.radians(-128))
	lg.shot(out_dir, "three_quarter_left", 1600, 900)
	bolt = bpy.data.objects["bolt"]
	ch = bpy.data.objects["charging_handle"]
	dust = bpy.data.objects["dust_cover"]
	mag = bpy.data.objects["magazine"]
	bolt.location.y -= BOLT_TRAVEL
	ch.location.y -= BOLT_TRAVEL
	dust.rotation_euler.y = math.radians(100)
	mag.location.z -= 0.08
	cam.location = (0.85, 0.62, 0.34)
	cam.rotation_euler = (math.radians(72), 0, math.radians(128))
	lg.shot(out_dir, "mechanics_right", 1600, 900)
	lg.aim(cam, (-0.06, -0.6, 0.16), (0.0, 0.1, 0.05))
	lg.shot(out_dir, "rear_top", 1600, 900)
	# przez okienko kolimatora (z oka)
	cam.data.angle = math.radians(20)
	lg.aim(cam, (0.0, EYE_Y, (WIN_Z[0] + WIN_Z[1]) / 2.0), (0.0, 1.0, (WIN_Z[0] + WIN_Z[1]) / 2.0))
	lg.shot(out_dir, "sight_view", 1200, 900)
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

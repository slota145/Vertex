"""Buduje model strzelby SG-12 (widok FPP) z profili odrysowanych z konceptu E12.

    blender -b -P tools/blender/build_sg12.py -- [--out plik.glb] [--render katalog] [--blend plik.blend]

Profile części: tools/blender/sg12_profiles.json (z trace_sg12.py). Układ jak w build_ar7.py: +Y = do przodu
(lufa), +Z = w górę, +X = prawa strona broni; origin na osi lufy nad spustem. Eksport glTF zamienia to na
układ Godota (-Z = do przodu).

Części ruchome to osobne obiekty z originem w punkcie obrotu/przesuwu:
  pump (czółno z listwami, jedzie w -Y o PUMP_TRAVEL), bolt (zamek w oknie wyrzutowym, jedzie razem z czółnem),
  loading_gate (klapka okna ładowania pod komorą, zawias z tyłu, obrót wokół X), trigger, core (świecące
  szczeliny rdzenia po obu stronach), shell (nabój: pomarańczowa łuska, grafitowa stopka; spoczynek = nabój
  wsunięty do komory, gra robi z niego kopie do dłoni i wyrzucanych łusek).
Puste węzły: muzzle, ejector, sight_eye (środek okienka kolimatora), gate_mouth (wlot okna ładowania).
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_ar7 as kit  # noqa: E402  (pomocnicze: materiały, siatki, fazki, scalanie)

ROOT = kit.ROOT
PROFILES = os.path.join(ROOT, "tools/blender/sg12_profiles.json")
DEFAULT_OUT = os.path.join(ROOT, "assets/models/weapons/shotgun_sg12.glb")

DATA = json.load(open(PROFILES))
S = DATA["scale"]
X0, Y0 = DATA["x0"], DATA["y0"]
# Skok czółna i zamka (m), jak PUMP_TRAVEL w shotgun_viewmodel.gd.
PUMP_TRAVEL = 0.075
# Nabój 12/70: promień łuski, długość, stopka (grafit) i jej kryza.
SHELL_R = 0.0104
SHELL_LEN = 0.07
SHELL_BASE = 0.015
SHELL_RIM_R = 0.0113
SEGS = 14
MAT = kit.MAT


def px(x: float, y: float) -> tuple:
	"""Piksel arkusza -> (Y, Z) w metrach."""
	return ((X0 - x) * S, (Y0 - y) * S)


def pxy(x: float) -> float:
	return (X0 - x) * S


def pxz(y: float) -> float:
	return (Y0 - y) * S


def setup_materials() -> None:
	kit.setup_materials()
	MAT["orange_dark"] = kit.make_mat("orange_dark", "b44c14", 0.0, 0.55)
	MAT["hull"] = kit.make_mat("hull", "e05a1c", 0.0, 0.45)
	MAT["base"] = kit.make_mat("base", "3a3d42", 0.6, 0.35)


# --- geometria pomocnicza ------------------------------------------------------------------

def stadium(y0: float, y1: float, z0: float, z1: float, segs: int = 4) -> list:
	"""Zaokrąglony prostokąt (Y, Z): końce półokrągłe."""
	r = (z1 - z0) / 2.0
	zc = (z0 + z1) / 2.0
	pts = []
	for i in range(segs + 1):
		a = -math.pi / 2.0 + math.pi * i / segs
		pts.append((y1 - r + r * math.cos(a), zc + r * math.sin(a)))
	for i in range(segs + 1):
		a = math.pi / 2.0 + math.pi * i / segs
		pts.append((y0 + r + r * math.cos(a), zc + r * math.sin(a)))
	return pts


def build_part(name: str) -> bpy.types.Object:
	p = DATA["parts"][name]
	w = p["width"]
	bm = bmesh.new()
	for o in p["outlines"]:
		kit.bm_prism(o, -w / 2.0, w / 2.0, bm)
	obj = kit.to_object(bm, name, MAT[PART_MAT[name]])
	ys, ye, zs, ze = kit.bbox_px([q for o in p["outlines"] for q in o])
	if p["front"] in ("oct", "round"):
		ch = w * (0.28 if p["front"] == "oct" else 0.42)
		sec = kit.bm_section(kit.octagon(w * 1.0001, zs, ze, ch), ys - 0.01, ye + 0.01)
		kit.apply_boolean(obj, kit.to_object(sec, name + "_sec", MAT[PART_MAT[name]]), "INTERSECT")
	if p["holes"]:
		cut = kit.cutter_from([kit.bm_prism(h, -w, w) for h in p["holes"]], name + "_holes", MAT[PART_MAT[name]])
		kit.apply_boolean(obj, cut, "DIFFERENCE")
	return obj


def bevel_then_cut(obj: bpy.types.Object, cuts: list, bevel: float, name: str, mat: str = "recess") -> None:
	"""Fazka na bryle przed wycięciami (krawędzie wcięć bez fazek = mniej trójkątów), potem ważone normalne."""
	obj.data.use_auto_smooth = True
	obj.data.auto_smooth_angle = math.radians(35.0)
	b = obj.modifiers.new("bevel", "BEVEL")
	b.width = bevel
	b.segments = 1
	b.limit_method = "ANGLE"
	b.angle_limit = math.radians(35.0)
	b.harden_normals = True
	b.use_clamp_overlap = True
	kit.apply_boolean(obj, kit.cutter_from(cuts, name, MAT[mat]), "DIFFERENCE")
	kit.finish(obj, 0.0)


def side_recess(outline: list, half_w: float, depth: float, sides=(-1.0, 1.0)) -> list:
	"""Wcięcia o obrysie (Y, Z) w bokach bryły o połowie szerokości half_w."""
	out = []
	for s in sides:
		if s > 0:
			out.append(kit.bm_prism(outline, half_w - depth, half_w + 0.02))
		else:
			out.append(kit.bm_prism(outline, -half_w - 0.02, -half_w + depth))
	return out


def side_plate(outline: list, half_w: float, mat: str, name: str, sides=(-1.0, 1.0)) -> bpy.types.Object:
	bm = bmesh.new()
	for s in sides:
		if s > 0:
			kit.bm_prism(outline, half_w - 0.0012, half_w + 0.0008, bm)
		else:
			kit.bm_prism(outline, -half_w - 0.0008, -half_w + 0.0012, bm)
	obj = kit.to_object(bm, name, MAT[mat])
	kit.finish(obj, 0.0)
	return obj


def lathe(profile: list, axis_z: float, segs: int, mat: str, name: str) -> bpy.types.Object:
	obj = kit.to_object(kit.bm_lathe(profile, axis_z, segs), name, MAT[mat], smooth=True)
	kit.finish(obj, 0.0, angle=50.0)
	return obj


def screw(y: float, z: float, r: float, x: float, name: str = "screw") -> bpy.types.Object:
	"""Łeb śruby na boku (oś X), x = położenie lica (znak = strona)."""
	s = 1.0 if x > 0 else -1.0
	o = kit.to_object(kit.bm_lathe([(0.0, r), (0.0012, r * 0.8)], 0.0, 10), name, MAT["steel"], smooth=True)
	o.data.transform(Matrix.Rotation(math.radians(-90.0 * s), 4, "Z"))
	o.data.transform(Matrix.Translation((x, y, z)))
	kit.finish(o, 0.0, angle=50.0)
	return o


PART_MAT = {
	"front_sight": "graphite_dark", "optic": "graphite_dark", "rear_sight": "graphite_dark", "rail": "graphite_dark",
	"heat_shield": "orange", "clamp": "graphite_dark", "pump": "polymer", "trigger": "steel", "guard": "polymer",
	"receiver": "graphite", "buttpad": "rubber", "stock": "polymer",
}
PART_BEVEL = {"receiver": 0.0018, "stock": 0.0025, "pump": 0.002, "heat_shield": 0.0012, "optic": 0.0012,
	"guard": 0.0012, "buttpad": 0.002, "trigger": 0.0005}

# Okno wyrzutowe (prawa strona; po lewej płytkie wcięcie w tym samym kształcie) i okno ładowania (spód).
PORT = (pxy(1350), pxy(1125), pxz(395), pxz(335))
GATE = (pxy(1270), pxy(1092))
GATE_W = 0.026
MAG_Z = DATA["lathes"]["mag_tube"]["axis_z"]
MAG_R = 40.0 * S
BARREL_R = 38.0 * S
RECEIVER_FRONT = pxy(1022)
RECEIVER_BOTTOM = pxz(504)


def build_receiver() -> bpy.types.Object:
	rec = build_part("receiver")
	hw = DATA["parts"]["receiver"]["width"] / 2.0
	py0, py1, pz0, pz1 = PORT
	port = stadium(py0, py1, pz0, pz1)
	cuts = [kit.bm_prism(port, -0.003, hw + 0.02)]                      # okno wyrzutowe na wylot do środka
	cuts += side_recess(port, hw, 0.004, (-1.0,))                          # lewa: płytkie wcięcie
	# okno ładowania w spodzie (do osi rury magazynka)
	cuts.append(kit.bm_box((0.0, (GATE[0] + GATE[1]) / 2.0, RECEIVER_BOTTOM + 0.004),
		(GATE_W, GATE[1] - GATE[0], 0.04)))
	# gniazda rdzenia po obu bokach
	core = stadium(pxy(1215), pxy(1135), pxz(470), pxz(440))
	cuts += side_recess(core, hw, 0.005)
	bevel_then_cut(rec, cuts, PART_BEVEL["receiver"], "rec_cut")
	out = [rec]
	# pomarańczowe płytki za oknem wyrzutowym (obrys z arkusza, wygładzony ręcznie)
	plate = [px(x, y) for x, y in ((1336, 362), (1348, 352), (1522, 352), (1566, 388), (1566, 420), (1550, 436),
		(1352, 436), (1332, 414))]
	out.append(side_plate(plate, hw, "orange", "rec_orange"))
	for x, y in ((1415, 456), (1572, 456), (1700, 470)):
		for s in (-1.0, 1.0):
			out.append(screw(pxy(x), pxz(y), 0.0035, s * (hw + 0.0002)))
	return out


def build_heat_shield() -> list:
	sh = build_part("heat_shield")
	hw = DATA["parts"]["heat_shield"]["width"] / 2.0
	# ukośne szczeliny (ciemne) jak na koncepcie
	slots = []
	for i in range(9):
		x = 395 + i * 55
		pts = [px(x, 316), px(x + 16, 316), px(x + 46, 352), px(x + 30, 352)]
		slots += side_recess(pts, hw, 0.006)
	bevel_then_cut(sh, slots, PART_BEVEL["heat_shield"], "hs_slots")
	out = [sh]
	for x in (350, 990):
		for s in (-1.0, 1.0):
			out.append(screw(pxy(x), pxz(357), 0.0032, s * (hw * 0.86)))
	return out


def build_pump() -> bpy.types.Object:
	pump = build_part("pump")
	hw = DATA["parts"]["pump"]["width"] / 2.0
	cuts = []
	# żeberka (pionowe rowki) w dolnej połowie i podłużny rowek u góry
	for i in range(13):
		x = 452 + i * 23.5
		cuts += side_recess([px(x, 452), px(x + 9, 452), px(x + 9, 516), px(x, 516)], hw, 0.003)
	cuts += side_recess(stadium(pxy(732), pxy(395), pxz(428), pxz(408)), hw, 0.003)
	bevel_then_cut(pump, cuts, PART_BEVEL["pump"], "pump_cut")
	# listwy zamka: od tyłu czółna wzdłuż rury magazynka do komory (chowają się w niej)
	y_rear = pxy(828)
	bars = []
	for s in (-1.0, 1.0):
		b = kit.to_object(kit.bm_box((s * (MAG_R + 0.0015), y_rear - 0.05, MAG_Z + 0.004), (0.003, 0.11, 0.008)),
			"action_bar", MAT["steel"])
		kit.finish(b, 0.0005)
		bars.append(b)
	obj = kit.merge([pump] + bars, "pump")
	kit.recenter(obj, Vector((0.0, y_rear, MAG_Z)))
	return obj


def build_shell() -> bpy.types.Object:
	"""Nabój wzdłuż +Y (stopka z tyłu), origin w środku długości."""
	h = SHELL_LEN / 2.0
	hull = kit.to_object(kit.bm_lathe([(-h + SHELL_BASE - 0.001, SHELL_R * 0.97), (h - 0.003, SHELL_R),
		(h, SHELL_R * 0.82)], 0.0, SEGS), "shell_hull", MAT["hull"], smooth=True)
	base = kit.to_object(kit.bm_lathe([(-h, SHELL_RIM_R), (-h + 0.0016, SHELL_RIM_R), (-h + 0.0018, SHELL_R * 1.01),
		(-h + SHELL_BASE, SHELL_R * 1.01)], 0.0, SEGS), "shell_base", MAT["base"], smooth=True)
	kit.finish(hull, 0.0, angle=50.0)
	kit.finish(base, 0.0, angle=50.0)
	return kit.merge([hull, base], "shell")


def build() -> dict:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	setup_materials()
	static = []
	static += build_receiver()
	static += build_heat_shield()
	for name in ("front_sight", "rear_sight", "rail", "clamp", "guard", "stock", "buttpad", "optic"):
		o = build_part(name)
		static.append(o)
	stock = next(o for o in static if o.name == "stock")
	shw = DATA["parts"]["stock"]["width"] / 2.0
	# panel chwytu na szyjce kolby i gniazdo zaczepu pasa
	grip_panel = [px(1735, 445), px(1790, 432), px(1905, 610), px(1890, 640), px(1840, 650), px(1765, 545)]
	sling = [px(2140, 520), px(2290, 520), px(2290, 640), px(2140, 640)]
	bevel_then_cut(stock, side_recess(grip_panel, shw, 0.003) + side_recess(sling, shw, 0.004),
		PART_BEVEL["stock"], "stock_cut", "polymer_light")
	optic = next(o for o in static if o.name == "optic")
	# okienko kolimatora (przelot wzdłuż Y) w wysokiej części celownika + szybka z kropką
	ow_a, ow_b = pxy(1238), pxy(1150)
	oz0, oz1 = pxz(262), pxz(186)
	kit.apply_boolean(optic, kit.cutter_from([kit.bm_box((0.0, (ow_a + ow_b) / 2.0, (oz0 + oz1) / 2.0),
		(0.024, 0.2, oz1 - oz0))], "optic_win", MAT["recess"]), "DIFFERENCE")
	lens = kit.to_object(kit.bm_box((0.0, (ow_a + ow_b) / 2.0, (oz0 + oz1) / 2.0), (0.026, 0.0015, oz1 - oz0)),
		"optic_lens", MAT["lens"])
	dot = kit.to_object(kit.bm_box((0.0, (ow_a + ow_b) / 2.0 - 0.001, (oz0 + oz1) / 2.0), (0.0016, 0.0005, 0.0016)),
		"optic_dot", MAT["glow"])
	sight_eye = (0.0, 0.0, (oz0 + oz1) / 2.0)
	for o in static:
		if o.name in ("front_sight", "rear_sight", "rail", "clamp", "guard", "buttpad", "optic"):
			kit.finish(o, PART_BEVEL.get(o.name, 0.0008), 1)

	# lufa: odrysowany wylot + prosta rura do komory
	bp = DATA["lathes"]["barrel"]["profile"]
	prof = [(y, r) for y, r in bp if r > 30.0 * S or y > bp[0][0] - 0.002]
	prof = [(bp[0][0], 0.011)] + prof[1:] + [(RECEIVER_FRONT + 0.002, BARREL_R)]
	static.append(lathe(prof, 0.0, 16, "steel", "barrel"))
	# rura magazynka, nakrętka z koroną, radełkowany pierścień, zaczep pasa
	mag_front = pxy(118)
	static.append(lathe([(mag_front, MAG_R), (RECEIVER_FRONT + 0.002, MAG_R)], MAG_Z, 14, "steel", "mag_tube"))
	cap = [(y, r) for y, r in DATA["lathes"]["mag_cap"]["profile"]]
	cap = [(pxy(48), 0.009), (pxy(52), 0.0125)] + [(y, max(r, 0.0125)) for y, r in cap if y < pxy(52)]
	cap += [(pxy(120), 0.0165), (pxy(132), 0.0165), (pxy(134), MAG_R)]
	static.append(lathe(sorted(cap, key=lambda a: -a[0]), MAG_Z, 14, "graphite_dark", "mag_cap"))
	static.append(lathe([(pxy(290), 0.019), (pxy(293), 0.0205), (pxy(336), 0.0205), (pxy(339), 0.019)],
		MAG_Z, 14, "graphite_dark", "knurl"))
	loop = kit.to_object(kit.bm_box((0.0, pxy(309), pxz(530)), (0.004, 16 * S, 0.022)), "sling_loop", MAT["steel"])
	kit.finish(loop, 0.0005)
	static.append(loop)
	parts = [x for o in static for x in kit.collect(o)] + [lens, dot]
	for o in parts:
		# wynik booleana bywa niepoprawny (np. kabłąk): bez naprawy eksport glTF gubi całą siatkę
		kit.bake_modifiers_all(o)
		o.data.validate()
	body = kit.merge(parts, "body")
	root = kit.empty("SG12", (0.0, 0.0, 0.0))
	body.parent = root

	# --- czółno (pompka) z listwami ---------------------------------------------------------
	pump = build_pump()
	pump.parent = root

	# --- zamek: widoczny w oknie wyrzutowym, jedzie z czółnem -------------------------------
	py0, py1, pz0, pz1 = PORT
	b_front = py1 + 0.007
	bolt = kit.to_object(kit.bm_box((0.006, b_front - 0.05, (pz0 + pz1) / 2.0), (0.034, 0.1, pz1 - pz0 + 0.002)),
		"bolt_body", MAT["steel_bright"])
	groove = kit.cutter_from([kit.bm_box((0.024, b_front - 0.04, (pz0 + pz1) / 2.0), (0.006, 0.06, 0.004))],
		"bolt_groove", MAT["steel"])
	kit.apply_boolean(bolt, groove, "DIFFERENCE")
	kit.finish(bolt, 0.0006)
	bolt = kit.merge([bolt], "bolt")
	kit.recenter(bolt, Vector((0.0, b_front, 0.0)))
	bolt.parent = root

	# --- klapka okna ładowania (zawias z tyłu) ----------------------------------------------
	gate = kit.to_object(kit.bm_box((0.0, (GATE[0] + GATE[1]) / 2.0, RECEIVER_BOTTOM + 0.0035),
		(GATE_W - 0.002, GATE[1] - GATE[0] - 0.003, 0.002)), "gate_plate", MAT["steel"])
	kit.finish(gate, 0.0004)
	gate = kit.merge([gate], "loading_gate")
	kit.recenter(gate, Vector((0.0, GATE[0] + 0.0015, RECEIVER_BOTTOM + 0.0035)))
	gate.parent = root

	# --- spust ------------------------------------------------------------------------------
	trig = build_part("trigger")
	kit.finish(trig, PART_BEVEL["trigger"])
	trig = kit.merge([trig], "trigger")
	kit.recenter(trig, Vector((0.0, *px(1532, 512))))
	trig.parent = root

	# --- rdzeń energii: świecące szczeliny po obu bokach komory -----------------------------
	hw = DATA["parts"]["receiver"]["width"] / 2.0
	cy0, cy1, cz = pxy(1209), pxy(1141), pxz(455)
	glows = []
	for s in (-1.0, 1.0):
		g = kit.to_object(kit.bm_prism(stadium(cy0, cy1, cz - 0.0048, cz + 0.0048), s * (hw - 0.0045),
			s * (hw - 0.0015)), "core_glow", MAT["glow"])
		kit.finish(g, 0.0)
		glows.append(g)
	core = kit.merge(glows, "core")
	kit.recenter(core, Vector((0.0, (cy0 + cy1) / 2.0, cz)))
	core.parent = root

	# --- nabój (spoczynek: wsunięty do komory, przed zamkiem) -------------------------------
	shell = build_shell()
	shell.location = (0.0, b_front + SHELL_LEN / 2.0, 0.0)
	shell.parent = root

	# --- punkty dla gry ---------------------------------------------------------------------
	kit.empty("muzzle", (0.0, bp[0][0], DATA["lathes"]["barrel"]["axis_z"]), root)
	kit.empty("ejector", (hw + 0.002, (py0 + py1) / 2.0 + 0.01, (pz0 + pz1) / 2.0), root)
	kit.empty("sight_eye", sight_eye, root)
	kit.empty("gate_mouth", (0.0, (GATE[0] + GATE[1]) / 2.0, RECEIVER_BOTTOM), root)
	return {"root": root}


# --- podgląd ---------------------------------------------------------------------------------

def aim(cam: bpy.types.Object, loc: tuple, target: tuple) -> None:
	cam.location = loc
	cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def render(out_dir: str) -> None:
	os.makedirs(out_dir, exist_ok=True)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_EEVEE"
	sc.eevee.use_gtao = True
	sc.eevee.use_bloom = True
	sc.eevee.bloom_intensity = 0.04
	sc.eevee.taa_render_samples = 16
	sc.view_settings.view_transform = "Filmic"
	world = bpy.data.worlds.new("w")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.39, 0.45, 1.0)
	world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
	sc.world = world
	for name, energy, rot in (("key", 3.2, (50, 10, -60)), ("rim", 2.0, (120, 0, 150)), ("fill", 0.6, (60, 0, 60))):
		ld = bpy.data.lights.new(name, "SUN")
		ld.energy = energy
		lo = bpy.data.objects.new(name, ld)
		lo.rotation_euler = [math.radians(a) for a in rot]
		sc.collection.objects.link(lo)
	cam_d = bpy.data.cameras.new("cam")
	cam = bpy.data.objects.new("cam", cam_d)
	sc.collection.objects.link(cam)
	sc.camera = cam

	def shot(name, w, h):
		sc.render.resolution_x = w
		sc.render.resolution_y = h
		sc.render.filepath = os.path.join(out_dir, name + ".png")
		bpy.ops.render.render(write_still=True)

	cam_d.type = "ORTHO"
	cam_d.ortho_scale = 2450 * S
	cx = pxy(1290)
	cz = pxz(530)
	cam.location = (-1.0, cx, cz)
	cam.rotation_euler = (math.radians(90), 0, math.radians(-90))
	shot("side_left", 2450, 760)
	cam.location = (1.0, cx, cz)
	cam.rotation_euler = (math.radians(90), 0, math.radians(90))
	shot("side_right", 2450, 760)
	cam_d.type = "PERSP"
	cam_d.angle = math.radians(30)
	cam.location = (0.95, 0.75, 0.40)
	cam.rotation_euler = (math.radians(72), 0, math.radians(128))
	shot("three_quarter_right", 1600, 900)
	pump = bpy.data.objects["pump"]
	bolt = bpy.data.objects["bolt"]
	gate = bpy.data.objects["loading_gate"]
	pump.location.y -= PUMP_TRAVEL
	bolt.location.y -= PUMP_TRAVEL
	gate.rotation_euler.x = math.radians(60)
	shot("mechanics_right", 1600, 900)
	aim(cam, (0.45, 0.35, -0.45), (0.0, 0.12, -0.04))
	shot("below", 1600, 900)
	aim(cam, (-0.6, -0.5, 0.25), (0.0, 0.15, -0.02))
	shot("rear_left", 1600, 900)
	pump.location.y += PUMP_TRAVEL
	bolt.location.y += PUMP_TRAVEL
	gate.rotation_euler.x = 0.0


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	build()
	if "--blend" in argv:
		bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index("--blend") + 1])
	if "--render" in argv:
		render(argv[argv.index("--render") + 1])
	tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH"
		for p in o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.polygons)
	if os.environ.get("SG12_DEBUG"):
		for o in bpy.data.objects:
			if o.type == "MESH":
				print(f"  {o.name:14s} tris={sum(len(p.vertices) - 2 for p in o.data.polygons)}")
	if "--no-export" not in argv:
		os.makedirs(os.path.dirname(out), exist_ok=True)
		for o in bpy.data.objects:
			o.select_set(o.type in ("MESH", "EMPTY"))
		bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
			export_yup=True, export_cameras=False, export_lights=False)
		print(f"EXPORTED {out}")
	print(f"TRIS {tris}")


if __name__ == "__main__":
	main()

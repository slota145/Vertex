"""Buduje model pistoletu P-4 (widok FPP) z profili odrysowanych z konceptu E13 (mechanizm: E13b).

    blender -b -P tools/blender/build_p4.py -- [--out plik.glb] [--render katalog] [--blend plik.blend]

Profile części: tools/blender/p4_profiles.json (z trace_p4.py). Układ jak w build_ar7.py: +Y = do przodu
(lufa), +Z = w górę, +X = prawa strona broni; origin na osi lufy nad osią spustu. Eksport glTF zamienia to
na układ Godota (-Z = do przodu). Prawdziwa skala: ok. 20 cm długości, 15 cm wysokości.

Części ruchome to osobne obiekty z originem w punkcie obrotu/przesuwu:
  slide (zamek-suwadło z muszką i szczerbinką, jedzie w -Y o SLIDE_TRAVEL; okno wyrzutowe po prawej),
  barrel (lufa z blokiem komory i występem ryglowym; origin przy wylocie: obrót wokół X opuszcza komorę jak
  w ryglowaniu Browninga, E13b), hammer (kurek, oś na dole), trigger (oś u góry), slide_stop (zatrzask zamka na
  lewym boku, oś z tyłu: przód unosi się, gdy zamek staje na zaczepie), mag_release (przycisk zatrzasku
  magazynka, lewy bok, wciska się w +X), magazine (origin = środek górnej krawędzi w gnieździe, osie wzdłuż
  pochylenia rękojeści: dół magazynka = -Z lokalnie) z dzieckiem mag_round (górny nabój).
Puste węzły: muzzle, ejector (okno wyrzutowe), sight_eye (linia muszka–szczerbinka nad osią lufy).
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
PROFILES = os.path.join(ROOT, "tools/blender/p4_profiles.json")
DEFAULT_OUT = os.path.join(ROOT, "assets/models/weapons/pistol_p4.glb")

DATA = json.load(open(PROFILES))
S = DATA["scale"]
X0, Y0 = DATA["x0"], DATA["y0"]
MAT = kit.MAT
# Skok zamka-suwadła (m), jak SLIDE_TRAVEL w pistol_viewmodel.gd.
SLIDE_TRAVEL = 0.032
# Pochylenie rękojeści (i magazynka) od pionu.
GRIP_ANGLE = math.radians(14.0)
BARREL_R = 0.0072
# Nabój 9 mm: łuska (promień, długość) i pocisk.
CASE_R = 0.0049
CASE_LEN = 0.019
BULLET_LEN = 0.011
# Magazynek: szerokość (X) i głębokość (przód–tył).
MAG_W = 0.0195
MAG_D = 0.029


def px(x: float, y: float) -> tuple:
	"""Piksel arkusza -> (Y, Z) w metrach."""
	return ((X0 - x) * S, (Y0 - y) * S)


def pxy(x: float) -> float:
	return (X0 - x) * S


def pxz(y: float) -> float:
	return (Y0 - y) * S


def pts(seq) -> list:
	return [px(x, y) for x, y in seq]


def setup_materials() -> None:
	kit.setup_materials()
	MAT["sight_dot"] = kit.make_mat("sight_dot", "ff7a1a", 0.0, 0.4, emit=2.0)
	MAT["copper"] = kit.make_mat("copper", "b0653a", 0.9, 0.3)


# --- geometria pomocnicza ------------------------------------------------------------------

def half_w(name: str) -> float:
	return DATA["parts"][name]["width"] / 2.0


def build_part(name: str, mat: str, ext: tuple = (0.0, 0.0)) -> bpy.types.Object:
	"""Graniastosłup z odrysowanego obrysu; ext = (dół, góra): przedłużenie przekroju, żeby styk z sąsiednią
	częścią (szkielet / kabłąk / rękojeść) nie miał ściętej krawędzi."""
	p = DATA["parts"][name]
	w = p["width"]
	bm = bmesh.new()
	for o in p["outlines"]:
		kit.bm_prism(o, -w / 2.0, w / 2.0, bm)
	obj = kit.to_object(bm, name, MAT[mat])
	ys, ye, zs, ze = kit.bbox_px([q for o in p["outlines"] for q in o])
	if p["front"] in ("oct", "round"):
		ch = w * (0.26 if p["front"] == "oct" else 0.4)
		sec = kit.bm_section(kit.octagon(w * 1.0001, zs - ext[0], ze + ext[1], ch), ys - 0.01, ye + 0.01)
		kit.apply_boolean(obj, kit.to_object(sec, name + "_sec", MAT[mat]), "INTERSECT")
	if p["holes"]:
		cut = kit.cutter_from([kit.bm_prism(h, -w, w) for h in p["holes"]], name + "_holes", MAT[mat])
		kit.apply_boolean(obj, cut, "DIFFERENCE")
	return obj


def bevel_then_cut(obj: bpy.types.Object, cuts: list, bevel: float, name: str, mat: str = "recess") -> None:
	"""Fazka na bryle przed wycięciami (krawędzie wcięć bez fazek = mniej trójkątów), potem ważone normalne."""
	obj.data.use_auto_smooth = True
	obj.data.auto_smooth_angle = math.radians(35.0)
	size = obj.dimensions.copy()
	if bevel > 0.0:
		b = obj.modifiers.new("bevel", "BEVEL")
		b.width = bevel
		b.segments = 1
		b.limit_method = "ANGLE"
		b.angle_limit = math.radians(35.0)
		b.harden_normals = True
		b.use_clamp_overlap = True
	if cuts:
		kit.apply_boolean(obj, kit.cutter_from(cuts, name, MAT[mat]), "DIFFERENCE")
	else:
		kit.bake_modifiers(obj)
	# Nieudany boolean (EXACT przy krawędzi fazki) zostawia wycinak w siatce: bryła rośnie.
	assert all(obj.dimensions[i] <= size[i] + 0.002 for i in range(3)), f"{name}: boolean failed {obj.dimensions}"
	kit.finish(obj, 0.0)


def side_recess(outline: list, hw: float, depth: float, sides=(-1.0, 1.0)) -> list:
	"""Wcięcia o obrysie (Y, Z) w bokach bryły o połowie szerokości hw."""
	out = []
	for s in sides:
		if s > 0:
			out.append(kit.bm_prism(outline, hw - depth, hw + 0.02))
		else:
			out.append(kit.bm_prism(outline, -hw - 0.02, -hw + depth))
	return out


def side_plate(outline: list, hw: float, mat: str, name: str, sides=(-1.0, 1.0), proud: float = 0.0008,
		bevel: float = 0.0) -> bpy.types.Object:
	"""Płytka na boku (obrys Y, Z) wystająca o proud ponad lico hw."""
	bm = bmesh.new()
	for s in sides:
		if s > 0:
			kit.bm_prism(outline, hw - 0.0012, hw + proud, bm)
		else:
			kit.bm_prism(outline, -hw - proud, -hw + 0.0012, bm)
	obj = kit.to_object(bm, name, MAT[mat])
	kit.finish(obj, bevel, 1)
	return obj


def lathe(profile: list, axis_z: float, segs: int, mat: str, name: str) -> bpy.types.Object:
	obj = kit.to_object(kit.bm_lathe(profile, axis_z, segs), name, MAT[mat], smooth=True)
	kit.finish(obj, 0.0, angle=50.0)
	return obj


def pin(y: float, z: float, r: float, hw: float, name: str = "pin") -> bpy.types.Object:
	"""Kołek na wylot (oś X), łby wystają po obu stronach o 0,6 mm."""
	o = kit.to_object(kit.bm_lathe([(-hw - 0.0006, r), (hw + 0.0006, r)], 0.0, 10), name, MAT["steel"], smooth=True)
	o.data.transform(Matrix.Rotation(math.radians(90.0), 4, "Z"))
	o.data.transform(Matrix.Translation((0.0, y, z)))
	kit.finish(o, 0.0, angle=50.0)
	return o


def set_pivot_matrix(obj: bpy.types.Object, m: Matrix) -> None:
	"""Ustawia transformację obiektu na m, bez ruszania geometrii w świecie."""
	obj.data.transform(m.inverted() @ obj.matrix_world)
	obj.matrix_world = m


# --- części ---------------------------------------------------------------------------------

# Szczeliny zamka-suwadła (piksele arkusza): przód (5 skośnych) i tył (7 skośnych).
FRONT_SERRATIONS = [[(867 + 26.5 * i, 140), (884 + 26.5 * i, 140), (900 + 26.5 * i, 199), (883 + 26.5 * i, 199)]
	for i in range(5)]
REAR_SERRATIONS = [[(1507 + 26.0 * i, 152), (1523 + 26.0 * i, 152), (1556 + 26.0 * i, 244), (1540 + 26.0 * i, 244)]
	for i in range(7)]
# Okno wyrzutowe (prawa strona + góra) i blok komory lufy w nim.
PORT_Y = (pxy(1362), pxy(1198))
PORT_Z0 = pxz(176)
# Ręczne obrysy małych części (piksele arkusza, z kadrów E13).
TAKEDOWN = [(1207, 262), (1337, 260), (1346, 270), (1343, 294), (1316, 300), (1276, 302), (1251, 326), (1232, 324),
	(1210, 282)]
SLIDE_STOP = [(1466, 262), (1528, 261), (1534, 268), (1532, 290), (1470, 291), (1464, 284)]
MAG_RELEASE = [(1452, 452), (1499, 436), (1513, 445), (1512, 469), (1463, 481), (1450, 471)]
GRIP_PANEL = [(1532, 470), (1549, 452), (1634, 433), (1652, 444), (1747, 703), (1739, 727), (1597, 738),
	(1580, 723)]
SLIDE_BADGE = [(1442, 171), (1449, 163), (1496, 163), (1504, 170), (1527, 237), (1521, 246), (1476, 246),
	(1468, 239)]
RAIL_GROOVE = [(790, 300), (1080, 300), (1098, 316), (790, 317)]
PINS = [(1187, 325, 7.0), (1357, 325, 7.0)]


def build_slide() -> bpy.types.Object:
	slide = build_part("slide", "graphite")
	hw = half_w("slide")
	# okno wyrzutowe: prawa ściana i góra nad osią lufy (przed fazką; razem ze szczelinami EXACT je gubi)
	n = len(slide.data.polygons)
	port = kit.bm_box((hw * 0.5 - 0.002, (PORT_Y[0] + PORT_Y[1]) / 2.0, PORT_Z0 + 0.02),
		(hw + 0.006, PORT_Y[1] - PORT_Y[0], 0.04))
	kit.apply_boolean(slide, kit.cutter_from([port], "port_cut", MAT["recess"]), "DIFFERENCE")
	assert len(slide.data.polygons) != n, "slide: ejection port cut failed"
	cuts = []
	for g in FRONT_SERRATIONS + REAR_SERRATIONS:
		cuts += side_recess(pts(g), hw, 0.0016)
	bevel_then_cut(slide, cuts, 0.0012, "slide_cut")
	out = [slide]
	# pomarańczowe płytki: przednia z odrysu, tylna (prostokąt przy szczelinach) ręcznie, bo odrys łapie cień
	front_plate = max(DATA["parts"]["slide"]["orange"], key=lambda o: max(p[0] for p in o))
	out.append(side_plate(front_plate, hw, "orange", "slide_orange"))
	out.append(side_plate(pts(SLIDE_BADGE), hw, "orange", "slide_badge"))
	fs = build_part("front_sight", "graphite_dark")
	kit.finish(fs, 0.0005, 1)
	out.append(fs)
	# kropka muszki (tył słupka, widać ją przy celowaniu)
	fy0, fy1, fz0, fz1 = kit.bbox_px(DATA["parts"]["front_sight"]["outlines"][0])
	dot = kit.to_object(kit.bm_box((0.0, fy0 + 0.0021, fz1 - 0.0022), (0.0026, 0.0006, 0.0026)), "fs_dot",
		MAT["sight_dot"])
	out.append(dot)
	rs = build_part("rear_sight", "graphite_dark")
	ry0, ry1, rz0, rz1 = kit.bbox_px(DATA["parts"]["rear_sight"]["outlines"][0])
	# szczerbina: muszka (z kropką) widoczna w niej przy celowaniu, z prześwitami po bokach
	notch = kit.cutter_from([kit.bm_box((0.0, (ry0 + ry1) / 2.0, fz1 - 0.0042 + 0.01), (0.0064, 0.06, 0.02))], "rs_notch",
		MAT["graphite_dark"])
	kit.apply_boolean(rs, notch, "DIFFERENCE")
	kit.finish(rs, 0.0005, 1)
	out.append(rs)
	# dwie kropki szczerbinki po bokach szczerbiny
	for s in (-1.0, 1.0):
		out.append(kit.to_object(kit.bm_box((s * 0.0068, ry0 - 0.0002, fz1 - 0.0022), (0.0022, 0.0006, 0.0022)),
			"rs_dot", MAT["sight_dot"]))
	parts = [x for o in out for x in kit.collect(o)]
	for o in parts:
		kit.bake_modifiers_all(o)
		o.data.validate()
	obj = kit.merge(parts, "slide")
	kit.recenter(obj, Vector((0.0, pxy(1762), 0.0)))
	return obj, (0.0, 0.0, fz1)


def build_barrel() -> bpy.types.Object:
	"""Lufa: rura od wylotu do komory, blok komory (widać go w oknie wyrzutowym) i występ ryglowy pod nim."""
	m = DATA["lathes"]["muzzle"]["profile"]
	y_mz = m[0][0]
	y_ch = PORT_Y[1] + 0.001                         # przód bloku komory
	y_back = PORT_Y[0] - 0.001                       # tył komory (czoło zamka)
	tube = lathe([(y_mz, BARREL_R * 0.98), (y_mz - 0.0012, BARREL_R), (y_ch, BARREL_R)], 0.0, 16, "steel", "tube")
	bore = kit.to_object(kit.bm_lathe([(y_mz + 0.0004, 0.0045), (y_mz + 0.0002, 0.0045)], 0.0, 12), "bore",
		MAT["recess"], smooth=True)
	hood_top = pxz(130) - 0.0004
	block = kit.to_object(kit.bm_box((0.0, (y_ch + y_back) / 2.0, (hood_top - 0.0085) / 2.0),
		(0.0148, y_ch - y_back, hood_top + 0.0085)), "chamber", MAT["steel_bright"])
	kit.finish(block, 0.0008, 1)
	lug = kit.to_object(kit.bm_prism([(y_back + 0.012, -0.008), (y_back + 0.003, -0.008), (y_back, -0.0115),
		(y_back + 0.008, -0.0125), (y_back + 0.016, -0.0095)], -0.004, 0.004), "lug", MAT["steel"])
	kit.finish(lug, 0.0004, 1)
	obj = kit.merge([tube, bore, block, lug], "barrel")
	kit.recenter(obj, Vector((0.0, y_mz, 0.0)))
	return obj, y_mz


def build_frame() -> list:
	frame = build_part("frame", "polymer", (0.03, 0.0))
	hw = half_w("frame")
	cuts = side_recess(pts(RAIL_GROOVE), hw, 0.0022)
	# gniazdo zatrzasku zamka
	cuts += side_recess(pts([(1446, 286), (1544, 286), (1544, 300), (1446, 300)]), hw, 0.0012, (-1.0,))
	bevel_then_cut(frame, cuts, 0.0012, "frame_cut")
	guard = build_part("guard", "polymer", (0.0, 0.02))
	bevel_then_cut(guard, [], 0.0012, "guard_cut")
	grip = build_part("grip", "polymer", (0.0, 0.03))
	ghw = half_w("grip")
	bevel_then_cut(grip, side_recess(pts(GRIP_PANEL), ghw * 0.86, 0.0016), 0.0018, "grip_cut", "rubber")
	out = [frame, guard, grip]
	for name, w in (("frame", hw), ("grip", ghw * 0.86)):
		for o in DATA["parts"][name]["orange"]:
			out.append(side_plate(o, w, "orange", name + "_orange"))
	out.append(side_plate(pts(TAKEDOWN), hw, "steel", "takedown", (-1.0,), proud=0.0014, bevel=0.0004))
	for x, y, r in PINS:
		out.append(pin(pxy(x), pxz(y), r * S, hw))
	# żerdź i sprężyna powrotna pod lufą (widać je, gdy zamek jest cofnięty)
	ys0 = pxy(783) - 0.001
	out.append(lathe([(ys0, 0.0024), (ys0 - 0.07, 0.0024)], pxz(238), 10, "steel_bright", "guide_rod"))
	out.append(lathe([(ys0 - 0.004, 0.0034), (ys0 - 0.07, 0.0034)], pxz(238), 10, "graphite_dark", "spring"))
	return out


def build_hammer() -> bpy.types.Object:
	ham = build_part("hammer", "steel")
	kit.finish(ham, 0.0004, 1)
	obj = kit.merge([ham], "hammer")
	kit.recenter(obj, Vector((0.0, *px(1774, 238))))
	return obj


def build_magazine() -> tuple:
	"""Magazynek w układzie wzdłuż rękojeści: origin = środek górnej krawędzi, dół = -Z lokalnie."""
	base = build_part("mag_base", "polymer")
	kit.finish(base, 0.0012, 1)
	kit.bake_modifiers_all(base)
	by0, by1, bz0, bz1 = kit.bbox_px(DATA["parts"]["mag_base"]["outlines"][0])
	# górna krawędź stopki (środek) i oś magazynka w górę
	b_top = Vector((0.0, (by0 + by1) / 2.0 + 0.002, bz1 - 0.003))
	up = Vector((0.0, math.sin(GRIP_ANGLE), math.cos(GRIP_ANGLE)))
	well_top = Vector((0.0, b_top.y, b_top.z)) + up * ((pxz(288) - b_top.z) / up.z)
	length = (well_top - b_top).length + 0.004
	m = Matrix.Translation(well_top) @ Matrix.Rotation(-GRIP_ANGLE, 4, "X")
	# korpus (stal) z podłużnymi przetłoczeniami; budowany w układzie magazynka
	body = kit.to_object(kit.bm_box((0.0, 0.0, -length / 2.0), (MAG_W, MAG_D, length)), "mag_body",
		MAT["graphite_dark"])
	ribs = []
	for s in (-1.0, 1.0):
		ribs.append(kit.bm_box((s * (MAG_W / 2.0), -0.004, -length * 0.55), (0.0016, 0.004, length * 0.7)))
	kit.apply_boolean(body, kit.cutter_from(ribs, "mag_ribs", MAT["recess"]), "DIFFERENCE")
	kit.finish(body, 0.0008, 1)
	body.matrix_world = m
	mag = kit.merge([body, base], "magazine")
	set_pivot_matrix(mag, m)
	# nabój na wierzchu (równolegle do lufy, czyli pochylony względem magazynka), w układzie magazynka
	h = CASE_LEN / 2.0
	case = kit.to_object(kit.bm_lathe([(-h, CASE_R * 1.02), (-h + 0.0012, CASE_R * 1.02), (-h + 0.0016, CASE_R * 0.9),
		(-h + 0.0024, CASE_R), (h, CASE_R * 0.97)], 0.0, 12), "case", MAT["brass"], smooth=True)
	bullet = kit.to_object(kit.bm_lathe([(h, CASE_R * 0.92), (h + BULLET_LEN * 0.45, CASE_R * 0.85),
		(h + BULLET_LEN * 0.8, CASE_R * 0.55), (h + BULLET_LEN, 0.0012)], 0.0, 12), "bullet", MAT["copper"],
		smooth=True)
	kit.finish(case, 0.0, angle=50.0)
	kit.finish(bullet, 0.0, angle=50.0)
	rnd = kit.merge([case, bullet], "mag_round")
	rnd.data.transform(Matrix.Rotation(GRIP_ANGLE, 4, "X"))
	rnd.data.transform(Matrix.Translation((0.0, 0.0015, CASE_R + 0.0004)))
	rnd.parent = mag
	return mag, rnd, well_top


def build() -> dict:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	setup_materials()
	static = build_frame()
	parts = [x for o in static for x in kit.collect(o)]
	for o in parts:
		kit.bake_modifiers_all(o)
		o.data.validate()
	body = kit.merge(parts, "body")
	root = kit.empty("P4", (0.0, 0.0, 0.0))
	body.parent = root

	slide, sight_eye = build_slide()
	slide.parent = root
	barrel, y_mz = build_barrel()
	barrel.parent = root
	hammer = build_hammer()
	hammer.parent = root

	trig = build_part("trigger", "steel")
	kit.finish(trig, 0.0004, 1)
	trig = kit.merge([trig], "trigger")
	kit.recenter(trig, Vector((0.0, *px(1352, 360))))
	trig.parent = root

	hw = half_w("frame")
	stop = side_plate(pts(SLIDE_STOP), hw, "steel", "slide_stop_plate", (-1.0,), proud=0.0018, bevel=0.0004)
	ridges = side_recess(pts([(1478, 266), (1482, 266), (1482, 286), (1478, 286)]) , hw + 0.0018, 0.0006, (-1.0,))
	ridges += side_recess(pts([(1490, 266), (1494, 266), (1494, 286), (1490, 286)]), hw + 0.0018, 0.0006, (-1.0,))
	kit.bake_modifiers_all(stop)
	kit.apply_boolean(stop, kit.cutter_from(ridges, "stop_ridges", MAT["recess"]), "DIFFERENCE")
	stop = kit.merge([stop], "slide_stop")
	kit.recenter(stop, Vector((-hw, *px(1530, 276))))
	stop.parent = root

	rel = side_plate(pts(MAG_RELEASE), half_w("grip") * 0.9, "polymer_light", "mag_release_plate", (-1.0,),
		proud=0.0022, bevel=0.0005)
	rel = kit.merge([rel], "mag_release")
	kit.recenter(rel, Vector((-half_w("grip") * 0.9, *px(1482, 458))))
	rel.parent = root

	mag, rnd, well_top = build_magazine()
	mag.parent = root

	# --- punkty dla gry ---------------------------------------------------------------------
	kit.empty("muzzle", (0.0, y_mz + 0.002, 0.0), root)
	kit.empty("ejector", (half_w("slide") * 0.7, (PORT_Y[0] + PORT_Y[1]) / 2.0, 0.006), root)
	kit.empty("sight_eye", (0.0, pxy(1640), sight_eye[2] + 0.0004), root)
	kit.empty("mag_well", tuple(well_top), root)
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
	cam_d.ortho_scale = 1100 * S
	cx = pxy(1290)
	cz = pxz(480)
	cam.location = (-1.0, cx, cz)
	cam.rotation_euler = (math.radians(90), 0, math.radians(-90))
	shot("side_left", 1100, 820)
	cam.location = (1.0, cx, cz)
	cam.rotation_euler = (math.radians(90), 0, math.radians(90))
	shot("side_right", 1100, 820)
	cam_d.type = "PERSP"
	cam_d.angle = math.radians(30)
	aim(cam, (0.32, 0.3, 0.16), (0.0, 0.01, -0.04))
	shot("three_quarter_right", 1600, 900)
	slide = bpy.data.objects["slide"]
	barrel = bpy.data.objects["barrel"]
	mag = bpy.data.objects["magazine"]
	slide.location.y -= SLIDE_TRAVEL
	barrel.location.y -= 0.003
	barrel.rotation_euler.x = math.radians(-3.0)
	mag.location += mag.matrix_world.to_3x3() @ Vector((0.0, 0.0, -0.06))
	shot("locked_right", 1600, 900)
	aim(cam, (-0.32, 0.25, 0.1), (0.0, 0.0, -0.04))
	shot("locked_left", 1600, 900)
	aim(cam, (0.0, -0.4, 0.06), (0.0, 0.0, 0.0))
	shot("rear", 1200, 900)


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	build()
	if "--blend" in argv:
		bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index("--blend") + 1])
	tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH"
		for p in o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.polygons)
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
	if "--render" in argv:
		render(argv[argv.index("--render") + 1])
	print(f"TRIS {tris}")


if __name__ == "__main__":
	main()

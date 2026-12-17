"""Buduje model karabinu AR-7 (widok FPP) z profili odrysowanych z konceptu.

    blender -b -P tools/blender/build_ar7.py -- [--out plik.glb] [--render katalog] [--blend plik.blend]

Profile części: tools/blender/ar7_profiles.json (z trace_ar7.py). Układ Blendera: +Y = do przodu (lufa),
+Z = w górę, +X = prawa strona broni; origin na osi lufy nad spustem. Eksport glTF zamienia to na
układ Godota (-Z = do przodu).

Części ruchome to osobne obiekty z originem w punkcie obrotu/przesuwu:
  bolt (suwadło z rączką, jedzie w -Y), dust_cover (zawias, obrót wokół Y), magazine (+ mag_round,
  mag_indicator), trigger, selector, core (świecący rdzeń). Puste węzły: muzzle, ejector, sight_eye.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PROFILES = os.path.join(ROOT, "tools/blender/ar7_profiles.json")
DEFAULT_OUT = os.path.join(ROOT, "assets/models/weapons/rifle_ar7.glb")

DATA = json.load(open(PROFILES))
S = DATA["scale"]
X0, Y0 = 1500.0, 408.0
BOLT_TRAVEL = 0.085


def px(x: float, y: float) -> tuple:
	"""Piksel arkusza -> (Y, Z) w metrach."""
	return ((X0 - x) * S, (Y0 - y) * S)


# --- materiały ---------------------------------------------------------------------------

def srgb(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def make_mat(name: str, hex_color: str, metal: float = 0.0, rough: float = 0.5,
		emit: float = 0.0, alpha: float = 1.0) -> bpy.types.Material:
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	bsdf = m.node_tree.nodes["Principled BSDF"]
	rgb = [srgb(int(hex_color[i:i + 2], 16) / 255.0) for i in (0, 2, 4)]
	bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
	bsdf.inputs["Metallic"].default_value = metal
	bsdf.inputs["Roughness"].default_value = rough
	if emit > 0.0:
		bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
		bsdf.inputs["Emission Strength"].default_value = emit
	if alpha < 1.0:
		bsdf.inputs["Alpha"].default_value = alpha
		m.blend_method = "BLEND"
	return m


MAT = {}


def setup_materials() -> None:
	# Niski metallic: w grze bez sond odbić (wnętrza) metal wychodzi czarny.
	MAT["graphite"] = make_mat("graphite", "484c53", 0.2, 0.45)
	MAT["graphite_dark"] = make_mat("graphite_dark", "33363c", 0.25, 0.45)
	MAT["polymer"] = make_mat("polymer", "3b3e44", 0.0, 0.66)
	MAT["polymer_light"] = make_mat("polymer_light", "4c4f55", 0.0, 0.62)
	MAT["steel"] = make_mat("steel", "4a4d53", 0.55, 0.34)
	MAT["steel_bright"] = make_mat("steel_bright", "9a9ea6", 0.6, 0.3)
	MAT["recess"] = make_mat("recess", "17181b", 0.2, 0.7)
	MAT["orange"] = make_mat("orange", "e8641a", 0.0, 0.5)
	MAT["glow"] = make_mat("glow", "ff8a2a", 0.0, 0.4, emit=6.0)
	MAT["brass"] = make_mat("brass", "c8913a", 1.0, 0.3)
	MAT["rubber"] = make_mat("rubber", "1d1e21", 0.0, 0.9)
	MAT["lens"] = make_mat("lens", "6fb0c0", 0.2, 0.05, alpha=0.35)


# --- geometria ---------------------------------------------------------------------------

def clean(outline: list) -> list:
	out = []
	for p in outline:
		if not out or (abs(p[0] - out[-1][0]) > 1e-6 or abs(p[1] - out[-1][1]) > 1e-6):
			out.append(p)
	if len(out) > 2 and abs(out[0][0] - out[-1][0]) < 1e-6 and abs(out[0][1] - out[-1][1]) < 1e-6:
		out.pop()
	return out


def bm_prism(outline: list, x0: float, x1: float, bm: bmesh.types.BMesh = None) -> bmesh.types.BMesh:
	"""Graniastosłup z obrysu (Y, Z) między X = x0 i x1."""
	bm = bm or bmesh.new()
	pts = clean(outline)
	vs = [bm.verts.new((x1, y, z)) for y, z in pts]
	face = bm.faces.new(vs)
	ret = bmesh.ops.extrude_face_region(bm, geom=[face])
	new_verts = [e for e in ret["geom"] if isinstance(e, bmesh.types.BMVert)]
	bmesh.ops.translate(bm, verts=new_verts, vec=(x0 - x1, 0.0, 0.0))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_section(section_xz: list, y0: float, y1: float) -> bmesh.types.BMesh:
	"""Graniastosłup wzdłuż Y z przekroju (X, Z)."""
	bm = bmesh.new()
	vs = [bm.verts.new((x, y1, z)) for x, z in section_xz]
	face = bm.faces.new(vs)
	ret = bmesh.ops.extrude_face_region(bm, geom=[face])
	new_verts = [e for e in ret["geom"] if isinstance(e, bmesh.types.BMVert)]
	bmesh.ops.translate(bm, verts=new_verts, vec=(0.0, y0 - y1, 0.0))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_lathe(profile: list, axis_z: float, segs: int, axis_x: float = 0.0) -> bmesh.types.BMesh:
	"""Bryła obrotowa wokół osi równoległej do Y. profile = [(y, r), ...]."""
	bm = bmesh.new()
	rings = []
	for y, r in profile:
		ring = []
		for i in range(segs):
			a = 2.0 * math.pi * (i + 0.5) / segs
			ring.append(bm.verts.new((axis_x + r * math.cos(a), y, axis_z + r * math.sin(a))))
		rings.append(ring)
	for a, b in zip(rings, rings[1:]):
		for i in range(segs):
			j = (i + 1) % segs
			bm.faces.new((a[i], a[j], b[j], b[i]))
	bm.faces.new(rings[0])
	bm.faces.new(list(reversed(rings[-1])))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_box(center: tuple, size: tuple) -> bmesh.types.BMesh:
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1.0)
	bmesh.ops.scale(bm, vec=size, verts=bm.verts[:])
	bmesh.ops.translate(bm, vec=center, verts=bm.verts[:])
	return bm


def octagon(width: float, z0: float, z1: float, chamfer: float) -> list:
	h = width / 2.0
	c = min(chamfer, h * 0.95, (z1 - z0) * 0.45)
	return [(-h, z0 + c), (-h + c, z0), (h - c, z0), (h, z0 + c), (h, z1 - c), (h - c, z1), (-h + c, z1), (-h, z1 - c)]


def to_object(bm: bmesh.types.BMesh, name: str, mat: bpy.types.Material, smooth: bool = False) -> bpy.types.Object:
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	me.materials.append(mat)
	if smooth:
		for p in me.polygons:
			p.use_smooth = True
	obj = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(obj)
	return obj


def apply_boolean(obj: bpy.types.Object, cutter: bpy.types.Object, op: str) -> None:
	for m in cutter.data.materials:
		if m.name not in obj.data.materials:
			obj.data.materials.append(m)
	mod = obj.modifiers.new("bool", "BOOLEAN")
	mod.operation = op
	mod.object = cutter
	mod.solver = "EXACT"
	mod.material_mode = "TRANSFER"
	mod.use_self = True
	bake_modifiers(obj)
	bpy.data.objects.remove(cutter, do_unlink=True)


def bake_modifiers(obj: bpy.types.Object) -> None:
	dg = bpy.context.evaluated_depsgraph_get()
	ev = obj.evaluated_get(dg)
	me = bpy.data.meshes.new_from_object(ev)
	old = obj.data
	obj.modifiers.clear()
	obj.data = me
	bpy.data.meshes.remove(old)


def cutter_from(bms: list, name: str, mat: bpy.types.Material) -> bpy.types.Object:
	bm = bmesh.new()
	for b in bms:
		me = bpy.data.meshes.new("tmp")
		b.to_mesh(me)
		b.free()
		bm.from_mesh(me)
		bpy.data.meshes.remove(me)
	return to_object(bm, name, mat)


def finish(obj: bpy.types.Object, bevel: float, segments: int = 2, angle: float = 35.0) -> None:
	"""Fazki na krawędziach + ważone normalne: płaskie kolory łapią światło na krawędziach."""
	me = obj.data
	me.use_auto_smooth = True
	me.auto_smooth_angle = math.radians(angle)
	for p in me.polygons:
		p.use_smooth = True
	if bevel > 0.0:
		b = obj.modifiers.new("bevel", "BEVEL")
		b.width = bevel
		b.segments = segments
		b.limit_method = "ANGLE"
		b.angle_limit = math.radians(angle)
		b.harden_normals = True
		b.use_clamp_overlap = True
	w = obj.modifiers.new("wnormal", "WEIGHTED_NORMAL")
	w.keep_sharp = True
	w.weight = 50


def recenter(obj: bpy.types.Object, pivot: Vector) -> None:
	"""Przenosi origin obiektu do punktu pivot (współrzędne świata), bez ruszania geometrii."""
	obj.data.transform(Matrix.Translation(-pivot))
	obj.location = obj.location + pivot


def bbox_px(outline_m: list) -> tuple:
	ys = [p[0] for p in outline_m]
	zs = [p[1] for p in outline_m]
	return min(ys), max(ys), min(zs), max(zs)


# --- części ------------------------------------------------------------------------------

PART_MAT = {
	"handguard": "graphite", "handguard_cap": "orange", "rail": "graphite_dark", "rail_bottom": "graphite_dark",
	"front_sight": "graphite_dark", "rear_sight": "graphite_dark", "hand_stop": "polymer", "upper": "graphite", "cheek": "polymer_light",
	"lower": "graphite", "grip": "polymer", "stock": "polymer", "optic": "graphite_dark", "magazine": "polymer",
	"bolt_carrier": "steel_bright", "trigger": "steel", "selector": "steel", "dust_cover": "graphite",
}
PART_BEVEL = {"cheek": 0.002, "handguard": 0.0016, "handguard_cap": 0.0016, "grip": 0.0045, "stock": 0.0018, "magazine": 0.0018,
	"optic": 0.0015, "trigger": 0.0006, "selector": 0.0006, "rail": 0.0006, "rail_bottom": 0.0006}
RECESS_DEPTH = 0.0022
# Części z dużą liczbą krawędzi (zęby szyn, wycięcia): fazka jednym segmentem.
ONE_SEGMENT = {"handguard", "rail", "rail_bottom", "stock", "front_sight", "rear_sight"}
# Pomarańcz w tych częściach to światło rdzenia/pasek amunicji, nie farba.
SKIP_ORANGE = {"upper", "magazine", "handguard_cap"}


def build_part(name: str) -> bpy.types.Object:
	p = DATA["parts"][name]
	w = p["width"]
	bm = bmesh.new()
	for o in p["outlines"]:
		bm_prism(o, -w / 2.0, w / 2.0, bm)
	obj = to_object(bm, name, MAT[PART_MAT[name]])
	ys, ye, zs, ze = bbox_px([q for o in p["outlines"] for q in o])
	if p["front"] in ("oct", "round"):
		# przekrój poprzeczny = ośmiokąt o wysokości części (ścięte krawędzie góra/dół)
		ch = w * (0.28 if p["front"] == "oct" else 0.4)
		obj["chamfer"] = ch
		obj["z_range"] = (zs, ze)
		sec = bm_section(octagon(w * 1.0001, zs, ze, ch), ys - 0.01, ye + 0.01)
		apply_boolean(obj, to_object(sec, name + "_sec", MAT[PART_MAT[name]]), "INTERSECT")
	if p["holes"]:
		cut = cutter_from([bm_prism(h, -w, w) for h in p["holes"]], name + "_holes", MAT[PART_MAT[name]])
		apply_boolean(obj, cut, "DIFFERENCE")
	return obj


def add_recesses(obj: bpy.types.Object, name: str, skip=None) -> None:
	p = DATA["parts"][name]
	w = p["width"]
	bms = []
	ch = obj.get("chamfer", 0.0)
	for r in p["recess"]:
		if skip and skip(r):
			continue
		# na ściętych krawędziach powierzchnia jest głębiej: wcięcie liczone od niej
		inset = 0.0
		if ch > 0.0:
			z0, z1 = obj["z_range"]
			_, _, rz0, rz1 = bbox_px(r)
			inset = max(0.0, ch - (rz0 - z0), ch - (z1 - rz1))
		d = RECESS_DEPTH + inset
		bms.append(bm_prism(r, w / 2.0 - d, w / 2.0 + 0.01))
		bms.append(bm_prism(r, -w / 2.0 - 0.01, -w / 2.0 + d))
	if bms:
		apply_boolean(obj, cutter_from(bms, name + "_rec", MAT["recess"]), "DIFFERENCE")


def add_orange(obj: bpy.types.Object, name: str) -> None:
	p = DATA["parts"][name]
	if name in SKIP_ORANGE or not p["orange"]:
		return
	w = p["width"]
	bm = bmesh.new()
	for o in p["orange"]:
		bm_prism(o, w / 2.0 - 0.0012, w / 2.0 + 0.0007, bm)
		bm_prism(o, -w / 2.0 - 0.0007, -w / 2.0 + 0.0012, bm)
	plate = to_object(bm, name + "_orange", MAT["orange"])
	finish(plate, 0.0)
	plate.parent = obj


def build_lathe(name: str, segs: int, mat: str) -> bpy.types.Object:
	L = DATA["lathes"][name]
	prof = L["profile"]
	obj = to_object(bm_lathe(prof, L["axis_z"], segs), name, MAT[mat], smooth=True)
	return obj


def merge(objs: list, name: str) -> bpy.types.Object:
	"""Łączy statyczne kawałki w jedną siatkę (mniej węzłów w Godocie). Modyfikatory są najpierw nakładane."""
	for o in objs:
		bake_modifiers_all(o)
	if os.environ.get("AR7_DEBUG"):
		for o in objs:
			print(f"  part {o.name:16s} tris={sum(len(p.vertices) - 2 for p in o.data.polygons)}")
	bm = bmesh.new()
	mats = []
	for o in objs:
		me = o.data.copy()
		me.transform(o.matrix_world)
		remap = {}
		for i, m in enumerate(me.materials):
			if m not in mats:
				mats.append(m)
			remap[i] = mats.index(m)
		for poly in me.polygons:
			poly.material_index = remap.get(poly.material_index, 0)
		bm.from_mesh(me)
		bpy.data.meshes.remove(me)
	for o in objs:
		bpy.data.objects.remove(o, do_unlink=True)
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	for m in mats:
		me.materials.append(m)
	me.use_auto_smooth = True
	me.auto_smooth_angle = math.radians(35)
	obj = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(obj)
	return obj


def bake_modifiers_all(obj: bpy.types.Object) -> None:
	for c in list(obj.children):
		bake_modifiers_all(c)
	if obj.modifiers:
		# custom normals z harden/weighted zostają w siatce
		bake_modifiers(obj)


def collect(obj: bpy.types.Object) -> list:
	out = [obj]
	for c in obj.children:
		out += collect(c)
	return out


def empty(name: str, loc: tuple, parent: bpy.types.Object = None) -> bpy.types.Object:
	e = bpy.data.objects.new(name, None)
	e.empty_display_size = 0.02
	e.location = loc
	bpy.context.scene.collection.objects.link(e)
	if parent:
		e.parent = parent
	return e


# Kołki i śruby (piksele arkusza, promień w px, grubość części, w której siedzą).
PINS = [
	(1115, 480, 9, 0.034), (1455, 503, 8, 0.034), (1517, 526, 8, 0.034), (1675, 480, 9, 0.034),
	(1057, 327, 8, 0.057), (1057, 477, 8, 0.057), (565, 405, 8, 0.054), (792, 405, 8, 0.054),
	(1962, 497, 8, 0.042), (2055, 497, 8, 0.042), (2097, 537, 7, 0.042), (2305, 425, 14, 0.042),
	(2287, 652, 9, 0.042), (1300, 407, 0, 0.0),
]


MAG_POCKETS = [
	[(1197, 722), (1272, 722), (1255, 782), (1180, 782)],
	[(1182, 792), (1262, 792), (1245, 852), (1165, 852)],
	[(1165, 860), (1242, 860), (1225, 922), (1148, 922)],
	[(1170, 942), (1270, 948), (1258, 990), (1156, 984)],
]


def add_details() -> list:
	out = []
	# kołki i śruby po obu stronach
	for x, y, r, w in PINS:
		if r <= 0:
			continue
		yy, zz = px(x, y)
		for side in (-1.0, 1.0):
			pin = to_object(bm_lathe([(-0.0011, r * S), (0.0011, r * S)], 0.0, 12), "pin", MAT["steel"], smooth=True)
			pin.data.transform(Matrix.Rotation(math.radians(90), 4, "Z"))
			pin.data.transform(Matrix.Translation((side * (w / 2.0 + 0.0002), yy, zz)))
			finish(pin, 0.0, angle=50.0)
			out.append(pin)
	# panel szyny M-LOK na boku łoża z żeberkami
	hw = DATA["parts"]["handguard"]["width"] / 2.0
	py0, pz0 = px(820, 440)
	py1, pz1 = px(540, 372)
	ribs = [(580, 595), (615, 632), (652, 670), (690, 705), (725, 745), (762, 780)]
	for side in (-1.0, 1.0):
		panel = to_object(bm_box((side * (hw + 0.0008), (py0 + py1) / 2.0, (pz0 + pz1) / 2.0),
			(0.0028, py1 - py0, pz1 - pz0)), "rail_panel", MAT["graphite_dark"])
		finish(panel, 0.0008)
		out.append(panel)
		for a, b in ribs:
			ya, _ = px(a, 0)
			yb, _ = px(b, 0)
			zt = px(0, 376)[1]
			rib = to_object(bm_box((side * (hw + 0.0026), (ya + yb) / 2.0, (zt + pz0) / 2.0),
				(0.0026, abs(ya - yb), zt - pz0)), "rail_rib", MAT["graphite"])
			finish(rib, 0.0005)
			out.append(rib)
	return out


def build() -> dict:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	setup_materials()
	static = []

	# --- komora górna: kanał suwadła, okno po lewej, okno wyrzutowe po prawej, szczelina rączki, gniazdo rdzenia
	upper = build_part("upper")
	win = None
	slot = None
	others = []
	for r in DATA["parts"]["upper"]["recess"]:
		ys, ye, zs, ze = bbox_px(r)
		if ye - ys > 0.07 and ze - zs > 0.009:
			win = r
		elif ye - ys > 0.07:
			slot = r
		else:
			others.append(r)
	if slot is None:
		# szczelina rączki napinającej (na arkuszu jasna, więc nie wychodzi z progu ciemności)
		slot = [list(px(x, y)) for x, y in ((1112, 316), (1412, 316), (1418, 327), (1412, 338), (1112, 338), (1106, 327))]
	wy0, wy1, wz0, wz1 = bbox_px(win)
	sy0, sy1, sz0, sz1 = bbox_px(slot)
	cy0, cy1 = px(1690, 0)[0], px(1435, 0)[0]
	core_z = px(0, 397)[1]
	cuts = [
		bm_box(((0.0), (wy0 - 0.05 + wy1) / 2.0, (wz0 + wz1) / 2.0), (0.025, wy1 - wy0 + 0.05 + 0.10, wz1 - wz0 + 0.004)),
		bm_prism(win, -0.05, 0.0),                                  # okno suwadła (lewa)
		bm_prism(win, 0.0, 0.05),                                   # okno wyrzutowe (prawa)
		bm_prism(slot, -0.05, -0.006),                              # szczelina rączki
		bm_box((-0.022, (cy0 + cy1) / 2.0, core_z), (0.02, cy1 - cy0 + 0.006, 0.036)),  # gniazdo rdzenia
	]
	apply_boolean(upper, cutter_from(cuts, "upper_cut", MAT["recess"]), "DIFFERENCE")
	static.append(upper)

	for name in ("lower", "handguard", "handguard_cap", "rail", "rail_bottom", "front_sight", "rear_sight",
			"hand_stop", "grip", "cheek", "stock", "optic"):
		o = build_part(name)
		if name != "handguard_cap":
			add_recesses(o, name)
		add_orange(o, name)
		static.append(o)

	# okienko celownika holograficznego (przelot wzdłuż Y) + szybka z kropką
	optic = next(o for o in static if o.name == "optic")
	oy0, oy1, oz0, oz1 = bbox_px([q for o in DATA["parts"]["optic"]["outlines"] for q in o])
	wy_a, wy_b = px(1440, 0)[0], px(1338, 0)[0]
	win_z0, win_z1 = px(0, 232)[1], px(0, 128)[1]
	apply_boolean(optic, cutter_from([bm_box((0.0, (wy_a + wy_b) / 2.0, (win_z0 + win_z1) / 2.0),
		(0.03, 0.2, win_z1 - win_z0))], "optic_win", MAT["recess"]), "DIFFERENCE")
	lens = to_object(bm_box((0.0, (wy_a + wy_b) / 2.0, (win_z0 + win_z1) / 2.0), (0.03, 0.0015, win_z1 - win_z0)),
		"optic_lens", MAT["lens"])
	dot = to_object(bm_box((0.0, (wy_a + wy_b) / 2.0 - 0.001, (win_z0 + win_z1) / 2.0), (0.0016, 0.0005, 0.0016)),
		"optic_dot", MAT["glow"])
	sight_eye = (0.0, 0.0, (win_z0 + win_z1) / 2.0)

	# lufa, tłumik płomieni, tłok gazowy, rura kolby
	static.append(build_lathe("muzzle", 20, "steel"))
	static.append(build_lathe("barrel", 20, "steel"))
	static.append(build_lathe("gas_plug", 14, "steel"))
	static.append(build_lathe("buffer_tube", 24, "graphite"))
	for o in static:
		if o.name in DATA["parts"]:
			finish(o, PART_BEVEL.get(o.name, 0.0012), 1 if o.name in ONE_SEGMENT else 2)
		else:
			finish(o, 0.0, angle=50.0)
	details = add_details()
	# szczelina w tłumiku płomieni (na wylot, w poprzek)
	muzzle = next(o for o in static if o.name == "muzzle")
	sl0, slz0 = px(272, 418)
	sl1, slz1 = px(188, 398)
	mod_cut = cutter_from([bm_box((0.0, (sl0 + sl1) / 2.0, (slz0 + slz1) / 2.0), (0.05, sl1 - sl0, slz1 - slz0))], "mz_slot", MAT["recess"])
	muzzle.modifiers.clear()
	apply_boolean(muzzle, mod_cut, "DIFFERENCE")
	finish(muzzle, 0.0, angle=50.0)
	body = merge([x for o in static for x in collect(o)] + details + [lens, dot], "body")

	root = empty("AR7", (0.0, 0.0, 0.0))
	body.parent = root

	# --- suwadło z rączką napinającą (rączka wystaje szczeliną po lewej) -------------------
	bolt = build_part("bolt_carrier")
	b = DATA["parts"]["bolt_carrier"]["outlines"][0]
	by0, by1, bz0, bz1 = bbox_px(b)
	body_mid_z = px(0, 140)[1]
	shift = Vector((0.0, wy1 - 0.004 - by1, (wz0 + wz1) / 2.0 - body_mid_z))
	bolt.data.transform(Matrix.Translation(shift))
	finish(bolt, 0.0008)
	knob_y = px(1127, 0)[0]
	knob_z = (sz0 + sz1) / 2.0
	stem = to_object(bm_box((-0.02, knob_y, knob_z), (0.02, 0.008, 0.006)), "ch_stem", MAT["steel"])
	knob = to_object(bm_lathe([(-0.0035, 0.0072), (0.0035, 0.0072)], 0.0, 18), "ch_knob", MAT["graphite_dark"], smooth=True)
	knob.data.transform(Matrix.Rotation(math.radians(90), 4, "Z"))
	knob.data.transform(Matrix.Translation((-0.027, knob_y, knob_z)))
	finish(stem, 0.0006)
	finish(knob, 0.0, angle=50.0)
	bolt = merge([bolt, stem, knob], "bolt")
	recenter(bolt, Vector((0.0, wy1, (wz0 + wz1) / 2.0)))
	bolt.parent = root

	# --- pokrywa okna wyrzutowego (prawa strona, zawias na dole) -----------------------------
	dc = bm_box((0.0, (wy0 + wy1) / 2.0, (wz0 + wz1) / 2.0), (0.0025, wy1 - wy0 + 0.006, wz1 - wz0 + 0.005))
	dc_obj = to_object(dc, "dust_cover", MAT["graphite"])
	rib = to_object(bm_box((0.0015, (wy0 + wy1) / 2.0, (wz0 + wz1) / 2.0), (0.0015, 0.006, wz1 - wz0)), "dc_rib", MAT["graphite"])
	finish(dc_obj, 0.0006)
	finish(rib, 0.0004)
	dust = merge([dc_obj, rib], "dust_cover")
	# zawias na dolnej krawędzi okna; geometria zbudowana przy x = 0, więc oś w lokalnych współrzędnych
	recenter(dust, Vector((0.0, (wy0 + wy1) / 2.0, wz0 - 0.0025)))
	dust.location.x += 0.0214
	dust.parent = root

	# --- magazynek --------------------------------------------------------------------------
	mag = build_part("magazine")
	# panele na bokach magazynka (wpuszczone), wg arkusza: (lewa-góra, prawa-góra, prawa-dół, lewa-dół)
	mw = DATA["parts"]["magazine"]["width"]
	pockets = []
	for quad in MAG_POCKETS:
		pts = [list(px(x, y)) for x, y in quad]
		pockets.append(bm_prism(pts, mw / 2.0 - 0.0016, mw / 2.0 + 0.01))
		pockets.append(bm_prism(pts, -mw / 2.0 - 0.01, -mw / 2.0 + 0.0016))
	apply_boolean(mag, cutter_from(pockets, "mag_pockets", MAT["polymer"]), "DIFFERENCE")
	m_out = DATA["parts"]["magazine"]["outlines"][0]
	my0, my1, mz0, mz1 = bbox_px(m_out)
	well_y = px(1212, 0)[0]
	well_top = px(0, 585)[1]
	top_mid = Vector((0.0, (my0 + my1) / 2.0, mz1))
	mshift = Vector((0.0, well_y, well_top)) - top_mid
	mag.data.transform(Matrix.Translation(mshift))
	finish(mag, PART_BEVEL["magazine"])
	strip = DATA["parts"]["magazine"]["orange"][0]
	ind = to_object(bm_prism(strip, -0.0137, 0.0137), "mag_indicator", MAT["glow"])
	ind.data.transform(Matrix.Translation(mshift))
	finish(ind, 0.0005)
	# nabój na górze magazynka (widać go w oknie i przy wymianie)
	rnd = to_object(bm_lathe([(-0.028, 0.0048), (0.008, 0.0048), (0.012, 0.0036), (0.022, 0.0028), (0.03, 0.0012)],
		0.0, 14), "mag_round", MAT["brass"], smooth=True)
	rnd.data.transform(Matrix.Translation((0.0, well_y - 0.002, well_top + 0.0045)))
	mag = merge([mag], "magazine")
	recenter(mag, Vector((0.0, well_y, well_top)))
	mag.parent = root
	finish(rnd, 0.0, angle=50.0)
	recenter(rnd, Vector((0.0, well_y, well_top)))
	rnd.parent = mag
	rnd.location = (0.0, 0.0, 0.0)
	ind_c = Vector((0.0, well_y, well_top))
	recenter(ind, ind_c)
	ind.parent = mag
	ind.location = (0.0, 0.0, 0.0)

	# --- spust i przełącznik ognia ----------------------------------------------------------
	trig = build_part("trigger")
	finish(trig, PART_BEVEL["trigger"])
	pivot_src = Vector((0.0, *px(1528, 716)))
	pivot_dst = Vector((0.0, *px(1452, 548)))
	trig.data.transform(Matrix.Translation(-pivot_src))
	trig.data.transform(Matrix.Scale(0.78, 4))
	trig.location = pivot_dst
	trig.parent = root
	sel = build_part("selector")
	finish(sel, PART_BEVEL["selector"])
	hub_src = Vector((0.0, *px(1858, 660)))
	sel.data.transform(Matrix.Translation(-hub_src))
	sel.location = Vector((-0.0195, *px(1612, 508)))
	sel.parent = root

	# --- rdzeń energii (lewa strona) --------------------------------------------------------
	cr = 0.0148
	ax = -0.012
	caps = to_object(bm_lathe([(cy0, 0.011), (cy0 + 0.004, cr), (cy0 + 0.02, cr), (cy0 + 0.02, cr * 0.82),
		(cy1 - 0.02, cr * 0.82), (cy1 - 0.02, cr), (cy1 - 0.004, cr), (cy1, 0.011)], core_z, 20, ax),
		"core_frame", MAT["steel"], smooth=True)
	glass = to_object(bm_lathe([(cy0 + 0.019, cr * 0.9), (cy1 - 0.019, cr * 0.9)], core_z, 20, ax), "core_glass", MAT["glow"], smooth=True)
	finish(caps, 0.0, angle=40.0)
	finish(glass, 0.0, angle=50.0)
	# osłona z oknem w kształcie „H” (jak na koncepcie) przed szkłem
	gy0, gy1 = cy0 + 0.019, cy1 - 0.019
	gl = gy1 - gy0
	gh = cr * 1.7
	plate = to_object(bm_box((ax - cr * 0.93, (gy0 + gy1) / 2.0, core_z), (0.002, gl, gh)), "core_plate", MAT["steel"])
	hb = []
	bar = gl * 0.2
	for yc in (gy0 + bar / 2.0 + 0.002, gy1 - bar / 2.0 - 0.002):
		hb.append(bm_box((ax - cr, yc, core_z), (0.02, bar, gh * 0.82)))
	hb.append(bm_box((ax - cr, (gy0 + gy1) / 2.0, core_z), (0.02, gl - 2.0 * bar, gh * 0.28)))
	apply_boolean(plate, cutter_from(hb, "core_h", MAT["steel"]), "DIFFERENCE")
	finish(plate, 0.0005)
	core = merge([caps, glass, plate], "core")
	recenter(core, Vector((ax, (cy0 + cy1) / 2.0, core_z)))
	core.parent = root

	# --- punkty dla gry ---------------------------------------------------------------------
	mz = DATA["lathes"]["muzzle"]
	empty("muzzle", (0.0, mz["profile"][0][0], mz["axis_z"]), root)
	empty("ejector", (0.024, (wy0 + wy1) / 2.0, (wz0 + wz1) / 2.0), root)
	empty("sight_eye", sight_eye, root)
	return {"root": root, "bolt_travel": BOLT_TRAVEL}


# --- podgląd ---------------------------------------------------------------------------------

def render(out_dir: str) -> None:
	os.makedirs(out_dir, exist_ok=True)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_EEVEE"
	ee = sc.eevee
	ee.use_gtao = True
	ee.gtao_distance = 0.05
	ee.use_bloom = True
	ee.bloom_intensity = 0.04
	ee.use_soft_shadows = True
	ee.taa_render_samples = 32
	ee.shadow_cube_size = "1024"
	sc.view_settings.view_transform = "Filmic"
	sc.view_settings.look = "Medium High Contrast"
	world = bpy.data.worlds.new("w")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.39, 0.45, 1.0)
	world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
	sc.world = world

	def light(name, kind, energy, rot, loc=(0, 0, 0), size=0.2):
		ld = bpy.data.lights.new(name, kind)
		ld.energy = energy
		if kind == "SUN":
			ld.angle = math.radians(6)
		else:
			ld.shadow_soft_size = size
		lo = bpy.data.objects.new(name, ld)
		lo.rotation_euler = [math.radians(a) for a in rot]
		lo.location = loc
		sc.collection.objects.link(lo)
		return lo

	light("key", "SUN", 3.2, (50, 10, -60))
	light("rim", "SUN", 2.0, (120, 0, 150))
	light("fill", "SUN", 0.6, (60, 0, 60))

	cam_d = bpy.data.cameras.new("cam")
	cam = bpy.data.objects.new("cam", cam_d)
	sc.collection.objects.link(cam)
	sc.camera = cam

	def shot(name, w, h):
		sc.render.resolution_x = w
		sc.render.resolution_y = h
		sc.render.filepath = os.path.join(out_dir, name + ".png")
		bpy.ops.render.render(write_still=True)

	# 1) lewy bok, skala 1:1 z arkuszem (1 px = 1 px konceptu)
	cam_d.type = "ORTHO"
	cam_d.ortho_scale = 2400 * S
	cx = px(100 + 1200, 0)[0]
	cz = px(0, 550)[1]
	cam.location = (-1.0, cx, cz)
	cam.rotation_euler = (math.radians(90), 0, math.radians(-90))
	shot("side_left", 2400, 1100)
	# 2) prawy bok
	cam.location = (1.0, cx, cz)
	cam.rotation_euler = (math.radians(90), 0, math.radians(90))
	shot("side_right", 2400, 1100)
	# 3) widok FPP: kamera gracza (pionowy FOV 80°), broń w pozycji z biodra
	cam_d.type = "PERSP"
	cam_d.sensor_fit = "VERTICAL"
	cam_d.angle = math.radians(80)
	cam_d.clip_start = 0.02
	root = bpy.data.objects["AR7"]
	root.location = (0.125, 0.31, -0.155)
	root.rotation_euler = (0.0, math.radians(10.0), math.radians(7.0))
	cam.location = (0, 0, 0)
	cam.rotation_euler = (math.radians(90), 0, 0)
	shot("fpp_hip", 1920, 1080)
	# 4) 3/4 z przodu-lewej, z góry
	root.location = (0, 0, 0)
	root.rotation_euler = (0, 0, 0)
	cam_d.angle = math.radians(30)
	cam.location = (-0.95, 0.75, 0.45)
	cam.rotation_euler = (math.radians(70), 0, math.radians(-128))
	shot("three_quarter", 1920, 1080)
	# 5) mechanika: suwadło w tyle, pokrywa otwarta, magazynek wypięty
	bolt = bpy.data.objects["bolt"]
	dust = bpy.data.objects["dust_cover"]
	mag = bpy.data.objects["magazine"]
	bolt.location.y -= BOLT_TRAVEL
	dust.rotation_euler.y = math.radians(100)
	mag.location.z -= 0.07
	shot("mechanics", 1920, 1080)
	cam.location = (0.95, 0.75, 0.40)
	cam.rotation_euler = (math.radians(72), 0, math.radians(128))
	shot("mechanics_right", 1920, 1080)
	bolt.location.y += BOLT_TRAVEL
	dust.rotation_euler.y = 0.0
	mag.location.z += 0.07
	# 6) z tyłu-góry (to widzi gracz)
	cam.location = (-0.35, -0.75, 0.35)
	cam.rotation_euler = (math.radians(68), 0, math.radians(-25))
	shot("rear_top", 1920, 1080)


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	build()
	if "--blend" in argv:
		bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index("--blend") + 1])
	if "--render" in argv:
		render(argv[argv.index("--render") + 1])
	if "--no-export" not in argv:
		os.makedirs(os.path.dirname(out), exist_ok=True)
		for o in bpy.data.objects:
			o.select_set(o.type in ("MESH", "EMPTY"))
		bpy.data.objects["AR7"].location = (0, 0, 0)
		bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
			export_yup=True, export_cameras=False, export_lights=False)
		tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH"
			for p in o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.polygons)
		print(f"EXPORTED {out} tris~{tris}")


if __name__ == "__main__":
	main()

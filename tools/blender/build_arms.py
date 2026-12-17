"""Buduje ramiona FPP: rękaw kombinezonu (koncept B1) i rękawice z płytkami (koncept E8).

    blender -b -P tools/blender/build_arms.py -- [--out plik.glb] [--render katalog]

Części są sztywne (bez skinningu): każdy człon ma origin w stawie i jest osobnym obiektem, więc Godot
(`scripts/weapons/fpp_arms.gd`) liczy IK ramienia i zgina palce, ustawiając transformacje węzłów.
Układ Blendera: człon biegnie wzdłuż +Y (w Godocie -Z), grzbiet dłoni = +Z (w Godocie +Y).
Prawa dłoń: kciuk po stronie -X. Lewa strona to lustro prawej (x -> -x).

Węzły (s = r / l):
  upper_s (bark, długość UPPER_LEN), fore_s (łokieć, FORE_LEN, z mankietem), hand_s (nadgarstek) ->
  {thumb,index,middle,ring,pinky}_1_s -> _2_s -> _3_s (człony palców, zginanie wokół lokalnej osi X).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_ar7 as kit  # noqa: E402  (pomocnicze: materiały, siatki, fazki)

ROOT = kit.ROOT
DEFAULT_OUT = os.path.join(ROOT, "assets/models/characters/fpp_arms.glb")

UPPER_LEN = 0.29
FORE_LEN = 0.27
# Palce: (nazwa, x podstawy, y podstawy, promień, długości członów)
FINGERS = [
	("index", -0.027, 0.094, 0.0095, (0.046, 0.027, 0.022)),
	("middle", -0.009, 0.098, 0.0098, (0.050, 0.030, 0.024)),
	("ring", 0.010, 0.095, 0.0093, (0.046, 0.028, 0.022)),
	("pinky", 0.028, 0.087, 0.0083, (0.036, 0.021, 0.019)),
]
THUMB_BASE = (-0.033, 0.024, -0.004)
THUMB = (0.0125, (0.042, 0.032, 0.027))
# Spoczynkowy obrót kciuka (prawa dłoń): odchylenie w stronę -X, lekko pod dłoń, obrót wokół osi.
THUMB_YAW, THUMB_PITCH, THUMB_ROLL = 50.0, -18.0, -55.0

MAT = {}


def setup_materials() -> None:
	MAT["glove"] = kit.make_mat("glove", "2e3034", 0.0, 0.78)
	MAT["glove_pad"] = kit.make_mat("glove_pad", "222327", 0.0, 0.92)
	MAT["armor"] = kit.make_mat("armor", "464a51", 0.15, 0.5)
	MAT["suit"] = kit.make_mat("suit", "2c2e33", 0.0, 0.85)
	MAT["suit_seam"] = kit.make_mat("suit_seam", "1c1d20", 0.0, 0.9)
	MAT["orange"] = kit.make_mat("orange", "e8641a", 0.0, 0.5)


# --- bryły --------------------------------------------------------------------------------

def bm_capsule(profile: list, segs: int, flatten: float = 1.0) -> bmesh.types.BMesh:
	"""Bryła obrotowa wzdłuż +Y (profile = [(y, r)]), spłaszczona w Z; końce zamknięte wachlarzem."""
	bm = kit.bm_lathe(profile, 0.0, segs)
	if flatten != 1.0:
		bmesh.ops.scale(bm, vec=(1.0, 1.0, flatten), verts=bm.verts[:])
	return bm


def bm_plate(cx: float, cy: float, z: float, w: float, l: float, t: float, cut: float = 0.3) -> bmesh.types.BMesh:
	"""Płytka-sześciokąt wydłużony wzdłuż Y, od z do z + t."""
	c = l * cut
	pts = [(-w / 2, -l / 2 + c), (0.0, -l / 2), (w / 2, -l / 2 + c), (w / 2, l / 2 - c), (0.0, l / 2), (-w / 2, l / 2 - c)]
	bm = bmesh.new()
	vs = [bm.verts.new((cx + x, cy + y, z)) for x, y in pts]
	face = bm.faces.new(vs)
	ret = bmesh.ops.extrude_face_region(bm, geom=[face])
	nv = [e for e in ret["geom"] if isinstance(e, bmesh.types.BMVert)]
	bmesh.ops.translate(bm, verts=nv, vec=(0.0, 0.0, t))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def obj_from(bm: bmesh.types.BMesh, name: str, mat: str, bevel: float = 0.0, smooth: bool = False) -> bpy.types.Object:
	o = kit.to_object(bm, name, MAT[mat], smooth=smooth)
	if smooth:
		o.data.use_auto_smooth = True
		o.data.auto_smooth_angle = math.radians(60)
	else:
		kit.finish(o, bevel, segments=2, angle=40.0)
	return o


def merged(parts: list, name: str) -> bpy.types.Object:
	o = kit.merge(parts, name)
	o.data.auto_smooth_angle = math.radians(60)
	return o


def finger_segment(name: str, r: float, length: float, tip: bool, plate: bool) -> bpy.types.Object:
	if tip:
		prof = [(-0.4 * r, 0.5 * r), (-0.15 * r, 0.9 * r), (0.2 * r, r), (length - 0.35 * r, 0.93 * r),
			(length, 0.75 * r), (length + 0.25 * r, 0.45 * r), (length + 0.38 * r, 0.12 * r)]
	else:
		prof = [(-0.4 * r, 0.5 * r), (-0.15 * r, 0.9 * r), (0.2 * r, r), (length - 0.2 * r, 0.97 * r),
			(length + 0.1 * r, 0.8 * r), (length + 0.3 * r, 0.5 * r)]
	parts = [obj_from(bm_capsule(prof, 10, 0.86), name + "_g", "glove", smooth=True)]
	if plate:
		parts.append(obj_from(bm_plate(0.0, length * 0.5, 0.86 * r - 0.0015, 1.15 * r, length * 0.62, 0.0035),
			name + "_p", "armor", 0.0007))
	else:
		# opuszka: szorstka łatka pod spodem
		parts.append(obj_from(kit.bm_box((0.0, length * 0.45, -0.8 * r), (1.2 * r, length * 0.6, 0.004)),
			name + "_pad", "glove_pad", 0.0012))
	return merged(parts, name)


def build_hand(side: str) -> list:
	"""Prawa dłoń; zwraca [hand, ...wszystkie człony]. Origin = środek nadgarstka."""
	parts = []
	palm = kit.bm_box((0.0, 0.052, -0.001), (0.082, 0.094, 0.030))
	parts.append(obj_from(palm, "palm", "glove", 0.011))
	heel = bm_capsule([(-0.012, 0.022), (0.0, 0.03), (0.02, 0.034), (0.03, 0.03)], 12, 0.62)
	parts.append(obj_from(heel, "heel", "glove", smooth=True))
	# grzbiet: duża płyta z dwoma pomarańczowymi szczelinami + rząd płytek kłykci
	parts.append(obj_from(bm_plate(0.0, 0.048, 0.012, 0.064, 0.052, 0.006, 0.28), "back_plate", "armor", 0.0012))
	parts.append(obj_from(bm_plate(0.0, 0.02, 0.012, 0.05, 0.02, 0.004, 0.35), "back_plate2", "armor", 0.001))
	for x in (-0.012, 0.012):
		parts.append(obj_from(kit.bm_box((x, 0.045, 0.0185), (0.003, 0.012, 0.002)), "slit", "orange", 0.0))
	for name, x, y, r, lens in FINGERS:
		parts.append(obj_from(bm_plate(x, y - 0.006, 0.0125, 2.0 * r, 0.02, 0.006, 0.3), "knuckle", "armor", 0.001))
	# dłoń od spodu: podkładki
	parts.append(obj_from(kit.bm_box((0.0, 0.07, -0.017), (0.062, 0.028, 0.004)), "pad_top", "glove_pad", 0.0015))
	parts.append(obj_from(kit.bm_box((0.016, 0.03, -0.017), (0.03, 0.03, 0.004)), "pad_heel", "glove_pad", 0.0015))
	hand = merged(parts, "hand_" + side)
	out = [hand]
	for name, x, y, r, lens in FINGERS:
		parent = hand
		for i, length in enumerate(lens):
			seg = finger_segment(f"{name}_{i + 1}_{side}", r * (1.0 - 0.06 * i), length, i == 2, i < 2)
			seg.parent = parent
			seg.location = (x, y, 0.0) if i == 0 else (0.0, lens[i - 1], 0.0)
			out.append(seg)
			parent = seg
	tr, tlens = THUMB
	parent = hand
	for i, length in enumerate(tlens):
		seg = finger_segment(f"thumb_{i + 1}_{side}", tr * (1.0 - 0.08 * i), length, i == 2, i > 0)
		seg.parent = parent
		if i == 0:
			seg.matrix_basis = Matrix.Translation(THUMB_BASE) @ (Matrix.Rotation(math.radians(THUMB_YAW), 4, "Z")
				@ Matrix.Rotation(math.radians(THUMB_PITCH), 4, "X") @ Matrix.Rotation(math.radians(THUMB_ROLL), 4, "Y"))
		else:
			seg.location = (0.0, tlens[i - 1], 0.0)
		out.append(seg)
		parent = seg
	return out


def build_forearm(side: str) -> bpy.types.Object:
	"""Przedramię w rękawie kombinezonu z mankietem rękawicy; origin w łokciu, nadgarstek w y = FORE_LEN."""
	L = FORE_LEN
	parts = []
	prof = [(-0.035, 0.03), (-0.01, 0.047), (0.06, 0.052), (0.15, 0.047), (L - 0.05, 0.039), (L - 0.03, 0.037)]
	sleeve = bm_capsule(prof, 16, 0.9)
	parts.append(obj_from(sleeve, "sleeve", "suit", smooth=True))

	def radius(y: float) -> float:
		for (y0, r0), (y1, r1) in zip(prof, prof[1:]):
			if y0 <= y <= y1:
				return r0 + (r1 - r0) * (y - y0) / (y1 - y0)
		return prof[-1][1]

	# pomarańczowy pasek-szewron po zewnętrznej stronie (+X dla prawej ręki), przyklejony do rękawa
	stripe = [(radius(y) * 0.985, y) for y in (0.12, 0.18, 0.215)]
	for (x0, y0), (x1, y1) in zip(stripe, stripe[1:]):
		bm = kit.bm_box(((x0 + x1) / 2, (y0 + y1) / 2, 0.0), (0.003, math.hypot(x1 - x0, y1 - y0) + 0.004, 0.006))
		ang = math.atan2(x1 - x0, y1 - y0)
		bmesh.ops.rotate(bm, verts=bm.verts[:], cent=((x0 + x1) / 2, (y0 + y1) / 2, 0.0), matrix=Matrix.Rotation(-ang, 3, "Z"))
		parts.append(obj_from(bm, "stripe", "orange", 0.0))
	# mankiet rękawicy: miękki rękaw rękawicy + sztywny pasek z pomarańczową sprzączką
	parts.append(obj_from(bm_capsule([(L - 0.06, 0.036), (L - 0.05, 0.039), (L - 0.01, 0.035), (L + 0.005, 0.031)], 14, 0.82),
		"gauntlet", "glove", smooth=True))
	band = kit.bm_lathe([(L - 0.045, 0.0405), (L - 0.022, 0.0405)], 0.0, 16)
	bmesh.ops.scale(band, vec=(1.0, 1.0, 0.84), verts=band.verts[:])
	parts.append(obj_from(band, "band", "armor", 0.0012))
	parts.append(obj_from(kit.bm_box((0.0, L - 0.0335, 0.0355), (0.028, 0.016, 0.004)), "buckle", "armor", 0.001))
	parts.append(obj_from(kit.bm_box((0.0, L - 0.0335, 0.0378), (0.014, 0.004, 0.0015)), "buckle_tab", "orange", 0.0))
	return merged(parts, "fore_" + side)


def build_upper(side: str) -> bpy.types.Object:
	L = UPPER_LEN
	sleeve = bm_capsule([(-0.04, 0.03), (-0.02, 0.055), (0.05, 0.062), (0.2, 0.056), (L - 0.02, 0.05),
		(L + 0.02, 0.045), (L + 0.045, 0.025)], 16, 0.95)
	parts = [obj_from(sleeve, "upper_sleeve", "suit", smooth=True)]
	return merged(parts, "upper_" + side)


def mirror(objs: list, side: str) -> list:
	"""Kopia prawej strony odbita w X (siatki z odwróconymi ścianami, pozycje i obroty odbite)."""
	m = Matrix.Scale(-1.0, 4, (1.0, 0.0, 0.0))
	copies = {}
	out = []
	for o in objs:
		c = o.copy()
		c.data = o.data.copy()
		c.name = o.name[:-2] + "_" + side
		c.data.name = c.name
		bpy.context.scene.collection.objects.link(c)
		bm = bmesh.new()
		bm.from_mesh(c.data)
		bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
		bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
		bm.to_mesh(c.data)
		bm.free()
		c.data.free_normals_split() if hasattr(c.data, "free_normals_split") else None
		c.matrix_basis = m @ o.matrix_basis @ m
		copies[o.name] = c
		out.append(c)
	for o in objs:
		if o.parent is not None and o.parent.name in copies:
			c = copies[o.name]
			basis = c.matrix_basis.copy()
			c.parent = copies[o.parent.name]
			c.matrix_basis = basis
	return out


def build() -> list:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	setup_materials()
	right = [build_upper("r"), build_forearm("r")] + build_hand("r")
	for o in right:
		kit.bake_modifiers_all(o)
	left = mirror(right, "l")
	# Rozsuń strony w spoczynku (tylko dla podglądu; Godot ustawia wszystko sam).
	for objs, x in ((right, 0.25), (left, -0.25)):
		upper = next(o for o in objs if o.name.startswith("upper_"))
		fore = next(o for o in objs if o.name.startswith("fore_"))
		hand = next(o for o in objs if o.name.startswith("hand_"))
		upper.location = (x, -UPPER_LEN - FORE_LEN, 0.0)
		fore.location = (x, -FORE_LEN, 0.0)
		hand.location = (x, 0.0, 0.0)
	return right + left


def render(out_dir: str) -> None:
	os.makedirs(out_dir, exist_ok=True)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_EEVEE"
	sc.eevee.taa_render_samples = 16
	sc.view_settings.view_transform = "Filmic"
	sc.view_settings.look = "Medium High Contrast"
	world = bpy.data.worlds.new("w")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.34, 0.38, 1.0)
	world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
	sc.world = world
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	sun.data.energy = 3.0
	sun.rotation_euler = (math.radians(40), math.radians(20), math.radians(30))
	sc.collection.objects.link(sun)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	sc.collection.objects.link(cam)
	sc.camera = cam
	sc.render.resolution_x, sc.render.resolution_y = 1600, 900
	cam.data.angle = math.radians(22)
	# lewa dłoń z zagiętymi palcami (podgląd stawów); po renderze wracają do spoczynku
	bent = [bpy.data.objects[f"{name}_{i + 1}_l"] for name, _x, _y, _r, _l in FINGERS for i in range(3)]
	for i, o in enumerate(bent):
		o.rotation_euler.x = math.radians(-35 - 10 * (i % 3))
	cam.data.angle = math.radians(30)
	for path, loc, rot in (("hands_top", (0.0, 0.0, 0.75), (0, 0, 0)),
			("hand_r_side", (0.8, 0.0, 0.08), (math.radians(84), 0, math.radians(90))),
			("hand_l_side", (-0.8, 0.0, 0.08), (math.radians(84), 0, math.radians(-90))),
			("hands_palm", (0.0, 0.0, -0.75), (math.radians(180), 0, 0))):
		cam.location = loc
		cam.rotation_euler = rot
		sc.render.filepath = os.path.join(out_dir, path + ".png")
		bpy.ops.render.render(write_still=True)
	for o in bent:
		o.rotation_euler.x = 0.0


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	objs = build()
	if "--render" in argv:
		render(argv[argv.index("--render") + 1])
	os.makedirs(os.path.dirname(out), exist_ok=True)
	for o in bpy.data.objects:
		o.select_set(o in objs)
	bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
		export_yup=True, export_cameras=False, export_lights=False)
	tris = sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)
	print(f"EXPORTED {out} tris~{tris}")


if __name__ == "__main__":
	main()

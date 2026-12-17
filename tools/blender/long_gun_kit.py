"""Wspólne klocki modeli broni długiej z lunetą (DM-5: build_dm5.py, SR-9: build_sr9.py).

Korzysta z pomocników build_ar7.py (materiały, graniastosłupy, bryły obrotowe, booleany, fazki, scalanie).
Układ jak w build_ar7.py: +Y = do przodu (lufa), +Z = w górę, +X = prawa strona broni; origin na osi lufy nad
spustem. Eksport glTF zamienia to na układ Godota (-Z = do przodu).

Luneta to zamknięta bryła obrotowa z wpuszczonymi szkłami na obu końcach (materiał `scope_lens`, półprzezroczysty)
i krzyżem siatki celowniczej w środku. W grze ściany tuby mają zwykłe odrzucanie tylnych ścian, więc patrząc przez
okular widać świat przez całą tubę (od środka ściany są „od tyłu”), a z zewnątrz tuba jest pełna.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_ar7 as kit  # noqa: E402

MAT = kit.MAT
ROOT = kit.ROOT


def setup_materials() -> None:
	kit.setup_materials()
	MAT["scope_lens"] = kit.make_mat("scope_lens", "4f8ea0", 0.3, 0.04, alpha=0.16)
	MAT["reticle"] = kit.make_mat("reticle", "0b0c0e", 0.0, 0.8)
	MAT["orange_dark"] = kit.make_mat("orange_dark", "b44c14", 0.0, 0.55)


# --- geometria ------------------------------------------------------------------------------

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


def simplify(profile: list, eps: float) -> list:
	"""Ramer–Douglas–Peucker dla profilu (y, r): mniej pierścieni = mniej trójkątów."""
	if len(profile) < 3:
		return list(profile)
	a, b = Vector(profile[0]), Vector(profile[-1])
	ab = b - a
	best, idx = 0.0, 0
	for i in range(1, len(profile) - 1):
		p = Vector(profile[i])
		if ab.length < 1e-9:
			d = (p - a).length
		else:
			d = abs(ab.x * (p.y - a.y) - ab.y * (p.x - a.x)) / ab.length
		if d > best:
			best, idx = d, i
	if best <= eps:
		return [profile[0], profile[-1]]
	return simplify(profile[:idx + 1], eps)[:-1] + simplify(profile[idx:], eps)


def build_part(data: dict, name: str, mat: str, bevel: float = -1.0, segments: int = 1) -> bpy.types.Object:
	"""Graniastosłup z obrysu odrysowanej części (+ przekrój ośmiokątny, otwory). bevel < 0 = bez wykończenia
	(dalsze wycięcia robi wołający, np. `bevel_then_cut`), 0 = same ważone normalne."""
	p = data["parts"][name]
	w = p["width"]
	bm = bmesh.new()
	for o in p["outlines"]:
		kit.bm_prism(o, -w / 2.0, w / 2.0, bm)
	obj = kit.to_object(bm, name, MAT[mat])
	ys, ye, zs, ze = kit.bbox_px([q for o in p["outlines"] for q in o])
	if p["front"] in ("oct", "round"):
		ch = w * (0.28 if p["front"] == "oct" else 0.42)
		obj["chamfer"] = ch
		obj["z_range"] = (zs, ze)
		sec = kit.bm_section(kit.octagon(w * 1.0001, zs, ze, ch), ys - 0.01, ye + 0.01)
		kit.apply_boolean(obj, kit.to_object(sec, name + "_sec", MAT[mat]), "INTERSECT")
	if p["holes"]:
		cut = kit.cutter_from([kit.bm_prism(h, -w, w) for h in p["holes"]], name + "_holes", MAT[mat])
		kit.apply_boolean(obj, cut, "DIFFERENCE")
	if bevel >= 0.0:
		kit.finish(obj, bevel, segments)
	return obj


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


def traced_recesses(data: dict, name: str, depth: float, min_len: float = 0.0, max_h: float = 1.0,
		sides=(-1.0, 1.0)) -> list:
	"""Wcięcia z odrysowanych ciemnych plam części (szczeliny łoża itp.): dłuższe niż min_len, niższe niż max_h."""
	p = data["parts"][name]
	hw = p["width"] / 2.0
	out = []
	for r in p["recess"]:
		ys, ye, zs, ze = kit.bbox_px(r)
		if ye - ys < min_len or ze - zs > max_h:
			continue
		out += side_recess(r, hw, depth, sides)
	return out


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
	if cuts:
		kit.apply_boolean(obj, kit.cutter_from(cuts, name, MAT[mat]), "DIFFERENCE")
	else:
		kit.bake_modifiers(obj)
	kit.finish(obj, 0.0)


def lathe(profile: list, axis_z: float, segs: int, mat: str, name: str, axis_x: float = 0.0) -> bpy.types.Object:
	obj = kit.to_object(kit.bm_lathe(profile, axis_z, segs, axis_x), name, MAT[mat], smooth=True)
	kit.finish(obj, 0.0, angle=50.0)
	return obj


def lathe_along(profile: list, origin: tuple, axis: str, segs: int, mat: str, name: str) -> bpy.types.Object:
	"""Bryła obrotowa wzdłuż osi „X” albo „Z” (profil (t, r), t = odległość od origin wzdłuż osi)."""
	obj = kit.to_object(kit.bm_lathe(profile, 0.0, segs), name, MAT[mat], smooth=True)
	if axis == "X":
		obj.data.transform(Matrix.Rotation(math.radians(-90.0), 4, "Z"))
	elif axis == "Z":
		obj.data.transform(Matrix.Rotation(math.radians(90.0), 4, "X"))
	obj.data.transform(Matrix.Translation(origin))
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


def box(name: str, center: tuple, size: tuple, mat: str, bevel: float = 0.0005) -> bpy.types.Object:
	o = kit.to_object(kit.bm_box(center, size), name, MAT[mat])
	kit.finish(o, bevel, 1)
	return o


# --- luneta ---------------------------------------------------------------------------------

def scope(profile: list, axis_z: float, segs: int, name: str, eps: float = 0.0007, rim: float = 0.8,
		recess: float = 0.005) -> tuple:
	"""Tuba lunety z profilu (y, r) od obiektywu (większe y) do okularu. Zwraca (obiekt, dane okularu)."""
	prof = simplify([tuple(p) for p in profile], eps)
	y_front, r_front = prof[0]
	y_back, r_back = prof[-1]
	# wpuszczone szkła: krawędź czołowa -> promień wewnętrzny -> w głąb tuby
	full = [(y_front - recess, r_front * rim), (y_front, r_front * rim)] + prof + \
		[(y_back, r_back * rim), (y_back + recess, r_back * rim)]
	bm = bmesh.new()
	rings = []
	for y, r in full:
		ring = []
		for i in range(segs):
			a = 2.0 * math.pi * (i + 0.5) / segs
			ring.append(bm.verts.new((r * math.cos(a), y, axis_z + r * math.sin(a))))
		rings.append(ring)
	for a, b in zip(rings, rings[1:]):
		for i in range(segs):
			j = (i + 1) % segs
			f = bm.faces.new((a[i], a[j], b[j], b[i]))
			f.smooth = True
	front = bm.faces.new(rings[0])
	back = bm.faces.new(list(reversed(rings[-1])))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	front.material_index = 1
	back.material_index = 1
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	me.materials.append(MAT["graphite_dark"])
	me.materials.append(MAT["scope_lens"])
	obj = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(obj)
	kit.finish(obj, 0.0, angle=40.0)
	eyepiece = {"y": y_back + recess, "r": r_back * rim, "front_y": y_front - recess, "front_r": r_front * rim,
		"outer_back": r_back, "outer_front": r_front, "tube_back": y_back, "tube_front": y_front}
	return obj, eyepiece


def reticle(y: float, axis_z: float, r: float, name: str = "reticle") -> bpy.types.Object:
	"""Krzyż siatki celowniczej (cienkie belki w płaszczyźnie XZ) i świecąca kropka w środku."""
	t = 0.00055
	gap = r * 0.06
	parts = []
	for sx, sz, cx, cz in ((r - gap, t, (r + gap) / 2.0, 0.0), (r - gap, t, -(r + gap) / 2.0, 0.0),
			(t, r - gap, 0.0, -(r + gap) / 2.0), (t, (r - gap) * 0.5, 0.0, (r * 0.5 + gap) / 2.0 + r * 0.25)):
		parts.append(kit.to_object(kit.bm_box((cx, y, axis_z + cz), (sx, 0.0004, sz)), "ret_bar", MAT["reticle"]))
	# grube końce kresek (łatwiej znaleźć krzyż w ruchu)
	for cx, cz, sx, sz in ((r * 0.8, 0.0, r * 0.4, t * 3), (-r * 0.8, 0.0, r * 0.4, t * 3),
			(0.0, -r * 0.8, t * 3, r * 0.4)):
		parts.append(kit.to_object(kit.bm_box((cx, y, axis_z + cz), (sx, 0.0004, sz)), "ret_post", MAT["reticle"]))
	parts.append(kit.to_object(kit.bm_box((0.0, y - 0.0003, axis_z), (0.0011, 0.0004, 0.0011)), "ret_dot", MAT["glow"]))
	return kit.merge(parts, name)


def cap(y: float, axis_z: float, r: float, toward: float, name: str) -> bpy.types.Object:
	"""Klapka lunety (zamknięta: tarcza na końcu tuby) z zawiasem u góry. toward = +1 obiektyw (przód), -1 okular.
	Origin w osi zawiasu (oś X)."""
	t = 0.004
	yc = y + toward * (t / 2.0 + 0.0003)
	disc = kit.to_object(kit.bm_lathe([(yc - t / 2.0, r), (yc + t / 2.0, r)], axis_z, 18), name + "_disc",
		MAT["graphite_dark"], smooth=True)
	kit.finish(disc, 0.0, angle=40.0)
	tab = kit.to_object(kit.bm_box((0.0, yc, axis_z + r + 0.003), (0.008, t + 0.002, 0.008)), name + "_tab",
		MAT["graphite_dark"])
	kit.finish(tab, 0.0004, 1)
	lip = kit.to_object(kit.bm_box((0.0, yc, axis_z - r - 0.001), (0.01, t, 0.004)), name + "_lip", MAT["orange"])
	kit.finish(lip, 0.0004, 1)
	obj = kit.merge([disc, tab, lip], name)
	kit.recenter(obj, Vector((0.0, yc, axis_z + r + 0.003)))
	return obj


# --- nabój ----------------------------------------------------------------------------------

def cartridge(radius: float, length: float, name: str) -> bpy.types.Object:
	"""Nabój karabinowy wzdłuż +Y (czubek z przodu), origin w środku długości."""
	h = length / 2.0
	case_len = length * 0.72
	prof = [(-h, radius * 1.02), (-h + 0.0015, radius * 1.02), (-h + 0.0018, radius * 0.86), (-h + 0.003, radius * 0.86),
		(-h + 0.0034, radius), (-h + case_len * 0.8, radius * 0.97), (-h + case_len * 0.9, radius * 0.62),
		(-h + case_len, radius * 0.6)]
	case = kit.to_object(kit.bm_lathe(prof, 0.0, 8), name + "_case", MAT["brass"], smooth=True)
	bullet = kit.to_object(kit.bm_lathe([(-h + case_len, radius * 0.6), (-h + case_len + (length - case_len) * 0.45,
		radius * 0.56), (h - 0.002, radius * 0.2), (h, radius * 0.05)], 0.0, 8), name + "_bullet", MAT["steel"],
		smooth=True)
	kit.finish(case, 0.0, angle=50.0)
	kit.finish(bullet, 0.0, angle=50.0)
	return kit.merge([case, bullet], name)


# --- podgląd i eksport ----------------------------------------------------------------------

def aim(cam: bpy.types.Object, loc: tuple, target: tuple) -> None:
	cam.location = loc
	cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def setup_render():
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
	return sc, cam, cam_d


def shot(out_dir: str, name: str, w: int, h: int) -> None:
	sc = bpy.context.scene
	sc.render.resolution_x = w
	sc.render.resolution_y = h
	sc.render.filepath = os.path.join(out_dir, name + ".png")
	bpy.ops.render.render(write_still=True)


def side_views(out_dir: str, y_mid: float, z_mid: float, length: float) -> None:
	sc = bpy.context.scene
	cam = sc.camera
	cam.data.type = "ORTHO"
	cam.data.ortho_scale = length
	cam.location = (-1.0, y_mid, z_mid)
	cam.rotation_euler = (math.radians(90), 0, math.radians(-90))
	shot(out_dir, "side_left", 2400, 900)
	cam.location = (1.0, y_mid, z_mid)
	cam.rotation_euler = (math.radians(90), 0, math.radians(90))
	shot(out_dir, "side_right", 2400, 900)
	cam.data.type = "PERSP"
	cam.data.angle = math.radians(30)


def triangle_count() -> int:
	dg = bpy.context.evaluated_depsgraph_get()
	return sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH"
		for p in o.evaluated_get(dg).data.polygons)


def export(out: str, argv: list) -> None:
	if "--no-export" in argv:
		return
	os.makedirs(os.path.dirname(out), exist_ok=True)
	for o in bpy.data.objects:
		o.select_set(o.type in ("MESH", "EMPTY"))
	bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
		export_yup=True, export_cameras=False, export_lights=False)
	print(f"EXPORTED {out}")


def per_object_tris() -> None:
	for o in bpy.data.objects:
		if o.type == "MESH":
			print(f"  {o.name:16s} tris={sum(len(p.vertices) - 2 for p in o.data.polygons)}")

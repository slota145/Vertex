"""Wspólne klocki modeli wrogów z kończynami (strażnik, pies): materiały, bryły z przekrojów,
stawy z pierścieniami, składanie członów w hierarchię z originami w stawach, podgląd EEVEE i eksport.

Układ Blendera: przód = +Y, góra = +Z, prawa strona = +X (glTF zamienia to na Godota: przód = -Z).
Bryły opisuje się w układzie wroga w pozycji spoczynkowej (metry, stopy = 0), a `segment()` łączy
kawałki w jeden obiekt i przenosi jego origin do stawu.

Materiały (nazwy czyta `Enemy._attach_model_node`): `body` = pancerz (materiał części: błysk, elita),
`dark` = grafitowe stawy i kombinezon (ciemny materiał wroga), `glow` = cyjanowe światła (materiał oka:
ostrzeżenie, przejęcie), `metal` = szare elementy mechaniczne (zostają z modelu).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_ar7 as kit  # noqa: E402  (make_mat, merge, finish, bake_modifiers_all)

ROOT = kit.ROOT
MAT = {}


def setup_materials() -> None:
	MAT["body"] = kit.make_mat("body", "d9dce1", 0.0, 0.42)
	MAT["dark"] = kit.make_mat("dark", "2a2c31", 0.3, 0.55)
	MAT["glow"] = kit.make_mat("glow", "38e8ff", 0.0, 0.3, emit=5.0)
	MAT["metal"] = kit.make_mat("metal", "5d626a", 0.55, 0.45)


def clear_scene() -> None:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	for m in list(bpy.data.meshes):
		bpy.data.meshes.remove(m)
	for m in list(bpy.data.materials):
		bpy.data.materials.remove(m)


# --- przekroje ------------------------------------------------------------------------------

def rect_z(z: float, x0: float, x1: float, y0: float, y1: float, c: float = 0.0) -> list:
	"""Prostokąt ze ściętymi narożnikami (c) w płaszczyźnie XY na wysokości z."""
	c = min(c, (x1 - x0) * 0.45, (y1 - y0) * 0.45)
	if c <= 0.0:
		return [Vector((x0, y0, z)), Vector((x1, y0, z)), Vector((x1, y1, z)), Vector((x0, y1, z))]
	return [Vector(p) for p in ((x0 + c, y0, z), (x1 - c, y0, z), (x1, y0 + c, z), (x1, y1 - c, z),
			(x1 - c, y1, z), (x0 + c, y1, z), (x0, y1 - c, z), (x0, y0 + c, z))]


def rect_y(y: float, x0: float, x1: float, z0: float, z1: float, c: float = 0.0) -> list:
	"""Prostokąt ze ściętymi narożnikami w płaszczyźnie XZ (przekrój wzdłuż Y)."""
	return [Vector((p.x, y, p.y)) for p in rect_z(0.0, x0, x1, z0, z1, c)]


def rect_x(x: float, y0: float, y1: float, z0: float, z1: float, c: float = 0.0) -> list:
	"""Prostokąt ze ściętymi narożnikami w płaszczyźnie YZ (przekrój wzdłuż X)."""
	return [Vector((x, p.x, p.y)) for p in rect_z(0.0, y0, y1, z0, z1, c)]


def pts(*p) -> list:
	return [Vector(v) for v in p]


def mirror_x(points: list) -> list:
	return [Vector((-p.x, p.y, p.z)) for p in points]


# --- bryły (bmesh) --------------------------------------------------------------------------

def bm_hull(*sections: list) -> bmesh.types.BMesh:
	"""Otoczka wypukła punktów (kilka przekrojów = fasetowana, zwężana bryła); płaskie trójkąty łączone."""
	bm = bmesh.new()
	for sec in sections:
		for p in sec:
			bm.verts.new(p)
	ret = bmesh.ops.convex_hull(bm, input=bm.verts[:], use_existing_faces=False)
	junk = list({v for v in ret["geom_interior"] + ret["geom_unused"] if isinstance(v, bmesh.types.BMVert)})
	if junk:
		bmesh.ops.delete(bm, geom=junk, context="VERTS")
	bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.0), verts=bm.verts[:], edges=bm.edges[:])
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_cyl(center: tuple, axis: str, r: float, length: float, segs: int = 12, r2: float = -1.0) -> bmesh.types.BMesh:
	"""Walec (albo stożek ścięty, r2) wzdłuż osi 'x' / 'y' / 'z'."""
	r2 = r if r2 < 0.0 else r2
	bm = bmesh.new()
	rings = []
	for t, rr in ((-length / 2, r), (length / 2, r2)):
		ring = []
		for i in range(segs):
			a = 2.0 * math.pi * (i + 0.5) / segs
			u, v = rr * math.cos(a), rr * math.sin(a)
			p = {"x": (t, u, v), "y": (u, t, v), "z": (u, v, t)}[axis]
			ring.append(bm.verts.new((center[0] + p[0], center[1] + p[1], center[2] + p[2])))
		rings.append(ring)
	for i in range(segs):
		j = (i + 1) % segs
		bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
	bm.faces.new(rings[0])
	bm.faces.new(list(reversed(rings[1])))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_box(center: tuple, size: tuple, c: float = 0.0) -> bmesh.types.BMesh:
	x, y, z = center
	sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
	return bm_hull(rect_z(z - sz, x - sx, x + sx, y - sy, y + sy, c), rect_z(z + sz, x - sx, x + sx, y - sy, y + sy, c))


# --- obiekty --------------------------------------------------------------------------------

def piece(bm: bmesh.types.BMesh, mat: str, bevel: float = 0.006, angle: float = 32.0) -> bpy.types.Object:
	"""Kawałek z fazkami (jedna fazka = mało trójkątów) i ważonymi normalnymi."""
	o = kit.to_object(bm, "piece", MAT[mat])
	kit.finish(o, bevel, segments=1, angle=angle)
	return o


def joint(center: tuple, axis: str, r: float, length: float, ring: bool = True, sides: tuple = (1, -1),
		segs: int = 10) -> list:
	"""Staw: ciemny walec, na końcach szare tarcze z cyjanowym pierścieniem (koncepty E1/E2)."""
	out = [piece(bm_cyl(center, axis, r, length, segs), "dark", 0.0)]
	if not ring:
		return out
	k = {"x": 0, "y": 1, "z": 2}[axis]
	for s in sides:
		c = list(center)
		c[k] += s * (length / 2 + 0.004)
		out.append(piece(bm_cyl(tuple(c), axis, r * 0.82, 0.008, segs), "glow", 0.0))
		c[k] += s * 0.004
		out.append(piece(bm_cyl(tuple(c), axis, r * 0.58, 0.008, segs), "metal", 0.0))
	return out


def flip(bm: bmesh.types.BMesh, s: float) -> bmesh.types.BMesh:
	"""Lewa strona = lustro prawej (x -> -x); bryły opisuje się dla prawej strony."""
	if s < 0:
		bmesh.ops.scale(bm, vec=(-1.0, 1.0, 1.0), verts=bm.verts[:])
		bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
	return bm


def side_piece(bm: bmesh.types.BMesh, mat: str, s: float, bevel: float = 0.006) -> bpy.types.Object:
	return piece(flip(bm, s), mat, bevel)


def side_joint(center: tuple, axis: str, r: float, length: float, s: float, sides: tuple = (1, -1),
		ring: bool = True) -> list:
	"""Staw opisany dla prawej strony (center.x > 0), odbity na lewą przy s = -1."""
	c = (center[0] * s, center[1], center[2])
	return joint(c, axis, r, length, ring, tuple(x * s for x in sides) if axis == "x" else sides)


def segment(name: str, pieces: list, pivot: tuple, parent: bpy.types.Object = None) -> bpy.types.Object:
	"""Łączy kawałki (układ wroga) w jeden obiekt z originem w stawie `pivot`; dziecko `parent`."""
	o = kit.merge(pieces, name)
	o.data.auto_smooth_angle = math.radians(32)
	pv = Vector(pivot)
	o.data.transform(Matrix.Translation(-pv))
	if parent is not None:
		o.parent = parent
		o.location = pv - Vector(parent["pivot"])
	else:
		o.location = pv
	o["pivot"] = tuple(pv)
	return o


def marker(name: str, pos: tuple, parent: bpy.types.Object) -> bpy.types.Object:
	e = bpy.data.objects.new(name, None)
	e.empty_display_size = 0.03
	bpy.context.scene.collection.objects.link(e)
	e.parent = parent
	e.location = Vector(pos) - Vector(parent["pivot"])
	return e


def tri_count(objs: list) -> int:
	return sum(len(p.vertices) - 2 for o in objs if o.type == "MESH" for p in o.data.polygons)


# --- podgląd i eksport ----------------------------------------------------------------------

def render(out_dir: str, prefix: str, center: tuple, dist: float, views: list) -> None:
	"""views = [(nazwa, azymut°, elewacja°)]; azymut 0 = z przodu (+Y)."""
	os.makedirs(out_dir, exist_ok=True)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_EEVEE"
	sc.eevee.taa_render_samples = 16
	sc.view_settings.view_transform = "Filmic"
	sc.view_settings.look = "Medium High Contrast"
	world = bpy.data.worlds.new("w")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.38, 0.42, 1.0)
	world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
	sc.world = world
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	sun.data.energy = 3.0
	sun.rotation_euler = (math.radians(45), math.radians(15), math.radians(35))
	sc.collection.objects.link(sun)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	sc.collection.objects.link(cam)
	sc.camera = cam
	sc.render.resolution_x, sc.render.resolution_y = 1000, 1000
	cam.data.angle = math.radians(30)
	c = Vector(center)
	for name, az, el in views:
		a, e = math.radians(az), math.radians(el)
		d = Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e)))
		cam.location = c + d * dist
		cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
		sc.render.filepath = os.path.join(out_dir, f"{prefix}_{name}.png")
		bpy.ops.render.render(write_still=True)
	for o in (sun, cam):
		bpy.data.objects.remove(o, do_unlink=True)


def export(out: str, objs: list) -> None:
	os.makedirs(os.path.dirname(out), exist_ok=True)
	keep = set()
	for o in objs:
		keep.update(kit.collect(o))
	for o in bpy.data.objects:
		o.select_set(o in keep)
	bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
		export_yup=True, export_cameras=False, export_lights=False, export_extras=False)
	for o in sorted(keep, key=lambda o: o.name):
		if o.type == "MESH":
			print(f"  {o.name:14s} tris={tri_count([o])}")
	print(f"EXPORTED {out} tris={tri_count(list(keep))}")

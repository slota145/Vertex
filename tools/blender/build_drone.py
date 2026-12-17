"""Buduje drona bojowego (koncepty E3 / E3b) -> assets/models/enemies/drone.glb.

    xvfb-run -a blender -b -P tools/blender/build_drone.py -- [--out plik.glb]

Układ Blendera: przód = +Y, góra = +Z, metry, początek = środek drona (w Godocie -Z = przód).
Węzły najwyższego poziomu nazywają się jak części w `scripts/enemies/drone_enemy.gd`:
  core      kadłub, ramiona, płozy (nie odpada)
  sensor    kamera z przodu (krytyk)
  gun       działko pod kadłubem + pusty `muzzle`
  rotor_0..3  osłony wirników (0 = przód-lewy, 1 = przód-prawy, 2 = tył-lewy, 3 = tył-prawy)
    rotor_N_blades  łopaty + dysk rozmycia, origin w osi wirnika (Godot kręci go wokół Y)
Materiały: body (pancerz, błysk trafienia), dark (grafit), glow (oko / paski), blur (dysk łopat).

Pomocnicze bryły (loft superelipsy, belki, pierścienie) są też używane przez build_turret.py.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_OUT = os.path.join(ROOT, "assets/models/enemies/drone.glb")

ROTORS = [(-0.55, 0.55), (0.55, 0.55), (-0.55, -0.55), (0.55, -0.55)]
ROTOR_Z = 0.06
DUCT_R = 0.25

MAT = {}


# --- materiały -----------------------------------------------------------------------------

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


def setup_materials() -> None:
	MAT["body"] = make_mat("body", "d6d9de", 0.1, 0.45)
	MAT["dark"] = make_mat("dark", "3a3e45", 0.3, 0.5)
	MAT["glow"] = make_mat("glow", "33e6ff", 0.0, 0.4, emit=4.0)
	MAT["blur"] = make_mat("blur", "9aa3ad", 0.0, 0.6, alpha=0.2)


def reset_scene() -> None:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	for m in list(bpy.data.meshes):
		bpy.data.meshes.remove(m)
	for m in list(bpy.data.materials):
		bpy.data.materials.remove(m)
	MAT.clear()


# --- bryły (bmesh) -------------------------------------------------------------------------

def _se(t: float, e: float) -> tuple:
	c, s = math.cos(t), math.sin(t)
	return (math.copysign(abs(c) ** (2.0 / e), c), math.copysign(abs(s) ** (2.0 / e), s))


def bm_loft(secs: list, n: int = 20, e: float = 2.6, t0: float = None, t1: float = None,
		thick: float = 0.02, grow: float = 0.0, phase: float = 0.0) -> bmesh.types.BMesh:
	"""Loft przekrojów-superelips wzdłuż Y. secs = [(y, pół_szer, pół_wys, z_środka)].
	Bez t0/t1 = zamknięta bryła. Z zakresem kątów [t0, t1] (radiany, 0 = +X, pi/2 = góra) = płyta
	pancerza o grubości `thick`, odsunięta o `grow` na zewnątrz."""
	bm = bmesh.new()
	partial = t0 is not None
	if partial:
		ts = [t0 + (t1 - t0) * i / (n - 1) for i in range(n)]
	else:
		ts = [phase + 2.0 * math.pi * i / n for i in range(n)]

	def ring(sec: tuple, off: float) -> list:
		y, hw, hh, zc = sec
		out = []
		for t in ts:
			ux, uz = _se(t, e)
			out.append(bm.verts.new((ux * (hw + off), y, zc + uz * (hh + off))))
		return out

	outer = [ring(s, grow) for s in secs]
	if not partial:
		for a, b in zip(outer, outer[1:]):
			for i in range(n):
				j = (i + 1) % n
				bm.faces.new((a[i], a[j], b[j], b[i]))
		bm.faces.new(outer[0])
		bm.faces.new(list(reversed(outer[-1])))
	else:
		inner = [ring(s, grow - thick) for s in secs]
		m = len(ts)
		for k in range(len(secs) - 1):
			a, b, ai, bi = outer[k], outer[k + 1], inner[k], inner[k + 1]
			for i in range(m - 1):
				bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
				bm.faces.new((ai[i + 1], ai[i], bi[i], bi[i + 1]))
			bm.faces.new((a[0], b[0], bi[0], ai[0]))
			bm.faces.new((b[-1], a[-1], ai[-1], bi[-1]))
		for k, rev in ((0, False), (len(secs) - 1, True)):
			o, i_ = outer[k], inner[k]
			for i in range(m - 1):
				f = (o[i], i_[i], i_[i + 1], o[i + 1])
				bm.faces.new(tuple(reversed(f)) if rev else f)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_lathe_z(profile: list, segs: int, center: tuple = (0.0, 0.0), phase: float = 0.5) -> bmesh.types.BMesh:
	"""Bryła obrotowa wokół osi Z. profile = [(z, r)]; r = 0 na końcu = szpic (wachlarz trójkątów)."""
	bm = bmesh.new()
	rings = []
	cx, cy = center
	for z, r in profile:
		if r <= 0.0:
			rings.append(bm.verts.new((cx, cy, z)))
			continue
		rings.append([bm.verts.new((cx + r * math.cos(2 * math.pi * (i + phase) / segs),
			cy + r * math.sin(2 * math.pi * (i + phase) / segs), z)) for i in range(segs)])
	for a, b in zip(rings, rings[1:]):
		if isinstance(a, list) and isinstance(b, list):
			for i in range(segs):
				j = (i + 1) % segs
				bm.faces.new((a[i], a[j], b[j], b[i]))
		elif isinstance(a, list):
			for i in range(segs):
				bm.faces.new((a[i], a[(i + 1) % segs], b))
		elif isinstance(b, list):
			for i in range(segs):
				bm.faces.new((a, b[(i + 1) % segs], b[i]))
	if isinstance(rings[0], list):
		bm.faces.new(rings[0])
	if isinstance(rings[-1], list) and len(rings) > 1:
		bm.faces.new(list(reversed(rings[-1])))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_tube_z(profile: list, segs: int, center: tuple = (0.0, 0.0), mats: list = None) -> bmesh.types.BMesh:
	"""Pierścień wokół osi Z: profile = zamknięty obrys [(r, z)] przekroju (np. prostokąt z fazkami).
	mats = indeks materiału dla każdego boku obrysu (bok k = od punktu k do k + 1)."""
	bm = bmesh.new()
	cx, cy = center
	rings = []
	for i in range(segs):
		a = 2 * math.pi * (i + 0.5) / segs
		rings.append([bm.verts.new((cx + r * math.cos(a), cy + r * math.sin(a), z)) for r, z in profile])
	m = len(profile)
	for i in range(segs):
		a, b = rings[i], rings[(i + 1) % segs]
		for k in range(m):
			l = (k + 1) % m
			f = bm.faces.new((a[k], a[l], b[l], b[k]))
			if mats:
				f.material_index = mats[k]
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_box(center: tuple, size: tuple) -> bmesh.types.BMesh:
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1.0)
	bmesh.ops.scale(bm, vec=size, verts=bm.verts[:])
	bmesh.ops.translate(bm, vec=center, verts=bm.verts[:])
	return bm


def bm_prism_x(outline_yz: list, x0: float, x1: float) -> bmesh.types.BMesh:
	"""Graniastosłup: wielokąt w płaszczyźnie YZ wyciągnięty od x0 do x1."""
	bm = bmesh.new()
	a = [bm.verts.new((x0, y, z)) for y, z in outline_yz]
	b = [bm.verts.new((x1, y, z)) for y, z in outline_yz]
	n = len(outline_yz)
	bm.faces.new(a)
	bm.faces.new(list(reversed(b)))
	for i in range(n):
		j = (i + 1) % n
		bm.faces.new((a[i], a[j], b[j], b[i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_prism_y(outline_xz: list, y0: float, y1: float) -> bmesh.types.BMesh:
	"""Graniastosłup: wielokąt w płaszczyźnie XZ wyciągnięty od y0 do y1."""
	bm = bmesh.new()
	a = [bm.verts.new((x, y0, z)) for x, z in outline_xz]
	b = [bm.verts.new((x, y1, z)) for x, z in outline_xz]
	n = len(outline_xz)
	bm.faces.new(a)
	bm.faces.new(list(reversed(b)))
	for i in range(n):
		j = (i + 1) % n
		bm.faces.new((a[i], a[j], b[j], b[i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def bm_cyl(p0: tuple, p1: tuple, r: float, segs: int = 8, r1: float = None) -> bmesh.types.BMesh:
	"""Walec (albo stożek ścięty) od p0 do p1."""
	a, b = Vector(p0), Vector(p1)
	d = b - a
	bm = bm_lathe_z([(0.0, r), (d.length, r if r1 is None else r1)], segs)
	rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
	bmesh.ops.transform(bm, matrix=Matrix.Translation(a) @ rot, verts=bm.verts[:])
	return bm


def bm_beam(p0: tuple, p1: tuple, w: float, h: float, up: tuple = (0, 0, 1)) -> bmesh.types.BMesh:
	"""Prostopadłościan od p0 do p1 (szerokość w, wysokość h względem `up`)."""
	a, b = Vector(p0), Vector(p1)
	d = (b - a)
	y = d.normalized()
	x = y.cross(Vector(up)).normalized()
	z = x.cross(y)
	bm = bm_box((0, 0, 0), (w, d.length, h))
	m = Matrix((x, y, z)).transposed().to_4x4()
	m.translation = (a + b) * 0.5
	bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
	return bm


def xform(bm: bmesh.types.BMesh, m: Matrix) -> bmesh.types.BMesh:
	bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
	return bm


def join(bms: list) -> bmesh.types.BMesh:
	out = bmesh.new()
	for b in bms:
		me = bpy.data.meshes.new("tmp")
		b.to_mesh(me)
		b.free()
		out.from_mesh(me)
		bpy.data.meshes.remove(me)
	return out


# --- obiekty -------------------------------------------------------------------------------

def to_object(bm: bmesh.types.BMesh, name: str, mat: str, bevel: float = 0.0, segments: int = 1,
		angle: float = 35.0, parent: bpy.types.Object = None) -> bpy.types.Object:
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	for m in ([mat] if isinstance(mat, str) else mat):
		me.materials.append(MAT[m])
	me.use_auto_smooth = True
	me.auto_smooth_angle = math.radians(angle)
	for p in me.polygons:
		p.use_smooth = True
	obj = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(obj)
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
	if parent is not None:
		obj.parent = parent
	return obj


def bake(obj: bpy.types.Object) -> None:
	if not obj.modifiers:
		return
	dg = bpy.context.evaluated_depsgraph_get()
	me = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
	old = obj.data
	obj.modifiers.clear()
	obj.data = me
	bpy.data.meshes.remove(old)


def merge(objs: list, name: str, origin: tuple = (0.0, 0.0, 0.0)) -> bpy.types.Object:
	"""Scala kawałki w jedną siatkę z wieloma materiałami (jeden węzeł na część w Godocie)."""
	for o in objs:
		bake(o)
		if os.environ.get("MODEL_DEBUG"):
			print(f"    {name}/{o.name:14s} tris={sum(len(p.vertices) - 2 for p in o.data.polygons)}")
	bm = bmesh.new()
	mats = []
	for o in objs:
		me = o.data.copy()
		me.transform(Matrix.Translation(-Vector(origin)) @ o.matrix_world)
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
	obj.location = origin
	bpy.context.scene.collection.objects.link(obj)
	return obj


def empty(name: str, loc: tuple, parent: bpy.types.Object = None) -> bpy.types.Object:
	e = bpy.data.objects.new(name, None)
	e.empty_display_size = 0.03
	bpy.context.scene.collection.objects.link(e)
	if parent is not None:
		e.parent = parent
		e.location = Vector(loc) - parent.location
	else:
		e.location = loc
	return e


def surface_strip(secs: list, y: float, t: float, length: float, width: float, e: float = 2.6,
		lift: float = 0.004, along_y: bool = True) -> bmesh.types.BMesh:
	"""Cienki pasek (np. świecący) leżący na powierzchni loftu w punkcie (y, kąt t)."""
	# interpolacja przekroju
	for a, b in zip(secs, secs[1:]):
		if a[0] <= y <= b[0]:
			k = (y - a[0]) / (b[0] - a[0]) if b[0] != a[0] else 0.0
			hw = a[1] + (b[1] - a[1]) * k
			hh = a[2] + (b[2] - a[2]) * k
			zc = a[3] + (b[3] - a[3]) * k
			break
	ux, uz = _se(t, e)
	p = Vector((ux * hw, y, zc + uz * hh))
	# normalna: gradient superelipsy
	c, s = math.cos(t), math.sin(t)
	nx = abs(c) ** (2.0 - 2.0 / e) * math.copysign(1.0, c) / hw if abs(c) > 1e-6 else 0.0
	nz = abs(s) ** (2.0 - 2.0 / e) * math.copysign(1.0, s) / hh if abs(s) > 1e-6 else 0.0
	n = Vector((nx, 0.0, nz)).normalized()
	ydir = Vector((0, 1, 0)) if along_y else n.cross(Vector((0, 1, 0))).normalized()
	xdir = ydir.cross(n).normalized()
	bm = bm_box((0, 0, 0), (width, length, 0.008))
	m = Matrix((xdir, ydir, n)).transposed().to_4x4()
	m.translation = p + n * lift
	return xform(bm, m)


def tri_count(objs: list) -> int:
	dg = bpy.context.evaluated_depsgraph_get()
	total = 0
	for o in objs:
		if o.type != "MESH":
			continue
		me = o.evaluated_get(dg).data
		total += sum(len(p.vertices) - 2 for p in me.polygons)
	return total


def export(objs: list, out: str) -> None:
	os.makedirs(os.path.dirname(out), exist_ok=True)
	for o in bpy.data.objects:
		o.select_set(o in objs)
	bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
		export_yup=True, export_cameras=False, export_lights=False)
	print(f"EXPORTED {out} tris~{tri_count(objs)}")
	for o in objs:
		if o.type == "MESH" and o.parent is None:
			print(f"  {o.name:16s} tris={tri_count([o] + list(o.children_recursive))}")


# --- dron ----------------------------------------------------------------------------------

# Kadłub: (y, pół_szer, pół_wys, z_środka)
HULL = [
	(-0.43, 0.07, 0.06, 0.04),
	(-0.40, 0.14, 0.12, 0.03),
	(-0.33, 0.20, 0.16, 0.02),
	(-0.20, 0.24, 0.185, 0.01),
	(0.00, 0.25, 0.19, 0.0),
	(0.16, 0.24, 0.18, -0.005),
	(0.26, 0.20, 0.15, -0.015),
	(0.31, 0.15, 0.12, -0.02),
]


def hull_slice(y0: float, y1: float, steps: int = 3) -> list:
	"""Przekroje kadłuba między y0 i y1 (interpolowane)."""
	out = []
	for i in range(steps + 1):
		y = y0 + (y1 - y0) * i / steps
		for a, b in zip(HULL, HULL[1:]):
			if a[0] <= y <= b[0] + 1e-9:
				k = (y - a[0]) / (b[0] - a[0])
				out.append((y, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k))
				break
	return out


def build_core() -> bpy.types.Object:
	parts = []
	d = math.radians
	# wewnętrzny kadłub (grafit) — widać go w szczelinach między płytami
	inner = [(y, hw * 0.96, hh * 0.96, zc) for y, hw, hh, zc in HULL]
	parts.append(to_object(bm_loft(inner, 14), "hull", "dark"))
	# płyty pancerza grzbietu: nos, środek, ogon (z przerwami)
	for y0, y1, a0, a1 in ((0.12, 0.30, 24, 156), (-0.12, 0.105, 18, 162), (-0.41, -0.135, 22, 158)):
		parts.append(to_object(bm_loft(hull_slice(y0, y1, 3), 10, t0=d(a0), t1=d(a1), thick=0.025, grow=0.012),
			"plate", "body", bevel=0.006))
	# boczne „policzki” z gniazdami ramion
	for side in (1, -1):
		a0, a1 = (d(-38), d(12)) if side > 0 else (d(168), d(218))
		parts.append(to_object(bm_loft(hull_slice(-0.36, 0.20, 4), 6, t0=a0, t1=a1, thick=0.03, grow=0.03),
			"cheek", "body", bevel=0.006))
	# brzuch
	parts.append(to_object(bm_loft(hull_slice(-0.37, 0.24, 4), 8, t0=d(222), t1=d(318), thick=0.02, grow=0.012),
		"belly", "body", bevel=0.005))
	# świecące paski: na nosie, na policzkach, pod spodem (dron widać z ulicy)
	glow = []
	for t in (d(40), d(140)):
		glow.append(surface_strip(HULL, 0.20, t, 0.07, 0.016, lift=0.036))
	for t in (d(-12), d(192)):
		glow.append(surface_strip(HULL, 0.06, t, 0.09, 0.016, lift=0.062))
		glow.append(surface_strip(HULL, -0.12, t, 0.06, 0.016, lift=0.062))
	glow.append(surface_strip(HULL, 0.02, d(270), 0.2, 0.03, lift=0.034))
	glow.append(surface_strip(HULL, -0.25, d(90), 0.05, 0.02, lift=0.04, along_y=False))
	parts.append(to_object(join(glow), "glow", "glow"))
	# tylna dysza: grafitowy kołnierz ze świecącym wylotem
	nozzle = bm_lathe_z([(0.0, 0.075), (0.05, 0.06), (0.05, 0.0)], 8)
	xform(nozzle, Matrix.Translation((0, -0.4, 0.03)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
	parts.append(to_object(nozzle, "nozzle", "dark"))
	vent = bm_lathe_z([(0.0, 0.035), (0.004, 0.0)], 8)
	xform(vent, Matrix.Translation((0, -0.449, 0.03)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
	parts.append(to_object(vent, "vent", "glow"))
	# gniazdo kamery (grafitowy kołnierz z przodu)
	ring = bm_tube_z([(0.085, 0.0), (0.125, 0.0), (0.125, 0.05), (0.085, 0.05)], 8)
	xform(ring, Matrix.Translation((0, 0.27, -0.02)) @ Matrix.Rotation(-math.pi / 2, 4, "X")
		@ Matrix.Rotation(math.pi / 8, 4, "Z"))
	parts.append(to_object(ring, "socket", "dark"))
	# ramiona: od policzków do osłon wirników, z przegubem przy kadłubie
	arms = []
	joints = []
	for rx, ry in ROTORS:
		sx, sy = math.copysign(1, rx), math.copysign(1, ry)
		start = Vector((sx * 0.25, sy * 0.10, 0.02))
		end = Vector((rx, ry, ROTOR_Z)) - Vector((sx, sy, 0)).normalized() * (DUCT_R + 0.02)
		arms.append(bm_beam(start, end, 0.075, 0.055))
		joints.append(bm_cyl(start - Vector((sx * 0.01, 0, 0)), start + Vector((sx * 0.06, 0, 0)), 0.048, 8))
		mid = start.lerp(end, 0.55)
		glow_strip = bm_beam(mid - (end - start).normalized() * 0.05, mid + (end - start).normalized() * 0.05,
			0.018, 0.008)
		xform(glow_strip, Matrix.Translation((0, 0, 0.031)))
		parts.append(to_object(glow_strip, "arm_glow", "glow"))
	parts.append(to_object(join(arms), "arms", "body", bevel=0.008))
	parts.append(to_object(join(joints), "joints", "dark"))
	# płozy: 4 nogi i 2 płozy z zagiętymi końcami
	skid = []
	for sx in (1, -1):
		rail = [(sx * 0.27, -0.30, -0.36), (sx * 0.28, -0.24, -0.40), (sx * 0.28, 0.22, -0.40), (sx * 0.27, 0.30, -0.36)]
		for a, b in zip(rail, rail[1:]):
			skid.append(bm_cyl(a, b, 0.016, 6))
		for sy in (1, -1):
			top = (sx * 0.15, sy * 0.13, -0.11)
			knee = (sx * 0.24, sy * 0.15, -0.24)
			foot = (sx * 0.28, sy * 0.16, -0.40)
			skid.append(bm_cyl(top, knee, 0.02, 6))
			skid.append(bm_cyl(knee, foot, 0.017, 6))
	parts.append(to_object(join(skid), "skids", "dark"))
	# mocowanie działka
	parts.append(to_object(bm_box((0, 0.06, -0.175), (0.07, 0.09, 0.05)), "gun_mount", "dark", bevel=0.006))
	return merge(parts, "core")


def build_sensor() -> bpy.types.Object:
	parts = []
	rot = Matrix.Translation((0, 0, -0.02)) @ Matrix.Rotation(-math.pi / 2, 4, "X")
	# obudowa: ośmiokąt (fazowany kwadrat), zwęża się ku przodowi
	shell = bm_lathe_z([(0.29, 0.10), (0.40, 0.125), (0.44, 0.112)], 8, phase=0.5)
	parts.append(to_object(xform(shell, rot), "s_shell", "body", bevel=0.008))
	bezel = bm_tube_z([(0.058, 0.437), (0.098, 0.437), (0.092, 0.452), (0.064, 0.452)], 12)
	parts.append(to_object(xform(bezel, rot), "s_bezel", "dark"))
	lens = bm_lathe_z([(0.43, 0.06), (0.445, 0.058), (0.455, 0.04), (0.46, 0.0)], 12)
	parts.append(to_object(xform(lens, rot), "s_lens", "glow"))
	# boczne paski
	side = []
	for sx in (1, -1):
		side.append(bm_box((sx * 0.112, 0.37, 0.0), (0.008, 0.06, 0.014)))
	parts.append(to_object(join(side), "s_glow", "glow"))
	return merge(parts, "sensor")


def build_gun() -> bpy.types.Object:
	parts = []
	z = -0.255
	# korpus działka (jasny), z grafitową puszką zasilania pod spodem
	parts.append(to_object(bm_prism_x([(-0.17, -0.30), (0.08, -0.30), (0.12, -0.27), (0.12, -0.205), (-0.13, -0.205),
		(-0.17, -0.235)], -0.06, 0.06), "g_body", "body", bevel=0.008))
	parts.append(to_object(bm_cyl((0, -0.16, -0.315), (0, 0.04, -0.315), 0.04, 10), "g_can", "dark"))
	parts.append(to_object(bm_box((0.061, -0.02, -0.24), (0.006, 0.12, 0.014)), "g_glow", "glow"))
	# obrotowa wiązka luf z pierścieniami chłodzenia
	parts.append(to_object(bm_cyl((0, 0.12, z), (0, 0.17, z), 0.045, 10), "g_collar", "dark"))
	for i in range(4):
		a = math.pi / 4 + i * math.pi / 2
		ox, oz = 0.022 * math.cos(a), 0.022 * math.sin(a)
		parts.append(to_object(bm_cyl((ox, 0.16, z + oz), (ox, 0.40, z + oz), 0.011, 6), "g_tube", "dark"))
	for y in (0.22, 0.30, 0.38):
		parts.append(to_object(bm_cyl((0, y, z), (0, y + 0.025, z), 0.04, 10), "g_ring", "dark"))
	gun = merge(parts, "gun")
	empty("muzzle", (0.0, 0.42, z), gun)
	return gun


def build_rotor(i: int) -> list:
	rx, ry = ROTORS[i]
	c = (rx, ry)
	parts = []
	# osłona: pierścień z fazowanymi krawędziami, wewnątrz grafitowa wykładzina
	duct = bm_tube_z([(DUCT_R - 0.032, ROTOR_Z - 0.045), (DUCT_R - 0.008, ROTOR_Z - 0.05), (DUCT_R, ROTOR_Z - 0.03),
		(DUCT_R, ROTOR_Z + 0.03), (DUCT_R - 0.01, ROTOR_Z + 0.048), (DUCT_R - 0.032, ROTOR_Z + 0.048)], 18, c,
		[0, 0, 0, 0, 0, 1])
	parts.append(to_object(duct, "duct", ["body", "dark"]))
	# piasta z silnikiem i 3 wspornikami do osłony
	hub = bm_lathe_z([(ROTOR_Z - 0.05, 0.0), (ROTOR_Z - 0.05, 0.03), (ROTOR_Z - 0.03, 0.045), (ROTOR_Z + 0.0, 0.045),
		(ROTOR_Z + 0.0, 0.0)], 10, c)
	parts.append(to_object(hub, "hub", "dark"))
	struts = []
	for k in range(3):
		a = math.pi / 2 + k * 2 * math.pi / 3
		d = Vector((math.cos(a), math.sin(a), 0))
		p0 = Vector((rx, ry, ROTOR_Z - 0.03)) + d * 0.04
		p1 = Vector((rx, ry, ROTOR_Z - 0.03)) + d * (DUCT_R - 0.03)
		struts.append(bm_beam(p0, p1, 0.016, 0.02))
	parts.append(to_object(join(struts), "struts", "dark"))
	# łącznik z ramieniem (odpada razem z wirnikiem) z cyjanowym paskiem
	sx, sy = math.copysign(1, rx), math.copysign(1, ry)
	inward = -Vector((sx, sy, 0)).normalized()
	base = Vector((rx, ry, ROTOR_Z)) + inward * (DUCT_R - 0.01)
	parts.append(to_object(bm_beam(base, base + inward * 0.07, 0.09, 0.07), "clamp", "body", bevel=0.008))
	parts.append(to_object(bm_beam(base + inward * 0.015 + Vector((0, 0, 0.036)),
		base + inward * 0.055 + Vector((0, 0, 0.036)), 0.04, 0.006), "clamp_glow", "glow"))
	rotor = merge(parts, f"rotor_{i}")
	# łopaty: origin w osi wirnika (Godot obraca węzeł wokół własnej osi Y = Z Blendera)
	pivot = Vector((rx, ry, ROTOR_Z + 0.012))
	blades = []
	for k in range(4):
		a = k * math.pi / 2
		b = bm_box((0, 0.11, 0), (0.042, 0.17, 0.006))
		xform(b, Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.radians(18), 4, "Y"))
		blades.append(b)
	cap = bm_lathe_z([(-0.006, 0.034), (0.014, 0.028), (0.028, 0.0)], 8)
	blade_obj = merge([to_object(join(blades), "bl", "dark"), to_object(cap, "cap", "body")], f"rotor_{i}_blades")
	disc = bmesh.new()
	disc.faces.new([disc.verts.new(((DUCT_R - 0.04) * math.cos(k * math.pi / 10), (DUCT_R - 0.04)
		* math.sin(k * math.pi / 10), 0.0)) for k in range(20)])
	disc_obj = to_object(disc, f"rotor_{i}_disc", "blur")
	bake(disc_obj)
	blade_obj.data.materials.append(MAT["blur"])
	disc_me = disc_obj.data
	bm = bmesh.new()
	bm.from_mesh(blade_obj.data)
	tmp = disc_me.copy()
	for p in tmp.polygons:
		p.material_index = len(blade_obj.data.materials) - 1
	bm.from_mesh(tmp)
	bm.to_mesh(blade_obj.data)
	bm.free()
	bpy.data.meshes.remove(tmp)
	bpy.data.objects.remove(disc_obj, do_unlink=True)
	blade_obj.location = pivot
	blade_obj.parent = rotor
	blade_obj.matrix_parent_inverse = rotor.matrix_world.inverted()
	return [rotor, blade_obj]


def build() -> list:
	setup_materials()
	objs = [build_core(), build_sensor(), build_gun()]
	for o in list(objs):
		objs += list(o.children)
	for i in range(len(ROTORS)):
		objs += build_rotor(i)
	return objs


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	reset_scene()
	export(build(), out)


if __name__ == "__main__":
	main()

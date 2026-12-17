"""Builds the heavy mech (concepts E10/E10b/E10c) and its rocket from code.

    xvfb-run -a blender -b -P tools/blender/build_mech.py -- [--out file.glb] [--render dir]

Output: assets/models/enemies/mech.glb (+ assets/models/enemies/mech_rocket.glb).
Blender axes: front = +Y, up = +Z, metres, origin at the feet (glTF turns +Y into Godot -Z).
Every top-level object is named like the hit part in `scripts/enemies/mech_enemy.gd` and its mesh
sits in the mech's own space at rest pose. Animated pieces are child objects with the origin at the joint:
  leg_s (hip) -> shin_s (knee) -> foot_s (ankle), s = l / r
  arm_r (shoulder) -> barrels (spinning cluster), muzzle (empty)
  pod (hinge at the back of the pod) -> pod_lid (hinge at the top front edge), rocket_0..2 (empties)
  hull -> arm_l (left shoulder), pelvis (goes to the hips in Godot), plates, core, vent, sensor.
Materials: body* = part armour (hit flash, elite tint), dark* = graphite, glow* = enemy eye colour;
joint/recess keep their own colours; core_glow, vent_glow, pod_glow are driven from code.
The helpers here are reused by tools/blender/build_transmitter.py.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_OUT = os.path.join(ROOT, "assets/models/enemies/mech.glb")
ROCKET_OUT = os.path.join(ROOT, "assets/models/enemies/mech_rocket.glb")

MAT = {}


# --- materials ---------------------------------------------------------------------------------

def srgb(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def make_mat(name: str, hex_color: str, metal: float = 0.0, rough: float = 0.5, emit: float = 0.0,
		alpha: float = 1.0) -> bpy.types.Material:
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
	MAT["body"] = make_mat("body", "d4d7dc", 0.05, 0.45)
	MAT["dark"] = make_mat("dark", "3a3d44", 0.2, 0.5)
	MAT["joint"] = make_mat("joint", "5e636c", 0.35, 0.4)
	MAT["recess"] = make_mat("recess", "16181b", 0.1, 0.7)
	MAT["glow"] = make_mat("glow", "33e6ff", 0.0, 0.3, 4.0)
	MAT["core_glow"] = make_mat("core_glow", "40eaff", 0.0, 0.3, 6.0)
	MAT["vent_glow"] = make_mat("vent_glow", "ff7a26", 0.0, 0.4, 5.0)
	MAT["pod_glow"] = make_mat("pod_glow", "ff6a30", 0.0, 0.4, 3.0)


# --- primitives (each returns its own bmesh; Part.add merges them) -----------------------------

def _bevel(bm: bmesh.types.BMesh, width: float) -> None:
	if width <= 0.0:
		return
	bmesh.ops.bevel(bm, geom=bm.edges[:], offset=width, offset_type="OFFSET", segments=1, profile=0.5,
		affect="EDGES", clamp_overlap=True)


def cube(center: tuple, size: tuple, bevel: float = 0.02, top: tuple = (1.0, 1.0), top_shift: tuple = (0.0, 0.0),
		rot: tuple = (0.0, 0.0, 0.0)) -> bmesh.types.BMesh:
	"""Box; `top` scales the upper face in x/y (taper), `top_shift` moves it, `rot` = degrees XYZ about the centre."""
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1.0)
	for v in bm.verts:
		v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
		if v.co.z > 0.0:
			v.co.x = v.co.x * top[0] + top_shift[0]
			v.co.y = v.co.y * top[1] + top_shift[1]
	_bevel(bm, bevel)
	_place(bm, center, rot)
	return bm


def _place(bm: bmesh.types.BMesh, center: tuple, rot: tuple = (0.0, 0.0, 0.0)) -> None:
	m = Matrix.Translation(Vector(center))
	if any(r != 0.0 for r in rot):
		m = m @ (Matrix.Rotation(math.radians(rot[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot[1]), 4, "Y")
			@ Matrix.Rotation(math.radians(rot[0]), 4, "X"))
	bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])


def prism(outline: list, axis: str, a0: float, a1: float, bevel: float = 0.02) -> bmesh.types.BMesh:
	"""Polygon extruded along an axis. axis 'x': outline = [(y, z)], 'y': [(x, z)], 'z': [(x, y)]."""
	bm = bmesh.new()

	def co(p: tuple, a: float) -> tuple:
		if axis == "x":
			return (a, p[0], p[1])
		if axis == "y":
			return (p[0], a, p[1])
		return (p[0], p[1], a)

	ring0 = [bm.verts.new(co(p, a0)) for p in outline]
	ring1 = [bm.verts.new(co(p, a1)) for p in outline]
	n = len(outline)
	bm.faces.new(ring0)
	bm.faces.new(list(reversed(ring1)))
	for i in range(n):
		j = (i + 1) % n
		bm.faces.new((ring0[i], ring0[j], ring1[j], ring1[i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	_bevel(bm, bevel)
	return bm


def cyl(center: tuple, axis: str, r: float, length: float, segs: int = 12, bevel: float = 0.0,
		r2: float = None) -> bmesh.types.BMesh:
	"""Cylinder (or cone with r2) along an axis, centred at `center`."""
	bm = bmesh.new()
	bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r,
		radius2=r if r2 is None else r2, depth=length)
	_bevel(bm, bevel)
	rot = {"x": (0.0, 90.0, 0.0), "y": (90.0, 0.0, 0.0), "z": (0.0, 0.0, 0.0)}[axis]
	_place(bm, center, rot)
	return bm


def beam(p0: tuple, p1: tuple, w: float, d: float = None, bevel: float = 0.0) -> bmesh.types.BMesh:
	"""Box of cross-section w x d running from p0 to p1."""
	a, b = Vector(p0), Vector(p1)
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1.0)
	bmesh.ops.scale(bm, vec=(w, w if d is None else d, (b - a).length), verts=bm.verts[:])
	_bevel(bm, bevel)
	rot = (b - a).normalized().to_track_quat("Z", "Y").to_matrix().to_4x4()
	bmesh.ops.transform(bm, matrix=Matrix.Translation((a + b) * 0.5) @ rot, verts=bm.verts[:])
	return bm


def lathe(profile: list, segs: int, center: tuple = (0.0, 0.0, 0.0)) -> bmesh.types.BMesh:
	"""Surface of revolution about Z: profile = [(r, z)] (open, both sides rendered by thickness in profile)."""
	bm = bmesh.new()
	rings = []
	for r, z in profile:
		ring = []
		for i in range(segs):
			a = 2.0 * math.pi * i / segs
			ring.append(bm.verts.new((center[0] + r * math.cos(a), center[1] + r * math.sin(a), center[2] + z)))
		rings.append(ring)
	for a, b in zip(rings, rings[1:]):
		for i in range(segs):
			j = (i + 1) % segs
			bm.faces.new((a[i], a[j], b[j], b[i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def xform(bm: bmesh.types.BMesh, pivot: tuple, rot: tuple) -> bmesh.types.BMesh:
	"""Rotates a piece (degrees XYZ) about a pivot point."""
	p = Vector(pivot)
	m = (Matrix.Translation(p) @ Matrix.Rotation(math.radians(rot[2]), 4, "Z")
		@ Matrix.Rotation(math.radians(rot[1]), 4, "Y") @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
		@ Matrix.Translation(-p))
	bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
	return bm


def mirror_x(bm: bmesh.types.BMesh) -> bmesh.types.BMesh:
	bmesh.ops.scale(bm, vec=(-1.0, 1.0, 1.0), verts=bm.verts[:])
	bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
	return bm


# --- objects -----------------------------------------------------------------------------------

class Part:
	"""Collects pieces (bmesh + material) into one object with its origin at `pivot`."""

	def __init__(self, name: str, pivot: tuple = (0.0, 0.0, 0.0)) -> None:
		self.name = name
		self.pivot = Vector(pivot)
		self.bm = bmesh.new()
		self.mats = []

	def add(self, piece: bmesh.types.BMesh, mat: str) -> "Part":
		if mat not in self.mats:
			self.mats.append(mat)
		index = self.mats.index(mat)
		for f in piece.faces:
			f.material_index = index
		tmp = bpy.data.meshes.new("tmp")
		piece.to_mesh(tmp)
		piece.free()
		self.bm.from_mesh(tmp)
		bpy.data.meshes.remove(tmp)
		return self

	def make(self, parent: bpy.types.Object = None, smooth_angle: float = 35.0) -> bpy.types.Object:
		bmesh.ops.translate(self.bm, vec=-self.pivot, verts=self.bm.verts[:])
		me = bpy.data.meshes.new(self.name)
		self.bm.to_mesh(me)
		self.bm.free()
		for m in self.mats:
			me.materials.append(MAT[m])
		me.use_auto_smooth = True
		me.auto_smooth_angle = math.radians(smooth_angle)
		for p in me.polygons:
			p.use_smooth = True
		obj = bpy.data.objects.new(self.name, me)
		bpy.context.scene.collection.objects.link(obj)
		obj["pivot"] = list(self.pivot)
		set_parent(obj, parent, self.pivot)
		return obj


def set_parent(obj: bpy.types.Object, parent: bpy.types.Object, world_pos: Vector) -> None:
	if parent is None:
		obj.location = world_pos
		return
	obj.parent = parent
	obj.location = Vector(world_pos) - Vector(parent["pivot"])


def empty(name: str, pos: tuple, parent: bpy.types.Object) -> bpy.types.Object:
	e = bpy.data.objects.new(name, None)
	e.empty_display_size = 0.05
	bpy.context.scene.collection.objects.link(e)
	e["pivot"] = list(pos)
	set_parent(e, parent, Vector(pos))
	return e


def collect(obj: bpy.types.Object) -> list:
	out = [obj]
	for c in obj.children:
		out += collect(c)
	return out


def triangles(objs: list) -> int:
	return sum(len(p.vertices) - 2 for o in objs if o.type == "MESH" for p in o.data.polygons)


def export(objs: list, out: str) -> None:
	os.makedirs(os.path.dirname(out), exist_ok=True)
	for o in bpy.data.objects:
		o.select_set(o in objs)
	bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
		export_yup=True, export_cameras=False, export_lights=False, export_extras=False)
	print(f"EXPORTED {out} tris={triangles(objs)}")


def reset_scene() -> None:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	setup_materials()


# --- mech --------------------------------------------------------------------------------------

HIP = (0.5, 0.0, 1.45)
KNEE = (0.53, 0.07, 0.86)
ANKLE = (0.55, -0.02, 0.24)
SHOULDER_R = (0.88, -0.05, 2.55)
SHOULDER_L = (-0.88, -0.05, 2.55)
POD_HINGE = (-0.95, -0.38, 2.92)
POD_CENTER = (-0.95, 0.0, 3.15)


def joint(p: Part, center: tuple, r: float, length: float, side: float, ring: bool = True) -> None:
	"""Joint drum along X with a cyan ring on the outer side (side = +1 right, -1 left)."""
	p.add(cyl(center, "x", r, length, 14, 0.012), "dark")
	if ring:
		x = center[0] + side * (length * 0.5 + 0.008)
		p.add(cyl((x, center[1], center[2]), "x", r * 0.62, 0.02, 14), "glow")
		p.add(cyl((x + side * 0.006, center[1], center[2]), "x", r * 0.4, 0.02, 10), "joint")


def build_leg(s: float) -> bpy.types.Object:
	suffix = "r" if s > 0 else "l"
	hip = (s * HIP[0], HIP[1], HIP[2])
	knee = (s * KNEE[0], KNEE[1], KNEE[2])
	ankle = (s * ANKLE[0], ANKLE[1], ANKLE[2])

	thigh = Part("leg_" + suffix, hip)
	joint(thigh, hip, 0.17, 0.3, s)
	# Thigh armour: wide on top, narrowing toward the knee, front plate leaning forward.
	thigh.add(cube((hip[0] + s * 0.02, 0.05, 1.14), (0.38, 0.44, 0.5), 0.07, top=(1.05, 1.0), top_shift=(0.0, -0.03)),
		"body")
	thigh.add(cube((hip[0] + s * 0.02, 0.29, 1.12), (0.3, 0.06, 0.34), 0.02, top=(1.0, 1.0), top_shift=(0.0, -0.03)),
		"body")
	thigh.add(cube((hip[0] + s * 0.02, 0.325, 1.12), (0.05, 0.02, 0.22), 0.0), "dark")
	thigh.add(cube((hip[0] - s * 0.12, -0.12, 1.08), (0.14, 0.18, 0.46), 0.02), "dark")
	thigh.add(cube((hip[0] + s * 0.22, 0.02, 1.0), (0.04, 0.2, 0.12), 0.01), "recess")
	leg = thigh.make()

	shin = Part("shin_" + suffix, knee)
	joint(shin, knee, 0.14, 0.34, s)
	shin.add(cube((knee[0], 0.21, 0.88), (0.26, 0.1, 0.26), 0.035, top=(0.8, 0.7), rot=(-12.0, 0.0, 0.0)), "body")
	outline = [(0.15, 0.78), (0.18, 0.56), (0.12, 0.33), (-0.12, 0.3), (-0.21, 0.48), (-0.19, 0.72), (-0.07, 0.8)]
	shin.add(prism(outline, "x", knee[0] - 0.19, knee[0] + 0.19, 0.055), "body")
	shin.add(cube((knee[0], 0.17, 0.56), (0.2, 0.04, 0.3), 0.01), "dark")
	shin.add(cube((knee[0], 0.19, 0.6), (0.05, 0.02, 0.12), 0.0), "glow")
	shin.add(cube((knee[0] + s * 0.2, -0.02, 0.55), (0.03, 0.22, 0.26), 0.008), "dark")
	shin.add(cube((knee[0], -0.05, 0.3), (0.24, 0.2, 0.14), 0.02), "joint")
	leg_shin = shin.make(leg)

	foot = Part("foot_" + suffix, ankle)
	joint(foot, ankle, 0.11, 0.3, s)
	side = [(-0.3, 0.05), (0.42, 0.05), (0.47, 0.1), (0.32, 0.2), (0.06, 0.24), (-0.22, 0.22), (-0.31, 0.13)]
	foot.add(prism(side, "x", ankle[0] - 0.2, ankle[0] + 0.2, 0.045), "body")
	foot.add(cube((ankle[0], 0.07, 0.03), (0.46, 0.84, 0.06), 0.015), "dark")
	foot.add(cube((ankle[0], 0.43, 0.09), (0.36, 0.1, 0.08), 0.02, top=(1.0, 0.6)), "dark")
	foot.add(cube((ankle[0], -0.32, 0.09), (0.3, 0.06, 0.1), 0.015), "dark")
	foot.make(leg_shin)
	return leg


def build_pelvis() -> bpy.types.Object:
	p = Part("pelvis", (0.0, 0.0, 1.45))
	p.add(cube((0.0, -0.03, 1.48), (0.78, 0.44, 0.28), 0.04), "dark")
	p.add(cyl((0.0, 0.0, 1.66), "z", 0.24, 0.2, 14, 0.015), "joint")
	crotch = [(-0.24, 1.64), (0.24, 1.64), (0.2, 1.36), (0.09, 1.24), (-0.09, 1.24), (-0.2, 1.36)]
	p.add(prism(crotch, "y", 0.12, 0.27, 0.03), "body")
	p.add(cube((0.0, 0.275, 1.48), (0.16, 0.02, 0.05), 0.0), "glow")
	back = [(-0.22, 1.62), (0.22, 1.62), (0.16, 1.36), (-0.16, 1.36)]
	p.add(prism(back, "y", -0.32, -0.2, 0.025), "body")
	for s in (-1.0, 1.0):
		p.add(cube((s * 0.38, 0.0, 1.56), (0.12, 0.36, 0.2), 0.03), "body")
	return p.make()


def build_hull() -> bpy.types.Object:
	h = Part("hull", (0.0, 0.0, 1.75))
	# Back block (behind the chest cavity) + upper chest yoke under the head.
	h.add(cube((0.0, -0.32, 2.26), (1.02, 0.86, 1.0), 0.13, top=(1.22, 0.95)), "body")
	h.add(cube((0.0, 0.16, 2.74), (1.12, 0.84, 0.2), 0.07, top=(0.82, 0.78), top_shift=(0.0, -0.06)), "body")
	for s in (-1.0, 1.0):
		h.add(cube((s * 0.66, -0.36, 2.18), (0.04, 0.46, 0.42), 0.012), "dark")
		h.add(cube((s * 0.685, -0.08, 2.2), (0.02, 0.03, 0.3), 0.0), "glow")
		h.add(cube((s * 0.62, -0.5, 1.88), (0.2, 0.3, 0.2), 0.03), "dark")
	# Ribbed dark abdomen under the chest plate.
	for i in range(3):
		h.add(cube((0.0, 0.12, 1.66 + i * 0.1), (0.62 - i * 0.04 + 0.08, 0.56, 0.075), 0.02), "dark")
	for s in (-1.0, 1.0):
		h.add(cube((s * 0.28, 0.42, 1.76), (0.03, 0.04, 0.2), 0.0, rot=(0.0, s * 20.0, 0.0)), "glow")
	# Chest cavity behind the core (visible once the plates are gone).
	h.add(cube((0.0, 0.2, 2.2), (0.82, 0.12, 0.8), 0.02), "recess")
	for s in (-1.0, 1.0):
		h.add(cube((s * 0.4, 0.42, 2.2), (0.08, 0.42, 0.82), 0.02), "dark")
	h.add(cube((0.0, 0.42, 1.8), (0.8, 0.42, 0.08), 0.02), "dark")
	# Neck.
	h.add(cyl((0.0, 0.18, 2.86), "z", 0.14, 0.12, 12, 0.01), "joint")
	# Shoulder sockets, left shoulder pad, pod strut.
	for s in (-1.0, 1.0):
		h.add(cyl((s * 0.76, -0.05, 2.55), "x", 0.2, 0.12, 14, 0.015), "dark")
	h.add(cube((-1.06, -0.05, 2.7), (0.56, 0.7, 0.44), 0.1, top=(0.76, 0.8), top_shift=(0.05, 0.0)), "body")
	h.add(cube((-1.06, -0.05, 2.5), (0.5, 0.56, 0.08), 0.02), "dark")
	h.add(cube((-1.25, 0.08, 2.64), (0.03, 0.1, 0.1), 0.0), "glow")
	h.add(cube((-0.95, -0.38, 2.86), (0.16, 0.16, 0.12), 0.02), "dark")
	# Backpack: frame, side grilles, exhaust nozzles (the centre radiator is the vent part).
	pack = [(-0.6, 2.0), (-0.48, 1.82), (0.48, 1.82), (0.6, 2.0), (0.6, 2.56), (0.42, 2.72), (-0.42, 2.72),
		(-0.6, 2.56)]
	h.add(prism(pack, "y", -0.88, -0.66, 0.04), "body")
	for s in (-1.0, 1.0):
		h.add(cube((s * 0.47, -0.88, 2.3), (0.12, 0.03, 0.3), 0.0, top=(1.0, 1.0)), "vent_glow")
		for k in range(4):
			h.add(cube((s * 0.47, -0.895, 2.18 + k * 0.08), (0.14, 0.02, 0.025), 0.0), "dark")
		h.add(cyl((s * 0.4, -0.93, 1.95), "y", 0.08, 0.16, 12, 0.01), "joint")
		h.add(cyl((s * 0.4, -1.005, 1.95), "y", 0.055, 0.02, 10), "vent_glow")
	hull = h.make()

	# Left arm hanging at the side (no hit part of its own): rides with the hull.
	a = Part("arm_l", SHOULDER_L)
	sx = SHOULDER_L[0]
	a.add(cube((sx - 0.16, -0.05, 2.33), (0.22, 0.24, 0.34), 0.03), "dark")
	a.add(cube((sx - 0.17, -0.04, 2.3), (0.3, 0.32, 0.28), 0.06), "body")
	joint(a, (sx - 0.17, -0.04, 2.06), 0.14, 0.3, -1.0)
	a.add(cube((sx - 0.18, 0.0, 1.78), (0.32, 0.34, 0.44), 0.06, top=(1.1, 1.08)), "body")
	a.add(cube((sx - 0.355, 0.0, 1.8), (0.02, 0.06, 0.18), 0.0), "glow")
	a.add(cube((sx - 0.18, 0.18, 1.8), (0.14, 0.02, 0.2), 0.0), "dark")
	a.add(cube((sx - 0.18, 0.03, 1.5), (0.2, 0.22, 0.16), 0.03), "dark")
	for k in range(3):
		a.add(cube((sx - 0.18, -0.05 + k * 0.07, 1.36), (0.16, 0.05, 0.16), 0.012, rot=(12.0, 0.0, 0.0)), "dark")
	a.add(cube((sx - 0.08, 0.12, 1.44), (0.06, 0.06, 0.14), 0.012, rot=(25.0, 0.0, -20.0)), "dark")
	a.make(hull)
	return hull


def build_core() -> bpy.types.Object:
	c = Part("core", (0.0, 0.45, 2.15))
	c.add(cube((0.0, 0.42, 2.15), (0.54, 0.34, 0.52), 0.06), "dark")
	c.add(cube((0.0, 0.52, 2.15), (0.32, 0.28, 0.32), 0.07), "core_glow")
	for s in (-1.0, 1.0):
		c.add(cube((s * 0.2, 0.62, 2.15), (0.04, 0.06, 0.42), 0.01), "joint")
		c.add(cube((0.0, 0.62, 2.15 + s * 0.2), (0.42, 0.06, 0.04), 0.01), "joint")
	return c.make()


def build_plates() -> list:
	front = Part("plate_front", (0.0, 0.72, 2.2))
	outline = [(-0.5, 2.63), (0.5, 2.63), (0.53, 2.42), (0.41, 2.02), (0.19, 1.79), (-0.19, 1.79), (-0.41, 2.02),
		(-0.53, 2.42)]
	front.add(prism(outline, "y", 0.63, 0.77, 0.035), "body")
	ridge = [(-0.36, 2.36), (0.36, 2.36), (0.3, 2.1), (0.14, 1.94), (-0.14, 1.94), (-0.3, 2.1)]
	front.add(prism(ridge, "y", 0.76, 0.8, 0.015), "body")
	front.add(cube((0.0, 0.775, 2.45), (0.84, 0.02, 0.025), 0.0), "dark")
	for s in (-1.0, 1.0):
		front.add(cube((s * 0.33, 0.785, 2.16), (0.13, 0.02, 0.035), 0.0, rot=(0.0, s * 40.0, 0.0)), "glow")
		front.add(cube((s * 0.24, 0.765, 2.56), (0.1, 0.02, 0.05), 0.008), "dark")
	plates = [front.make()]
	for s in (-1.0, 1.0):
		suffix = "r" if s > 0 else "l"
		p = Part("plate_" + suffix, (s * 0.62, 0.5, 2.2))
		p.add(cube((s * 0.62, 0.48, 2.2), (0.34, 0.52, 0.98), 0.07, top=(1.12, 0.92), rot=(0.0, 0.0, -s * 24.0)), "body")
		p.add(cube((s * 0.76, 0.6, 2.2), (0.02, 0.03, 0.42), 0.0, rot=(0.0, 0.0, -s * 24.0)), "glow")
		p.add(cube((s * 0.8, 0.36, 1.98), (0.02, 0.16, 0.16), 0.006, rot=(0.0, 0.0, -s * 24.0)), "dark")
		plates.append(p.make())
	return plates


def build_vent() -> bpy.types.Object:
	v = Part("vent", (0.0, -0.82, 2.3))
	hexo = [(-0.35, 2.12), (-0.25, 2.04), (0.25, 2.04), (0.35, 2.12), (0.35, 2.5), (0.25, 2.56), (-0.25, 2.56),
		(-0.35, 2.5)]
	v.add(prism(hexo, "y", -0.9, -0.74, 0.025), "dark")
	v.add(cube((0.0, -0.905, 2.3), (0.54, 0.02, 0.4), 0.0), "vent_glow")
	for k in range(6):
		v.add(cube((0.0, -0.92, 2.13 + k * 0.068), (0.56, 0.03, 0.025), 0.0), "dark")
	v.add(cube((0.0, -0.92, 2.3), (0.03, 0.035, 0.42), 0.0), "dark")
	return v.make()


def build_sensor() -> bpy.types.Object:
	s = Part("sensor", (0.0, 0.18, 2.86))
	s.add(cube((0.0, 0.18, 3.0), (0.48, 0.5, 0.34), 0.1, top=(0.8, 0.8), top_shift=(0.0, -0.03)), "body")
	s.add(cube((0.0, 0.42, 2.96), (0.38, 0.08, 0.22), 0.03, top=(0.9, 1.0)), "dark")
	s.add(cube((0.0, 0.462, 2.995), (0.3, 0.02, 0.05), 0.0), "glow")
	for k in (-1.0, 1.0):
		s.add(cube((k * 0.12, 0.462, 2.962), (0.12, 0.02, 0.035), 0.0, rot=(0.0, k * 28.0, 0.0)), "glow")
		s.add(cyl((k * 0.24, 0.14, 2.99), "x", 0.09, 0.06, 12, 0.008), "dark")
		s.add(cyl((k * 0.275, 0.14, 2.99), "x", 0.04, 0.02, 10), "joint")
	s.add(cube((0.0, 0.16, 3.17), (0.09, 0.36, 0.06), 0.02), "body")
	s.add(cube((0.0, -0.06, 2.93), (0.3, 0.06, 0.16), 0.02), "dark")
	return s.make()


def build_arm_r() -> bpy.types.Object:
	sx, sy, sz = SHOULDER_R
	a = Part("arm_r", SHOULDER_R)
	joint(a, (sx + 0.06, sy, sz), 0.16, 0.18, 1.0, ring=False)
	a.add(cube((sx + 0.2, sy, 2.71), (0.56, 0.7, 0.44), 0.1, top=(0.76, 0.8), top_shift=(-0.05, 0.0)), "body")
	a.add(cube((sx + 0.2, sy, 2.5), (0.5, 0.56, 0.08), 0.02), "dark")
	a.add(cube((sx + 0.42, 0.06, 2.64), (0.03, 0.1, 0.1), 0.0), "glow")
	a.add(cube((sx + 0.18, -0.08, 2.34), (0.2, 0.22, 0.36), 0.03), "dark")
	joint(a, (sx + 0.17, -0.1, 2.12), 0.13, 0.3, 1.0)
	gx, gz = sx + 0.17, 2.1
	# Gun housing (forearm), top rail, cyan strips, ammo drum under it.
	a.add(cube((gx, 0.12, gz), (0.34, 0.7, 0.34), 0.06), "body")
	a.add(cube((gx, 0.06, gz + 0.17), (0.14, 0.42, 0.05), 0.015), "dark")
	a.add(cube((gx, 0.24, gz + 0.155), (0.05, 0.22, 0.02), 0.0), "glow")
	a.add(cube((gx + 0.152, 0.16, gz), (0.02, 0.24, 0.04), 0.0), "glow")
	a.add(cyl((gx, 0.0, gz - 0.22), "x", 0.15, 0.36, 14, 0.015), "dark")
	a.add(cyl((gx, 0.0, gz - 0.22), "x", 0.08, 0.38, 10), "joint")
	a.add(cube((gx - 0.16, 0.18, gz - 0.02), (0.03, 0.3, 0.16), 0.008), "dark")
	a.add(cyl((gx, 0.47, gz), "y", 0.13, 0.08, 14, 0.012), "dark")
	arm = a.make()

	b = Part("barrels", (gx, 0.47, gz))
	for k in range(6):
		ang = k * math.pi / 3.0
		b.add(cyl((gx + 0.075 * math.cos(ang), 0.79, gz + 0.075 * math.sin(ang)), "y", 0.027, 0.62, 8), "dark")
	b.add(cyl((gx, 0.76, gz), "y", 0.03, 0.62, 8), "joint")
	b.add(cyl((gx, 0.78, gz), "y", 0.115, 0.04, 12, 0.008), "joint")
	b.add(cyl((gx, 1.04, gz), "y", 0.115, 0.06, 12, 0.01), "dark")
	b.add(cyl((gx, 0.55, gz), "y", 0.11, 0.08, 12, 0.01), "joint")
	b.make(arm)
	empty("muzzle", (gx, 1.1, gz), arm)
	return arm


def build_pod() -> bpy.types.Object:
	cx, cy, cz = POD_CENTER
	p = Part("pod", POD_HINGE)
	p.add(cyl(POD_HINGE, "x", 0.07, 0.2, 12, 0.01), "joint")
	p.add(cube((cx, cy - 0.02, cz), (0.6, 0.76, 0.5), 0.07), "body")
	for s in (-1.0, 1.0):
		for z in (cz - 0.1, cz + 0.1):
			p.add(cube((cx + s * 0.302, cy - 0.04, z), (0.02, 0.5, 0.025), 0.0), "dark")
		p.add(cube((cx + s * 0.305, cy - 0.3, cz + 0.12), (0.02, 0.06, 0.06), 0.0), "glow")
		p.add(cyl((cx + s * 0.32, cy - 0.3, cz - 0.1), "x", 0.05, 0.04, 10, 0.006), "dark")
	p.add(cube((cx, cy - 0.12, cz + 0.255), (0.36, 0.3, 0.02), 0.006), "dark")
	p.add(cube((cx, cy - 0.12, cz + 0.27), (0.06, 0.18, 0.02), 0.0), "glow")
	p.add(cube((cx, 0.38, cz), (0.58, 0.04, 0.48), 0.02), "dark")
	for row in (1.0, -1.0):
		for col in (-1.0, 0.0, 1.0):
			x, z = cx + col * 0.17, cz + row * 0.115
			p.add(cyl((x, 0.405, z), "y", 0.072, 0.03, 12, 0.006), "joint")
			p.add(cyl((x, 0.41, z), "y", 0.052, 0.03, 10), "recess")
			p.add(cyl((x, 0.405, z), "y", 0.04, 0.02, 10), "pod_glow")
	pod = p.make()

	lid = Part("pod_lid", (cx, 0.45, cz + 0.25))
	lid.add(cube((cx, 0.44, cz), (0.6, 0.045, 0.5), 0.015), "body")
	lid.add(cube((cx, 0.47, cz), (0.54, 0.02, 0.44), 0.01), "dark")
	for row in (1.0, -1.0):
		for col in (-1.0, 0.0, 1.0):
			lid.add(cyl((cx + col * 0.17, 0.485, cz + row * 0.115), "y", 0.07, 0.03, 12, 0.008), "joint")
			lid.add(cyl((cx + col * 0.17, 0.5, cz + row * 0.115), "y", 0.035, 0.01, 10), "dark")
	lid.make(pod)
	for k, col in enumerate((-1.0, 0.0, 1.0)):
		empty("rocket_%d" % k, (cx + col * 0.17, 0.5, cz + 0.115), pod)
	return pod


def build_mech() -> list:
	objs = []
	for s in (-1.0, 1.0):
		objs += collect(build_leg(s))
	objs += collect(build_pelvis())
	objs += collect(build_hull())
	objs += collect(build_core())
	for p in build_plates():
		objs += collect(p)
	objs += collect(build_vent())
	objs += collect(build_sensor())
	objs += collect(build_arm_r())
	objs += collect(build_pod())
	return objs


def build_rocket() -> list:
	r = Part("rocket", (0.0, 0.0, 0.0))
	r.add(cyl((0.0, 0.0, 0.0), "y", 0.065, 0.42, 8, 0.008), "dark")
	r.add(cyl((0.0, 0.29, 0.0), "y", 0.065, 0.16, 8, 0.0, r2=0.012), "body")
	r.add(cyl((0.0, 0.17, 0.0), "y", 0.068, 0.03, 8), "pod_glow")
	for k in range(4):
		fin = cube((0.0, -0.16, 0.09), (0.012, 0.12, 0.08), 0.0, top=(1.0, 0.4), top_shift=(0.0, -0.03))
		r.add(xform(fin, (0.0, 0.0, 0.0), (0.0, k * 90.0 + 45.0, 0.0)), "joint")
	r.add(cyl((0.0, -0.225, 0.0), "y", 0.045, 0.03, 8), "pod_glow")
	return [r.make()]


# --- preview renders ---------------------------------------------------------------------------

def render(out_dir: str, objs: list, name: str, height: float) -> None:
	os.makedirs(out_dir, exist_ok=True)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_EEVEE"
	sc.eevee.taa_render_samples = 16
	sc.render.resolution_x, sc.render.resolution_y = 1000, 1000
	world = bpy.data.worlds.new("w")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.37, 0.4, 1.0)
	sc.world = world
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	sun.data.energy = 3.0
	sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(30))
	sc.collection.objects.link(sun)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	cam.data.type = "ORTHO"
	cam.data.ortho_scale = height * 1.15
	sc.collection.objects.link(cam)
	sc.camera = cam
	views = {"front": (0.0, 1.0), "side": (1.0, 0.0), "back": (0.0, -1.0), "three": (0.7, 0.7)}
	for view, (dx, dy) in views.items():
		d = Vector((dx, dy, 0.25)).normalized()
		cam.location = Vector((0.0, 0.0, height * 0.5)) + d * 12.0
		cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
		sc.render.filepath = os.path.join(out_dir, "%s_%s.png" % (name, view))
		bpy.ops.render.render(write_still=True)
	bpy.data.objects.remove(cam)
	bpy.data.objects.remove(sun)


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	reset_scene()
	objs = build_mech()
	if "--render" in argv:
		render(argv[argv.index("--render") + 1], objs, "mech", 3.4)
	export(objs, out)
	reset_scene()
	export(build_rocket(), ROCKET_OUT)


if __name__ == "__main__":
	main()

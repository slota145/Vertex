"""Builds the heavy mech (concepts E10/E10b/E10c) and its rocket from code.

    xvfb-run -a blender -b -P tools/blender/build_mech.py -- [--out file.glb] [--render dir]

Output: assets/models/enemies/mech.glb (+ assets/models/enemies/mech_rocket.glb).
Blender axes: front = +Y, up = +Z, metres, origin at the feet (glTF turns +Y into Godot -Z).
Every top-level object is named like the hit part in `scripts/enemies/mech_enemy.gd` and its mesh
sits in the mech's own space at rest pose (~4.6 m tall power armour, legs and arms hanging straight down).
Animated pieces are child objects with the origin at the joint:
  leg_s (hip) -> shin_s (knee) -> foot_s (ankle), s = l / r
  pelvis (origin in the pelvis), hull (origin in the waist) -> pauldron_s (shoulder), pod_post (post base)
  sensor (helmet, origin at the neck), core, plate_front, plate_l, plate_r, vent (hex radiator)
  arm_r (shoulder) -> fore_r (elbow) -> barrels (spinning cluster, axis = Z), muzzle (empty)
  arm_l (shoulder) -> fore_l (elbow) -> hand_l (wrist) -> finger_l_0..3 (knuckles), thumb_l
  pod (hinge on top of the post) -> pod_tubes (2x3 tubes, slide out), pod_lid (hinge at the back edge),
    rocket_0..5 (empties at the tube mouths, top row first)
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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from limb_kit import bm_hull, rect_x, rect_y, rect_z  # noqa: E402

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
#
# A tall power-armour giant (E10): long legs (hip at ~half height), heavy upper body with broad
# pauldrons, a separate helmet on a short neck, a cannon forearm on the right, an articulated hand on
# the left and a rocket box on a post behind the left shoulder. Rest pose: legs straight, both arms
# hanging straight down (the cannon points at the ground); Godot poses everything procedurally.
# Coordinates are given for the right side (+X) and mirrored for the left one.

HIP = (0.5, 0.0, 2.12)
KNEE = (0.52, 0.1, 1.22)
ANKLE = (0.53, -0.02, 0.33)
PELVIS = (0.0, 0.0, 2.2)
WAIST = (0.0, -0.02, 2.5)
NECK = (0.0, 0.04, 4.0)
SHOULDER = (1.02, -0.02, 3.58)
ELBOW = (1.06, 0.0, 2.8)
WRIST = (1.06, 0.02, 2.08)
CANNON = (1.06, 0.02, 1.98)
MUZZLE = (1.06, 0.02, 1.25)
POST_BASE = (-0.6, -0.5, 3.84)
POD_HINGE = (-0.86, -0.36, 4.3)
HAND_SCALE = 1.3
POD_CENTER = (-0.9, -0.12, 4.62)
POD_HALF = (0.39, 0.52, 0.28)
CORE = (0.0, 0.3, 3.36)
VENT = (0.0, -0.99, 3.42)


def joint(p: Part, center: tuple, r: float, length: float, side: float, ring: bool = True) -> None:
	"""Joint drum along X with a cyan disc on the outer side (side = +1 right, -1 left)."""
	p.add(cyl(center, "x", r, length, 12, 0.0), "dark")
	if ring:
		x = center[0] + side * (length * 0.5 + 0.008)
		p.add(cyl((x, center[1], center[2]), "x", r * 0.66, 0.02, 12), "glow")
		p.add(cyl((x + side * 0.006, center[1], center[2]), "x", r * 0.42, 0.02, 8), "joint")


def hull(*sections: list, bevel: float = 0.02) -> bmesh.types.BMesh:
	"""Faceted convex body through cross-sections (limb_kit.rect_*), with one chamfer on every edge."""
	bm = bm_hull(*sections)
	_bevel(bm, bevel)
	return bm


def side(bm: bmesh.types.BMesh, s: float) -> bmesh.types.BMesh:
	"""Pieces are described for the right side; s = -1 mirrors them to the left."""
	return mirror_x(bm) if s < 0.0 else bm


def at(p: tuple, s: float) -> tuple:
	return (p[0] * s, p[1], p[2])


def scale_about(p: Part, center: tuple, s: float, f: float) -> None:
	"""Scales a part (mesh and pivot) about a point given for the right side (mirrored with s)."""
	c = Vector(at(center, s))
	bmesh.ops.transform(p.bm, matrix=Matrix.Translation(c) @ Matrix.Diagonal((f, f, f, 1.0)) @ Matrix.Translation(-c),
		verts=p.bm.verts[:])
	p.pivot = c + (p.pivot - c) * f


def ring_y(p: Part, center: tuple, r: float) -> None:
	"""Cyan joint disc facing forward (shoulder sockets)."""
	p.add(cyl(center, "y", r, 0.03, 14), "glow")
	p.add(cyl((center[0], center[1] + 0.012, center[2]), "y", r * 0.55, 0.03, 10), "joint")


def build_leg(s: float) -> bpy.types.Object:
	tag = "r" if s > 0 else "l"
	x = HIP[0]
	hip, knee, ankle = at(HIP, s), at(KNEE, s), at(ANKLE, s)

	t = Part("leg_" + tag, hip)
	joint(t, hip, 0.22, 0.3, s)
	t.add(side(hull(rect_z(2.0, x - 0.21, x + 0.12, -0.27, 0.14, 0.05),
		rect_z(1.36, x - 0.16, x + 0.1, -0.2, 0.18, 0.04), bevel=0.0), s), "dark")
	t.add(side(hull(rect_z(2.03, x - 0.17, x + 0.29, -0.22, 0.38, 0.09),
		rect_z(1.74, x - 0.19, x + 0.32, -0.29, 0.47, 0.11),
		rect_z(1.42, x - 0.14, x + 0.25, -0.16, 0.42, 0.08), bevel=0.025), s), "body")
	t.add(side(cube((x + 0.07, 0.465, 1.66), (0.06, 0.02, 0.32), 0.0), s), "dark")
	t.add(side(cube((x + 0.07, 0.42, 1.47), (0.16, 0.03, 0.05), 0.0), s), "dark")
	t.add(side(cube((x + 0.33, 0.06, 1.76), (0.03, 0.26, 0.24), 0.0), s), "dark")
	t.add(side(beam((x - 0.04, -0.3, 1.98), (x - 0.04, -0.22, 1.36), 0.08, 0.08), s), "joint")
	leg = t.make()

	sh = Part("shin_" + tag, knee)
	joint(sh, knee, 0.18, 0.44, s)
	sh.add(cyl((knee[0] - s * 0.23, 0.1, 1.22), "x", 0.11, 0.02, 10), "joint")
	sh.add(side(hull(rect_y(0.28, x - 0.18, x + 0.18, 1.02, 1.46, 0.07), rect_y(0.48, x - 0.13, x + 0.13, 1.08, 1.4, 0.05)),
		s), "body")
	sh.add(side(hull(rect_z(1.06, x - 0.21, x + 0.22, -0.26, 0.34, 0.07), rect_z(0.78, x - 0.26, x + 0.27, -0.36, 0.42, 0.1),
		rect_z(0.46, x - 0.18, x + 0.19, -0.19, 0.27, 0.06), bevel=0.025), s), "body")
	sh.add(side(cube((x, 0.425, 0.84), (0.15, 0.02, 0.2), 0.0), s), "dark")
	sh.add(side(cube((x, 0.4, 0.6), (0.2, 0.02, 0.04), 0.0), s), "dark")
	sh.add(side(hull(rect_z(1.0, x - 0.11, x + 0.11, -0.4, -0.2, 0.0), rect_z(0.5, x - 0.09, x + 0.09, -0.23, -0.1, 0.0),
		bevel=0.0), s), "dark")
	sh.add(side(cube((x + 0.275, 0.04, 0.78), (0.02, 0.24, 0.22), 0.0), s), "dark")
	leg_shin = sh.make(leg)

	f = Part("foot_" + tag, ankle)
	joint(f, ankle, 0.14, 0.4, s)
	f.add(side(hull(rect_z(0.46, x - 0.15, x + 0.15, -0.17, 0.13, 0.0), rect_z(0.2, x - 0.18, x + 0.18, -0.21, 0.17, 0.0),
		bevel=0.0), s), "dark")
	f.add(side(hull(rect_z(0.0, x - 0.28, x + 0.29, -0.46, 0.68, 0.09), rect_z(0.09, x - 0.29, x + 0.3, -0.48, 0.71, 0.1),
		bevel=0.0), s), "dark")
	f.add(side(hull(rect_z(0.09, x - 0.27, x + 0.28, 0.16, 0.66, 0.09), rect_z(0.24, x - 0.23, x + 0.24, 0.14, 0.46, 0.07),
		rect_y(0.69, x - 0.22, x + 0.23, 0.09, 0.14, 0.0), bevel=0.018), s), "body")
	f.add(side(hull(rect_z(0.09, x - 0.22, x + 0.23, -0.16, 0.22, 0.0), rect_z(0.32, x - 0.17, x + 0.18, -0.09, 0.15, 0.0),
		bevel=0.015), s), "body")
	f.add(side(hull(rect_z(0.09, x - 0.26, x + 0.27, -0.48, -0.14, 0.06), rect_z(0.28, x - 0.19, x + 0.2, -0.41, -0.16, 0.0),
		bevel=0.015), s), "body")
	f.add(side(cube((x, 0.44, 0.26), (0.24, 0.12, 0.02), 0.0, rot=(-30.0, 0.0, 0.0)), s), "dark")
	f.make(leg_shin)
	return leg


def build_pelvis() -> bpy.types.Object:
	p = Part("pelvis", PELVIS)
	p.add(hull(rect_z(1.98, -0.3, 0.3, -0.2, 0.18, 0.06), rect_z(2.45, -0.4, 0.4, -0.26, 0.24, 0.08), bevel=0.0), "dark")
	for s in (-1.0, 1.0):
		p.add(cyl((s * 0.36, 0.0, 2.12), "x", 0.23, 0.16, 12), "dark")
	p.add(hull(rect_z(2.36, -0.5, 0.5, -0.31, 0.3, 0.1), rect_z(2.5, -0.48, 0.48, -0.29, 0.28, 0.1), bevel=0.012), "body")
	front = [(-0.42, 2.47), (0.42, 2.47), (0.36, 2.18), (0.2, 1.88), (-0.2, 1.88), (-0.36, 2.18)]
	back = [Vector((px, 0.16, pz)) for px, pz in front]
	face = [Vector((px * 0.86, 0.34, pz + (2.2 - pz) * 0.06)) for px, pz in front]
	p.add(hull(back, face, bevel=0.022), "body")
	p.add(cube((0.0, 0.335, 2.3), (0.44, 0.02, 0.025), 0.0), "dark")
	p.add(cube((0.0, 0.33, 2.06), (0.12, 0.02, 0.1), 0.006), "dark")
	p.add(hull(rect_y(-0.24, -0.26, 0.26, 2.0, 2.4, 0.06), rect_y(-0.33, -0.2, 0.2, 2.04, 2.36, 0.05)), "body")
	return p.make()


def build_hull() -> bpy.types.Object:
	h = Part("hull", WAIST)
	# Spine and the dark ribbed abdomen (E10: below the chest plate, cyan lines at the sides).
	h.add(hull(rect_z(2.42, -0.22, 0.22, -0.32, 0.0, 0.05), rect_z(3.0, -0.3, 0.3, -0.38, 0.0, 0.06)), "dark")
	for i in range(4):
		z0, w, d = 2.46 + i * 0.13, 0.33 + i * 0.04, 0.25 + i * 0.025
		h.add(hull(rect_z(z0, -w, w, -0.26, d, 0.09), rect_z(z0 + 0.105, -w - 0.025, w + 0.025, -0.27, d + 0.025, 0.1),
			bevel=0.0), "dark")
	for s in (-1.0, 1.0):
		h.add(beam((s * 0.3, 0.27, 2.5), (s * 0.42, 0.33, 2.94), 0.03, 0.03), "glow")
	# Chest frame (dark, visible where the plates are gone), core cavity, white collar under the head.
	h.add(hull(rect_z(2.92, -0.52, 0.52, -0.42, 0.32, 0.12), rect_z(3.3, -0.8, 0.8, -0.5, 0.4, 0.16),
		rect_z(3.78, -0.8, 0.8, -0.5, 0.36, 0.16), rect_z(3.9, -0.56, 0.56, -0.42, 0.24, 0.1), bevel=0.0), "dark")
	h.add(cube((0.0, 0.38, 3.36), (0.66, 0.08, 0.64), 0.02), "recess")
	h.add(hull(rect_z(3.8, -0.6, 0.6, -0.44, 0.3, 0.12), rect_z(3.98, -0.42, 0.42, -0.34, 0.2, 0.1), bevel=0.018), "body")
	for s in (-1.0, 1.0):
		h.add(cube((s * 0.25, -0.12, 4.0), (0.14, 0.26, 0.08), 0.015), "dark")
		for k in range(3):
			h.add(cube((s * 0.25, -0.2 + k * 0.08, 4.045), (0.15, 0.025, 0.02), 0.0), "joint")
	h.add(cyl((0.0, 0.04, 4.02), "z", 0.14, 0.28, 10), "dark")
	h.add(cyl((0.0, 0.04, 3.95), "z", 0.165, 0.04, 12), "joint")
	h.add(cyl((0.0, 0.04, 4.06), "z", 0.15, 0.03, 10), "joint")
	# Shoulder sockets with forward-facing cyan discs.
	for s in (-1.0, 1.0):
		h.add(cyl((s * 0.84, -0.02, 3.58), "x", 0.24, 0.16, 12), "dark")
		ring_y(h, (s * 0.8, 0.24, 3.48), 0.07)
	# Backpack: white shell, the hex radiator in the middle is the vent part; side vents, nozzles.
	h.add(hull(rect_y(-0.42, -0.6, 0.6, 2.96, 3.88, 0.12), rect_y(-0.97, -0.55, 0.55, 3.0, 3.84, 0.16), bevel=0.025),
		"body")
	for s in (-1.0, 1.0):
		h.add(cube((s * 0.43, -0.97, 3.45), (0.15, 0.03, 0.52), 0.01), "dark")
		h.add(cube((s * 0.43, -0.98, 3.45), (0.11, 0.03, 0.44), 0.0), "vent_glow")
		for k in range(5):
			h.add(cube((s * 0.43, -0.995, 3.27 + k * 0.09), (0.13, 0.02, 0.022), 0.0), "dark")
		h.add(cube((s * 0.6, -0.7, 3.42), (0.03, 0.16, 0.42), 0.008), "dark")
		h.add(cube((s * 0.607, -0.7, 3.42), (0.02, 0.1, 0.34), 0.0), "vent_glow")
		h.add(cyl((s * 0.38, -0.96, 3.02), "y", 0.12, 0.2, 12, 0.0), "joint")
		h.add(cyl((s * 0.38, -1.065, 3.02), "y", 0.09, 0.02, 10), "recess")
		h.add(cyl((s * 0.38, -1.07, 3.02), "y", 0.06, 0.02, 10), "vent_glow")
	# Launcher mount on the backpack (left), the post itself is a child.
	h.add(cube((-0.6, -0.52, 3.8), (0.28, 0.3, 0.14), 0.025), "dark")
	hull_obj = h.make()

	for s in (-1.0, 1.0):
		tag = "r" if s > 0 else "l"
		pd = Part("pauldron_" + tag, at(SHOULDER, s))
		pd.add(side(hull(rect_x(0.74, -0.38, 0.38, 3.64, 4.02, 0.13), rect_x(1.14, -0.45, 0.45, 3.42, 4.08, 0.17),
			rect_x(1.42, -0.36, 0.36, 3.38, 3.9, 0.12), bevel=0.03), s), "body")
		pd.add(side(hull(rect_x(0.92, -0.4, 0.4, 3.33, 3.42, 0.07), rect_x(1.38, -0.33, 0.33, 3.33, 3.42, 0.06), bevel=0.0),
			s), "dark")
		pd.add(side(cube((1.14, 0.0, 4.085), (0.32, 0.56, 0.03), 0.0), s), "dark")
		pd.add(side(cube((1.43, 0.14, 3.68), (0.02, 0.2, 0.04), 0.0), s), "dark")
		pd.make(hull_obj)

	post = Part("pod_post", POST_BASE)
	post.add(cyl(POST_BASE, "x", 0.11, 0.24, 12), "joint")
	post.add(beam(POST_BASE, POD_HINGE, 0.16, 0.18, 0.02), "dark")
	b0, b1 = Vector(POST_BASE), Vector(POD_HINGE)
	post.add(beam(tuple(b0 + Vector((0.0, 0.12, 0.06))), tuple(b1 + Vector((0.0, 0.1, -0.12))), 0.05, 0.05), "joint")
	post.add(cyl(POD_HINGE, "x", 0.09, 0.28, 12), "dark")
	post.make(hull_obj)
	return hull_obj


def build_core() -> bpy.types.Object:
	c = Part("core", CORE)
	c.add(cube((0.0, 0.29, 3.36), (0.5, 0.24, 0.5), 0.05), "dark")
	c.add(cube((0.0, 0.38, 3.36), (0.3, 0.12, 0.3), 0.06), "core_glow")
	for s in (-1.0, 1.0):
		c.add(cube((s * 0.18, 0.42, 3.36), (0.04, 0.06, 0.4), 0.0), "joint")
		c.add(cube((0.0, 0.42, 3.36 + s * 0.18), (0.4, 0.06, 0.04), 0.0), "joint")
	return c.make()


def build_plates() -> list:
	front = Part("plate_front", (0.0, 0.56, 3.42))
	outline = [(-0.5, 3.92), (0.5, 3.92), (0.56, 3.62), (0.5, 3.24), (0.2, 2.98), (-0.2, 2.98), (-0.5, 3.24),
		(-0.56, 3.62)]
	back = [Vector((px, 0.44, pz)) for px, pz in outline]
	face = [Vector((px * 0.8, 0.65, pz + (3.45 - pz) * 0.08)) for px, pz in outline]
	front.add(hull(back, face, bevel=0.03), "body")
	front.add(cube((0.0, 0.652, 3.52), (0.74, 0.02, 0.025), 0.0), "dark")
	front.add(cube((0.0, 0.62, 3.86), (0.22, 0.08, 0.08), 0.015), "dark")
	for s in (-1.0, 1.0):
		front.add(cube((s * 0.24, 0.652, 3.33), (0.17, 0.02, 0.04), 0.0, rot=(0.0, s * 32.0, 0.0)), "glow")
		front.add(cube((s * 0.2, 0.652, 3.7), (0.12, 0.02, 0.05), 0.006), "dark")
	plates = [front.make()]
	for s in (-1.0, 1.0):
		tag = "r" if s > 0 else "l"
		p = Part("plate_" + tag, (s * 0.66, 0.28, 3.52))
		p.add(side(hull(rect_x(0.46, 0.08, 0.56, 3.26, 3.94, 0.08), rect_x(0.76, -0.14, 0.53, 3.24, 3.92, 0.12),
			rect_x(0.9, -0.26, 0.38, 3.32, 3.8, 0.1), bevel=0.025), s), "body")
		p.add(side(cube((0.66, 0.535, 3.52), (0.03, 0.02, 0.24), 0.0, rot=(0.0, -25.0, 0.0)), s), "glow")
		p.add(side(cube((0.86, 0.12, 3.44), (0.04, 0.2, 0.03), 0.0), s), "dark")
		plates.append(p.make())
	return plates


def build_vent() -> bpy.types.Object:
	v = Part("vent", VENT)
	hexo = [(-0.18, 3.08), (0.18, 3.08), (0.31, 3.24), (0.31, 3.62), (0.18, 3.77), (-0.18, 3.77), (-0.31, 3.62),
		(-0.31, 3.24)]
	rim = [(x * 1.18, 3.42 + (z - 3.42) * 1.14) for x, z in hexo]
	v.add(prism(rim, "y", -1.0, -0.95, 0.0), "body")
	v.add(prism(hexo, "y", -1.035, -0.96, 0.0), "dark")
	v.add(cube((0.0, -1.04, 3.42), (0.46, 0.02, 0.56), 0.0), "vent_glow")
	for k in range(8):
		v.add(cube((0.0, -1.055, 3.15 + k * 0.077), (0.5, 0.025, 0.022), 0.0), "dark")
	return v.make()


def build_sensor() -> bpy.types.Object:
	s = Part("sensor", NECK)
	s.add(hull(rect_z(3.98, -0.2, 0.2, -0.2, 0.16, 0.08), rect_z(4.12, -0.26, 0.26, -0.27, 0.25, 0.13),
		rect_z(4.3, -0.24, 0.24, -0.24, 0.23, 0.13), rect_z(4.43, -0.12, 0.12, -0.13, 0.1, 0.06), bevel=0.02), "body")
	s.add(hull(rect_y(0.16, -0.21, 0.21, 3.98, 4.3, 0.07), rect_y(0.33, -0.15, 0.15, 4.03, 4.25, 0.05),
		rect_y(0.29, -0.05, 0.05, 3.94, 3.98, 0.01), bevel=0.015), "body")
	s.add(hull(rect_y(0.28, -0.18, 0.18, 4.11, 4.21, 0.02), rect_y(0.345, -0.155, 0.155, 4.125, 4.2, 0.02), bevel=0.0),
		"dark")
	s.add(cube((0.0, 0.352, 4.168), (0.2, 0.02, 0.038), 0.0), "glow")
	for k in (-1.0, 1.0):
		s.add(cube((k * 0.11, 0.35, 4.172), (0.1, 0.02, 0.034), 0.0, rot=(0.0, -k * 14.0, k * 12.0)), "glow")
		s.add(cyl((k * 0.265, -0.03, 4.15), "x", 0.11, 0.06, 12), "joint")
		s.add(cyl((k * 0.3, -0.03, 4.15), "x", 0.06, 0.02, 10), "dark")
		s.add(cube((k * 0.3, -0.03, 4.15), (0.015, 0.1, 0.018), 0.0), "joint")
	s.add(cube((0.0, -0.02, 4.41), (0.08, 0.38, 0.07), 0.0), "body")
	s.add(cube((0.0, 0.2, 3.97), (0.18, 0.14, 0.05), 0.01), "dark")
	s.add(cube((0.0, -0.26, 4.12), (0.26, 0.04, 0.12), 0.012), "dark")
	# The helmet is modelled around a lower neck; lift it and scale it up (E10: the head rises clearly
	# above the collar and the pauldrons).
	pv = Vector(NECK)
	bmesh.ops.transform(s.bm, matrix=Matrix.Translation(pv) @ Matrix.Diagonal((1.2, 1.15, 1.16, 1.0))
		@ Matrix.Translation(Vector((0.0, 0.0, 0.06)) - pv), verts=s.bm.verts[:])
	return s.make()


def upper_arm(a: Part, s: float) -> None:
	x = SHOULDER[0]
	joint(a, at(SHOULDER, s), 0.22, 0.28, s)
	a.add(side(hull(rect_z(3.46, x - 0.17, x + 0.15, -0.17, 0.17, 0.0), rect_z(2.9, x - 0.13, x + 0.13, -0.13, 0.13, 0.0),
		bevel=0.0), s), "dark")
	a.add(side(hull(rect_z(3.38, x - 0.16, x + 0.27, -0.23, 0.28, 0.08), rect_z(3.0, x - 0.12, x + 0.23, -0.19, 0.24, 0.06),
		bevel=0.02), s), "body")
	a.add(side(cube((x + 0.05, 0.0, 3.04), (0.36, 0.38, 0.05), 0.0), s), "dark")


def build_arm_r() -> bpy.types.Object:
	a = Part("arm_r", SHOULDER)
	upper_arm(a, 1.0)
	arm = a.make()

	x = ELBOW[0]
	f = Part("fore_r", ELBOW)
	joint(f, ELBOW, 0.18, 0.36, 1.0)
	# Big white gun housing, rail on top (front in the rest pose), drum on the back, ammo feed loop outside.
	f.add(hull(rect_z(2.74, x - 0.22, x + 0.24, -0.24, 0.3, 0.08), rect_z(2.4, x - 0.25, x + 0.28, -0.26, 0.35, 0.09),
		rect_z(2.04, x - 0.21, x + 0.24, -0.21, 0.3, 0.08), bevel=0.025), "body")
	f.add(cube((x, 0.36, 2.4), (0.18, 0.05, 0.52), 0.0), "dark")
	f.add(cube((x, 0.388, 2.4), (0.05, 0.02, 0.26), 0.0), "glow")
	f.add(cube((x + 0.288, 0.05, 2.4), (0.02, 0.07, 0.28), 0.0), "glow")
	f.add(cube((x - 0.255, 0.04, 2.4), (0.02, 0.22, 0.32), 0.0), "dark")
	f.add(cyl((x, -0.32, 2.36), "x", 0.19, 0.38, 12), "dark")
	f.add(cyl((x, -0.32, 2.36), "x", 0.1, 0.4, 8), "joint")
	cx, cz, r = x + 0.24, 2.38, 0.26
	prev = None
	for k in range(10):
		ang = math.pi * (0.5 - k / 9.0)
		p = (cx + r * math.cos(ang) * 1.15, -0.28, cz + r * math.sin(ang))
		if prev is not None:
			f.add(beam(prev, p, 0.08, 0.12), "dark")
			f.add(cube(p, (0.06, 0.13, 0.03), 0.0), "joint")
		prev = p
	f.add(cyl((x, 0.02, 2.0), "z", 0.18, 0.1, 12), "dark")
	fore = f.make(arm)

	b = Part("barrels", CANNON)
	b.add(cyl((x, 0.02, 1.92), "z", 0.16, 0.1, 12), "joint")
	for k in range(6):
		ang = k * math.pi / 3.0
		bx, by = x + 0.095 * math.cos(ang), 0.02 + 0.095 * math.sin(ang)
		b.add(cyl((bx, by, 1.6), "z", 0.036, 0.66, 8), "dark")
		b.add(cyl((bx, by, 1.285), "z", 0.021, 0.012, 6), "recess")
	b.add(cyl((x, 0.02, 1.6), "z", 0.03, 0.66, 6), "joint")
	b.add(cyl((x, 0.02, 1.68), "z", 0.145, 0.05, 12), "joint")
	b.add(cyl((x, 0.02, 1.33), "z", 0.15, 0.08, 12, 0.01), "dark")
	b.make(fore)
	empty("muzzle", MUZZLE, fore)
	return arm


def build_arm_l() -> bpy.types.Object:
	s = -1.0
	a = Part("arm_l", at(SHOULDER, s))
	upper_arm(a, s)
	arm = a.make()

	x = ELBOW[0]
	f = Part("fore_l", at(ELBOW, s))
	joint(f, at(ELBOW, s), 0.17, 0.34, s)
	f.add(side(hull(rect_z(2.74, x - 0.18, x + 0.2, -0.19, 0.23, 0.07), rect_z(2.42, x - 0.19, x + 0.23, -0.2, 0.26, 0.08),
		rect_z(2.16, x - 0.14, x + 0.17, -0.14, 0.19, 0.05), bevel=0.022), s), "body")
	f.add(side(cube((x + 0.235, 0.03, 2.44), (0.02, 0.06, 0.26), 0.0), s), "glow")
	f.add(side(cube((x, 0.265, 2.5), (0.16, 0.02, 0.03), 0.0), s), "dark")
	f.add(side(cyl((x, 0.02, 2.1), "z", 0.11, 0.1, 10), s), "dark")
	fore = f.make(arm)

	# Robotic hand: palm faces the thigh (medial = -X before mirroring), fingers hang down.
	h = Part("hand_l", at(WRIST, s))
	h.add(side(hull(rect_z(2.07, x - 0.07, x + 0.07, -0.12, 0.15, 0.03), rect_z(1.86, x - 0.06, x + 0.08, -0.13, 0.16, 0.03),
		bevel=0.01), s), "dark")
	h.add(side(hull(rect_x(x + 0.08, -0.1, 0.13, 1.9, 2.04, 0.03), rect_x(x + 0.11, -0.08, 0.11, 1.92, 2.02, 0.025),
		bevel=0.008), s), "body")
	h.add(side(cyl((x, 0.02, 2.08), "x", 0.07, 0.16, 10), s), "joint")
	scale_about(h, WRIST, s, HAND_SCALE)
	hand = h.make(fore)
	for k, fy in enumerate((-0.09, -0.03, 0.03, 0.09)):
		knuckle = (x, fy + 0.01, 1.86)
		length = 0.11 if k in (0, 3) else 0.13
		fp = Part("finger_l_%d" % k, at(knuckle, s))
		fp.add(side(cyl(knuckle, "y", 0.032, 0.056, 8), s), "joint")
		fp.add(side(cube((x, knuckle[1], 1.86 - length * 0.5), (0.058, 0.05, length), 0.01), s), "dark")
		mid = (x, knuckle[1], 1.86 - length)
		fp.add(side(cyl(mid, "y", 0.027, 0.052, 8), s), "joint")
		tip = cube((x, knuckle[1], mid[2] - 0.05), (0.05, 0.044, 0.1), 0.008, top=(1.0, 1.0))
		fp.add(side(xform(tip, mid, (0.0, 28.0, 0.0)), s), "dark")
		scale_about(fp, WRIST, s, HAND_SCALE)
		fp.make(hand)
	tp = Part("thumb_l", at((x - 0.06, 0.15, 1.97), s))
	tp.add(side(cyl((x - 0.06, 0.15, 1.97), "x", 0.03, 0.05, 8), s), "joint")
	tp.add(side(xform(cube((x - 0.07, 0.17, 1.9), (0.05, 0.05, 0.13), 0.01), (x - 0.06, 0.15, 1.97), (-20.0, 20.0, 0.0)),
		s), "dark")
	scale_about(tp, WRIST, s, HAND_SCALE)
	tp.make(hand)
	return arm


def build_pod() -> bpy.types.Object:
	cx, cy, cz = POD_CENTER
	hx, hy, hz = POD_HALF
	p = Part("pod", POD_HINGE)
	p.add(cyl(POD_HINGE, "x", 0.1, 0.22, 12), "joint")
	p.add(cube((cx + 0.04, -0.33, 4.36), (0.3, 0.3, 0.12), 0.02), "dark")
	p.add(hull(rect_y(cy - hy, cx - hx, cx + hx, cz - hz, cz + hz, 0.08),
		rect_y(cy + hy - 0.06, cx - hx, cx + hx, cz - hz, cz + hz, 0.08),
		rect_y(cy + hy, cx - hx + 0.04, cx + hx - 0.04, cz - hz + 0.04, cz + hz - 0.04, 0.06), bevel=0.025), "body")
	# Front: dark tube frame, the 2x3 tubes are a child (they slide out before a salvo).
	front = cy + hy
	p.add(cube((cx, front + 0.004, cz), (0.62, 0.03, 0.42), 0.012), "dark")
	# Back: dark exhaust grid.
	p.add(cube((cx, cy - hy - 0.005, cz), (0.6, 0.03, 0.42), 0.012), "dark")
	for row in (1.0, -1.0):
		for col in (-1.0, 0.0, 1.0):
			p.add(cube((cx + col * 0.19, cy - hy - 0.02, cz + row * 0.105), (0.15, 0.02, 0.16), 0.0), "joint")
	# Sides: panel lines and the two drums at the back end (E10 side view).
	for s in (-1.0, 1.0):
		sx = cx + s * (hx + 0.003)
		p.add(cube((sx, cy - 0.05, cz + 0.12), (0.02, 0.7, 0.025), 0.0), "dark")
		p.add(cube((sx, cy + 0.2, cz - 0.08), (0.02, 0.36, 0.025), 0.0), "dark")
		p.add(cube((sx, cy + 0.38, cz + 0.02), (0.02, 0.06, 0.08), 0.0), "glow")
		for dz in (-0.12, 0.12):
			p.add(cyl((cx + s * (hx + 0.03), cy - hy + 0.14, cz + dz), "x", 0.065, 0.06, 10), "dark")
	p.add(cube((cx, -0.09, cz + hz + 0.002), (0.54, 0.66, 0.012), 0.0), "recess")
	pod = p.make()

	tubes = Part("pod_tubes", (cx, front, cz))
	for row in (1.0, -1.0):
		for col in (-1.0, 0.0, 1.0):
			tx, tz = cx + col * 0.19, cz + row * 0.105
			tubes.add(cyl((tx, front - 0.0, tz), "y", 0.088, 0.1, 10), "joint")
			tubes.add(cyl((tx, front + 0.052, tz), "y", 0.066, 0.01, 10), "recess")
			tubes.add(cyl((tx, front + 0.058, tz), "y", 0.044, 0.01, 8), "pod_glow")
	tubes.make(pod)

	lid = Part("pod_lid", (cx, -0.44, cz + hz))
	lid.add(hull(rect_z(cz + hz - 0.005, cx - 0.29, cx + 0.29, -0.44, 0.26, 0.04),
		rect_z(cz + hz + 0.04, cx - 0.27, cx + 0.27, -0.42, 0.24, 0.035), bevel=0.008), "body")
	lid.add(cube((cx, -0.08, cz + hz + 0.045), (0.05, 0.36, 0.012), 0.0), "glow")
	lid.add(cube((cx, 0.18, cz + hz + 0.045), (0.4, 0.03, 0.012), 0.0), "dark")
	lid.make(pod)
	k = 0
	for row in (1.0, -1.0):
		for col in (-1.0, 0.0, 1.0):
			empty("rocket_%d" % k, (cx + col * 0.19, front + 0.1, cz + row * 0.105), pod)
			k += 1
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
	objs += collect(build_arm_l())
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
		d = Vector((dx, dy, 0.1)).normalized()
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
		render(argv[argv.index("--render") + 1], objs, "mech", 5.0)
	export(objs, out)
	reset_scene()
	export(build_rocket(), ROCKET_OUT)


if __name__ == "__main__":
	main()

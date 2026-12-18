"""Buduje skrzynie z łupem (koncept J15) -> assets/models/props/loot_containers.glb.

    xvfb-run -a blender -b -P tools/blender/build_containers.py -- [--out plik.glb] [--render katalog]

Układ Blendera: przód = +Y (zamek, drzwi, uchwyt), góra = +Z, prawa strona = +X, metry
(glTF zamienia to na Godota: przód = -Z, oś X bez zmian, oś Z Blendera = Y Godota).
Każdy pojemnik stoi w początku świata (pojemniki nachodzą na siebie, gra bierze węzły osobno).
Węzły najwyższego poziomu dla każdego id:
  <id>_body   część nieruchoma; origin = środek podstawy na podłodze, a dla pojemników na ścianie
              (med_cabinet, wall_safe) = środek dolnej krawędzi tylnej ściany (tył = -Y, przy ścianie)
  <id>_lid    wieko / klapa / drzwi w pozycji ZAMKNIĘTEJ; origin leży na osi zawiasu:
                wieka (zawias wzdłuż tylnej górnej krawędzi): obrót wokół lokalnej X, dodatni = otwarcie
                drzwi (zawias na pionowej krawędzi): obrót wokół lokalnej Z (w Godocie Y); znak w DOORS
  weapon_locker_lid2  prawe drzwi szafki (lid = lewe, patrząc od przodu)
  <id>_loot   pusty: miejsce, z którego wylatuje łup
Materiały (prefiksy dla gry): body_* (główny lakier), dark_* (ciemny metal, guma, pasy),
metal_* (goła stal), glow_* (światła), paint_* (namalowane pasy, nie świecą).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_drone as kit  # noqa: E402  (make_mat, bm_prism_*, bm_cyl, merge, bake, empty)

DEFAULT_OUT = os.path.join(kit.ROOT, "assets/models/props/loot_containers.glb")
MAT = {}

# Kąt pełnego otwarcia (stopnie, ze znakiem obrotu) dla podglądu; oś: X = wieko, Z = drzwi.
OPEN = {
	"toolbox": ("X", 110), "supply_crate": ("X", 105), "scavenger_bag": ("X", 120), "med_cabinet": ("Z", -105),
	"resistance_drop": ("X", 100), "ammo_crate": ("X", 105), "courier_case": ("X", 95), "floor_safe": ("Z", 100),
	"wall_safe": ("Z", 100), "vault": ("X", 95), "weapon_locker": ("Z", -110), "weapon_locker2": ("Z", 110),
}
IDS = ["toolbox", "supply_crate", "scavenger_bag", "med_cabinet", "resistance_drop", "ammo_crate", "courier_case",
	"floor_safe", "wall_safe", "vault", "weapon_locker"]


# --- materiały -----------------------------------------------------------------------------

def setup_materials() -> None:
	mk = kit.make_mat
	MAT["body_rust"] = mk("body_rust", "6f6760", 0.35, 0.6)
	MAT["body_sage"] = mk("body_sage", "7b8377", 0.0, 0.55)
	MAT["body_tarp"] = mk("body_tarp", "9c834f", 0.0, 0.85)
	MAT["body_white"] = mk("body_white", "cfd3d8", 0.05, 0.4)
	MAT["body_olive"] = mk("body_olive", "5e6043", 0.1, 0.6)
	MAT["body_steel"] = mk("body_steel", "74787e", 0.45, 0.45)
	MAT["body_gunmetal"] = mk("body_gunmetal", "4b4d50", 0.5, 0.5)
	MAT["dark_metal"] = mk("dark_metal", "2b2d31", 0.4, 0.55)
	MAT["dark_strap"] = mk("dark_strap", "4b3d2b", 0.0, 0.8)
	MAT["metal_bare"] = mk("metal_bare", "8c9097", 0.8, 0.35)
	MAT["paint_orange"] = mk("paint_orange", "d9692a", 0.0, 0.6)
	MAT["glow_orange"] = mk("glow_orange", "ff7a1f", 0.0, 0.3, emit=5.0)
	MAT["glow_cyan"] = mk("glow_cyan", "38e8ff", 0.0, 0.3, emit=5.0)
	MAT["glow_cross"] = mk("glow_cross", "ff5a26", 0.0, 0.3, emit=5.0)


# --- bryły ---------------------------------------------------------------------------------

def hull(points: list) -> bmesh.types.BMesh:
	bm = bmesh.new()
	for p in points:
		bm.verts.new(p)
	ret = bmesh.ops.convex_hull(bm, input=bm.verts[:], use_existing_faces=False)
	junk = list({v for v in ret["geom_interior"] + ret["geom_unused"] if isinstance(v, bmesh.types.BMVert)})
	if junk:
		bmesh.ops.delete(bm, geom=junk, context="VERTS")
	bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.0), verts=bm.verts[:], edges=bm.edges[:])
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return bm


def corners(c: tuple, s: tuple) -> list:
	return [(c[0] + sx * s[0] / 2, c[1] + sy * s[1] / 2, c[2] + sz * s[2] / 2)
		for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]


def cbox(c: tuple, s: tuple, ch: float = 0.0) -> bmesh.types.BMesh:
	"""Prostopadłościan ze ściętymi wszystkimi krawędziami i narożnikami (ch = szerokość ścięcia)."""
	if ch <= 0.0:
		return kit.bm_box(c, s)
	ch = min(ch, min(s) * 0.45)
	d = 2 * ch
	pts = corners(c, (s[0], s[1] - d, s[2] - d)) + corners(c, (s[0] - d, s[1], s[2] - d)) \
		+ corners(c, (s[0] - d, s[1] - d, s[2]))
	return hull(pts)


def vbox(c: tuple, s: tuple, ch: float) -> bmesh.types.BMesh:
	"""Prostopadłościan ze ściętymi tylko pionowymi krawędziami."""
	x, y, z = c
	hx, hy = s[0] / 2, s[1] / 2
	ol = [(x - hx + ch, y - hy), (x + hx - ch, y - hy), (x + hx, y - hy + ch), (x + hx, y + hy - ch),
		(x + hx - ch, y + hy), (x - hx + ch, y + hy), (x - hx, y + hy - ch), (x - hx, y - hy + ch)]
	return hull([(px, py, z - s[2] / 2) for px, py in ol] + [(px, py, z + s[2] / 2) for px, py in ol])


def ybox(c: tuple, s: tuple, ch: float) -> bmesh.types.BMesh:
	"""Prostopadłościan ze ściętymi krawędziami równoległymi do Y (obrys z przodu = ośmiokąt)."""
	x, y, z = c
	hx, hz = s[0] / 2, s[2] / 2
	ol = [(x - hx + ch, z - hz), (x + hx - ch, z - hz), (x + hx, z - hz + ch), (x + hx, z + hz - ch),
		(x + hx - ch, z + hz), (x - hx + ch, z + hz), (x - hx, z + hz - ch), (x - hx, z - hz + ch)]
	return kit.bm_prism_y(ol, y - s[1] / 2, y + s[1] / 2)


def xbox(c: tuple, s: tuple, ch: float) -> bmesh.types.BMesh:
	"""Prostopadłościan ze ściętymi krawędziami równoległymi do X (obrys z boku = ośmiokąt)."""
	x, y, z = c
	hy, hz = s[1] / 2, s[2] / 2
	ol = [(y - hy + ch, z - hz), (y + hy - ch, z - hz), (y + hy, z - hz + ch), (y + hy, z + hz - ch),
		(y + hy - ch, z + hz), (y - hy + ch, z + hz), (y - hy, z + hz - ch), (y - hy, z - hz + ch)]
	return kit.bm_prism_x(ol, x - s[0] / 2, x + s[0] / 2)


def cyl(p0: tuple, p1: tuple, r: float, segs: int = 10) -> bmesh.types.BMesh:
	return kit.bm_cyl(p0, p1, r, segs)


def raw_object(bm: bmesh.types.BMesh, name: str) -> bpy.types.Object:
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	o = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(o)
	return o


def piece(bm: bmesh.types.BMesh, mat: str, bevel: float = 0.0, cut: list = None,
		angle: float = 35.0) -> bpy.types.Object:
	"""Kawałek: opcjonalne wycięcia (lista (środek, rozmiar)), fazka, ważone normalne."""
	me = bpy.data.meshes.new(mat)
	bm.to_mesh(me)
	bm.free()
	me.materials.append(MAT[mat])
	me.use_auto_smooth = True
	me.auto_smooth_angle = math.radians(angle)
	for p in me.polygons:
		p.use_smooth = True
	o = bpy.data.objects.new(mat, me)
	bpy.context.scene.collection.objects.link(o)
	cutters = []
	for c, s in (cut or []):
		k = raw_object(kit.bm_box(c, s), "cutter")
		cutters.append(k)
		b = o.modifiers.new("cut", "BOOLEAN")
		b.operation = "DIFFERENCE"
		b.object = k
		b.solver = "EXACT"
	if bevel > 0.0:
		b = o.modifiers.new("bevel", "BEVEL")
		b.width = bevel
		b.segments = 1
		b.limit_method = "ANGLE"
		b.angle_limit = math.radians(angle)
		b.harden_normals = True
		b.use_clamp_overlap = True
	w = o.modifiers.new("wnormal", "WEIGHTED_NORMAL")
	w.keep_sharp = True
	w.weight = 50
	kit.bake(o)
	for k in cutters:
		bpy.data.objects.remove(k, do_unlink=True)
	return o


class Parts(list):
	"""Lista kawałków z krótkimi dopisywaczami."""

	def add(self, bm: bmesh.types.BMesh, mat: str, bevel: float = 0.0, cut: list = None) -> None:
		self.append(piece(bm, mat, bevel, cut))

	def box(self, c: tuple, s: tuple, mat: str, ch: float = 0.0, bevel: float = 0.0, cut: list = None) -> None:
		self.add(cbox(c, s, ch), mat, bevel, cut)


def finish(parts: list, name: str, origin: tuple = (0.0, 0.0, 0.0)) -> bpy.types.Object:
	o = kit.merge(parts, name, origin)
	o.data.use_auto_smooth = True
	o.data.auto_smooth_angle = math.radians(35)
	return o


# --- wspólne detale --------------------------------------------------------------------------

def side_handles(p: Parts, half_x: float, z: float, w: float = 0.16, mat_bar: str = "metal_bare",
		depth: float = 0.035, y: float = 0.0) -> None:
	"""Uchwyty w kształcie U na bokach ±X: ciemne podkładki + pręt."""
	for s in (-1, 1):
		x = s * half_x
		for t in (-1, 1):
			p.box((x + s * 0.008, y + t * w / 2, z), (0.016, 0.03, 0.04), "dark_metal", 0.004)
			p.add(cyl((x, y + t * w / 2, z), (x + s * depth, y + t * w / 2, z), 0.009, 8), mat_bar)
		p.add(cyl((x + s * depth, y - w / 2 - 0.009, z), (x + s * depth, y + w / 2 + 0.009, z), 0.011, 8), mat_bar)


def corner_caps(p: Parts, hx: float, hy: float, z0: float, z1: float, size: float, mat: str = "dark_metal",
		ch: float = 0.01) -> None:
	"""Ciemne narożniki (wystają lekko poza bryłę)."""
	for sx in (-1, 1):
		for sy in (-1, 1):
			p.box((sx * hx, sy * hy, (z0 + z1) / 2), (size, size, z1 - z0), mat, ch)


def front_band(p: Parts, x: float, hy: float, z0: float, z1: float, w: float, mat: str, t: float = 0.012,
		top: bool = False, back: bool = True) -> None:
	"""Pionowy pas (żebro) przez przód, tył i opcjonalnie górę."""
	p.box((x, hy + t / 2, (z0 + z1) / 2), (w, t, z1 - z0), mat, 0.003)
	if back:
		p.box((x, -hy - t / 2, (z0 + z1) / 2), (w, t, z1 - z0), mat, 0.003)
	if top:
		p.box((x, 0.0, z1 + t / 2), (w, 2 * hy + 2 * t, t), mat, 0.003)


def rivets(p: Parts, pts: list, axis: str, r: float = 0.008, h: float = 0.006, mat: str = "dark_metal") -> None:
	bms = []
	for x, y, z in pts:
		d = {"y": (0, h, 0), "-y": (0, -h, 0), "x": (h, 0, 0), "-x": (-h, 0, 0), "z": (0, 0, h)}[axis]
		bms.append(cyl((x, y, z), (x + d[0], y + d[1], z + d[2]), r, 6))
	p.add(kit.join(bms), mat)


def loot(name: str, pos: tuple) -> bpy.types.Object:
	return kit.empty(name + "_loot", pos)


# --- rząd 1: zwykłe (miasto) ------------------------------------------------------------------

def build_toolbox() -> list:
	b, l = Parts(), Parts()
	hx, hy, zb = 0.24, 0.12, 0.19
	b.box((0, 0, zb / 2), (2 * hx, 2 * hy, zb), "body_rust", 0.008, 0.004, cut=[((0, 0, 0.13), (0.44, 0.2, 0.2))])
	corner_caps(b, hx - 0.008, hy - 0.008, 0.0, 0.05, 0.04)
	corner_caps(b, hx - 0.008, hy - 0.008, zb - 0.035, zb, 0.036)
	side_handles(b, hx, 0.12, w=0.11, depth=0.022)
	b.box((0, hy + 0.004, zb - 0.03), (0.07, 0.01, 0.05), "dark_metal", 0.003)
	b.box((0, 0, 0.012), (0.42, 0.18, 0.02), "dark_metal")  # dno wnętrza
	# wieko: skrzynka z fazowaną górą, uchwyt, zaczep z lampką
	prof = [(-hy - 0.003, zb), (hy + 0.003, zb), (hy + 0.003, zb + 0.05), (hy - 0.022, zb + 0.075),
		(-hy + 0.022, zb + 0.075), (-hy - 0.003, zb + 0.05)]
	l.add(kit.bm_prism_x(prof, -hx - 0.003, hx + 0.003), "body_rust", 0.004,
		cut=[((0, 0, zb + 0.01), (0.44, 0.2, 0.06))])
	for sx in (-1, 1):
		l.box((sx * (hx - 0.01), 0, zb + 0.04), (0.03, 2 * hy + 0.014, 0.075), "dark_metal", 0.006)
		l.box((sx * 0.1, 0, zb + 0.083), (0.04, 0.05, 0.02), "dark_metal", 0.004)
		l.add(cyl((sx * 0.1, 0, zb + 0.08), (sx * 0.1, 0, zb + 0.125), 0.011, 8), "metal_bare")
	l.add(cyl((-0.111, 0, zb + 0.125), (0.111, 0, zb + 0.125), 0.013, 8), "metal_bare")
	l.box((0, hy + 0.009, zb - 0.005), (0.052, 0.012, 0.075), "metal_bare", 0.004)
	l.box((0, hy + 0.016, zb - 0.02), (0.022, 0.004, 0.034), "glow_orange")
	l.box((0, -hy - 0.006, zb + 0.005), (0.3, 0.012, 0.012), "dark_metal", 0.003)  # zawias
	body = finish(b, "toolbox_body")
	lid = finish(l, "toolbox_lid", (0, -hy, zb))
	return [body, lid, loot("toolbox", (0, 0, 0.32))]


def build_supply_crate() -> list:
	b, l = Parts(), Parts()
	hx, hy, zb, zt = 0.43, 0.26, 0.37, 0.5
	# lekko zwężona ku dołowi skrzynia z tworzywa
	pts = [(sx * (hx - 0.03), sy * (hy - 0.03), 0.0) for sx in (-1, 1) for sy in (-1, 1)]
	pts += [(sx * hx, sy * hy, zb) for sx in (-1, 1) for sy in (-1, 1)]
	shell = hull(pts)
	b.add(shell, "body_sage", 0.012, cut=[((0, 0, zb / 2 + 0.06), (2 * hx - 0.08, 2 * hy - 0.08, zb))])
	b.box((0, 0, zb - 0.03), (2 * hx + 0.016, 2 * hy + 0.016, 0.05), "body_sage", 0.012,
		cut=[((0, 0, zb), (2 * hx - 0.06, 2 * hy - 0.06, 0.2))])  # obrzeże
	for x in (-0.19, 0.19):
		front_band(b, x, hy - 0.012, 0.03, zb - 0.055, 0.07, "body_sage", 0.022)
	for sx in (-1, 1):  # żebra na bokach i stopki
		b.box((sx * (hx - 0.01), 0, 0.17), (0.025, 2 * hy - 0.1, 0.06), "body_sage", 0.008)
		for sy in (-1, 1):
			b.box((sx * (hx - 0.06), sy * (hy - 0.06), 0.012), (0.1, 0.1, 0.024), "dark_metal", 0.005)
	side_handles(b, hx - 0.01, 0.27, w=0.2, mat_bar="dark_metal", depth=0.03)
	for x in (-0.31, 0.31):
		b.box((x, hy + 0.008, zb - 0.05), (0.07, 0.02, 0.07), "dark_metal", 0.006)  # gniazda klamer
	b.box((0, 0, 0.065), (2 * hx - 0.1, 2 * hy - 0.1, 0.01), "dark_metal")
	# wieko z żebrami i klamrami
	l.box((0, 0, zb + 0.05), (2 * hx + 0.02, 2 * hy + 0.02, 0.1), "body_sage", 0.02, 0.006,
		cut=[((0, 0, zb + 0.005), (2 * hx - 0.06, 2 * hy - 0.06, 0.07))])
	l.box((0, 0, zt + 0.005), (2 * hx - 0.12, 2 * hy - 0.12, 0.02), "body_sage", 0.01, 0.004)
	for x in (-0.19, 0.19):
		l.box((x, 0, zt + 0.004), (0.07, 2 * hy + 0.035, 0.03), "body_sage", 0.01, 0.003)
	l.box((0, hy + 0.012, zb + 0.06), (0.16, 0.012, 0.028), "dark_metal", 0.004)  # wgłębienie na palce
	for x in (-0.31, 0.31):
		l.box((x, hy + 0.024, zb + 0.02), (0.07, 0.03, 0.1), "dark_metal", 0.008)
		l.box((x, hy + 0.04, zb + 0.02), (0.024, 0.005, 0.05), "glow_orange")
	body = finish(b, "supply_crate_body")
	lid = finish(l, "supply_crate_lid", (0, -hy - 0.01, zb))
	return [body, lid, loot("supply_crate", (0, 0, 0.6))]


def bag_section(x: float, hw: float, z1: float, r: float, z0: float = 0.0) -> list:
	"""Przekrój torby (płaszczyzna YZ) = zaokrąglony prostokąt; zwraca punkty 3D."""
	out = []
	for cy, cz, a0 in ((hw - r, z1 - r, 0), (-hw + r, z1 - r, 90), (-hw + r, z0 + r, 180), (hw - r, z0 + r, 270)):
		for k in range(4):
			a = math.radians(a0 + k * 30)
			out.append((x, cy + r * math.cos(a), cz + r * math.sin(a)))
	return out


def build_scavenger_bag() -> list:
	b, l = Parts(), Parts()
	zc = 0.3  # krawędź klapy
	secs = []
	for x, hw, h, r in ((-0.4, 0.13, 0.27, 0.09), (-0.37, 0.18, 0.34, 0.12), (-0.25, 0.2, 0.38, 0.14),
			(0.25, 0.2, 0.38, 0.14), (0.37, 0.18, 0.34, 0.12), (0.4, 0.13, 0.27, 0.09)):
		secs += bag_section(x, hw, h, r)
	b.add(hull(secs), "body_tarp", 0.0, cut=[((0, 0, zc + 0.25), (1.0, 0.5, 0.5)),
		((0, 0, zc), (0.62, 0.3, 0.3))])
	# klapa = wierzch torby nad zc
	top = []
	for x, hw, h, r in ((-0.37, 0.185, 0.345, 0.12), (-0.25, 0.205, 0.385, 0.14), (0.25, 0.205, 0.385, 0.14),
			(0.37, 0.185, 0.345, 0.12)):
		top += [pt for pt in bag_section(x, hw, h, r, zc - 0.2) if pt[2] >= zc - 0.001]
		top += [(x, -hw + 0.03, zc), (x, hw - 0.03, zc)]
	l.add(hull(top), "body_tarp", 0.0, cut=[((0, 0, zc - 0.02), (0.6, 0.3, 0.06))])
	l.add(cyl((-0.33, 0.0, 0.392), (0.33, 0.0, 0.392), 0.008, 6), "dark_strap")  # suwak
	# końce: ciemne denka z nitami, kółka D
	for s in (-1, 1):
		b.add(hull(bag_section(s * 0.405, 0.12, 0.26, 0.08, 0.01) + bag_section(s * 0.39, 0.14, 0.28, 0.09)),
			"dark_strap")
		b.add(cyl((s * 0.41, 0.0, 0.17), (s * 0.43, 0.0, 0.17), 0.035, 10), "dark_metal")
		rivets(b, [(s * 0.34, 0.2 - 0.02, 0.03 + 0.0 * k) for k in range(1)], "y")
	b.box((0, 0, 0.012), (0.66, 0.34, 0.024), "dark_strap", 0.008)  # wzmocnione dno
	rivets(b, [(x, 0.17, 0.03) for x in (-0.25, -0.12, 0.0, 0.12, 0.25)], "y", 0.009)
	# pasy wokół torby (część na korpusie, część na klapie)
	for x in (-0.17, 0.17):
		ring = bag_section(x - 0.025, 0.212, 0.392, 0.145) + bag_section(x + 0.025, 0.212, 0.392, 0.145)
		b.add(hull(ring), "dark_strap", cut=[((x, 0, 0.19), (0.1, 0.4, 0.38)), ((x, 0, zc + 0.25), (0.1, 0.6, 0.5))])
		l.add(hull(ring), "dark_strap", cut=[((x, 0, 0.19), (0.1, 0.4, 0.37)), ((x, 0, zc - 0.25), (0.1, 0.6, 0.5))])
	# pas zapinany z przodu z klamrą
	b.box((0, 0.205, 0.2), (0.05, 0.012, 0.2), "dark_strap", 0.003)
	l.box((0, 0.2, zc + 0.03), (0.05, 0.03, 0.08), "dark_strap", 0.004)
	b.box((0, 0.214, 0.22), (0.07, 0.012, 0.09), "metal_bare", 0.004, cut=[((0, 0.22, 0.22), (0.045, 0.05, 0.06))])
	b.box((0, 0.214, 0.22), (0.022, 0.006, 0.05), "glow_orange")
	# rączki: pasy z klapy w łuk nad torbą
	for y in (-0.06, 0.06):
		arc = []
		for k in range(7):
			t = k / 6
			x = -0.16 + 0.32 * t
			z = 0.39 + 0.12 * math.sin(math.pi * t)
			arc.append((x, y, z))
		for a, c in zip(arc, arc[1:]):
			l.add(kit.bm_beam(a, c, 0.035, 0.012, up=(0, 1, 0)), "dark_strap")
	# luźne pętle pasa na ramię zwisające z kółek na końcach
	for s in (-1, 1):
		pts = [(s * 0.43, -0.03, 0.17), (s * 0.455, -0.07, 0.07), (s * 0.455, 0.07, 0.07), (s * 0.43, 0.03, 0.17)]
		for a, c in zip(pts, pts[1:]):
			b.add(kit.bm_beam(a, c, 0.008, 0.03, up=(1, 0, 0)), "dark_strap")
	body = finish(b, "scavenger_bag_body")
	lid = finish(l, "scavenger_bag_lid", (0, -0.19, zc))
	return [body, lid, loot("scavenger_bag", (0, 0, 0.42))]


def build_med_cabinet() -> list:
	b, l = Parts(), Parts()
	hx, d, h = 0.25, 0.15, 0.65
	b.add(vbox((0, d / 2, h / 2), (2 * hx, d, h), 0.02), "body_white", 0.006,
		cut=[((0, d / 2 + 0.02, h / 2), (2 * hx - 0.05, d, h - 0.05))])
	b.box((0, d / 2 + 0.015, 0.32), (2 * hx - 0.05, d - 0.03, 0.012), "metal_bare")  # półka
	b.box((0, d / 2 + 0.015, 0.47), (2 * hx - 0.05, d - 0.03, 0.012), "metal_bare")
	b.box((0, 0.03, h / 2), (2 * hx - 0.06, 0.01, h - 0.06), "dark_metal")
	b.box((0.08, 0.075, 0.375), (0.14, 0.09, 0.1), "body_white", 0.01)  # apteczka w środku
	b.box((0.08, 0.121, 0.375), (0.035, 0.004, 0.012), "glow_cross")
	b.box((0.08, 0.121, 0.375), (0.012, 0.004, 0.035), "glow_cross")
	for sx in (-1, 1):  # uchwyty ścienne
		b.box((sx * 0.17, 0.008, h + 0.01), (0.05, 0.016, 0.05), "dark_metal", 0.004)
	# drzwi z ramką, świecącym krzyżem i klamką, zawiasy po lewej (+X)
	dz0, dz1, dy0, dy1 = 0.015, h - 0.015, d, d + 0.03
	l.add(vbox((0, (dy0 + dy1) / 2, h / 2), (2 * hx - 0.012, dy1 - dy0, dz1 - dz0), 0.012), "body_white", 0.006)
	l.add(ybox((0, dy1 + 0.003, h / 2), (2 * hx - 0.07, 0.008, dz1 - dz0 - 0.07), 0.02), "body_white", 0.003,
		cut=[((0, dy1 + 0.01, h / 2), (2 * hx - 0.1, 0.012, dz1 - dz0 - 0.1))])
	cz = 0.47
	l.box((0, dy1 + 0.004, cz), (0.12, 0.008, 0.04), "glow_cross", 0.004)
	l.box((0, dy1 + 0.004, cz), (0.04, 0.008, 0.12), "glow_cross", 0.004)
	l.box((-0.17, dy1 + 0.01, 0.33), (0.035, 0.02, 0.09), "dark_metal", 0.006)
	l.box((-0.17, dy1 + 0.022, 0.33), (0.016, 0.01, 0.07), "metal_bare", 0.003)
	for z in (0.1, 0.55):
		l.box((hx - 0.008, dy1 - 0.004, z), (0.03, 0.014, 0.06), "metal_bare", 0.003)
		rivets(l, [(hx - 0.012, dy1 + 0.003, z + t) for t in (-0.018, 0.018)], "y", 0.005, 0.004)
	body = finish(b, "med_cabinet_body")
	lid = finish(l, "med_cabinet_lid", (hx, dy1, 0.0))
	return [body, lid, loot("med_cabinet", (0, 0.2, 0.4))]


# --- rząd 2: lepsze ---------------------------------------------------------------------------

def build_resistance_drop() -> list:
	b, l = Parts(), Parts()
	hx, hy, zb, zt = 0.47, 0.37, 0.5, 0.68
	b.box((0, 0, zb / 2 + 0.02), (2 * hx, 2 * hy, zb - 0.04), "body_olive", 0.015, 0.006,
		cut=[((0, 0, zb / 2 + 0.1), (2 * hx - 0.08, 2 * hy - 0.08, zb))])
	b.box((0, 0, zb - 0.025), (2 * hx + 0.012, 2 * hy + 0.012, 0.05), "body_olive", 0.01,
		cut=[((0, 0, zb), (2 * hx - 0.06, 2 * hy - 0.06, 0.2))])
	b.box((0, 0, 0.1), (2 * hx - 0.08, 2 * hy - 0.08, 0.01), "dark_metal")
	# namalowany pomarańczowy pas dookoła + pionowy z przodu
	b.box((0, 0, 0.2), (2 * hx + 0.004, 2 * hy + 0.004, 0.08), "paint_orange",
		cut=[((0, 0, 0.2), (2 * hx - 0.02, 2 * hy - 0.02, 0.2))])
	b.box((0.18, hy + 0.001, 0.3), (0.06, 0.004, 0.36), "paint_orange")
	b.box((0.34, hy + 0.002, 0.13), (0.012, 0.004, 0.08), "paint_orange")
	# narożniki z gumy (dół), stopki
	for sx in (-1, 1):
		for sy in (-1, 1):
			b.add(cbox((sx * (hx - 0.03), sy * (hy - 0.03), 0.06), (0.12, 0.12, 0.12), 0.03), "dark_metal", 0.004)
	side_handles(b, hx, 0.3, w=0.2, depth=0.035)
	for x in (-0.25, 0.25):
		b.box((x, hy + 0.01, zb - 0.06), (0.07, 0.02, 0.07), "dark_metal", 0.006)
	# wieko: pas z ramką, świecące paski w kształcie L na górze, narożniki, ucho
	l.add(xbox((0, 0, zb + (zt - zb) / 2), (2 * hx + 0.01, 2 * hy + 0.01, zt - zb), 0.05), "body_olive", 0.006,
		cut=[((0, 0, zb + 0.02), (2 * hx - 0.07, 2 * hy - 0.07, 0.08))])
	for sx in (-1, 1):
		for sy in (-1, 1):
			l.add(cbox((sx * (hx - 0.03), sy * (hy - 0.03), zt - 0.06), (0.13, 0.13, 0.13), 0.035), "dark_metal",
				0.004)
	for x in (-0.18, 0.18):
		front_band(l, x, hy + 0.003, zb + 0.005, zt - 0.03, 0.05, "dark_metal", 0.012, back=True)
		l.box((x, 0, zt + 0.003), (0.05, 2 * hy - 0.08, 0.012), "dark_metal", 0.003)
	for sx in (-1, 1):  # pomarańczowe świecące L przy narożnikach
		l.box((sx * 0.22, 0.22, zt + 0.005), (0.13, 0.022, 0.01), "glow_orange")
		l.box((sx * 0.15, 0.27, zt + 0.005), (0.022, 0.08, 0.01), "glow_orange")
		l.box((sx * 0.22, -0.22, zt + 0.005), (0.13, 0.022, 0.01), "glow_orange")
		l.box((sx * 0.15, -0.27, zt + 0.005), (0.022, 0.08, 0.01), "glow_orange")
	l.box((0, hy + 0.012, zt - 0.06), (0.16, 0.006, 0.018), "glow_orange")
	for x in (-0.25, 0.25):
		l.box((x, hy + 0.012, zb + 0.02), (0.06, 0.024, 0.09), "dark_metal", 0.006)
		l.box((x, hy + 0.026, zb + 0.02), (0.02, 0.005, 0.04), "glow_orange")
	l.add(cyl((-0.33, -0.05, zt + 0.02), (-0.33, 0.05, zt + 0.02), 0.03, 8), "metal_bare")  # ucho
	body = finish(b, "resistance_drop_body")
	lid = finish(l, "resistance_drop_lid", (0, -hy - 0.005, zb))
	return [body, lid, loot("resistance_drop", (0, 0, 0.82))]


def build_ammo_crate() -> list:
	b, l = Parts(), Parts()
	hx, hy, zb, zt = 0.43, 0.24, 0.29, 0.44
	b.add(xbox((0, 0, zb / 2), (2 * hx, 2 * hy, zb), 0.03), "body_olive", 0.006,
		cut=[((0, 0, zb / 2 + 0.05), (2 * hx - 0.07, 2 * hy - 0.07, zb))])
	b.box((0, 0, 0.05), (2 * hx - 0.07, 2 * hy - 0.07, 0.01), "dark_metal")
	b.box((0, hy + 0.006, 0.05), (0.3, 0.012, 0.05), "dark_metal", 0.006)  # listwa u dołu
	for sx in (-1, 1):
		for x in (0.25, 0.36):
			front_band(b, sx * x, hy, 0.0, zb, 0.05, "dark_metal", 0.014)
			b.box((sx * x, 0, 0.007), (0.05, 2 * hy + 0.028, 0.014), "dark_metal")
		for sy in (-1, 1):
			b.add(cbox((sx * (hx - 0.02), sy * (hy - 0.02), 0.04), (0.08, 0.08, 0.08), 0.02), "dark_metal", 0.004)
	side_handles(b, hx, 0.17, w=0.18, depth=0.03)
	b.box((0, hy + 0.012, zb - 0.04), (0.2, 0.02, 0.05), "dark_metal", 0.006)
	for sx in (-1, 1):
		b.box((sx * 0.31, hy + 0.012, zb - 0.06), (0.03, 0.02, 0.09), "metal_bare", 0.004)
	# wieko: fazowane, pasy, zatrzask z dwiema pomarańczowymi lampkami
	prof = [(-hy - 0.006, zb), (hy + 0.006, zb), (hy + 0.006, zb + 0.09), (hy - 0.05, zt),
		(-hy + 0.05, zt), (-hy - 0.006, zb + 0.09)]
	l.add(kit.bm_prism_x(prof, -hx - 0.006, hx + 0.006), "body_olive", 0.006,
		cut=[((0, 0, zb + 0.01), (2 * hx - 0.07, 2 * hy - 0.07, 0.08))])
	for sx in (-1, 1):
		for x in (0.25, 0.36):
			lp = [(y, z + (0.012 if z > zb else 0)) for y, z in prof]
			lp = [(y * 1.04 if z < zt else y, z) for y, z in lp]
			l.add(kit.bm_prism_x(lp, sx * x - 0.025, sx * x + 0.025), "dark_metal", 0.004,
				cut=[((sx * x, 0, zb + 0.01), (0.06, 2 * hy - 0.02, 0.1))])
		for sy in (-1, 1):
			l.add(cbox((sx * (hx - 0.02), sy * (hy - 0.025), zb + 0.06), (0.08, 0.08, 0.1), 0.02), "dark_metal",
				0.004)
	l.add(ybox((0, hy + 0.012, zb + 0.045), (0.2, 0.03, 0.08), 0.015), "dark_metal", 0.004)
	for z in (zb + 0.03, zb + 0.06):
		l.box((0, hy + 0.028, z), (0.15, 0.006, 0.014), "glow_orange")
	body = finish(b, "ammo_crate_body")
	lid = finish(l, "ammo_crate_lid", (0, -hy - 0.006, zb))
	return [body, lid, loot("ammo_crate", (0, 0, 0.55))]


def build_courier_case() -> list:
	b, l = Parts(), Parts()
	hx, hy, zb, zt = 0.36, 0.24, 0.14, 0.29
	b.add(vbox((0, 0, zb / 2), (2 * hx, 2 * hy, zb), 0.06), "body_white", 0.008,
		cut=[((0, 0, zb / 2 + 0.03), (2 * hx - 0.06, 2 * hy - 0.06, zb))])
	b.box((0, 0, 0.036), (2 * hx - 0.06, 2 * hy - 0.06, 0.01), "dark_metal")
	b.add(vbox((0, 0, zb - 0.015), (2 * hx + 0.012, 2 * hy + 0.012, 0.03), 0.065), "dark_metal", 0.004,
		cut=[((0, 0, zb), (2 * hx - 0.05, 2 * hy - 0.05, 0.1))])  # uszczelka/obrzeże
	for sx in (-1, 1):  # ciemne opaski przy końcach i gumowe stopki
		b.add(vbox((sx * 0.26, 0, zb / 2 - 0.005), (0.06, 2 * hy + 0.014, zb - 0.01), 0.06), "dark_metal", 0.004,
			cut=[((sx * 0.26, 0, zb), (0.1, 2 * hy - 0.04, 0.2))])
		for sy in (-1, 1):
			b.box((sx * (hx - 0.05), sy * (hy - 0.05), 0.008), (0.07, 0.07, 0.016), "dark_metal", 0.004)
	# rączka z przodu (walizka leży na plecach)
	for x in (-0.11, 0.11):
		b.box((x, hy + 0.02, 0.075), (0.03, 0.04, 0.05), "dark_metal", 0.006)
	b.add(xbox((0, hy + 0.05, 0.075), (0.25, 0.025, 0.035), 0.01), "dark_metal", 0.003)
	for sx in (-1, 1):  # zatrzaski z cyjanowymi lampkami
		b.box((sx * 0.26, hy + 0.012, zb - 0.025), (0.04, 0.02, 0.05), "metal_bare", 0.004)
	l.add(vbox((0, 0, (zb + zt) / 2), (2 * hx, 2 * hy, zt - zb), 0.06), "body_white", 0.012,
		cut=[((0, 0, zb + 0.02), (2 * hx - 0.06, 2 * hy - 0.06, 0.08))])
	l.add(vbox((0, 0, zt + 0.004), (2 * hx - 0.16, 2 * hy - 0.14, 0.012), 0.04), "body_white", 0.004)
	for sx in (-1, 1):
		l.add(vbox((sx * 0.26, 0, (zb + zt) / 2 + 0.005), (0.06, 2 * hy + 0.014, zt - zb + 0.008), 0.06),
			"dark_metal", 0.004, cut=[((sx * 0.26, 0, zb), (0.1, 2 * hy - 0.04, 0.2))])
		l.box((sx * 0.26, hy + 0.015, zb + 0.03), (0.03, 0.02, 0.05), "dark_metal", 0.004)
		l.box((sx * 0.26, hy + 0.026, zb + 0.035), (0.012, 0.004, 0.028), "glow_cyan")
		l.box((sx * 0.18, 0.0, zt + 0.0105), (0.01, 0.16, 0.003), "dark_metal")
	l.add(ybox((0, hy + 0.01, zb + 0.035), (0.13, 0.03, 0.06), 0.012), "dark_metal", 0.004)  # zamek
	l.box((0, hy + 0.026, zb + 0.035), (0.08, 0.006, 0.028), "glow_cyan")
	body = finish(b, "courier_case_body")
	lid = finish(l, "courier_case_lid", (0, -hy, zb))
	return [body, lid, loot("courier_case", (0, 0, 0.4))]


# --- rząd 3: rzadkie (posterunki wroga) --------------------------------------------------------

def build_floor_safe() -> list:
	b, l = Parts(), Parts()
	hx, y0, y1, h = 0.35, -0.35, 0.32, 0.8
	b.box((0, (y0 + y1) / 2, h / 2), (2 * hx, y1 - y0, h), "body_gunmetal", 0.012, 0.004,
		cut=[((0, 0.05, h / 2), (0.5, 0.6, 0.6))])
	b.box((0, -0.24, h / 2), (0.5, 0.01, 0.6), "dark_metal")
	b.box((0, 0.0, 0.22), (0.5, 0.5, 0.012), "metal_bare")  # półka
	# ciemne kątowniki na krawędziach z nitami
	for sx in (-1, 1):
		for sy, yy in ((-1, y0), (1, y1)):
			b.box((sx * (hx - 0.03), yy - sy * 0.03 + sy * 0.006, h / 2), (0.072, 0.072, h + 0.008), "dark_metal",
				0.006, cut=[((sx * (hx - 0.03) - sx * 0.012, yy - sy * 0.042, h / 2), (0.072, 0.072, h + 0.1))])
		for yy in (y0, y1):
			pass
	for z in (0.0, h):  # obwiednia górna i dolna z przodu
		zz = 0.03 if z == 0.0 else h - 0.03
		b.box((0, y1 + 0.004, zz), (2 * hx - 0.06, 0.02, 0.06), "dark_metal", 0.004)
		b.box((0, y0 - 0.004, zz), (2 * hx - 0.06, 0.02, 0.06), "dark_metal", 0.004)
	rivets(b, [(sx * (hx - 0.03), y1 + 0.012, z) for sx in (-1, 1) for z in (0.06, 0.25, 0.55, 0.74)], "y")
	rivets(b, [(x, y1 + 0.014, z) for x in (-0.15, 0.0, 0.15) for z in (0.03, h - 0.03)], "y")
	# drzwi: płyta z ramą, czytnik kart, pokrętło; zawiasy po prawej (-X)
	dz0, dz1, dx = 0.08, h - 0.08, 0.27
	l.box((0, y1 + 0.025, h / 2), (2 * dx, 0.05, dz1 - dz0), "body_gunmetal", 0.01, 0.004)
	l.box((0, y1 + 0.055, h / 2), (2 * dx - 0.08, 0.012, dz1 - dz0 - 0.08), "body_gunmetal", 0.006, 0.003)
	rivets(l, [(sx * (dx - 0.022), y1 + 0.05, z) for sx in (-1, 1) for z in (dz0 + 0.03, 0.4, dz1 - 0.03)], "y")
	l.add(ybox((0.03, y1 + 0.065, 0.4), (0.26, 0.02, 0.15), 0.025), "body_steel", 0.004)
	l.box((-0.03, y1 + 0.078, 0.4), (0.05, 0.016, 0.1), "dark_metal", 0.005)
	l.box((-0.03, y1 + 0.087, 0.4), (0.022, 0.004, 0.075), "glow_orange")
	l.add(cyl((0.07, y1 + 0.07, 0.4), (0.07, y1 + 0.095, 0.4), 0.042, 16), "metal_bare")
	l.add(cyl((0.07, y1 + 0.095, 0.4), (0.07, y1 + 0.103, 0.4), 0.028, 16), "dark_metal")
	l.box((0.07, y1 + 0.104, 0.427), (0.006, 0.004, 0.014), "metal_bare")
	for z in (0.2, 0.6):  # zawiasy na krawędzi drzwi (prawa strona patrząc z przodu = -X)
		l.add(cyl((-dx - 0.01, y1 + 0.05, z - 0.06), (-dx - 0.01, y1 + 0.05, z + 0.06), 0.022, 8), "dark_metal")
		l.box((-dx + 0.03, y1 + 0.052, z), (0.07, 0.01, 0.09), "dark_metal", 0.003)
	body = finish(b, "floor_safe_body")
	lid = finish(l, "floor_safe_lid", (-dx - 0.01, y1 + 0.05, 0.0))
	return [body, lid, loot("floor_safe", (0, 0.1, 0.45))]


def build_wall_safe() -> list:
	b, l = Parts(), Parts()
	hx, d, h = 0.3, 0.2, 0.6
	b.add(ybox((0, d / 2, h / 2), (2 * hx, d, h), 0.07), "body_steel", 0.008,
		cut=[((0, d / 2 + 0.03, h / 2), (0.4, d, 0.4))])
	b.box((0, 0.035, h / 2), (0.4, 0.01, 0.4), "dark_metal")
	b.add(ybox((0, d + 0.005, h / 2), (0.5, 0.012, 0.5), 0.06), "body_steel", 0.003,
		cut=[((0, d, h / 2), (0.42, 0.1, 0.42))])  # rama otworu
	b.box((0, d / 2 + 0.02, 0.2), (0.4, d - 0.04, 0.01), "metal_bare")
	# drzwi: ośmiokątne, panel z klawiaturą (cyjan), pokrętło po lewej, zawiasy po prawej (-X)
	dx, dy0, dy1 = 0.21, d, d + 0.04
	l.add(ybox((0, (dy0 + dy1) / 2, h / 2), (2 * dx, dy1 - dy0, 2 * dx), 0.05), "body_steel", 0.006)
	l.add(ybox((0, dy1 + 0.004, h / 2), (2 * dx - 0.06, 0.008, 2 * dx - 0.06), 0.035), "body_steel", 0.003,
		cut=[((0, dy1 + 0.01, h / 2), (2 * dx - 0.09, 0.012, 2 * dx - 0.09))])
	px, pz = 0.04, h / 2
	l.box((px, dy1 + 0.008, pz), (0.11, 0.016, 0.16), "dark_metal", 0.008, 0.002)
	l.box((px, dy1 + 0.017, pz + 0.045), (0.08, 0.004, 0.035), "glow_cyan")
	for i in range(3):
		for j in range(3):
			l.box((px - 0.024 + i * 0.024, dy1 + 0.017, pz - 0.0 - j * 0.022), (0.014, 0.004, 0.012), "glow_cyan")
	l.box((px, dy1 + 0.0165, pz - 0.068), (0.08, 0.003, 0.004), "glow_cyan")
	l.box((px + 0.06, dy1 + 0.003, pz - 0.075), (0.004, 0.006, 0.06), "glow_cyan")  # ścieżki obwodu
	l.add(ybox((0.13, dy1 + 0.012, pz), (0.06, 0.025, 0.09), 0.012), "dark_metal", 0.003)
	l.add(cyl((0.13, dy1 + 0.024, pz), (0.13, dy1 + 0.04, pz), 0.028, 12), "metal_bare")
	l.box((0.13, dy1 + 0.045, pz), (0.012, 0.012, 0.05), "dark_metal", 0.003)
	for z in (pz - 0.12, pz + 0.12):
		l.box((-dx - 0.005, dy1 - 0.008, z), (0.04, 0.024, 0.07), "dark_metal", 0.005)
	body = finish(b, "wall_safe_body")
	lid = finish(l, "wall_safe_lid", (-dx - 0.01, dy1, 0.0))
	return [body, lid, loot("wall_safe", (0, 0.2, 0.32))]


def build_vault() -> list:
	b, l = Parts(), Parts()
	hx, hy, zb, zt = 0.78, 0.44, 0.5, 0.83
	b.add(xbox((0, 0, zb / 2 + 0.06), (2 * hx, 2 * hy, zb - 0.12), 0.05), "body_white", 0.01,
		cut=[((0, 0, zb / 2 + 0.16), (2 * hx - 0.1, 2 * hy - 0.1, zb))])
	b.add(xbox((0, 0, 0.07), (2 * hx - 0.06, 2 * hy - 0.06, 0.14), 0.04), "dark_metal", 0.006)  # cokół
	b.box((0, 0, 0.18), (2 * hx - 0.1, 2 * hy - 0.1, 0.01), "dark_metal")
	b.box((0, 0, zb - 0.01), (2 * hx + 0.008, 2 * hy + 0.008, 0.02), "dark_metal", 0.004,
		cut=[((0, 0, zb), (2 * hx - 0.08, 2 * hy - 0.08, 0.1))])
	b.box((0, 0, zb - 0.035), (2 * hx + 0.012, 2 * hy + 0.012, 0.012), "glow_cyan",
		cut=[((0, 0, zb), (2 * hx - 0.04, 2 * hy - 0.04, 0.1))])  # świecący szew
	for sx in (-1, 1):
		for sy in (-1, 1):  # białe narożniki-zderzaki z ciemnym spodem
			b.add(cbox((sx * (hx - 0.06), sy * (hy - 0.06), 0.12), (0.16, 0.16, 0.24), 0.04), "body_white", 0.006)
			b.add(cbox((sx * (hx - 0.06), sy * (hy - 0.06), 0.03), (0.17, 0.17, 0.06), 0.02), "dark_metal", 0.004)
		for x in (0.36, 0.5):  # ciemne opaski
			front_band(b, sx * x, hy, 0.12, zb - 0.02, 0.07, "dark_metal", 0.016)
		b.box((sx * 0.43, hy + 0.017, 0.33), (0.2, 0.006, 0.02), "glow_cyan")
	side_handles(b, hx, 0.33, w=0.24, depth=0.04, mat_bar="dark_metal")
	b.add(ybox((0, hy + 0.012, 0.12), (0.5, 0.024, 0.1), 0.03), "dark_metal", 0.004)
	for sx in (-1, 1):
		b.box((sx * 0.43, hy + 0.025, zb - 0.06), (0.06, 0.03, 0.1), "dark_metal", 0.006)
	# wieko: fazowane, opaski, panel z wyświetlaczem, cyjanowe paski na górze
	prof = [(-hy, zb), (hy, zb), (hy, zb + 0.18), (hy - 0.12, zt), (-hy + 0.12, zt), (-hy, zb + 0.18)]
	l.add(kit.bm_prism_x(prof, -hx, hx), "body_white", 0.012,
		cut=[((0, 0, zb + 0.02), (2 * hx - 0.1, 2 * hy - 0.1, 0.1))])
	for sx in (-1, 1):
		for x in (0.36, 0.5):
			bp = [(y * 1.04 if z < zt else y, z + (0.014 if z > zb else 0.0)) for y, z in prof]
			l.add(kit.bm_prism_x(bp, sx * x - 0.035, sx * x + 0.035), "dark_metal", 0.004,
				cut=[((sx * x, 0, zb + 0.01), (0.1, 2 * hy - 0.04, 0.2))])
		l.box((sx * 0.6, 0.0, zt + 0.004), (0.14, 0.035, 0.01), "glow_cyan")
		l.box((sx * 0.6, 0.22, zt - 0.05), (0.14, 0.04, 0.01), "glow_cyan")
		l.add(cbox((sx * (hx - 0.06), hy - 0.06, zt - 0.1), (0.16, 0.16, 0.2), 0.05), "body_white", 0.006)
		l.add(cbox((sx * (hx - 0.06), -hy + 0.06, zt - 0.1), (0.16, 0.16, 0.2), 0.05), "body_white", 0.006)
		l.box((sx * 0.43, hy + 0.024, zb + 0.03), (0.06, 0.03, 0.09), "dark_metal", 0.006)
		l.box((sx * 0.43, hy + 0.04, zb + 0.035), (0.02, 0.004, 0.05), "glow_cyan")
	l.box((0, 0, zt + 0.004), (0.3, 0.06, 0.01), "glow_cyan")
	# panel z przodu wieka (na fazie)
	m = Matrix.Translation((0, hy - 0.055, zb + 0.24)) @ Matrix.Rotation(math.atan2(0.12, 0.15), 4, "X")
	pan = kit.xform(cbox((0, 0, 0), (0.3, 0.02, 0.1), 0.008), m)
	l.add(pan, "dark_metal", 0.003)
	for i, w in enumerate((0.1, 0.05, 0.07)):
		l.add(kit.xform(kit.bm_box((-0.09 + i * 0.07 + w / 2 - 0.02, 0.012, 0.01 - 0.0), (w, 0.004, 0.03)), m),
			"glow_cyan")
	body = finish(b, "vault_body")
	lid = finish(l, "vault_lid", (0, -hy, zb))
	return [body, lid, loot("vault", (0, 0, 0.95))]


def build_weapon_locker() -> list:
	b, l1, l2 = Parts(), Parts(), Parts()
	hx, y0, y1, z0, h = 0.45, -0.25, 0.21, 0.06, 1.9
	b.add(vbox((0, (y0 + y1) / 2, (z0 + h) / 2), (2 * hx, y1 - y0, h - z0), 0.03), "body_steel", 0.008,
		cut=[((0, 0.04, (z0 + h) / 2), (2 * hx - 0.06, y1 - y0, h - z0 - 0.08))])
	b.box((0, (y0 + y1) / 2, z0 + 0.02), (2 * hx - 0.06, y1 - y0 - 0.04, 0.04), "dark_metal", 0.004)  # podstawa
	for sx in (-1, 1):
		for sy in (-1, 1):
			b.box((sx * (hx - 0.06), (y0 + y1) / 2 + sy * 0.16, z0 / 2), (0.08, 0.06, z0), "dark_metal", 0.006)
		for i in range(6):  # żaluzje z boku u góry i u dołu
			for zz in (1.6, 0.25):
				b.box((sx * (hx + 0.002), -0.02, zz + i * 0.028), (0.006, 0.18, 0.012), "dark_metal")
	b.box((0, y0 + 0.03, (z0 + h) / 2), (2 * hx - 0.07, 0.01, h - z0 - 0.1), "dark_metal")
	b.box((0, y0 + 0.08, 1.35), (2 * hx - 0.07, 0.1, 0.03), "metal_bare", 0.004)  # półka
	for x in (-0.25, -0.08, 0.09, 0.26):  # stojak na broń: grzebień u dołu
		b.box((x, y0 + 0.11, 0.2), (0.025, 0.12, 0.1), "dark_metal", 0.004)
	b.box((0, y0 + 0.05, 1.15), (2 * hx - 0.07, 0.04, 0.05), "dark_metal", 0.004)
	b.box((0, y1 - 0.004, h - 0.02), (2 * hx - 0.02, 0.012, 0.04), "dark_metal", 0.004)
	# dwoje drzwi: lewe (+X, patrząc od przodu) = lid, prawe (-X) = lid2
	dz0, dz1, dt = 0.1, h - 0.06, 0.03
	gap = 0.004
	for s, p in ((1, l1), (-1, l2)):
		xa, xb = s * gap, s * (hx - 0.008)
		xc, w = (xa + xb) / 2, abs(xb - xa)
		p.box((xc, y1 + dt / 2, (dz0 + dz1) / 2), (w, dt, dz1 - dz0), "body_steel", 0.006, 0.003)
		# wytłoczenia: górny i dolny panel z fazowanymi narożnikami + ukośne żebra
		for zc, hh in ((1.42, 0.62), (0.55, 0.7)):
			p.add(ybox((xc + s * 0.02, y1 + dt + 0.004, zc), (w - 0.1, 0.008, hh), 0.08), "body_gunmetal", 0.003,
				cut=[((xc + s * 0.02, y1 + dt + 0.01, zc), (w - 0.14, 0.012, hh - 0.04))])
		p.add(ybox((xc + s * 0.03, y1 + dt + 0.005, 0.98), (w - 0.14, 0.01, 0.12), 0.04), "body_steel", 0.003)
		p.box((s * 0.045, y1 + dt + 0.006, 1.2), (0.018, 0.004, 0.42), "glow_cyan")  # pionowe paski
		p.box((s * 0.045, y1 + dt + 0.006, 0.72), (0.018, 0.004, 0.36), "glow_cyan")
		p.box((s * 0.045, y1 + dt + 0.003, 0.98), (0.04, 0.008, 0.1), "dark_metal", 0.004)  # rączka
		for zz in (0.35, 1.6):
			p.box((xb + s * 0.004, y1 + dt + 0.002, zz), (0.03, 0.012, 0.11), "dark_metal", 0.003)
			p.add(cyl((xb + s * 0.006, y1 + dt + 0.012, zz - 0.06), (xb + s * 0.006, y1 + dt + 0.012, zz + 0.06),
				0.012, 8), "metal_bare")
	body = finish(b, "weapon_locker_body")
	hz = y1 + dt + 0.012
	lid = finish(l1, "weapon_locker_lid", (hx - 0.002, hz, 0.0))
	lid2 = finish(l2, "weapon_locker_lid2", (-hx + 0.002, hz, 0.0))
	return [body, lid, lid2, loot("weapon_locker", (0, 0.1, 1.0))]


BUILDERS = [build_toolbox, build_supply_crate, build_scavenger_bag, build_med_cabinet, build_resistance_drop,
	build_ammo_crate, build_courier_case, build_floor_safe, build_wall_safe, build_vault, build_weapon_locker]


def build() -> list:
	setup_materials()
	objs = []
	for f in BUILDERS:
		objs += f()
	return objs


# --- podgląd -----------------------------------------------------------------------------------

# Rozkład jak w koncepcie J15 (wiersz, kolumna); odstęp siatki w metrach.
LAYOUT = [(0, 0), (0, 1), (0, 2), (0, 3), (1, 0), (1, 1), (1, 2), (2, 0), (2, 1), (2, 2), (2, 3)]


def render(out_dir: str) -> None:
	os.makedirs(out_dir, exist_ok=True)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_EEVEE"
	sc.eevee.taa_render_samples = 16
	sc.eevee.use_bloom = True
	sc.eevee.bloom_intensity = 0.03
	sc.view_settings.view_transform = "Filmic"
	sc.view_settings.look = "Medium High Contrast"
	world = bpy.data.worlds.new("w")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.52, 0.56, 1.0)
	world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
	sc.world = world
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	sun.data.energy = 3.5
	sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(30))
	sc.collection.objects.link(sun)
	floor = raw_object(kit.bm_box((0, 0, -0.01), (40, 40, 0.02)), "floor")
	floor.data.materials.append(kit.make_mat("floor", "9a9ca0", 0.0, 0.8))
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	sc.collection.objects.link(cam)
	sc.camera = cam
	groups = {}
	for o in bpy.data.objects:
		for cid in IDS:
			if o.name.startswith(cid + "_"):
				groups.setdefault(cid, []).append(o)
	# każdy pojemnik osobno: zamknięty i otwarty obok siebie, widok 3/4 z przodu
	sc.render.resolution_x, sc.render.resolution_y = 900, 600
	cam.data.angle = math.radians(32)
	for cid in IDS:
		objs = groups[cid]
		for o in bpy.data.objects:
			if o.type == "MESH" and o.name != "floor":
				o.hide_render = o not in objs
		for o in objs:
			o["home"] = tuple(o.location)
		size = max(o.dimensions.length for o in objs if o.type == "MESH")
		wall = cid in ("med_cabinet", "wall_safe")
		for opened in (False, True):
			for o in objs:
				o.location = Vector(o["home"])
				o.rotation_euler = (0, 0, 0)
				key = cid + ("2" if o.name.endswith("_lid2") else "")
				if opened and (o.name.endswith("_lid") or o.name.endswith("_lid2")):
					axis, ang = OPEN[key]
					o.rotation_euler[0 if axis == "X" else 2] = math.radians(ang)
			bbox = [o.matrix_world @ Vector(c) for o in objs if o.type == "MESH" for c in o.bound_box]
			sc.frame_set(0)
			bpy.context.view_layer.update()
			bbox = [o.matrix_world @ Vector(c) for o in objs if o.type == "MESH" for c in o.bound_box]
			lo = Vector((min(v.x for v in bbox), min(v.y for v in bbox), min(v.z for v in bbox)))
			hi = Vector((max(v.x for v in bbox), max(v.y for v in bbox), max(v.z for v in bbox)))
			c = (lo + hi) / 2
			a, e = math.radians(-35 if not wall else -30), math.radians(28 if not wall else 15)
			d = Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e)))
			cam.location = c + d * size * 2.3
			cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
			sc.render.filepath = os.path.join(out_dir, f"{cid}_{'open' if opened else 'closed'}.png")
			bpy.ops.render.render(write_still=True)
		for o in objs:
			o.location = Vector(o["home"])
			o.rotation_euler = (0, 0, 0)


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	kit.reset_scene()
	MAT.clear()
	objs = build()
	kit.export(objs, out)
	for o in objs:
		if o.type == "MESH":
			print(f"  {o.name:22s} size={tuple(round(v, 3) for v in o.dimensions)}")
	if "--render" in argv:
		render(argv[argv.index("--render") + 1])


if __name__ == "__main__":
	main()

"""Buduje model katany (widok FPP i rzut) wg konceptu E6 (E6_katana_ortho_v2.jpg).

    blender -b -P tools/blender/build_katana.py -- [--out plik.glb] [--render katalog] [--blend plik.blend]

Układ jak w build_ar7.py: +Y = do przodu (sztych), +Z = w górę (grzbiet ostrza, krawędź tnąca w -Z), +X = prawa
strona; origin na osi rękojeści w przedniej ścianie tsuby. Eksport glTF zamienia to na układ Godota
(-Z = sztych, +Y = grzbiet, -Y = krawędź).

Węzły:
  katana (korzeń) -> blade (głownia: zakrzywione ostrze z linią hamonu i świecącą pomarańczową krawędzią,
  płytka u nasady, habaki), handle (tsuba, seppa, fuchi, oplot tsuki z rombami, menuki, kashira).
Puste węzły (punkty na osi): grip_r (prawa dłoń przy tsubie), grip_l (lewa przy kashirze), blade_tip (sztych),
blade_base (nasada ostrza przy habaki), center (środek długości, oś wirowania przy rzucie).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_ar7 as kit  # noqa: E402  (pomocnicze: materiały, siatki, fazki, scalanie)

ROOT = kit.ROOT
DEFAULT_OUT = os.path.join(ROOT, "assets/models/weapons/katana.glb")
MAT = kit.MAT

# --- wymiary (m) ---------------------------------------------------------------------------
BLADE_LEN = 0.70          # od tsuby do sztychu
KISSAKI_LEN = 0.075       # ścięty sztych (koncept: prosta krawędź od grzbietu w dół)
SORI = 0.021              # wygięcie: grzbiet wznosi się ku sztychowi
BLADE_W0, BLADE_W1 = 0.033, 0.027        # szerokość (Z) u nasady i przy sztychu
BLADE_T0, BLADE_T1 = 0.0076, 0.0052      # grubość (X)
SPINE_Z0 = 0.0145         # grzbiet nad osią rękojeści u nasady
EDGE_GLOW = 0.0026        # wysokość świecącego paska krawędzi
HAMON_PERIOD = 0.046      # fala hamonu (gunome)
STATIONS = 52
HABAKI = (0.0, 0.034)
TSUBA = (-0.009, 0.0)
TSUBA_HALF = (0.034, 0.047)   # połowa szerokości (X) i wysokości (Z)
FUCHI = (-0.027, -0.0105)
TSUKA = (-0.255, -0.027)
KASHIRA = (-0.29, -0.255)
TSUKA_RX, TSUKA_RZ = 0.0128, 0.0168
WRAP_COUNT = 9
GRIP_R_Y = -0.072
GRIP_L_Y = -0.207


def setup_materials() -> None:
	kit.setup_materials()
	MAT["blade_dark"] = kit.make_mat("blade_dark", "2a2c31", 0.45, 0.38)
	MAT["blade"] = kit.make_mat("blade", "3b3e44", 0.55, 0.3)
	MAT["blade_ha"] = kit.make_mat("blade_ha", "5c6068", 0.6, 0.24)
	MAT["fitting"] = kit.make_mat("fitting", "303237", 0.35, 0.42)
	MAT["wrap"] = kit.make_mat("wrap", "1e1f23", 0.0, 0.88)
	MAT["same"] = kit.make_mat("same", "383a40", 0.0, 0.75)


# --- ostrze -------------------------------------------------------------------------------------

def blade_station(y: float) -> tuple:
	"""(grzbiet Z, krawędź Z, grubość) w punkcie y głowni."""
	s = y / BLADE_LEN
	lift = SORI * s * s
	w = BLADE_W0 + (BLADE_W1 - BLADE_W0) * s
	t = BLADE_T0 + (BLADE_T1 - BLADE_T0) * s
	top = SPINE_Z0 + lift
	bottom = top - w
	k0 = BLADE_LEN - KISSAKI_LEN
	if y > k0:
		# Sztych: krawędź podnosi się prosto do grzbietu, grubość maleje.
		f = (y - k0) / KISSAKI_LEN
		bottom = bottom + (top - bottom) * f
		t = t * (1.0 - 0.85 * f)
	return top, bottom, t


def build_blade() -> bpy.types.Object:
	"""Głownia z pierścieni przekroju (9 punktów): grzbiet, shinogi, hamon, pasek krawędzi, krawędź."""
	bm = bmesh.new()
	rings = []
	k0 = BLADE_LEN - KISSAKI_LEN
	ys = [BLADE_LEN * 0.0 + 0.004 + (k0 - 0.004) * i / (STATIONS - 1) for i in range(STATIONS)]
	ys += [k0 + KISSAKI_LEN * f for f in (0.25, 0.5, 0.75, 0.93)]
	for i, y in enumerate(ys):
		top, bottom, t = blade_station(y)
		w = max(top - bottom, 1e-4)
		e = min(EDGE_GLOW, w * 0.3)
		# Hamon: fala wzdłuż głowni (na sztychu wygasa).
		wave = 0.07 * w * math.sin(y * 2.0 * math.pi / HAMON_PERIOD) * (1.0 if y < k0 else 0.3)
		pts = [
			(-t * 0.33, top), (t * 0.33, top),
			(t * 0.5, top - 0.3 * w), (t * 0.36, top - 0.64 * w + wave), (t * 0.13, bottom + e),
			(0.0, bottom),
			(-t * 0.13, bottom + e), (-t * 0.36, top - 0.64 * w + wave), (-t * 0.5, top - 0.3 * w),
		]
		rings.append([bm.verts.new((x, y, z)) for x, z in pts])
	tip = bm.verts.new((0.0, BLADE_LEN, blade_station(BLADE_LEN)[0]))
	# Materiał każdego boku pierścienia (krawędź i -> i+1).
	side_mat = [0, 0, 1, 2, 3, 3, 2, 1, 0]
	for a, b in zip(rings, rings[1:]):
		for i in range(9):
			j = (i + 1) % 9
			f = bm.faces.new((a[i], a[j], b[j], b[i]))
			f.material_index = side_mat[i]
	for i in range(9):
		j = (i + 1) % 9
		f = bm.faces.new((rings[-1][i], rings[-1][j], tip))
		f.material_index = side_mat[i]
	bm.faces.new(list(reversed(rings[0])))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	obj = kit.to_object(bm, "blade_steel", MAT["blade_dark"])
	for m in ("blade", "blade_ha", "glow"):
		obj.data.materials.append(MAT[m])
	kit.finish(obj, 0.0, angle=28.0)
	return obj


def build_blade_plates() -> list:
	"""Płytki u nasady głowni (koncept: ciemny panel z pomarańczową szczeliną) po obu stronach."""
	out = []
	y0, y1 = 0.036, 0.2
	top0, bottom0, t0 = blade_station(y0)
	w = top0 - bottom0
	z_hi = top0 - 0.12 * w
	z_lo = top0 - 0.5 * w
	outline = [(y0, z_lo), (y1 - 0.012, z_lo), (y1, z_lo + 0.006), (y1, z_hi), (y0, z_hi)]
	for s in (-1.0, 1.0):
		x_in = s * t0 * 0.38
		x_out = s * (t0 * 0.5 + 0.0009)
		bm = kit.bm_prism(outline, min(x_in, x_out), max(x_in, x_out))
		plate = kit.to_object(bm, "blade_plate", MAT["fitting"])
		kit.finish(plate, 0.0004, segments=1)
		out.append(plate)
		# Szczelina świecąca (koncept: krótka pomarańczowa linia na panelu).
		slot = kit.to_object(kit.bm_box((s * (t0 * 0.5 + 0.0011), 0.15, z_lo + 0.0045), (0.0008, 0.036, 0.0022)),
				"blade_slot", MAT["glow"])
		out.append(slot)
	return out


def build_habaki() -> list:
	top, bottom, t = blade_station(HABAKI[1])
	hw = t * 0.5 + 0.0026
	bm = kit.bm_box((0.0, (HABAKI[0] + HABAKI[1]) / 2.0, (top + bottom) / 2.0),
			(hw * 2.0, HABAKI[1] - HABAKI[0], top - bottom + 0.005))
	hab = kit.to_object(bm, "habaki", MAT["fitting"])
	kit.finish(hab, 0.0012, segments=1)
	out = [hab]
	for s in (-1.0, 1.0):
		accent = kit.to_object(kit.bm_box((s * (hw + 0.0004), 0.02, bottom + 0.008), (0.0012, 0.012, 0.0045)),
				"habaki_accent", MAT["orange"])
		out.append(accent)
	return out


# --- oprawa -------------------------------------------------------------------------------------

def oval_lathe(profile: list, rx_ratio: float, segs: int, mat: str, name: str) -> bpy.types.Object:
	"""Bryła obrotowa wzdłuż Y (profile = [(y, rz)]), spłaszczona w X do rx_ratio."""
	bm = kit.bm_lathe(profile, 0.0, segs)
	bmesh.ops.scale(bm, vec=(rx_ratio, 1.0, 1.0), verts=bm.verts[:])
	obj = kit.to_object(bm, name, MAT[mat], smooth=True)
	kit.finish(obj, 0.0, angle=50.0)
	return obj


def build_tsuba() -> list:
	hx, hz = TSUBA_HALF
	sec = kit.octagon(hx * 2.0, -hz, hz, 0.014)
	bm = kit.bm_section(sec, TSUBA[0], TSUBA[1])
	tsuba = kit.to_object(bm, "tsuba", MAT["fitting"])
	# Dwa wycięcia po bokach (koncept: prostokątne okna z zaokrągleniem).
	cuts = []
	for s in (-1.0, 1.0):
		hole = kit.octagon(0.011, -0.02, 0.02, 0.004)
		hole = [(x + s * 0.021, z) for x, z in hole]
		cuts.append(kit.bm_section(hole, TSUBA[0] - 0.01, TSUBA[1] + 0.01))
	kit.apply_boolean(tsuba, kit.cutter_from(cuts, "tsuba_cut", MAT["recess"]), "DIFFERENCE")
	kit.finish(tsuba, 0.0012, segments=1)
	out = [tsuba]
	# Pomarańczowe listewki u góry i u dołu po obu stronach tsuby.
	for yf in (TSUBA[0] - 0.0006, TSUBA[1] + 0.0006):
		for sz in (-1.0, 1.0):
			bar = kit.to_object(kit.bm_box((0.0, yf, sz * (hz - 0.006)), (0.018, 0.0016, 0.003)), "tsuba_bar",
					MAT["orange"])
			out.append(bar)
	# Seppa: podkładki po obu stronach.
	for y0, y1 in ((TSUBA[0] - 0.0018, TSUBA[0]), (TSUBA[1], TSUBA[1] + 0.0018)):
		s = kit.bm_section(kit.octagon(0.03, -0.0215, 0.0215, 0.006), y0, y1)
		seppa = kit.to_object(s, "seppa", MAT["fitting"])
		kit.finish(seppa, 0.0)
		out.append(seppa)
	return out


def build_handle() -> list:
	out = []
	# Fuchi (kołnierz przy tsubie) z pomarańczowym paskiem.
	out.append(oval_lathe([(FUCHI[0], TSUKA_RZ + 0.0012), (FUCHI[1] - 0.002, TSUKA_RZ + 0.0016),
		(FUCHI[1], TSUKA_RZ + 0.001)], TSUKA_RX / TSUKA_RZ, 12, "fitting", "fuchi"))
	out.append(oval_lathe([(FUCHI[0] + 0.003, TSUKA_RZ + 0.0019), (FUCHI[0] + 0.0055, TSUKA_RZ + 0.0019)],
		TSUKA_RX / TSUKA_RZ, 12, "orange", "fuchi_band"))
	# Tsuka: lekko wcięta w środku.
	mid = (TSUKA[0] + TSUKA[1]) / 2.0
	profile = [(TSUKA[0], TSUKA_RZ), (mid - 0.06, TSUKA_RZ - 0.0008), (mid, TSUKA_RZ - 0.0012),
		(mid + 0.06, TSUKA_RZ - 0.0008), (TSUKA[1], TSUKA_RZ)]
	out.append(oval_lathe(profile, TSUKA_RX / TSUKA_RZ, 12, "wrap", "tsuka"))
	out += build_wrap_diamonds()
	out += build_menuki()
	# Kashira (głowica) z pomarańczową obręczą i klamrą na grzbiecie.
	k0, k1 = KASHIRA
	out.append(oval_lathe([(k0, TSUKA_RZ * 0.72), (k0 + 0.006, TSUKA_RZ + 0.0008), (k1 - 0.004, TSUKA_RZ + 0.0016),
		(k1, TSUKA_RZ + 0.0012)], TSUKA_RX / TSUKA_RZ, 12, "fitting", "kashira"))
	out.append(oval_lathe([(k1 - 0.0075, TSUKA_RZ + 0.0021), (k1 - 0.0045, TSUKA_RZ + 0.0021)],
		TSUKA_RX / TSUKA_RZ, 12, "orange", "kashira_band"))
	clip = kit.to_object(kit.bm_box((0.0, k0 + 0.016, TSUKA_RZ + 0.002), (0.012, 0.018, 0.004)), "kashira_clip",
			MAT["fitting"])
	kit.finish(clip, 0.0008, segments=1)
	out.append(clip)
	return out


def _tsuka_r(y: float) -> float:
	mid = (TSUKA[0] + TSUKA[1]) / 2.0
	half = (TSUKA[1] - TSUKA[0]) / 2.0
	return TSUKA_RZ - 0.0012 * max(0.0, 1.0 - abs(y - mid) / half)


def _surface(y: float, angle: float, lift: float) -> tuple:
	"""Punkt na owalnej tsuce pod kątem angle (0 = +X, pi/2 = +Z), odsunięty o lift."""
	rz = _tsuka_r(y)
	rx = rz * TSUKA_RX / TSUKA_RZ
	return ((rx + lift) * math.cos(angle), y, (rz + lift) * math.sin(angle))


def build_wrap_diamonds() -> list:
	"""Romby oplotu (koncept: tsuka-ito w romby): wklęsłe romby z jaśniejszej płaszczki na bokach i grzbietach."""
	bm = bmesh.new()
	y0, y1 = TSUKA[0] + 0.008, TSUKA[1] - 0.006
	pitch = (y1 - y0) / WRAP_COUNT
	half_a = math.radians(36.0)
	for face in range(4):
		base = face * math.pi / 2.0
		offset = 0.5 if face % 2 else 0.0
		count = WRAP_COUNT - (1 if offset else 0)
		for i in range(count):
			yc = y0 + pitch * (i + 0.5 + offset)
			hl = pitch * 0.42
			corners = [_surface(yc - hl, base, 0.0009), _surface(yc, base + half_a, 0.0009),
				_surface(yc + hl, base, 0.0009), _surface(yc, base - half_a, 0.0009)]
			vs = [bm.verts.new(c) for c in corners]
			center = bm.verts.new(_surface(yc, base, 0.0003))
			for k in range(4):
				bm.faces.new((vs[k], vs[(k + 1) % 4], center))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	# Normalne na zewnątrz (od osi).
	for f in bm.faces:
		c = f.calc_center_median()
		if f.normal.dot(Vector((c.x, 0.0, c.z))) < 0.0:
			f.normal_flip()
	obj = kit.to_object(bm, "wrap_diamonds", MAT["same"])
	kit.finish(obj, 0.0, angle=20.0)
	return [obj]


def build_menuki() -> list:
	"""Menuki: listewka z trzema guzkami na obu bokach tsuki (koncept: trzy okrągłe ćwieki)."""
	out = []
	yc = (TSUKA[0] + TSUKA[1]) / 2.0 + 0.01
	for s in (-1.0, 1.0):
		x = s * (TSUKA_RX - 0.0004)
		bm = kit.bm_box((x + s * 0.0012, yc, 0.0), (0.0026, 0.05, 0.007))
		plate = kit.to_object(bm, "menuki_plate", MAT["fitting"])
		kit.finish(plate, 0.0009, segments=1)
		out.append(plate)
		for k in (-1, 0, 1):
			stud = bmesh.new()
			bmesh.ops.create_cone(stud, cap_ends=True, segments=8, radius1=0.0032, radius2=0.0026, depth=0.0024)
			bmesh.ops.rotate(stud, verts=stud.verts[:], cent=(0, 0, 0),
					matrix=Matrix.Rotation(math.radians(90.0 * s), 3, "Y"))
			bmesh.ops.translate(stud, verts=stud.verts[:], vec=(x + s * 0.0028, yc + k * 0.015, 0.0))
			so = kit.to_object(stud, "menuki_stud", MAT["steel"], smooth=True)
			kit.finish(so, 0.0, angle=50.0)
			out.append(so)
	return out


# --- złożenie ---------------------------------------------------------------------------------

def build() -> list:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	setup_materials()
	root = kit.empty("katana", (0.0, 0.0, 0.0))
	blade = kit.merge([build_blade()] + build_blade_plates() + build_habaki(), "blade")
	blade.parent = root
	handle = kit.merge(build_tsuba() + build_handle(), "handle")
	handle.parent = root
	tip_top = blade_station(BLADE_LEN)[0]
	base_top, base_bottom, _t = blade_station(HABAKI[1])
	kit.empty("grip_r", (0.0, GRIP_R_Y, 0.0), root)
	kit.empty("grip_l", (0.0, GRIP_L_Y, 0.0), root)
	kit.empty("blade_tip", (0.0, BLADE_LEN, tip_top), root)
	kit.empty("blade_base", (0.0, HABAKI[1], (base_top + base_bottom) / 2.0), root)
	kit.empty("center", (0.0, (BLADE_LEN + KASHIRA[0]) / 2.0, 0.0), root)
	return [o for o in bpy.data.objects if o.type in ("MESH", "EMPTY")]


# --- podgląd ---------------------------------------------------------------------------------

def render(out_dir: str) -> None:
	os.makedirs(out_dir, exist_ok=True)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_EEVEE"
	ee = sc.eevee
	ee.use_gtao = True
	ee.use_bloom = True
	ee.bloom_intensity = 0.04
	ee.taa_render_samples = 32
	sc.view_settings.view_transform = "Filmic"
	sc.view_settings.look = "Medium High Contrast"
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

	def shot(name: str, w: int, h: int) -> None:
		sc.render.resolution_x = w
		sc.render.resolution_y = h
		sc.render.filepath = os.path.join(out_dir, name + ".png")
		bpy.ops.render.render(write_still=True)

	mid_y = (BLADE_LEN + KASHIRA[0]) / 2.0
	# 1) lewy bok jak koncept (sztych w lewo)
	cam_d.type = "ORTHO"
	cam_d.ortho_scale = 1.1
	cam.location = (-1.0, mid_y, 0.0)
	cam.rotation_euler = (math.radians(90), 0, math.radians(-90))
	shot("side_left", 2400, 900)
	# 2) zbliżenie oprawy
	cam_d.ortho_scale = 0.4
	cam.location = (-1.0, -0.12, 0.0)
	shot("handle_left", 1600, 900)
	cam.location = (1.0, -0.12, 0.0)
	cam.rotation_euler = (math.radians(90), 0, math.radians(90))
	shot("handle_right", 1600, 900)
	# 3) tsuba od przodu
	cam_d.ortho_scale = 0.14
	cam.location = (0.0, 1.0, 0.0)
	cam.rotation_euler = (math.radians(90), 0, math.radians(180))
	shot("tsuba_front", 900, 900)
	# 4) 3/4 z góry
	cam_d.type = "PERSP"
	cam_d.angle = math.radians(35)
	cam.location = (-0.9, 0.9, 0.6)
	cam.rotation_euler = (math.radians(62), 0, math.radians(-135))
	shot("three_quarter", 1920, 1080)
	# 5) sztych z bliska
	cam_d.angle = math.radians(20)
	cam.location = (-0.35, 0.82, 0.12)
	cam.rotation_euler = (math.radians(78), 0, math.radians(-120))
	shot("tip", 1600, 900)


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else DEFAULT_OUT
	objs = build()
	if "--blend" in argv:
		bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index("--blend") + 1])
	if "--render" in argv:
		render(argv[argv.index("--render") + 1])
	os.makedirs(os.path.dirname(out), exist_ok=True)
	for o in bpy.data.objects:
		o.select_set(o in objs)
	bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
		export_yup=True, export_cameras=False, export_lights=False)
	dg = bpy.context.evaluated_depsgraph_get()
	tris = sum(len(p.vertices) - 2 for o in objs if o.type == "MESH" for p in o.evaluated_get(dg).data.polygons)
	print(f"EXPORTED {out} tris~{tris}")


if __name__ == "__main__":
	main()

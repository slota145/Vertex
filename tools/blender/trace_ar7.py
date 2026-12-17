"""Odrysowuje profile części AR-7 z arkusza docs/concepts/weapons/E5b_rifle_mechanism.jpg.

Uruchomienie (wymaga numpy, opencv-python-headless):
    python3 tools/blender/trace_ar7.py [--debug katalog]
Wynik: tools/blender/ar7_profiles.json (współrzędne Blendera w metrach: Y = do przodu, Z = w górę).
Arkusz pokazuje lewy bok broni, lufą w lewo.
"""
import json
import os
import sys

import cv2
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "docs/concepts/weapons/E5b_rifle_mechanism.jpg")
OUT = os.path.join(ROOT, "tools/blender/ar7_profiles.json")

GUN_LENGTH_PX = 2150.0          # od wylotu do stopki kolby
GUN_LENGTH_M = 0.80
S = GUN_LENGTH_M / GUN_LENGTH_PX
X0 = 1500.0                     # px: Y = 0 (okolice spustu)
Y0 = 408.0                      # px: oś lufy (Z = 0)

# Regiony części: wielokąty w pikselach arkusza. Piksel należy do pierwszego regionu, który go zawiera.
# width = grubość części (m), front = przekrój („oct” = ścięte narożniki, „round” = owal).
PARTS = [
	{"name": "front_sight", "poly": [(540, 225), (690, 225), (690, 299), (540, 299)], "width": 0.020},
	{"name": "rear_sight", "poly": [(1530, 228), (1725, 228), (1725, 299), (1530, 299)], "width": 0.022},
	{"name": "optic", "poly": [(1240, 90), (1560, 90), (1560, 268), (1450, 268), (1450, 301), (1240, 301)], "width": 0.040},
	{"name": "rail", "poly": [(540, 255), (1730, 255), (1730, 301), (540, 301)], "width": 0.021},
	{"name": "hand_stop", "poly": [(515, 520), (600, 520), (600, 590), (515, 590)], "width": 0.022},
	{"name": "rail_bottom", "poly": [(560, 505), (985, 505), (985, 545), (560, 545)], "width": 0.021},
	{"name": "handguard", "poly": [(500, 299), (985, 299), (985, 507), (500, 507)], "width": 0.054, "front": "oct"},
	{"name": "handguard_cap", "poly": [(985, 299), (1088, 299), (1088, 512), (985, 512)], "width": 0.057, "front": "oct"},
	{"name": "trigger", "poly": [(1480, 688), (1582, 688), (1582, 850), (1480, 850)], "width": 0.007},
	{"name": "selector", "poly": [(1820, 625), (1945, 625), (1945, 695), (1820, 695)], "width": 0.006},
	{"name": "grip", "poly": [(1582, 548), (1700, 505), (1760, 505), (1855, 690), (1855, 900), (1560, 900), (1560, 700)], "width": 0.030},
	{"name": "upper", "poly": [(1088, 299), (1735, 299), (1735, 456), (1088, 456)], "width": 0.040},
	{"name": "lower", "poly": [(1088, 456), (1735, 456), (1735, 700), (1380, 700), (1380, 660), (1088, 660)], "width": 0.034},
	{"name": "cheek", "poly": [(1895, 300), (2262, 300), (2262, 330), (2222, 413), (1965, 413)], "width": 0.044},
	{"name": "stock", "poly": [(1860, 290), (2425, 290), (2425, 720), (1860, 720)], "width": 0.042},
	{"name": "magazine", "poly": [(1050, 700), (1390, 700), (1390, 1060), (1050, 1060)], "width": 0.026},
	{"name": "bolt_carrier", "poly": [(1610, 60), (2090, 60), (2090, 185), (1610, 185)], "width": 0.024, "front": "round"},
	{"name": "dust_cover", "poly": [(820, 570), (1100, 570), (1100, 665), (820, 665)], "width": 0.004},
]

# Części toczone (oś równoległa do lufy): profil promienia z maski.
LATHES = [
	{"name": "muzzle", "x": (160, 302), "band": (355, 460)},
	{"name": "barrel", "x": (302, 515), "band": (365, 455)},
	{"name": "gas_plug", "x": (453, 520), "band": (312, 366)},
	{"name": "buffer_tube", "x": (1730, 1862), "band": (322, 520)},
]


def to_m(pts):
	return [[round((X0 - x) * S, 5), round((Y0 - y) * S, 5)] for x, y in pts]


def contours(mask, eps, solid_min=0.0):
	cs, hier = cv2.findContours(mask, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
	outs, holes = [], []
	if hier is None:
		return outs, holes
	for c, h in zip(cs, hier[0]):
		area = cv2.contourArea(c)
		if area < 60:
			continue
		ap = cv2.approxPolyDP(c, eps, True)[:, 0, :].tolist()
		if len(ap) < 3:
			continue
		if solid_min > 0.0:
			x, y, w, hh = cv2.boundingRect(c)
			if area / float(w * hh) < solid_min:
				continue
		(holes if h[3] >= 0 else outs).append((area, ap))
	return outs, holes


def main() -> None:
	debug = sys.argv[sys.argv.index("--debug") + 1] if "--debug" in sys.argv else None
	img = cv2.imread(SRC)
	gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
	hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
	bg = float(np.median(gray[0:60, :]))
	dark = (gray < bg - 25).astype(np.uint8) * 255
	dark = cv2.morphologyEx(dark, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
	# Wypełnij małe dziury (refleksy), zostaw prawdziwe otwory (kabłąk spustu, kolba).
	inv = cv2.bitwise_not(dark)
	n, lab, stats, _ = cv2.connectedComponentsWithStats(inv, 4)
	solid = dark.copy()
	for i in range(1, n):
		if stats[i, cv2.CC_STAT_AREA] < 2500:
			solid[lab == i] = 255
	solid = cv2.morphologyEx(solid, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))

	orange = cv2.inRange(hsv, (5, 120, 120), (25, 255, 255))
	orange = cv2.morphologyEx(orange, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
	recess = ((gray < 52) & (solid > 0)).astype(np.uint8) * 255
	recess = cv2.morphologyEx(recess, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (9, 9)))

	h, w = gray.shape
	taken = np.zeros((h, w), np.uint8)
	data = {"scale": S, "parts": {}, "lathes": {}}
	overlay = img.copy()
	rng = np.random.default_rng(3)
	for part in PARTS:
		reg = np.zeros((h, w), np.uint8)
		cv2.fillPoly(reg, [np.array(part["poly"], np.int32)], 255)
		reg &= cv2.bitwise_not(taken)
		m = solid & reg
		taken |= m
		outs, holes = contours(m, 2.0)
		if not outs:
			print("EMPTY", part["name"])
			continue
		outs.sort(key=lambda a: -a[0])
		entry = {
			"width": part["width"],
			"front": part.get("front", "box"),
			"outlines": [to_m(o) for a, o in outs if a > 400],
			"holes": [to_m(o) for a, o in holes if a > 900],
			"orange": [],
			"recess": [],
		}
		for key, src, min_area in (("orange", orange, 250), ("recess", recess, 700)):
			o2, _ = contours(src & m, 2.0, 0.5 if key == "recess" else 0.0)
			entry[key] = [to_m(o) for a, o in o2 if a > min_area]
		data["parts"][part["name"]] = entry
		col = tuple(int(c) for c in rng.integers(60, 255, 3))
		for a, o in outs:
			cv2.polylines(overlay, [np.array(o, np.int32)], True, col, 2)
		for key, c2 in (("orange", (0, 255, 0)), ("recess", (255, 0, 255))):
			o2, _ = contours(globals_mask(key, orange, recess) & m, 1.4)
			for a, o in o2:
				cv2.polylines(overlay, [np.array(o, np.int32)], True, c2, 1)
		print(f"{part['name']:14s} outlines={len(entry['outlines'])} pts={sum(len(o) for o in entry['outlines'])} holes={len(entry['holes'])} orange={len(entry['orange'])} recess={len(entry['recess'])}")

	for lathe in LATHES:
		x0, x1 = lathe["x"]
		b0, b1 = lathe["band"]
		prof = []
		centers = []
		for x in range(x0, x1 + 1):
			col = np.nonzero(solid[b0:b1, x])[0]
			if len(col) == 0:
				continue
			top, bot = b0 + col[0], b0 + col[-1]
			prof.append((x, (bot - top) / 2.0))
			centers.append((top + bot) / 2.0)
		cy = float(np.median(centers))
		# uprość: punkty, gdzie promień zmienia się o > 1,5 px
		simp = [prof[0]]
		for p in prof[1:]:
			if abs(p[1] - simp[-1][1]) > 1.5:
				simp.append((p[0], simp[-1][1]))
				simp.append(p)
		simp.append(prof[-1])
		data["lathes"][lathe["name"]] = {
			"axis_z": round((Y0 - cy) * S, 5),
			"profile": [[round((X0 - x) * S, 5), round(r * S, 5)] for x, r in simp],
		}
		for x, r in simp:
			cv2.circle(overlay, (int(x), int(cy - r)), 2, (0, 0, 255), -1)
		print(f"{lathe['name']:14s} axis_px={cy:.1f} pts={len(simp)}")

	with open(OUT, "w") as f:
		json.dump(data, f, indent=1)
	print("->", OUT)
	if debug:
		os.makedirs(debug, exist_ok=True)
		cv2.imwrite(os.path.join(debug, "overlay.png"), overlay[0:1100, 100:2400])


def globals_mask(key, orange, recess):
	return orange if key == "orange" else recess


if __name__ == "__main__":
	main()

"""Odrysowuje profile części pistoletu P-4 z arkusza docs/concepts/weapons/E13_pistol_ortho.jpg.

Uruchomienie (wymaga numpy, opencv-python-headless):
    python3 tools/blender/trace_p4.py [--debug katalog]
Wynik: tools/blender/p4_profiles.json (współrzędne Blendera w metrach: Y = do przodu, Z = w górę),
w tym samym formacie co ar7_profiles.json / sg12_profiles.json. Duży widok arkusza to lewy bok broni,
lufą w lewo. Origin: Y = 0 nad osią spustu, Z = 0 na osi lufy.
"""
import json
import os
import sys

import cv2
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "docs/concepts/weapons/E13_pistol_ortho.jpg")
OUT = os.path.join(ROOT, "tools/blender/p4_profiles.json")

SLIDE_LENGTH_PX = 979.0         # od czoła zamka-suwadła (x = 783) do jego tyłu (x = 1762)
SLIDE_LENGTH_M = 0.19
S = SLIDE_LENGTH_M / SLIDE_LENGTH_PX
X0 = 1360.0                     # px: Y = 0 (oś obrotu spustu)
Y0 = 186.0                      # px: oś lufy (Z = 0), środek tulei wylotu

# Małe dźwignie (zatrzask zamka, dźwignia rozkładania, zatrzask magazynka) i panel chwytu mają ręczne obrysy
# w build_p4.py: na arkuszu zlewają się z szkieletem.
# Regiony części: wielokąty w pikselach arkusza. Piksel należy do pierwszego regionu, który go zawiera.
# width = grubość części (m), front = przekrój („oct” = ścięte narożniki, „round” = mocniej ścięte).
PARTS = [
	{"name": "front_sight", "poly": [(800, 84), (875, 84), (875, 124), (800, 124)], "width": 0.0042},
	{"name": "rear_sight", "poly": [(1575, 80), (1710, 80), (1710, 121), (1575, 121)], "width": 0.021},
	{"name": "hammer", "poly": [(1763, 126), (1815, 126), (1815, 252), (1763, 252)], "width": 0.009},
	{"name": "slide", "poly": [(778, 100), (1770, 100), (1770, 251), (778, 251)], "width": 0.0265, "front": "oct"},
	{"name": "trigger", "poly": [(1290, 357), (1418, 357), (1418, 398), (1362, 428), (1338, 478), (1290, 478)],
		"width": 0.0065},
	{"name": "mag_base", "poly": [(1525, 794), (1800, 762), (1810, 880), (1525, 880)], "width": 0.029, "front": "oct"},
	{"name": "guard", "poly": [(1140, 352), (1452, 352), (1452, 530), (1140, 530)], "width": 0.017, "front": "oct"},
	{"name": "frame", "poly": [(770, 251), (1830, 251), (1830, 352), (770, 352)], "width": 0.026, "front": "oct"},
	{"name": "grip", "poly": [(1400, 352), (1830, 352), (1830, 880), (1400, 880)], "width": 0.031, "front": "round"},
]

# Części toczone (oś równoległa do lufy): profil promienia z maski.
LATHES = [
	{"name": "muzzle", "x": (762, 790), "band": (140, 235)},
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
		if area < 40:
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
	# Wypełnij małe dziury (refleksy, oczko kurka), zostaw prawdziwe otwory (kabłąk spustu).
	inv = cv2.bitwise_not(dark)
	n, lab, stats, _ = cv2.connectedComponentsWithStats(inv, 4)
	solid = dark.copy()
	for i in range(1, n):
		if stats[i, cv2.CC_STAT_AREA] < 2500:
			solid[lab == i] = 255
	solid = cv2.morphologyEx(solid, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
	# Główny widok: tylko górna część arkusza.
	solid[900:, :] = 0

	orange = cv2.inRange(hsv, (5, 120, 120), (25, 255, 255))
	orange = cv2.morphologyEx(orange, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
	recess = ((gray < 58) & (solid > 0)).astype(np.uint8) * 255
	recess = cv2.morphologyEx(recess, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (5, 5)))

	h, w = gray.shape
	taken = np.zeros((h, w), np.uint8)
	data = {"scale": S, "x0": X0, "y0": Y0, "parts": {}, "lathes": {}}
	overlay = img.copy()
	rng = np.random.default_rng(3)
	for part in PARTS:
		reg = np.zeros((h, w), np.uint8)
		cv2.fillPoly(reg, [np.array(part["poly"], np.int32)], 255)
		reg &= cv2.bitwise_not(taken)
		m = solid & reg
		taken |= m
		outs, holes = contours(m, 1.5)
		if not outs:
			print("EMPTY", part["name"])
			continue
		outs.sort(key=lambda a: -a[0])
		entry = {
			"width": part["width"],
			"front": part.get("front", "box"),
			"outlines": [to_m(o) for a, o in outs if a > 150],
			"holes": [to_m(o) for a, o in holes if a > 900],
			"orange": [],
			"recess": [],
		}
		for key, src, min_area in (("orange", orange, 200), ("recess", recess, 300)):
			o2, _ = contours(src & m, 1.5, 0.45 if key == "recess" else 0.0)
			entry[key] = [to_m(o) for a, o in o2 if a > min_area]
		data["parts"][part["name"]] = entry
		col = tuple(int(c) for c in rng.integers(60, 255, 3))
		for a, o in outs:
			cv2.polylines(overlay, [np.array(o, np.int32)], True, col, 2)
		for a, o in holes:
			cv2.polylines(overlay, [np.array(o, np.int32)], True, (0, 0, 255), 1)
		for key, c2 in (("orange", (0, 255, 0)), ("recess", (255, 0, 255))):
			o2, _ = contours((orange if key == "orange" else recess) & m, 1.5)
			for a, o in o2:
				cv2.polylines(overlay, [np.array(o, np.int32)], True, c2, 1)
		print(f"{part['name']:12s} outlines={len(entry['outlines'])} pts={sum(len(o) for o in entry['outlines'])} "
			f"holes={len(entry['holes'])} orange={len(entry['orange'])} recess={len(entry['recess'])}")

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
		print(f"{lathe['name']:12s} axis_px={cy:.1f} pts={len(simp)}")

	with open(OUT, "w") as f:
		json.dump(data, f, indent=1)
	print("->", OUT)
	if debug:
		os.makedirs(debug, exist_ok=True)
		cv2.imwrite(os.path.join(debug, "overlay.png"), overlay[70:890, 740:1840])


if __name__ == "__main__":
	main()

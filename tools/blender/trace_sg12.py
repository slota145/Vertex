"""Odrysowuje profile części strzelby SG-12 z arkusza docs/concepts/weapons/E12_shotgun_ortho.jpg.

Uruchomienie (wymaga numpy, opencv-python-headless):
    python3 tools/blender/trace_sg12.py [--debug katalog]
Wynik: tools/blender/sg12_profiles.json (współrzędne Blendera w metrach: Y = do przodu, Z = w górę),
w tym samym formacie co ar7_profiles.json (trace_ar7.py). Duży widok arkusza to lewy bok broni, lufą w lewo.
"""
import json
import os
import sys

import cv2
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "docs/concepts/weapons/E12_shotgun_ortho.jpg")
OUT = os.path.join(ROOT, "tools/blender/sg12_profiles.json")

GUN_LENGTH_PX = 2410.0          # od wylotu lufy do stopki kolby
GUN_LENGTH_M = 0.96
S = GUN_LENGTH_M / GUN_LENGTH_PX
X0 = 1540.0                     # px: Y = 0 (spust)
Y0 = 363.0                      # px: oś lufy (Z = 0)

# Regiony części: wielokąty w pikselach arkusza. Piksel należy do pierwszego regionu, który go zawiera.
# width = grubość części (m), front = przekrój („oct” = ścięte narożniki, „round” = owal).
PARTS = [
	{"name": "front_sight", "poly": [(105, 250), (205, 250), (205, 326), (105, 326)], "width": 0.014},
	{"name": "optic", "poly": [(1140, 160), (1395, 160), (1395, 284), (1140, 284)], "width": 0.034},
	{"name": "rear_sight", "poly": [(1400, 240), (1550, 240), (1550, 313), (1400, 313)], "width": 0.026},
	{"name": "rail", "poly": [(1022, 270), (1400, 270), (1400, 309), (1022, 309)], "width": 0.022},
	{"name": "heat_shield", "poly": [(318, 296), (1074, 296), (1074, 372), (318, 372)], "width": 0.034, "front": "oct"},
	{"name": "clamp", "poly": [(118, 386), (192, 386), (192, 520), (118, 520)], "width": 0.034, "front": "round"},
	{"name": "pump", "poly": [(345, 380), (830, 380), (830, 570), (345, 570)], "width": 0.062, "front": "oct"},
	{"name": "trigger", "poly": [(1505, 505), (1590, 505), (1590, 588), (1505, 588)], "width": 0.007},
	{"name": "guard", "poly": [(1280, 504), (1620, 504), (1620, 615), (1280, 615)], "width": 0.02},
	{"name": "receiver", "poly": [(1020, 300), (1690, 300), (1650, 540), (1020, 540)], "width": 0.05, "front": "oct"},
	{"name": "buttpad", "poly": [(2372, 280), (2510, 280), (2510, 830), (2372, 830)], "width": 0.05, "front": "oct"},
	{"name": "stock", "poly": [(1690, 300), (2372, 280), (2372, 830), (1650, 830), (1650, 540)], "width": 0.046, "front": "oct"},
]

# Części toczone (oś równoległa do lufy): profil promienia z maski.
LATHES = [
	{"name": "barrel", "x": (84, 300), "band": (318, 404)},
	{"name": "mag_cap", "x": (48, 118), "band": (412, 516)},
	{"name": "mag_tube", "x": (200, 285), "band": (412, 512)},
	{"name": "knurl", "x": (288, 340), "band": (400, 512)},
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
	# Wypełnij małe dziury (refleksy), zostaw prawdziwe otwory (kabłąk spustu).
	inv = cv2.bitwise_not(dark)
	n, lab, stats, _ = cv2.connectedComponentsWithStats(inv, 4)
	solid = dark.copy()
	for i in range(1, n):
		if stats[i, cv2.CC_STAT_AREA] < 2500:
			solid[lab == i] = 255
	solid = cv2.morphologyEx(solid, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))

	orange = cv2.inRange(hsv, (5, 120, 120), (25, 255, 255))
	orange = cv2.morphologyEx(orange, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
	recess = ((gray < 62) & (solid > 0)).astype(np.uint8) * 255
	recess = cv2.morphologyEx(recess, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (7, 7)))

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
		for key, src, min_area in (("orange", orange, 250), ("recess", recess, 300)):
			o2, _ = contours(src & m, 2.0, 0.45 if key == "recess" else 0.0)
			entry[key] = [to_m(o) for a, o in o2 if a > min_area]
		data["parts"][part["name"]] = entry
		col = tuple(int(c) for c in rng.integers(60, 255, 3))
		for a, o in outs:
			cv2.polylines(overlay, [np.array(o, np.int32)], True, col, 2)
		for key, c2 in (("orange", (0, 255, 0)), ("recess", (255, 0, 255))):
			o2, _ = contours((orange if key == "orange" else recess) & m, 1.4)
			for a, o in o2:
				cv2.polylines(overlay, [np.array(o, np.int32)], True, c2, 1)
		print(f"{part['name']:14s} outlines={len(entry['outlines'])} pts={sum(len(o) for o in entry['outlines'])} "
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
		cv2.imwrite(os.path.join(debug, "overlay_a.png"), overlay[150:880, 40:1300])
		cv2.imwrite(os.path.join(debug, "overlay_b.png"), overlay[150:880, 1250:2520])


if __name__ == "__main__":
	main()

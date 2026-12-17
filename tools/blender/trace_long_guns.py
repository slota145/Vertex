"""Odrysowuje profile części karabinu wyborowego DM-5 (koncept E14) i karabinu snajperskiego SR-9 (koncept E15).

Uruchomienie (wymaga numpy, opencv-python-headless):
    python3 tools/blender/trace_long_guns.py [--gun dm5|sr9] [--debug katalog]
Wynik: tools/blender/dm5_profiles.json i sr9_profiles.json (współrzędne Blendera w metrach: Y = do przodu,
Z = w górę), w tym samym formacie co sg12_profiles.json (trace_sg12.py). Duży widok arkusza to lewy bok broni,
lufą w lewo. Lunety, lufy i hamulce wylotowe są toczone (profil promienia z maski), reszta to wielokąty-regiony.
Części ruchome (zamek SR-9 z rączką, dwójnóg, klapki lunety, rączka napinająca DM-5) buduje się w Blenderze
ręcznie, a ich piksele zabiera region z `skip` (żeby nie weszły w obrys sąsiednich części).
"""
import json
import os
import sys

import cv2
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

GUNS = {
	"dm5": {
		"src": "docs/concepts/weapons/E14_dmr_ortho.jpg",
		"out": "tools/blender/dm5_profiles.json",
		"length_px": 2378.0,         # od wylotu hamulca do stopki kolby
		"length_m": 1.03,
		"x0": 1650.0,                # px: Y = 0 (spust)
		"y0": 377.0,                 # px: oś lufy (Z = 0)
		"parts": [
			{"name": "_charging", "poly": [(1772, 282), (1884, 282), (1884, 299), (1772, 299)], "skip": True},
			{"name": "front_sight", "poly": [(610, 242), (764, 242), (764, 299), (610, 299)], "width": 0.016},
			{"name": "rear_sight", "poly": [(1686, 240), (1862, 240), (1862, 282), (1772, 282), (1772, 299),
				(1686, 299)], "width": 0.02},
			{"name": "mount", "poly": [(1393, 223), (1680, 223), (1680, 297), (1393, 297)], "width": 0.03},
			{"name": "gas_block", "poly": [(452, 296), (596, 296), (596, 422), (452, 422)], "width": 0.03},
			{"name": "rail", "poly": [(596, 266), (1905, 266), (1905, 300), (596, 300)], "width": 0.022},
			{"name": "handguard", "poly": [(583, 299), (1312, 299), (1312, 474), (583, 474)], "width": 0.058,
				"front": "oct"},
			{"name": "upper", "poly": [(1306, 299), (1896, 299), (1896, 419), (1306, 419)], "width": 0.046,
				"front": "oct"},
			{"name": "trigger", "poly": [(1634, 512), (1674, 512), (1674, 594), (1634, 594)], "width": 0.008},
			{"name": "magazine", "poly": [(1296, 586), (1556, 586), (1556, 840), (1296, 840)], "width": 0.03},
			{"name": "lower", "poly": [(1306, 419), (1905, 419), (1905, 470), (1780, 522), (1722, 632), (1552, 632),
				(1552, 586), (1306, 586)], "width": 0.04},
			{"name": "grip", "poly": [(1715, 470), (1955, 470), (1955, 812), (1715, 812)], "width": 0.032},
			{"name": "buttpad", "poly": [(2420, 262), (2485, 262), (2485, 610), (2420, 610)], "width": 0.052,
				"front": "oct"},
			{"name": "stock", "poly": [(1888, 250), (2420, 250), (2420, 668), (1888, 668)], "width": 0.05,
				"front": "oct"},
		],
		"lathes": [
			{"name": "muzzle", "x": (98, 268), "band": (330, 425)},
			{"name": "barrel", "x": (268, 452), "band": (350, 405)},
			{"name": "scope", "x": (1212, 1834), "band": (124, 224)},
		],
	},
	"sr9": {
		"src": "docs/concepts/weapons/E15_sniper_ortho.jpg",
		"out": "tools/blender/sr9_profiles.json",
		"length_px": 2415.0,
		"length_m": 1.2,
		"x0": 1790.0,
		"y0": 428.0,
		"parts": [
			# tył zamka (osłona): ruchomy, budowany ręcznie; rączka leży na tle korpusu, więc zostaje w obrysie
			{"name": "_bolt", "poly": [(1752, 386), (1858, 386), (1858, 449), (1752, 449)], "skip": True},
			{"name": "_bipod", "poly": [(540, 470), (1002, 470), (1002, 632), (540, 632)], "skip": True},
			{"name": "mount", "poly": [(1438, 318), (1712, 318), (1712, 350), (1438, 350)], "width": 0.032},
			{"name": "rail", "poly": [(810, 344), (1762, 344), (1762, 374), (810, 374)], "width": 0.024},
			{"name": "handguard", "poly": [(810, 372), (1372, 372), (1372, 462), (810, 462)], "width": 0.06,
				"front": "oct"},
			{"name": "forend", "poly": [(890, 456), (1512, 456), (1512, 570), (1002, 570), (1002, 536), (890, 536)],
				"width": 0.058, "front": "oct"},
			{"name": "trigger", "poly": [(1770, 556), (1808, 556), (1808, 628), (1770, 628)], "width": 0.008},
			{"name": "magazine", "poly": [(1468, 556), (1680, 556), (1680, 708), (1468, 708)], "width": 0.034},
			{"name": "receiver", "poly": [(1368, 372), (1762, 372), (1762, 562), (1368, 562)], "width": 0.054,
				"front": "oct"},
			{"name": "guard", "poly": [(1686, 540), (1846, 540), (1846, 648), (1686, 648)], "width": 0.024},
			{"name": "grip", "poly": [(1836, 545), (2030, 545), (2030, 810), (1836, 810)], "width": 0.032},
			{"name": "cheek", "poly": [(2078, 372), (2368, 372), (2368, 450), (2078, 450)], "width": 0.04},
			{"name": "buttpad", "poly": [(2412, 418), (2504, 418), (2504, 728), (2412, 728)], "width": 0.05,
				"front": "oct"},
			{"name": "stock", "poly": [(1762, 380), (2412, 380), (2412, 728), (1762, 728)], "width": 0.044},
		],
		"lathes": [
			{"name": "muzzle", "x": (82, 268), "band": (378, 476)},
			{"name": "barrel", "x": (268, 812), "band": (390, 466)},
			{"name": "scope", "x": (1184, 1942), "band": (205, 326)},
		],
	},
}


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


def trace(gun: str, debug: str) -> None:
	cfg = GUNS[gun]
	S = cfg["length_m"] / cfg["length_px"]
	X0, Y0 = cfg["x0"], cfg["y0"]

	def to_m(pts):
		return [[round((X0 - x) * S, 5), round((Y0 - y) * S, 5)] for x, y in pts]

	img = cv2.imread(os.path.join(ROOT, cfg["src"]))
	gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
	hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
	bg = float(np.median(gray[0:60, :]))
	dark = (gray < bg - 25).astype(np.uint8) * 255
	dark = cv2.morphologyEx(dark, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
	# Wypełnij małe dziury (refleksy), zostaw prawdziwe otwory (kabłąk spustu, szkielet kolby).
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
	for part in cfg["parts"]:
		reg = np.zeros((h, w), np.uint8)
		cv2.fillPoly(reg, [np.array(part["poly"], np.int32)], 255)
		reg &= cv2.bitwise_not(taken)
		m = solid & reg
		taken |= m
		if part.get("skip"):
			continue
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
		for a, o in holes:
			cv2.polylines(overlay, [np.array(o, np.int32)], True, (0, 255, 255), 2)
		for key, c2 in (("orange", (0, 255, 0)), ("recess", (255, 0, 255))):
			o2, _ = contours((orange if key == "orange" else recess) & m, 1.4)
			for a, o in o2:
				cv2.polylines(overlay, [np.array(o, np.int32)], True, c2, 1)
		print(f"{part['name']:14s} outlines={len(entry['outlines'])} pts={sum(len(o) for o in entry['outlines'])} "
			f"holes={len(entry['holes'])} orange={len(entry['orange'])} recess={len(entry['recess'])}")

	for lathe in cfg["lathes"]:
		x0, x1 = lathe["x"]
		b0, b1 = lathe["band"]
		cols = []
		for x in range(x0, x1 + 1):
			col = np.nonzero(solid[b0:b1, x])[0]
			if len(col) == 0:
				continue
			cols.append((x, b0 + col[0], b0 + col[-1]))
		cy = float(np.median([(t + b) / 2.0 for _, t, b in cols]))
		# promień = mniejsza z połówek wokół osi (wieżyczki i montaż przy brzegu pasa nie zawyżają profilu)
		prof = [(x, max(1.0, min(cy - t, b - cy))) for x, t, b in cols]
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
			cv2.circle(overlay, (int(x), int(cy + r)), 2, (0, 0, 255), -1)
		print(f"{lathe['name']:14s} axis_px={cy:.1f} pts={len(simp)}")

	out = os.path.join(ROOT, cfg["out"])
	with open(out, "w") as f:
		json.dump(data, f, indent=1)
	print("->", out)
	if debug:
		os.makedirs(debug, exist_ok=True)
		cv2.imwrite(os.path.join(debug, gun + "_overlay_a.png"), overlay[60:880, 40:1320])
		cv2.imwrite(os.path.join(debug, gun + "_overlay_b.png"), overlay[60:880, 1240:2520])


def main() -> None:
	debug = sys.argv[sys.argv.index("--debug") + 1] if "--debug" in sys.argv else None
	guns = [sys.argv[sys.argv.index("--gun") + 1]] if "--gun" in sys.argv else list(GUNS)
	for gun in guns:
		print("==", gun)
		trace(gun, debug)


if __name__ == "__main__":
	main()

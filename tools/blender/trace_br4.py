"""Odrysowuje profile części karabinu bojowego BR-4 (koncept E16, mechanika: E16b).

Uruchomienie (wymaga numpy, opencv-python-headless):
    python3 tools/blender/trace_br4.py [--debug katalog]
Wynik: tools/blender/br4_profiles.json (współrzędne Blendera w metrach: Y = do przodu, Z = w górę), w tym samym
formacie co dm5_profiles.json: odrys robi `trace_long_guns.trace()`, tu jest tylko konfiguracja arkusza.
Duży widok arkusza to lewy bok broni, lufą w lewo. Lufa, hamulec wylotowy i rura bufora są toczone, reszta to
wielokąty-regiony. Rączkę napinającą (ruchoma) buduje się w Blenderze ręcznie, a jej piksele zabiera region
z `skip`.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import trace_long_guns as tl  # noqa: E402

BR4 = {
	"src": "docs/concepts/weapons/E16_battle_rifle_ortho.jpg",
	"out": "tools/blender/br4_profiles.json",
	"length_px": 2362.0,         # od wylotu hamulca (x 98) do stopki kolby (x 2460)
	"length_m": 0.9,             # między AR-7 (0,80 m) a DM-5 (1,03 m)
	"x0": 1668.0,                # px: Y = 0 (spust)
	"y0": 376.0,                 # px: oś lufy (Z = 0)
	"parts": [
		{"name": "_charging", "poly": [(1782, 284), (1880, 284), (1880, 322), (1782, 322)], "skip": True},
		{"name": "optic", "poly": [(1418, 118), (1672, 118), (1672, 258), (1418, 258)], "width": 0.034},
		{"name": "optic_mount", "poly": [(1420, 258), (1612, 258), (1612, 301), (1420, 301)], "width": 0.03},
		{"name": "front_sight", "poly": [(600, 238), (762, 238), (762, 297), (600, 297)], "width": 0.018},
		{"name": "rear_sight", "poly": [(1690, 262), (1860, 262), (1860, 297), (1690, 297)], "width": 0.02},
		{"name": "rail", "poly": [(596, 279), (1866, 279), (1866, 301), (596, 301)], "width": 0.022},
		{"name": "gas_block", "poly": [(452, 296), (596, 296), (596, 424), (452, 424)], "width": 0.03},
		{"name": "handguard", "poly": [(590, 299), (1302, 299), (1302, 488), (590, 488)], "width": 0.056,
			"front": "oct"},
		{"name": "upper", "poly": [(1298, 299), (1884, 299), (1884, 418), (1298, 418)], "width": 0.044,
			"front": "oct"},
		{"name": "trigger", "poly": [(1640, 522), (1706, 522), (1706, 602), (1640, 602)], "width": 0.008},
		{"name": "magazine", "poly": [(1326, 588), (1552, 612), (1552, 845), (1326, 845)], "width": 0.026},
		{"name": "lower", "poly": [(1298, 418), (1884, 418), (1884, 505), (1722, 522), (1722, 628), (1552, 628),
			(1552, 612), (1326, 588)], "width": 0.038},
		{"name": "grip", "poly": [(1715, 505), (1952, 505), (1952, 818), (1715, 818)], "width": 0.032},
		{"name": "buttpad", "poly": [(2404, 318), (2472, 318), (2472, 702), (2404, 702)], "width": 0.052,
			"front": "oct"},
		{"name": "stock", "poly": [(1955, 300), (2404, 300), (2404, 702), (1955, 702)], "width": 0.05,
			"front": "oct"},
	],
	"lathes": [
		{"name": "muzzle", "x": (96, 284), "band": (330, 422)},
		{"name": "barrel", "x": (284, 452), "band": (345, 408)},
		{"name": "buffer_tube", "x": (1884, 1960), "band": (318, 430)},
	],
}


def main() -> None:
	tl.GUNS["br4"] = BR4
	debug = sys.argv[sys.argv.index("--debug") + 1] if "--debug" in sys.argv else None
	tl.trace("br4", debug)


if __name__ == "__main__":
	main()

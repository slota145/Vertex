#!/usr/bin/env python3
"""Przerabia surowe obrazy z Gemini (docs/concepts/textures/) na tekstury gry (assets/textures/).

Tylko numpy + Pillow. Uruchom z katalogu repo:  python3 tools/textures/process_textures.py
Każdy krok jest deterministyczny, więc ponowne uruchomienie daje te same pliki.

Rodzaje obróbki:
- tile:   kafel bez szwów (przenikanie brzegów w obu osiach), 1024 px, JPG + normal mapa z luminancji
- trim:   trim sheet, szew tylko w poziomie (paski biegną wzdłuż X)
- atlas:  arkusz zostaje w całości, tylko skalowanie
- magenta: tło #FF00FF -> przezroczystość, cięcie siatki komórek na osobne PNG
- black:  efekty na czarnym tle -> RGBA (alpha = jasność), cięcie klatek do atlasu albo osobnych plików
- grime:  brud na białym tle -> RGBA (alpha = ciemność)
- sky:    panorama 2:1, szew tylko w poziomie
"""
from __future__ import annotations

import os
import sys

import numpy as np
from PIL import Image, ImageDraw

SRC = "docs/concepts/textures"
DST = "assets/textures"

# --- pomocnicze ------------------------------------------------------------


def load(name: str) -> np.ndarray:
	return np.asarray(Image.open(os.path.join(SRC, name + ".jpg")).convert("RGB"), dtype=np.float32) / 255.0


def save(arr: np.ndarray, rel: str, quality: int = 90) -> None:
	path = os.path.join(DST, rel)
	os.makedirs(os.path.dirname(path), exist_ok=True)
	img = Image.fromarray(np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8))
	if rel.endswith(".jpg"):
		img.convert("RGB").save(path, quality=quality, optimize=True)
	else:
		img.save(path, optimize=True)
	print("  ", rel, img.size)


def resize(arr: np.ndarray, w: int, h: int) -> np.ndarray:
	mode = "RGBA" if arr.shape[2] == 4 else "RGB"
	img = Image.fromarray(np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8), mode)
	return np.asarray(img.resize((w, h), Image.LANCZOS), dtype=np.float32) / 255.0


def lum(arr: np.ndarray) -> np.ndarray:
	return arr[..., 0] * 0.299 + arr[..., 1] * 0.587 + arr[..., 2] * 0.114


def blend_seam(arr: np.ndarray, axis: int, frac: float) -> np.ndarray:
	"""Przenika ostatnie `m` pikseli z pierwszymi i obcina je: obraz zawija się bez szwu,
	a poza wąskim pasem przy krawędzi zostaje nietknięty."""
	n = arr.shape[axis]
	m = max(2, int(n * frac))
	a = np.linspace(0.0, 1.0, m, dtype=np.float32)
	shape = [1] * arr.ndim
	shape[axis] = m
	a = a.reshape(shape)
	head = np.take(arr, range(0, m), axis=axis)
	tail = np.take(arr, range(n - m, n), axis=axis)
	mid = np.take(arr, range(m, n - m), axis=axis)
	return np.concatenate([head * a + tail * (1.0 - a), mid], axis=axis)


def blur_wrap(h: np.ndarray, r: int) -> np.ndarray:
	"""Rozmycie pudełkowe x3 (≈ gauss) z zawijaniem."""
	for _ in range(3):
		for axis in (0, 1):
			acc = np.zeros_like(h)
			for k in range(-r, r + 1):
				acc += np.roll(h, k, axis=axis)
			h = acc / (2 * r + 1)
	return h


def blur_axis(h: np.ndarray, r: int, axis: int) -> np.ndarray:
	"""Rozmycie pudełkowe wzdłuż jednej osi, z zawijaniem."""
	acc = np.zeros_like(h)
	for k in range(-r, r + 1):
		acc += np.roll(h, k, axis=axis)
	return acc / (2 * r + 1)


def remove_spots(img: np.ndarray, threshold: float = 0.05, r: int = 8) -> np.ndarray:
	"""Zamalowuje małe ciemne plamki (dziury po ściągach szalunku), a zostawia linie (fugi, zacieki):
	plamka jest ciemniejsza od otoczenia i w poziomie, i w pionie, linia tylko w poprzek siebie.
	Plamki dostają piksele z przesuniętej kopii kafla (przesunięcie bez plamek i linii), miękko wtopione."""
	l = lum(img)
	dark_x = blur_axis(l, r, 1) - l
	dark_y = blur_axis(l, r, 0) - l
	spots = ((dark_x > threshold) & (dark_y > threshold)).astype(np.float32)
	for _ in range(6):  # z jaśniejszym brzegiem dziury
		spots = np.maximum.reduce([spots, np.roll(spots, 1, 0), np.roll(spots, -1, 0), np.roll(spots, 1, 1),
			np.roll(spots, -1, 1)])
	busy = ((dark_x > threshold * 0.6) | (dark_y > threshold * 0.6)).astype(np.float32)
	best, best_shift = None, (0, 0)
	n = img.shape[0]
	for sy in range(n // 16, n // 2, n // 32):
		for sx in range(n // 16, n // 2, n // 32):
			score = float((spots * np.roll(busy, (sy, sx), axis=(0, 1))).sum())
			if best is None or score < best:
				best, best_shift = score, (sy, sx)
	soft = np.clip(blur_wrap(spots, 2) * 1.8, 0.0, 1.0)[..., None]
	donor = np.roll(img, best_shift, axis=(0, 1))
	return img * (1.0 - soft) + donor * soft


def remove_lane_line(img: np.ndarray, pad: int = 5, feather: int = 18) -> np.ndarray:
	"""Usuwa wpieczoną pionową linię pasa ruchu (jasne kolumny): pas z linią dostaje piksele z kopii kafla
	przesuniętej w poziomie (przesunięcie najlepiej pasujące na brzegach pasa, wyrównana jasność), miękko
	wtopione. Oznakowanie dróg rysuje gra (`RoadKit`)."""
	col = lum(img).mean(axis=0)
	bright = np.nonzero(col > np.median(col) + 0.08)[0]
	if bright.size == 0:
		return img
	lo, hi = int(bright.min()) - pad, int(bright.max()) + pad
	n = img.shape[1]
	x = np.arange(n, dtype=np.float32)
	mask = np.clip(np.minimum(x - (lo - feather), (hi + feather) - x) / feather, 0.0, 1.0)
	edges = ((mask > 0.0) & (mask < 1.0)).astype(np.float32)[None, :, None]
	best, best_shift = None, n // 3
	for shift in range(n // 10, n - n // 10, 4):
		donor = np.roll(img, shift, axis=1)
		if np.any(col[(np.arange(lo, hi) - shift) % n] > np.median(col) + 0.05):
			continue  # dawca nie może zawierać linii
		cost = float((((img - donor) ** 2) * edges).sum())
		if best is None or cost < best:
			best, best_shift = cost, shift
	donor = np.roll(img, best_shift, axis=1)
	band = mask > 0.0
	donor = donor - donor[:, band].mean(axis=(0, 1)) + img[:, ~band].mean(axis=(0, 1))
	return img * (1.0 - mask[None, :, None]) + donor * mask[None, :, None]


def normal_map(arr: np.ndarray, strength: float) -> np.ndarray:
	"""Normal mapa (OpenGL, +Y w górę) z jasności: jasne = wyżej. Zawija się jak kafel."""
	h = blur_wrap(lum(arr), 1)
	# Wysokość z detali średniej skali (bez płaskiego gradientu oświetlenia z obrazu).
	h = h - blur_wrap(h, 24) * 0.85
	dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
	dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
	s = strength * arr.shape[1] / 256.0
	nx, ny, nz = -dx * s, dy * s, np.ones_like(h)
	ln = np.sqrt(nx * nx + ny * ny + nz * nz)
	return np.stack([nx / ln, ny / ln, nz / ln], axis=-1) * 0.5 + 0.5


def key_magenta(arr: np.ndarray) -> np.ndarray:
	"""Tło #FF00FF -> alpha, z usunięciem fioletowej poświaty z półprzezroczystych krawędzi."""
	r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
	m = np.minimum(r, b) - g  # 1 dla czystej magenty
	alpha = np.clip((0.62 - m) / 0.4, 0.0, 1.0)
	key = np.array([1.0, 0.0, 1.0], dtype=np.float32)
	a = np.maximum(alpha, 1e-3)[..., None]
	rgb = np.clip((arr - (1.0 - alpha)[..., None] * key) / a, 0.0, 1.0)
	return np.concatenate([rgb, alpha[..., None]], axis=-1)


def key_magenta_outside(arr: np.ndarray, despill: bool = False) -> np.ndarray:
	"""Jak key_magenta, ale tłem jest tylko magenta połączona z brzegiem komórki (flood fill z narożników).
	Fiolet wewnątrz ikon psioniki i ciemne środki dziur po kulach zostają nieprzezroczyste."""
	r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
	near = (np.minimum(r, b) - g) > 0.3
	mask = Image.fromarray(near.astype(np.uint8) * 255, "L").copy()
	h, w = near.shape
	for xy in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
		if mask.getpixel(xy) == 255:
			ImageDraw.floodfill(mask, xy, 128)
	outside = np.asarray(mask) == 128
	for _ in range(3):  # poszerzenie o 3 px na wygładzone krawędzie
		outside = outside | np.roll(outside, 1, 0) | np.roll(outside, -1, 0) | np.roll(outside, 1, 1) | np.roll(outside, -1, 1)
	keyed = key_magenta(arr)
	keyed[..., 3] = np.where(outside, keyed[..., 3], 1.0)
	keyed[..., :3] = np.where(outside[..., None], keyed[..., :3], arr)
	if despill:
		rgb = keyed[..., :3]
		spill = np.clip(np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1], 0.0, 1.0) * 0.6
		rgb[..., 0] -= spill
		rgb[..., 2] -= spill
	return keyed


def dark_box(cell: np.ndarray, threshold: float = 0.16) -> np.ndarray:
	"""Przycina komórkę efektu do czarnego pola (odcina szare i białe przerwy między klatkami)."""
	dark = cell.max(axis=-1) < threshold
	rows = np.nonzero(dark.mean(axis=1) > 0.5)[0]
	cols = np.nonzero(dark.mean(axis=0) > 0.5)[0]
	if len(rows) == 0 or len(cols) == 0:
		return cell
	pad = 3
	return cell[rows.min() + pad:rows.max() + 1 - pad, cols.min() + pad:cols.max() + 1 - pad]


def key_black(arr: np.ndarray, floor: float = 0.045) -> np.ndarray:
	"""Czarne tło -> alpha = najjaśniejszy kanał (efekty addytywne i dym)."""
	mx = arr.max(axis=-1)
	alpha = np.clip((mx - floor) / (1.0 - floor), 0.0, 1.0)
	rgb = np.clip(arr / np.maximum(mx, 1e-3)[..., None], 0.0, 1.0)
	return np.concatenate([rgb, alpha[..., None]], axis=-1)


def key_white(arr: np.ndarray) -> np.ndarray:
	"""Białe tło -> alpha = ciemność (brud, zacieki)."""
	l = lum(arr)
	alpha = np.clip((0.93 - l) / 0.75, 0.0, 1.0)
	rgb = np.clip(arr / np.maximum(arr.max(axis=-1), 1e-3)[..., None] * 0.35, 0.0, 1.0)
	return np.concatenate([rgb, alpha[..., None]], axis=-1)


def cells(arr: np.ndarray, cols: int, rows: int, inset: float = 0.0) -> list[np.ndarray]:
	"""Równa siatka komórek (wiersz po wierszu), opcjonalnie z marginesem na przerwy."""
	h, w = arr.shape[:2]
	out = []
	for j in range(rows):
		for i in range(cols):
			x0, x1 = int(w * i / cols), int(w * (i + 1) / cols)
			y0, y1 = int(h * j / rows), int(h * (j + 1) / rows)
			dx, dy = int((x1 - x0) * inset), int((y1 - y0) * inset)
			out.append(arr[y0 + dy:y1 - dy, x0 + dx:x1 - dx])
	return out


def magenta_box(cell: np.ndarray) -> np.ndarray:
	"""Przycina komórkę do prostokąta magentowego tła (odcina białe przerwy między komórkami)."""
	r, g, b = cell[..., 0], cell[..., 1], cell[..., 2]
	mask = (np.minimum(r, b) - g) > 0.55
	ys, xs = np.nonzero(mask)
	if len(xs) == 0:
		return cell
	pad = 5
	return cell[ys.min() + pad:ys.max() + 1 - pad, xs.min() + pad:xs.max() + 1 - pad]


def fit_square(rgba: np.ndarray, size: int, margin: float = 0.04, crop_alpha: bool = False) -> np.ndarray:
	"""Wpisuje RGBA w kwadrat `size` (proporcje zachowane, przezroczyste tło)."""
	if crop_alpha:
		ys, xs = np.nonzero(rgba[..., 3] > 0.02)
		if len(xs):
			rgba = rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
	h, w = rgba.shape[:2]
	inner = int(size * (1.0 - 2 * margin))
	scale = inner / max(w, h)
	nw, nh = max(1, round(w * scale)), max(1, round(h * scale))
	# Skalowanie z przemnożoną alfą, żeby krawędzie nie łapały koloru tła.
	pre = np.concatenate([rgba[..., :3] * rgba[..., 3:], rgba[..., 3:]], axis=-1)
	pre = resize(pre, nw, nh)
	out = np.zeros((size, size, 4), dtype=np.float32)
	x0, y0 = (size - nw) // 2, (size - nh) // 2
	out[y0:y0 + nh, x0:x0 + nw] = pre
	a = np.maximum(out[..., 3:], 1e-4)
	out[..., :3] = np.where(out[..., 3:] > 1e-4, out[..., :3] / a, 0.0)
	return out


def atlas(frames: list[np.ndarray], cols: int, cell: int) -> np.ndarray:
	rows = (len(frames) + cols - 1) // cols
	out = np.zeros((rows * cell, cols * cell, frames[0].shape[2]), dtype=np.float32)
	for k, f in enumerate(frames):
		y, x = (k // cols) * cell, (k % cols) * cell
		out[y:y + cell, x:x + cell] = f
	return out


# --- zestawy ---------------------------------------------------------------

# kod źródła -> (plik wyjściowy, siła normal mapy, czy jest maska emisji)
TILES = {
	"I1a_concrete_formwork": ("city/concrete", 2.0),
	"I1b_roof_membrane_v1": ("city/roof", 2.0),
	"I1c_paving_v1": ("city/paving", 2.5),
	"I1d_asphalt": ("city/asphalt", 1.5),
	"I2a_facade_apartment": ("city/facade_apartment", 2.0),
	"I2b_facade_office": ("city/facade_office", 2.0),
	"I2c_facade_corporate": ("city/facade_corporate", 1.5),
	"I3a_grating": ("city/grating", 3.0),
	"I3b_corrugated": ("city/corrugated", 3.0),
	"I3c_structural_steel": ("city/steel", 2.0),
	"I3d_machinery_panels": ("city/machinery", 2.5),
	"I5a_office_floor_v1": ("interior/office_floor", 2.0),
	"I5b_interior_wall_v1": ("interior/wall", 1.0),
	"I5c_ceiling": ("interior/ceiling", 2.0),
	"I5d_tunnel_wall": ("interior/tunnel_wall", 2.0),
	"I6a_plywood": ("base/plywood", 1.5),
	"I6b_tarp": ("base/tarp", 2.5),
	"I6c_sandbags": ("base/sandbags", 3.0),
	"I6d_container": ("base/container", 3.0),
}
EMISSION = {"I2a_facade_apartment", "I2b_facade_office", "I2c_facade_corporate"}
SEAM = 0.05

ICON_SETS = {
	"I12a_icons_gun": (4, 2, "skills", ["gun_thrifty", "gun_quick_hand", "gun_hunter_sense", "gun_piercing",
		"gun_ricochet", "gun_weak_points", "gun_dead_eye", "gun_mark_targets"]),
	"I12b_icons_melee": (4, 2, "skills", ["melee_long_lunge", "melee_steel_wall", "melee_riposte", "melee_charged",
		"melee_execute", "melee_chain", "melee_throw", "melee_thousand_cuts"]),
	"I12c_icons_psi": (5, 2, "skills", ["psi_push", "psi_antigrav_jump", "psi_light_bend", "psi_telekinesis",
		"psi_decoy", "psi_barrier", "psi_black_hole", "psi_hijack", "psi_gravity_walk", "psi_time_slow"]),
	"I12d_icons_mobility": (4, 3, "skills", ["mob_long_rope", "mob_gas_dash", "mob_slide", "mob_slingshot",
		"mob_double_hooks", "mob_parkour", "mob_ground_pound", "mob_hook_pull", "mob_hook_board", "mob_ride",
		"mob_jetpack", "mob_meteor"]),
	"I12e_icons_items": (5, 4, "items", ["slot_barrel", "slot_core", "slot_sensor", "slot_blade", "slot_hilt",
		"slot_chamber", "slot_choke", "slot_emitter", "slot_capacitor", "slot_regulator", "scrap", "credits",
		"keycard", "medkit", "gas_can", "ammo_rifle", "shells", "data_core", "skill_point", "influence"]),
}


def do_tiles() -> None:
	print("kafle")
	for src, (out, strength) in TILES.items():
		img = blend_seam(blend_seam(load(src), 1, SEAM), 0, SEAM)
		img = resize(img, 1024, 1024)
		if src == "I1d_asphalt":
			img = remove_lane_line(img)
		save(img, out + ".jpg")
		save(normal_map(img, strength), out + "_n.jpg", 95)
		if src in EMISSION:
			em = blend_seam(blend_seam(load(src + "_emission"), 1, SEAM), 0, SEAM)
			save(resize(em, 512, 512), out + "_em.jpg")
	# Posadzka: beton szalunkowy bez dziur po ściągach (fugi zostają jako szczeliny dylatacyjne).
	floor = remove_spots(resize(blend_seam(blend_seam(load("I1a_concrete_formwork"), 1, SEAM), 0, SEAM), 1024, 1024))
	save(floor, "city/concrete_floor.jpg")
	save(normal_map(floor, 2.0), "city/concrete_floor_n.jpg", 95)
	# Siatka z drutu: kafel z alfą (magenta).
	img = blend_seam(blend_seam(load("I6e_chainlink"), 1, SEAM), 0, SEAM)
	fence = key_magenta(resize(img, 1024, 1024))
	fence[..., :3] = lum(fence[..., :3])[..., None]  # drut bez zielonej obwódki po kluczowaniu
	save(fence, "base/chainlink.png")


def do_trims() -> None:
	print("trim sheety i atlasy")
	for src, out in (("I4a_trim_city", "city/trim"), ("I4b_trim_robot", "enemies/trim_robot")):
		img = resize(blend_seam(load(src), 1, SEAM), 1024, 1024)
		save(img, out + ".jpg")
		save(normal_map(img, 2.0), out + "_n.jpg", 95)
	save(resize(load("I4c_trim_weapon"), 1024, 1024), "weapons/detail_atlas.jpg")
	save(resize(load("I5e_crates_v1"), 1024, 1024), "interior/crates.jpg")
	save(resize(load("I9b_hero_outfit"), 1024, 1024), "characters/hero_outfit_atlas.jpg")
	save(resize(load("I7c_pictograms"), 1024, 1024), "decals/pictograms.jpg")
	board = load("I6f_mission_board")
	save(resize(board, 1024, round(1024 * board.shape[0] / board.shape[1])), "base/mission_board.jpg")
	for k, c in enumerate(cells(load("I7a_billboards"), 2, 2, 0.012)):
		save(resize(c, 1024, 576), f"city/billboard_{k + 1}.jpg")
	for k, c in enumerate(cells(load("I7b_posters"), 3, 2, 0.04)):
		save(resize(c, 384, 512), f"city/poster_{k + 1}.jpg")


def do_decals() -> None:
	print("naklejki")
	for src, cols, rows, out in (("I8b_graffiti", 4, 2, "graffiti"), ("I8c_impacts", 4, 2, "impact"),
			("I9a_robot_decals", 4, 4, "robot")):
		frames = [fit_square(key_magenta_outside(magenta_box(c), True), 256, 0.0) for c in cells(load(src), cols, rows)]
		save(atlas(frames, cols, 256), f"decals/{out}_atlas.png")
	frames = [fit_square(key_white(c), 256, 0.0) for c in cells(load("I8a_grime"), 4, 2, 0.02)]
	save(atlas(frames, 4, 256), "decals/grime_atlas.png")
	towers = [key_magenta_outside(magenta_box(c)) for c in cells(load("I10c_distant_towers"), 6, 1)]
	frames = [fit_square(t, 512, 0.0) for t in towers]
	save(atlas(frames, 6, 512), "sky/distant_towers.png")
	do_emblem()
	do_road_paint()


def wrap_noise(n: int, cells_count: int, rng: np.random.Generator) -> np.ndarray:
	"""Gładki szum wartości bez szwów (0..1): siatka losowych wartości 3x3 skalowana dwusześciennie,
	środkowa kopia (sąsiednie dają zawinięcie)."""
	grid = np.tile(rng.random((cells_count, cells_count)).astype(np.float32), (3, 3))
	big = Image.fromarray(grid, mode="F").resize((n * 3, n * 3), Image.BICUBIC)
	return np.clip(np.asarray(big, dtype=np.float32)[n:2 * n, n:2 * n], 0.0, 1.0)


def do_road_paint() -> None:
	"""Farba oznakowania dróg (proceduralnie, bez źródła z Gemini): jasna szarość z brudem, alfa = przetarcia
	(łaty i drobne dziurki). Gra mnoży ją przez biel albo żółć (`CityStyle.paint_*`, alpha scissor)."""
	rng = np.random.default_rng(1337)
	n = 512
	broad = wrap_noise(n, 6, rng) * 0.6 + wrap_noise(n, 18, rng) * 0.3 + wrap_noise(n, 60, rng) * 0.1
	alpha = np.clip((broad - 0.3) / 0.08, 0.0, 1.0)
	alpha *= (wrap_noise(n, 140, rng) > 0.12).astype(np.float32)
	worn = np.clip((broad - 0.3) / 0.3, 0.0, 1.0)
	shade = 0.8 + 0.14 * wrap_noise(n, 40, rng) - 0.12 * (1.0 - worn)
	rgb = np.repeat(shade[..., None], 3, axis=2)
	save(np.concatenate([rgb, alpha[..., None]], axis=-1), "decals/road_paint.png")


def do_emblem() -> None:
	"""Emblemat korporacji (piktogram 12 z I7c) jako świecący znak na wieżach: ciemne tło -> przezroczyste."""
	emblem = cells(load("I7c_pictograms"), 4, 4, 0.05)[12]
	save(fit_square(key_black(emblem, 0.24), 256, 0.02), "decals/corp_emblem.png")


def do_fx() -> None:
	print("efekty")
	save(atlas([fit_square(key_black(dark_box(c)), 256, 0.02) for c in cells(load("I11a_muzzle_flash"), 4, 2)], 4, 256),
		"fx/muzzle_flash.png")
	save(atlas([fit_square(key_black(dark_box(c)), 256, 0.02) for c in cells(load("I11b_sparks"), 4, 2)], 4, 256),
		"fx/sparks.png")
	# Flipbooki 4x4: klatki bez przycinania (rozmiar kuli rośnie z czasem).
	for src, out in (("I11c_smoke", "smoke"), ("I11d_explosion", "explosion")):
		frames = [resize(key_black(dark_box(c)), 256, 256) for c in cells(load(src), 4, 4)]
		save(atlas(frames, 4, 256), f"fx/{out}_flipbook.png")
	for src, out in (("I11e_rings", "rings"), ("I11f_psi", "psi")):
		frames = [resize(key_black(dark_box(c)), 512, 512) for c in cells(load(src), 2, 2)]
		save(atlas(frames, 2, 512), f"fx/{out}.png")
	names = ["trail_slash", "trail_rope", "trail_tracer", "trail_energy"]
	for name, c in zip(names, cells(load("I11g_trails"), 1, 4, 0.0)):
		h = c.shape[0]
		c = c[int(h * 0.1):int(h * 0.9)]
		save(resize(key_black(blend_seam(c, 1, 0.04)), 1024, 128), f"fx/{name}.png")
	hexes = key_black(resize(blend_seam(blend_seam(load("I11h_shield_hex"), 1, SEAM), 0, SEAM), 1024, 1024))
	save(hexes, "fx/shield_hex.png")


def do_icons() -> None:
	print("ikony")
	for src, (cols, rows, folder, names) in ICON_SETS.items():
		for name, c in zip(names, cells(load(src), cols, rows)):
			save(fit_square(key_magenta_outside(magenta_box(c)), 256, 0.03, crop_alpha=True), f"icons/{folder}/{name}.png")


def do_sky() -> None:
	print("niebo")
	for src, out in (("I10a_sky_golden_v2", "sky/panorama_golden"), ("I10b_sky_night", "sky/panorama_night")):
		save(resize(blend_seam(load(src), 1, 0.03), 4096, 2048), out + ".jpg", 92)


def main() -> None:
	if not os.path.isdir(SRC):
		sys.exit("uruchom z katalogu repo")
	steps = {"tiles": do_tiles, "trims": do_trims, "decals": do_decals, "fx": do_fx, "icons": do_icons, "sky": do_sky}
	only = sys.argv[1:] or list(steps)
	for k in only:
		steps[k]()


if __name__ == "__main__":
	main()

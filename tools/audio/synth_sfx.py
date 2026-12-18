#!/usr/bin/env python3
"""Syntetyczne placeholdery dźwięków broni i trafień (do czasu prawdziwych nagrań).

Użycie: python3 tools/audio/synth_sfx.py  -> zapisuje assets/audio/sfx/*.wav
Deterministyczne (stałe ziarno), więc ponowne uruchomienie daje te same pliki.
"""
import pathlib
import wave

import numpy as np

SR = 44100
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets" / "audio" / "sfx"
rng = np.random.default_rng(1337)


def t_axis(seconds: float) -> np.ndarray:
    return np.arange(int(SR * seconds)) / SR


def noise(seconds: float) -> np.ndarray:
    return rng.uniform(-1.0, 1.0, int(SR * seconds))


def env(t: np.ndarray, tau: float, attack: float = 0.0005) -> np.ndarray:
    a = np.clip(t / attack, 0.0, 1.0)
    return a * np.exp(-t / tau)


def lowpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    alpha = 1.0 - np.exp(-2.0 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += alpha * (v - acc)
        y[i] = acc
    return y


def highpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    return x - lowpass(x, cutoff)


def sweep(t: np.ndarray, f0: float, f1: float, tau: float) -> np.ndarray:
    freq = f1 + (f0 - f1) * np.exp(-t / tau)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    return np.sin(phase)


def pad(x: np.ndarray, seconds: float) -> np.ndarray:
    n = int(SR * seconds)
    return np.pad(x, (0, max(0, n - len(x))))[:n]


def save(name: str, x: np.ndarray, peak: float = 0.95, fade_out: bool = True) -> None:
    x = np.tanh(x * 1.2)  # lekkie nasycenie = więcej „mięsa”
    x = x / max(1e-9, np.max(np.abs(x))) * peak
    if fade_out:  # pętle (fade_out=False) muszą się zszywać bez wyciszenia
        fade = min(len(x), int(SR * 0.01))
        x[-fade:] *= np.linspace(1.0, 0.0, fade)
    data = (x * 32767).astype(np.int16)
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("saved", OUT / f"{name}.wav")


def rifle_shot() -> np.ndarray:
    d = 0.55
    t = t_axis(d)
    crack = highpass(noise(d), 2500) * env(t, 0.008) * 1.2
    body = lowpass(noise(d), 1800) * env(t, 0.045) * 1.5
    thump = sweep(t, 140, 48, 0.03) * env(t, 0.09, 0.002) * 1.6
    tail = lowpass(noise(d), 600) * env(t, 0.22, 0.01) * 0.35
    mech = highpass(noise(d), 4000) * env(np.maximum(t - 0.06, 0), 0.006) * (t > 0.06) * 0.25
    return crack + body + thump + tail + mech


def enemy_shot() -> np.ndarray:
    d = 0.35
    t = t_axis(d)
    zap = sweep(t, 2400, 500, 0.04) * env(t, 0.07) * 0.9
    buzz = np.sign(sweep(t, 900, 300, 0.05)) * env(t, 0.04) * 0.25
    hiss = highpass(noise(d), 3000) * env(t, 0.03) * 0.5
    return zap + buzz + hiss


def hit_tick() -> np.ndarray:
    d = 0.08
    t = t_axis(d)
    return (np.sin(2 * np.pi * 2900 * t) * 0.8 + np.sin(2 * np.pi * 4300 * t) * 0.4) * env(t, 0.012)


def crit_ping() -> np.ndarray:
    d = 0.25
    t = t_axis(d)
    a = np.sin(2 * np.pi * 1760 * t) * env(t, 0.05)
    b = np.sin(2 * np.pi * 2637 * t) * env(np.maximum(t - 0.04, 0), 0.07) * (t > 0.04)
    return a * 0.7 + b * 0.8 + hit_tick_pad(d) * 0.6


def hit_tick_pad(d: float) -> np.ndarray:
    return pad(hit_tick(), d)


def metal_clang(d: float, base: float, tau: float) -> np.ndarray:
    t = t_axis(d)
    ratios = [1.0, 2.76, 5.40, 8.93]
    x = sum(np.sin(2 * np.pi * base * r * t) * env(t, tau / (1 + i * 0.6)) / (1 + i) for i, r in enumerate(ratios))
    return x


def part_break() -> np.ndarray:
    d = 0.5
    t = t_axis(d)
    crunch = lowpass(noise(d), 3000) * env(t, 0.05) * 1.2
    return crunch + metal_clang(d, 430, 0.18) * 0.9


def kill_boom() -> np.ndarray:
    d = 1.0
    t = t_axis(d)
    boom = sweep(t, 110, 35, 0.08) * env(t, 0.25, 0.003) * 1.8
    blast = lowpass(noise(d), 1200) * env(t, 0.12) * 1.3
    debris = highpass(noise(d), 2000) * env(t, 0.3, 0.02) * 0.2
    return boom + blast + debris + metal_clang(d, 310, 0.35) * 0.6 + pad(crit_ping(), d) * 0.5


def click(d: float, at: float, freq: float = 3200.0) -> np.ndarray:
    t = t_axis(d)
    shifted = np.maximum(t - at, 0)
    return (highpass(noise(d), freq) * env(shifted, 0.006) + np.sin(2 * np.pi * 900 * t) * env(shifted, 0.015) * 0.5) * (t >= at)


def reload() -> np.ndarray:
    d = 1.5
    return click(d, 0.05) + click(d, 0.12, 2000) * 0.7 + click(d, 1.05) + click(d, 1.18, 1500) * 1.2


def dry_fire() -> np.ndarray:
    return click(0.12, 0.0, 2500) * 0.8


def player_hurt() -> np.ndarray:
    d = 0.35
    t = t_axis(d)
    return sweep(t, 220, 60, 0.05) * env(t, 0.1, 0.003) * 1.4 + lowpass(noise(d), 900) * env(t, 0.06) * 0.6


def katana_swing() -> np.ndarray:
    d = 0.32
    t = t_axis(d)
    swell = np.sin(np.pi * np.clip(t / 0.22, 0, 1)) ** 2
    whoosh = highpass(lowpass(noise(d), 3500), 500) * swell
    whistle = sweep(t, 900, 1500, 0.1) * swell * 0.12
    return whoosh * 1.4 + whistle


def katana_hit() -> np.ndarray:
    d = 0.6
    t = t_axis(d)
    slice_ = highpass(noise(d), 3000) * env(t, 0.03) * 1.2
    thud = sweep(t, 180, 60, 0.03) * env(t, 0.07, 0.002) * 1.3
    crunch = lowpass(noise(d), 2500) * env(t, 0.05) * 0.9
    return slice_ + thud + crunch + metal_clang(d, 820, 0.2) * 0.7


def katana_block() -> np.ndarray:
    d = 0.7
    t = t_axis(d)
    hiss = highpass(noise(d), 5000) * env(t, 0.04) * 0.6
    return metal_clang(d, 1240, 0.3) * 1.2 + metal_clang(d, 610, 0.2) * 0.5 + hiss


def weapon_switch() -> np.ndarray:
    d = 0.3
    return click(d, 0.0, 2500) * 0.6 + click(d, 0.12, 1800) * 0.8


def loot_pickup() -> np.ndarray:
    d = 0.3
    t = t_axis(d)
    a = np.sin(2 * np.pi * 1320 * t) * env(t, 0.06)
    b = np.sin(2 * np.pi * 1980 * t) * env(np.maximum(t - 0.05, 0), 0.08) * (t > 0.05)
    return a * 0.7 + b * 0.8


def scrap_pickup() -> np.ndarray:
    d = 0.15
    t = t_axis(d)
    return metal_clang(d, 1900, 0.03) * 0.8 + highpass(noise(d), 4000) * env(t, 0.01) * 0.3


def loot_deliver() -> np.ndarray:
    d = 1.2
    t = t_axis(d)
    notes = [523.25, 659.25, 783.99, 1046.5]
    x = np.zeros_like(t)
    for i, f in enumerate(notes):
        start = i * 0.08
        shifted = np.maximum(t - start, 0)
        x += np.sin(2 * np.pi * f * t) * env(shifted, 0.35, 0.005) * (t >= start) * 0.5
    return x + sweep(t, 80, 50, 0.2) * env(t, 0.3, 0.01) * 0.6


def drone_hum() -> np.ndarray:
    """Pętla 1 s: brzęczenie wirników (pełne okresy, ogon szumu wmieszany w początek)."""
    d = 1.0
    xfade = 0.15
    n = int(SR * d)
    m = int(SR * xfade)
    t = np.arange(n + m) / SR
    blade = sum(np.sin(2 * np.pi * 116 * k * t) / k for k in range(1, 7))
    flutter = 0.65 + 0.35 * np.sin(2 * np.pi * 29 * t)
    air = lowpass(rng.uniform(-1.0, 1.0, n + m), 900) * 1.6
    x = blade * flutter * 0.5 + air + np.sin(2 * np.pi * 58 * t) * 0.3
    ramp = np.linspace(0.0, 1.0, m)
    x[:m] = x[:m] * ramp + x[n:n + m] * (1.0 - ramp)
    return x[:n]


def drone_beep() -> np.ndarray:
    d = 0.12
    t = t_axis(d)
    gate = np.clip(t / 0.004, 0, 1) * np.clip((d - t) / 0.02, 0, 1)
    return (np.sin(2 * np.pi * 1760 * t) + np.sin(2 * np.pi * 2640 * t) * 0.4) * gate


def wall_step() -> np.ndarray:
    d = 0.14
    t = t_axis(d)
    thud = sweep(t, 160, 70, 0.03) * env(t, 0.035, 0.002)
    grit = lowpass(noise(d), 2500) * env(t, 0.02) * 0.5
    return thud + grit


def ammo_pickup() -> np.ndarray:
    d = 0.22
    t = t_axis(d)
    box = sweep(t, 300, 140, 0.02) * env(t, 0.03) * 0.6
    return box + click(d, 0.0, 2600) + click(d, 0.07, 3400) * 0.8 + click(d, 0.12, 3000) * 0.6


def medkit_use() -> np.ndarray:
    d = 0.45
    t = t_axis(d)
    hiss = highpass(noise(d), 3000) * env(t, 0.06) * 0.3
    tone = np.zeros_like(t)
    for i, f in enumerate((660, 880, 1320)):
        start = i * 0.08
        tt = np.clip(t - start, 0.0, None)
        tone += np.sin(2 * np.pi * f * tt) * env(tt, 0.12, 0.004) * (t >= start)
    return tone * 0.6 + hiss


def gas_refill() -> np.ndarray:
    d = 0.5
    t = t_axis(d)
    rush = lowpass(noise(d), 1800) * np.clip(t / 0.05, 0, 1) * np.exp(-t / 0.25)
    rise = np.sin(2 * np.pi * np.cumsum(180 + 700 * t) / SR) * env(t, 0.2, 0.02) * 0.3
    return rush + rise + click(d, 0.0, 2200) * 0.7


def shield_hit() -> np.ndarray:
    """Elektryczne „bzyk” trafienia w tarczę: wysoki dzwonek + szum."""
    d = 0.25
    t = t_axis(d)
    ring = (np.sin(2 * np.pi * 1850 * t) + 0.6 * np.sin(2 * np.pi * 2770 * t)) * env(t, 0.05)
    fizz = highpass(noise(d), 4000) * env(t, 0.03) * 0.5
    wobble = 1.0 + 0.4 * np.sin(2 * np.pi * 70 * t)
    return (ring * wobble) * 0.6 + fizz


def shield_break() -> np.ndarray:
    """Pęknięcie tarczy: opadający ton i trzask szkła."""
    d = 0.6
    t = t_axis(d)
    fall = sweep(t, 1600, 120, 0.12) * env(t, 0.25, 0.002)
    crack = highpass(noise(d), 2500) * env(t, 0.08) * 0.8
    low = np.sin(2 * np.pi * 90 * t) * env(t, 0.15, 0.003) * 0.5
    return fall * 0.7 + crack + low


def shield_recharge() -> np.ndarray:
    """Start odnowy tarczy: narastający ton."""
    d = 0.7
    t = t_axis(d)
    freq = 300 + 1100 * (t / d) ** 1.5
    tone = np.sin(2 * np.pi * np.cumsum(freq) / SR)
    shape = np.clip(t / 0.05, 0, 1) * np.clip((d - t) / 0.15, 0, 1)
    shimmer = highpass(noise(d), 5000) * 0.15 * shape
    return tone * shape * 0.6 + shimmer


def shotgun_shot() -> np.ndarray:
    """Strzał śrutem: szeroki huk, głęboki dół i długi ogon."""
    d = 0.9
    t = t_axis(d)
    crack = highpass(noise(d), 1800) * env(t, 0.012) * 1.3
    body = lowpass(noise(d), 1200) * env(t, 0.07) * 2.0
    thump = sweep(t, 110, 38, 0.05) * env(t, 0.14, 0.002) * 2.2
    tail = lowpass(noise(d), 450) * env(t, 0.35, 0.01) * 0.5
    return crack + body + thump + tail


def shotgun_pump() -> np.ndarray:
    """Pompka: dwa suche kliknięcia z szurnięciem."""
    d = 0.42
    t = t_axis(d)
    slide = lowpass(noise(d), 2500) * env(np.maximum(t - 0.03, 0), 0.05) * (t > 0.03) * 0.4
    return click(d, 0.0, 1400) * 1.1 + slide + click(d, 0.2, 1800) * 1.2


def shell_insert() -> np.ndarray:
    """Wsunięcie naboju do magazynka."""
    d = 0.18
    t = t_axis(d)
    return click(d, 0.0, 1100) + np.sin(2 * np.pi * 420 * t) * env(t, 0.03) * 0.4


def katana_parry() -> np.ndarray:
    """Idealna parada: jasny metaliczny dzwon i krótki trzask."""
    d = 0.7
    t = t_axis(d)
    ring = (np.sin(2 * np.pi * 2350 * t) + 0.7 * np.sin(2 * np.pi * 3520 * t) + 0.4 * np.sin(2 * np.pi * 5140 * t)) * env(t, 0.18)
    crack = highpass(noise(d), 3000) * env(t, 0.01) * 1.2
    low = np.sin(2 * np.pi * 180 * t) * env(t, 0.05, 0.001) * 0.6
    return ring * 0.6 + crack + low


def katana_air_slash() -> np.ndarray:
    """Cięcie w locie: długi, opadający świst."""
    d = 0.5
    t = t_axis(d)
    shape = np.clip(t / 0.06, 0, 1) * np.exp(-np.maximum(t - 0.06, 0) / 0.12)
    whoosh = lowpass(noise(d), 3500) * shape * 1.3
    tone = sweep(t, 900, 250, 0.12) * shape * 0.25
    return whoosh + tone


def psi_push() -> np.ndarray:
    """Psi-pchnięcie: głębokie uderzenie fali i opadający, drżący szum."""
    d = 0.9
    t = t_axis(d)
    thump = sweep(t, 160, 45, 0.12) * env(t, 0.25, 0.004) * 1.1
    wave_noise = lowpass(noise(d), 1800) * np.clip(t / 0.02, 0, 1) * np.exp(-t / 0.22) * 0.9
    shimmer = np.sin(2 * np.pi * (620 + 40 * np.sin(2 * np.pi * 9 * t)) * t) * env(t, 0.3, 0.02) * 0.25
    return thump + wave_noise + shimmer


def psi_jump() -> np.ndarray:
    """Skok antygrawitacyjny: rosnący, szklisty ton i podmuch."""
    d = 0.8
    t = t_axis(d)
    rise = sweep(t, 220, 980, 0.2) * np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.35) * 0.6
    air = lowpass(noise(d), 2500) * np.clip(t / 0.05, 0, 1) * np.exp(-t / 0.18) * 0.7
    return rise + air


def gas_dash() -> np.ndarray:
    """Dash gazem: krótki, ostry wyrzut gazu."""
    d = 0.4
    t = t_axis(d)
    burst = highpass(noise(d), 600) * np.clip(t / 0.005, 0, 1) * np.exp(-t / 0.09) * 1.2
    body = sweep(t, 300, 90, 0.06) * env(t, 0.08, 0.002) * 0.5
    return burst + body


def slide() -> np.ndarray:
    """Wślizg: szorowanie po betonie, cichnące."""
    d = 0.7
    t = t_axis(d)
    grit = lowpass(highpass(noise(d), 400), 3000)
    rough = 0.7 + 0.3 * np.sin(2 * np.pi * 23 * t)
    return grit * rough * np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.35) * 0.9


def katana_charge() -> np.ndarray:
    """Ładowanie ciosu: narastający, drżący szum stali (ok. 1 s)."""
    d = 1.1
    t = t_axis(d)
    grow = np.clip(t / 1.0, 0, 1) ** 1.5
    hum = np.sin(2 * np.pi * (180 + 520 * grow) * t) * (0.35 + 0.65 * grow) * 0.35
    shimmer = highpass(noise(d), 4000) * grow * 0.25
    return (hum + shimmer) * np.clip(t / 0.05, 0, 1)


def katana_heavy() -> np.ndarray:
    """Ładowany cios: ciężki świst i głuche uderzenie."""
    d = 0.7
    t = t_axis(d)
    shape = np.clip(t / 0.04, 0, 1) * np.exp(-np.maximum(t - 0.04, 0) / 0.14)
    whoosh = lowpass(noise(d), 2500) * shape * 1.2
    boom = sweep(t, 140, 40, 0.1) * env(t, 0.2, 0.003)
    return whoosh + boom * 0.9


def katana_execute() -> np.ndarray:
    """Egzekucja: ostre, metaliczne cięcie i niski pogłos."""
    d = 0.8
    t = t_axis(d)
    slice_ = highpass(noise(d), 2500) * env(t, 0.03) * 1.1
    ring = (np.sin(2 * np.pi * 1650 * t) + 0.5 * np.sin(2 * np.pi * 2480 * t)) * env(t, 0.22) * 0.45
    low = sweep(t, 110, 45, 0.15) * env(t, 0.3, 0.004) * 0.8
    return slice_ + ring + low


def slingshot() -> np.ndarray:
    """Proca: napięta linka puszcza — trzask i rosnący świst."""
    d = 0.6
    t = t_axis(d)
    snap = highpass(noise(d), 2000) * env(t, 0.015) * 0.9
    rise = sweep(t, 300, 1100, 0.15) * np.clip(t / 0.02, 0, 1) * np.exp(-t / 0.2) * 0.45
    air = lowpass(noise(d), 3000) * np.clip(t / 0.04, 0, 1) * np.exp(-t / 0.18) * 0.8
    return snap + rise + air


def ground_pound() -> np.ndarray:
    """Uderzenie z powietrza: głuchy, ciężki huk i kruszący się beton."""
    d = 1.0
    t = t_axis(d)
    boom = sweep(t, 110, 32, 0.18) * env(t, 0.35, 0.002) * 1.2
    crack = lowpass(noise(d), 4000) * env(t, 0.06, 0.001) * 0.9
    rubble = lowpass(highpass(noise(d), 300), 2000) * np.clip(t / 0.05, 0, 1) * np.exp(-t / 0.3) * 0.4
    return boom + crack + rubble


def bolt_release() -> np.ndarray:
    """Zamek zwolniony z zaczepu: krótkie szurnięcie i ciężkie metaliczne kłapnięcie."""
    d = 0.3
    t = t_axis(d)
    slide = highpass(lowpass(noise(d), 4000), 600) * env(t, 0.012) * 0.35
    clang = np.concatenate([np.zeros(int(SR * 0.035)), metal_clang(d, 620, 0.05)])[: len(t)]
    return slide + click(d, 0.035, 900) * 1.3 + clang * 0.5


def mag_out() -> np.ndarray:
    """Wyjęcie magazynka: klik zatrzasku i szurnięcie polimeru o gniazdo."""
    d = 0.32
    t = t_axis(d)
    slide = lowpass(highpass(noise(d), 500), 3000) * env(np.maximum(t - 0.02, 0), 0.07) * (t > 0.02) * 0.45
    return click(d, 0.0, 1800) * 1.1 + slide + np.sin(2 * np.pi * 260 * t) * env(t, 0.025) * 0.3


def mag_in() -> np.ndarray:
    """Wsunięcie magazynka: szurnięcie, twarde kłapnięcie zatrzasku i krótki metaliczny pogłos."""
    d = 0.35
    t = t_axis(d)
    slide = lowpass(highpass(noise(d), 400), 2500) * env(t, 0.03, 0.01) * 0.35
    snap = np.concatenate([np.zeros(int(SR * 0.045)), metal_clang(d, 780, 0.03)])[: len(t)]
    thud = np.sin(2 * np.pi * 140 * t) * env(np.maximum(t - 0.045, 0), 0.04) * (t > 0.045) * 0.6
    return slide + click(d, 0.045, 1300) * 1.4 + snap * 0.35 + thud


def bolt_pull() -> np.ndarray:
    """Dociągnięcie rączki zamka: zgrzyt sprężyny i suchy stuk w tylnym położeniu."""
    d = 0.22
    t = t_axis(d)
    scrape = highpass(lowpass(noise(d), 5000), 1200) * env(t, 0.05, 0.015) * 0.4
    return scrape + click(d, 0.06, 1600) * 0.9


def mag_drop() -> np.ndarray:
    """Pusty magazynek uderza o podłogę: głuchy stuk polimeru i podskok."""
    d = 0.4
    t = t_axis(d)
    hit = lowpass(noise(d), 1800) * env(t, 0.02) * 0.9 + np.sin(2 * np.pi * 190 * t) * env(t, 0.03) * 0.6
    bounce = np.maximum(t - 0.13, 0)
    hit2 = (lowpass(noise(d), 2200) * env(bounce, 0.015) * 0.4 + np.sin(2 * np.pi * 230 * t) * env(bounce, 0.02) * 0.3) * (t > 0.13)
    return hit + hit2 + metal_clang(d, 520, 0.025) * 0.15

def dead_eye_in() -> np.ndarray:
    """Martwe oko: czas zwalnia — opadający, głuchy „wuuum” i uderzenie serca."""
    d = 0.9
    t = t_axis(d)
    whoom = sweep(t, 420, 55, 0.22) * np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.4) * 0.8
    air = lowpass(noise(d), 900) * np.clip(t / 0.08, 0, 1) * np.exp(-t / 0.3) * 0.9
    beat = sweep(t, 70, 45, 0.05) * env(np.clip(t - 0.32, 0, None), 0.09, 0.004) * (t > 0.32) * 0.9
    return whoom + air + beat


def dead_eye_out() -> np.ndarray:
    """Martwe oko: czas wraca — krótki, rosnący świst."""
    d = 0.45
    t = t_axis(d)
    rise = sweep(t, 90, 520, 0.12) * np.clip(t / 0.02, 0, 1) * np.exp(-t / 0.15) * 0.6
    air = highpass(lowpass(noise(d), 3500), 400) * np.clip(t / 0.05, 0, 1) * np.exp(-t / 0.12) * 0.6
    return rise + air


def katana_throw() -> np.ndarray:
    """Rzut kataną: wirujące ostrze — pulsujący świst i metaliczny dzwięk."""
    d = 0.9
    t = t_axis(d)
    whirl = highpass(lowpass(noise(d), 2500), 500) * (0.35 + 0.65 * np.abs(np.sin(2 * np.pi * 7.0 * t)))
    whirl *= np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.5) * 0.9
    ring = np.sin(2 * np.pi * 2350 * t) * env(t, 0.25, 0.002) * 0.25
    return whirl + ring


def black_hole() -> np.ndarray:
    """Czarna dziura: 3 s niskiego, wirującego buczenia, które narasta do zapadnięcia."""
    d = 3.1
    t = t_axis(d)
    grow = np.clip(t / 0.15, 0, 1) * (0.55 + 0.45 * t / d)
    wobble = 1.0 + 0.4 * np.sin(2 * np.pi * (1.5 + 2.5 * t / d) * t)
    drone = (np.sin(2 * np.pi * 48 * t) + 0.5 * np.sin(2 * np.pi * 73 * t + np.sin(2 * np.pi * 3 * t))) * wobble
    swirl = lowpass(noise(d), 600) * (0.4 + 0.6 * np.abs(np.sin(2 * np.pi * (2.0 + 4.0 * t / d) * t)))
    return (drone * 0.45 + swirl * 0.8) * grow * np.clip((d - t) / 0.1, 0, 1)

def ult_ready() -> np.ndarray:
    """Ultimate gotowy: jasne, rosnące arpeggio z pogłosem."""
    d = 0.9
    t = t_axis(d)
    out = np.zeros_like(t)
    for i, f in enumerate((523.25, 659.25, 783.99, 1046.5)):
        start = i * 0.08
        local = np.clip(t - start, 0, None)
        env = (t >= start) * np.exp(-local * 4.5)
        out += (np.sin(2 * np.pi * f * local) + 0.3 * np.sin(2 * np.pi * 2 * f * local)) * env
    return out * 0.45


def ult_activate() -> np.ndarray:
    """Odpalenie ultimate: głęboki zjazd z basem i migoczącym blaskiem."""
    d = 1.1
    t = t_axis(d)
    sweep = np.sin(2 * np.pi * (180 * t - 60 * t * t)) * np.exp(-t * 2.5)
    sub = np.sin(2 * np.pi * 45 * t) * np.exp(-t * 3.0)
    shimmer = highpass(noise(d), 4000) * np.exp(-t * 3.5) * (0.5 + 0.5 * np.sin(2 * np.pi * 18 * t))
    return (sweep * 0.6 + sub * 0.7 + shimmer * 0.35) * np.clip(t / 0.01, 0, 1)


def pistol_shot() -> np.ndarray:
    """Strzał z pistoletu: ostry, krótki trzask, mniej dołu niż karabin i szybki ogon."""
    d = 0.4
    t = t_axis(d)
    crack = highpass(noise(d), 3000) * env(t, 0.006) * 1.3
    body = lowpass(noise(d), 2400) * env(t, 0.03) * 1.2
    thump = sweep(t, 190, 70, 0.02) * env(t, 0.05, 0.002) * 1.1
    tail = lowpass(noise(d), 800) * env(t, 0.12, 0.01) * 0.25
    slide = highpass(noise(d), 3500) * env(np.maximum(t - 0.045, 0), 0.005) * (t > 0.045) * 0.3
    return crack + body + thump + tail + slide


def dmr_shot() -> np.ndarray:
    """Strzał z DM-5: mocniejszy i głębszy niż karabin, dłuższy pogłos między budynkami."""
    d = 0.8
    t = t_axis(d)
    crack = highpass(noise(d), 2200) * env(t, 0.01) * 1.4
    body = lowpass(noise(d), 1500) * env(t, 0.06) * 1.7
    thump = sweep(t, 120, 42, 0.04) * env(t, 0.12, 0.002) * 1.9
    tail = lowpass(noise(d), 500) * env(t, 0.3, 0.015) * 0.45
    echo = lowpass(noise(d), 900) * env(np.maximum(t - 0.18, 0), 0.12, 0.01) * (t > 0.18) * 0.2
    return crack + body + thump + tail + echo


def battle_shot() -> np.ndarray:
    """Strzał z BR-4: między AR-7 a DM-5 — ostry trzask, pełniejszy dół niż karabin, krótszy pogłos niż DM-5."""
    d = 0.7
    t = t_axis(d)
    crack = highpass(noise(d), 2400) * env(t, 0.009) * 1.3
    body = lowpass(noise(d), 1650) * env(t, 0.05) * 1.6
    thump = sweep(t, 130, 45, 0.035) * env(t, 0.1, 0.002) * 1.75
    tail = lowpass(noise(d), 550) * env(t, 0.26, 0.012) * 0.4
    echo = lowpass(noise(d), 950) * env(np.maximum(t - 0.15, 0), 0.1, 0.01) * (t > 0.15) * 0.16
    mech = highpass(noise(d), 4000) * env(np.maximum(t - 0.055, 0), 0.006) * (t > 0.055) * 0.22
    return crack + body + thump + tail + echo + mech


def sniper_shot() -> np.ndarray:
    """Strzał z SR-9: ciężki huk z głębokim dołem i długim, toczącym się ogonem (odbicia od miasta)."""
    d = 1.8
    t = t_axis(d)
    crack = highpass(noise(d), 1800) * env(t, 0.014) * 1.6
    body = lowpass(noise(d), 1100) * env(t, 0.09) * 2.2
    thump = sweep(t, 95, 30, 0.06) * env(t, 0.22, 0.002) * 2.6
    tail = lowpass(noise(d), 350) * env(t, 0.6, 0.02) * 0.7
    echo1 = lowpass(noise(d), 700) * env(np.maximum(t - 0.25, 0), 0.2, 0.02) * (t > 0.25) * 0.35
    echo2 = lowpass(noise(d), 500) * env(np.maximum(t - 0.55, 0), 0.3, 0.03) * (t > 0.55) * 0.22
    return crack + body + thump + tail + echo1 + echo2


def bolt_open() -> np.ndarray:
    """SR-9: obrót rączki w górę (suchy klik ryglowania) i zgrzyt zamka jadącego do tyłu."""
    d = 0.32
    t = t_axis(d)
    scrape = highpass(lowpass(noise(d), 4500), 900) * env(np.maximum(t - 0.07, 0), 0.06, 0.02) * (t > 0.07) * 0.45
    stop = np.concatenate([np.zeros(int(SR * 0.2)), metal_clang(d, 540, 0.025)])[: len(t)]
    return click(d, 0.0, 1500) * 1.2 + scrape + click(d, 0.2, 1200) * 0.8 + stop * 0.3


def bolt_close() -> np.ndarray:
    """SR-9: zamek do przodu (szurnięcie i dosłanie naboju), rączka w dół: ciężkie kłapnięcie ryglowania."""
    d = 0.34
    t = t_axis(d)
    slide = highpass(lowpass(noise(d), 4000), 700) * env(t, 0.04, 0.01) * 0.4
    chamber = np.concatenate([np.zeros(int(SR * 0.09)), metal_clang(d, 700, 0.03)])[: len(t)]
    lock = np.concatenate([np.zeros(int(SR * 0.17)), metal_clang(d, 480, 0.05)])[: len(t)]
    return slide + click(d, 0.09, 1100) + chamber * 0.3 + click(d, 0.17, 900) * 1.3 + lock * 0.45


def pistol_slide_rack() -> np.ndarray:
    """P-4: zamek-suwadło dociągnięty do tyłu: krótki zgrzyt sprężyny i lekki stuk."""
    d = 0.18
    t = t_axis(d)
    scrape = highpass(lowpass(noise(d), 6000), 1800) * env(t, 0.035, 0.01) * 0.45
    return scrape + click(d, 0.045, 2200) * 0.9


def pistol_slide_release() -> np.ndarray:
    """P-4: zamek puszczony z zaczepu: jasne, metaliczne kłapnięcie (lżejsze niż karabin)."""
    d = 0.24
    t = t_axis(d)
    slide = highpass(lowpass(noise(d), 5000), 1200) * env(t, 0.008) * 0.3
    clang = np.concatenate([np.zeros(int(SR * 0.02)), metal_clang(d, 980, 0.035)])[: len(t)]
    return slide + click(d, 0.02, 1600) * 1.2 + clang * 0.45


def scope_cap_flip() -> np.ndarray:
    """Klapka lunety: sprężynka i plastikowe pyknięcie."""
    d = 0.16
    t = t_axis(d)
    spring = np.sin(2 * np.pi * 2300 * t) * env(t, 0.02) * 0.25
    return click(d, 0.0, 2800) * 0.8 + spring + click(d, 0.035, 1900) * 0.5


if __name__ == "__main__":
    save("rifle_shot", rifle_shot())
    save("enemy_shot", enemy_shot(), 0.8)
    save("hit_tick", hit_tick(), 0.7)
    save("crit_ping", crit_ping(), 0.8)
    save("part_break", part_break(), 0.9)
    save("kill_boom", kill_boom())
    save("reload", reload(), 0.7)
    save("dry_fire", dry_fire(), 0.6)
    save("player_hurt", player_hurt(), 0.8)
    save("katana_swing", katana_swing(), 0.6)
    save("katana_hit", katana_hit(), 0.9)
    save("katana_block", katana_block(), 0.8)
    save("weapon_switch", weapon_switch(), 0.5)
    save("loot_pickup", loot_pickup(), 0.6)
    save("scrap_pickup", scrap_pickup(), 0.5)
    save("loot_deliver", loot_deliver(), 0.8)
    save("drone_hum", drone_hum(), 0.7, fade_out=False)
    save("drone_beep", drone_beep(), 0.7)
    save("wall_step", wall_step(), 0.6)
    save("ammo_pickup", ammo_pickup(), 0.7)
    save("medkit_use", medkit_use(), 0.7)
    save("gas_refill", gas_refill(), 0.7)
    save("shield_hit", shield_hit(), 0.6)
    save("shield_break", shield_break(), 0.85)
    save("shield_recharge", shield_recharge(), 0.5)
    save("shotgun_shot", shotgun_shot())
    save("shotgun_pump", shotgun_pump(), 0.7)
    save("shell_insert", shell_insert(), 0.6)
    save("katana_parry", katana_parry(), 0.85)
    save("katana_air_slash", katana_air_slash(), 0.7)
    save("psi_push", psi_push(), 0.9)
    save("psi_jump", psi_jump(), 0.75)
    save("gas_dash", gas_dash(), 0.75)
    save("slide", slide(), 0.6)
    save("katana_charge", katana_charge(), 0.55)
    save("katana_heavy", katana_heavy(), 0.9)
    save("katana_execute", katana_execute(), 0.85)
    save("slingshot", slingshot(), 0.75)
    save("ground_pound", ground_pound(), 0.95)
    save("bolt_release", bolt_release(), 0.75)
    save("mag_out", mag_out(), 0.7)
    save("mag_in", mag_in(), 0.8)
    save("bolt_pull", bolt_pull(), 0.65)
    save("mag_drop", mag_drop(), 0.6)
    save("dead_eye_in", dead_eye_in(), 0.85)
    save("dead_eye_out", dead_eye_out(), 0.6)
    save("katana_throw", katana_throw(), 0.7)
    save("black_hole", black_hole(), 0.8)
    save("ult_ready", ult_ready(), 0.7)
    save("ult_activate", ult_activate(), 0.9)
    save("pistol_shot", pistol_shot(), 0.9)
    save("dmr_shot", dmr_shot())
    save("sniper_shot", sniper_shot())
    save("battle_shot", battle_shot())
    save("bolt_open", bolt_open(), 0.7)
    save("bolt_close", bolt_close(), 0.75)
    save("pistol_slide_rack", pistol_slide_rack(), 0.6)
    save("pistol_slide_release", pistol_slide_release(), 0.7)
    save("scope_cap_flip", scope_cap_flip(), 0.5)

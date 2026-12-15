# Vertex

3D FPS looter shooter w **Godot 4.7.2**. PC + testowy build na Androida.

## Start

1. Zainstaluj [Godot 4.7.2](https://godotengine.org/download) (wersja standardowa, nie .NET) i Git LFS (`git lfs install`).
2. Sklonuj repo i otwórz `project.godot` w Godocie.
3. F5 — uruchomienie.

## Buildy

Każdy push buduje Windows, Linux i Android APK w GitHub Actions
(**Actions → wybrany run → Artifacts**).

### Instalacja APK na telefonie
1. Pobierz artefakt `Vertex-android-apk` (zip) i wypakuj `Vertex.apk`.
2. Na telefonie zezwól na instalację z nieznanych źródeł dla przeglądarki / menedżera plików.
3. Otwórz `Vertex.apk` → Zainstaluj. Kolejne wersje instalują się jako aktualizacja.

Alternatywnie przez kabel: `adb install -r Vertex.apk`
albo bezpośrednio z edytora (One-Click Deploy — ikona Androida w prawym górnym rogu),
po ustawieniu Android SDK w *Editor → Editor Settings → Export → Android*.

Dokumentacja dla deweloperów/AI: [`CLAUDE.md`](CLAUDE.md). Design: [`docs/GDD.md`](docs/GDD.md).

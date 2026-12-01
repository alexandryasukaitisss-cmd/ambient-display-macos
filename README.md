# AmbientDisplay

[![CI](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/actions/workflows/ci.yml/badge.svg)](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/alexandryasukaitisss-cmd/ambient-display-macos)](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/releases)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[Русский](README.ru.md) · [Releases](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/releases) · [MIT](LICENSE)

**True auto-brightness for external DDC monitors on macOS — using brief local webcam light sampling and BetterDisplay hardware DDC control.**

![AmbientDisplay macOS menu bar popover preview](docs/preview.png)

Apple Studio Display and MacBook Pro screens automatically adapt to room lighting, while most third-party 4K/QHD monitors stay stuck at one brightness level. **AmbientDisplay** bridges that gap from your macOS menu bar: it takes a single brief luminance reading via your webcam, immediately closes the camera session, and smoothly adjusts your monitor's hardware backlight via DDC VCP `0x10` through [BetterDisplay](https://betterdisplay.pro/).

## Features

- **Any external DDC monitor** — leave the Display field blank for automatic external display detection (`-external`), or type any substring of your monitor's name (e.g., `LG`, `Dell`, `BenQ`).
- **Brief burst camera sampling** — opens the webcam only for a single low-res average luminance frame (`CIAreaAverage`), never saves or transmits images, and stops the capture session between intervals.
- **Eye-friendly asymmetric curve** — dims faster when lights go out (`α = 0.38`) and brightens gently (`α = 0.22`), enforces a 2% deadband and bounded per-step changes (`-10%` / `+6%`) so your screen never flickers or jumps.
- **Evening comfort cap & base calibration** — respects your calibrated base brightness and caps late-evening brightness automatically.
- **Sleep/wake aware** — pauses cleanly when your Mac sleeps and resumes automatically on wake.
- **Optional Pro toggles (off by default)** — experimental color-temperature estimate and bright-sunlight HDR toggle for BetterDisplay Pro users.

## Requirements

- macOS 14 (Sonoma) or newer
- [BetterDisplay](https://betterdisplay.pro/) installed in `/Applications/BetterDisplay.app` with DDC enabled for your external monitor
- Any built-in or USB webcam

## Install

### Homebrew (recommended)

```sh
brew install --cask alexandryasukaitisss-cmd/tap/ambientdisplay
```

### Direct download

Download `AmbientDisplay-0.2.7-macos-arm64.zip` from [GitHub Releases](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/releases), unzip, and move `AmbientDisplay.app` into `/Applications`.

> [!NOTE]
> **First launch on macOS (not Apple-notarized):** Prebuilt releases are ad-hoc signed, so macOS Gatekeeper will show *"Apple could not verify 'AmbientDisplay' is free of malware"* on first launch. To open it once:
> - **Without Terminal:** click **Done** (not *Move to Trash*), open **System Settings → Privacy & Security**, scroll down to **Security**, and click **Open Anyway**.
> - **Or via Terminal:** `xattr -dr com.apple.quarantine /Applications/AmbientDisplay.app`

### Build from source (Swift 6)

```sh
git clone https://github.com/alexandryasukaitisss-cmd/ambient-display-macos.git
cd ambient-display-macos
chmod +x script/build_and_run.sh
./script/build_and_run.sh --run
```

## Privacy

- All sampling happens 100% locally in memory using CoreImage `CIAreaAverage` down to a single 1×1 RGB pixel.
- No frames are written to disk or sent over any network.
- Starts **paused by default**; macOS shows its standard green camera indicator during each brief burst sample.

## Tests

```sh
swift test
```

## License

MIT. See [LICENSE](LICENSE).

<div align="center">

<img src="pics/icon.png" width="96" alt="Klyp icon">

# Klyp

**Ultra-light, blazing-fast screenshot and pin tool**

[![English](https://img.shields.io/badge/English-1677e5?style=flat-square)](README.md) [![日本語](https://img.shields.io/badge/%E6%97%A5%E6%9C%AC%E8%AA%9E-eaeef2?style=flat-square)](docs/README.ja.md) [![한국어](https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-eaeef2?style=flat-square)](docs/README.ko.md) [![Français](https://img.shields.io/badge/Fran%C3%A7ais-eaeef2?style=flat-square)](docs/README.fr.md) [![Deutsch](https://img.shields.io/badge/Deutsch-eaeef2?style=flat-square)](docs/README.de.md) [![Español](https://img.shields.io/badge/Espa%C3%B1ol-eaeef2?style=flat-square)](docs/README.es.md)

[![version](https://img.shields.io/github/v/tag/ultronxcore-art/Klyp?sort=date&label=version&style=flat-square&color=1677e5)](https://github.com/ultronxcore-art/Klyp/releases) [![system](https://img.shields.io/badge/system-Windows%2010%20%2F%2011-3b82f6?style=flat-square)](#download) [![license](https://img.shields.io/badge/license-MIT-3b82f6?style=flat-square)](LICENSE)

[**Download**](#download) | [Basic shortcuts](#basic-shortcuts) | [Performance](#performance)

<img src="pics/demo-edit.png" alt="Select an area and draw circles, arrows, text and numbers right on it" width="66%">
<br>
<img src="pics/demo-select.png" alt="Before a capture, the window or control under the mouse is found for you; the magnifier shows pixels and colors" width="32.5%"> <img src="pics/demo-pin.png" alt="Pin a screenshot or text on top of the screen; the wheel zooms" width="32.5%">
<br>
<img src="pics/demo-ocr.png" alt="Read the text of what you select; a table keeps its columns" width="66%">
<br>
<img src="pics/demo-long.png" alt="Scroll a page and it is stitched into one long screenshot" width="66%">

</div>

## Features

- **Fast**: Tuned for modern x86_64 CPUs and modern Windows, making full use of both
- **Light**: Always targets under 500 KiB for the core binary — zero extra runtimes
- **Pin**: Pin screenshots or text on top of any window, zoom with the scroll wheel
- **Annotate**: Arrows, shapes, text, mosaic, spotlight, magnifier, color picker
- **Edit**: Re-edit existing annotations and reorder layers
- **OCR**: Offline text and table recognition (optional)
- **Long screenshot**: Auto-scrolls and stitches pages on the fly
- **Record**: Record any region to MP4, WMV, or GIF
- **Clean**: Free, open source, no ads, no telemetry
- **Multilingual**: 8 built-in languages, follows Windows by default

> [!IMPORTANT]
> Many interactions in this project are borrowed from Snipaste — its UX is simply too good. Huge respect to the Snipaste developer.

## Download

Grab the installer or portable build from [Releases](https://github.com/ultronxcore-art/Klyp/releases/latest).

- **Standard installer**: `Klyp_win_setup_amd64.exe`
- **Portable**: `Klyp.exe`
- **Portable with OCR**: `Klyp-ocr.exe`

Once installed, the executable itself is identical to the portable build — Klyp tells them apart simply by checking whether a marker file (`sniplite.com`) is present.

Auto-update, launch at startup, and in-app OCR download are disabled in the portable build to avoid weird edge cases. Set them up manually if you need them.

## Compatibility

- **OS**: Windows 10 2004+
- **Architecture**: x86-64 (amd64) only
- **Display**: Multi-monitor, mixed-DPI scaling, and HDR
- **Dependencies**: Zero extra runtimes
- **Limitations**: Records one monitor at a time; DRM-protected content is not supported

## Basic shortcuts

| Key | Action |
| --- | --- |
| `F1` | Capture |
| `F3` | Pin clipboard image or text |
| `Shift+F3` | Hide / show all pins |
| `F4` | Capture & OCR (requires OCR module) |
| `Enter` | Copy capture |
| `Ctrl+S` | Save capture |
| `Ctrl+T` / `Middle click` | Pin directly |
| `Ctrl+L` | Long screenshot |
| `Ctrl+Shift+R` | Record screen (MP4 / WMV / GIF) |
| `Esc` | Cancel |

Right-click the tray icon → **Settings** for more shortcuts and options. Most shortcuts can be remapped.

<img src="pics/ui/en.png" alt="Klyp Settings" width="66%">

## Command line

Works from terminals or scripts in both installed and portable builds. Run `Klyp help` for usage.

| Command | Action |
| --- | --- |
| `Klyp capture` | Interactive capture (same as `F1`) |
| `Klyp capture --full --out a.png` | Headless full-screen capture to file |
| `Klyp capture --rect 0,0,800,600` | Headless region capture to clipboard |
| `Klyp capture --wait --once` | Wait until done; quit afterwards if not already running |
| `Klyp pin [image]` | Pin an image (or clipboard if omitted) |
| `Klyp pick` | Open color picker |
| `Klyp ocr [--copy]` | Select area for OCR (`--copy` copies right away) |
| `Klyp settings [page]` | Open Settings (`ocr`, `hotkeys`, `record`, etc.) |
| `Klyp update [--install]` | Check for updates (`--install` updates automatically) |
| `Klyp status` / `quit` / `version` | Status / quit / version |

<sub>CLI support will keep expanding in future releases.</sub>

- **Mix outputs**: `capture` lets you combine `--out <file|dir>`, `--clip`, and `--pin`
- **Script-friendly**: Supports `--json` output and standard exit codes (`0` ok, `6` cancelled, etc.)
- **One-off switch**: `Klyp start --gdi` for low-memory capture; `--dxgi` to switch back to fast mode

## Performance

| Tool | Download | Idle memory | Hotkey to ready |
| --- | --- | --- | --- |
| **Klyp** | 0.4 MB | 11 MB | 12 ms |
| Snipaste 2.11.3 | 19 MB | 50 MB | 121 ms |
| PixPin 3.6.6 | 66 MB | 31 MB | 142 ms |
| Greenshot 1.3.328 | 4 MB | 16 MB | 252 ms |
| Flameshot 15.0.0 | 18 MB | 6 MB | N/A |
| ShareX 22.4.0 | 139 MB | 58 MB | N/A |

<sub>Casual benchmark — for reference only.</sub>

## Build

Install [Zig](https://ziglang.org/) and [NSIS 3 Unicode](https://nsis.sourceforge.io/), then run `zig build package`.

## License

Open source under the [MIT](LICENSE) License.

The core binary only uses Windows system libraries. The optional offline OCR module includes:

- [ONNX Runtime](https://github.com/microsoft/onnxruntime) (MIT) and the [VC++ runtime](https://learn.microsoft.com/cpp/windows/redistributing-visual-cpp-files)
- [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR) PP-OCRv6 models (Apache 2.0), ONNX conversion from [RapidOCR](https://github.com/RapidAI/RapidOCR)

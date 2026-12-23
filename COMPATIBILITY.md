# BridgeBoost Game Compatibility List

Community-tracked compatibility status for games tested with **BridgeBoost** ([Bridgeplay](https://bridgeplay.dev) `WineCX 11.17` + macOS Rosetta/Wine compatibility patches).

> Before reporting a new game, test it on **stock Bridgeplay** first so you can tell whether BridgeBoost changes startup or stability.

Looking for untested games that need community testing? See **[TESTING.md](TESTING.md)**.

---

## Status Legend

- **Verified** — Boots reliably and confirmed playable in-game on reported hardware.
- **Playable (Experimental)** — Works in-game or Practice Range, with limited testing or minor caveats.
- **Launches to Menu** — Reaches menus/splash, but crashes or stalls before gameplay.
- **Blocked (`<label>`)** — Fails due to a tracked Wine or Rosetta failure class (e.g., `rosetta-cpu`, `wine-seh`) rather than an app bug.
- **Not Working / Unsupported** — Blocked by unsupported anti-cheat (e.g., Windows kernel-mode anti-cheat).

---

## Working Games

| Game | Steam AppID | Status | Hardware & OS | Target Exe(s) | Notes |
| --- | --- | --- | --- | --- | --- |
| **THE FINALS** | `2073850` | **Verified** *(Practice Range & Live Multiplayer)* | Apple M2 Max (32 GB), macOS 27.2; Apple M4 (16 GB, Mac mini), macOS 27.3; Apple M4 Pro (24 GB), macOS 27.3 | `Discovery.exe`, `Discovery-d.exe`, `Discovery-e.exe` | **M2 Max (27.2):** 90–120 FPS on Medium, ~60 FPS on High. **M4 (16 GB, 27.3):** Works in-game (Low / DLSS Performance @ 2048×1152, 60 FPS cap; #4). **M4 Pro (27.3):** ~100 FPS @ 1440p. Built-in profile. Disable Steam Overlay, keep DXR Off, Rosetta AVX2 Off (avoids mid-match/menu Bink2 worker crashes on M4/M5), GI Static, and run **Apply Safe Defaults**. |
| **Street Fighter™ 6 Demo** | `2154900` | **Verified** *(Intro Cutscenes, Menus & Matches)* | Apple M2 Max (32 GB), macOS 27.2 | `StreetFighter6.exe` | Locked **60 FPS** (game engine cap) with audio and WMV/ASF intro videos working. Fixed by BridgeBoost's bundled LGPL GStreamer ASF demuxer (`libgstasf.dylib`), resolving stock Bridgeplay's black-screen crash (`video/x-ms-asf`). On Retina screens, switch Display Mode to **Borderless Window** (or press `Option + Return`). |

## Not Working / Blocked Games

| Game | Steam AppID | Status | Hardware & OS | Target Exe(s) | Notes |
| --- | --- | --- | --- | --- | --- |
| **NBA 2K27** | `4356430` | **Blocked** (`rosetta-cpu`, `wine-seh`) | Apple M4 Pro (24 GB), macOS 27.2.1 | `NBA2K27.exe` | Reaches `SteamAPI_Init()`, then hits Apple Rosetta 2 `Segmentation.cpp: unsupported privilege level: 0` + off-stack SEH frame (`0xc0000005`) on both stock Bridgeplay and BridgeBoost ([Issue #1](../../issues/1)). |

---

## Known Unsupported Category

Games using **Windows kernel-mode anti-cheat** (such as Riot Vanguard, BattlEye, Ricochet, or EA Javelin) cannot run under Wine/Rosetta on macOS regardless of BridgeBoost settings.

---

## How to Submit a Game Result

1. **Test on stock Bridgeplay first** (`bridgeplay-proton-winecx-11.17`) to establish a baseline.
2. **Test with BridgeBoost** using `+ Add Game...` (select an installed Windows Steam game from the auto-scanned list, or use Manual Entry) and **Install Patch**.
3. **Share your result** by either:
   - Opening a [Game Compatibility Report](../../issues/new/choose) *(if it crashed, enable **Diagnostic Capture Mode** in **BridgeBoost → Diagnostics**, reproduce once, then click **Export Debug Bundle** — macOS usernames, hostnames, `.diag` filenames, and Steam64 IDs are auto-redacted before zipping)*, **or**
   - Opening a Pull Request that adds your row to this `COMPATIBILITY.md` table.

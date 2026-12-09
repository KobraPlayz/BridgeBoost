# BridgeBoost Game Compatibility List

Community-tracked compatibility status for games tested with **BridgeBoost** (Bridgeplay `WineCX 11.17` + macOS Rosetta/Wine compatibility patches).

> Before reporting a new game, test it on **stock Bridgeplay** first so you can tell whether BridgeBoost changes startup or stability.

---

## Status Legend

- **Verified** — Boots reliably and confirmed playable in-game on reported hardware.
- **Playable (Experimental)** — Works in-game or Practice Range, with limited testing or minor caveats.
- **Launches to Menu** — Reaches menus/splash, but crashes or stalls before gameplay.
- **Not Working / Blocked** — Fails to launch or blocked by unsupported anti-cheat/runtime behavior.

---

## Tested Games

| Game | Steam AppID | Status | Hardware & OS | Target Exe(s) | Notes |
| --- | --- | --- | --- | --- | --- |
| **THE FINALS** | `2073850` | **Verified** *(Practice Range)* / *Experimental (Live Matches)* | Apple M2 Max (32 GB), macOS 27.2 | `Discovery.exe`, `Discovery-d.exe`, `Discovery-e.exe` | **90–120 FPS** on Medium, **~60 FPS** on High. Built-in profile. Disable Steam Overlay, keep DXR Off on M1/M2, and run **Apply Safe Defaults**. |

---

## Known Unsupported Category

Games using **Windows kernel-mode anti-cheat** (such as Riot Vanguard, BattlEye, Ricochet, or EA Javelin) cannot run under Wine/Rosetta on macOS regardless of BridgeBoost settings.

---

## How to Submit a Game Result

1. **Test on stock Bridgeplay first** (`bridgeplay-proton-winecx-11.17`) to establish a baseline.
2. **Test with BridgeBoost** using `+ Add Game...` (enter the Steam AppID and the game's `.exe` filename(s)) and **Install Patch**.
3. **Share your result** by either:
   - Opening a [Game Compatibility Report](../../issues/new/choose) *(if it crashed, enable **Diagnostic Capture Mode** in **BridgeBoost → Diagnostics**, reproduce once, then click **Export Debug Bundle** — macOS usernames, hostnames, `.diag` filenames, and Steam64 IDs are auto-redacted before zipping)*, **or**
   - Opening a Pull Request that adds your row to this `COMPATIBILITY.md` table.

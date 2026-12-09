# BridgeBoost

A lightweight native macOS SwiftUI companion app that brings **zzoko's Rosetta + Wine syscall/memory/TLS compatibility stack** and custom Bridgeplay WineCX 11.17 fixes to free **Bridgeplay** + native macOS Steam — no paid CrossOver license required.

> **Status: v1.0.0 Beta**
> - **Verified:** **THE FINALS** (Practice Range on Apple M2 Max, macOS 27.2, Bridgeplay WineCX 11.17 + GPTK 4.0 beta 3 D3DMetal — **90–120 FPS on Medium**, **~60 FPS on High**).
> - **Experimental:** Live online matches for THE FINALS, M1/M3/M4/M5 chips, and custom games via **`+ Add Game...`**.
> - **Hard Guarantee:** BridgeBoost **never modifies game binaries**, **never alters or bypasses anti-cheat**, **never touches your stock Bridgeplay installation**, and **bundles zero Apple GPTK, Bridgeplay, or game files**.
> - **AI-Assisted Development:** Built with AI coding assistance and tested/verified hands-on on real Apple Silicon hardware (M2 Max, macOS 27.2). Contributions, code audits, and bug reports are welcome.

---

## How It Works

You still launch every game through **normal macOS Steam** (the green Play button). BridgeBoost simply prepares an isolated compatibility tool for Steam:

1. **Install Bridgeplay** (provides WineCX 11.17, MSync, Apple D3DMetal, NVAPI/MetalFX).
2. **Open BridgeBoost** → enable Developer Mode (one click) → click **Install Patch**.
   - Clones your installed Bridgeplay WineCX 11.17 runner into an isolated folder.
   - Installs Rosetta fast syscall dispatch (`runtime_loader` + `libRuntimeRosettax87`), `ARC_VM_SEARCH` + executable memory registration + Windows-spec `NtProtectVirtualMemory` pointer probing (`finals-regions.dylib`), process-scoped `ntdll-arc.dll`, and optional S12 skin-curve correction.
   - Dynamically patches your Bridgeplay `run` script into `run-base` and registers an isolated tool in Steam's `compatibilitytools.d`.
3. **Restart Steam**, select the registered tool under **Properties → Compatibility** (e.g. `THE FINALS - Bridgeplay Patched`), and hit **Play**.

---

## Requirements

- Apple Silicon Mac (Rosetta 2 installed)
- **macOS 27.2+** (required for the macOS Rosetta/Wine syscall optimization)
- **Bridgeplay** with the `crossover-winecx-11.17` runner installed
- **Native macOS Steam**

---

## Quick Start (Prebuilt Release)

1. Download **`BridgeBoost-v1.0.0-beta.1-macOS.zip`** from [Releases](../../releases), unzip it, and move `BridgeBoost.app` to `/Applications`.
2. Because the release is ad-hoc signed (no paid Apple Developer ID), clear quarantine once if macOS blocks opening it:
   ```zsh
   xattr -cr /Applications/BridgeBoost.app
   ```
   *(Or right-click → Open / approve in System Settings → Privacy & Security → Open Anyway.)*
3. Open **BridgeBoost**:
   - Click **Enable** next to **Dev Mode** if disabled.
   - Click **Install Patch**.
   - *(THE FINALS tip)* Disable **Enable the Steam Overlay while in-game** in Steam Properties for THE FINALS, and if `GameUserSettings.ini` exists, click **Apply Safe Defaults** in **Configuration** to turn off NVIDIA Reflex / AntiLag2 / Dynamic RTXGI on M1/M2.
4. Restart Steam, select **`THE FINALS - Bridgeplay Patched`** under **Properties → Compatibility**, and click **Play**.

---

## Key Technical Fixes Included

- **Windows-spec `NtProtectVirtualMemory` pointer probing (`finals-regions.dylib`)**: WineCX 11.17's Unix syscall handler dereferenced `BaseAddress`/`NumberOfBytesToProtect` without probing pointer validity, causing `Exception c0000005 in system thread` process kills on anti-cheat/runtime probes (e.g. `ntdll.so + 0x62288`). BridgeBoost's `wrap_protect` uses `mach_vm_read_overwrite` to return `STATUS_ACCESS_VIOLATION` (`0xC0000005`) cleanly instead.
- **GPU-aware DXR defaults (`D3DM_SUPPORT_DXR=0` on M1/M2)**: Prevents D3DMetal ray-tracing PSO compile crashes (`PSOPrecompilePool`) on Apple7/Apple8 GPUs lacking hardware ray tracing, while allowing DXR on M3+ (`MTLDevice.supportsRaytracing`).
- **Warm-start isolation (`BRIDGEPLAY_FULL_LAUNCH=1`)**: Prevents `Discovery.exe` from reusing a leftover `iscriptevaluator.exe` `wineserver`.
- **Dynamic `BRIDGE_OPTIN_EXES` opt-in**: Both `wine-entry.c` and `finals-regions.c` read `BRIDGE_OPTIN_EXES` so custom game profiles work without recompiling native code.

---

## Testing Other Games & Reporting Bugs

1. Click **`+ Add Game...`** in the sidebar and enter your game name, Steam AppID, and `.exe` filename(s). *(Kernel-mode anti-cheat games like Vanguard, BattlEye, or Ricochet cannot run under Wine/Rosetta.)*
2. Click **Install Patch** and select the new tool in Steam.
3. If something fails or crashes:
   - Open **BridgeBoost → Diagnostics**, toggle **Diagnostic Capture Mode** ON (enables `WINEDEBUG=err+all,warn+seh,fixme-all` + `DYLD_PRINT_SEGMENTS=1` on next launch).
   - Launch once to reproduce the issue.
   - Click **Export Debug Bundle** to create `~/Desktop/BridgeBoost-Diagnostics-<AppID>-<timestamp>.zip`, then attach it to a [Game Compatibility Report](../../issues/new/choose).

---

## Building From Source

1. Install Xcode (or Command Line Tools) + CMake.
2. Download and extract **zzoko's** release archive (`THE FINALS — CrossOver Preview 2026.11.11 — NotProton Steam native`) from [`zzoko/the-finals-macos-compatibility`](https://github.com/zzoko/the-finals-macos-compatibility).
3. Run:
   ```zsh
   chmod +x build-app.zsh
   ./build-app.zsh --upstream-dir "/path/to/THE FINALS — CrossOver Preview 2026.11.11 — NotProton Steam native" --install
   ```

---

## Credits & Licenses

- **[zzoko/the-finals-macos-compatibility](https://github.com/zzoko/the-finals-macos-compatibility)** — Rosetta syscall dispatch, `ARC_VM_SEARCH` host-region search, TLS sibling concept, S12 skin-curve structural shader patch, and preflight suite.
- **Lifeisawful** — Upstream MIT `rosetta_loader` / `nt_lab` foundation (`LICENSES/CPU-COMPAT-MIT-LICENSE.txt`).
- **Bridgeplay** (`NotProton` / `winecx-gptk`) & **Wine** (`LICENSES/COPYING.LIB`, `LICENSES/MODIFIED-SOURCE-NOTICES.txt`).
- BridgeBoost's own SwiftUI app, scripts, and C additions are MIT-licensed; see `LICENSE`.

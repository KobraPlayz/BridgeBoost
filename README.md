# BridgeBoost

A lightweight native macOS SwiftUI companion app that brings **zzoko's Rosetta + Wine syscall/memory/TLS compatibility stack** and custom Bridgeplay WineCX 11.17 fixes to free **Bridgeplay** + native macOS Steam — no paid CrossOver license required.

> **Status: v1.0.0-beta.4**
> - **Verified:** **THE FINALS** (Practice Range on Apple M2 Max, macOS 27.2, Bridgeplay WineCX 11.17 + GPTK 4.0 beta 3 D3DMetal — **90–120 FPS on Medium**, **~60 FPS on High**).
> - **Experimental:** Live online matches for THE FINALS, M1/M3/M4/M5 chips, and custom games via **`+ Add Game...`** — see **[COMPATIBILITY.md](COMPATIBILITY.md)** for the tested games list.
> - **Hard Guarantee:** BridgeBoost **never modifies game binaries**, **never alters or bypasses anti-cheat**, **never touches your stock Bridgeplay installation**, and **bundles zero Apple GPTK, Bridgeplay, or game files**.
> - **AI-Assisted Development:** Built with AI coding assistance and tested/verified hands-on on real Apple Silicon hardware (M2 Max, macOS 27.2). Contributions, code audits, and bug reports are welcome.

---

## How It Works

You still launch every game through **normal macOS Steam** (the green Play button). BridgeBoost simply prepares an isolated compatibility tool for Steam:

1. **Install Bridgeplay** (provides WineCX 11.17, MSync, Apple D3DMetal, NVAPI/MetalFX).
2. **Open BridgeBoost** → enable Developer Mode (one click) → click **Install Patch**.
   - Clones your installed Bridgeplay WineCX 11.17 runner into an isolated folder.
   - Installs Rosetta fast syscall dispatch (`runtime_loader` + `libRuntimeRosettax87`), `ARC_VM_SEARCH` + executable memory registration + Windows-spec `NtProtectVirtualMemory` pointer probing (`bridgeboost-regions.dylib`), process-scoped `ntdll-arc.dll`, and optional S12 skin-curve correction.
   - Dynamically patches your Bridgeplay `run` script into `run-base` and registers an isolated tool in Steam's `compatibilitytools.d`.
3. **Restart Steam**, select the registered tool under **Properties → Compatibility** (e.g. `THE FINALS - Bridgeplay Patched`), and hit **Play**.

---

## Requirements

- Apple Silicon Mac (Rosetta 2 installed)
- **macOS 27.2+** for full support including the Rosetta syscall optimization (macOS 26.x automatically defaults the optional Rosetta 27.2 syscall patch to Off and still runs Wine on normal Rosetta 2 with Wine-side memory, TLS, and DXR fixes)
- **Bridgeplay** with the `crossover-winecx-11.17` runner installed
- **Native macOS Steam**

---

## Quick Start (Prebuilt Release)

1. Download **`BridgeBoost-v1.0.0-beta.4-macOS.zip`** from [Releases](../../releases), unzip it, and move `BridgeBoost.app` to `/Applications`.
2. Because the release is ad-hoc signed (no paid Apple Developer ID), clear quarantine once if macOS blocks opening it:
   ```zsh
   xattr -cr /Applications/BridgeBoost.app
   ```
   *(Or right-click → Open / approve in System Settings → Privacy & Security → Open Anyway.)*
3. Open **BridgeBoost**:
   - Click **Enable** next to **Dev Mode** if disabled *(required on macOS 27.2+ for the Rosetta syscall patch)*.
   - Click **Install Patch**. *(BridgeBoost automatically clears macOS quarantine flags from the installed runtime and Steam tool.)*
   - *(THE FINALS tip)* Disable **Enable the Steam Overlay while in-game** in Steam Properties for THE FINALS, and if `GameUserSettings.ini` exists, click **Apply Safe Defaults** in **Configuration** to turn off NVIDIA Reflex / AntiLag2 / Dynamic RTXGI on M1/M2.
4. Restart Steam, select **`THE FINALS - Bridgeplay Patched`** under **Properties → Compatibility**, and click **Play**.
5. **Updating later:** Starting with `v1.0.0-beta.2`, open **Configuration → App Updates** inside BridgeBoost to check for and install new versions directly (choose between **Release (Stable)** and **Beta (Pre-releases)** channels).

---

## Key Technical Fixes Included

- **Windows-spec `NtProtectVirtualMemory` pointer probing (`bridgeboost-regions.dylib`)**: WineCX 11.17's Unix syscall handler dereferenced `BaseAddress`/`NumberOfBytesToProtect` without probing pointer validity, causing `Exception c0000005 in system thread` process kills on anti-cheat/runtime probes (e.g. `ntdll.so + 0x62288`). BridgeBoost's `wrap_protect` uses `mach_vm_read_overwrite` to return `STATUS_ACCESS_VIOLATION` (`0xC0000005`) cleanly instead.
- **GPU-aware DXR defaults (`D3DM_SUPPORT_DXR=0` on M1/M2)**: Prevents D3DMetal ray-tracing PSO compile crashes (`PSOPrecompilePool`) on Apple7/Apple8 GPUs lacking hardware ray tracing, while allowing DXR on M3+ (`MTLDevice.supportsRaytracing`).
- **Warm-start isolation (`BRIDGEPLAY_FULL_LAUNCH=1`)**: Prevents reusing a leftover `iscriptevaluator.exe` `wineserver`.
- **Dynamic `BRIDGE_OPTIN_EXES` opt-in**: Both `wine-entry.c` and `bridgeboost-regions.c` read `BRIDGE_OPTIN_EXES` so custom game profiles work without recompiling native code.
- **Automatic Steam Library & `.exe` Scanner**: Scans all Steam libraries (`libraryfolders.vdf` + `appmanifest_*.acf`), separates Windows `.exe` depots from Mac-only titles, filters out installers/crash reporters/helpers, and auto-fills Name, AppID, and target executables (with Manual Entry fallback).
- **8BitDo Ultimate 2 Wireless (Bluetooth) SDL2 mapping**: Injects the verified macOS `SDL_GAMECONTROLLERCONFIG` mapping for `2dc8:6012` alongside Bridgeplay's controller database so sticks, triggers, buttons, and glyphs work out of the box.
- **UE hang shader-cache auto-recovery**: Automatically detects `Hang detected` in Unreal `CrashContext.runtime-xml` logs and clears the D3DMetal shader cache once on the next launch (leaving normal warm caches intact).
- **In-app GitHub updater**: Supports switching between **Release (Stable)** and **Beta (Pre-releases)** update channels, verifying bundle signatures and unsigned Rosetta payloads before restarting.
- **Install hygiene & privacy**: Automatically clears `com.apple.quarantine` attributes from installed runtime/tool files and scrubs your local macOS username, hostname, `.diag` filenames, and Steam64 IDs from exported Diagnostic Bundles before zipping.

---

## Testing Other Games & Reporting Bugs

Check **[COMPATIBILITY.md](COMPATIBILITY.md)** first for confirmed games and community test results.

1. Test the game on **stock Bridgeplay** first so you know how it behaves without patches. *(Kernel-mode anti-cheat games like Vanguard, BattlEye, or Ricochet cannot run under Wine/Rosetta.)*
2. Click **`+ Add Game...`** in BridgeBoost's sidebar and select an installed Windows Steam game from the auto-scanned list (or switch to **Manual Entry**), click **Install Patch**, and select the new tool in Steam.
3. If something fails or crashes:
   - Open **BridgeBoost → Diagnostics**, toggle **Diagnostic Capture Mode** ON (enables `WINEDEBUG=err+all,warn+seh,fixme-all` + `DYLD_PRINT_SEGMENTS=1` on next launch).
   - Launch once to reproduce the issue, then toggle **Diagnostic Capture Mode** back OFF for normal play.
   - Click **Export Debug Bundle** to create `~/Desktop/BridgeBoost-Diagnostics-<AppID>-<timestamp>.zip` (usernames, hostnames, `.diag` filenames, and Steam64 IDs are automatically scrubbed before zipping), then attach it to a [Game Compatibility Report](../../issues/new/choose).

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

<div align="center">

<img src="assets/icon.png" width="112" alt="BridgeBoost app icon" />

# BridgeBoost

**Play demanding Windows Steam games like THE FINALS on Apple Silicon for free — fixes startup crashes, Rosetta/Wine bottlenecks, and GPU hangs on top of [Bridgeplay](https://bridgeplay.dev) and native macOS Steam (no paid CrossOver needed).**

[![Release](https://img.shields.io/github/v/release/KobraPlayz/BridgeBoost?include_prereleases&label=release&color=2563eb)](https://github.com/KobraPlayz/BridgeBoost/releases)
[![Platform](https://img.shields.io/badge/Apple_Silicon-macOS_27.2%2B-0f172a?logo=apple&logoColor=white)](#requirements)
[![License](https://img.shields.io/badge/license-MIT-16a34a)](LICENSE)
[![Compatibility](https://img.shields.io/badge/games-Compatibility_List-0284c7)](COMPATIBILITY.md)

**[Download Latest Release](https://github.com/KobraPlayz/BridgeBoost/releases)** · **[Get Bridgeplay](https://bridgeplay.dev)** · **[Compatibility List](COMPATIBILITY.md)** · **[Testing Wishlist](TESTING.md)** · **[Report a Game](https://github.com/KobraPlayz/BridgeBoost/issues/new/choose)**

</div>

---

> [!IMPORTANT]
> **Hard Guarantee:** BridgeBoost **never modifies game binaries**, **never alters or bypasses anti-cheat**, **never touches your stock [Bridgeplay](https://bridgeplay.dev) installation**, and **bundles zero Apple GPTK, Bridgeplay, or game files**.

## What BridgeBoost Does

**[Bridgeplay](https://bridgeplay.dev)** lets native macOS Steam run Windows games using Wine and Apple's D3DMetal, but modern DX12 / Unreal Engine 5 titles (like **THE FINALS**) still crash on startup or stall under stock Wine + Rosetta 2. BridgeBoost packages **[zzoko's](https://github.com/zzoko/the-finals-macos-compatibility)** Rosetta/Wine compatibility stack and custom WineCX 11.17 fixes into a 1-click macOS companion app:

- **Fixes startup & memory-protection crashes:** Stops WineCX 11.17 from killing games when user-mode anti-cheat or runtime checks probe protected memory (the crash that prevents games like THE FINALS from even reaching the menu on stock Bridgeplay).
- **Cuts Rosetta 2 CPU & syscall overhead:** Adds fast Wine syscall dispatch, JIT/unpacked code-region handling, and Wine TLS fixes so heavy games boot cleanly and stay smooth without needing a paid CrossOver license.
- **Prevents M1/M2 GPU & shader hangs:** Defaults DXR ray tracing Off everywhere (opt-in on M3+, locked Off on M1/M2 GPUs), isolates stale Steam `wineserver` sessions, and auto-recovers corrupted Unreal shader caches.
- **1-click setup, controller fixes & crash logs:** Auto-scans your installed Windows Steam games, keeps each game isolated from stock Bridgeplay, adds verified macOS controller mappings (e.g. 8BitDo Ultimate 2 Wireless), and exports privacy-scrubbed Debug Bundles when troubleshooting new games.

> [!NOTE]
> **What it cannot fix:** Like all Wine/Rosetta setups on macOS, BridgeBoost cannot run games requiring Windows kernel-mode anti-cheat (Vanguard, BattlEye, Ricochet, EA Javelin), and it is **not** a blanket fix for all Denuvo Anti-Tamper DRM — games that execute unemulated Rosetta 2 CPU instructions still won't boot. Check **[COMPATIBILITY.md](COMPATIBILITY.md)** before testing.

### Current Status (`v1.1.0`)

- **Verified:**
  - **THE FINALS** *(UE5 — Practice Range & Live Multiplayer on Apple M2 Max / macOS 27.2: **90–120 FPS on Medium**, **~60 FPS on High**; community-verified on Apple M4 Pro 24 GB / macOS 27.3: **~100 FPS @ 1440p**; Apple M4 base 16 GB Mac mini / macOS 27.3: works in-game @ 2048×1152 Low / DLSS Performance, 60 FPS cap).*
  - **Street Fighter™ 6 Demo** *(RE Engine — Intro cutscenes, menus, audio & matches on Apple M2 Max / macOS 27.2: locked **60 FPS**, fixing stock Bridgeplay's black-screen WMV/ASF crash via bundled `libgstasf.dylib`).*
- **Experimental:** M1/M3/M5 chips and custom Windows Steam games via **`+ Add Game...`** — see **[COMPATIBILITY.md](COMPATIBILITY.md)** for the tested games list.
- **AI-Assisted Development:** Built with AI coding assistance and tested hands-on on real Apple Silicon hardware (M2 Max, macOS 27.2). Contributions, code audits, and bug reports are welcome.

---

## Requirements

| Component | Requirement |
| --- | --- |
| **Mac** | Apple Silicon (M1 / M2 / M3 / M4 / M5) with Rosetta 2 installed |
| **macOS** | **macOS 27.2+** recommended for full Rosetta syscall support *(macOS 26.x automatically defaults the optional Rosetta 27.2 patch to Off and still applies Wine-side memory, TLS, and DXR fixes)* |
| **Runner** | **[Bridgeplay](https://bridgeplay.dev)** ([GitHub](https://github.com/raymondchins/Bridgeplay)) with the `crossover-winecx-11.17` runner installed *(supports stock `11.17` and Bridgeplay `0.7.78+` `11.17-bp.1`)* |
| **Storefront** | Native macOS Steam *(no Xcode Command Line Tools or Python 3 required — patching runs natively in Swift)* |

---

## Quick Start

1. **Install [Bridgeplay](https://bridgeplay.dev)** ([GitHub](https://github.com/raymondchins/Bridgeplay)) and make sure its `crossover-winecx-11.17` runner is installed.
2. **Download BridgeBoost:** grab **`BridgeBoost-v1.1.0-macOS.zip`** from **[Releases](https://github.com/KobraPlayz/BridgeBoost/releases)**, unzip it, and move `BridgeBoost.app` to `/Applications`.
3. **Clear quarantine once** *(releases are ad-hoc signed without a paid Apple Developer ID)*:
   ```zsh
   xattr -cr /Applications/BridgeBoost.app
   ```
   *(Or right-click → Open / approve in **System Settings → Privacy & Security → Open Anyway**.)*
4. **Open BridgeBoost:**
   - Click **Enable** next to **Dev Mode** if disabled *(required on macOS 27.2+ for the Rosetta syscall patch)*.
   - Select a game (or click **`+ Add Game...`** to auto-scan your installed Windows Steam games) and click **Install Patch**. *(BridgeBoost automatically strips quarantine flags from the installed runtime and Steam tool.)*
   - *(THE FINALS tip)* Disable **Enable the Steam Overlay while in-game** in Steam Properties for THE FINALS, and click **Apply Safe Defaults** in **Configuration** to disable NVIDIA Reflex / AntiLag2 / Dynamic RTXGI and switch upscaling to DLSS (MetalFX).
5. **Restart Steam**, right-click your game → **Properties → Compatibility** → select your patched tool (e.g., `THE FINALS - BridgeBoost`) → hit **Play**.

> [!TIP]
> **In-App Updates:** Open **Configuration → App Updates** inside BridgeBoost to check for and install new releases directly — with a toggle between **Release (Stable)** and **Beta (Pre-releases)** channels.

---

## How It Works

You still launch every game through **normal macOS Steam** (the green Play button). BridgeBoost prepares an isolated compatibility tool for Steam without modifying your stock **[Bridgeplay](https://bridgeplay.dev)** setup:

1. **Clones** your installed Bridgeplay `WineCX 11.17` runner into an isolated folder.
2. **Applies** Rosetta fast syscall dispatch (`runtime_loader` + `libRuntimeRosettax87`), `ARC_VM_SEARCH` + executable memory registration + Windows-spec `NtProtectVirtualMemory` pointer probing (`bridgeboost-regions.dylib`), process-scoped `ntdll-arc.dll`, and optional S12 skin-curve correction.
3. **Dynamically patches** your Bridgeplay `run` script into `run-base` and registers an isolated tool in Steam's `compatibilitytools.d`.

---

## Testing Other Games & Reporting Bugs

Check **[COMPATIBILITY.md](COMPATIBILITY.md)** first for confirmed games and community test results.
Looking for games to test? Check **[TESTING.md](TESTING.md)** for high-priority candidates currently broken on stock Bridgeplay.

1. **Test on stock [Bridgeplay](https://bridgeplay.dev) first** so you know how the game behaves without patches. *(Games using Windows kernel-mode anti-cheat — such as Vanguard, BattlEye, Ricochet, or EA Javelin — cannot run under Wine/Rosetta.)*
2. Click **`+ Add Game...`** in BridgeBoost's sidebar to pick an installed Windows Steam game from the auto-scanned list (or switch to **Manual Entry**), click **Install Patch**, and select the new tool in Steam.
3. If something fails or crashes:
   - Open **BridgeBoost → Diagnostics** and toggle **Diagnostic Capture Mode** ON *(enables `WINEDEBUG=err+all,warn+seh,fixme-all` + `DYLD_PRINT_SEGMENTS=1` on the next launch)*.
   - Launch once to reproduce the issue, then toggle **Diagnostic Capture Mode** back OFF for normal play.
   - Click **Export Debug Bundle** to create `~/Desktop/BridgeBoost-Diagnostics-<AppID>-<timestamp>.zip` *(macOS usernames, hostnames, `.diag` filenames, and Steam64 IDs are automatically scrubbed before zipping)*, then attach it to a **[Game Compatibility Report](https://github.com/KobraPlayz/BridgeBoost/issues/new/choose)**.

---

## Under the Hood

<details>
<summary><strong>Key Technical Fixes Included</strong></summary>

- **Instruction-guarded Rosetta syscall dispatch (`macOS 27.2+ / 27.3+`)**: Verifies 112 bytes of exact ARM64 instruction signatures across `libRosettaRuntime` and `runtime` in memory instead of pinning a single macOS 27.2 file hash, enabling full fast-syscall performance on macOS 27.3 (`26C60`) and future compatible 27.x updates with safe automatic fallback.
- **Rosetta AVX2 (`ROSETTA_ADVERTISE_AVX`) toggle (Off by default)**: Defaults AVX/AVX2 advertisement Off to prevent Bink 2 `.bk2` decoder / worker-thread crashes (`EXCEPTION_ACCESS_VIOLATION` writing `0x0`, seen on M4 and M5 Pro), while letting users opt back in with 1 click if a game requires AVX2.
- **Bridgeplay `0.7.78+` (`WineCX 11.17-bp.1`) & signature-resilient ABI validation**: Supports Bridgeplay's patched `ntdll.so` (`LC_UUID` `9ea8faa8-d19d-3637-a70d-536e908779c7`) across `PatchEngine`, `bridgeboost-regions.dylib` (`ARC_VM_SEARCH`), and `runtime_loader` (matching `LC_UUID` + `(__TEXT,__text)` SHA-256 so fast syscall dispatch remains active across both ad-hoc and Developer ID notarized Bridgeplay releases).

- **macOS pthread TSD preservation across Wine signal exits (`bridgeboost-regions.dylib`)**: Interposes `_thread_set_tsd_base` (async-signal-safe) so WineCX 11.17 signal handlers keep `%gs` on macOS `pthread_tsd` (`%gs:0x18 == mach_thread_self`) instead of switching to the raw Windows TEB (`%gs:0x18 == 0`), eliminating Apple `Metal.framework` `MTLCompilerFSCache` `_os_unfair_lock_unowned_abort` (`EXCEPTION_ILLEGAL_INSTRUCTION`) crashes during multiplayer map loading and shader compilation.

- **Windows-spec `NtProtectVirtualMemory` pointer probing (`bridgeboost-regions.dylib`)**: WineCX 11.17's Unix syscall handler dereferenced `BaseAddress`/`NumberOfBytesToProtect` without probing pointer validity, causing `Exception c0000005 in system thread` process kills on anti-cheat/runtime probes (e.g. `ntdll.so + 0x62288`). BridgeBoost's `wrap_protect` uses `mach_vm_read_overwrite` to return `STATUS_ACCESS_VIOLATION` (`0xC0000005`) cleanly instead.
- **Opt-in DXR with M1/M2 lock (`D3DM_SUPPORT_DXR=0` by default)**: Defaults DXR ray tracing Off everywhere (opt-in on M3+ via `MTLGPUFamily.apple9`) and disables/locks the toggle Off on M1/M2 GPUs to prevent D3DMetal ray-tracing PSO compile crashes (`PSOPrecompilePool`).
- **Warm-start isolation (`BRIDGEPLAY_FULL_LAUNCH=1`)**: Prevents reusing a leftover `iscriptevaluator.exe` `wineserver`.
- **Dynamic `BRIDGE_OPTIN_EXES` opt-in**: Both `wine-entry.c` and `bridgeboost-regions.c` read `BRIDGE_OPTIN_EXES` so custom game profiles work without recompiling native code.
- **Automatic Steam Library & `.exe` Scanner**: Scans all Steam libraries (`libraryfolders.vdf` + `appmanifest_*.acf`), separates Windows `.exe` depots from Mac-only titles, filters out installers/crash reporters/helpers, and auto-fills Name, AppID, and target executables (with Manual Entry fallback).
- **GStreamer ASF/WMV demuxer (`libgstasf.dylib`, LGPL-2.1+)**: Bundles `gst-plugins-ugly`'s `asfdemux` plugin linked against Bridgeplay's GStreamer `1.26` libraries (which ship `avdec_wmv3`/`avdec_wmav2`/`avdec_wmapro` decoders but omitted `libgstasf.dylib`), fixing `video/x-ms-asf` cutscene playback crashes in RE Engine and Media Foundation games.
- **8BitDo Ultimate 2 Wireless (Bluetooth) SDL2 mapping**: Appends the verified macOS `SDL_GAMECONTROLLERCONFIG` mapping for `2dc8:6012` to every game profile's launch environment alongside Bridgeplay's controller database so sticks, triggers, buttons, and glyphs work out of the box.
- **UE hang shader-cache auto-recovery**: Automatically detects `Hang detected` in Unreal `CrashContext.runtime-xml` logs and clears the D3DMetal shader cache once on the next launch (leaving normal warm caches intact).
- **In-app GitHub updater**: Supports switching between **Release (Stable)** and **Beta (Pre-releases)** update channels, verifying SHA-256 release checksums, bundle signatures, and unsigned Rosetta payloads before restarting.
- **Install hygiene & privacy**: Automatically clears `com.apple.quarantine` attributes from installed runtime/tool files and scrubs your local macOS username, hostname, `.diag` filenames, and Steam64 IDs from exported Diagnostic Bundles before zipping.

</details>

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

- **[Bridgeplay](https://bridgeplay.dev)** ([`raymondchins/Bridgeplay`](https://github.com/raymondchins/Bridgeplay)) (`NotProton` / `winecx-gptk`) & **Wine** (`LICENSES/COPYING.LIB`, `LICENSES/MODIFIED-SOURCE-NOTICES.txt`).
- **GStreamer `gst-plugins-ugly` (`libgstasf.dylib`)** — LGPL-2.1+ (`LICENSES/GStreamer-LGPL-2.1.txt`).
- **[zzoko/the-finals-macos-compatibility](https://github.com/zzoko/the-finals-macos-compatibility)** — Rosetta syscall dispatch, `ARC_VM_SEARCH` host-region search, TLS sibling concept, S12 skin-curve structural shader patch, and preflight suite.
- **Lifeisawful** — Upstream MIT `rosetta_loader` / `nt_lab` foundation (`LICENSES/CPU-COMPAT-MIT-LICENSE.txt`).
- BridgeBoost's own SwiftUI app, scripts, and C additions are MIT-licensed; see [`LICENSE`](LICENSE).

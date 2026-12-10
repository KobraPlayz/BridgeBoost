# Upstream PR Ideas for Bridgeplay

Fixes and quality-of-life improvements discovered while building **BridgeBoost** (`KobraPlayz/BridgeBoost`) that could be submitted upstream to **[Bridgeplay](https://github.com/raymondchins/Bridgeplay)**:

## 1. Ship `libgstasf.dylib` (`gst-plugins-ugly` `asfdemux`) in WineCX 11.17
- **Problem:** Bridgeplay bundles GStreamer `1.26.3` core libraries plus `avdec_wmv3`, `avdec_wmav2`, `avdec_wmapro`, and `libgstasfmux.dylib`, **but omits `libgstasf.dylib` (`asfdemux`)**. Any game playing Windows Media / ASF cutscenes via `winegstreamer` (e.g. Capcom RE Engine titles such as *Street Fighter 6 Demo*) fails right after logo playback with `Missing decoder: Advanced Streaming Format (ASF) (video/x-ms-asf)` and crashes (`EXCEPTION_ACCESS_VIOLATION`).
- **PR Idea:** Include LGPL-2.1+ `libgstasf.dylib` built from `gst-plugins-ugly` alongside `libgstasfmux.dylib` in `CrossOver/lib/gstreamer-1.0/`.

## 2. Windows-Spec Pointer Probing in `NtProtectVirtualMemory` (`ntdll.so`)
- **Problem:** WineCX 11.17's Unix `NtProtectVirtualMemory` handler dereferences `BaseAddress` / `NumberOfBytesToProtect` without safely probing bad pointers, terminating the Unix process with `Exception c0000005 in system thread` when anti-cheat or DRM checks pass unmapped/invalid addresses.
- **PR Idea:** Probe `BaseAddress`, `NumberOfBytesToProtect`, and `OldAccessProtection` with `mach_vm_read_overwrite` and return `STATUS_ACCESS_VIOLATION` (`0xC0000005`) cleanly.

## 3. Preserve macOS `pthread_tsd` (`%gs`) Across WineCX 11.17 Signal Exits
- **Problem:** Exiting Wine signal handlers can leave `%gs` pointing at the Windows TEB (`%gs:0x18 == 0`) instead of macOS `pthread_tsd` (`%gs:0x18 == mach_thread_self`). When `Metal.framework` (`MTLCompilerFSCache`) takes an `os_unfair_lock` on that thread during shader compilation, `os_unfair_lock` sees owner `0` and aborts with `_os_unfair_lock_unowned_abort` (`EXCEPTION_ILLEGAL_INSTRUCTION`).
- **PR Idea:** Ensure the Unix signal trampoline restores macOS `%gs` TSD cleanly before returning to native Cocoa/Metal code.

## 4. Apple7/Apple8-Aware DXR Default (`D3DM_SUPPORT_DXR=0` on M1/M2)
- **Problem:** On M1/M2 GPUs (no hardware RT cores), D3DMetal ray-tracing PSO compilation (`PSOPrecompilePool`) crashes UE5 / DX12 titles at startup. Note that on macOS 27 Metal 4, `MTLDevice.supportsRaytracing` can return `true` on M2 via software RT fallback, so checking GPU family/model rather than `supportsRaytracing` alone is safer.
- **PR Idea:** Default `D3DM_SUPPORT_DXR=0` on M1/M2 chips unless overridden by the user or per-game fix.

## 5. Respect `SteamNoOverlayUI=1` & Isolate `launch_progress` Log Paths
- **Problem 1:** When the user disables Steam Overlay in Steam properties, loading `overlay-shim.dylib` / `steamloader.dylib` unnecessarily can still stall or interfere with some DX12 titles.
- **Problem 2:** Bridgeplay's `run` script creates `$loader_root`, but `launch_progress` monitors a hardcoded `$np_support/launchers/$app_id/bridgeplay-wine.log` path — causing spurious `"No window after 2 minutes."` alerts when custom/isolated tools use a suffixed `$loader_root`.
- **PR Idea:** Point `launch_progress` at `$loader_root/bridgeplay-wine.log` and skip overlay hooks when `SteamNoOverlayUI=1`.

## 6. Bundled Controller Mappings & UE Hang Shader-Cache Recovery
- **8BitDo Ultimate 2 Wireless (Bluetooth, `2dc8:6012`):** Include the macOS SDL2 controller mapping in Bridgeplay's `gamecontrollerdb.txt`.
- **UE Shader Cache Recovery:** Detect `Hang detected` in Unreal `CrashContext.runtime-xml` and perform a one-shot cleanup of the per-exe `d3dm` cache folder so warm-cache crashes self-heal cleanly.

# BridgeBoost Testing Wishlist

Community testing wishlist compiled from games reported as broken on stock [Bridgeplay](https://bridgeplay.dev), grouped by how likely BridgeBoost's 64-bit Rosetta syscall, WineCX `NtProtectVirtualMemory`/TLS, Metal thread-safety, DXR guards, or GStreamer ASF/WMV demuxer (`libgstasf.dylib`) are to help.

- Confirmed working & blocked games: **[COMPATIBILITY.md](COMPATIBILITY.md)**
- Submit a test result or Debug Bundle: **[Game Compatibility Report](https://github.com/KobraPlayz/BridgeBoost/issues/new/choose)**

> Non-Steam shortcut hash IDs and personal library metadata are omitted. Zero stock Bridgeplay files are modified when you test through BridgeBoost.

---

## Already Verified Fixed by BridgeBoost

| Game | Steam AppID | Verified Scope | Notes |
| --- | --- | --- | --- |
| **THE FINALS** | [`2073850`](https://store.steampowered.com/app/2073850/) | Practice Range & Live Multiplayer | Verified on M2 Max (macOS 27.2) and M4 Pro (macOS 27.3). See [COMPATIBILITY.md](COMPATIBILITY.md). |
| **Street Fighter™ 6 Demo** | [`2154900`](https://store.steampowered.com/app/2154900/) | Intro Cutscenes, Menus & Matches | Fixed by bundled `libgstasf.dylib` (WMV/ASF demuxer). Locked 60 FPS + audio on M2 Max (macOS 27.2). See [COMPATIBILITY.md](COMPATIBILITY.md). |

## High-Priority Test Candidates

All **24** real-AppID games from the Bridgeplay broken list whose failure patterns line up directly with BridgeBoost's Rosetta 2, `NtProtectVirtualMemory`, TLS, or DXR compatibility layers:

| Game | Steam AppID | Stock Bridgeplay Reports | Why BridgeBoost May Help |
| --- | --- | --- | --- |
| Yakuza 0 | [`638970`](https://store.steampowered.com/app/638970/) | 5 broken / 0 issues / 0 playable | 64-bit DX11 SEGA title without Denuvo (original PC release); benefits from WineCX TLS + warm-start + TSD fixes |
| Ori and the Will of the Wisps | [`1057090`](https://store.steampowered.com/app/1057090/) | 4 broken / 0 issues / 0 playable | 64-bit Unity/DX11/Metal-translated title; may benefit from Signal TSD + warm-start isolation |
| Phantom Blade Zero | [`4115450`](https://store.steampowered.com/app/4115450/) | 4 broken / 1 issues / 0 playable | Modern 64-bit UE5 DX12 game without kernel AC; benefits from Metal TSD, DXR-off on M1/M2, and Wine syscall fixes |
| Microsoft Flight Simulator 2024 | [`2537590`](https://store.steampowered.com/app/2537590/) | 3 broken / 0 issues / 0 playable | Heavy 64-bit DX12 sim; benefits from Metal TSD shader fix, DXR-off, and fast syscalls |
| Overwatch® | [`2357570`](https://store.steampowered.com/app/2357570/) | 3 broken / 5 issues / 0 playable | Modern 64-bit DX11/DX12 Steam client without kernel AC; prime target for Metal TSD + fast Rosetta syscall fixes |
| Resident Evil Village Gold Edition Gameplay Demo | [`2062120`](https://store.steampowered.com/app/2062120/) | 3 broken / 0 issues / 0 playable | 64-bit RE Engine DX12; benefits directly from Metal TSD, M1/M2 DXR-off, and Wine memory fixes |
| A Way Out | [`1222700`](https://store.steampowered.com/app/1222700/) | 2 broken / 0 issues / 0 playable | 64-bit UE4 co-op title (EA App launcher caveat, no kernel AC); engine benefits from UE4/DXR/TSD fixes |
| Age of Mythology: Retold | [`1934680`](https://store.steampowered.com/app/1934680/) | 2 broken / 1 issues / 0 playable | 64-bit DX12 title; likely hits D3DMetal / memory-protection / TLS paths fixed by BridgeBoost |
| Borderlands 3 | [`397540`](https://store.steampowered.com/app/397540/) | 2 broken / 0 issues / 0 playable | 64-bit UE4 DX11/DX12; benefits from DXR-off, shader cache handling, and fast Rosetta syscalls |
| Elite Dangerous | [`359320`](https://store.steampowered.com/app/359320/) | 2 broken / 2 issues / 0 playable | 64-bit DX11 title; benefits from warm-start isolation and Wine memory/TSD fixes |
| Gunfire Reborn | [`1217060`](https://store.steampowered.com/app/1217060/) | 2 broken / 0 issues / 0 playable | 64-bit Unity DX11 co-op shooter without kernel AC; benefits from warm-start and TSD fixes |
| HighFleet | [`1434950`](https://store.steampowered.com/app/1434950/) | 2 broken / 1 issues / 0 playable | 64-bit indie title; benefits from WineCX TLS, memory guard, and warm-start fixes |
| Middle-earth™: Shadow of War™ | [`356190`](https://store.steampowered.com/app/356190/) | 2 broken / 0 issues / 0 playable | 64-bit DX11 title (Denuvo removed); matches BridgeBoost's memory-guard and Wine TSD fixes |
| Minecraft Dungeons | [`1672970`](https://store.steampowered.com/app/1672970/) | 2 broken / 0 issues / 0 playable | 64-bit UE4 DX12 title; benefits from M1/M2 DXR-off and Metal TSD fix |
| Resident Evil 2 "R.P.D. Demo" | [`1168280`](https://store.steampowered.com/app/1168280/) | 2 broken / 0 issues / 0 playable | 64-bit RE Engine DX11/12; benefits from Metal TSD, DXR-off, and Wine memory fixes |
| Age of Empires IV: Anniversary Edition | [`1466860`](https://store.steampowered.com/app/1466860/) | 1 broken / 2 issues / 0 playable | 64-bit DX12 title without kernel AC; matches BridgeBoost's DX12/Metal TSD/syscall stack |
| Age of Empires Mobile: PC Edition | [`2783360`](https://store.steampowered.com/app/2783360/) | 1 broken / 0 issues / 0 playable | 64-bit DX12 title without kernel AC; matches BridgeBoost's DX12/Metal TSD/syscall stack |
| Age of Empires: Definitive Edition | [`1017900`](https://store.steampowered.com/app/1017900/) | 1 broken / 1 issues / 0 playable | 64-bit DX12 title without kernel AC; matches BridgeBoost's DX12/Metal TSD/syscall stack |
| DOOM | [`379720`](https://store.steampowered.com/app/379720/) | 1 broken / 0 issues / 0 playable | 64-bit idTech title; benefits from Wine memory/TSD fixes (Vulkan backend dependent) |
| DOOM 3 | [`208200`](https://store.steampowered.com/app/208200/) | 1 broken / 0 issues / 0 playable | 64-bit idTech title; benefits from Wine memory/TSD fixes (Vulkan backend dependent) |
| God of War Ragnarök | [`2322010`](https://store.steampowered.com/app/2322010/) | 1 broken / 0 issues / 0 playable | 64-bit DX11/12 Nixxes/Santa Monica port without kernel AC; matches BridgeBoost's DX12/Metal TSD stack |
| Monster Hunter Wilds Prologue Demo | [`4379380`](https://store.steampowered.com/app/4379380/) | 1 broken / 0 issues / 0 playable | 64-bit RE/MT Engine DX12 (Denuvo caveat on Wilds/Rise); shader pipeline matches Metal TSD fix |
| Mortal Kombat 1 | [`1971870`](https://store.steampowered.com/app/1971870/) | 1 broken / 1 issues / 0 playable | 64-bit UE4/DX12 title without kernel AC (Denuvo caveat) |
| Resident Evil Village | [`1196590`](https://store.steampowered.com/app/1196590/) | 1 broken / 0 issues / 0 playable | 64-bit RE Engine DX12; benefits directly from Metal TSD, M1/M2 DXR-off, and Wine memory fixes |

## Needs Testing / Debug Bundles

Real-AppID games with **2+ broken reports** on stock Bridgeplay (**33** listed below; 225 additional single-report entries omitted for brevity) that do not show an obvious hard blocker (kernel anti-cheat or unsupported 32-bit/ARM limits), but need a BridgeBoost test run or Diagnostic Debug Bundle to see what fails:

> Not on this list? Any installed Windows Steam game can be added manually in BridgeBoost via **`+ Add Game...`**.

| Game | Steam AppID | Stock Bridgeplay Reports | Notes |
| --- | --- | --- | --- |
| CPM 2 | [`4252340`](https://store.steampowered.com/app/4252340/) | 20 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Skillshot City | [`308600`](https://store.steampowered.com/app/308600/) | 13 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Grand Theft Auto V Legacy | [`271590`](https://store.steampowered.com/app/271590/) | 10 broken / 1 issues / 0 playable | Story Mode possible via Rockstar Launcher; GTA Online is blocked by BattlEye |
| Persona 4 Golden | [`1113000`](https://store.steampowered.com/app/1113000/) | 10 broken / 1 issues / 0 playable | Denuvo Anti-Tamper — depends on whether it triggers an unemulated Rosetta Ring-0 instruction (like NBA 2K27) or a Wine-side bug |
| Forza Horizon 4 | [`1293830`](https://store.steampowered.com/app/1293830/) | 5 broken / 0 issues / 0 playable | Delisted/Xbox Live/UWP-style Microsoft auth & telemetry checks under Wine; needs Debug Bundle |
| PGA TOUR 2K25 | [`2385530`](https://store.steampowered.com/app/2385530/) | 4 broken / 0 issues / 0 playable | Denuvo Anti-Tamper (2K Sports) — high risk of Rosetta unsupported privilege level: 0 unless tested |
| Phoenix Wright: Ace Attorney Trilogy | [`787480`](https://store.steampowered.com/app/787480/) | 4 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Digimon Story Time Stranger | [`1984270`](https://store.steampowered.com/app/1984270/) | 3 broken / 1 issues / 0 playable | Bandai/UE title (possible Denuvo/EAC); needs Debug Bundle to isolate crash cause |
| Enshrouded | [`1203620`](https://store.steampowered.com/app/1203620/) | 3 broken / 1 issues / 0 playable | 64-bit Vulkan voxel RPG; crash fixes depend on MoltenVK/Wine memory guard rather than D3DMetal |
| Jurassic World Evolution 3 | [`2958130`](https://store.steampowered.com/app/2958130/) | 3 broken / 1 issues / 0 playable | Denuvo Anti-Tamper (Frontier) — depends on whether its build clears Rosetta 2 |
| Planet Zoo 2 | [`3219030`](https://store.steampowered.com/app/3219030/) | 3 broken / 1 issues / 0 playable | Denuvo Anti-Tamper (Frontier) — depends on whether its build clears Rosetta 2 |
| Sol Cesto | [`2738490`](https://store.steampowered.com/app/2738490/) | 3 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Assassin's Creed Black Flag Resynced | [`3751950`](https://store.steampowered.com/app/3751950/) | 2 broken / 0 issues / 0 playable | Denuvo Anti-Tamper + Ubisoft Connect launcher; needs testing |
| Bento Blocks | [`3311670`](https://store.steampowered.com/app/3311670/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Call of Duty: Black Ops II - Zombies | [`212910`](https://store.steampowered.com/app/212910/) | 2 broken / 1 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Car Park Capital | [`3031880`](https://store.steampowered.com/app/3031880/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Democracy 4 | [`1410710`](https://store.steampowered.com/app/1410710/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether crash is Wine/DX12/Metal or missing runtime/anti-cheat |
| Foundation | [`690830`](https://store.steampowered.com/app/690830/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Gods Will Be Watching | [`274290`](https://store.steampowered.com/app/274290/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Intravenous | [`1486630`](https://store.steampowered.com/app/1486630/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| MX Bikes | [`655500`](https://store.steampowered.com/app/655500/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| My Singing Monsters | [`1419170`](https://store.steampowered.com/app/1419170/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| One More Lawn | [`5378110`](https://store.steampowered.com/app/5378110/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Persona5: The Phantom X | [`3061570`](https://store.steampowered.com/app/3061570/) | 2 broken / 0 issues / 0 playable | Denuvo Anti-Tamper — depends on whether it triggers an unemulated Rosetta Ring-0 instruction (like NBA 2K27) or a Wine-side bug |
| Resonance: A Plague Tale Legacy | [`2713000`](https://store.steampowered.com/app/2713000/) | 2 broken / 0 issues / 0 playable | Upcoming/modern DX12 title; needs Debug Bundle to confirm engine/anti-tamper behavior |
| Reverse: 1999 | [`3092660`](https://store.steampowered.com/app/3092660/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Sky: Children of the Light | [`2325290`](https://store.steampowered.com/app/2325290/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| STAR WARS: Galactic Racer™ | [`4078430`](https://store.steampowered.com/app/4078430/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| STAR WARS™: Bounty Hunter™ | [`2419090`](https://store.steampowered.com/app/2419090/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| Underkeep | [`2411200`](https://store.steampowered.com/app/2411200/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| War Selection | [`1022450`](https://store.steampowered.com/app/1022450/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |
| ZERO PARADES: Director's Cut | [`2863680`](https://store.steampowered.com/app/2863680/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta or native dependency |
| Zero-K | [`334920`](https://store.steampowered.com/app/334920/) | 2 broken / 0 issues / 0 playable | Needs Debug Bundle to confirm whether failure is Wine/Rosetta/Metal (fixable) or 32-bit/launcher/unsupported AC |

## Known Won't Run

Games with **2+ broken reports** (**40** listed; 12 single-report entries omitted) that hit known hard blockers under Wine/Rosetta on macOS (typically Windows kernel-mode anti-cheat, strict anti-tamper drivers, or 32-bit-only limits that BridgeBoost does not bypass).

<details>
<summary>Show 40 Known Won't Run entries</summary>

| Game | Steam AppID | Stock Bridgeplay Reports | Likely Blocker |
| --- | --- | --- | --- |
| skate. | [`3354750`](https://store.steampowered.com/app/3354750/) | 11 broken / 1 issues / 0 playable | Kernel-mode anti-cheat (EA Javelin / EA AntiCheat) cannot run under Wine/Rosetta |
| Noita | [`881100`](https://store.steampowered.com/app/881100/) | 10 broken / 0 issues / 0 playable | 32-bit OpenGL/C++ game (Noita); BridgeBoost patches are 64-bit/D3DMetal focused |
| Ragnarok: The New World | [`4212480`](https://store.steampowered.com/app/4212480/) | 10 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (Easy Anti-Cheat) cannot run under Wine/Rosetta |
| EA SPORTS FC™ 26 | [`3405690`](https://store.steampowered.com/app/3405690/) | 9 broken / 1 issues / 0 playable | Kernel-mode anti-cheat (EA Javelin / EA AntiCheat) cannot run under Wine/Rosetta |
| Delta Force | [`2507950`](https://store.steampowered.com/app/2507950/) | 7 broken / 1 issues / 0 playable | Kernel-mode anti-cheat (ACE / nProtect / mhyprot / Xigncode / Vanguard) cannot run under Wine/Rosetta |
| Command & Conquer™ Generals Zero Hour | [`2732960`](https://store.steampowered.com/app/2732960/) | 6 broken / 0 issues / 0 playable | Legacy 32-bit DX8 game (C&C Generals Zero Hour) |
| Tom Clancy's Rainbow Six Siege | [`359550`](https://store.steampowered.com/app/359550/) | 6 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (BattlEye) cannot run under Wine/Rosetta |
| Apex Legends™ | [`1172470`](https://store.steampowered.com/app/1172470/) | 5 broken / 1 issues / 0 playable | Kernel-mode anti-cheat (Easy Anti-Cheat) cannot run under Wine/Rosetta |
| VRChat | [`438100`](https://store.steampowered.com/app/438100/) | 5 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (Easy Anti-Cheat) cannot run under Wine/Rosetta |
| Dead by Daylight | [`381210`](https://store.steampowered.com/app/381210/) | 4 broken / 2 issues / 0 playable | Kernel-mode anti-cheat (Easy Anti-Cheat) cannot run under Wine/Rosetta |
| EA SPORTS FC™ 25 | [`2669320`](https://store.steampowered.com/app/2669320/) | 4 broken / 2 issues / 0 playable | Kernel-mode anti-cheat (EA Javelin / EA AntiCheat) cannot run under Wine/Rosetta |
| GrandChase | [`985810`](https://store.steampowered.com/app/985810/) | 4 broken / 1 issues / 0 playable | Kernel-mode anti-cheat (ACE / nProtect / mhyprot / Xigncode / Vanguard) cannot run under Wine/Rosetta |
| Need for Speed™ Unbound | [`1846380`](https://store.steampowered.com/app/1846380/) | 4 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (EA Javelin / EA AntiCheat) cannot run under Wine/Rosetta |
| Resident Evil | [`304240`](https://store.steampowered.com/app/304240/) | 4 broken / 0 issues / 0 playable | Legacy 32-bit DX9 game (Resident Evil HD Remaster) |
| Wallpaper Engine | [`431960`](https://store.steampowered.com/app/431960/) | 4 broken / 0 issues / 0 playable | Windows desktop/overlay utility (relies on Windows DWM/capture hooks rather than a game runtime) |
| EA SPORTS FC™ 27 Lite | [`4407750`](https://store.steampowered.com/app/4407750/) | 3 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (EA Javelin / EA AntiCheat) cannot run under Wine/Rosetta |
| F1® 25 | [`3059520`](https://store.steampowered.com/app/3059520/) | 3 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (EA Javelin / EA AntiCheat) cannot run under Wine/Rosetta |
| Granado Espada | [`663090`](https://store.steampowered.com/app/663090/) | 3 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (ACE / nProtect / mhyprot / Xigncode / Vanguard) cannot run under Wine/Rosetta |
| Grand Theft Auto: San Andreas | [`12120`](https://store.steampowered.com/app/12120/) | 3 broken / 0 issues / 0 playable | Legacy 32-bit DX9 game (GTA: San Andreas); BridgeBoost targets modern 64-bit DX12/WineCX/Rosetta paths |
| Happy Wheels | [`4705510`](https://store.steampowered.com/app/4705510/) | 3 broken / 2 issues / 0 playable | Legacy Flash/32-bit web port (Happy Wheels) |
| Warhammer 40,000: Space Marine 2 | [`2183900`](https://store.steampowered.com/app/2183900/) | 3 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (Easy Anti-Cheat) cannot run under Wine/Rosetta |
| Backyard Hockey '02 | [`3170590`](https://store.steampowered.com/app/3170590/) | 2 broken / 0 issues / 0 playable | Legacy 32-bit 2002 Windows game (Backyard Hockey '02) |
| Battlefield™ 1 | [`1238840`](https://store.steampowered.com/app/1238840/) | 2 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (EA Javelin / EA AntiCheat) cannot run under Wine/Rosetta |
| CHRONO TRIGGER® | [`613830`](https://store.steampowered.com/app/613830/) | 2 broken / 0 issues / 0 playable | Legacy 32-bit DX9/OpenGL port (CHRONO TRIGGER) |
| Command & Conquer 3 Tiberium Wars™ | [`24790`](https://store.steampowered.com/app/24790/) | 2 broken / 0 issues / 0 playable | Legacy 32-bit DX9 game (C&C 3); BridgeBoost targets modern 64-bit DX12/Rosetta paths |
| Command & Conquer Red Alert™ 2 and Yuri’s Revenge™ | [`2229850`](https://store.steampowered.com/app/2229850/) | 2 broken / 3 issues / 0 playable | Legacy 32-bit DirectDraw/GDI game (Red Alert 2 & Yuri's Revenge) |
| Counter-Strike | [`10`](https://store.steampowered.com/app/10/) | 2 broken / 1 issues / 0 playable | Legacy 32-bit GoldSrc engine (Counter-Strike 1.6); 64-bit BridgeBoost patches don't target 32-bit x86 |
| DRAGON BALL XENOVERSE 2 | [`454650`](https://store.steampowered.com/app/454650/) | 2 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (Easy Anti-Cheat) cannot run under Wine/Rosetta |
| Fall Guys | [`1097150`](https://store.steampowered.com/app/1097150/) | 2 broken / 1 issues / 0 playable | Kernel-mode anti-cheat (Easy Anti-Cheat) cannot run under Wine/Rosetta |
| Far Cry 3 | [`220240`](https://store.steampowered.com/app/220240/) | 2 broken / 1 issues / 0 playable | Legacy 32-bit DX9/11 game (Far Cry 3) |
| Hotline Miami | [`219150`](https://store.steampowered.com/app/219150/) | 2 broken / 0 issues / 0 playable | Legacy 32-bit OpenGL/GameMaker game (Hotline Miami) |
| Lossless Scaling | [`993090`](https://store.steampowered.com/app/993090/) | 2 broken / 1 issues / 0 playable | Windows desktop/overlay utility (relies on Windows DWM/capture hooks rather than a game runtime) |
| Max Payne | [`12140`](https://store.steampowered.com/app/12140/) | 2 broken / 2 issues / 0 playable | Legacy 32-bit DX8/9 game (Max Payne); BridgeBoost targets modern 64-bit DX12/Rosetta paths |
| REMATCH | [`2138720`](https://store.steampowered.com/app/2138720/) | 2 broken / 0 issues / 0 playable | Kernel-mode anti-cheat (Easy Anti-Cheat) cannot run under Wine/Rosetta |
| Resident Evil 5 | [`21690`](https://store.steampowered.com/app/21690/) | 2 broken / 0 issues / 0 playable | Legacy 32-bit DX9/GFWL game (Resident Evil 5); BridgeBoost targets modern 64-bit DX12/Rosetta paths |
| SPORE™ | [`17390`](https://store.steampowered.com/app/17390/) | 2 broken / 0 issues / 0 playable | Legacy 32-bit DX9 game (SPORE); BridgeBoost targets modern 64-bit DX12/Rosetta paths |
| The Sims™ Legacy Collection | [`3314060`](https://store.steampowered.com/app/3314060/) | 2 broken / 0 issues / 0 playable | Legacy 32-bit re-release (The Sims Legacy Collection) |
| The Walking Dead | [`207610`](https://store.steampowered.com/app/207610/) | 2 broken / 3 issues / 0 playable | Legacy 32-bit DX9 game (The Walking Dead) |
| Tom Clancy's Splinter Cell Conviction™ | [`33220`](https://store.steampowered.com/app/33220/) | 2 broken / 0 issues / 0 playable | Legacy 32-bit DX9/Ubisoft Connect game (Splinter Cell Conviction) |
| Zenless Zone Zero | [`4162040`](https://store.steampowered.com/app/4162040/) | 2 broken / 3 issues / 0 playable | Kernel-mode anti-cheat (ACE / nProtect / mhyprot / Xigncode / Vanguard) cannot run under Wine/Rosetta |

</details>

## How to Help Test

1. **Verify stock Bridgeplay first** (or note that it matches the stock broken reports above) and install **BridgeBoost** (`v1.0.0-beta.6+`).
2. In BridgeBoost, click **`+ Add Game...`**, pick the Steam game (or enter its AppID and main `.exe`), enable **Diagnostic Capture Mode** if you want logs on the first run, and launch from Steam using `<Game> - BridgeBoost`.
3. Open a **[Game Compatibility Report](https://github.com/KobraPlayz/BridgeBoost/issues/new/choose)** with your Mac chip, macOS version, outcome, and an **Export Debug Bundle** `.zip` if it crashes or hangs.

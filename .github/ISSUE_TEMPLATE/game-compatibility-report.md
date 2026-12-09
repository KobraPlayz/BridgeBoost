---
name: Game Compatibility Report
about: Share test results or crash diagnostics for THE FINALS or another game in BridgeBoost
title: "[Compat] <Game Name> (<Steam AppID>)"
labels: compatibility-report
---

### System
- **Mac & Chip:** (e.g. MacBook Pro M2 Max, 32 GB)
- **macOS Version:** (e.g. macOS 27.2)
- **Bridgeplay Version & Runner:** (e.g. Bridgeplay 4.0.88, WineCX 11.17)
- **BridgeBoost Version:** (e.g. v1.0.0)

### Game Details
- **Game Name:**
- **Steam AppID:**
- **Target Executable(s) (`BRIDGE_OPTIN_EXES`):**
- **Built-in Profile or `+ Add Game...`:**

### Outcome
- [ ] Launches to menu
- [ ] In-game gameplay works (FPS / settings: )
- [ ] Crashes / hangs / fails to start

### What happened
Briefly describe what happened and which toggles you used (DXR Off/On, Full Launch, Overlay Shim, Skin-Curve).

### Diagnostic Bundle
1. In **BridgeBoost → Diagnostics**, toggle **Diagnostic Capture Mode** ON.
2. Launch the game once in Steam to reproduce the behavior.
3. Click **Export Debug Bundle** in BridgeBoost and attach the generated `BridgeBoost-Diagnostics-*.zip` here (do **not** upload game files).

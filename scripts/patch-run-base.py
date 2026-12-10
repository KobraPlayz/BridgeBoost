#!/usr/bin/env python3
"""Dynamically derive an isolated patched run-base from the user's installed Bridgeplay run script."""
from pathlib import Path
import sys


def replace_once(text: str, old: str, new: str, label: str) -> str:
    count = text.count(old)
    if count != 1:
        raise SystemExit(
            f"patch-run-base: anchor '{label}' expected 1 match in Bridgeplay run script, found {count}"
        )
    return text.replace(old, new, 1)


def main() -> None:
    if len(sys.argv) not in (4, 5):
        raise SystemExit(
            "Usage: python3 patch-run-base.py <bridgeplay-run> <dest-run-base> <isolated-cx-root-shell-expr> [launcher-suffix]"
        )

    src = Path(sys.argv[1]).expanduser().resolve()
    dst = Path(sys.argv[2]).expanduser()
    cx_root_expr = sys.argv[3]
    launcher_suffix = sys.argv[4] if len(sys.argv) == 5 else "bridgeboost-patched"

    text = src.read_text(encoding="utf-8")

    # 1. Support bridgeboost-flavor (and legacy finals-flavor) alongside flavor.
    text = replace_once(
        text,
        'if [ -n "$np_tool_dir" ] && [ -r "$np_tool_dir/flavor" ]; then\n'
        '  read -r np_flavor < "$np_tool_dir/flavor" || np_flavor=""\n'
        "fi",
        'if [ -n "$np_tool_dir" ] && [ -r "$np_tool_dir/flavor" ]; then\n'
        '  read -r np_flavor < "$np_tool_dir/flavor" || np_flavor=""\n'
        'elif [ -n "$np_tool_dir" ] && [ -r "$np_tool_dir/bridgeboost-flavor" ]; then\n'
        '  read -r np_flavor < "$np_tool_dir/bridgeboost-flavor" || np_flavor=""\n'
        'elif [ -n "$np_tool_dir" ] && [ -r "$np_tool_dir/finals-flavor" ]; then\n'
        '  read -r np_flavor < "$np_tool_dir/finals-flavor" || np_flavor=""\n'
        "fi",
        "flavor-fallback",
    )

    # 2. Point CX_ROOT at the isolated patched runtime & export ARC/GPTK helper paths.
    text = replace_once(
        text,
        'CX_ROOT="$np_support/runners/crossover-$np_build/CrossOver"\n'
        "export CX_ROOT\n"
        "# CrossOver initializes Rosetta's Windows thread-state support even without D3DMetal.\n"
        'if [ -f "$CX_ROOT/lib64/apple_gptk/external/libd3dshared.dylib" ]; then\n'
        '  export CX_APPLEGPTK_LIBD3DSHARED_PATH="$CX_ROOT/lib64/apple_gptk/external/libd3dshared.dylib"\n'
        "fi\n"
        "# WineCX with a Game Porting Toolkit linked in keeps libd3dshared in its own lib/external.\n"
        'if [ -z "${CX_APPLEGPTK_LIBD3DSHARED_PATH:-}" ] \\\n'
        '  && [ -f "$CX_ROOT/lib/notproton-backends/d3dmetal.enabled" ] \\\n'
        '  && [ -f "$CX_ROOT/lib/external/libd3dshared.dylib" ]; then\n'
        '  export CX_APPLEGPTK_LIBD3DSHARED_PATH="$CX_ROOT/lib/external/libd3dshared.dylib"\n'
        "fi",
        f'CX_ROOT="{cx_root_expr}"\n'
        "export CX_ROOT\n"
        'export ARC_NT_WINE_DIR="$CX_ROOT/lib/wine/x86_64-unix"\n'
        'export ARC_PREVIEW_HELPER_PATH="$CX_ROOT/lib/arc-preview/bridgeboost-regions.dylib"\n'
        'export ARC_PREVIEW_NTDLL_PATH="$CX_ROOT/lib/wine/x86_64-windows/ntdll-arc.dll"\n'
        'export CX_APPLEGPTK_LIBD3DSHARED_PATH="$CX_ROOT/lib/external/libd3dshared.dylib"\n'
        'export D3DMETAL_FRAMEWORK_PATH="$CX_ROOT/lib/external/D3DMetal.framework/D3DMetal"',
        "cx-root-and-arc-paths",
    )

    # 3. Skip linking legacy steam.dll into the game folder when not needed.
    text = replace_once(
        text,
        "  install_legacycompat\n  link_legacy_steam_dll",
        "  install_legacycompat\n"
        "  # Patched isolated launches do not need a Steam.dll link in the game directory.\n"
        "  # link_legacy_steam_dll",
        "skip-link-legacy-steam-dll",
    )

    # 4. Isolate launcher app bundle & CFBundleIdentifier per patched tool.
    text = replace_once(
        text,
        'loader_root="$np_support/launchers/$app_id"',
        f'loader_root="$np_support/launchers/${{app_id}}-{launcher_suffix}"',
        "loader-root-isolation",
    )
    launch_progress_log = '"$np_support/launchers/$app_id/bridgeplay-wine.log" "$$"'
    if launch_progress_log in text:
        text = replace_once(
            text,
            launch_progress_log,
            f'"$np_support/launchers/${{app_id}}-{launcher_suffix}/bridgeplay-wine.log" "$$"',
            "launch-progress-wine-log",
        )
    text = replace_once(
        text,
        "<key>CFBundleIdentifier</key><string>com.notproton.launcher.$app_id</string>",
        f"<key>CFBundleIdentifier</key><string>com.notproton.launcher.$app_id.{launcher_suffix}</string>",
        "bundle-id-isolation",
    )

    # 5. Preserve our private Wine shim rather than copying wine into the .app bundle.
    text = replace_once(
        text,
        '[ "$bundle_fast" = 1 ] || stage_loader\n'
        "original_loader=$WINELOADER\n"
        'if [ -x "$loader_macos/wine" ]; then\n'
        '  WINELOADER="$loader_app/Contents/MacOS/wine"\n'
        "  # A loader with com.apple.developer.* entitlements (CrossOver 27's, backed by a\n"
        "  # provisioning profile in its own wine.app) is killed when run from the game's bundle,\n"
        "  # so it runs where it is.\n"
        "  if /usr/bin/codesign -d --entitlements - \"$loader_macos/wine\" 2>/dev/null | grep -q 'com\\.apple\\.developer\\.'; then\n"
        "    WINELOADER=$original_loader\n"
        "    loader_hosts_ntdll=0\n"
        "    echo \"loader needs its own wine.app; running the engine's own loader\" >> \"$log\" 2>&1 || true\n"
        '  elif [ "$loader_hosts_ntdll" = 1 ]; then\n'
        '    echo "loader and ntdll staged in bundle for game mode" >> "$log" 2>&1 || true\n'
        "  else\n"
        '    echo "loader staged in bundle for game mode" >> "$log" 2>&1 || true\n'
        "  fi\n"
        'elif [ "$bundle_fast" = 1 ]; then\n'
        "  WINELOADER=$bundle_loader\n"
        "  loader_hosts_ntdll=$bundle_hosts\n"
        '  echo "loader in the bundle unchanged since the last good launch" >> "$log" 2>&1 || true\n'
        "else\n"
        '  echo "loader staging failed, game mode unavailable" >> "$log" 2>&1 || true\n'
        "fi",
        "loader_hosts_ntdll=0\n"
        "original_loader=$WINELOADER\n"
        'echo "preserving private patched wine shim at $WINELOADER" >> "$log" 2>&1 || true',
        "preserve-private-wine-shim",
    )

    # 6. Gate overlay-shim.dylib & inject bridgeboost-regions.dylib + optional dyld diagnostic in launcher.
    text = replace_once(
        text,
        'if [ -n "\\$STEAM_DYLD_INSERT_LIBRARIES" ]; then\n'
        '  if [ -f "\\$shim" ]; then',
        'if [ -n "\\$STEAM_DYLD_INSERT_LIBRARIES" ]; then\n'
        '  if [ -f "\\$shim" ] && [ "\\${BRIDGEBOOST_SKIP_OVERLAY_SHIM:-\\${FINALS_SKIP_OVERLAY_SHIM:-0}}" != 1 ]; then',
        "gate-overlay-shim",
    )
    text = replace_once(
        text,
        '[ -n "\\$NOTPROTON_GAME_CWD" ] && cd "\\$NOTPROTON_GAME_CWD"',
        'if [ "\\${ARC_PREVIEW_CODE_REGIONS:-0}" = 1 ]; then\n'
        '  if [ ! -f "\\$ARC_PREVIEW_HELPER_PATH" ]; then\n'
        '    echo "BridgeBoost: required regions helper is missing (\\$ARC_PREVIEW_HELPER_PATH)" >&2\n'
        "    exit 1\n"
        "  fi\n"
        '  export DYLD_INSERT_LIBRARIES="\\$ARC_PREVIEW_HELPER_PATH\\${DYLD_INSERT_LIBRARIES:+:\\$DYLD_INSERT_LIBRARIES}"\n'
        "fi\n"
        'if [ "\\${BRIDGEBOOST_DYLD_DIAG:-\\${FINALS_DYLD_DIAG:-0}}" = 1 ]; then\n'
        "  export DYLD_PRINT_SEGMENTS=1\n"
        "fi\n"
        '[ -n "\\$NOTPROTON_GAME_CWD" ] && cd "\\$NOTPROTON_GAME_CWD"',
        "inject-code-regions-and-diag",
    )

    # 7. Forward BRIDGE_OPTIN_EXES, ARC_*, and D3DMETAL_FRAMEWORK_PATH env vars cleanly.
    text = replace_once(
        text,
        "s/^(CX_APPLEGPTK_LIBD3DSHARED_PATH|",
        "s/^(BRIDGE_OPTIN_EXES|ARC_[A-Z0-9_]*|D3DMETAL_FRAMEWORK_PATH|CX_APPLEGPTK_LIBD3DSHARED_PATH|",
        "forward-env-regex",
    )
    text = replace_once(
        text,
        "(DYLD_* | PATH | HOME | CX_ROOT | CX_HOME | STEAM_COMPAT_* | STEAM_DYLD_INSERT_LIBRARIES | \\",
        "(BRIDGE_OPTIN_EXES | ARC_* | DYLD_* | PATH | HOME | CX_ROOT | CX_HOME | D3DMETAL_FRAMEWORK_PATH | STEAM_COMPAT_* | STEAM_DYLD_INSERT_LIBRARIES | \\",
        "notproton-env-reserved",
    )

    # 8. Pass core compatibility environment variables explicitly to the launcher.
    text = replace_once(
        text,
        'set -- \\\n  --env CX_ROOT="$CX_ROOT" \\\n  --env CX_HOME="$CX_HOME" \\\n',
        'set -- \\\n'
        '  --env CX_ROOT="$CX_ROOT" \\\n'
        '  --env CX_HOME="$CX_HOME" \\\n'
        '  --env BRIDGE_OPTIN_EXES="${BRIDGE_OPTIN_EXES:-}" \\\n'
        '  --env ARC_PREVIEW_CODE_REGIONS="${ARC_PREVIEW_CODE_REGIONS:-1}" \\\n'
        '  --env ARC_NT_USE_AOT="${ARC_NT_USE_AOT:-1}" \\\n'
        '  --env ARC_WINE_SYSCALL_DISPATCH="${ARC_WINE_SYSCALL_DISPATCH:-1}" \\\n'
        '  --env ARC_NT_WINE_DIR="$ARC_NT_WINE_DIR" \\\n'
        '  --env ARC_PREVIEW_HELPER_PATH="$ARC_PREVIEW_HELPER_PATH" \\\n'
        '  --env ARC_PREVIEW_NTDLL_PATH="$ARC_PREVIEW_NTDLL_PATH" \\\n'
        '  --env D3DMETAL_FRAMEWORK_PATH="$D3DMETAL_FRAMEWORK_PATH" \\\n'
        '  --env BRIDGEBOOST_SKIP_OVERLAY_SHIM="${BRIDGEBOOST_SKIP_OVERLAY_SHIM:-${FINALS_SKIP_OVERLAY_SHIM:-0}}" \\\n'
        '  --env BRIDGEBOOST_DYLD_DIAG="${BRIDGEBOOST_DYLD_DIAG:-${FINALS_DYLD_DIAG:-0}}" \\\n',
        "explicit-env-flags",
    )

    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    main()

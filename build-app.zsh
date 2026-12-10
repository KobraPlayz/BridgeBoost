#!/bin/zsh
emulate -LR zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL

readonly REPO_DIR="${0:A:h}"
upstream_dir=''
cpu_out=''
gstasf_path=''
install_apps=0
app_version='1.0.0-beta.7'
build_number='7'

usage() {
  print -r -- "Usage: ./build-app.zsh --upstream-dir PATH [--cpu-out PATH] [--gstasf PATH] [--version VER] [--build-number N] [--install]
  --upstream-dir PATH  Path to extracted zzoko release folder containing Support/
  --cpu-out PATH       Directory containing built runtime_loader & libRuntimeRosettax87
                       (if omitted, builds them from Support/source/compatibility/syscall-dispatch)
  --gstasf PATH        Optional path to built x86_64 libgstasf.dylib
                       (defaults to ../build/libgstasf.dylib if present)
  --version VER        CFBundleShortVersionString (default: 1.0.0-beta.7)
  --build-number N     CFBundleVersion (default: 7)
  --install            Copy built BridgeBoost.app into /Applications (or ~/Applications)"
}

while (( $# )); do
  case $1 in
    --upstream-dir)
      (( $# >= 2 )) && [[ -n $2 ]] || { print -u2 -r -- 'Missing value for --upstream-dir'; exit 1; }
      upstream_dir=${2:a}; shift 2 ;;
    --cpu-out)
      (( $# >= 2 )) && [[ -n $2 ]] || { print -u2 -r -- 'Missing value for --cpu-out'; exit 1; }
      cpu_out=${2:a}; shift 2 ;;
    --gstasf)
      (( $# >= 2 )) && [[ -n $2 ]] || { print -u2 -r -- 'Missing value for --gstasf'; exit 1; }
      gstasf_path=${2:a}; shift 2 ;;
    --version)
      (( $# >= 2 )) && [[ -n $2 ]] || { print -u2 -r -- 'Missing value for --version'; exit 1; }
      app_version=$2; shift 2 ;;
    --build-number)
      (( $# >= 2 )) && [[ -n $2 ]] || { print -u2 -r -- 'Missing value for --build-number'; exit 1; }
      build_number=$2; shift 2 ;;
    --install)
      install_apps=1; shift ;;
    --help|-h)
      usage; exit 0 ;;
    *)
      print -u2 -r -- "Unknown argument: $1"; usage; exit 1 ;;
  esac
done

[[ -n $upstream_dir && -d $upstream_dir/Support ]] || {
  print -u2 -r -- 'Error: --upstream-dir must point to an extracted zzoko package containing Support/.'
  usage
  exit 1
}

readonly UPSTREAM_SUPPORT="$upstream_dir/Support"
readonly DIST_DIR="$REPO_DIR/dist"
readonly APP_DIR="$DIST_DIR/BridgeBoost.app"
readonly LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Support/lsregister"

stage=$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/bridgeboost-build.XXXXXXXX")
iconset="$stage/AppIcon.iconset"
cleanup() {
  [[ -n $stage && -d $stage && ! -L $stage ]] && /bin/rm -rf -- "$stage" || true
}
trap cleanup EXIT

if [[ -z $cpu_out ]]; then
  print -r -- '1/6 Building runtime_loader & libRuntimeRosettax87 from upstream CPU source...'
  cpu_out="$stage/cpu-out"
  /usr/bin/python3 "$UPSTREAM_SUPPORT/source/compatibility/syscall-dispatch/build.py" --output-dir "$cpu_out"
else
  print -r -- "1/6 Using prebuilt CPU components from $cpu_out..."
fi
[[ -x $cpu_out/runtime_loader && -f $cpu_out/libRuntimeRosettax87 ]] || {
  print -u2 -r -- "Missing runtime_loader or libRuntimeRosettax87 in $cpu_out"
  exit 1
}

print -r -- '2/6 Compiling native Wine entry shim & regions helper...'
/usr/bin/clang -arch x86_64 -O2 -Wall -Wextra -Werror \
  "$REPO_DIR/native/wine-entry.c" -o "$stage/wine"
/usr/bin/codesign --force --sign - "$stage/wine"

/usr/bin/clang -arch x86_64 -dynamiclib -O2 -Wall -Wextra -Werror \
  -install_name @rpath/bridgeboost-regions.dylib \
  "$REPO_DIR/native/bridgeboost-regions.c" -o "$stage/bridgeboost-regions.dylib"
/usr/bin/codesign --force --sign - "$stage/bridgeboost-regions.dylib"

print -r -- '3/6 Building BridgeBoost SwiftUI executable...'
(cd "$REPO_DIR" && /usr/bin/swift build -c release)
bin_path="$REPO_DIR/.build/release/BridgeBoost"
[[ -x $bin_path ]] || { print -u2 -r -- "Missing built binary: $bin_path"; exit 1; }

print -r -- '4/6 Generating AppIcon.icns...'
/usr/bin/swift "$REPO_DIR/make-icon.swift" "$iconset"
/usr/bin/iconutil -c icns "$iconset" -o "$stage/AppIcon.icns"

print -r -- '5/6 Assembling BridgeBoost.app bundle + redistributable Payload...'
stage_app="$stage/BridgeBoost.app"
stage_macos="$stage_app/Contents/MacOS"
stage_res="$stage_app/Contents/Resources"
stage_payload="$stage_res/Payload"
/bin/mkdir -p -- "$stage_macos" "$stage_res" "$stage_payload/finals-skin-curve" "$stage_payload/preflight" "$stage_payload/licenses"

/bin/cp -p -- "$bin_path" "$stage_macos/BridgeBoost"
/bin/chmod 755 "$stage_macos/BridgeBoost"
/bin/cp -p -- "$stage/AppIcon.icns" "$stage_res/AppIcon.icns"

/bin/cat > "$stage_app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>BridgeBoost</string>
  <key>CFBundleExecutable</key>
  <string>BridgeBoost</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.bridgeboost.app</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>BridgeBoost</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${app_version}</string>
  <key>CFBundleVersion</key>
  <string>${build_number}</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

/bin/cp -p -- "$stage/wine" "$stage_payload/wine"
/bin/cp -p -- "$cpu_out/runtime_loader" "$stage_payload/runtime_loader"
/bin/cp -p -- "$cpu_out/libRuntimeRosettax87" "$stage_payload/libRuntimeRosettax87"
/bin/cp -p -- "$stage/bridgeboost-regions.dylib" "$stage_payload/bridgeboost-regions.dylib"
if [[ -z $gstasf_path && -f "${REPO_DIR}/../build/libgstasf.dylib" ]]; then
  gstasf_path="${REPO_DIR}/../build/libgstasf.dylib"
fi
if [[ -n $gstasf_path && -f $gstasf_path ]]; then
  /bin/cp -p -- "$gstasf_path" "$stage_payload/libgstasf.dylib"
fi
/bin/cp -p -- "$UPSTREAM_SUPPORT/skin-curve/finals-skin-curve.dylib" "$stage_payload/finals-skin-curve/finals-skin-curve.dylib"
/bin/cp -p -- "$UPSTREAM_SUPPORT/skin-curve/env.zsh" "$stage_payload/finals-skin-curve/env.zsh"
/bin/cp -p -- "$REPO_DIR/native/wine-entitlements.plist" "$stage_payload/wine-entitlements.plist"
/bin/cp -p -- \
  "$UPSTREAM_SUPPORT/preflight/hostcheck" \
  "$UPSTREAM_SUPPORT/preflight/bounded-run" \
  "$UPSTREAM_SUPPORT/preflight/ntflag.exe" \
  "$UPSTREAM_SUPPORT/preflight/ntwincontext.exe" \
  "$UPSTREAM_SUPPORT/preflight/ntchild.exe" \
  "$stage_payload/preflight/"
/bin/cp -p -- "$REPO_DIR/LICENSES/"* "$stage_payload/licenses/"

# CRITICAL: keep libRuntimeRosettax87 unsigned (0644 data payload until installed with 0755).
/bin/chmod 755 "$stage_payload/wine" "$stage_payload/runtime_loader" "$stage_payload/bridgeboost-regions.dylib" "$stage_payload/finals-skin-curve/finals-skin-curve.dylib" "$stage_payload/preflight/hostcheck" "$stage_payload/preflight/bounded-run"
if [[ -f "$stage_payload/libgstasf.dylib" ]]; then
  /bin/chmod 755 "$stage_payload/libgstasf.dylib"
fi
/bin/chmod 644 "$stage_payload/libRuntimeRosettax87" "$stage_payload/finals-skin-curve/env.zsh" "$stage_payload/wine-entitlements.plist" "$stage_payload/preflight/"*.exe "$stage_payload/licenses/"*

print -r -- '6/6 Code-signing BridgeBoost.app (without --deep so libRuntimeRosettax87 remains unsigned)...'
/usr/bin/codesign --force --sign - "$stage_macos/BridgeBoost"
/usr/bin/codesign --force --sign - "$stage_app"

/bin/mkdir -p -- "$DIST_DIR"
/bin/rm -rf -- "$APP_DIR"
/bin/mv -f -- "$stage_app" "$APP_DIR"
print -r -- "Built: $APP_DIR"

if (( install_apps )); then
  /usr/bin/pkill -x BridgeBoost 2>/dev/null || true
  apps_target="/Applications/BridgeBoost.app"
  if [[ ! -w /Applications ]]; then
    apps_target="$HOME/Applications/BridgeBoost.app"
    /bin/mkdir -p -- "$HOME/Applications"
  fi
  /bin/rm -rf -- "$apps_target"
  /usr/bin/ditto "$APP_DIR" "$apps_target"
  [[ -x $LSREGISTER ]] && "$LSREGISTER" -f "$apps_target" >/dev/null 2>&1 || true
  print -r -- "Installed: $apps_target"
fi

#!/bin/zsh
emulate -LR zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL

readonly REPO_DIR="${0:A:h}"
upstream_dir=''
cpu_out=''
gstasf_path=''
install_apps=0
app_version='1.1.0'
build_number='12'

usage() {
  print -r -- "Usage: ./build-app.zsh --upstream-dir PATH [--cpu-out PATH] [--gstasf PATH] [--version VER] [--build-number N] [--install]
  --upstream-dir PATH  Path to extracted zzoko release folder containing Support/
  --cpu-out PATH       Directory containing built runtime_loader & libRuntimeRosettax87
                       (if omitted, builds them from Support/source/compatibility/syscall-dispatch)
  --gstasf PATH        Optional path to built x86_64 libgstasf.dylib
                       (defaults to ../build/libgstasf.dylib if present)
  --version VER        CFBundleShortVersionString (default: 1.1.0)
  --build-number N     CFBundleVersion (default: 12)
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
  cpu_build="$stage/cpu-build"
  /usr/bin/python3 "$UPSTREAM_SUPPORT/source/compatibility/syscall-dispatch/build.py" --output-dir "$cpu_build"
  cpu_main_cpp="$cpu_build/source/rosetta_loader/src/main.cpp"
  if ! /usr/bin/grep -q '7fd1de8a3c7820150892a8179332a7f1fb5b4c3f055914c20e54ece29b34ed8d' "$cpu_main_cpp"; then
    /usr/bin/python3 - "$cpu_main_cpp" <<'PY'
from pathlib import Path
import sys

p = Path(sys.argv[1])
text = p.read_text(encoding="utf-8")

inc_anchor = '#include <mach-o/dyld_images.h>'
if '#include <mach-o/loader.h>' not in text:
    if text.count(inc_anchor) != 1:
        sys.exit(f"Unexpected mach-o include anchor count ({text.count(inc_anchor)}) in {p}")
    text = text.replace(inc_anchor, inc_anchor + '\n#include <mach-o/loader.h>', 1)

abi_anchor = '''    return !strcmp(hex,first) || (second && !strcmp(hex,second));
}
static bool syscallAbiSupported(const std::filesystem::path &wineDirectory) {
    return (syscallFileMatches(wineDirectory/"ntdll.so",
        "9b35a43bc84d45833510cef64b620648aafdda5e2ef5b527b7cedb123602e701",
        "5ede124cbd8ab7e56afe147dc6d26faed857305e8b7cd974da0621f269d6ca0d") ||
        syscallFileMatches(wineDirectory/"ntdll.so",
        "2266b97277dd14f5bc09fb845728c345aa033fd4c647e794ca90dc3d900c5dca"));
}'''
abi_replacement = '''    return !strcmp(hex,first) || (second && !strcmp(hex,second));
}
static bool syscallMachOTextMatches(const std::filesystem::path &path,
                                    const unsigned char expectedUuid[16],
                                    const char *expectedTextSha256) {
    FILE *file=fopen(path.c_str(),"rb");
    if(!file)return false;
    struct mach_header_64 hdr{};
    if(fread(&hdr,sizeof(hdr),1,file)!=1 ||
       hdr.magic!=MH_MAGIC_64 || hdr.cputype!=CPU_TYPE_X86_64 ||
       hdr.sizeofcmds==0 || hdr.sizeofcmds>1024u*1024u) {
        fclose(file);
        return false;
    }
    std::vector<unsigned char> cmds(hdr.sizeofcmds);
    if(fread(cmds.data(),1,cmds.size(),file)!=cmds.size()) {
        fclose(file);
        return false;
    }
    bool uuidMatched=false;
    uint32_t textOffset=0;
    uint64_t textSize=0;
    size_t offset=0;
    for(uint32_t i=0;i<hdr.ncmds;i++) {
        if(offset+sizeof(struct load_command)>cmds.size()) {
            fclose(file);
            return false;
        }
        struct load_command lc{};
        memcpy(&lc,cmds.data()+offset,sizeof(lc));
        if(lc.cmdsize<sizeof(struct load_command) || lc.cmdsize>cmds.size()-offset) {
            fclose(file);
            return false;
        }
        if(lc.cmd==LC_UUID && lc.cmdsize>=sizeof(struct uuid_command)) {
            struct uuid_command uc{};
            memcpy(&uc,cmds.data()+offset,sizeof(uc));
            uuidMatched=(memcmp(uc.uuid,expectedUuid,16)==0);
        } else if(lc.cmd==LC_SEGMENT_64 && lc.cmdsize>=sizeof(struct segment_command_64)) {
            struct segment_command_64 seg{};
            memcpy(&seg,cmds.data()+offset,sizeof(seg));
            if(strncmp(seg.segname,"__TEXT",16)==0) {
                const size_t maxSects=(lc.cmdsize-sizeof(struct segment_command_64))/sizeof(struct section_64);
                if(seg.nsects>maxSects) {
                    fclose(file);
                    return false;
                }
                for(uint32_t s=0;s<seg.nsects;s++) {
                    struct section_64 sect{};
                    memcpy(&sect,
                           cmds.data()+offset+sizeof(struct segment_command_64)+(size_t)s*sizeof(struct section_64),
                           sizeof(sect));
                    if(strncmp(sect.sectname,"__text",16)==0 && strncmp(sect.segname,"__TEXT",16)==0) {
                        textOffset=sect.offset;
                        textSize=sect.size;
                    }
                }
            }
        }
        offset+=lc.cmdsize;
    }
    if(!uuidMatched || textSize==0 || textSize>64u*1024u*1024u ||
       fseeko(file,(off_t)textOffset,SEEK_SET)!=0) {
        fclose(file);
        return false;
    }
    CC_SHA256_CTX context; CC_SHA256_Init(&context);
    unsigned char buffer[32768], digest[CC_SHA256_DIGEST_LENGTH];
    uint64_t remaining=textSize;
    while(remaining>0) {
        const size_t chunk=remaining>sizeof(buffer)?sizeof(buffer):(size_t)remaining;
        if(fread(buffer,1,chunk,file)!=chunk) {
            fclose(file);
            return false;
        }
        CC_SHA256_Update(&context,buffer,(CC_LONG)chunk);
        remaining-=chunk;
    }
    fclose(file);
    CC_SHA256_Final(digest,&context);
    char hex[65];
    for(unsigned i=0;i<sizeof(digest);i++)snprintf(hex+2*i,3,"%02x",digest[i]);
    return !strcmp(hex,expectedTextSha256);
}
static bool syscallAbiSupported(const std::filesystem::path &wineDirectory) {
    static constexpr unsigned char kBridgeplay1117Bp1Uuid[16] = {
        0x9e,0xa8,0xfa,0xa8,0xd1,0x9d,0x36,0x37,0xa7,0x0d,0x53,0x6e,0x90,0x87,0x79,0xc7
    };
    return (syscallFileMatches(wineDirectory/"ntdll.so",
        "9b35a43bc84d45833510cef64b620648aafdda5e2ef5b527b7cedb123602e701",
        "5ede124cbd8ab7e56afe147dc6d26faed857305e8b7cd974da0621f269d6ca0d") ||
        syscallFileMatches(wineDirectory/"ntdll.so",
        "2266b97277dd14f5bc09fb845728c345aa033fd4c647e794ca90dc3d900c5dca",
        "7c7e226f62d840028916ed3d4a94ce49f62a18df27102a771271369473b26365") ||
        syscallMachOTextMatches(wineDirectory/"ntdll.so",
        kBridgeplay1117Bp1Uuid,
        "7fd1de8a3c7820150892a8179332a7f1fb5b4c3f055914c20e54ece29b34ed8d"));
}'''
if text.count(abi_anchor) != 1:
    sys.exit(f"Unexpected syscallAbiSupported anchor count ({text.count(abi_anchor)}) in {p}")
p.write_text(text.replace(abi_anchor, abi_replacement, 1), encoding="utf-8")
PY
    cmake --build "$cpu_build/build" --target runtime_loader -j4
  fi
  cpu_out="$cpu_build/build/bin"
else
  print -r -- "1/6 Using prebuilt CPU components from $cpu_out..."
fi
[[ -x $cpu_out/runtime_loader && -f $cpu_out/libRuntimeRosettax87 ]] || {
  print -u2 -r -- "Missing runtime_loader or libRuntimeRosettax87 in $cpu_out"
  exit 1
}
/usr/bin/strings "$cpu_out/runtime_loader" | /usr/bin/grep -q '7c7e226f62d840028916ed3d4a94ce49f62a18df27102a771271369473b26365' || {
  print -u2 -r -- "runtime_loader in $cpu_out is missing Bridgeplay WineCX 11.17 ntdll.so support"
  exit 1
}
/usr/bin/strings "$cpu_out/runtime_loader" | /usr/bin/grep -q '7fd1de8a3c7820150892a8179332a7f1fb5b4c3f055914c20e54ece29b34ed8d' || {
  print -u2 -r -- "runtime_loader in $cpu_out is missing Bridgeplay WineCX 11.17-bp.1 ntdll.so support"
  exit 1
}

print -r -- '2/6 Compiling native Wine entry shim & regions helper...'
/usr/bin/clang -arch x86_64 -mmacosx-version-min=14.0 -O2 -Wall -Wextra -Werror \
  "$REPO_DIR/native/wine-entry.c" -o "$stage/wine"
/usr/bin/codesign --force --sign - "$stage/wine"

/usr/bin/clang -arch x86_64 -mmacosx-version-min=14.0 -dynamiclib -O2 -Wall -Wextra -Werror \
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

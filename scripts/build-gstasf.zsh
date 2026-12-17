#!/bin/zsh
emulate -LR zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL

readonly REPO_DIR="${0:A:h:h}"
crossover_dir="${HOME}/Library/Application Support/bridgeplay/runners/crossover-winecx-11.17/CrossOver"
output_path="${REPO_DIR}/../build/libgstasf.dylib"

usage() {
  print -r -- "Usage: ./scripts/build-gstasf.zsh [--crossover-dir PATH] [--output PATH]
  --crossover-dir PATH  Path to Bridgeplay WineCX CrossOver directory containing lib/libgstreamer-1.0.0.dylib
  --output PATH         Output path for built libgstasf.dylib (default: ../build/libgstasf.dylib)"
}

while (( $# )); do
  case $1 in
    --crossover-dir)
      (( $# >= 2 )) && [[ -n $2 ]] || { print -u2 -r -- 'Missing value for --crossover-dir'; exit 1; }
      crossover_dir=${2:a}; shift 2 ;;
    --output)
      (( $# >= 2 )) && [[ -n $2 ]] || { print -u2 -r -- 'Missing value for --output'; exit 1; }
      output_path=${2:a}; shift 2 ;;
    --help|-h)
      usage; exit 0 ;;
    *)
      print -u2 -r -- "Unknown argument: $1"; usage; exit 1 ;;
  esac
done

[[ -f "${crossover_dir}/lib/libgstreamer-1.0.0.dylib" ]] || {
  print -u2 -r -- "Error: libgstreamer-1.0.0.dylib not found under ${crossover_dir}/lib"
  exit 1
}

work=$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/bridgeboost-gstasf.XXXXXXXX")
cleanup() {
  [[ -n $work && -d $work && ! -L $work ]] && /bin/rm -rf -- "$work" || true
}
trap cleanup EXIT

readonly UGLY_VER="1.26.3"
readonly GST_VER="1.26.4"
readonly BASE_VER="1.26.4"
readonly GLIB_VER="2.84.1"

print -r -- "1/4 Downloading official LGPL GStreamer (${UGLY_VER}) and GLib (${GLIB_VER}) sources..."
/usr/bin/curl -fsSL -o "$work/gst-plugins-ugly.tar.xz" "https://gstreamer.freedesktop.org/src/gst-plugins-ugly/gst-plugins-ugly-${UGLY_VER}.tar.xz"
/usr/bin/curl -fsSL -o "$work/gstreamer.tar.xz" "https://gstreamer.freedesktop.org/src/gstreamer/gstreamer-${GST_VER}.tar.xz"
/usr/bin/curl -fsSL -o "$work/gst-plugins-base.tar.xz" "https://gstreamer.freedesktop.org/src/gst-plugins-base/gst-plugins-base-${BASE_VER}.tar.xz"
/usr/bin/curl -fsSL -o "$work/glib.tar.xz" "https://download.gnome.org/sources/glib/2.84/glib-${GLIB_VER}.tar.xz"

print -r -- "2/4 Extracting sources and generating x86_64 macOS headers..."
/usr/bin/tar -xf "$work/gst-plugins-ugly.tar.xz" -C "$work"
/usr/bin/tar -xf "$work/gstreamer.tar.xz" -C "$work"
/usr/bin/tar -xf "$work/gst-plugins-base.tar.xz" -C "$work"
/usr/bin/tar -xf "$work/glib.tar.xz" -C "$work"

/usr/bin/python3 - "$work" "$UGLY_VER" "$GLIB_VER" <<'PY'
import subprocess
import sys
from pathlib import Path

work = Path(sys.argv[1])
ugly_ver = sys.argv[2]
glib_ver = sys.argv[3]

glib_dir = work / f"glib-{glib_ver}"
gst_dir = work / "gstreamer-1.26.4"
base_dir = work / "gst-plugins-base-1.26.4"
gen = work / "gen-inc"

for sub in ["glib", "gobject", "gst", "gst/base", "gst/video", "gst/audio", "gst/tag", "gst/riff", "gst/rtp", "gst/rtsp", "gst/sdp"]:
    (gen / sub).mkdir(parents=True, exist_ok=True)

vis_script = glib_dir / "tools/gen-visibility-macros.py"
for mod, sym in [("glib", "GLIB"), ("gobject", "GOBJECT")]:
    subprocess.check_call(["/usr/bin/python3", str(vis_script), glib_ver, "visibility-macros", sym, str(gen / mod / f"{mod}-visibility.h")])
subprocess.check_call(["/usr/bin/python3", str(vis_script), glib_ver, "versions-macros", str(glib_dir / "glib/gversionmacros.h.in"), str(gen / "glib/gversionmacros.h")])

glibconfig = (glib_dir / "glib/glibconfig.h.in").read_text()
subs = {
    "glib_os": "#define G_OS_UNIX\n",
    "glib_vacopy": "#define G_VA_COPY va_copy\n#define G_VA_COPY_AS_ARRAY 1\n",
    "g_have_iso_c_varargs": "1",
    "g_have_gnuc_varargs": "1",
    "g_have_gnuc_visibility": "1",
    "g_have_sunstudio_visibility": "0",
    "gint16": "short", "gint16_modifier": '"h"', "gint16_format": '"hi"', "guint16_format": '"hu"',
    "gint32": "int", "gint32_modifier": '""', "gint32_format": '"i"', "guint32_format": '"u"',
    "glib_extension": "", "gint64": "long", "gint64_constant": "(val##L)", "guint64_constant": "(val##UL)",
    "gint64_modifier": '"l"', "gint64_format": '"li"', "guint64_format": '"lu"',
    "glib_void_p": "8", "glib_long": "8", "glib_size_t": "8", "glib_ssize_t": "8",
    "glib_size_type_define": "long", "gsize_modifier": '"l"', "gssize_modifier": '"l"',
    "gsize_format": '"lu"', "gssize_format": '"li"', "glib_msize_type": "LONG",
    "g_pollfd_format": '"%d"',
    "glib_gpi_cast": "(glong)", "glib_gpui_cast": "(gulong)",
    "glib_intptr_type_define": "long", "gintptr_modifier": '"l"', "gintptr_format": '"li"', "guintptr_format": '"lu"',
    "GLIB_MAJOR_VERSION": "2", "GLIB_MINOR_VERSION": "84", "GLIB_MICRO_VERSION": "1",
    "g_module_suffix": "so",
    "g_pid_type": "int", "g_pid_format": '"i"',
    "g_af_unix": "1", "g_af_inet": "2", "g_af_inet6": "30",
    "g_msg_oob": "1", "g_msg_peek": "2", "g_msg_dontroute": "4",
    "g_dir_separator": "/", "g_searchpath_separator": ":",
    "g_bs_native": "LE", "g_bs_alien": "BE", "g_endian": "G_LITTLE_ENDIAN",
    "gshortbits": "16", "gintbits": "32", "glongbits": "64", "gsizebits": "64",
    "g_byte_order": "G_LITTLE_ENDIAN",
    "g_pollin": "1", "g_pollout": "4", "g_pollpri": "2", "g_pollhup": "16", "g_pollerr": "8", "g_pollnval": "32",
    "g_threads_impl_def": "POSIX",
    "glib_memory_barrier_needed": "",
    "glib_gcc_builtin_atomic_op": "#define G_ATOMIC_LOCK_FREE",
}
for k, v in subs.items():
    glibconfig = glibconfig.replace(f"@{k}@", v)

out_gc = []
for ln in glibconfig.splitlines():
    if ln.startswith("#mesondefine "):
        sym = ln.split()[1]
        if sym in {"GLIB_HAVE_ALLOCA_H", "GLIB_HAVE_SYS_POLL_H", "G_VA_COPY_AS_ARRAY", "G_HAVE_INLINE", "G_HAVE___INLINE", "G_HAVE___INLINE__", "G_CAN_INLINE", "G_HAVE_ISO_VARARGS", "G_HAVE_GNUC_VARARGS"}:
            out_gc.append(f"#define {sym} 1")
        elif sym == "G_HAVE_GROWING_STACK":
            out_gc.append(f"#define {sym} 0")
        else:
            out_gc.append(f"/* #undef {sym} */")
    else:
        out_gc.append(ln)
(gen / "glibconfig.h").write_text("\n".join(out_gc) + "\n")

gstconfig = (gst_dir / "gst/gstconfig.h.in").read_text()
for k in ["GST_DISABLE_GST_DEBUG_DEFINE", "GST_DISABLE_PARSE_DEFINE", "GST_DISABLE_PLUGIN_DEFINE", "GST_DISABLE_REGISTRY_DEFINE"]:
    gstconfig = gstconfig.replace(f"@{k}@", f"/* #undef {k.replace('_DEFINE', '')} */")
for k in ["GST_DISABLE_GLIB_ASSERTS_DEFINE", "GST_DISABLE_GLIB_CHECKS_DEFINE", "GST_DISABLE_CAST_CHECKS_DEFINE"]:
    gstconfig = gstconfig.replace(f"@{k}@", "0")
(gen / "gst/gstconfig.h").write_text(gstconfig)

gstver = (gst_dir / "gst/gstversion.h.in").read_text()
for k, v in [("GST_VERSION_MAJOR", "1"), ("GST_VERSION_MINOR", "26"), ("GST_VERSION_MICRO", "3"), ("GST_VERSION_NANO", "0")]:
    gstver = gstver.replace(f"@{k}@", v)
(gen / "gst/gstversion.h").write_text(gstver)

(gen / "config.h").write_text(f"""#pragma once
#define PACKAGE "gst-plugins-ugly"
#define PACKAGE_NAME "GStreamer Ugly Plug-ins"
#define PACKAGE_VERSION "{ugly_ver}"
#define VERSION "{ugly_ver}"
#define GETTEXT_PACKAGE "gst-plugins-ugly-1.0"
#define GST_PACKAGE_NAME "GStreamer Ugly Plug-ins (BridgeBoost)"
#define GST_PACKAGE_ORIGIN "https://github.com/KobraPlayz/BridgeBoost"
#define GST_LICENSE "LGPL"
#define GST_API_VERSION "1.0"
""")

(gen / "glib/gi18n-lib.h").write_text("""#pragma once
#define _(String) (String)
#define N_(String) (String)
#define Q_(String) g_strip_context ((String), (String))
""")

mkenums_in = (glib_dir / "gobject/glib-mkenums.in").read_text()
mkenums = work / "glib-mkenums"
mkenums.write_text(mkenums_in.replace("@PYTHON@", "/usr/bin/python3").replace("@VERSION@", glib_ver))
mkenums.chmod(0o755)

glib_enum_out = subprocess.check_output([
    "/usr/bin/python3", str(mkenums),
    "--fhead", "#ifndef __GLIB_ENUM_TYPES_H__\n#define __GLIB_ENUM_TYPES_H__\n#include <glib-object.h>\nG_BEGIN_DECLS\n",
    "--eprod", "GType @enum_name@_get_type (void) G_GNUC_CONST;\n#define G_TYPE_@ENUMSHORT@ (@enum_name@_get_type ())\n",
    "--ftail", "G_END_DECLS\n#endif\n",
    str(glib_dir / "glib/gunicode.h"),
], text=True, stderr=subprocess.DEVNULL)
(gen / "gobject/glib-enumtypes.h").write_text(glib_enum_out)

gst_headers = sorted(p for p in (gst_dir / "gst").glob("*.h") if not p.name.endswith("_private.h"))
gst_enum_out = subprocess.check_output([
    "/usr/bin/python3", str(mkenums),
    "--fhead", "#ifndef __GST_ENUM_TYPES_H__\n#define __GST_ENUM_TYPES_H__\n#include <gst/gstconfig.h>\n#include <glib-object.h>\nG_BEGIN_DECLS\n",
    "--eprod", "GST_API GType @enum_name@_get_type (void);\n#define GST_TYPE_@ENUMSHORT@ (@enum_name@_get_type ())\n",
    "--ftail", "G_END_DECLS\n#endif\n",
] + [str(h) for h in gst_headers], text=True, stderr=subprocess.DEVNULL)
(gen / "gst/gstenumtypes.h").write_text(gst_enum_out)

for sub, fname, guard, api in [
    ("video", "video-enumtypes.h", "__GST_VIDEO_ENUM_TYPES_H__", "GST_VIDEO_API"),
    ("audio", "audio-enumtypes.h", "__GST_AUDIO_ENUM_TYPES_H__", "GST_AUDIO_API"),
    ("rtp", "gstrtp-enumtypes.h", "__GST_RTP_ENUM_TYPES_H__", "GST_RTP_API"),
    ("rtsp", "gstrtsp-enumtypes.h", "__GST_RTSP_ENUM_TYPES_H__", "GST_RTSP_API"),
    ("tag", "tag-enumtypes.h", "__GST_TAG_ENUM_TYPES_H__", "GST_TAG_API"),
]:
    hdrs = sorted((base_dir / "gst-libs/gst" / sub).glob("*.h"))
    prelude = f"<gst/{sub}/{sub}-prelude.h>" if (base_dir / f"gst-libs/gst/{sub}/{sub}-prelude.h").exists() else "<gst/gst.h>"
    enum_out = subprocess.check_output([
        "/usr/bin/python3", str(mkenums),
        "--fhead", f"#ifndef {guard}\n#define {guard}\n#include <gst/gst.h>\n#include {prelude}\nG_BEGIN_DECLS\n",
        "--eprod", f"{api} GType @enum_name@_get_type (void);\n#define GST_TYPE_@ENUMSHORT@ (@enum_name@_get_type ())\n",
        "--ftail", "G_END_DECLS\n#endif\n",
    ] + [str(h) for h in hdrs], text=True, stderr=subprocess.DEVNULL)
    (gen / "gst" / sub / fname).write_text(enum_out)
PY

print -r -- "3/4 Compiling & linking x86_64 libgstasf.dylib against Bridgeplay GStreamer..."
/bin/mkdir -p -- "${output_path:h}" "${REPO_DIR}/LICENSES"
ugly_src="$work/gst-plugins-ugly-${UGLY_VER}/gst/asfdemux"
/usr/bin/clang -arch x86_64 -mmacosx-version-min=14.0 -O2 -dynamiclib -DHAVE_CONFIG_H \
  -install_name @loader_path/libgstasf.dylib \
  -I"$work/gen-inc" \
  -I"$ugly_src" \
  -I"$work/gstreamer-${GST_VER}" \
  -I"$work/gstreamer-${GST_VER}/libs" \
  -I"$work/gst-plugins-base-${BASE_VER}/gst-libs" \
  -I"$work/glib-${GLIB_VER}" \
  -I"$work/glib-${GLIB_VER}/glib" \
  -I"$work/glib-${GLIB_VER}/gmodule" \
  "$ugly_src/gstasf.c" \
  "$ugly_src/gstasfelement.c" \
  "$ugly_src/asfheaders.c" \
  "$ugly_src/asfpacket.c" \
  "$ugly_src/gstrtpasfdepay.c" \
  "$ugly_src/gstrtspwms.c" \
  "$ugly_src/gstasfdemux.c" \
  -L"${crossover_dir}/lib" \
  -lgstbase-1.0.0 -lgstreamer-1.0.0 -lgstriff-1.0.0 -lgstrtp-1.0.0 -lgstrtsp-1.0.0 \
  -lgstsdp-1.0.0 -lgsttag-1.0.0 -lgstaudio-1.0.0 -lgstvideo-1.0.0 -lgobject-2.0.0 -lglib-2.0.0 \
  -o "$output_path"

print -r -- "4/4 Rewriting rpaths to @loader_path/.. and signing..."
for dep in $(/usr/bin/otool -L "$output_path" | /usr/bin/awk '/@loader_path\/lib/ {print $1}'); do
  dep_base="${dep##*/}"
  if [[ "$dep_base" != "libgstasf.dylib" ]]; then
    /usr/bin/install_name_tool -change "$dep" "@loader_path/../${dep_base}" "$output_path"
  fi
done
/bin/chmod 755 "$output_path"
/usr/bin/codesign --force --sign - "$output_path"
/bin/cp -p -- "$work/gst-plugins-ugly-${UGLY_VER}/COPYING" "${REPO_DIR}/LICENSES/GStreamer-LGPL-2.1.txt"

print -r -- "Built: $output_path"
/usr/bin/otool -L "$output_path"

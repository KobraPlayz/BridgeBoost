#!/bin/zsh
emulate -LR zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL

assume_yes=0
case ${1:-} in
  '') ;;
  --yes|-y) assume_yes=1 ;;
  --help|-h)
    print -r -- 'Usage: Clear-THE-FINALS-Shader-Cache.command [--yes]'
    exit 0
    ;;
  *)
    print -u2 -r -- "Unknown argument: $1"
    exit 1
    ;;
esac

if /usr/bin/pgrep -if 'Discovery(-[de])?\.exe' >/dev/null; then
  print -u2 -r -- 'Quit THE FINALS before clearing the D3DMetal shader cache.'
  exit 1
fi

d3dm_root="$(/usr/bin/getconf DARWIN_USER_CACHE_DIR)d3dm"
typeset -a found=()
for exe_name in Discovery.exe Discovery-d.exe Discovery-e.exe; do
  candidate="$d3dm_root/$exe_name"
  if [[ -d $candidate ]]; then
    found+=("$candidate")
  fi
done

if (( ${#found} == 0 )); then
  print -r -- "No D3DMetal shader cache found under: $d3dm_root"
  exit 0
fi

print -r -- 'Found D3DMetal shader cache directories:'
print -rl -- "  "${^found}

if (( ! assume_yes )); then
  print -nr -- 'Clear these shader caches? [y/N]: '
  IFS= read -r reply || reply=''
  case ${reply:l} in
    y|yes) ;;
    *)
      print -r -- 'Canceled; shader cache left untouched.'
      exit 0
      ;;
  esac
fi

for dir in "${found[@]}"; do
  /bin/rm -rf -- "$dir"
done
print -r -- 'D3DMetal shader cache cleared. It will rebuild on next launch (expect brief shader-compilation stutter).'

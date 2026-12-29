#!/bin/zsh -f
set -euo pipefail

fail() { print -u2 -r -- "Error: $*"; exit 1; }
(( $# <= 1 )) || fail 'Usage: ./tools/export_mac.zsh [new-output-directory]'
project=${0:A:h:h}
out=${1:-$project/build/mac}
out=${out:a}
[[ ! -e $out && ! -L $out ]] || fail "Output already exists: $out"
template=${GODOT_MAC_TEMPLATE:-}
[[ -f $template ]] || fail 'Set GODOT_MAC_TEMPLATE to the official Godot 4.8 stable macos.zip.'
editor=${GODOT_APP:-/Applications/Godot.app}
[[ -x $editor/Contents/MacOS/Godot ]] || fail 'Set GODOT_APP to the Godot 4.8 stable application bundle.'

base=${GODOT_MAC_TMP_BASE:-/Volumes/Alice/OpencodeTmp}
export TMPDIR="$base" TMP="$base" TEMP="$base"
mount | grep -F ' on /Volumes/Alice (' >/dev/null || fail 'Alice is not mounted.'
[[ $base == /Volumes/Alice/OpencodeTmp(|/*) && ${base:A} == $base && -d $base && -w $base &&
   $(stat -f %d "$base") == $(stat -f %d /Volumes/Alice) && $base != "$project"(|/*) ]] ||
    fail 'Use a writable physical directory under /Volumes/Alice/OpencodeTmp outside the project.'
awk '/^\[/ { rendering = ($0 ~ /^\[rendering\][[:space:]]*$/) }
     rendering && /^textures\/vram_compression\/import_etc2_astc[[:space:]]*=[[:space:]]*true[[:space:]]*$/ { ok=1 }
     END { exit !ok }' "$project/project.godot" ||
    fail 'Enable textures/vram_compression/import_etc2_astc=true under [rendering] in project.godot.'

work=$(mktemp -d "$base/mac-export.XXXXXXXX")
export TMPDIR="$work" TMP="$work" TEMP="$work"
print -r -- "Workspace: $work"
src=$work/project
templates=$work/editor_data/export_templates/4.8.stable
mkdir -p "$templates" "$src" "$work/home"
cp "$template" "$templates/macos.zip"
expected=f96640cbbf5c126cd32f021459a08635e184aa04a7d98aabf10cbaec97946197
actual=$(shasum -a 256 < "$templates/macos.zip")
[[ ${actual%% *} == $expected ]] || fail 'Incorrect SHA-256 for the Godot 4.8 stable macos.zip.'

# A self-contained editor keeps templates and preferences out of the installed app and user profile.
ditto "$editor" "$work/Godot.app"
touch "$work/_sc_"
godot=$work/Godot.app/Contents/MacOS/Godot
isolated() {
    env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$work/home" CFFIXED_USER_HOME="$work/home" \
        TMPDIR="$work" TMP="$work" TEMP="$work" "$@"
}
[[ $(isolated "$godot" --version) == 4.8.stable.official.6b1d9928d ]] || fail 'Expected official Godot 4.8 stable (standard edition).'

# Copy working files, not a Git revision. Skip symlinks, hidden data and local settings.
/usr/bin/rsync -rt --exclude='.*' --exclude='*.cfg' --exclude='*.app' --exclude='*.pck' \
    --exclude='*.key' --exclude='*.pem' --exclude='*.p12' --exclude='*.pfx' \
    --exclude={docs,tests,art_source,tools,build,private,secrets}/ "$project/" "$src/"
cp "$project/export_presets.cfg" "$src/"
cd "$work"
run() {
    local log=$1
    shift
    isolated "$@" >"$log" 2>&1 || fail "Command failed; see $work/$log"
    if grep -Eq '(^| )ERROR:' "$log"; then fail "Godot reported an error; see $work/$log"; fi
}
app=$work/AxmolFighter.app
run import.log "$godot" --headless --path "$src" --import
run export.log "$godot" --headless --path "$src" --export-release 'Mac ARM64' "$app"
codesign --verify --strict "$app" || fail 'Invalid app signature.'
run launch.log "$app/Contents/MacOS/AxmolFighter" --verbose --quit-after 90
grep -Fq "Completed load for: 'res://main.tscn'" launch.log || fail 'Main scene did not load; see launch.log.'

# Reserve a new directory only after the smoke test. Never merge with earlier exports.
mkdir -p "${out:h}"
mkdir "$out" || fail "Cannot reserve output directory: $out"
ditto "$app" "$out/AxmolFighter.app"
print -r -- "Exported: $out/AxmolFighter.app"

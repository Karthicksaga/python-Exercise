#!/usr/bin/env bash
# Builds the owner's own characters (NewCharacter/*.glb, tools/blender/owner_cast.py) into assets/people/ and
# people.json (the rest of the cast is kept), optimises them like the cast (tools/blender/optimize_people.py)
# and imports them in Godot with the clips set to loop (tools/blender/people_import.py).
#   tools/build_owner_cast.sh [<source dir>] [--only id,id] [--preview <dir>]
# Needs the CC0 clips at $UAL_GLB (docs/characters.md, "Rebuilding"). `tools/build_people.sh` does not touch these
# people, and its manifest keeps them (characters.py write_manifest).
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
src="${1:-$here/../NewCharacter}"
[[ $# -gt 0 ]] && shift
raw="$(mktemp -d)"
trap 'rm -rf "$raw"' EXIT
"${BLENDER:-blender}" -b --factory-startup --python "$here/tools/blender/owner_cast.py" -- "$src" "$here/assets/people" --raw "$raw" "$@"
rm -rf "$raw/textures"
python3 "$here/tools/blender/optimize_people.py" "$raw" "$here/assets/people"
"${GODOT:-godot}" --headless --audio-driver Dummy --path "$here" --import > /dev/null 2>&1 || true
# Loop settings for these people only (the cast's own .import files are left as they are).
python3 "$here/tools/blender/people_import.py" $(python3 -c "import re,sys; print(' '.join(re.findall(r'\"file\": \"([^\"]+)\"', open(sys.argv[1]).read())))" "$here/tools/blender/owner_cast.py")
"${GODOT:-godot}" --headless --audio-driver Dummy --path "$here" --import > /dev/null 2>&1 || true

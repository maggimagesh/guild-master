#!/usr/bin/env bash
# Re-fetch every third-party 3D asset used by the Godot client from its original source (all CC0 / MIT).
# Sources and licences are listed in CREDITS.md. Downloads land in godot/assets/vendor/ (git-ignored).
set -euo pipefail
cd "$(dirname "$0")/.."
V=godot/assets/vendor; mkdir -p "$V"; TMP=$(mktemp -d)
UA="Mozilla/5.0 (X11; Linux x86_64) Gecko/20100101 Firefox/130.0"

itch_free() {   # <itch project url> <out.zip> — no-account free download of the FIRST upload (the free [Standard] tier, never Pro/Source)
  local page=$1 out=$2 cj=$TMP/cj.txt
  [ -s "$out" ] && return
  curl -s -A "$UA" -c "$cj" -b "$cj" "$page" -o "$TMP/p.html"
  local csrf; csrf=$(grep -oE 'name="csrf_token" value="[^"]+"' "$TMP/p.html" | head -1 | sed 's/.*value="//;s/"$//')
  local id; id=$(curl -s -A "$UA" -c "$cj" -b "$cj" "$page/download_url" -X POST -d "csrf_token=$csrf" | python3 -c "import json,sys; print(json.load(sys.stdin)['url'])" | xargs curl -s -A "$UA" -c "$cj" -b "$cj" | grep -oE 'data-upload_id="[0-9]+"' | head -1 | grep -oE '[0-9]+')
  local url; url=$(curl -s -A "$UA" -c "$cj" -b "$cj" -H "X-Requested-With: XMLHttpRequest" -X POST "$page/file/$id?source=game_download" -d "csrf_token=$csrf" | python3 -c "import json,sys; print(json.load(sys.stdin)['url'])")
  echo "  downloading $(basename "$out")…"; curl -sSL -A "$UA" -o "$out" "$url"
}

echo "Quaternius (CC0):"
itch_free https://quaternius.itch.io/universal-animation-library "$V/quaternius_universal_animation_library.zip"
itch_free https://quaternius.itch.io/fantasy-props-megakit "$V/quaternius_fantasy_props.zip"
itch_free https://quaternius.itch.io/medieval-village-megakit "$V/quaternius_medieval_village.zip"
itch_free https://quaternius.itch.io/stylized-nature-megakit "$V/quaternius_stylized_nature.zip"

# Kenney CC0 audio: kenney.nl hands out a signed link per download (needs the asset page's cookie)
kenney() {
  local p=$1 cj=$TMP/kc.txt id url
  [ -d "$V/kenney_$p" ] && return
  id=$(printf "assets/%s" "$p" | xxd -p | tr -d '\n')
  curl -s -A "$UA" -c "$cj" -b "$cj" "https://kenney.nl/assets/$p" -o /dev/null
  url=$(curl -s -A "$UA" -c "$cj" -b "$cj" -e "https://kenney.nl/assets/$p" "https://kenney.nl/download-link/$id" | python3 -c "import json,sys; print(json.load(sys.stdin)['url'])")
  echo "  downloading kenney_$p…"
  curl -sSL -A "$UA" -b "$cj" -o "$V/kenney_$p.zip" "$url" && mkdir -p "$V/kenney_$p" && unzip -q -o "$V/kenney_$p.zip" -d "$V/kenney_$p"
}
echo "Kenney (CC0):"
for p in rpg-audio ui-audio impact-sounds music-jingles; do kenney "$p"; done
# VRoid anime characters (pixiv VRoid Project sample models; CC0 / VRoid Hub licence allowing any use, modification and
# redistribution without credit), mirrored on OpenGameArt: https://opengameart.org/content/vroid-studio-cc0-models
echo "VRoid sample models:"
mkdir -p "$V/vroid"
for m in avatarsample_e avatarsample_f avatarsample_g hairsample_female hairsample_male; do
  [ -s "$V/vroid/$m.zip" ] || { echo "  downloading $m…"; curl -sSL -A "$UA" -o "$V/vroid/$m.zip" "https://opengameart.org/sites/default/files/$m.zip"; }
  unzip -q -o -j "$V/vroid/$m.zip" '*.vrm' -d "$V/vroid"
done
touch "$V/vroid/.gdignore"   # Godot imports the prepared copies (tools/prep_vrm.py), not the raw .vrm files
for z in "$V"/quaternius_*.zip; do d="${z%.zip}"; [ -d "$d" ] || { mkdir -p "$d" && unzip -q -o "$z" -d "$d"; }; done
# Godot must not import the duplicate FBX/OBJ/Unity exports (extracted dirs can be read-only)
find "$V" -type d \( -name "FBX*" -o -name "OBJ" -o -name "Unity" \) -exec chmod u+w {} \; -exec touch {}/.gdignore \;
rm -rf "$TMP"
echo "done: $(du -sh "$V" | cut -f1) in $V"

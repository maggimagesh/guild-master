#!/usr/bin/env bash
# Guild Master 3D — one command to play.
#   ./run.sh                      live: follow the Guild server (started if needed) for this machine's quests
#   ./run.sh --mock               replay the recorded sessions (no server, no agents)
#   ./run.sh --compact            small always-on-top window       ./run.sh --quality=low|medium|high
#   ./run.sh --video              record docs/video/guild_master_demo.mp4 (60-90 s, 1080p60, MOCK sessions)
#   ./run.sh --export             build the Linux binary into build/linux/
#   ./run.sh --test               run every automated check (tests/run_all.sh)
#   ./run.sh --terminal           party chat in this terminal instead of the game (tools/guild_chat.py)
# First run downloads the free CC0 assets (~1 GB, tools/fetch_assets.sh) and prepares them (a few minutes).
set -euo pipefail
CALLER_DIR=$PWD                 # quests posted from the game (N) default to the folder you ran this from
cd "$(dirname "$(readlink -f "$0")")"
ROOT=$PWD
PORT="${GUILD_PORT:-7420}"
GODOT="${GODOT:-godot}"
start_server() {
  curl -s --noproxy '*' -m 2 -o /dev/null "http://localhost:$PORT/api/agents" && return
  echo "Starting the Guild server on port $PORT…"
  mkdir -p "${GUILD_DATA:-$HOME/.local/share/guild}"
  (GUILD_PORT="$PORT" setsid nohup python3 "$ROOT/guild.py" >> "${GUILD_DATA:-$HOME/.local/share/guild}/server.log" 2>&1 &)
  for _ in $(seq 40); do curl -s --noproxy '*' -m 1 -o /dev/null "http://localhost:$PORT/api/agents" && break; sleep 0.25; done
}
if [[ " $* " == *" --terminal "* || " $* " == *" -t "* ]]; then
  start_server
  exec env GUILD_PORT="$PORT" GUILD_REPO="${GUILD_REPO:-$CALLER_DIR}" python3 "$ROOT/tools/guild_chat.py"
fi
command -v "$GODOT" >/dev/null || { echo "run.sh: Godot 4.7 not found. Install it (https://godotengine.org/download/linux) or set GODOT=/path/to/godot."; exit 1; }

# --- one-time setup (each step is skipped when its output exists)
[ -d godot/assets/vendor/quaternius_universal_animation_library ] || { echo "Fetching free assets (CC0)…"; tools/fetch_assets.sh; }
[ -f godot/assets/audio/hall.ogg ] || { echo "Generating music…"; python3 tools/make_music.py; }
[ -d godot/assets/vendor/vroid ] || tools/fetch_assets.sh
[ -f godot/assets/generated/vrm/AvatarSample_F.glb ] || { echo "Preparing the anime characters…"; python3 tools/prep_vrm.py; }
if [ ! -d godot/.godot/imported ] || [ -n "$(find godot/assets/generated -newer godot/.godot/imported \( -name '*.png' -o -name '*.glb' \) 2>/dev/null | head -1)" ]; then
  echo "Importing the Godot project (first run takes a few minutes)…"
  "$GODOT" --headless --path godot --import >/dev/null 2>&1 || true
fi

ARGS=()
MODE=play
for a in "$@"; do
  case "$a" in
    --video) MODE=video ;;
    --export) MODE=export ;;
    --test) MODE=test ;;
    *) ARGS+=("$a") ;;
  esac
done

case "$MODE" in
  test) exec tests/run_all.sh ;;
  export)
    python3 tools/get_export_template.py
    mkdir -p build/linux/sessions
    "$GODOT" --headless --path godot --export-release "Linux" ../build/linux/GuildMaster.x86_64
    cp sessions/sessions.json build/linux/sessions/
    cp sessions/*.jsonl build/linux/sessions/ 2>/dev/null || echo "(no recorded sessions to bundle)"
    echo "Built build/linux/GuildMaster.x86_64 (+ GuildMaster.pck, sessions/). Run it next to a Guild server, or with -- --mock."
    exit 0 ;;
  video)
    TMP=$(mktemp -d)
    echo "Rendering the demo (Movie Maker, 1920x1080 @ 60 fps; takes several minutes)…"
    "$GODOT" --path godot --resolution 1920x1080 --write-movie "$TMP/demo.avi" --fixed-fps 60 -- --mock --gap=4 --video
    mkdir -p docs/video
    ffmpeg -loglevel error -y -i "$TMP/demo.avi" -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -r 60 \
      -c:a aac -b:a 192k -movflags +faststart docs/video/guild_master_demo.mp4
    rm -rf "$TMP"
    echo "Wrote docs/video/guild_master_demo.mp4"
    exit 0 ;;
esac

# --- play: live needs the Guild server (the same one the browser UI and `guildmaster` use)
[[ " ${ARGS[*]-} " == *" --mock "* ]] || start_server
exec env GUILD_PORT="$PORT" GUILD_REPO="${GUILD_REPO:-$CALLER_DIR}" "$GODOT" --path godot -- "${ARGS[@]+"${ARGS[@]}"}"

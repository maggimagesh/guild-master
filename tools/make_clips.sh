#!/usr/bin/env bash
# The Guild's whole story, as video, made with free open-source tools only:
#   1. Wan 2.2 image-to-video (Hugging Face ZeroGPU, free quota ~4 clips/day)  -> clips/raw/<name>.mp4  (832x480, 16 fps)
#   2. Real-ESRGAN realesr-animevideov3 x4 (local, Vulkan GPU)                   -> 3328x1920 frames
#   3. RIFE v4 frame interpolation (local, Vulkan GPU)                           -> 32 fps
#   4. ffmpeg: fit to 3840x2160, H.264 4K; *_idle clips become seamless ping-pong loops -> clips/<name>.mp4
# Usage: tools/make_clips.sh                 make every missing clip (stops politely when the daily quota runs out)
#        tools/make_clips.sh --upscale-only  only (re)master clips whose raw video exists
#        tools/make_clips.sh brief boss      just these
set -uo pipefail
cd "$(dirname "$0")/.."
A=static/art; C=$A/clips; mkdir -p "$C/raw"
T=~/Applications/video-tools; ESR=$T/realesrgan/realesrgan-ncnn-vulkan; RIFE=$T/rife/rife-ncnn-vulkan
KEEP="Keep every character's face, outfit and colors exactly as in the first frame. Japanese 2D anime style, clean lineart."
IDLE="Very subtle natural idle motion only: breathing, blinking, hair and cloth swaying gently, ambient particles; characters stay in place, static camera."

declare -A FRAME PROMPT
add() { FRAME[$1]=$2; PROMPT[$1]=$3; }
ORDER=(hall_idle brief march forest_idle battle boss return victory defeat infirmary_idle heal telepathy telepathy_idle)
add hall_idle      $A/frames/f_victory.png   "Fantasy adventurers guild hall in warm afternoon light. The three young women adventurers and the grey-bearded Guild Master stand together, relaxed and smiling. $IDLE $KEEP"
add brief          $A/frames/f_brief.png     "Fantasy adventurers guild hall. The grey-bearded Guild Master pins a parchment quest notice onto the quest board, then faces the three young women adventurers and gestures as he explains the mission; they react with confident smiles, the spellbook glows. Gentle camera push-in. $KEEP"
add march          $A/frames/f_march.png     "The three young women adventurers walk forward together through the enchanted forest with natural walking strides, arms and legs moving, cloaks and long hair flowing, fireflies and sunbeams, smooth tracking camera. $KEEP"
add forest_idle    $A/frames/f_battle.png    "Enchanted forest battlefield. The three heroines hold a tense battle stance facing the snarling dire wolf and the dark sorcerer, weapons ready, the wolf growls, the sorcerer's orb pulses. $IDLE $KEEP"
add battle         $A/frames/f_battle.png    "Anime battle action. The red-haired knight slashes the dire wolf with a bright crescent sword arc, the mage fires a beam of cyan magic, the ranger shoots a glowing arrow; the wolf flashes white and dissolves into golden particles that float away. $KEEP"
add boss           $A/frames/f_boss.png      "Anime boss battle. The crimson dragon roars and breathes fire; the three heroines counterattack together, a brilliant explosion of light, and the dragon dissolves into thousands of golden particles. $KEEP"
add return         $A/frames/f_victory.png   "Fantasy guild hall. The three young women adventurers step toward the grey-bearded Guild Master, bow respectfully and report the completed quest with proud smiles; he listens and nods. $KEEP"
add victory        $A/frames/f_victory.png   "Guild hall celebration. The three heroines cheer joyfully, the red-haired knight raises her fist, the mage hugs her glowing spellbook, the ranger jumps with excitement; the Guild Master laughs proudly and gives a thumbs up. Golden confetti and sparkles fall. $KEEP"
add defeat         $A/frames/f_boss.png      "Anime battle. The crimson dragon unleashes a massive fire blast that knocks the three heroines back; they stagger and fall to their knees, hurt and exhausted, and the knight signals the retreat. $KEEP"
add infirmary_idle $A/cg_hurt.jpg            "Guild infirmary. The three injured heroines rest in their beds with bandages, breathing softly, blinking slowly, a faint green healing glow pulsing in the air. $IDLE $KEEP"
add heal           $A/cg_hurt.jpg            "Guild infirmary. Bright green and golden healing light swirls over the three injured heroines; their bandages glow and fade away, their tired faces turn into relieved, determined smiles as they sit up in bed. $KEEP"
add telepathy      $A/frames/f_telepathy.png "Fantasy guild hall. A translucent glowing telepathic vision of the lavender-haired mage appears in a shimmering blue-violet aura, her lips moving as she speaks. The grey-bearded Guild Master turns to the vision and raises a hand to his temple, his eyes glowing faintly blue as he listens. $KEEP"
add telepathy_idle $A/frames/f_telepathy.png "Fantasy guild hall. The Guild Master stands deep in thought with a hand at his temple while the translucent telepathic vision of the mage floats and shimmers softly beside him. $IDLE $KEEP"

master() {   # raw -> 4K (Real-ESRGAN x4 + RIFE x2), loops for *_idle
  local k=$1 raw=$C/raw/$1.mp4 out=$C/$1.mp4 w; w=$(mktemp -d)
  local trim=(); [ "$k" = battle ] && trim=(-t 3.7)          # the model brings the wolf back at the very end
  mkdir -p "$w/in"; ffmpeg -v error -y -i "$raw" "${trim[@]}" "$w/in/%05d.png" || return 1
  if [ -x "$ESR" ] && [ -x "$RIFE" ]; then
    mkdir -p "$w/x4" "$w/x2"
    "$ESR" -i "$w/in" -o "$w/x4" -n realesr-animevideov3 -s 4 -f png -j 1:2:2 >/dev/null 2>&1 || return 1
    "$RIFE" -i "$w/x4" -o "$w/x2" -m rife-v4.6 -n $(( $(ls "$w/x4" | wc -l) * 2 )) >/dev/null 2>&1 || return 1
    src=("$w/x2/%08d.png"); fps=32; scale="scale=3840:2160:force_original_aspect_ratio=increase:flags=lanczos,crop=3840:2160"
  else
    echo "  (upscaler tools not found in $T — mastering at 1280px instead)"
    src=("$w/in/%05d.png"); fps=16; scale="minterpolate=fps=32:mi_mode=mci:mc_mode=aobmc:vsbmc=1,scale=1280:-2:flags=lanczos"
  fi
  local loop=""; [[ $k == *_idle ]] && loop=",split[a][b];[b]reverse[r];[a][r]concat=n=2:v=1"
  ffmpeg -v error -y -framerate $fps -i "${src[@]}" -filter_complex "[0:v]${scale}${loop}" \
    -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart -an "$out" || return 1
  rm -rf "$w"
  echo "  mastered $out ($(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=s=x:p=0 "$out"), $(du -h "$out" | cut -f1))"
}

if [ "${1:-}" = "--upscale-only" ]; then
  for k in "${ORDER[@]}"; do [ -f "$C/raw/$k.mp4" ] && { echo "== $k"; master "$k"; }; done; exit 0
fi
want=("$@"); [ ${#want[@]} -eq 0 ] && for k in "${ORDER[@]}"; do [ -f "$C/raw/$k.mp4" ] || want+=("$k"); done
for k in "${want[@]}"; do
  echo "== $k"
  if [ ! -f "$C/raw/$k.mp4" ]; then
    if ! python3 tools/make_clip.py "${FRAME[$k]}" "$C/raw/$k.mp4" "${PROMPT[$k]}" 5; then
      echo "Stopped at '$k' (most likely the free daily GPU quota). Run this script again tomorrow to continue."; break
    fi
  fi
  master "$k"
done
missing=(); for k in "${ORDER[@]}"; do [ -f "$C/$k.mp4" ] || missing+=("$k"); done
echo; echo "clips ready: $(( ${#ORDER[@]} - ${#missing[@]} ))/${#ORDER[@]}   still to make: ${missing[*]:-none — the whole story is on film}"

# Changelog

## 2026-12-21 — Rebuild after data loss
The project folder was lost. It was rebuilt from recovered sources, and the following parts were rewritten.
- **Backend:** `guild.py` and `adapters.py`. Git is no longer required: the folder is snapshotted, and Reject
  with no note restores it.
- **Window:** a 3:1 layout, with the game on the left and the Party Chat on the right. V hides the chat.
- **UI:** one theme for everything (dark glass, gold trim, M PLUS Rounded):
  - a quest card;
  - the toolbar and key hints;
  - the "Post a quest" form (party and Claude/Codex per member);
  - the quest board;
  - restyled question, permission, approval and infirmary panels;
  - speech bubbles drawn as 2D panels over the characters.
- **Director:** rewritten for the hall → forest → telepathy / permission / victory / infirmary loop.
  - It applies quest states that arrive mid-transition.
  - It adopts a quest that is already running when the game starts.
- **Voices:** the system text-to-speech (no downloads), with one voice per character.
- **Terminal mode:** `guildmaster --terminal`, a messenger-style chat.
- **FAKE gates:** FAKE mode can now demo the failure and permission gates.
- **Recordings:** MOCK recordings must be re-recorded (`tools/record_session.py`); until then the fidelity test is
  skipped.
- **Removed:** the old browser UI.

## Unreleased — Godot 3D client

### Graphics rebuild (after milestone 8)
- **Characters:** anime VRoid models replace the Quaternius bodies (`tools/prep_vrm.py`). They load through Godot's
  own glTF importer, with no editor plugin. Each `.vrm` is turned to face +Z and given a BoneMap from its VRM
  humanoid table. The animation library gets the same import retarget, so all 43 clips play on every model.
  Spring bones (hair, skirts, sleeves) come from each file's own VRM settings and run on Godot's built-in
  `SpringBoneSimulator3D`, with head, torso and thigh colliders and wind. Faces blink, the mouth moves only while
  a real message is shown, and the face shows joy on victory and sorrow when hurt.
- **Anime shader** (`shaders/anime*`), MToon-like:
  - Look: one crisp terminator, the model's own shade colour, a rim light, and colour-matched line art.
  - Recolouring: per-material hue, saturation and value, tint, and hue-selective shifts, so the stock outfits wear
    the original art's palette.
- **Field:**
  - Ground: generated terrain (flat clearing, rolling hills, mountains on the horizon in aerial blue) and a painted
    ground shader with a trodden dirt arena.
  - Vegetation: 45k grass blades that sway in a gusting breeze and part around the characters and the slime.
    Trees and plants are GPU-instanced and their leaves sway.
  - Sky: a painted sky with drifting cumulus.
- **Hall:**
  - Fire: a noise-shader hearth with logs and embers.
  - Surfaces and props: mottled plaster, rugs, candlelit tables with mugs and plates, bookcases and a weapon stand.
  - Lighting: sunbeams through the windows, and SSIL bounce light on High.
- **Infirmary:** the same plaster, plus a bookcase and books by the beds.
- **Rendering:**
  - Anti-aliasing: SMAA on Medium and High instead of MSAA (MSAA cost 25% on grass and leaves).
  - Shadows: 4096 shadow atlas with soft filtering.
  - Glow: threshold 2.4, so white clothes never bloom.
- **Performance:** found by measuring one change at a time. Anisotropic filtering on leaf textures halved the
  field frame rate, and switching it off took Low from 34 to 62 fps. Every location is now at least 60 fps on
  every preset at 1080p (`docs/perf.md`). `--bench=<location>` benches one location.
- **Removed:** `tools/make_skins.py` and the Quaternius base-character and outfit downloads (no longer used).

### Milestone 1
- `adapters.py`: ClaudeAdapter and CodexAdapter normalize real CLI output into one event schema; `test_adapters.py`
  checks it against two real recorded sessions (one success, one failure).
- Fixes found while testing on real recordings:
  - A plugin appends a second `init` and an empty `result` after Claude's real end. These are now ignored instead of
    starting a phantom second session.
  - Codex prints 70 plugin-config `error` items before the turn starts. They were counted as failures; now they are
    one neutral warning.
  - Pipes inside quoted arguments (`rg "a|b"`) made read-only commands look like builds. Quotes are now stripped
    before classifying.
- `tools/fetch_assets.sh`: no-account itch.io download now works. The file request needs `X-Requested-With`.

### Milestone 2 (early screenshot, `docs/screens/hall.png`)
- Seraphine (claude-a): Quaternius female base body, CC0 Ranger outfit in a crimson palette, cel shader with a
  3-step ramp, outline and rim light, playing the real `Idle` clip from the animation library.
- Guild Hall blockout: stone walls, plank floor, three cool windows, four flickering torches, quest board, round
  table; violet ambient for coloured shadows, volumetric fog, bloom, SSAO.
- Event bus (MOCK replay + live SSE with reconnect) and the Raw Log drawer (`L` or `` ` ``) showing each event next
  to the real raw line it came from (`docs/screens/rawlog.png`).
- Flaws found in self-review and fixed:
  1. Body skin clipped through the outfit. Now the base mesh keeps only head/neck triangles at load time.
  2. The face vanished after that fix, because the bone is named `Head`, not `head`. Matching is now case-insensitive.
  3. A broken mesh came from reusing compressed-format flags. Plain flags are used now.
  4. Light was blown out and too orange. The torch and hearth are dimmer, the cool moon light is stronger and the
     ambient is violet.
  5. The floor and stone textures were tiled about 4× too large. Tiling now follows real metres.
  6. The quest-board notes glowed. They now use a dimmer parchment colour.
  7. The character was in shadow. Added a warm lantern key light.

### Backend (approved additions)
- `guild.py`: every raw CLI line is saved to `~/.local/share/guild/raw/quest-N.jsonl`; new `GET /api/quests/N/raw?after=K`.
- `guild.py`: lines are normalized through `adapters.py` and published as SSE `event`s. A stream with no terminal
  record (crash, timeout, kill) becomes a `failure` end event, and a Guild Master halt becomes an `unknown` end event.
- Verified by replaying the recorded Claude session through `stream()` with a stand-in command. No LLM calls were used.

### Milestone 3
- Party of three, each with its own look:
  - Seraphine (claude-a): crimson ranger, long dark-red hair.
  - Yukari (claude-b): teal and white, silver buns.
  - Rinka (codex): green ranger, ember hair.

  Hair uses a flat anime colour; outfits are tinted.
- Each character has an animation state machine (idle, walk, scout, attack, channel/cast, hurt, think, talk,
  celebrate, down, sit) driven only by real events. Unknown events change nothing.
- Navigation uses an AStar3D grid around the table and the board, and routes avoid the other party members.
- Feet don't slide. Walk moves at the clip's measured 0.975 m/s. With a backlog of beats, characters jog: Jog_Fwd at
  0.6× rate and 0.6× its measured 5.36 m/s.
- A per-character beat queue keeps each beat on screen for at least 1.1 s, in real order. Under bursts it drops the
  oldest non-final beats; the Raw Log keeps everything.
- Live mode: the Raw Log follows `GET /api/quests/N/raw`. The bus ignores `activity` once real `event`s arrive.
- Flaws found in self-review and fixed:
  1. Seraphine walked through Yukari. Routes now step around the other characters.
  2. "speaks" was cut off when a victory event arrived 0.17 s later. Chat now plays in place, and beats have a
     minimum dwell time.
  3. Godot's HTTP client read the SSE stream as an empty body. The server now sends `Connection: close` on `/events`
     (one header; browsers are unaffected), and the client uses 1 KB read chunks.
  4. The male body mesh name differs from the female one. The body is now found by mesh size, not by name.
  5. Beats lagged up to 6 s behind live events because of the walk to the board and back. Jogging on backlog brought
     this down; the M4 field scouts in place.

### Milestone 4
- Locations:
  - Guild Hall, now dressed with CC0 props: chandelier, bookcases, banners, training dummy, weapon stand, chest,
    chairs and candles at the round table, and a door.
  - Field: a forest clearing built from the CC0 Stylized Nature MegaKit, with depth haze into an anime procedural sky.
- Quest lifecycle (`director.gd`):
  - Sortie: the party jogs to the door, a white-out fade, and they arrive in the field facing the monster.
  - Victory: the slime pops, the party celebrates, a loot chest appears and a scroll quotes the real summary.
  - Failure: the slime stays enraged and a report shows the real last test line and the agents' own last words.
    The hospital comes in M5.
  - Afterwards the party returns to the hall.
- Live mode: the quest begins on `in_progress`, victory on `awaiting_approval`/`approved`, failure on
  `failed`/`rejected`. One agent finishing a turn is never shown as a quest victory.
- MOCK mode: each recording is one quest (`sessions/sessions.json`); its end event is the outcome.
- Monster: a procedural slime (no third-party asset). It flinches when an edit lands, takes a hit when tests pass, and
  glows green ("heals") when tests fail.
- HP honesty:
  - Numbers appear only for a real plan (TodoWrite / Codex todo_list / the Guild's `progress: K/N`).
  - Otherwise a neutral striped bar reads "HP ? (no plan reported)".
- Weapons are held in the hand bone and follow every animation: sword (Seraphine), axe (Rinka), tome (Yukari).
  Grips were chosen by rendering candidates (`godot/tests/grip_test.tscn`).
- The quest board shows real quests and their real states. MOCK uses the manifest and the real outcomes.
- **Fidelity test:** `godot --headless --path godot -- --mock --fidelity` replays both recordings and exits 1 if any
  outcome the scene shows differs from the real one. It passes, and a deliberately flipped expectation makes it fail.
- Flaws found in self-review and fixed:
  1. **Fidelity bug:** the success recording was shown as "QUEST FAILED". The outcome read the last test result from
     the beats already displayed (the "fail" one) while the later "pass" beat was still queued. The outcome now uses
     received events only.
  2. The failure report said only "turn.completed". It now gives the last test line, the last error and the agents'
     last messages.
  3. The HP bar ignored its scale, so a billboard material discarded it and the bar showed the wrong fraction. Fixed
     with `billboard_keep_scale`, and the fill now draws above its backing.
  4. The indeterminate bar was HP-red and could be read as a number. It is now neutral grey-violet.
  5. Foliage rendered as mauve opaque cards because the alpha cut-out was lost. Cut-outs now keep their alpha and
     use Godot's toon ramp.
  6. Nature assets didn't import because the zip extracted read-only folders. Fixed with `chmod`, and
     `fetch_assets.sh` now does it too.
  7. The sortie walk was too slow (11 s). The party now jogs.
  8. The HUD kept old beats after a quest. The enraged tint faded back to blue. The board text was unreadable. All
     three fixed.

### Milestone 5
- **Hospital** (`hospital.gd`): an infirmary with beds, potion shelves, a cauldron, the Guild Master's advice desk
  and a healer (ambient NPC). A failed party is carried there and sits on their beds, filled left to right.
- **Failure report** (parchment panel). Every line comes from received events:
  - what the party attempted (files read and edited, commands run, test runs);
  - the last real error;
  - a diagnosis, rule-based and labelled as such (process died / ran out of turns / tests still failing / agent
    says the spec is contradictory);
  - the agents' own last words.
- **Instruction box** → `POST /api/quests/N/say`. This resumes the agent's real session and refreshes its turn
  budget. The party heads back to the field only when the backend reports the quest `in_progress` again; a button
  press alone moves nothing.
- **Question gate:** on `awaiting_master` the party steps back behind a sealed gate. The panel shows the agent's real
  question, and the answer goes to `POST /say`.
- **Approval gate:** on `awaiting_approval` there is victory, a loot scroll with the party's real final report, and a
  panel showing the real diff summary (files, +/−). Approve goes to `POST /approve`; Reject (with feedback) goes to
  `POST /reject`, and the monster comes back.
- **Risky commands:** a red aura and a toast, driven by the real command text (delete -rf, force-push, hard reset,
  drop, chmod 777, mkfs/dd). They are flagged but not blocked; the blocking hook is proposed in PLAN §3.3.
  `godot/tests/risky_test.gd` checks the pattern both ways.
- **MOCK retry is real:** `sessions/codex_retry.raw.jsonl` is the same Codex session resumed (`codex exec resume`)
  with a real Guild Master instruction. The tests then passed for real. In MOCK the hospital types out that exact
  recorded instruction, labelled as recorded, with the send buttons disabled. The fidelity test now checks three
  outcomes: success, failure → hospital, retry → success.
- Adapter: Codex end events carry the agent's final message instead of "turn.completed". Codex edits reported only
  on completion now also play the swing.
- `--act=answer@20:text,approve@46` presses UI buttons on a timer to test the real request path. Scene notes and
  quest states print to stdout.
- Flaws found in self-review and fixed:
  1. The answer never reached the backend. The JSON id was a float, so the URL was `/api/quests/1.0/say`.
  2. The gate never opened. `awaiting_master` arrived mid-sortie and was dropped. States that change during a
     transition are now applied when the party arrives.
  3. The report panel was off-screen (right-edge anchor plus offset).
  4. The patient's bed was hidden behind the panel.
  5. The loot scroll quoted the agent's earlier question instead of its final report.
  6. Raw shell commands were listed as "Looked at".
  7. The recorded instruction was greyed out and unreadable.
  8. A Variant-typed parse error. The fidelity test caught it as a timeout failure.

### Permission gates (approved PLAN §3.3) — Claude agents
- `tools/guild_gate.py`: a Claude Code PreToolUse hook passed with `--settings`. Risky Bash commands wait for the
  Guild Master. Allow overrides the allow-list for that one call; Deny blocks it and gives the model the reason.
  No answer within 10 minutes, or the Guild unreachable, means deny. Ordinary commands are untouched.
- `guild.py`:
  - `POST /api/quests/N/permission` (from the hook);
  - `GET .../permission/<id>` (poll) and `GET .../permission` (pending requests, for reconnecting clients);
  - `POST .../permission/<id>/decide`;
  - state `awaiting_permission` and SSE `permission`.
- Game: the party steps back behind the field gate. The panel shows the agent and the exact command, and
  Allow/Deny go to the backend. The risky-command toast now says truthfully whether the command ran with your
  permission or ungated.
- **Real end-to-end test with Claude ×2** (as requested, no Codex):
  - Seraphine ran `rm -rf build && …` → the hook stopped it → the game showed the gate → Allow was sent from the
    game → the command ran.
  - Yukari checked the result, and both reported done → approval gate → approved.
  - On disk: `build/` was removed and README says "Cleaned.". Raw log kept in `sessions/claude_gate_live.raw.jsonl`.
- `test_guild_gate.py`: the hook against a stand-in server (pass-through, allow, deny, unreachable → deny), plus a
  check that the Python and GDScript risky patterns agree.
- Flaws found by the live test and fixed:
  1. A client that started a few seconds after the quest never showed it. It now adopts active quests and pending
     permissions on connect.
  2. The gate opened twice (event plus state change).
  3. The toast still said "no approval hook yet".
- Known gap: Codex has no gate yet. `codex exec` supports hooks, but they need persisted hook trust, so its risky
  commands stay flagged but not blocked.

### Milestone 6
- **Camera director** (`cam_director.gd`):
  - auto: cuts to whoever acts in a real beat, framing the actor with the monster from the base camera's side of
    the action. It holds each shot ≥ 2.2 s, glides between shots, returns to the wide shot after 6 s quiet, and uses
    a side two-shot hero frame for victory and defeat.
  - orbit: mouse drag plus wheel.
  - overview: a calm, high, wide view.
  - `C` cycles the modes; `--cam-mode=` sets one for screenshots.
- **Bubbles** with the agents' real words, sized from the font metrics:
  - speech for chat;
  - thought for thinking ("…" when the CLI sends no thinking text);
  - "→ Name" party chat on real agent-to-agent Guild messages, plus a scroll passed between them (the handoff).
- **Particles**, each spawned by one real beat:
  - hit sparks when an edit lands;
  - a rune circle under the caster while a real command runs;
  - a spell orb on a successful command or passing test;
  - green heal sparkles when tests fail;
  - victory confetti.
- **Audio:** Kenney CC0 sound effects per beat (swing, hit, pages, spell bell, failure thud, footsteps on grass or
  wood, door, coins, victory and defeat jingles). Two background loops are generated in code
  (`tools/make_music.py`, CC0 by construction) and crossfade per location; the infirmary plays the hall theme slowed.
  `M` mutes.
- **UI:**
  - One OFL font (M PLUS Rounded 1c) across the project.
  - A parchment HUD card: quest, location, each agent's current real beat in their colour, elapsed time, a MOCK
    marker, and cost or tokens only when reported (Claude `total_cost_usd`, Codex `usage`).
  - A key-hint strip.
  - `N` posts a quest from the game (`POST /api/quests`, same as the browser). `H` twice halts.
- Adapter: Codex end events now carry the real token usage.
- Flaws found in self-review and fixed:
  1. Bubbles were 2 m wide in world space and filled close shots. They are smaller now, and focus shots pull back.
  2. The hero shot faced the actor with the loot behind the camera. It is now a side two-shot.
  3. The HUD said "ON THE ROAD" while the outcome played in the field.
  4. The `fetch_assets.sh` sed edit broke on a `#` delimiter. Redone as a function.

### Milestone 7
- **Quality presets** (`F2`, or `-- --quality=low|medium|high`, saved in `user://settings.cfg`):
  - Low: no shadows, SSAO, volumetric fog or glow; 0.75 render scale.
  - Medium: shadows, glow and MSAA 2×.
  - High: adds SSAO (indoors only) and volumetric fog.
- **Performance** (`-- --bench` writes `docs/perf.md`): at 1080p on the Radeon 780M iGPU, every location ≥ 60 fps
  average on every preset (hall 120–264, field 64–112, infirmary 134–336). Fixes found by the benchmark:
  - The field ran at 17–19 fps. Trees and small plants no longer cast sun shadows, nature props skip the outline
    pass, the sun's shadow range is 32 m with 2 cascades, volumetric fog reaches 24 m, and SSAO is skipped outdoors
    (it alone cost 46 → 64 fps there).
- **Idle CPU:** 8 s after the last real event or input the frame rate drops to 12 fps (10 when the window is
  unfocused); any event, quest change or key restores full speed. Measured idle in the hall: about 19% of one core
  at the earlier 20 fps cap (28% active), lower at 12.
- **Compact mode** (`K`, or `-- --compact`): a 640×360 always-on-top window in the bottom-right corner, UI rendered
  at 1100×620 so it stays legible, and no key strip.
- **Robust to disconnects:** a centred banner reads "Connection to the Guild lost — Nothing on screen is happening
  right now". Queued beats and effects are dropped, the party rests, and the HUD says "waiting (connection lost)".
  On reconnect the scene re-reads `GET /api/quests` and shows whatever really happened meanwhile. Tested by killing
  and restarting the server mid-quest (`docs/screens/m7_disconnected.png`, `m7_reconnected.png`).
- **`tests/run_all.sh`:** unit (python) + risky pattern + MOCK fidelity smoke test (success, failure → hospital,
  retry → success) + live smoke test (stand-in Guild: question gate answered and quest approved through the game's
  own requests). All pass.
- Flaws found in self-review and fixed:
  1. Captures crawled at 1 fps (vsync against a sleeping display), see above.
  2. The disconnect banner was off-screen (anchor plus offset).
  3. Stale beats kept playing while disconnected.
  4. "X asks" was shown for a message that wasn't a question.
  5. Compact mode was ignored because the window was maximized.
  6. The compact UI was unreadable at the 1920 stretch base.

### Milestone 8
- **`run.sh`:** one command. The first run fetches the CC0 assets, recolours the outfits, generates the music and
  imports the project. After that it starts the Guild server if needed and opens the 3D client (live, or `--mock`).
  It also handles `--compact`, `--quality=`, `--video`, `--export` and `--test`.
- **Demo video** `docs/video/guild_master_demo.mp4`: about 78 s at 1920×1080, 60 fps, H.264 + AAC, rendered by
  Godot Movie Maker from the real recordings. It shows the success quest, then failure → infirmary (report plus the
  recorded instruction) → retry → victory. `--gap=4 --video` shortens the pauses between sessions and stops after
  the last quest.
- **Game clock** (`clock.gd`): pacing, camera holds, animation and transitions follow frame time, not wall time, so
  the fixed-60-fps movie plays at the real pace.
- **Linux export:** `export_presets.cfg` and `tools/get_export_template.py`, which fetches only the Linux templates
  (55 MB, CRC-checked) out of the official 1.2 GB archive over HTTP range requests. The exported build finds the
  recordings in `sessions/` next to the binary, loads skins as imported resources, and passes the fidelity test.
- **README:** run, controls, how it works, test, record, export, troubleshooting, and Known gaps.
- Flaws found in self-review and fixed:
  1. A fade tween fired on a freed speech bubble ("Lambda capture … freed").
  2. `GUILD_REPO` pointed at the project instead of the folder `run.sh` was started from.
  3. The movie render crawled under the sleeping display's vsync; `--write-movie` runs now disable it.
- Video self-review (two extra renders):
  - The over-the-shoulder camera sat behind Rinka's head. It now sits higher and wider, and frames the spot an actor
    is walking to.
  - The HUD kept the last quest's token count in the hall. Cost and tokens now reset when a quest ends.
  - Audio was quiet (−31 dB average). It is now loudness-normalized to −16 LUFS with a −3 dB limiter, giving −17 dB
    average.
- Final checks: `tests/run_all.sh` all pass, and the re-exported Linux build passes the fidelity test.

### Vivid look and world physics (requested: "washed out, not crystal clear… Genshin-like vibrant colours… physics is bad")
- **Grade** (`grade.gd`): the wash came from five things at once.
  - Removed:
    - a grey depth haze near the camera;
    - milky volumetric fog;
    - a colour curve that lifted the blacks to blue-grey;
    - desaturating AgX tone mapping;
    - an FXAA blur pass.
  - Now:
    - Filmic tone mapping with contrast ×1.12 and saturation ×1.2;
    - a deep saturated sky;
    - haze only beyond 70 m;
    - bloom only on real highlights (threshold 1.45, screen blend);
    - stronger contact shadows;
    - a warm-white sun;
    - a sky-blue fill outdoors and a warm bounce fill indoors;
    - FXAA off with MSAA kept, plus debanding;
    - a softer default rim light on props.
- **Field:** lush ground (deeper green floor plus 700 GPU-instanced grass tufts, leaving the fighting lane clear).
  The slime is deeper blue, with less self-glow and a tighter highlight.
- **Physics:**
  - Capes, long hair and the robe swing on spring-damper pendulums (`sway.gd`). They hang by gravity, stream
    back when running and swing on turns.
  - Braids and the ponytail are verlet ropes (`rope.gd`) with inertia, gravity, length constraints and shape
    memory. They're pushed out of the torso.
  - Party members can't overlap.
  - The slime hops under gravity (squash on landing, stretch in the air) and is knocked back by hits.
  - A camera shake fires when an edit lands.
- **Test runner fix:** `grep -q` in a pipe under `pipefail` gave intermittent false FAILs. Godot got a broken pipe
  while printing its exit warnings. The steps now write to a file.
- Performance re-checked: every location ≥ 60 fps at 1080p on every preset (High field 63). High stays at MSAA 2×,
  since 4× cost 8 fps for little gain once FXAA was gone.

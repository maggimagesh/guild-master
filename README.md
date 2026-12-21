# Guild Master

An anime isekai guild where **Claude and Codex work on your code as a party of adventurers**, and you are the
Guild Master. You post a quest, the party sets out to the forest and fights the quest's monster, and every hit
is a real step of the agents' work. They come home for your approval, or end up in the infirmary for your advice.
The game runs in Godot 4. The real work is done by the `claude` and `codex` CLIs on a folder of yours.

![The guild hall](docs/screens/hall.png)

| | |
|---|---|
| ![Post a quest](docs/screens/new_quest.png) | ![Telepathy: an agent asks the Guild Master](docs/screens/telepathy.png) |
| ![Battle in the forest](docs/screens/battle.png) | ![Approve the loot](docs/screens/approval.png) |
| ![Permission gate](docs/screens/permission.png) | ![Infirmary: failure report and retry](docs/screens/infirmary.png) |

## The party

| Adventurer | Role | Default CLI |
|---|---|---|
| **Seraphine Noctis** (Crimson Knight) | party lead and planner | Claude |
| **Yukari Mizuchi** (Archmage) | reviewer and test writer | Claude |
| **Rinka Ashborne** (Ranger) | implementer | Codex |

Choose at least two for each quest, and pick Claude or Codex for each one.

## Play

```bash
./run.sh                 # first run downloads the free assets (~1 GB) and prepares them, then opens the game
./guildmaster            # the same, for the folder you are in (ln -s "$PWD/guildmaster" ~/.local/bin/)
./guildmaster ~/code/app # … for another folder (git is optional)
./guildmaster --terminal # messenger-style party chat in the terminal, no game window
./run.sh --mock          # replay recorded sessions (no agents, no server)
./run.sh --test          # every automated check
```

Requirements:
- Godot 4.7 (`godot` on PATH, or set `GODOT=`).
- Python 3.11+.
- The `claude` CLI, and the `codex` CLI if Rinka uses it.

The Guild server (`guild.py`) starts in the background when it isn't running. It listens on port 7420
(`GUILD_PORT`) and keeps its data in `~/.local/share/guild` (`GUILD_DATA`).

## What happens on screen

Every beat comes from a real signal: the agents' tool calls, their messages, test results and the quest state.
Nothing is scripted or timed.

1. **Post a quest (N).** Fill in the title, details, folder and party. The Guild Master pins the notice on the
   board, and the party reads it and leaves through the door.
2. **Forest battle.**
   - Reading files: scouting.
   - Edits: sword strikes on the monster.
   - Commands: spells.
   - Passing tests: hits. Failing tests heal the monster.
   - Monster HP: the agents' real plan (TodoWrite, the Codex todo list, or `progress: K/N`). With no plan it shows
     "HP ?".
3. **Telepathy.** When an agent asks you something, the scene cuts to the hall. The question floats over the Guild
   Master and a panel takes your answer.
4. **Permission gate.** A risky command (`rm -rf`, force-push, `reset --hard`, `DROP TABLE`, …) waits for Allow or
   Deny. This applies to Claude agents only, through a PreToolUse hook.
5. **Victory.** The party celebrates and the loot scroll shows their report. The approval panel lists the changed
   files with +/− counts.
   - Approve: keeps the changes.
   - Reject with a note: the party continues.
   - Reject empty: every change is undone from the snapshot taken at the start.
6. **Defeat.** The party is carried to the infirmary. The failure report covers what they tried, the last test
   run, the last error and a rule-based diagnosis. Your instruction sends them back for a rematch, in a loop until
   they win or you leave it failed.

The **Party Chat** takes the right quarter of the window (V hides it). It shows:
- what each adventurer really says, and who they say it to;
- short activity lines;
- whose turn it is;
- a box to message the whole party, or one adventurer.

Messages are also spoken with the system's text-to-speech. Each character has her own voice; M mutes.

## Controls

| Key | |
|---|---|
| N | post a quest |
| B | quest board (follow any quest) |
| V | show / hide the party chat |
| H H | halt the party now (they stop and wait for your word) |
| C | camera: auto / orbit (drag, wheel) / overview |
| L | raw log: the real CLI output behind every beat |
| F2 | quality Low / Medium / High |
| K | compact always-on-top window |
| M | mute music, sounds and voices |

## Architecture

```
guildmaster / run.sh ──► guild.py (stdlib HTTP + SSE + SQLite) ──► claude -p --output-format stream-json
        │                     │   turn-based party protocol         codex exec --json / exec resume
        │                     │   (to: / intent: / body:)           tools/guild_gate.py (PreToolUse hook)
        │                     ▼
        │                adapters.py: CLI JSON lines ──► normalized events {t, agent, type, tool, target, status, …}
        ▼
  godot/ (Godot 4.7)
    app.gd        3:1 window: game SubViewport + Party Chat
    main.gd       world, event bus (SSE or MOCK replay), scripted --act/--shots for tests
    director.gd   quest lifecycle: hall → forest → telepathy / gate / victory / infirmary
    character.gd  VRoid anime models, retargeted Quaternius animations, springs, blinking
    ui.gd, hud.gd, bubbles.gd, chat_panel.gd, quest_forms.gd, guild_theme.gd   the UI
tools/guild_chat.py   terminal mode
```

The server API is used by the game, the terminal chat and any `curl`:
- `GET /api/quests` and `GET /api/quests/N`: quests and their message history.
- `GET /api/quests/N/raw` and `GET /api/quests/N/diff`: the raw CLI lines and the changed files.
- `POST /api/quests`: post a quest.
- `POST /api/quests/N/{say,approve,reject,halt}`: talk to the party and decide.
- `POST /api/quests/N/permission/<id>/decide`: answer a permission gate.
- `GET /events`: the SSE stream.

`GUILD_FAKE=1` gives canned agents for demos and tests (no LLM calls). Words in the quest title trigger the gates:
"ask" (a question), "fail" (a failed first try) and "risky" (a permission request). Set `GUILD_FAKE_DELAY=4` to
slow the turns down enough to watch.

## Tests

`./run.sh --test` (or `tests/run_all.sh`) makes no LLM calls:

| Step | Checks |
|---|---|
| unit | `test_adapters.py` (CLI streams → events), `test_guild.py` (reply parsing, routing), `test_guild_gate.py` (the permission hook) |
| risky | the game's risky-command pattern matches the hook's |
| fidelity | MOCK replay: every outcome the scene shows equals the recorded run's real outcome (skipped until sessions are recorded) |
| live | FAKE Guild: a quest asks a question, the game answers at the gate and approves through its own HTTP requests; the quest must end approved |

Recorded sessions for MOCK mode are real runs: `tools/record_session.py` (spends LLM credits).
Screenshots of any moment: `godot --path godot -- --shots=name@seconds --act=post@6:Title,answer@20:text,approve@40`.

## Assets

Everything is free (CC0, MIT, OFL or the VRoid sample licence) and downloaded by `tools/fetch_assets.sh`.
See [CREDITS.md](CREDITS.md).

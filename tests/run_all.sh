#!/usr/bin/env bash
# Every automated check, no LLM calls and no network beyond localhost. Exit code 0 = all passed.
#   unit      adapters, router, permission hook (python)
#   risky     the game's risky-command pattern (godot headless)
#   fidelity  MOCK smoke test: replays the recorded success, failure -> hospital, retry -> success, and fails if any
#             outcome the scene shows differs from the real one (godot headless)
#   live      stand-in Guild (GUILD_FAKE=1) on a spare port: post a quest that asks the Guild Master a question,
#             the game answers at the gate and approves through its own HTTP requests; the quest must end approved
set -uo pipefail
cd "$(dirname "$0")/.."
G="godot --headless --path godot"
fail=0
step() { printf '%-9s ' "$1"; }
ok() { echo "PASS"; }
bad() { echo "FAIL ($1)"; fail=1; }

step unit;     (python3 test_adapters.py && python3 test_guild.py && python3 test_guild_gate.py) >/dev/null 2>&1 && ok || bad "python tests"
step risky;    RL=$(mktemp); $G -s res://tests/risky_test.gd > "$RL" 2>&1; grep -q "RISKY PASS" "$RL" && ok || bad "risky pattern; see $RL"   # no pipe: grep -q + pipefail = SIGPIPE false failures
step fidelity
if ls sessions/*.events.jsonl >/dev/null 2>&1; then
  FL=$(mktemp); $G -- --mock --fidelity > "$FL" 2>&1; grep -q "FIDELITY PASS" "$FL" && ok || bad "scene outcome != real outcome; see $FL"
else echo "SKIP (no recorded sessions: tools/record_session.py)"; fi

step live
T=$(mktemp -d); PORT=7493
GUILD_FAKE=1 GUILD_DATA=$T GUILD_PORT=$PORT python3 guild.py > $T/server.log 2>&1 &
SRV=$!
for _ in $(seq 40); do curl -s --noproxy '*' -m1 -o /dev/null localhost:$PORT/api/agents && break; sleep 0.25; done
( sleep 3; curl -s --noproxy '*' -X POST -H "Content-Type: application/json" localhost:$PORT/api/quests \
    -d '{"title":"Ask about the session refresh","body":"smoke test","party":["claude-a","claude-b"]}' >/dev/null ) &
GUILD_PORT=$PORT timeout 90 $G -- "--act=answer@1:Only on login.,approve@1" > $T/game.log 2>&1 &
GAME=$!
state=""
for _ in $(seq 85); do
  sleep 1
  state=$(curl -s --noproxy '*' localhost:$PORT/api/quests/1 | python3 -c "import json,sys; print(json.load(sys.stdin)['quest']['state'])" 2>/dev/null)
  [ "$state" = approved ] && break
done
kill $GAME $SRV 2>/dev/null; wait 2>/dev/null
grep -q "waits at the gate" $T/game.log && [ "$state" = approved ] && ok || bad "quest ended '$state' (log: $T)"

exit $fail

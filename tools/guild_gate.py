#!/usr/bin/env python3
"""Claude Code PreToolUse hook: risky shell commands wait for the Guild Master.

Claude Code runs this before every Bash call (guild.py passes it via --settings) with the hook JSON on stdin.
Non-risky commands: no output, exit 0 — Claude's normal permission rules apply, nothing changes.
Risky commands: POST /api/quests/N/permission, poll until the Guild Master decides in the game (or 10 min → deny),
then print Claude Code's decision JSON: "allow" runs it (even if the allow-list would not), "deny" blocks it
and tells the model why.  Env from guild.py: GUILD_QUEST, GUILD_AGENT, GUILD_PORT.
"""
import json, os, re, sys, time, urllib.request

# Keep in sync with Director.RISKY in godot/scripts/director.gd (tests: test_guild_gate.py, godot/tests/risky_test.gd)
RISKY = re.compile(r"(rm\s+-[a-z]*r[a-z]*f|rm\s+-[a-z]*f[a-z]*r|git\s+push\s+.*(--force|-f\b)|git\s+reset\s+--hard"
                   r"|drop\s+(table|database)|mkfs|dd\s+if=|chmod\s+-R\s+777|:>\s*/)", re.I)
TIMEOUT = 600


def decide(decision, reason):
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": decision,
                                             "permissionDecisionReason": reason}}))
    sys.exit(0)


def call(method, path, body=None):
    url = f"http://127.0.0.1:{os.environ.get('GUILD_PORT', '7420')}{path}"
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.loads(r.read())


def main():
    hook = json.load(sys.stdin)
    cmd = (hook.get("tool_input") or {}).get("command", "")
    quest = os.environ.get("GUILD_QUEST")
    if hook.get("tool_name") != "Bash" or not RISKY.search(cmd) or not quest:
        sys.exit(0)
    try:
        pid = call("POST", f"/api/quests/{quest}/permission", {"agent": os.environ.get("GUILD_AGENT", ""), "command": cmd})["id"]
        t0 = time.time()
        while time.time() - t0 < TIMEOUT:
            d = call("GET", f"/api/quests/{quest}/permission/{pid}").get("decision")
            if d == "allow":
                decide("allow", "The Guild Master allowed this command.")
            if d == "deny":
                decide("deny", "The Guild Master denied this command. Do not run it; find another way or ask.")
            time.sleep(1)
        decide("deny", "No decision from the Guild Master within 10 minutes; the command was not run.")
    except OSError as e:   # Guild unreachable: never run a risky command unapproved
        decide("deny", f"Could not reach the Guild for approval ({e}); the command was not run.")


if __name__ == "__main__":
    main()

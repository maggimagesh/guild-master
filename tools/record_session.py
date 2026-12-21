#!/usr/bin/env python3
"""Record one REAL agent run for MOCK mode: the raw CLI lines (sessions/<name>.raw.jsonl, {"t", "line"} per row,
t = seconds since start) and the normalized events the game replays (sessions/<name>.events.jsonl, via adapters.py).

    python3 tools/record_session.py claude_success --agent claude-a --cli claude --repo /tmp/fixture \\
        --prompt "Fix average() in calc.py so python3 -m unittest passes."
    python3 tools/record_session.py codex_retry --agent codex --cli codex --repo /tmp/fixture --resume THREAD_ID \\
        --prompt "Guild Master's instruction: ..."

This spends real LLM credits. Afterwards check the outcome by hand and set "expected" in sessions/sessions.json.
"""
import argparse, json, os, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
from adapters import replay  # noqa: E402

a = argparse.ArgumentParser()
a.add_argument("name")
a.add_argument("--agent", required=True)
a.add_argument("--cli", choices=["claude", "codex"], required=True)
a.add_argument("--repo", required=True)
a.add_argument("--prompt", required=True)
a.add_argument("--resume", help="claude session id / codex thread id to continue")
o = a.parse_args()

if o.cli == "claude":
    cmd = ["claude", "-p", o.prompt, "--output-format", "stream-json", "--verbose", "--permission-mode", "acceptEdits",
           "--allowedTools", "Read", "Edit", "Write", "Glob", "Grep", "TodoWrite", "Bash"]
    if o.resume: cmd += ["--resume", o.resume]
else:
    cmd = ["codex", "exec", "--json", "--skip-git-repo-check", "-s", "workspace-write", "-C", o.repo]
    cmd += (["resume", o.resume, o.prompt] if o.resume else [o.prompt])

out = os.path.join(ROOT, "sessions", o.name)
t0 = time.time()
p = subprocess.Popen(cmd, cwd=o.repo, stdout=subprocess.PIPE, stdin=subprocess.DEVNULL, text=True)
with open(out + ".raw.jsonl", "w") as f:
    for line in p.stdout:
        if line.strip():
            f.write(json.dumps({"t": round(time.time() - t0, 3), "agent": o.agent, "line": line.rstrip("\n")}) + "\n")
p.wait()
events = replay(out + ".raw.jsonl", o.agent)
with open(out + ".events.jsonl", "w") as f:
    for e in events:
        f.write(json.dumps(e) + "\n")
end = [e for e in events if e["type"] == "end"]
print(f"{o.name}: {len(events)} events, exit {p.returncode}, end = {end[-1]['status'] if end else '?'}")

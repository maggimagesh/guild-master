#!/usr/bin/env python3
"""tools/guild_gate.py (Claude PreToolUse hook) against a stand-in Guild server: no LLM involved."""
import json, os, re, subprocess, sys, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DECISION = {"value": "allow"}
ASKED = []


class Fake(BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def _send(self, obj):
        b = json.dumps(obj).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)

    def do_POST(self):
        ASKED.append(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))
        self._send({"id": "p1"})

    def do_GET(self):
        self._send({"decision": DECISION["value"]})


srv = ThreadingHTTPServer(("127.0.0.1", 0), Fake)
threading.Thread(target=srv.serve_forever, daemon=True).start()
HOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "tools", "guild_gate.py")


def run(cmd, port=None):
    env = dict(os.environ, GUILD_QUEST="7", GUILD_AGENT="claude-a", GUILD_PORT=str(port or srv.server_port))
    r = subprocess.run([sys.executable, HOOK], input=json.dumps({"tool_name": "Bash", "tool_input": {"command": cmd}}),
                       capture_output=True, text=True, env=env, timeout=30)
    return r.returncode, (json.loads(r.stdout)["hookSpecificOutput"]["permissionDecision"] if r.stdout.strip() else None)


assert run("python3 -m pytest -q") == (0, None) and not ASKED          # normal commands: untouched, server not asked
assert run("rm -rf build") == (0, "allow") and ASKED[-1] == {"agent": "claude-a", "command": "rm -rf build"}
DECISION["value"] = "deny"
assert run("git push --force origin main") == (0, "deny")
assert run("git reset --hard HEAD~1", port=1) == (0, "deny")             # Guild unreachable -> never run unapproved

# The game flags with the same pattern the hook blocks with.
gd = open(os.path.join(os.path.dirname(HOOK), "..", "godot", "scripts", "director.gd")).read()
gd_rx = re.compile(re.search(r'const RISKY := "(.*)"', gd).group(1).replace("\\\\", "\\"), re.I)
sys.path.insert(0, os.path.dirname(HOOK))
import guild_gate
for c in ["rm -rf build", "rm -fr x", "git push -f", "git reset --hard", "DROP TABLE t", "chmod -R 777 /", "rm a.txt",
          "git push origin main", "grep -rf p .", "echo dropped"]:
    assert bool(gd_rx.search(c)) == bool(guild_gate.RISKY.search(c)), c
print("ok")
